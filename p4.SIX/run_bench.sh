#!/bin/bash
# Run every program, compare mem dumps against baseline, print a
# per-program summary with CPI/cycles vs baseline.
#
# Usage:   ./run_bench.sh            (runs everything in programs/)
#          ./run_bench.sh fib copy   (runs only the named programs)
#
# MEM column legend:
#   OK     — our mem dump matches baseline exactly
#   OURS+  — our dump contains lines baseline lacks (usually: we
#            successfully drained a store baseline lost on halt)
#   BASE+  — baseline has lines we lack (a real functional regression)
#   BOTH   — differences in both directions
#
# CPI / dCyc% column: negative dCyc%  = faster than baseline.
#                     negative dCPI   = lower CPI than baseline.

set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
BASE="$HERE/../baseline/p4_baseline"
#BASE="$HERE/../p3.lw3227/output"
OUT="$HERE/output"

if [[ ! -d "$BASE" ]]; then
    echo "ERROR: baseline dir not found: $BASE" >&2
    exit 1
fi

# Program list. If args given, use them; else every .mem in programs/.
if (( $# > 0 )); then
    PROGS=("$@")
else
    mapfile -t PROGS < <(ls "$HERE/programs"/*.mem 2>/dev/null | xargs -n1 basename | sed 's/\.mem$//' | sort)
fi

# Skip programs without a baseline
FILTERED=()
for p in "${PROGS[@]}"; do
    if [[ -f "$BASE/$p.out" ]]; then
        FILTERED+=("$p")
    else
        echo "skip $p (no baseline)" >&2
    fi
done
PROGS=("${FILTERED[@]}")

# Extract "cycles / instrs / CPI" from a .out file.
# Echoes "CYCLES INSTRS CPI" (three fields). CPI may be the literal
# string "inf" when instrs==0; we pass it through.
extract_stats() {
    local f="$1"
    [[ -f "$f" ]] || { echo ""; return; }
    # Line formats seen:
    #   "@@  1295000 cycles / 209068 instrs = 6.194157 CPI"
    #   "@@  16 cycles / 0 instrs = inf CPI"
    awk '/cycles \/[[:space:]]+[0-9]+[[:space:]]+instrs[[:space:]]+=[[:space:]]+[a-zA-Z0-9.]+[[:space:]]+CPI/ {
        for (i=1;i<=NF;i++) if ($i=="cycles") c=$(i-1);
        for (i=1;i<=NF;i++) if ($i=="instrs") ins=$(i-1);
        for (i=1;i<=NF;i++) if ($i=="CPI") cpi=$(i-1);
        print c, ins, cpi; exit
    }' "$f"
}

extract_mem() {
    grep '^@@@ mem\[' "$1" 2>/dev/null
}

printf "%-20s %-7s %10s %10s %8s %10s %8s %9s\n" \
    "PROGRAM" "MEM" "cycles" "base_cyc" "dCyc%" "CPI" "base_CPI" "dCPI"
printf "%-20s %-7s %10s %10s %8s %10s %8s %9s\n" \
    "-------" "---" "------" "--------" "-----" "---" "--------" "----"

TOTAL=0
MEM_OK=0
MEM_OURS=0      # we wrote extra lines — typically more-correct than baseline
MEM_BASE=0      # baseline had lines we don't — a real regression
MEM_BOTH=0
CPI_BETTER=0
CPI_WORSE=0

for p in "${PROGS[@]}"; do
    TOTAL=$((TOTAL+1))
    out="$OUT/$p.out"
    base="$BASE/$p.out"

    # Force re-run so we don't report stale results.
    rm -f "$out" "$OUT/$p.ppln" "$OUT/$p.wb" 2>/dev/null
    make "output/$p.out" >/dev/null 2>&1
    make_rc=$?

    if (( make_rc != 0 )) || [[ ! -f "$out" ]]; then
        printf "%-20s %-7s %10s %10s %8s %10s %8s %9s\n" \
            "$p" "RUN_FAIL" "-" "-" "-" "-" "-" "-"
        continue
    fi

    # Directional mem diff: count lines present only in ours / only in baseline.
    ours_only=$(comm -23 <(extract_mem "$out" | sort) <(extract_mem "$base" | sort) | wc -l)
    base_only=$(comm -13 <(extract_mem "$out" | sort) <(extract_mem "$base" | sort) | wc -l)

    if (( ours_only == 0 && base_only == 0 )); then
        mem_status="OK"
        MEM_OK=$((MEM_OK+1))
    elif (( base_only == 0 )); then
        mem_status="OURS+"       # we wrote more, baseline lost something — good
        MEM_OURS=$((MEM_OURS+1))
    elif (( ours_only == 0 )); then
        mem_status="BASE+"       # baseline has more — we regressed
        MEM_BASE=$((MEM_BASE+1))
    else
        mem_status="BOTH"
        MEM_BOTH=$((MEM_BOTH+1))
    fi

    stats_ours="$(extract_stats "$out")"
    stats_base="$(extract_stats "$base")"

    if [[ -z "$stats_ours" || -z "$stats_base" ]]; then
        printf "%-20s %-7s %10s %10s %8s %10s %8s %9s\n" \
            "$p" "$mem_status" "?" "?" "?" "?" "?" "?"
        continue
    fi

    read -r cyc ins cpi    <<<"$stats_ours"
    read -r bcyc bins bcpi <<<"$stats_base"

    dcyc_pct=$(awk -v a="$cyc"  -v b="$bcyc"  'BEGIN{ if(b==0){print "?"} else printf "%+.2f", (a-b)/b*100 }')

    # CPI delta. If either is "inf" (zero-instr program), just print "-".
    if [[ "$cpi" == "inf" || "$bcpi" == "inf" ]]; then
        dcpi="-"
    else
        dcpi=$(awk -v a="$cpi" -v b="$bcpi" 'BEGIN{ printf "%+.4f", a-b }')
        delta=$(awk -v a="$cpi" -v b="$bcpi" 'BEGIN{ print (a<b)?"better":((a>b)?"worse":"same") }')
        case "$delta" in
            better) CPI_BETTER=$((CPI_BETTER+1)) ;;
            worse)  CPI_WORSE=$((CPI_WORSE+1))   ;;
        esac
    fi

    printf "%-20s %-7s %10s %10s %8s %10s %8s %9s\n" \
        "$p" "$mem_status" "$cyc" "$bcyc" "${dcyc_pct}%" "$cpi" "$bcpi" "$dcpi"
done

echo ""
echo "Summary: $TOTAL programs"
echo "  MEM:  OK=$MEM_OK  OURS+=$MEM_OURS (we kept stores baseline lost)  BASE+=$MEM_BASE (regression)  BOTH=$MEM_BOTH"
echo "  CPI:  better=$CPI_BETTER  worse=$CPI_WORSE"
