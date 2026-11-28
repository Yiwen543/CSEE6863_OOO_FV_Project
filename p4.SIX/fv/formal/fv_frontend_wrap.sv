`include "verilog/sys_defs.svh"

// Formal harness for Frontend prediction & recovery (branch_predictor + ras)
// Checks:
//   * P5 / H2: BTB alias guard — non-branch never predicts taken
//   * F1: RAS recovery must only restore tos on flush/mispredict, NOT on every correctly-predicted branch retire!
//   * F2: GHR recovery on target mispredict (actual_taken==1 && update_pred_taken==1 && flush)
//         and RAS-override consistency on slot 0 RET
module fv_frontend_wrap (
    input  logic        clock,
    input  logic        reset,
    input  logic [31:0] fetch_pc_0,
    input  logic [31:0] inst_0,
    input  logic [31:0] inst_1,
    input  logic        valid_0,
    input  logic        valid_1,

    input  logic        bp_update_en,
    input  logic [31:0] bp_update_pc,
    input  logic        bp_actual_taken,
    input  logic [31:0] bp_actual_target,
    input  logic        bp_update_pred_taken,
    input  logic [4:0]  bp_update_ghr,
    input  logic        pipeline_flush,
    input  logic [4:0]  ras_update_tos,

    output logic        env_ok,
    output logic        p5_h2_nonbranch_never_taken,
    output logic        p5_ras_call_ret_match,
    output logic        p_f1_ras_not_corrupted_on_good_retire,
    output logic        p_f2_ghr_restored_on_target_mispred,
    output logic        c_btb_alias_blocked,
    output logic        c_ras_call_then_ret
);
    wire is_branch_0 = (inst_0[6:0] == 7'b1100011) || (inst_0[6:0] == 7'b1101111) || (inst_0[6:0] == 7'b1100111);
    wire is_branch_1 = (inst_1[6:0] == 7'b1100011) || (inst_1[6:0] == 7'b1101111) || (inst_1[6:0] == 7'b1100111);

    logic        pred_taken_0, pred_taken_1;
    logic [31:0] pred_target_0, pred_target_1;
    logic [4:0]  pred_ghr_0, pred_ghr_1;

    logic        ras_valid_0, ras_valid_1;
    logic [31:0] ras_target_0, ras_target_1;
    logic        is_call_0, is_call_1, is_ret_0, is_ret_1;
    logic signed [4:0] pred_tos_0, pred_tos_1;
    logic signed [4:0] ras_update_tos_s;
    assign ras_update_tos_s = ras_update_tos;

    branch_predictor u_bp (
        .clk(clock), .reset(reset),
        .fetch_pc_0(fetch_pc_0), .fetch_pc_1(fetch_pc_0 + 32'd4),
        .fetch_valid_0(valid_0), .fetch_valid_1(valid_1_ras),
        .is_branch_inst_0(is_branch_0), .is_branch_inst_1(is_branch_1),
        .pred_taken_0(pred_taken_0), .pred_taken_1(pred_taken_1),
        .pred_target_0(pred_target_0), .pred_target_1(pred_target_1),
        .out_pred_ghr_0(pred_ghr_0), .out_pred_ghr_1(pred_ghr_1),
        .update_en(bp_update_en), .flush(pipeline_flush), .update_pc(bp_update_pc),
        .actual_taken(bp_actual_taken), .actual_target(bp_actual_target),
        .update_pred_taken(bp_update_pred_taken), .update_ghr(bp_update_ghr)
    );

    wire pred_taken_0_final = (is_ret_0 && ras_valid_0) ? 1'b1 : pred_taken_0;
    wire valid_1_ras = valid_1 && !pred_taken_0_final;

    // Exact wiring as in current stage_fetch.sv:106 (before fix: update_en = bp_update_en)
    // After fix we'll also test stage_fetch directly!
    ras #(.DEPTH(`RAS_DEPTH)) u_ras (
        .clk(clock), .reset(reset),
        .inst_0(inst_0), .inst_1(inst_1),
        .pc_0(fetch_pc_0), .pc_1(fetch_pc_0 + 32'd4),
        .valid_0(valid_0), .valid_1(valid_1_ras),
        .ras_target_0(ras_target_0), .ras_target_1(ras_target_1),
        .ras_valid_0(ras_valid_0), .ras_valid_1(ras_valid_1),
        .is_call_0(is_call_0), .is_call_1(is_call_1),
        .is_ret_0(is_ret_0), .is_ret_1(is_ret_1),
        .pred_tos_0(pred_tos_0), .pred_tos_1(pred_tos_1),
`ifdef FIXED_FRONTEND
        .update_en(pipeline_flush),
`else
        .update_en(bp_update_en),
`endif
        .update_tos(ras_update_tos_s)
    );

    logic past_valid;
    logic prev_was_pure_call;
    logic [31:0] prev_call_ret_pc;
    logic prev_good_br_retire;
    logic signed [4:0] prev_tos_after_call;
    logic prev_target_mispred;
    logic [4:0] prev_expected_ghr;

    always_ff @(posedge clock) begin
        if (reset) begin
            past_valid          <= 1'b0;
            prev_was_pure_call  <= 1'b0;
            prev_call_ret_pc    <= '0;
            prev_good_br_retire <= 1'b0;
            prev_tos_after_call <= -5'sd1;
            prev_target_mispred <= 1'b0;
            prev_expected_ghr   <= '0;
        end else begin
            past_valid <= 1'b1;
            prev_was_pure_call  <= is_call_0 && !is_ret_0 && !valid_1_ras && !pipeline_flush;
            prev_call_ret_pc    <= fetch_pc_0 + 32'd4;
            prev_good_br_retire <= bp_update_en && !pipeline_flush;
            prev_tos_after_call <= (pred_tos_0 == -5'sd1) ? 5'sd0 : {1'b0, pred_tos_0[3:0] + 4'd1};
            prev_target_mispred <= bp_update_en && pipeline_flush && bp_actual_taken && bp_update_pred_taken;
            prev_expected_ghr   <= {bp_update_ghr[3:0], bp_actual_taken};
        end
    end

    // Legal fetch/retire assumptions
    assign env_ok = (fetch_pc_0[1:0] == 2'b00) &&
                    (!valid_1 || (valid_0 && !fetch_pc_0[2])) &&
                    (!pipeline_flush || bp_update_en);

    // P5 / H2: non-branch instruction NEVER predicted taken
    assign p5_h2_nonbranch_never_taken =
        (!valid_0 || is_branch_0 || !pred_taken_0_final) &&
        (!valid_1 || is_branch_1 || !pred_taken_1);

    // P5: After a CALL on cycle T (with no flush and no good-branch-retire collision in baseline),
    // a RET on cycle T+1 predicts exact PC+4
    assign p5_ras_call_ret_match = !past_valid || !(prev_was_pure_call && !prev_good_br_retire && is_ret_0) ||
                                   (ras_valid_0 && ras_target_0 == prev_call_ret_pc);

    // F1: A correctly-predicted branch retiring (!pipeline_flush) must NOT corrupt RAS tos after a CALL!
    assign p_f1_ras_not_corrupted_on_good_retire =
        !past_valid || !(prev_was_pure_call && prev_good_br_retire) ||
        (pred_tos_0 == prev_tos_after_call);

    // F2: On a target mispredict (actual_taken==1, update_pred_taken==1, pipeline_flush==1),
    // GHR must be restored to {bp_update_ghr[3:0], bp_actual_taken}!
    assign p_f2_ghr_restored_on_target_mispred =
        !past_valid || !prev_target_mispred || (pred_ghr_0 == prev_expected_ghr);

    assign c_btb_alias_blocked = past_valid && valid_0 && !is_branch_0 && !pred_taken_0;
    assign c_ras_call_then_ret = past_valid && prev_was_pure_call && is_ret_0 && ras_valid_0 && (ras_target_0 == prev_call_ret_pc);

endmodule
