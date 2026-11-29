# ----------------------------------------
# Jasper Version Info
# tool      : Jasper 2024.06
# platform  : Linux 4.18.0-553.189.1.el8_10.x86_64
# version   : 2024.06p002 64 bits
# build date: 2024.09.02 16:28:38 UTC
# ----------------------------------------
# started   : 2026-11-28 17:45:23 EST
# hostname  : micro31.(none)
# pid       : 761055
# arguments : '-label' 'session_0' '-console' '//127.0.0.1:35769' '-style' 'windows' '-data' 'AAAAgnicY2RgYLCp////PwMYMD6A0Aw2jAyoAMRnQhUJbEChGRhYYZphSkAaOBh0GdIYChjKgGw+hiKGRIZiBj2GEoZkhhywGgALjQsI' '-proj' '/homes/user/stud/fall25/yc4653/CSEE6863_Final_Project/CSEE6863_OOO_FV_Project/p4.SIX/fv/jg/ras/jgproject/sessionLogs/session_0' '-init' '-hidden' '/homes/user/stud/fall25/yc4653/CSEE6863_Final_Project/CSEE6863_OOO_FV_Project/p4.SIX/fv/jg/ras/jgproject/.tmp/.initCmds.tcl' 'ras.tcl'
# 1. 定位路径（以当前运行目录 fv/jg/ras 为基准）
set ROOT_PATH ../../..
set RTL_PATH  ${ROOT_PATH}/verilog
set PROP_PATH .

# 2. 读入 RTL（必须用 -sv12 且带 +incdir，以便解析 ras.sv 第1行的 `include "verilog/sys_defs.svh"）
analyze -sv12 +incdir+${ROOT_PATH} \
    ${RTL_PATH}/sys_defs.svh \
    ${RTL_PATH}/ras.sv

# 3. 读入 SVA checker 与 bind 文件
analyze -sv12 \
    ${PROP_PATH}/v_ras.sva \
    ${PROP_PATH}/bindings.sva

# 4. 综合/展开顶层模块
elaborate -top ras

# 5. 定义时钟与复位（ras.sv 是高有效 reset，不是教程里的 ~rstN！）
clock clk
reset reset

# 6. 查看设计信息、执行证明并打印报告
get_design_info
prove -all
report
visualize -property <embedded>::ras.i_ras.asm_update_tos_legal:precondition1 -new_window
visualize -property <embedded>::ras.i_ras.c_wraparound_full -new_window
clear -all
include ras.tcl
clear -all
include ras.tcl
visualize -property <embedded>::ras.i_ras.c_wraparound_full -new_window
clear -all
include ras.tcl
visualize -property <embedded>::ras.i_ras.c_wraparound_full -new_window
visualize -property <embedded>::ras.i_ras.c_wraparound_full_real -new_window
clear -all
include ras.tcl
