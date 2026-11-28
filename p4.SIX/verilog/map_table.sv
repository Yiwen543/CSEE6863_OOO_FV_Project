`include "verilog/sys_defs.svh"

// ====================================================================
// 寄存器重命名映射表 (Map Table)
// 记录架构寄存器(x0-x31)目前最新的数据由哪个 ROB 槽位负责计算
// ====================================================================
module map_table (
    input  logic        clock, reset, flush,
    
    // 4个读端口：为新来的 2 条指令查找最新的物理标签 (ROB Tag)
    input  logic [4:0]  src1_reg_0, src2_reg_0, src1_reg_1, src2_reg_1,
    output logic        src1_mapped_0, src2_mapped_0, src1_mapped_1, src2_mapped_1,
    output logic [$clog2(`ROB_SZ)-1:0] src1_tag_0, src2_tag_0, src1_tag_1, src2_tag_1,
    
    // 2个写端口 (Dispatch)：新指令分配到 ROB 槽位后，告诉映射表自己接管了哪个寄存器
    input  logic        dispatch_en_0, dispatch_has_dest_0,
    input  logic [4:0]  dispatch_dest_reg_0,
    input  logic [$clog2(`ROB_SZ)-1:0] dispatch_dest_tag_0,
    
    input  logic        dispatch_en_1, dispatch_has_dest_1,
    input  logic [4:0]  dispatch_dest_reg_1,
    input  logic [$clog2(`ROB_SZ)-1:0] dispatch_dest_tag_1,
    
    // 2个清除端口 (Commit/Retire)：指令退休时，解除它当年的映射
    input  logic        commit_en_0, commit_has_dest_0,
    input  logic [4:0]  commit_dest_reg_0,
    input  logic [$clog2(`ROB_SZ)-1:0] commit_dest_tag_0,
    
    input  logic        commit_en_1, commit_has_dest_1,
    input  logic [4:0]  commit_dest_reg_1,
    input  logic [$clog2(`ROB_SZ)-1:0] commit_dest_tag_1
);
    // map_valid=1 表示最新值还在 ROB 里算；=0 表示已写回物理寄存器
    logic [31:0] map_valid;
    logic [$clog2(`ROB_SZ)-1:0] map_tag [31:0];

    // ====================================================================
    // Inst 0 查表逻辑 (老指令查表最简单，直接读)
    // ====================================================================
    assign src1_mapped_0 = (src1_reg_0 == `ZERO_REG) ? 1'b0 : map_valid[src1_reg_0];
    assign src2_mapped_0 = (src2_reg_0 == `ZERO_REG) ? 1'b0 : map_valid[src2_reg_0];
    assign src1_tag_0    = map_tag[src1_reg_0];
    assign src2_tag_0    = map_tag[src2_reg_0];

    // ====================================================================
    // Inst 1 查表逻辑 (带组内前递)
    // 如果 Inst 1 读的寄存器恰好是 Inst 0 这拍刚刚声明要写的，
    // Inst 1 必须直接拿 Inst 0 的 Tag！
    // ====================================================================
    assign src1_mapped_1 = (src1_reg_1 == `ZERO_REG) ? 1'b0 :
                           (dispatch_en_0 && dispatch_has_dest_0 && (dispatch_dest_reg_0 == src1_reg_1)) ? 1'b1 : 
                           map_valid[src1_reg_1];
                           
    assign src1_tag_1    = (dispatch_en_0 && dispatch_has_dest_0 && (dispatch_dest_reg_0 == src1_reg_1)) ? dispatch_dest_tag_0 : 
                           map_tag[src1_reg_1];

    assign src2_mapped_1 = (src2_reg_1 == `ZERO_REG) ? 1'b0 :
                           (dispatch_en_0 && dispatch_has_dest_0 && (dispatch_dest_reg_0 == src2_reg_1)) ? 1'b1 : 
                           map_valid[src2_reg_1];
                           
    assign src2_tag_1    = (dispatch_en_0 && dispatch_has_dest_0 && (dispatch_dest_reg_0 == src2_reg_1)) ? dispatch_dest_tag_0 : 
                           map_tag[src2_reg_1];

    // ====================================================================
    // 时序状态更新
    // ====================================================================
    always_ff @(posedge clock) begin
        if (reset || flush) begin
            // 冲刷流水线时，清空所有映射，强制读真实的寄存器堆
            map_valid <= '0; 
        end else begin
            // 1. 优先处理退休解绑
            if (commit_en_0 && commit_has_dest_0 && (commit_dest_reg_0 != `ZERO_REG)) begin
                if (map_valid[commit_dest_reg_0] && (map_tag[commit_dest_reg_0] == commit_dest_tag_0)) begin
                    map_valid[commit_dest_reg_0] <= 1'b0;
                end
            end
            
            if (commit_en_1 && commit_has_dest_1 && (commit_dest_reg_1 != `ZERO_REG)) begin
                if (map_valid[commit_dest_reg_1] && (map_tag[commit_dest_reg_1] == commit_dest_tag_1)) begin
                    map_valid[commit_dest_reg_1] <= 1'b0;
                end
            end
            
            // 2. 然后处理新指令抢占 (后写覆盖先写，保证表里永远是最新的 Tag)
            if (dispatch_en_0 && dispatch_has_dest_0 && (dispatch_dest_reg_0 != `ZERO_REG)) begin
                map_valid[dispatch_dest_reg_0] <= 1'b1;
                map_tag[dispatch_dest_reg_0]   <= dispatch_dest_tag_0;
            end
            
            if (dispatch_en_1 && dispatch_has_dest_1 && (dispatch_dest_reg_1 != `ZERO_REG)) begin
                map_valid[dispatch_dest_reg_1] <= 1'b1;
                map_tag[dispatch_dest_reg_1]   <= dispatch_dest_tag_1;
            end
        end
    end
endmodule
