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
