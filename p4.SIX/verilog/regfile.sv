`include "verilog/sys_defs.svh"

// ====================================================================
// 寄存器堆 (Register File)
// 双发射需要 4 个读端口 (每条指令2个源操作数) 和 2 个写端口
// ====================================================================
module regfile (
    input  logic        clock,
    input  logic        reset,
    
    // 4 个读端口，分别给 Inst 0 和 Inst 1 提取源操作数
    input  logic [4:0]  read_idx_1, read_idx_2, read_idx_3, read_idx_4,
    
    // 2 个写端口，接收来自 Retire 阶段的写回数据
    input  logic        write_en_1, write_en_2,
    input  logic [4:0]  write_idx_1, write_idx_2,
    input  logic [31:0] write_data_1, write_data_2,
    
    // 4 个数据输出
    output logic [31:0] read_out_1, read_out_2, read_out_3, read_out_4
);
    // 32 个 32-bit 的物理架构寄存器
    logic [31:0] registers [31:0];
    
    // ====================================================================
    // 【内部数据前递 Bypass 逻辑】
    // 如果读的寄存器恰好是这拍正在被 Retire 阶段写入的寄存器，
    // 直接把写数据“前递”给输出，避免读出脏数据。
    // 优先级判断：
    // 1. 如果读 x0，永远返回 0。
    // 2. 如果写端口 2 (年轻指令) 正在写，用写端口 2 的数据。
    // 3. 如果写端口 1 (年老指令) 正在写，用写端口 1 的数据。
    // 4. 否则，从物理寄存器里读老数据。
    // ====================================================================

    assign read_out_1 = (read_idx_1 == `ZERO_REG) ? 32'b0 :
                        (write_en_2 && (write_idx_2 == read_idx_1)) ? write_data_2 :
                        (write_en_1 && (write_idx_1 == read_idx_1)) ? write_data_1 : 
                        registers[read_idx_1];

    assign read_out_2 = (read_idx_2 == `ZERO_REG) ? 32'b0 :
                        (write_en_2 && (write_idx_2 == read_idx_2)) ? write_data_2 :
                        (write_en_1 && (write_idx_1 == read_idx_2)) ? write_data_1 : 
                        registers[read_idx_2];

    assign read_out_3 = (read_idx_3 == `ZERO_REG) ? 32'b0 :
                        (write_en_2 && (write_idx_2 == read_idx_3)) ? write_data_2 :
                        (write_en_1 && (write_idx_1 == read_idx_3)) ? write_data_1 : 
                        registers[read_idx_3];

    assign read_out_4 = (read_idx_4 == `ZERO_REG) ? 32'b0 :
                        (write_en_2 && (write_idx_2 == read_idx_4)) ? write_data_2 :
                        (write_en_1 && (write_idx_1 == read_idx_4)) ? write_data_1 : 
                        registers[read_idx_4];

    // ====================================================================
    // 时序逻辑：真正在时钟沿写入寄存器
    // ====================================================================
    always_ff @(posedge clock) begin
        if (reset) begin
            for (int i = 0; i < 32; i++) begin
                registers[i] <= 32'b0;
            end
        end else begin
            // 注意先写老大，再写老二，如果写的是同一个寄存器，老二会覆盖老大 (WAW 冒险正确处理)
            if (write_en_1 && (write_idx_1 != `ZERO_REG)) begin
                registers[write_idx_1] <= write_data_1;
`ifdef DEBUG_REGFILE
                $display("REGFILE WRITE: idx=%d data=%x", write_idx_1, write_data_1);
`endif
            end
            
            if (write_en_2 && (write_idx_2 != `ZERO_REG)) begin
                registers[write_idx_2] <= write_data_2;
            end
        end
    end
endmodule
