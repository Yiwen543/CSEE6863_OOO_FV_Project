`include "verilog/sys_defs.svh"

// ====================================================================
// 重排序缓冲区 (Reorder Buffer)
// 保证乱序执行的指令能够按照程序本来的顺序，2 条并排地优雅退休
// ====================================================================
module rob (
    input clock, reset, pipeline_flush,
    
    // --- 派发端 (Dispatch): 每次接收 2 条新指令 ---
    input  logic        dispatch_en [1:0],
    input  logic        dispatch_has_dest [1:0],
    input  logic [4:0]  dispatch_dest_reg [1:0],
    input  INST         dispatch_inst [1:0],
    input  logic [31:0] dispatch_npc [1:0],
    input  logic        dispatch_halt [1:0],
    input  logic        dispatch_illegal [1:0],
    input  logic        dispatch_is_branch [1:0],
    input  logic        dispatch_is_store [1:0],
    input  logic        dispatch_pred_taken [1:0],
    input  logic [31:0] dispatch_pred_target [1:0],
    
    output logic        rob_full,
    output logic [$clog2(`ROB_SZ)-1:0] tail_tag,
    
    // --- 源操作数查询端 (4读端口) ---
    input  logic [$clog2(`ROB_SZ)-1:0] src1_lookup_tag_0, src2_lookup_tag_0, src1_lookup_tag_1, src2_lookup_tag_1,
    output logic        src1_lookup_ready_0, src2_lookup_ready_0, src1_lookup_ready_1, src2_lookup_ready_1,
    output logic [31:0] src1_lookup_value_0, src2_lookup_value_0, src1_lookup_value_1, src2_lookup_value_1,
    
    // --- 完成广播端 (CDB): 监听执行单元送回的数据 ---
    input  logic        complete_valid [1:0],
    input  logic [$clog2(`ROB_SZ)-1:0] complete_tag [1:0],
    input  logic [31:0] complete_value [1:0],
    input  logic        complete_branch_taken [1:0],
    input  logic [31:0] complete_branch_target [1:0],
    
    // --- 退休端 (Retire): 每次输出队头的 2 条指令 ---
    input  logic        retire_en [1:0], 
    output logic        retire_valid [1:0], retire_has_dest [1:0],
    output logic [4:0]  retire_dest_reg [1:0],
    output INST         retire_inst [1:0],
    output logic [31:0] retire_value [1:0], retire_npc [1:0],
    output logic        retire_halt [1:0], retire_illegal [1:0], retire_is_store [1:0],
    output logic        retire_is_branch [1:0], retire_branch_taken [1:0],
    output logic [31:0] retire_branch_target [1:0],
    output logic        retire_pred_taken [1:0],
    output logic [31:0] retire_pred_target [1:0],
    output logic [$clog2(`ROB_SZ)-1:0] retire_dest_tag [1:0],
    
    output logic        complete_dbg_valid [1:0],
    output INST         complete_dbg_inst [1:0],
    output logic [31:0] complete_dbg_npc [1:0]
);
    ROB_ENTRY_PACKET [`ROB_SZ-1:0] rob_table; // 核心环形数组
    logic [$clog2(`ROB_SZ)-1:0] head, tail;
    logic [$clog2(`ROB_SZ):0]   count;
    
    // +1 自动回绕指针，用于并行操作第二条指令
    logic [$clog2(`ROB_SZ)-1:0] head_plus_1, tail_plus_1;
    assign head_plus_1 = head + 1;
    assign tail_plus_1 = tail + 1;
    
    // 剩余空位小于 2 就报警满了
    assign rob_full = (count > (`ROB_SZ - 2));  
    assign tail_tag = tail;

    // --- 输出队头指令 0 ---
    assign retire_valid[0] = (count > 0) && rob_table[head].ready;
    assign retire_has_dest[0] = rob_table[head].has_dest;
    assign retire_dest_reg[0] = rob_table[head].dest_reg;
    assign retire_inst[0]     = rob_table[head].inst;
    assign retire_value[0]    = rob_table[head].value;
    assign retire_npc[0]      = rob_table[head].NPC; 
    assign retire_halt[0]     = rob_table[head].halt;
    assign retire_illegal[0]  = rob_table[head].illegal;
    assign retire_is_store[0] = rob_table[head].is_store;
    assign retire_is_branch[0]= rob_table[head].is_branch;
    assign retire_branch_taken[0] = rob_table[head].branch_taken;
    assign retire_branch_target[0]= rob_table[head].branch_target;
    assign retire_pred_taken[0]   = rob_table[head].pred_taken;
    assign retire_pred_target[0]  = rob_table[head].pred_target;
    assign retire_dest_tag[0] = head;

    // --- 输出队头指令 1 ---
    assign retire_valid[1] = (count > 1) && rob_table[head_plus_1].ready;
    assign retire_has_dest[1] = rob_table[head_plus_1].has_dest;
    assign retire_dest_reg[1] = rob_table[head_plus_1].dest_reg;
    assign retire_inst[1]     = rob_table[head_plus_1].inst;
    assign retire_value[1]    = rob_table[head_plus_1].value;
    assign retire_npc[1]      = rob_table[head_plus_1].NPC; 
    assign retire_halt[1]     = rob_table[head_plus_1].halt;
    assign retire_illegal[1]  = rob_table[head_plus_1].illegal;
    assign retire_is_store[1] = rob_table[head_plus_1].is_store;
    assign retire_is_branch[1]= rob_table[head_plus_1].is_branch;
    assign retire_branch_taken[1] = rob_table[head_plus_1].branch_taken;
    assign retire_branch_target[1]= rob_table[head_plus_1].branch_target;
    assign retire_pred_taken[1]   = rob_table[head_plus_1].pred_taken;
    assign retire_pred_target[1]  = rob_table[head_plus_1].pred_target;
    assign retire_dest_tag[1] = head_plus_1;

    // --- 查表接口 ---
    assign src1_lookup_ready_0 = rob_table[src1_lookup_tag_0].ready;
    assign src2_lookup_ready_0 = rob_table[src2_lookup_tag_0].ready;
    assign src1_lookup_value_0 = rob_table[src1_lookup_tag_0].value;
    assign src2_lookup_value_0 = rob_table[src2_lookup_tag_0].value;
    
    assign src1_lookup_ready_1 = rob_table[src1_lookup_tag_1].ready;
    assign src2_lookup_ready_1 = rob_table[src2_lookup_tag_1].ready;
    assign src1_lookup_value_1 = rob_table[src1_lookup_tag_1].value;
    assign src2_lookup_value_1 = rob_table[src2_lookup_tag_1].value;

    always_comb begin
        complete_dbg_valid[0] = complete_valid[0]; 
        complete_dbg_inst[0]  = complete_valid[0] ? rob_table[complete_tag[0]].inst : `NOP; 
        complete_dbg_npc[0]   = complete_valid[0] ? rob_table[complete_tag[0]].NPC : '0;
        
        complete_dbg_valid[1] = complete_valid[1]; 
        complete_dbg_inst[1]  = complete_valid[1] ? rob_table[complete_tag[1]].inst : `NOP; 
        complete_dbg_npc[1]   = complete_valid[1] ? rob_table[complete_tag[1]].NPC : '0;
    end

    // 计算头尾指针步长
    logic [1:0] num_disp, num_ret;
    always_comb begin
        num_disp = {1'b0, dispatch_en[0]} + {1'b0, dispatch_en[1]};
        num_ret  = {1'b0, retire_en[0]}   + {1'b0, retire_en[1]};
    end

    always_ff @(posedge clock) begin
        if (reset) begin
            head <= 0; tail <= 0; count <= 0;
            for (int i=0; i<`ROB_SZ; i++) rob_table[i] <= '0;
            
        end else if (pipeline_flush) begin
            // 预测失败时，仅仅标记所有表项为 not ready 即可作废它们
            head <= 0; tail <= 0; count <= 0;
            for (int i=0; i<`ROB_SZ; i++) rob_table[i].ready <= 1'b0; 
            
        end else begin
            // 1. 监听 CDB 广播，写入运算结果
            if (complete_valid[0]) begin 
                rob_table[complete_tag[0]].value <= complete_value[0]; 
                rob_table[complete_tag[0]].ready <= 1'b1; 
                rob_table[complete_tag[0]].branch_taken <= complete_branch_taken[0]; 
                rob_table[complete_tag[0]].branch_target <= complete_branch_target[0]; 
            end
            if (complete_valid[1]) begin 
                rob_table[complete_tag[1]].value <= complete_value[1]; 
                rob_table[complete_tag[1]].ready <= 1'b1; 
                rob_table[complete_tag[1]].branch_taken <= complete_branch_taken[1]; 
                rob_table[complete_tag[1]].branch_target <= complete_branch_target[1]; 
            end

            // 2. 接收前端的新指令
            if (dispatch_en[0]) begin
                rob_table[tail].ready <= dispatch_illegal[0] || dispatch_halt[0]; 
                rob_table[tail].inst <= dispatch_inst[0]; 
                rob_table[tail].has_dest <= dispatch_has_dest[0]; 
                rob_table[tail].dest_reg <= dispatch_dest_reg[0]; 
                rob_table[tail].NPC <= dispatch_npc[0]; 
                rob_table[tail].halt <= dispatch_halt[0]; 
                rob_table[tail].illegal <= dispatch_illegal[0]; 
                rob_table[tail].is_branch<= dispatch_is_branch[0]; 
                rob_table[tail].is_store <= dispatch_is_store[0]; 
                rob_table[tail].branch_taken <= 1'b0; 
                rob_table[tail].pred_taken <= dispatch_pred_taken[0]; 
                rob_table[tail].pred_target <= dispatch_pred_target[0];
            end
            
            if (dispatch_en[1]) begin
                rob_table[tail_plus_1].ready <= dispatch_illegal[1] || dispatch_halt[1]; 
                rob_table[tail_plus_1].inst <= dispatch_inst[1]; 
                rob_table[tail_plus_1].has_dest <= dispatch_has_dest[1]; 
                rob_table[tail_plus_1].dest_reg <= dispatch_dest_reg[1]; 
                rob_table[tail_plus_1].NPC <= dispatch_npc[1]; 
                rob_table[tail_plus_1].halt <= dispatch_halt[1]; 
                rob_table[tail_plus_1].illegal <= dispatch_illegal[1]; 
                rob_table[tail_plus_1].is_branch<= dispatch_is_branch[1]; 
                rob_table[tail_plus_1].is_store <= dispatch_is_store[1]; 
                rob_table[tail_plus_1].branch_taken <= 1'b0; 
                rob_table[tail_plus_1].pred_taken <= dispatch_pred_taken[1]; 
                rob_table[tail_plus_1].pred_target <= dispatch_pred_target[1];
            end
            
            // 更新指针
            tail  <= tail  + {{($clog2(`ROB_SZ)-2){1'b0}}, num_disp};
            head  <= head  + {{($clog2(`ROB_SZ)-2){1'b0}}, num_ret};
            count <= count + {{($clog2(`ROB_SZ)-1){1'b0}}, num_disp} - {{($clog2(`ROB_SZ)-1){1'b0}}, num_ret};
        end
    end
endmodule
