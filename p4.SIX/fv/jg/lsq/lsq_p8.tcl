# JasperGold FPV Script — Task C-Liveness: LSQ P8 Eventual Drain under Fairness
# Run from: p4.SIX/fv/jg/lsq
#   Batch: jg -fpv -batch lsq_p8.tcl

set ROOT_PATH ../../..
set RTL_PATH  ${ROOT_PATH}/verilog
set PROP_PATH .

analyze -sv12 +incdir+${ROOT_PATH} \
    ${RTL_PATH}/sys_defs.svh \
    ${RTL_PATH}/LSQ.sv

analyze -sv12 +incdir+${ROOT_PATH} +define+CHECK_P8_LIVENESS \
    ${PROP_PATH}/v_lsq.sva \
    ${PROP_PATH}/bindings.sva

elaborate -top LSQ

clock clock
reset reset

set_prove_time_limit 600s
set_prove_per_property_time_limit 180s

get_design_info
prove -property LSQ.i_lsq.a_p8_eventual_drain
prove -property LSQ.i_lsq.c_p8_blocked_then_drained
report -summary -file lsq_p8_report.txt -force
report -all -file lsq_p8_report_detail.txt -force
