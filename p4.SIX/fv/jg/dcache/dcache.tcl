# JasperGold FPV script for dcache + victim_cache (P9 flush, P10 watched-line coherence,
# and LSQ.sv:562 compositional store-to-load visibility obligation)
# Run from p4.SIX/fv/jg/dcache:
#   GUI:   jg -fpv dcache.tcl
#   Batch: jg -fpv -batch dcache.tcl

clear -all

set RTL_ROOT ../../..
file mkdir ../reports

analyze -sv12 +incdir+$RTL_ROOT \
    $RTL_ROOT/verilog/sys_defs.svh \
    $RTL_ROOT/verilog/victim_cache.sv \
    $RTL_ROOT/verilog/dcache.sv \
    ./v_dcache.sva \
    ./bindings.sva

elaborate -top dcache

clock clock
reset -expression reset

get_design_info
prove -all

report -file ../reports/dcache_report.txt -force
report -summary -file ../reports/dcache_summary.txt -force
