`include "verilog/sys_defs.svh"

module stage_retire (
    input  logic        clock, reset, flush,
    
    input  logic        rob_retire_valid [1:0], rob_retire_has_dest [1:0],
    input  logic [4:0]  rob_retire_dest_reg [1:0],
    input  logic [31:0] rob_retire_value [1:0], rob_retire_npc [1:0], 
    input  logic        rob_retire_halt [1:0], rob_retire_illegal [1:0], rob_retire_is_store [1:0],
    input  logic [$clog2(`ROB_SZ)-1:0] rob_retire_dest_tag [1:0],
    input  logic [31:0] rob_retire_branch_target [1:0],
    input  logic        rob_retire_is_branch [1:0], rob_retire_branch_taken [1:0], rob_retire_pred_taken [1:0],
    input  logic [31:0] rob_retire_pred_target [1:0],
    
    output logic        rob_retire_en [1:0],
    output logic        wb_regfile_en [1:0],
    output logic [4:0]  wb_regfile_idx [1:0],
    output logic [31:0] wb_regfile_data [1:0],
    output logic        mt_commit_en [1:0], mt_commit_has_dest [1:0],
    output logic [4:0]  mt_commit_dest_reg [1:0],
    output logic [$clog2(`ROB_SZ)-1:0] mt_commit_dest_tag [1:0],
    output logic        retire_fire [1:0], retire_halt [1:0], retire_illegal [1:0],
    output logic        store_retire_en [1:0],
    output logic [$clog2(`ROB_SZ)-1:0] store_retire_rob_tag [1:0],
    
    input  logic        sq_empty,
    input  logic        sq_has_committed_stores,
    input  logic        dcache_store_pending,
    
    output logic        branch_flush_en,
    output logic [31:0] branch_flush_pc,
    
    output logic        bp_update_en,
    output logic [31:0] bp_update_pc,
    output logic        bp_actual_taken,
    output logic [31:0] bp_actual_target,
    
    output logic        bp_update_pred_taken,
    output logic [$clog2(`ROB_SZ)-1:0] bp_update_rob_tag
);

    // 【核心修复】：去掉 !sq_empty，只等待已提交的 Store 完成，避免被推测 Store 卡死！
    logic wfi_stall_0, wfi_stall_1;
    assign wfi_stall_0 = rob_retire_valid[0] && rob_retire_halt[0] && (sq_has_committed_stores || dcache_store_pending);
    assign wfi_stall_1 = rob_retire_valid[1] && rob_retire_halt[1] && (sq_has_committed_stores || dcache_store_pending);

    logic flush_from_0, flush_from_1;
    logic [31:0] flush_pc_0, flush_pc_1;

    logic structural_store_conflict;
    assign structural_store_conflict = rob_retire_is_store[0] && rob_retire_is_store[1];

    logic exception_in_0, exception_in_1;
    assign exception_in_0 = rob_retire_halt[0] || rob_retire_illegal[0];
    assign exception_in_1 = rob_retire_halt[1] || rob_retire_illegal[1];

    // Slot 0 fires iff its head is valid and not WFI-stalled. Slot 1 additionally
    // requires slot 0 to actually fire (in-order retire), slot 0 not to halt/trap
    // (Bug R1 fix: precise halt/exception boundary), and no structural/exception
    // block on slot 1.
    logic retire0_will_fire, retire1_will_fire;
    assign retire0_will_fire = rob_retire_valid[0] && !wfi_stall_0;
    assign retire1_will_fire = rob_retire_valid[1] && !wfi_stall_1 &&
                               retire0_will_fire && !exception_in_0 &&
                               !structural_store_conflict && !exception_in_1;

    always_comb begin
        flush_from_0 = 1'b0; flush_pc_0 = '0; flush_from_1 = 1'b0; flush_pc_1 = '0;
        if (retire0_will_fire) begin
            if (rob_retire_is_branch[0]) begin
                if ((rob_retire_branch_taken[0] != rob_retire_pred_taken[0]) || (rob_retire_branch_taken[0] && (rob_retire_branch_target[0] != rob_retire_pred_target[0]))) begin
                    flush_from_0 = 1'b1; flush_pc_0 = rob_retire_branch_taken[0] ? rob_retire_branch_target[0] : rob_retire_npc[0];
                end
            end else if (rob_retire_pred_taken[0]) begin flush_from_0 = 1'b1; flush_pc_0 = rob_retire_npc[0]; end
        end
        if (retire1_will_fire && !flush_from_0) begin
            if (rob_retire_is_branch[1]) begin
                if ((rob_retire_branch_taken[1] != rob_retire_pred_taken[1]) || (rob_retire_branch_taken[1] && (rob_retire_branch_target[1] != rob_retire_pred_target[1]))) begin
                    flush_from_1 = 1'b1; flush_pc_1 = rob_retire_branch_taken[1] ? rob_retire_branch_target[1] : rob_retire_npc[1];
                end
            end else if (rob_retire_pred_taken[1]) begin flush_from_1 = 1'b1; flush_pc_1 = rob_retire_npc[1]; end
        end
    end

    always_comb begin
        branch_flush_en = flush_from_0 | flush_from_1; 
        branch_flush_pc = flush_from_0 ? flush_pc_0 : flush_pc_1;
        
        retire_fire[0] = rob_retire_valid[0] && !wfi_stall_0; 
        rob_retire_en[0] = retire_fire[0]; 
        wb_regfile_en[0]   = retire_fire[0] && rob_retire_has_dest[0] && (rob_retire_dest_reg[0] != `ZERO_REG); 
        wb_regfile_idx[0]  = rob_retire_dest_reg[0]; wb_regfile_data[0] = rob_retire_value[0]; 
        mt_commit_en[0]       = retire_fire[0]; mt_commit_has_dest[0] = rob_retire_has_dest[0]; mt_commit_dest_reg[0] = rob_retire_dest_reg[0]; mt_commit_dest_tag[0] = rob_retire_dest_tag[0]; 
        retire_halt[0]    = retire_fire[0] && rob_retire_halt[0]; retire_illegal[0] = retire_fire[0] && rob_retire_illegal[0]; 
        store_retire_en[0]      = retire_fire[0] && rob_retire_is_store[0]; store_retire_rob_tag[0] = rob_retire_dest_tag[0];
        
        retire_fire[1] = rob_retire_valid[1] && !wfi_stall_1 && !flush_from_0 && retire_fire[0] && !exception_in_0 && !structural_store_conflict && !exception_in_1; 
        rob_retire_en[1] = retire_fire[1]; 
        wb_regfile_en[1]   = retire_fire[1] && rob_retire_has_dest[1] && (rob_retire_dest_reg[1] != `ZERO_REG); 
        wb_regfile_idx[1]  = rob_retire_dest_reg[1]; wb_regfile_data[1] = rob_retire_value[1]; 
        mt_commit_en[1]       = retire_fire[1]; mt_commit_has_dest[1] = rob_retire_has_dest[1]; mt_commit_dest_reg[1] = rob_retire_dest_reg[1]; mt_commit_dest_tag[1] = rob_retire_dest_tag[1]; 
        retire_halt[1]    = retire_fire[1] && rob_retire_halt[1]; retire_illegal[1] = retire_fire[1] && rob_retire_illegal[1]; 
        store_retire_en[1]      = retire_fire[1] && rob_retire_is_store[1]; store_retire_rob_tag[1] = rob_retire_dest_tag[1];
        
        // Bug R2 fix: if slot 1 triggers a mispredict flush (even when slot 0 was a
        // correctly-predicted branch), prioritize slot 1's tag/outcome so GHR & RAS
        // recover to slot 1 rather than slot 0!
        if (flush_from_1 && retire_fire[1] && rob_retire_is_branch[1]) begin
            bp_update_en     = 1'b1; bp_update_pc = rob_retire_npc[1] - 4; bp_actual_taken = rob_retire_branch_taken[1]; bp_actual_target = rob_retire_branch_target[1];
            bp_update_pred_taken = rob_retire_pred_taken[1]; bp_update_rob_tag = rob_retire_dest_tag[1];
        end else if (retire_fire[0] && rob_retire_is_branch[0]) begin 
            bp_update_en     = 1'b1; bp_update_pc = rob_retire_npc[0] - 4; bp_actual_taken = rob_retire_branch_taken[0]; bp_actual_target = rob_retire_branch_target[0]; 
            bp_update_pred_taken = rob_retire_pred_taken[0]; bp_update_rob_tag = rob_retire_dest_tag[0];
        end else if (retire_fire[1] && rob_retire_is_branch[1]) begin 
            bp_update_en     = 1'b1; bp_update_pc = rob_retire_npc[1] - 4; bp_actual_taken = rob_retire_branch_taken[1]; bp_actual_target = rob_retire_branch_target[1]; 
            bp_update_pred_taken = rob_retire_pred_taken[1]; bp_update_rob_tag = rob_retire_dest_tag[1];
        end else begin 
            bp_update_en     = 1'b0; bp_update_pc = '0; bp_actual_taken = 1'b0; bp_actual_target = '0; bp_update_pred_taken = 1'b0; bp_update_rob_tag = '0;
        end
    end
endmodule
