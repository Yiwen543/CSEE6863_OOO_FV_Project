`include "verilog/sys_defs.svh"

// ====================================================================
// 取指阶段 (Fetch)
// ====================================================================
module stage_fetch (
    input  logic               clock, reset,
    input  FETCH_CTRL_PACKET   fetch_ctrl,
    input  FETCH_MEM_IN_PACKET fetch_mem_in,
    input  logic               fetch_mem_grant,

    input  logic               bp_update_en,
    input  logic [`XLEN-1:0]   bp_update_pc,
    input  logic               bp_actual_taken,
    input  logic [`XLEN-1:0]   bp_actual_target,
    input  logic               bp_update_pred_taken,
    input  logic [`GHR_W-1:0]  bp_update_ghr,

    // RAS recovery: driven by pipeline when branch mispredict is detected
    input  logic [`RAS_PTR_W:0] ras_update_tos,

    output FETCH_MEM_OUT_PACKET fetch_mem_out,
    output FETCH_PACKET         fetch_pkt [1:0]
);
    logic [`XLEN-1:0] fetch_pc, pc_reg, next_pc;
    logic [1:0]       proc2Imem_command;
    logic [`XLEN-1:0] proc2Imem_addr;
    logic [63:0]      icache_data_out;
    logic             icache_valid_out;

    // Branch predictor outputs (BTB + Gshare)
    logic        pred_taken_0, pred_taken_1;
    logic [31:0] pred_target_0, pred_target_1;
    logic [`GHR_W-1:0] pred_ghr_0, pred_ghr_1;

    // RAS outputs
    logic        ras_valid_0, ras_valid_1;
    logic [31:0] ras_target_0, ras_target_1;
    logic        is_call_0, is_call_1;
    logic        is_ret_0,  is_ret_1;
    logic signed [`RAS_PTR_W:0] pred_tos_0, pred_tos_1;

    // Final prediction signals (RAS overrides BTB for RET instructions)
    logic        pred_taken_0_final, pred_taken_1_final;
    logic [31:0] pred_target_0_final, pred_target_1_final;

    logic [31:0] inst_0, inst_1;
    logic        valid_0, valid_1;
    logic        is_branch_0, is_branch_1;
    logic        valid_1_ras; // valid_1 gated for RAS (suppressed when inst_0 redirects)

    assign fetch_pc = fetch_ctrl.redirect_valid ? fetch_ctrl.redirect_target : pc_reg;

    icache icache_0 (
        .clock             (clock), .reset             (reset),
        .Imem2proc_response(fetch_mem_in.response), .Imem2proc_data    (fetch_mem_in.data), .Imem2proc_tag     (fetch_mem_in.tag),
        .mem_grant         (fetch_mem_grant),
        .proc2Icache_addr  (fetch_pc), .proc2Imem_command (proc2Imem_command), .proc2Imem_addr    (proc2Imem_addr),
        .Icache_data_out   (icache_data_out), .Icache_valid_out  (icache_valid_out)
    );

    assign fetch_mem_out.command = BUS_COMMAND'(proc2Imem_command);
    assign fetch_mem_out.addr    = proc2Imem_addr;

    // 解析出两条指令（基于 64 位对齐）
    assign inst_0 = fetch_pc[2] ? icache_data_out[63:32] : icache_data_out[31:0];
    assign inst_1 = icache_data_out[63:32];

    assign valid_0 = fetch_ctrl.fetch_en && icache_valid_out && !fetch_ctrl.redirect_valid;
    assign valid_1 = valid_0 && !fetch_pc[2]; // 如果 pc 是 .4，说明下半句是坏的

    // 粗略判断分支用于推测性 GHR
    assign is_branch_0 = (inst_0[6:0] == 7'b1100011) || (inst_0[6:0] == 7'b1101111) || (inst_0[6:0] == 7'b1100111);
    assign is_branch_1 = (inst_1[6:0] == 7'b1100011) || (inst_1[6:0] == 7'b1101111) || (inst_1[6:0] == 7'b1100111);

    // Explicit signed wire avoids sv2v/Yosys port-signedness mismatch on ras_0.update_tos
    logic signed [`RAS_PTR_W:0] ras_update_tos_s;
    assign ras_update_tos_s = ras_update_tos;

    // RAS: valid_1 gated so neither RAS nor BP shifts inst_1 when inst_0 redirects fetch
    // (including when RAS overrides BTB for a RET in slot 0).
    assign valid_1_ras = valid_1 && !pred_taken_0_final;

    // 连线双端口 Gshare
    branch_predictor bp (
        .clk              (clock), .reset            (reset),
        .fetch_pc_0       (fetch_pc), .fetch_pc_1       (fetch_pc + 4),
        .fetch_valid_0    (valid_0), .fetch_valid_1    (valid_1_ras),
        .is_branch_inst_0 (is_branch_0), .is_branch_inst_1 (is_branch_1),
        .pred_taken_0     (pred_taken_0), .pred_taken_1     (pred_taken_1),
        .pred_target_0    (pred_target_0), .pred_target_1    (pred_target_1),
        .out_pred_ghr_0   (pred_ghr_0), .out_pred_ghr_1   (pred_ghr_1),

        .update_en        (bp_update_en), .flush            (fetch_ctrl.redirect_valid),
        .update_pc        (bp_update_pc),
        .actual_taken     (bp_actual_taken), .actual_target    (bp_actual_target),
        .update_pred_taken(bp_update_pred_taken), .update_ghr       (bp_update_ghr)
    );

    // Bug F1 fix: RAS recovery MUST only trigger on mispredict flush (fetch_ctrl.redirect_valid),
    // NOT on bp_update_en (which fires on every correctly-predicted branch retire and clobbers tos).
    ras #(.DEPTH(`RAS_DEPTH)) ras_0 (
        .clk          (clock),
        .reset        (reset),
        .inst_0       (inst_0),        .inst_1       (inst_1),
        .pc_0         (fetch_pc),      .pc_1         (fetch_pc + 4),
        .valid_0      (valid_0),       .valid_1      (valid_1_ras),
        .ras_target_0 (ras_target_0),  .ras_target_1 (ras_target_1),
        .ras_valid_0  (ras_valid_0),   .ras_valid_1  (ras_valid_1),
        .is_call_0    (is_call_0),     .is_call_1    (is_call_1),
        .is_ret_0     (is_ret_0),      .is_ret_1     (is_ret_1),
        .pred_tos_0   (pred_tos_0),    .pred_tos_1   (pred_tos_1),
        .update_en    (fetch_ctrl.redirect_valid),
        .update_tos   (ras_update_tos_s)
    );

    // RAS overrides BTB for RET instructions: we know the target and
    // we know it's unconditionally taken (JALR always redirects).
    assign pred_taken_0_final  = (is_ret_0 && ras_valid_0) ? 1'b1 : pred_taken_0;
    assign pred_target_0_final = (is_ret_0 && ras_valid_0) ? ras_target_0 : pred_target_0;

    assign pred_taken_1_final  = (is_ret_1 && ras_valid_1) ? 1'b1 : pred_taken_1;
    assign pred_target_1_final = (is_ret_1 && ras_valid_1) ? ras_target_1 : pred_target_1;

    // 计算下一个 PC (Next PC)
    always_comb begin
        if (valid_0 && pred_taken_0_final) begin
            next_pc = pred_target_0_final;
        end else if (valid_1 && pred_taken_1_final) begin
            next_pc = pred_target_1_final;
        end else if (valid_1) begin
            next_pc = fetch_pc + 8;
        end else begin
            next_pc = fetch_pc + 4;
        end
    end

    always_ff @(posedge clock) begin
        if (reset) begin
            pc_reg <= '0;
        end else if (fetch_ctrl.redirect_valid) begin
            pc_reg <= fetch_ctrl.redirect_target;
        end else if (fetch_ctrl.fetch_en && icache_valid_out) begin
            pc_reg <= next_pc;
        end
    end

    always_comb begin
        fetch_pkt[0] = '0; fetch_pkt[1] = '0;
        fetch_pkt[0].inst = `NOP; fetch_pkt[1].inst = `NOP;

        fetch_pkt[0].PC          = fetch_pc;
        fetch_pkt[0].NPC         = fetch_pc + 4;
        fetch_pkt[0].pred_taken  = pred_taken_0_final;
        fetch_pkt[0].pred_target = pred_target_0_final;
        fetch_pkt[0].pred_ghr    = pred_ghr_0;
        fetch_pkt[0].pred_tos    = pred_tos_0;

        if (valid_0) begin
            fetch_pkt[0].inst  = inst_0;
            fetch_pkt[0].valid = 1'b1;
        end

        fetch_pkt[1].PC          = fetch_pc + 4;
        fetch_pkt[1].NPC         = fetch_pc + 8;
        fetch_pkt[1].pred_taken  = pred_taken_1_final;
        fetch_pkt[1].pred_target = pred_target_1_final;
        fetch_pkt[1].pred_ghr    = pred_ghr_1;
        fetch_pkt[1].pred_tos    = pred_tos_1;

        if (valid_1 && !pred_taken_0_final) begin
            fetch_pkt[1].inst  = inst_1;
            fetch_pkt[1].valid = 1'b1;
        end
    end
endmodule
