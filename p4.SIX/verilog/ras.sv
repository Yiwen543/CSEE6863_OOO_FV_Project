`include "verilog/sys_defs.svh"

// ====================================================================
// Return Address Stack (RAS) — dual-issue support
//
// CALL detection : JAL  rd==x1           → push PC+4
//                  JALR rd==x1           → push PC+4
// RET  detection : JALR rs1==x1          → pop, predict target
//
// Special case — JALR x1, x1, 0 (call-ret / coroutine swap):
//   Both rd==x1 AND rs1==x1.  Semantics: pop current top for prediction,
//   then push PC+4 in its place.  Net TOS pointer is unchanged when the
//   stack was non-empty; becomes 0 when the stack was empty.
//
// Dual-issue ordering: inst_0 is processed before inst_1.
// pred_tos_1 / ras_target_1 reflect the stack state AFTER inst_0's
// push/pop, so that inst_1's prediction is always consistent.
//
// Recovery: on branch mispredict, drive update_en=1 and update_tos with
// the pred_tos_X value that was saved alongside the mispredicted branch
// (same pattern as update_ghr in branch_predictor).
// ====================================================================
module ras #(
    parameter DEPTH = 16,
    parameter PTR_W = $clog2(DEPTH)   // as parameter so ports can use it
)(
    input  logic        clk,
    input  logic        reset,

    // ----------------------------------------------------------------
    // Fetch stage interface
    // ----------------------------------------------------------------
    input  logic [31:0]      inst_0,
    input  logic [31:0]      inst_1,
    input  logic [`XLEN-1:0] pc_0,
    input  logic [`XLEN-1:0] pc_1,
    input  logic             valid_0,
    input  logic             valid_1,   // must be gated with !pred_taken_0

    // Combinatorial predictions (use when is_ret_X is asserted)
    output logic [`XLEN-1:0] ras_target_0,
    output logic [`XLEN-1:0] ras_target_1,
    output logic             ras_valid_0,    // stack non-empty for inst_0
    output logic             ras_valid_1,    // stack non-empty for inst_1

    // Decoded call/ret flags for stage_fetch target selection
    output logic             is_call_0,
    output logic             is_call_1,
    output logic             is_ret_0,
    output logic             is_ret_1,

    // TOS snapshots — carry through pipeline for mispredict recovery.
    // pred_tos_0 : tos BEFORE inst_0's push/pop (save with inst_0).
    // pred_tos_1 : tos AFTER  inst_0's push/pop (save with inst_1).
    output logic signed [PTR_W:0] pred_tos_0,
    output logic signed [PTR_W:0] pred_tos_1,

    // ----------------------------------------------------------------
    // Recovery interface (driven by ROB/retire on branch mispredict)
    // Mirrors branch_predictor's update_en / update_ghr ports.
    // ----------------------------------------------------------------
    input  logic                  update_en,
    input  logic signed [PTR_W:0] update_tos
);
    // tos == -1 : empty.  Valid range 0 .. DEPTH-1.
    logic [`XLEN-1:0]      stack [DEPTH-1:0];
    logic signed [PTR_W:0] tos;

    // ----------------------------------------------------------------
    // Instruction decode
    // ----------------------------------------------------------------
    logic [6:0] op0,  op1;
    logic [4:0] rd0,  rd1;
    logic [4:0] rs10, rs11;

    assign op0  = inst_0[6:0];
    assign rd0  = inst_0[11:7];
    assign rs10 = inst_0[19:15];
    assign op1  = inst_1[6:0];
    assign rd1  = inst_1[11:7];
    assign rs11 = inst_1[19:15];

    // CALL: JAL/JALR with rd == x1  (push)
    assign is_call_0 = valid_0 && ((op0 == 7'b1101111 || op0 == 7'b1100111) && rd0 == 5'd1);
    assign is_call_1 = valid_1 && ((op1 == 7'b1101111 || op1 == 7'b1100111) && rd1 == 5'd1);

    // RET: JALR with rs1 == x1  (pop; rd may be x0 or x1)
    assign is_ret_0  = valid_0 &&  (op0 == 7'b1100111 && rs10 == 5'd1);
    assign is_ret_1  = valid_1 &&  (op1 == 7'b1100111 && rs11 == 5'd1);

    // ----------------------------------------------------------------
    // Wrap-around push helper
    //
    // For DEPTH a power of 2, truncating tos to PTR_W bits and adding 1
    // gives the correct ring-buffer next slot in ALL cases:
    //   tos == -1  (empty)  : tos[PTR_W-1:0] == DEPTH-1 → +1 wraps to 0
    //   tos == DEPTH-1 (full): tos[PTR_W-1:0] == DEPTH-1 → +1 wraps to 0
    //   otherwise           : plain increment
    // This means push always succeeds and the oldest entry is overwritten
    // when the stack is full, keeping the most-recent DEPTH addresses.
    // ----------------------------------------------------------------
    function automatic logic signed [PTR_W:0] push_tos(logic signed [PTR_W:0] t);
        return {1'b0, t[PTR_W-1:0] + 1'b1};
    endfunction

    // ----------------------------------------------------------------
    // Intermediate TOS after inst_0
    //
    //  call only  : push (wrap)  → push_tos(tos)
    //  ret  only  : pop          → tos - 1  (floor at -1)
    //  call + ret : pop-then-push → tos if non-empty, 0 if was empty
    //  neither    : unchanged
    // ----------------------------------------------------------------
    logic signed [PTR_W:0] tos_mid;
    always_comb begin
        if (is_call_0 && is_ret_0)
            tos_mid = (tos >= 0) ? tos : {(PTR_W+1){1'b0}};
        else if (is_call_0)
            tos_mid = push_tos(tos);
        else if (is_ret_0)
            tos_mid = (tos >= 0) ? tos - 1 : tos;
        else
            tos_mid = tos;
    end

    // Final TOS after inst_1 (same logic, relative to tos_mid)
    logic signed [PTR_W:0] tos_final;
    always_comb begin
        if (is_call_1 && is_ret_1)
            tos_final = (tos_mid >= 0) ? tos_mid : {(PTR_W+1){1'b0}};
        else if (is_call_1)
            tos_final = push_tos(tos_mid);
        else if (is_ret_1)
            tos_final = (tos_mid >= 0) ? tos_mid - 1 : tos_mid;
        else
            tos_final = tos_mid;
    end

    // ----------------------------------------------------------------
    // Combinatorial read — predictions available same cycle
    // ----------------------------------------------------------------
    assign ras_valid_0  = (tos >= 0);
    assign ras_target_0 = ras_valid_0 ? stack[tos[PTR_W-1:0]] : '0;

    assign ras_valid_1  = (tos_mid >= 0);
    assign ras_target_1 = ras_valid_1 ? stack[tos_mid[PTR_W-1:0]] : '0;

    // TOS snapshots — exposed so fetch_pkt can carry them to the ROB
    assign pred_tos_0 = tos;       // state before inst_0  (save with inst_0)
    assign pred_tos_1 = tos_mid;   // state before inst_1  (save with inst_1)

    // ----------------------------------------------------------------
    // Sequential update
    // ----------------------------------------------------------------
    always_ff @(posedge clk) begin
        if (reset) begin
            tos <= -1;
            for (int i = 0; i < DEPTH; i++)
                stack[i] <= '0;

        end else if (update_en) begin
            // Mispredict recovery: restore tos to the snapshot carried by
            // the mispredicted branch.  Stack contents are not restored —
            // stale entries are harmlessly overwritten by the next push.
            tos <= update_tos;

        end else begin
            // inst_0 write
            if (is_call_0 && is_ret_0) begin
                // call-ret: overwrite current top (or slot 0 if empty).
                // Suppress if inst_1 is also call-ret targeting the same slot
                // (tos_mid == tos when tos >= 0), so inst_1's write takes effect
                // as the sequentially later instruction.
                if (!(is_call_1 && is_ret_1 && tos >= 0))
                    stack[(tos >= 0) ? tos[PTR_W-1:0] : '0] <= pc_0 + 4;
            end else if (is_call_0) begin
                // pure call: wrap-around push, always succeeds
                stack[tos[PTR_W-1:0] + 1'b1] <= pc_0 + 4;
            end

            // inst_1 write (relative to tos_mid)
            if (is_call_1 && is_ret_1)
                stack[(tos_mid >= 0) ? tos_mid[PTR_W-1:0] : '0] <= pc_1 + 4;
            else if (is_call_1)
                stack[tos_mid[PTR_W-1:0] + 1'b1] <= pc_1 + 4;

            tos <= tos_final;
        end
    end

endmodule
