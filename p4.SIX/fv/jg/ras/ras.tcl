# JasperGold FPV Script — Baseline: ras (P5 RAS local checks)
# Note: User already verified RAS in NoMachine GUI on 2026-11-28; this synced copy
# preserves the exact reproducible script with just_reset and c_wraparound_full_real.

set ROOT_PATH ../../..
set RTL_PATH  ${ROOT_PATH}/verilog
set PROP_PATH .

analyze -sv12 +incdir+${ROOT_PATH} \
    ${RTL_PATH}/sys_defs.svh \
    ${RTL_PATH}/ras.sv

analyze -sv12 \
    ${PROP_PATH}/v_ras.sva \
    ${PROP_PATH}/bindings.sva

elaborate -top ras

clock clk
reset reset

get_design_info
prove -all
report -summary -file ras_report.txt -force
report -all -file ras_report_detail.txt -force
