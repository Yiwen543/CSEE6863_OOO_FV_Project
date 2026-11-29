# JasperGold FPV Script — Task A: stage_retire (P1/H1, P2/H4, R1, R2)
# Run from: p4.SIX/fv/jg/retire
#   GUI:   jg -fpv retire.tcl
#   Batch: jg -fpv -batch retire.tcl

set ROOT_PATH ../../..
set RTL_PATH  ${ROOT_PATH}/verilog
set PROP_PATH .

analyze -sv12 +incdir+${ROOT_PATH} \
    ${RTL_PATH}/sys_defs.svh \
    ${RTL_PATH}/stage_retire.sv

analyze -sv12 +incdir+${ROOT_PATH} \
    ${PROP_PATH}/v_retire.sva \
    ${PROP_PATH}/bindings.sva

elaborate -top stage_retire

clock clock
reset reset

get_design_info
prove -all
report -summary -file retire_report.txt -force
report -all -file retire_report_detail.txt -force
