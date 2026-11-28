#!/usr/bin/env bash
# Reproducible Verification Suite for p4.SIX (Static Lint + Yosys + SBY Formal + Unit + Full-Core Golden Sim)
# Usage: bash fv/run_regression.sh [--quick | --full]
set -euo pipefail
export PATH="/opt/homebrew/bin:$PATH"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

MODE="${1:---quick}"

SOURCES=(
  verilog/sys_defs.svh
  verilog/ISA.svh
  verilog/regfile.sv
  verilog/map_table.sv
  verilog/ROB.sv
  verilog/rs.sv
  verilog/decoder.sv
  verilog/stage_fetch.sv
  verilog/stage_decode.sv
  verilog/stage_id.sv
  verilog/stage_is.sv
  verilog/stage_ex.sv
  verilog/stage_complete.sv
  verilog/stage_retire.sv
  verilog/LSQ.sv
  verilog/mult_stage.sv
  verilog/mult.sv
  verilog/icache.sv
  verilog/dcache.sv
  verilog/victim_cache.sv
  verilog/branch_predictor.sv
  verilog/ras.sv
  verilog/pipeline.sv
)

echo "==================================================================="
echo "[1/5] Verilator -Wall Static Lint (checking 0 LATCH / UNOPTFLAT / WIDTH)"
echo "==================================================================="
verilator --lint-only -Wall --top-module pipeline -I. -Iverilog +define+CLOCK_PERIOD=8500.0 "${SOURCES[@]}" > /tmp/p4six_lint.log 2>&1 || true
grep -oE '%Warning-[A-Z0-9_]+' /tmp/p4six_lint.log | sort | uniq -c | sort -rn || true
BAD=$(grep -E '%Warning-(LATCH|UNOPTFLAT|WIDTHEXPAND|WIDTHTRUNC|TIMESCALEMOD)|%Error-.*' /tmp/p4six_lint.log || true)
if [ -n "$BAD" ]; then
  echo "FAIL: Serious lint warnings found:"
  echo "$BAD"
  exit 1
fi
echo "PASS: 0 LATCH, 0 UNOPTFLAT, 0 WIDTHEXPAND/WIDTHTRUNC."

echo "==================================================================="
echo "[2/5] sv2v + Yosys Full-Pipeline Elaboration (all 22 modules)"
echo "==================================================================="
sv2v -I. -Iverilog -DCLOCK_PERIOD=8500.0 "${SOURCES[@]}" -w /tmp/p4six_sv2v_reg.v
yosys -q -p "read_verilog /tmp/p4six_sv2v_reg.v; hierarchy -check -top pipeline"
echo "PASS: sv2v + Yosys hierarchy -check succeeded (exit 0)."

echo "==================================================================="
echo "[3/5] Unit Verification (LSQ L3/Flush/H3 + RS/IS N1)"
echo "==================================================================="
verilator --cc --exe --build -j 4 -Wno-fatal --top-module unit_lsq_top \
  -I. -Iverilog +define+CLOCK_PERIOD=8500.0 \
  verilog/sys_defs.svh verilog/ISA.svh verilog/LSQ.sv fv/sim/unit_lsq_top.sv fv/sim/unit_lsq_main.cpp \
  --Mdir /tmp/obj_reg_lsq -o /tmp/reg_lsq > /dev/null 2>&1
/tmp/reg_lsq

verilator --cc --exe --build -j 4 -Wno-fatal --top-module fv_rs_issue_wrap \
  -I. -Iverilog +define+CLOCK_PERIOD=8500.0 \
  verilog/sys_defs.svh verilog/ISA.svh verilog/rs.sv verilog/stage_is.sv \
  fv/formal/fv_rs_issue_wrap.sv fv/sim/unit_rs_main.cpp \
  --Mdir /tmp/obj_reg_rs -o /tmp/reg_rs > /dev/null 2>&1
/tmp/reg_rs

echo "==================================================================="
echo "[4/5] SBY Formal Verification (Unbounded Proofs + Key BMC/Covers)"
echo "==================================================================="
# 4a. Retire (P1/H1, P2/H4, R1, R2 - Unbounded Prove + 4 Covers)
sv2v -I. -Iverilog verilog/stage_retire.sv fv/formal/fv_retire_wrap.sv -w /tmp/reg_fv_retire.v
cat > /tmp/reg_fv_retire.sby <<EOF
[tasks]
prove
cover
[options]
prove: mode prove
prove: depth 4
cover: mode cover
cover: depth 6
[engines]
smtbmc z3
[script]
read_verilog -formal reg_fv_retire.v
read_verilog -formal fv_retire_top.v
prep -top fv_retire_top -flatten
[files]
/tmp/reg_fv_retire.v
fv/formal/fv_retire_top.v
EOF
sby -f --prefix /tmp/sby_reg_retire /tmp/reg_fv_retire.sby | grep -E "DONE|PASS|FAIL"

# 4b. Frontend BP+RAS (P5/H2, F1, F2 - Unbounded Prove + 2 Covers)
sv2v -I. -Iverilog -DFIXED_FRONTEND verilog/branch_predictor.sv verilog/ras.sv fv/formal/fv_frontend_wrap.sv -w /tmp/reg_fv_frontend.v
cat > /tmp/reg_fv_frontend.sby <<EOF
[tasks]
prove
cover
[options]
prove: mode prove
prove: depth 4
cover: mode cover
cover: depth 8
[engines]
smtbmc z3
[script]
read_verilog -formal reg_fv_frontend.v
read_verilog -formal fv_frontend_top.v
prep -top fv_frontend_top -flatten
memory_map
[files]
/tmp/reg_fv_frontend.v
fv/formal/fv_frontend_top.v
EOF
sby -f --prefix /tmp/sby_reg_frontend /tmp/reg_fv_frontend.sby | grep -E "DONE|PASS|FAIL"

