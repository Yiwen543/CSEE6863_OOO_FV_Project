# JasperGold FPV script for rs + stage_is (P6 / N1 bounded overtaking & unbounded liveness)
# Run from p4.SIX/fv/jg/rs_issue:
#   GUI:   jg -fpv rs_issue.tcl
#   Batch: jg -fpv -batch rs_issue.tcl

clear -all

set RTL_ROOT ../../..
file mkdir ../reports

analyze -sv12 +incdir+$RTL_ROOT \
    $RTL_ROOT/verilog/sys_defs.svh \
    $RTL_ROOT/verilog/rs.sv \
    $RTL_ROOT/verilog/stage_is.sv \
    ./jg_rs_issue_top.sv \
    ./v_rs_issue.sva \
    ./bindings.sva

elaborate -top jg_rs_issue_top

clock clock
reset -expression reset

get_design_info
prove -all

report -file ../reports/rs_issue_report.txt -force
report -summary -file ../reports/rs_issue_summary.txt -force
