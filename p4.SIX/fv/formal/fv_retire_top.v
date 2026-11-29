module fv_retire_top (
    input  wire        clock,
    input  wire        reset,
    input  wire        flush,

    input  wire        rob_retire_valid_0, rob_retire_valid_1,
    input  wire        rob_retire_has_dest_0, rob_retire_has_dest_1,
    input  wire [4:0]  rob_retire_dest_reg_0, rob_retire_dest_reg_1,
    input  wire [31:0] rob_retire_value_0, rob_retire_value_1,
    input  wire [31:0] rob_retire_npc_0, rob_retire_npc_1,
    input  wire        rob_retire_halt_0, rob_retire_halt_1,
    input  wire        rob_retire_illegal_0, rob_retire_illegal_1,
    input  wire        rob_retire_is_store_0, rob_retire_is_store_1,
    input  wire [3:0]  rob_retire_dest_tag_0, rob_retire_dest_tag_1,
    input  wire [31:0] rob_retire_branch_target_0, rob_retire_branch_target_1,
    input  wire        rob_retire_is_branch_0, rob_retire_is_branch_1,
    input  wire        rob_retire_branch_taken_0, rob_retire_branch_taken_1,
    input  wire        rob_retire_pred_taken_0, rob_retire_pred_taken_1,
    input  wire [31:0] rob_retire_pred_target_0, rob_retire_pred_target_1,

    input  wire        sq_empty,
    input  wire        sq_has_committed_stores,
    input  wire        dcache_store_pending
);
    wire env_ok;
    wire p1_no_phantom_flush, p1_in_order_retire, p1_slot0_mispred_blocks_slot1;
    wire p1_no_dual_store, p1_x0_no_wb;
    wire p2_wfi_waits_committed, p2_wfi_not_blocked_by_spec_sq;
    wire p_r1_no_retire_after_halt0, p_r2_slot1_mispred_recovery;
    wire c_dual_retire, c_slot1_blocked_by_slot0, c_slot1_target_mispred_recovery;
    wire c_wfi_blocked_then_released, c_wfi_spec_sq_ok;

    fv_retire_wrap u_wrap (
        .clock(clock), .reset(reset), .flush(flush),
        .rob_retire_valid_0(rob_retire_valid_0), .rob_retire_valid_1(rob_retire_valid_1),
        .rob_retire_has_dest_0(rob_retire_has_dest_0), .rob_retire_has_dest_1(rob_retire_has_dest_1),
        .rob_retire_dest_reg_0(rob_retire_dest_reg_0), .rob_retire_dest_reg_1(rob_retire_dest_reg_1),
        .rob_retire_value_0(rob_retire_value_0), .rob_retire_value_1(rob_retire_value_1),
        .rob_retire_npc_0(rob_retire_npc_0), .rob_retire_npc_1(rob_retire_npc_1),
        .rob_retire_halt_0(rob_retire_halt_0), .rob_retire_halt_1(rob_retire_halt_1),
        .rob_retire_illegal_0(rob_retire_illegal_0), .rob_retire_illegal_1(rob_retire_illegal_1),
        .rob_retire_is_store_0(rob_retire_is_store_0), .rob_retire_is_store_1(rob_retire_is_store_1),
        .rob_retire_dest_tag_0(rob_retire_dest_tag_0), .rob_retire_dest_tag_1(rob_retire_dest_tag_1),
        .rob_retire_branch_target_0(rob_retire_branch_target_0), .rob_retire_branch_target_1(rob_retire_branch_target_1),
        .rob_retire_is_branch_0(rob_retire_is_branch_0), .rob_retire_is_branch_1(rob_retire_is_branch_1),
        .rob_retire_branch_taken_0(rob_retire_branch_taken_0), .rob_retire_branch_taken_1(rob_retire_branch_taken_1),
        .rob_retire_pred_taken_0(rob_retire_pred_taken_0), .rob_retire_pred_taken_1(rob_retire_pred_taken_1),
        .rob_retire_pred_target_0(rob_retire_pred_target_0), .rob_retire_pred_target_1(rob_retire_pred_target_1),
        .sq_empty(sq_empty),
        .sq_has_committed_stores(sq_has_committed_stores),
        .dcache_store_pending(dcache_store_pending),
        .env_ok(env_ok),
        .p1_no_phantom_flush(p1_no_phantom_flush),
        .p1_in_order_retire(p1_in_order_retire),
        .p1_slot0_mispred_blocks_slot1(p1_slot0_mispred_blocks_slot1),
        .p1_no_dual_store(p1_no_dual_store),
        .p1_x0_no_wb(p1_x0_no_wb),
        .p2_wfi_waits_committed(p2_wfi_waits_committed),
        .p2_wfi_not_blocked_by_spec_sq(p2_wfi_not_blocked_by_spec_sq),
        .p_r1_no_retire_after_halt0(p_r1_no_retire_after_halt0),
        .p_r2_slot1_mispred_recovery(p_r2_slot1_mispred_recovery),
        .c_dual_retire(c_dual_retire),
        .c_slot1_blocked_by_slot0(c_slot1_blocked_by_slot0),
        .c_slot1_target_mispred_recovery(c_slot1_target_mispred_recovery),
        .c_wfi_blocked_then_released(c_wfi_blocked_then_released),
        .c_wfi_spec_sq_ok(c_wfi_spec_sq_ok)
    );

`ifdef FORMAL
    reg f_init;
    initial f_init = 1'b1;
    always @(posedge clock) f_init <= 1'b0;

    always @(posedge clock) begin
        if (f_init) assume(reset);
        else        assume(!reset);
        assume(env_ok);
        if (!reset) begin
            assert(p1_no_phantom_flush);
            assert(p1_in_order_retire);
            assert(p1_slot0_mispred_blocks_slot1);
            assert(p1_no_dual_store);
            assert(p1_x0_no_wb);
            assert(p2_wfi_waits_committed);
            assert(p2_wfi_not_blocked_by_spec_sq);
            assert(p_r1_no_retire_after_halt0);
            assert(p_r2_slot1_mispred_recovery);

            cover(c_dual_retire);
            cover(c_slot1_blocked_by_slot0);
            cover(c_slot1_target_mispred_recovery);
            cover(c_wfi_blocked_then_released);
            cover(c_wfi_spec_sq_ok);
        end
    end
`endif
endmodule
