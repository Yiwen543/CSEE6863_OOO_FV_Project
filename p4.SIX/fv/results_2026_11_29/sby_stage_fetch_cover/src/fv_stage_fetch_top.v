module fv_stage_fetch_top (
    input  wire        clock,
    input  wire        reset,
    input  wire        fetch_en,
    input  wire        redirect_valid,
    input  wire [31:0] redirect_target,
    input  wire        fetch_mem_grant,
    input  wire [3:0]  mem_response,
    input  wire [3:0]  mem_tag,
    input  wire [63:0] mem_data,
    input  wire        bp_update_en,
    input  wire [31:0] bp_update_pc,
    input  wire        bp_actual_taken,
    input  wire [31:0] bp_actual_target,
    input  wire        bp_update_pred_taken,
    input  wire [4:0]  bp_update_ghr,
    input  wire [4:0]  ras_update_tos
);
    wire env_ok;
    wire p5_btb_alias_no_redirect, p5_slot0_taken_squashes_slot1;
    wire p5_stall_holds_pc_and_history, p5_target_mispred_recovers_all;
    wire p5_f1_good_retire_preserves_ras;
    wire c_true_btb_alias_blocked, c_target_only_mispred_recover_fetch, c_stall_freezes_ghr_ras;
    wire obs_pkt0_valid, obs_pkt1_valid, obs_pkt0_pred_taken, obs_btb_alias_trained;
    wire [31:0] obs_pkt0_pc, obs_pkt0_inst, obs_pkt0_pred_target;
    wire [4:0]  obs_pkt0_pred_ghr, obs_pkt0_pred_tos;

    fv_stage_fetch_wrap u_wrap (
        .clock(clock), .reset(reset),
        .fetch_en(fetch_en), .redirect_valid(redirect_valid), .redirect_target(redirect_target),
        .fetch_mem_grant(fetch_mem_grant), .mem_response(mem_response), .mem_tag(mem_tag), .mem_data(mem_data),
        .bp_update_en(bp_update_en), .bp_update_pc(bp_update_pc),
        .bp_actual_taken(bp_actual_taken), .bp_actual_target(bp_actual_target),
        .bp_update_pred_taken(bp_update_pred_taken), .bp_update_ghr(bp_update_ghr),
        .ras_update_tos(ras_update_tos),
        .env_ok(env_ok),
        .p5_btb_alias_no_redirect(p5_btb_alias_no_redirect),
        .p5_slot0_taken_squashes_slot1(p5_slot0_taken_squashes_slot1),
        .p5_stall_holds_pc_and_history(p5_stall_holds_pc_and_history),
        .p5_target_mispred_recovers_all(p5_target_mispred_recovers_all),
        .p5_f1_good_retire_preserves_ras(p5_f1_good_retire_preserves_ras),
        .c_true_btb_alias_blocked(c_true_btb_alias_blocked),
        .c_target_only_mispred_recover_fetch(c_target_only_mispred_recover_fetch),
        .c_stall_freezes_ghr_ras(c_stall_freezes_ghr_ras),
        .obs_pkt0_valid(obs_pkt0_valid), .obs_pkt1_valid(obs_pkt1_valid),
        .obs_pkt0_pc(obs_pkt0_pc), .obs_pkt0_inst(obs_pkt0_inst),
        .obs_pkt0_pred_taken(obs_pkt0_pred_taken), .obs_pkt0_pred_target(obs_pkt0_pred_target),
        .obs_pkt0_pred_ghr(obs_pkt0_pred_ghr), .obs_pkt0_pred_tos(obs_pkt0_pred_tos),
        .obs_btb_alias_trained(obs_btb_alias_trained)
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
            assert(p5_btb_alias_no_redirect);
            assert(p5_slot0_taken_squashes_slot1);
            assert(p5_stall_holds_pc_and_history);
            assert(p5_target_mispred_recovers_all);
            assert(p5_f1_good_retire_preserves_ras);

            cover(c_true_btb_alias_blocked);
            cover(c_target_only_mispred_recover_fetch);
            cover(c_stall_freezes_ghr_ras);
        end
    end
`endif
endmodule
