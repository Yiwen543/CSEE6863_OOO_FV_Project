`include "verilog/sys_defs.svh"

// Cross-module formal integration harness for REAL stage_fetch.sv
// (instantiates real stage_fetch -> real icache + branch_predictor + ras).
// Verifies P5/H2, F1, F2, stall history freeze, slot-0 taken squash,
// and target-only mispredict recovery through next accepted fetch PC.
module fv_stage_fetch_wrap (
    input  logic        clock,
    input  logic        reset,

    input  logic        fetch_en,
    input  logic        redirect_valid,
    input  logic [31:0] redirect_target,

    input  logic        fetch_mem_grant,
    input  logic [3:0]  mem_response,
    input  logic [3:0]  mem_tag,
    input  logic [63:0] mem_data,

    input  logic        bp_update_en,
    input  logic [31:0] bp_update_pc,
    input  logic        bp_actual_taken,
    input  logic [31:0] bp_actual_target,
    input  logic        bp_update_pred_taken,
    input  logic [4:0]  bp_update_ghr,
    input  logic [4:0]  ras_update_tos,

    output logic        env_ok,
    output logic        p5_btb_alias_no_redirect,
    output logic        p5_slot0_taken_squashes_slot1,
    output logic        p5_stall_holds_pc_and_history,
    output logic        p5_target_mispred_recovers_all,
    output logic        p5_f1_good_retire_preserves_ras,
    output logic        c_true_btb_alias_blocked,
    output logic        c_target_only_mispred_recover_fetch,
    output logic        c_stall_freezes_ghr_ras,

    // Observable witness signals for trace extraction
    output logic        obs_pkt0_valid,
    output logic        obs_pkt1_valid,
    output logic [31:0] obs_pkt0_pc,
    output logic [31:0] obs_pkt0_inst,
    output logic        obs_pkt0_pred_taken,
    output logic [31:0] obs_pkt0_pred_target,
    output logic [4:0]  obs_pkt0_pred_ghr,
    output logic [4:0]  obs_pkt0_pred_tos,
    output logic        obs_btb_alias_trained
);

    FETCH_CTRL_PACKET    fetch_ctrl;
    FETCH_MEM_IN_PACKET  fetch_mem_in;
    FETCH_MEM_OUT_PACKET fetch_mem_out;
    FETCH_PACKET         fetch_pkt [1:0];

    always_comb begin
        fetch_ctrl = '0;
        fetch_ctrl.fetch_en        = fetch_en;
        fetch_ctrl.redirect_valid  = redirect_valid;
        fetch_ctrl.redirect_target = redirect_target;

        fetch_mem_in = '0;
        fetch_mem_in.response = mem_response;
        fetch_mem_in.tag      = mem_tag;
        fetch_mem_in.data     = mem_data;
    end

    stage_fetch dut (
        .clock               (clock),
        .reset               (reset),
        .fetch_ctrl          (fetch_ctrl),
        .fetch_mem_in        (fetch_mem_in),
        .fetch_mem_grant     (fetch_mem_grant),
        .bp_update_en        (bp_update_en),
        .bp_update_pc        (bp_update_pc),
        .bp_actual_taken     (bp_actual_taken),
        .bp_actual_target    (bp_actual_target),
        .bp_update_pred_taken(bp_update_pred_taken),
        .bp_update_ghr       (bp_update_ghr),
        .ras_update_tos      (ras_update_tos),
        .fetch_mem_out       (fetch_mem_out),
        .fetch_pkt           (fetch_pkt)
    );

    assign obs_pkt0_valid       = fetch_pkt[0].valid;
    assign obs_pkt1_valid       = fetch_pkt[1].valid;
    assign obs_pkt0_pc          = fetch_pkt[0].PC;
    assign obs_pkt0_inst        = fetch_pkt[0].inst.inst;
    assign obs_pkt0_pred_taken  = fetch_pkt[0].pred_taken;
    assign obs_pkt0_pred_target = fetch_pkt[0].pred_target;
    assign obs_pkt0_pred_ghr    = fetch_pkt[0].pred_ghr;
    assign obs_pkt0_pred_tos    = fetch_pkt[0].pred_tos;

    // Decode branch / call / ret on observable fetch_pkt outputs
    wire [6:0] op0 = fetch_pkt[0].inst.inst[6:0];
    wire [6:0] op1 = fetch_pkt[1].inst.inst[6:0];
    wire pkt0_is_br = (op0 == 7'b1100011) || (op0 == 7'b1101111) || (op0 == 7'b1100111);
    wire pkt1_is_br = (op1 == 7'b1100011) || (op1 == 7'b1101111) || (op1 == 7'b1100111);
    wire pkt0_is_pure_call = fetch_pkt[0].valid &&
                             ((op0 == 7'b1101111) || (op0 == 7'b1100111)) &&
                             (fetch_pkt[0].inst.inst[11:7] == 5'd1) &&
                             !((op0 == 7'b1100111) && (fetch_pkt[0].inst.inst[19:15] == 5'd1));

    // Shadow tracker for BTB training (purely from external bp_update_* inputs!)
    // Tracks one specific trained entry so we can cover a TRUE live BTB alias hit
    // where btb_valid[idx]==1, btb_tag[idx]==tag, and bht[idx]>=2'b10!
    logic        btb_sh_trained;
    logic [31:0] btb_sh_pc;
    logic [4:0]  btb_sh_ghr;
    logic [31:0] btb_sh_target;

    // Shadow state for cycle-to-cycle verification
    logic        past_valid;
    logic        prev_nonbr0_accepted;
    logic [31:0] prev_nonbr0_expected_pc;
    logic        prev_stalled;
    logic [31:0] prev_pc;
    logic [4:0]  prev_ghr;
    logic [4:0]  prev_tos;
    logic        prev_target_mispred;
    logic [31:0] prev_redir_target;
    logic [4:0]  prev_expect_ghr;
    logic [4:0]  prev_expect_tos;
    logic        await_redir_fetch;
    logic [31:0] await_redir_pc;
    logic        prev_call0_good_retire;
    logic [4:0]  prev_expect_call_tos;
    logic        saw_pred_taken_then_target_mispred;

    wire signed [4:0] tos0_s = fetch_pkt[0].pred_tos;
    wire [4:0] next_call_tos = (tos0_s == -5'sd1) ? 5'd0 : {1'b0, fetch_pkt[0].pred_tos[3:0] + 4'd1};

    // Upstream retire + memory contract assumptions:
    //  - 64KB aligned PCs/targets (addr[31:16]==0, addr[1:0]==0)
    //  - redirect_valid from retire implies bp_update_en (for branch mispredicts;
    //    we allow non-branch flush too when !bp_update_en, except target-only requires bp_update_en)
    //  - ras_update_tos in legal range [-1, 15]
    //  - mem_response != 0 only when fetch_mem_out.command == BUS_LOAD && fetch_mem_grant
    wire signed [4:0] ras_upd_s = ras_update_tos;
    wire bus_load_issued = (fetch_mem_out.command == BUS_LOAD) && fetch_mem_grant;
    assign env_ok =
        (redirect_target[31:16] == 16'b0) && (redirect_target[1:0] == 2'b00) &&
        (bp_update_pc[31:16] == 16'b0)    && (bp_update_pc[1:0] == 2'b00) &&
        (bp_actual_target[31:16] == 16'b0)&& (bp_actual_target[1:0] == 2'b00) &&
        (!redirect_valid || ((ras_upd_s >= -5'sd1) && (ras_upd_s <= 5'sd15))) &&
        ((mem_response == 4'd0) || bus_load_issued) &&
        ((mem_response == 4'd0) || (mem_tag != mem_response));

    wire stall_no_update = !redirect_valid && !bp_update_en && !fetch_pkt[0].valid;
    wire target_only_mispred_now = redirect_valid && bp_update_en && bp_actual_taken && bp_update_pred_taken;

    // Exact BTB alias condition on slot 0 (non-branch matching a trained taken BTB entry!)
    wire btb_idx_match = ((fetch_pkt[0].PC[6:2] ^ fetch_pkt[0].pred_ghr) == (btb_sh_pc[6:2] ^ btb_sh_ghr));
    wire btb_tag_match = (fetch_pkt[0].PC[31:7] == btb_sh_pc[31:7]);
    assign obs_btb_alias_trained = btb_sh_trained;

    always_ff @(posedge clock) begin
        if (reset) begin
            past_valid              <= 1'b0;
            btb_sh_trained          <= 1'b0;
            btb_sh_pc               <= 32'b0;
            btb_sh_ghr              <= 5'b0;
            btb_sh_target           <= 32'b0;
            prev_nonbr0_accepted    <= 1'b0;
            prev_nonbr0_expected_pc <= 32'b0;
            prev_stalled            <= 1'b0;
            prev_pc                 <= 32'b0;
            prev_ghr                <= 5'b0;
            prev_tos                <= 5'b11111;
            prev_target_mispred     <= 1'b0;
            prev_redir_target       <= 32'b0;
            prev_expect_ghr         <= 5'b0;
            prev_expect_tos         <= 5'b11111;
            await_redir_fetch       <= 1'b0;
            await_redir_pc          <= 32'b0;
            prev_call0_good_retire  <= 1'b0;
            prev_expect_call_tos    <= 5'b0;
            saw_pred_taken_then_target_mispred <= 1'b0;
        end else begin
            past_valid <= 1'b1;

            // Track a BTB entry trained taken (needs 2 taken updates from bht=2'b01 -> 2'b10 -> 2'b11,
            // actually 1 taken update from 2'b01 already sets bht=2'b10 so bht[1]==1!)
            if (bp_update_en && bp_actual_taken && (bp_actual_target != 32'b0)) begin
                btb_sh_trained <= 1'b1;
                btb_sh_pc      <= bp_update_pc;
                btb_sh_ghr     <= bp_update_ghr;
                btb_sh_target  <= bp_actual_target;
            end

            // Track sequential PC expectation when slot 0 is non-branch and slot 1 is not taken
            prev_nonbr0_accepted <= fetch_pkt[0].valid && !pkt0_is_br &&
                                    !(fetch_pkt[1].valid && fetch_pkt[1].pred_taken) &&
                                    !redirect_valid;
            prev_nonbr0_expected_pc <= fetch_pkt[1].valid ? (fetch_pkt[0].PC + 32'd8) : (fetch_pkt[0].PC + 32'd4);

            // Track stall freeze (when !fetch_pkt[0].valid and no redirect/bp_update)
            prev_stalled <= stall_no_update;
            prev_pc      <= fetch_pkt[0].PC;
            prev_ghr     <= fetch_pkt[0].pred_ghr;
            prev_tos     <= fetch_pkt[0].pred_tos;

            // Track target-only mispredict recovery
            prev_target_mispred <= target_only_mispred_now;
            prev_redir_target   <= redirect_target;
            prev_expect_ghr     <= {bp_update_ghr[3:0], bp_actual_taken};
            prev_expect_tos     <= ras_update_tos;

            if (target_only_mispred_now) begin
                await_redir_fetch <= 1'b1;
                await_redir_pc    <= redirect_target;
                if (btb_sh_trained && (redirect_target != btb_sh_target))
                    saw_pred_taken_then_target_mispred <= 1'b1;
            end else if (redirect_valid) begin
                await_redir_fetch <= 1'b0;
                saw_pred_taken_then_target_mispred <= 1'b0;
            end else if (fetch_pkt[0].valid) begin
                await_redir_fetch <= 1'b0;
            end

            // Track F1: pure CALL on slot 0 + good branch retire (!redirect_valid && bp_update_en)
            prev_call0_good_retire <= pkt0_is_pure_call && !fetch_pkt[1].valid &&
                                      bp_update_en && !redirect_valid;
            prev_expect_call_tos   <= next_call_tos;
        end
    end

    // =========================================================================
    // Safety Properties (Cross-Module stage_fetch + BP + RAS + icache)
    // =========================================================================

    // P5/H2: Non-branch instruction NEVER predicts taken, and next PC advances sequentially
    assign p5_btb_alias_no_redirect =
        (!fetch_pkt[0].valid || pkt0_is_br || !fetch_pkt[0].pred_taken) &&
        (!fetch_pkt[1].valid || pkt1_is_br || !fetch_pkt[1].pred_taken) &&
        (!past_valid || !prev_nonbr0_accepted || redirect_valid || (fetch_pkt[0].PC == prev_nonbr0_expected_pc));

    // Slot 0 taken (from BTB or RAS override) MUST squash slot 1 completely
    assign p5_slot0_taken_squashes_slot1 =
        !(fetch_pkt[0].valid && fetch_pkt[0].pred_taken) || !fetch_pkt[1].valid;

    // Frontend stall (!fetch_en or icache miss, with no retire update/redirect) holds PC, GHR, RAS TOS
    assign p5_stall_holds_pc_and_history =
        !past_valid || !prev_stalled || redirect_valid ||
        ((fetch_pkt[0].PC == prev_pc) &&
         (fetch_pkt[0].pred_ghr == prev_ghr) &&
         (fetch_pkt[0].pred_tos == prev_tos));

    // Target-only mispredict (actual_taken==1 && pred_taken==1 && redirect_valid==1) recovers:
    //  1) next-cycle PC == redirect_target, GHR == {update_ghr[3:0], 1}, TOS == ras_update_tos
    //  2) while awaiting redirected fetch (inductive invariant), fetch_pkt[0].PC == await_redir_pc
    assign p5_target_mispred_recovers_all =
        (!past_valid || !prev_target_mispred || redirect_valid ||
         ((fetch_pkt[0].PC == prev_redir_target) &&
          (fetch_pkt[0].pred_ghr == prev_expect_ghr) &&
          (fetch_pkt[0].pred_tos == prev_expect_tos))) &&
        (!await_redir_fetch || redirect_valid || (fetch_pkt[0].PC == await_redir_pc));

    // F1 across real stage_fetch wiring: good branch retire must NOT clobber RAS TOS
    assign p5_f1_good_retire_preserves_ras =
        !past_valid || !prev_call0_good_retire || redirect_valid ||
        (fetch_pkt[0].pred_tos == prev_expect_call_tos);

    // =========================================================================
    // Discriminative Cross-Module Covers
    // =========================================================================

    // Cover 1: TRUE BTB alias hit on a non-branch instruction!
    // BTB was trained taken (bht>=2'b10, btb_valid=1) for (btb_sh_pc, btb_sh_ghr),
    // and now a non-branch is fetched at the exact matching (PC, GHR), yet pred_taken==0!
    assign c_true_btb_alias_blocked =
        past_valid && btb_sh_trained &&
        fetch_pkt[0].valid && !pkt0_is_br &&
        btb_idx_match && btb_tag_match &&
        !fetch_pkt[0].pred_taken;

    // Cover 2: Target-only mispredict recovery completed through next accepted fetch!
    assign c_target_only_mispred_recover_fetch =
        past_valid && await_redir_fetch && saw_pred_taken_then_target_mispred &&
        fetch_pkt[0].valid && (fetch_pkt[0].PC == await_redir_pc) &&
        (await_redir_pc != 32'b0);

    // Cover 3: Frontend stall freezes GHR & RAS while holding a non-zero PC
    assign c_stall_freezes_ghr_ras =
        past_valid && prev_stalled && !redirect_valid &&
        (fetch_pkt[0].PC != 32'b0) && (fetch_pkt[0].pred_ghr == prev_ghr);

endmodule
