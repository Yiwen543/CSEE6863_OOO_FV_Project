`include "verilog/sys_defs.svh"

// ====================================================================
// 2-Way Gshare Branch Predictor (BTB + 2-bit BHT + GHR)
// 【终极重构】：双端口读出，支持单周期预测两条指令！
// ====================================================================
module branch_predictor #(
    parameter TABLE_SIZE = 32
)(
    input  logic        clk,
    input  logic        reset,
    
    // =========================================================
    // 双发 Fetch 阶段接口
    // =========================================================
    input  logic [31:0] fetch_pc_0,
    input  logic [31:0] fetch_pc_1,
    input  logic        fetch_valid_0,
    input  logic        fetch_valid_1,
    input  logic        is_branch_inst_0,
    input  logic        is_branch_inst_1,
    
    output logic        pred_taken_0,
    output logic        pred_taken_1,
    output logic [31:0] pred_target_0,
    output logic [31:0] pred_target_1,
    output logic [`GHR_W-1:0] out_pred_ghr_0,
    output logic [`GHR_W-1:0] out_pred_ghr_1,

    // =========================================================
    // Retire 阶段接口 (用于更新 BHT/BTB 和恢复 GHR)
    // =========================================================
    input  logic        update_en,
    input  logic        flush,
    input  logic [31:0] update_pc,
    input  logic        actual_taken,
    input  logic [31:0] actual_target,
    input  logic        update_pred_taken,
    input  logic [`GHR_W-1:0] update_ghr
);
    localparam int IDX_BITS = `GHR_W; // $clog2(32) = 5
    localparam int TAG_BITS = 32 - 2 - IDX_BITS;

    logic [IDX_BITS-1:0] ghr;

    // 保证对第一条指令查表时用纯净的 ghr
    assign out_pred_ghr_0 = ghr;
    // 第二条指令查表时，如果前一条是分支，ghr 应该体现前一条的预测（为了时序这里简化处理）
    assign out_pred_ghr_1 = (fetch_valid_0 && is_branch_inst_0) ? {ghr[IDX_BITS-2:0], pred_taken_0} : ghr;

    logic                btb_valid [TABLE_SIZE-1:0];
    logic [TAG_BITS-1:0] btb_tag   [TABLE_SIZE-1:0];
    logic [31:0]         btb       [TABLE_SIZE-1:0];
    logic [1:0]          bht       [TABLE_SIZE-1:0];

    logic [IDX_BITS-1:0] fetch_idx_0, fetch_idx_1, update_idx;
    logic [TAG_BITS-1:0] fetch_tag_0, fetch_tag_1, update_tag;

    assign fetch_idx_0  = fetch_pc_0[IDX_BITS+1:2] ^ out_pred_ghr_0;
    assign fetch_tag_0  = fetch_pc_0[31:IDX_BITS+2];

    assign fetch_idx_1  = fetch_pc_1[IDX_BITS+1:2] ^ out_pred_ghr_1;
    assign fetch_tag_1  = fetch_pc_1[31:IDX_BITS+2];

    assign update_idx = update_pc[IDX_BITS+1:2] ^ update_ghr;
    assign update_tag = update_pc[31:IDX_BITS+2];

    // BTB alias guard: only raise pred_taken if the fetched instruction is
    // actually a branch. Without this, a non-branch whose (pc^ghr) maps onto
    // a stale BTB entry gets predicted taken, sending fetch down a wrong path.
    // Retire eventually catches the mispredict and flushes, but the wasted
    // fetch+dispatch cycles compound badly in tight loops (sort_search etc.).
    logic btb_hit_0, btb_hit_1;
    assign btb_hit_0 = btb_valid[fetch_idx_0] && (btb_tag[fetch_idx_0] == fetch_tag_0);
    assign pred_taken_0 = is_branch_inst_0 && btb_hit_0 && (bht[fetch_idx_0][1] == 1'b1);
    assign pred_target_0 = (is_branch_inst_0 && btb_hit_0) ? btb[fetch_idx_0] : 32'b0;

    assign btb_hit_1 = btb_valid[fetch_idx_1] && (btb_tag[fetch_idx_1] == fetch_tag_1);
    assign pred_taken_1 = is_branch_inst_1 && btb_hit_1 && (bht[fetch_idx_1][1] == 1'b1);
    assign pred_target_1 = (is_branch_inst_1 && btb_hit_1) ? btb[fetch_idx_1] : 32'b0;

    always_ff @(posedge clk) begin
        if (reset) begin
            ghr <= '0;
            for (int i=0; i<TABLE_SIZE; i++) begin
                bht[i]       <= 2'b01; // 默认弱不跳
                btb_valid[i] <= 1'b0;
                btb_tag[i]   <= '0;
                btb[i]       <= 32'b0;
            end
        end else begin
            // [GHR 维护] 优先处理异常恢复（包括方向预测正确但目标错误的 target mispredict flush），其次处理推测性更新
            if (update_en && (flush || (actual_taken != update_pred_taken))) begin
                ghr <= {update_ghr[IDX_BITS-2:0], actual_taken};
            end else if (fetch_valid_0 && is_branch_inst_0 && fetch_valid_1 && is_branch_inst_1 && !pred_taken_0) begin
                ghr <= {ghr[IDX_BITS-3:0], pred_taken_0, pred_taken_1};
            end else if (fetch_valid_0 && is_branch_inst_0) begin
                ghr <= {ghr[IDX_BITS-2:0], pred_taken_0};
            end else if (fetch_valid_1 && is_branch_inst_1) begin
                ghr <= {ghr[IDX_BITS-2:0], pred_taken_1};
            end

            // [BHT/BTB 更新] 单口写入即可
            if (update_en) begin
                if (actual_taken) begin
                    btb_valid[update_idx] <= 1'b1;
                    btb_tag[update_idx]   <= update_tag;
                    btb[update_idx]       <= actual_target;
                    if (bht[update_idx] != 2'b11) bht[update_idx] <= bht[update_idx] + 1'b1;
                end else begin
                    if (bht[update_idx] != 2'b00) bht[update_idx] <= bht[update_idx] - 1'b1;
                end
            end
        end
    end
endmodule
