module fv_frontend_top (
    input  wire        clock,
    input  wire        reset,
    input  wire [31:0] fetch_pc_0,
    input  wire [31:0] inst_0,
    input  wire [31:0] inst_1,
    input  wire        valid_0,
    input  wire        valid_1,
    input  wire        bp_update_en,
    input  wire [31:0] bp_update_pc,
    input  wire        bp_actual_taken,
    input  wire [31:0] bp_actual_target,
    input  wire        bp_update_pred_taken,
    input  wire [4:0]  bp_update_ghr,
    input  wire        pipeline_flush,
    input  wire [4:0]  ras_update_tos
);
    wire env_ok;
    wire p5_h2_nonbranch_never_taken, p5_ras_call_ret_match;
    wire p_f1_ras_not_corrupted_on_good_retire, p_f2_ghr_restored_on_target_mispred;
    wire c_btb_alias_blocked, c_ras_call_then_ret;

    fv_frontend_wrap u_wrap (
        .clock(clock), .reset(reset),
        .fetch_pc_0(fetch_pc_0), .inst_0(inst_0), .inst_1(inst_1),
        .valid_0(valid_0), .valid_1(valid_1),
        .bp_update_en(bp_update_en), .bp_update_pc(bp_update_pc),
        .bp_actual_taken(bp_actual_taken), .bp_actual_target(bp_actual_target),
        .bp_update_pred_taken(bp_update_pred_taken), .bp_update_ghr(bp_update_ghr),
        .pipeline_flush(pipeline_flush), .ras_update_tos(ras_update_tos),
        .env_ok(env_ok),
        .p5_h2_nonbranch_never_taken(p5_h2_nonbranch_never_taken),
        .p5_ras_call_ret_match(p5_ras_call_ret_match),
        .p_f1_ras_not_corrupted_on_good_retire(p_f1_ras_not_corrupted_on_good_retire),
        .p_f2_ghr_restored_on_target_mispred(p_f2_ghr_restored_on_target_mispred),
        .c_btb_alias_blocked(c_btb_alias_blocked),
        .c_ras_call_then_ret(c_ras_call_then_ret)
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
            assert(p5_h2_nonbranch_never_taken);
            assert(p5_ras_call_ret_match);
`ifdef CHECK_F1
            assert(p_f1_ras_not_corrupted_on_good_retire);
`endif
`ifdef CHECK_F2
            assert(p_f2_ghr_restored_on_target_mispred);
`endif
            cover(c_btb_alias_blocked);
            cover(c_ras_call_then_ret);
        end
    end
`endif
endmodule