# 4c. EX ALU + Branch (Unbounded Prove)
sv2v -I. -Iverilog verilog/mult_stage.sv verilog/mult.sv verilog/stage_ex.sv fv/formal/fv_ex_mult_wrap.sv -w /tmp/reg_fv_ex.v
cat > /tmp/reg_fv_ex.sby <<EOF
[options]
mode prove
depth 2
[engines]
smtbmc z3
[script]
read_verilog -formal reg_fv_ex.v
read_verilog -formal fv_ex_mult_top.v
prep -top fv_ex_mult_top -flatten
[files]
/tmp/reg_fv_ex.v
fv/formal/fv_ex_mult_top.v
EOF
sby -f -d /tmp/sby_reg_ex /tmp/reg_fv_ex.sby | grep -E "DONE|PASS|FAIL"

# 4d. Victim Cache (BMC depth 6 + Cover)
sv2v -I. -Iverilog verilog/victim_cache.sv fv/formal/fv_vc_wrap.sv -w /tmp/reg_fv_vc.v
cat > /tmp/reg_fv_vc.sby <<EOF
[tasks]
bmc
cover
[options]
bmc: mode bmc
bmc: depth 6
cover: mode cover
cover: depth 6
[engines]
smtbmc z3
[script]
read_verilog -formal reg_fv_vc.v
read_verilog -formal fv_vc_top.v
prep -top fv_vc_top -flatten
[files]
/tmp/reg_fv_vc.v
fv/formal/fv_vc_top.v
EOF
sby -f --prefix /tmp/sby_reg_vc /tmp/reg_fv_vc.sby | grep -E "DONE|PASS|FAIL"

# 4e. I-Cache (Bug I1: BMC depth 6 + Cover)
sv2v -I. -Iverilog verilog/icache.sv fv/formal/fv_icache_wrap.sv -w /tmp/reg_fv_icache.v
cat > /tmp/reg_fv_icache.sby <<EOF
[tasks]
bmc
cover
[options]
bmc: mode bmc
bmc: depth 6
cover: mode cover
cover: depth 6
[engines]
smtbmc z3
[script]
read_verilog -formal reg_fv_icache.v
read_verilog -formal fv_icache_top.v
prep -top fv_icache_top -flatten
[files]
/tmp/reg_fv_icache.v
fv/formal/fv_icache_top.v
EOF
sby -f --prefix /tmp/sby_reg_icache /tmp/reg_fv_icache.sby | grep -E "DONE|PASS|FAIL"

if [ "$MODE" = "--full" ]; then
  # 4f. D-Cache (P9/N2, P10/C1, P10_LOAD)
  sv2v -I. -Iverilog verilog/victim_cache.sv verilog/dcache.sv fv/formal/fv_dcache_wrap.sv -w /tmp/reg_fv_dcache.v
  for spec in "CHECK_P9_FLUSH:6" "CHECK_P10_STORE:7" "CHECK_P10_LOAD:5"; do
    chk="${spec%%:*}"; dep="${spec##*:}"
    cat > "/tmp/reg_fv_dc_${chk}.sby" <<EOF
[options]
mode bmc
depth ${dep}
[engines]
smtbmc z3
[script]
read_verilog -formal reg_fv_dcache.v
read_verilog -formal -D${chk} fv_dcache_top.v
prep -top fv_dcache_top -flatten
[files]
/tmp/reg_fv_dcache.v
fv/formal/fv_dcache_top.v
EOF
    sby -f -d "/tmp/sby_reg_dc_${chk}" "/tmp/reg_fv_dc_${chk}.sby" | grep -E "DONE|PASS|FAIL"
  done
fi

echo "==================================================================="
echo "[5/5] Full-Core Verilator + Golden RV32IM Reference Regressions"
echo "==================================================================="
python3 fv/sim/gen_directed_tests.py > /dev/null
verilator --cc --exe --build -j 4 -Wno-fatal --top-module sim_top \
  -I. -Iverilog +define+CLOCK_PERIOD=8500.0 \
  "${SOURCES[@]}" fv/sim/sim_top.sv fv/sim/sim_main.cpp \
  --Mdir /tmp/obj_reg_sim -o /tmp/reg_sim > /dev/null 2>&1

echo "--- Directed tests (normal + --bp=3) ---"
for t in fv/sim/directed_tests/*.mem; do
  /tmp/reg_sim --mem="$t" --latency=12 --max-cycles=50000
  /tmp/reg_sim --mem="$t" --latency=12 --bp=3 --max-cycles=50000
done

echo "--- 33 programs/*.mem (normal --latency=12) ---"
pass=0; fail=0
for prog in programs/*.mem; do
  out=$(/tmp/reg_sim --mem="$prog" --latency=12 --max-cycles=2000000 2>&1)
  if echo "$out" | grep -q "halted=1 status=0xe .*trace_err=0 reg_err=0 mem_err=0"; then
    pass=$((pass + 1))
  else
    echo "FAIL: $out"
    fail=$((fail + 1))
  fi
done
echo "33 programs normal: pass=$pass fail=$fail"

echo "--- Legal Backpressure (--bp=3) on heavy benchmarks ---"
for prog in programs/fib_rec.mem programs/quicksort.mem programs/matrix_mult_rec.mem programs/insertionsort.mem programs/outer_product.mem programs/alexnet.mem; do
  /tmp/reg_sim --mem="$prog" --latency=12 --bp=3 --max-cycles=3000000
done
echo "ALL CHECKS COMPLETED."
