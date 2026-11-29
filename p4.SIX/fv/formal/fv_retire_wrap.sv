`include "verilog/sys_defs.svh"

module fv_retire_wrap (
    input  logic        clock,
    input  logic        reset,
    input  logic        flush,

    input  logic        rob_retire_valid_0, rob_retire_valid_1,
    input  logic        rob_retire_has_dest_0, rob_retire_has_dest_1,
    input  logic [4:0]  rob_retire_dest_reg_0, rob_retire_dest_reg_1,
    input  logic [31:0] rob_retire_value_0, rob_retire_value_1,
    input  logic [31:0] rob_retire_npc_0, rob_retire_npc_1,
    input  logic        rob_retire_halt_0, rob_retire_halt_1,
    input  logic        rob_retire_illegal_0, rob_retire_illegal_1,
    input  logic        rob_retire_is_store_0, rob_retire_is_store_1,
    input  logic [3:0]  rob_retire_dest_tag_0, rob_retire_dest_tag_1,
    input  logic [31:0] rob_retire_branch_target_0, rob_retire_branch_target_1,
    input  logic        rob_retire_is_branch_0, rob_retire_is_branch_1,
    input  logic        rob_retire_branch_taken_0, rob_retire_branch_taken_1,
    input  logic        rob_retire_pred_taken_0, rob_retire_pred_taken_1,
    input  logic [31:0] rob_retire_pred_target_0, rob_retire_pred_target_1,

    input  logic        sq_empty,
    input  logic        sq_has_committed_stores,
    input  logic        dcache_store_pending,

    output logic        env_ok,
    output logic        p1_no_phantom_flush,
    output logic        p1_in_order_retire,
    output logic        p1_slot0_mispred_blocks_slot1,
    output logic        p1_no_dual_store,
    output logic        p1_x0_no_wb,
    output logic        p2_wfi_waits_committed,
    output logic        p2_wfi_not_blocked_by_spec_sq,
    output logic        p_r1_no_retire_after_halt0,
    output logic        p_r2_slot1_mispred_recovery,
    output logic        c_dual_retire,
    output logic        c_slot1_blocked_by_slot0,
    output logic        c_slot1_target_mispred_recovery,
    output logic        c_wfi_blocked_then_released,
    output logic        c_wfi_spec_sq_ok
);

    logic        rob_retire_valid [1:0];
    logic        rob_retire_has_dest [1:0];
    logic [4:0]  rob_retire_dest_reg [1:0];
    logic [31:0] rob_retire_value [1:0];
    logic [31:0] rob_retire_npc [1:0];
    logic        rob_retire_halt [1:0];
    logic        rob_retire_illegal [1:0];
    logic        rob_retire_is_store [1:0];
    logic [3:0]  rob_retire_dest_tag [1:0];
    logic [31:0] rob_retire_branch_target [1:0];
    logic        rob_retire_is_branch [1:0];
    logic        rob_retire_branch_taken [1:0];
    logic        rob_retire_pred_taken [1:0];
    logic [31:0] rob_retire_pred_target [1:0];

    assign rob_retire_valid[0]         = rob_retire_valid_0;
    assign rob_retire_valid[1]         = rob_retire_valid_1;
    assign rob_retire_has_dest[0]      = rob_retire_has_dest_0;
    assign rob_retire_has_dest[1]      = rob_retire_has_dest_1;
    assign rob_retire_dest_reg[0]      = rob_retire_dest_reg_0;
    assign rob_retire_dest_reg[1]      = rob_retire_dest_reg_1;
    assign rob_retire_value[0]         = rob_retire_value_0;
    assign rob_retire_value[1]         = rob_retire_value_1;
    assign rob_retire_npc[0]           = rob_retire_npc_0;
    assign rob_retire_npc[1]           = rob_retire_npc_1;
    assign rob_retire_halt[0]          = rob_retire_halt_0;
    assign rob_retire_halt[1]          = rob_retire_halt_1;
    assign rob_retire_illegal[0]       = rob_retire_illegal_0;
    assign rob_retire_illegal[1]       = rob_retire_illegal_1;
    assign rob_retire_is_store[0]      = rob_retire_is_store_0;
    assign rob_retire_is_store[1]      = rob_retire_is_store_1;
    assign rob_retire_dest_tag[0]      = rob_retire_dest_tag_0;
    assign rob_retire_dest_tag[1]      = rob_retire_dest_tag_1;
    assign rob_retire_branch_target[0] = rob_retire_branch_target_0;
    assign rob_retire_branch_target[1] = rob_retire_branch_target_1;
    assign rob_retire_is_branch[0]     = rob_retire_is_branch_0;
    assign rob_retire_is_branch[1]     = rob_retire_is_branch_1;
    assign rob_retire_branch_taken[0]  = rob_retire_branch_taken_0;
    assign rob_retire_branch_taken[1]  = rob_retire_branch_taken_1;
    assign rob_retire_pred_taken[0]    = rob_retire_pred_taken_0;
    assign rob_retire_pred_taken[1]    = rob_retire_pred_taken_1;
    assign rob_retire_pred_target[0]   = rob_retire_pred_target_0;
    assign rob_retire_pred_target[1]   = rob_retire_pred_target_1;

    logic        rob_retire_en [1:0];
    logic        wb_regfile_en [1:0];
    logic [4:0]  wb_regfile_idx [1:0];
    logic [31:0] wb_regfile_data [1:0];
    logic        mt_commit_en [1:0], mt_commit_has_dest [1:0];
    logic [4:0]  mt_commit_dest_reg [1:0];
    logic [3:0]  mt_commit_dest_tag [1:0];
    logic        retire_fire [1:0], retire_halt [1:0], retire_illegal [1:0];
    logic        store_retire_en [1:0];
    logic [3:0]  store_retire_rob_tag [1:0];
    logic        branch_flush_en;
    logic [31:0] branch_flush_pc;
    logic        bp_update_en;
    logic [31:0] bp_update_pc;
    logic        bp_actual_taken;
    logic [31:0] bp_actual_target;
    logic        bp_update_pred_taken;
    logic [3:0]  bp_update_rob_tag;

    stage_retire dut (
        .clock(clock), .reset(reset), .flush(flush),
        .rob_retire_valid(rob_retire_valid),
        .rob_retire_has_dest(rob_retire_has_dest),
        .rob_retire_dest_reg(rob_retire_dest_reg),
        .rob_retire_value(rob_retire_value),
        .rob_retire_npc(rob_retire_npc),
        .rob_retire_halt(rob_retire_halt),
        .rob_retire_illegal(rob_retire_illegal),
        .rob_retire_is_store(rob_retire_is_store),
        .rob_retire_dest_tag(rob_retire_dest_tag),
        .rob_retire_branch_target(rob_retire_branch_target),
        .rob_retire_is_branch(rob_retire_is_branch),
        .rob_retire_branch_taken(rob_retire_branch_taken),
        .rob_retire_pred_taken(rob_retire_pred_taken),
        .rob_retire_pred_target(rob_retire_pred_target),
        .rob_retire_en(rob_retire_en),
        .wb_regfile_en(wb_regfile_en),
        .wb_regfile_idx(wb_regfile_idx),
        .wb_regfile_data(wb_regfile_data),
        .mt_commit_en(mt_commit_en),
        .mt_commit_has_dest(mt_commit_has_dest),
        .mt_commit_dest_reg(mt_commit_dest_reg),
        .mt_commit_dest_tag(mt_commit_dest_tag),
        .retire_fire(retire_fire),
        .retire_halt(retire_halt),
        .retire_illegal(retire_illegal),
        .store_retire_en(store_retire_en),
        .store_retire_rob_tag(store_retire_rob_tag),
        .sq_empty(sq_empty),
        .sq_has_committed_stores(sq_has_committed_stores),
        .dcache_store_pending(dcache_store_pending),
        .branch_flush_en(branch_flush_en),
        .branch_flush_pc(branch_flush_pc),
        .bp_update_en(bp_update_en),
        .bp_update_pc(bp_update_pc),
        .bp_actual_taken(bp_actual_taken),
        .bp_actual_target(bp_actual_target),
        .bp_update_pred_taken(bp_update_pred_taken),
        .bp_update_rob_tag(bp_update_rob_tag)
    );

    wire mis_0 = rob_retire_is_branch_0 ?
                 ((rob_retire_branch_taken_0 != rob_retire_pred_taken_0) ||
                  (rob_retire_branch_taken_0 && (rob_retire_branch_target_0 != rob_retire_pred_target_0)))
                 : rob_retire_pred_taken_0;

    wire mis_1 = rob_retire_is_branch_1 ?
                 ((rob_retire_branch_taken_1 != rob_retire_pred_taken_1) ||
                  (rob_retire_branch_taken_1 && (rob_retire_branch_target_1 != rob_retire_pred_target_1)))
                 : rob_retire_pred_taken_1;

    wire [31:0] expect_flush_pc_1 = rob_retire_branch_taken_1 ? rob_retire_branch_target_1 : rob_retire_npc_1;

    // Track 2-cycle WFI blocked -> released cover
    logic prev_wfi_blocked;
    wire wfi_blocked_now = rob_retire_valid_0 && rob_retire_halt_0 &&
                           (sq_has_committed_stores || dcache_store_pending) && !retire_halt[0];
    always_ff @(posedge clock) begin
        if (reset) prev_wfi_blocked <= 1'b0;
        else       prev_wfi_blocked <= wfi_blocked_now;
    end

    // Upstream interface contract from ROB / decoder / LSQ:
    //  - ROB head+1 tag is head+1 mod 16
    //  - halt/illegal are mutually exclusive with branch/store (decoder.sv)
    //  - sq_empty implies !sq_has_committed_stores (LSQ.sv)
    assign env_ok =
        (rob_retire_dest_tag_1 == (rob_retire_dest_tag_0 + 4'd1)) &&
        !(rob_retire_halt_0 && (rob_retire_is_branch_0 || rob_retire_is_store_0)) &&
        !(rob_retire_illegal_0 && (rob_retire_is_branch_0 || rob_retire_is_store_0)) &&
        !(rob_retire_halt_1 && (rob_retire_is_branch_1 || rob_retire_is_store_1)) &&
        !(rob_retire_illegal_1 && (rob_retire_is_branch_1 || rob_retire_is_store_1)) &&
        !(sq_empty && sq_has_committed_stores);

    // Safety assertions (all enabled unconditionally in fv_retire_top.v)
    assign p1_no_phantom_flush           = !branch_flush_en || (retire_fire[0] && mis_0) || (retire_fire[1] && mis_1);
    assign p1_in_order_retire            = !retire_fire[1] || retire_fire[0];
    assign p1_slot0_mispred_blocks_slot1 = !(retire_fire[0] && mis_0) || !retire_fire[1];
    assign p1_no_dual_store              = !(store_retire_en[0] && store_retire_en[1]);
    assign p1_x0_no_wb                   = !(wb_regfile_en[0] && wb_regfile_idx[0] == 5'd0) &&
                                           !(wb_regfile_en[1] && wb_regfile_idx[1] == 5'd0);
    assign p2_wfi_waits_committed        = !(retire_halt[0] && (sq_has_committed_stores || dcache_store_pending));
    assign p2_wfi_not_blocked_by_spec_sq = !(rob_retire_valid_0 && rob_retire_halt_0 &&
                                             !sq_empty && !sq_has_committed_stores && !dcache_store_pending) ||
                                           retire_halt[0];
    assign p_r1_no_retire_after_halt0    = !((retire_halt[0] || retire_illegal[0]) && retire_fire[1]);
    assign p_r2_slot1_mispred_recovery   = !(retire_fire[1] && rob_retire_is_branch_1 && mis_1) ||
                                           (branch_flush_en &&
                                            (branch_flush_pc == expect_flush_pc_1) &&
                                            bp_update_en &&
                                            (bp_update_rob_tag == rob_retire_dest_tag_1) &&
                                            (bp_update_pc == (rob_retire_npc_1 - 32'd4)) &&
                                            (bp_actual_taken == rob_retire_branch_taken_1) &&
                                            (bp_actual_target == rob_retire_branch_target_1) &&
                                            (bp_update_pred_taken == rob_retire_pred_taken_1));

    // Covers
    assign c_dual_retire                   = retire_fire[0] && retire_fire[1] && wb_regfile_en[0] && wb_regfile_en[1];
    assign c_slot1_blocked_by_slot0        = rob_retire_valid_0 && rob_retire_valid_1 &&
                                             ((retire_fire[0] && mis_0) || retire_halt[0] || retire_illegal[0]) &&
                                             !retire_fire[1];
    assign c_slot1_target_mispred_recovery = retire_fire[0] && rob_retire_is_branch_0 && !mis_0 &&
                                             retire_fire[1] && rob_retire_is_branch_1 &&
                                             rob_retire_branch_taken_1 && rob_retire_pred_taken_1 &&
                                             (rob_retire_branch_target_1 != rob_retire_pred_target_1) &&
                                             branch_flush_en && (branch_flush_pc == rob_retire_branch_target_1) &&
                                             (bp_update_rob_tag == rob_retire_dest_tag_1);
    assign c_wfi_blocked_then_released     = prev_wfi_blocked && retire_halt[0] &&
                                             !sq_has_committed_stores && !dcache_store_pending;
    assign c_wfi_spec_sq_ok                = retire_halt[0] && !sq_empty;

endmodule
