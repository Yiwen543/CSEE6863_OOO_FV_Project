# JasperGold FPV Script — Task C: LSQ Safety + Discriminative Covers (LQ=8, SQ=8)
# (P7/H3, P2/H4, L3, P8 safety & bounded drain)
# Run from: p4.SIX/fv/jg/lsq
#   GUI:   jg -fpv lsq.tcl
#   Batch: jg -fpv -batch lsq.tcl

set ROOT_PATH ../../..
set RTL_PATH  ${ROOT_PATH}/verilog
set PROP_PATH .

analyze -sv12 +incdir+${ROOT_PATH} \
    ${RTL_PATH}/sys_defs.svh \
    ${RTL_PATH}/LSQ.sv

analyze -sv12 +incdir+${ROOT_PATH} \
    ${PROP_PATH}/v_lsq.sva \
    ${PROP_PATH}/bindings.sva

elaborate -top LSQ

clock clock
reset reset

set_prove_time_limit 600s
set_prove_per_property_time_limit 120s

get_design_info
prove -all
report -summary -file lsq_report.txt -force
report -all -file lsq_report_detail.txt -force
