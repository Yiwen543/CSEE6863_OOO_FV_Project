# JasperGold FPV Script — Task B: stage_fetch Cross-Module Integration
# (stage_fetch + branch_predictor + ras + icache: P5/H2, F1, F2)
# Run from: p4.SIX/fv/jg/frontend
#   GUI:   jg -fpv stage_fetch.tcl
#   Batch: jg -fpv -batch stage_fetch.tcl

set ROOT_PATH ../../..
set RTL_PATH  ${ROOT_PATH}/verilog
set PROP_PATH .

analyze -sv12 +incdir+${ROOT_PATH} \
    ${RTL_PATH}/sys_defs.svh \
    ${RTL_PATH}/icache.sv \
    ${RTL_PATH}/branch_predictor.sv \
    ${RTL_PATH}/ras.sv \
    ${RTL_PATH}/stage_fetch.sv

analyze -sv12 +incdir+${ROOT_PATH} \
    ${PROP_PATH}/v_stage_fetch.sva \
    ${PROP_PATH}/bindings.sva

elaborate -top stage_fetch

clock clock
reset reset

get_design_info
prove -all
report -summary -file stage_fetch_report.txt -force
report -all -file stage_fetch_report_detail.txt -force
