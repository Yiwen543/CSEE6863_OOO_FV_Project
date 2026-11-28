`include "verilog/sys_defs.svh"

// Formal harness for Rename + ROB + Regfile (P3, P4):
// Composes real map_table + rob + regfile + stage_id rename/dispatch logic,
// checking against an independent Golden Architectural Register File + Rename Map Reference!
// Covers:
//  - Intra-bundle RAW & WAW (slot 1 reads/overwrites slot 0's dest)
//  - x0 immutability
//  - ROB full/empty & circular wrap-around
//  - Simultaneous complete (dual CDB) + dispatch + retire
//  - Dual retire writing two distinct rd (both take effect!) and same non-zero rd (younger slot 1 wins!)
//  - Flush recovery (clears map_table & ROB, preserves committed architectural regfile)
module fv_rename_rob_wrap (
    input  logic        clock,
    input  logic        reset,
    input  logic        flush,

    input  logic        disp_v0, disp_v1,
    input  logic        disp_has_dest0, disp_has_dest1,
    input  logic [4:0]  disp_rd0, disp_rd1,
    input  logic [4:0]  disp_rs1_0, disp_rs2_0,
    input  logic [4:0]  disp_rs1_1, disp_rs2_1,

    input  logic        cdb0_valid, cdb1_valid,
    input  logic [3:0]  cdb0_tag, cdb1_tag,
    input  logic [31:0] cdb0_val, cdb1_val,

    input  logic        ret_allow_0, ret_allow_1,

    // Watched symbolic architectural register (1..31) for golden value tracking
    input  logic [4:0]  sym_watch_reg,

    output logic        env_ok,
    output logic        p4_x0_always_zero,
    output logic        p4_rob_count_matches_ptrs,
    output logic        p4_rename_matches_golden,
    output logic        p3_dual_retire_arch_reg_exact,
    output logic        c_intra_bundle_raw_waw,
    output logic        c_dual_retire_same_rd,
    output logic        c_dual_retire_diff_rd,
    output logic        c_rob_wraparound
);
    // Use real map_table, rob, regfile
    logic        mt_s1_m0, mt_s2_m0, mt_s1_m1, mt_s2_m1;
    logic [3:0]  mt_s1_t0, mt_s2_t0, mt_s1_t1, mt_s2_t1;
    logic        rob_full;
    logic [3:0]  rob_tail_tag;
    logic [3:0]  rob_tail_plus1;
    assign rob_tail_plus1 = rob_tail_tag + 4'd1;

    logic        rob_s1_r0, rob_s2_r0, rob_s1_r1, rob_s2_r1;
    logic [31:0] rob_s1_v0, rob_s2_v0, rob_s1_v1, rob_s2_v1;

    logic        rob_ret_en [1:0], rob_ret_valid [1:0], rob_ret_has_dest [1:0];
    logic [4:0]  rob_ret_dest_reg [1:0];
    INST         rob_ret_inst [1:0];
    logic [31:0] rob_ret_value [1:0], rob_ret_npc [1:0];
    logic        rob_ret_halt [1:0], rob_ret_illegal [1:0], rob_ret_is_store [1:0];
    logic        rob_ret_is_branch [1:0], rob_ret_branch_taken [1:0], rob_ret_pred_taken [1:0];
    logic [31:0] rob_ret_branch_target [1:0], rob_ret_pred_target [1:0];
    logic [3:0]  rob_ret_dest_tag [1:0];
    logic        comp_dbg_v [1:0];
    INST         comp_dbg_i [1:0];
    logic [31:0] comp_dbg_n [1:0];

    wire d0 = disp_v0 && !rob_full && !flush;
    wire d1 = disp_v1 && d0;

    wire ret0 = rob_ret_valid[0] && ret_allow_0 && !flush;
    wire ret1 = rob_ret_valid[1] && ret0 && ret_allow_1;
    assign rob_ret_en[0] = ret0;
    assign rob_ret_en[1] = ret1;

    wire wb_en0 = ret0 && rob_ret_has_dest[0] && (rob_ret_dest_reg[0] != 5'd0);
    wire wb_en1 = ret1 && rob_ret_has_dest[1] && (rob_ret_dest_reg[1] != 5'd0);

    logic        disp_en_arr [1:0], disp_hd_arr [1:0];
    logic [4:0]  disp_rd_arr [1:0];
    INST         disp_inst_arr [1:0];
    logic [31:0] disp_npc_arr [1:0];
    logic        z2 [1:0];
    logic [31:0] z32 [1:0];
    assign disp_en_arr[0] = d0;
    assign disp_en_arr[1] = d1;
    assign disp_hd_arr[0] = disp_has_dest0 && (disp_rd0 != 5'd0);
    assign disp_hd_arr[1] = disp_has_dest1 && (disp_rd1 != 5'd0);
    assign disp_rd_arr[0] = disp_hd_arr[0] ? disp_rd0 : 5'd0;
    assign disp_rd_arr[1] = disp_hd_arr[1] ? disp_rd1 : 5'd0;
    assign disp_inst_arr[0] = '0; assign disp_inst_arr[1] = '0;
    assign disp_npc_arr[0]  = '0; assign disp_npc_arr[1]  = '0;
    assign z2[0] = 1'b0; assign z2[1] = 1'b0;
    assign z32[0] = 32'd0; assign z32[1] = 32'd0;

    logic        cdb_v [1:0];
    logic [3:0]  cdb_t [1:0];
    logic [31:0] cdb_d [1:0];
    assign cdb_v[0] = cdb0_valid; assign cdb_v[1] = cdb1_valid;
    assign cdb_t[0] = cdb0_tag;   assign cdb_t[1] = cdb1_tag;
    assign cdb_d[0] = cdb0_val;   assign cdb_d[1] = cdb1_val;

    map_table u_mt (
        .clock(clock), .reset(reset), .flush(flush),
        .src1_reg_0(disp_rs1_0), .src2_reg_0(disp_rs2_0),
        .src1_reg_1(disp_rs1_1), .src2_reg_1(disp_rs2_1),
        .src1_mapped_0(mt_s1_m0), .src2_mapped_0(mt_s2_m0),
        .src1_mapped_1(mt_s1_m1), .src2_mapped_1(mt_s2_m1),
        .src1_tag_0(mt_s1_t0), .src2_tag_0(mt_s2_t0),
        .src1_tag_1(mt_s1_t1), .src2_tag_1(mt_s2_t1),
        .dispatch_en_0(d0), .dispatch_has_dest_0(disp_hd_arr[0]),
        .dispatch_dest_reg_0(disp_rd0), .dispatch_dest_tag_0(rob_tail_tag),
        .dispatch_en_1(d1), .dispatch_has_dest_1(disp_hd_arr[1]),
        .dispatch_dest_reg_1(disp_rd1), .dispatch_dest_tag_1(rob_tail_plus1),
        .commit_en_0(ret0), .commit_has_dest_0(rob_ret_has_dest[0]),
        .commit_dest_reg_0(rob_ret_dest_reg[0]), .commit_dest_tag_0(rob_ret_dest_tag[0]),
        .commit_en_1(ret1), .commit_has_dest_1(rob_ret_has_dest[1]),
        .commit_dest_reg_1(rob_ret_dest_reg[1]), .commit_dest_tag_1(rob_ret_dest_tag[1])
    );

    rob u_rob (
        .clock(clock), .reset(reset), .pipeline_flush(flush),
        .dispatch_en(disp_en_arr), .dispatch_has_dest(disp_hd_arr),
        .dispatch_dest_reg(disp_rd_arr), .dispatch_inst(disp_inst_arr),
        .dispatch_npc(disp_npc_arr),
        .dispatch_halt(z2), .dispatch_illegal(z2),
        .dispatch_is_branch(z2), .dispatch_is_store(z2),
        .dispatch_pred_taken(z2), .dispatch_pred_target(z32),
        .rob_full(rob_full), .tail_tag(rob_tail_tag),
        .src1_lookup_tag_0(mt_s1_t0), .src2_lookup_tag_0(mt_s2_t0),
        .src1_lookup_tag_1(mt_s1_t1), .src2_lookup_tag_1(mt_s2_t1),
        .src1_lookup_ready_0(rob_s1_r0), .src2_lookup_ready_0(rob_s2_r0),
        .src1_lookup_ready_1(rob_s1_r1), .src2_lookup_ready_1(rob_s2_r1),
        .src1_lookup_value_0(rob_s1_v0), .src2_lookup_value_0(rob_s2_v0),
        .src1_lookup_value_1(rob_s1_v1), .src2_lookup_value_1(rob_s2_v1),
        .complete_valid(cdb_v), .complete_tag(cdb_t), .complete_value(cdb_d),
        .complete_branch_taken(z2), .complete_branch_target(z32),
        .retire_en(rob_ret_en),
        .retire_valid(rob_ret_valid), .retire_has_dest(rob_ret_has_dest),
        .retire_dest_reg(rob_ret_dest_reg), .retire_inst(rob_ret_inst),
        .retire_value(rob_ret_value), .retire_npc(rob_ret_npc),
        .retire_halt(rob_ret_halt), .retire_illegal(rob_ret_illegal),
        .retire_is_store(rob_ret_is_store), .retire_is_branch(rob_ret_is_branch),
        .retire_branch_taken(rob_ret_branch_taken), .retire_branch_target(rob_ret_branch_target),
        .retire_pred_taken(rob_ret_pred_taken), .retire_pred_target(rob_ret_pred_target),
        .retire_dest_tag(rob_ret_dest_tag),
        .complete_dbg_valid(comp_dbg_v), .complete_dbg_inst(comp_dbg_i), .complete_dbg_npc(comp_dbg_n)
    );

    logic [31:0] rf_out_watch, rf_out_x0, rf_out_3, rf_out_4;
    logic [4:0]  watched_reg;

    regfile u_rf (
        .clock(clock),
        .reset(reset),
        .read_idx_1(watched_reg), .read_idx_2(5'd0),
        .read_idx_3(disp_rs1_0),  .read_idx_4(disp_rs1_1),
        .write_en_1(wb_en0), .write_idx_1(rob_ret_dest_reg[0]), .write_data_1(rob_ret_value[0]),
        .write_en_2(wb_en1), .write_idx_2(rob_ret_dest_reg[1]), .write_data_2(rob_ret_value[1]),
        .read_out_1(rf_out_watch), .read_out_2(rf_out_x0),
        .read_out_3(rf_out_3), .read_out_4(rf_out_4)
    );

    // Golden reference for ROB head/tail/count, watched_reg rename state, and watched_reg arch value
    logic        past_valid;
    logic [3:0]  g_head, g_tail;
    logic [4:0]  g_count;
    logic        g_watch_mapped;
    logic [3:0]  g_watch_tag;
    logic        g_watch_rf_init;
    logic [31:0] g_watch_rf_val;
    logic        g_wrapped;

    // Track which ROB slots are currently live & not yet completed (so CDB only completes live slots)
    logic [15:0] g_slot_live;
    logic [15:0] g_slot_ready;

    wire cdb0_ok = !cdb0_valid || (g_slot_live[cdb0_tag] && !g_slot_ready[cdb0_tag]);
    wire cdb1_ok = !cdb1_valid || (g_slot_live[cdb1_tag] && !g_slot_ready[cdb1_tag] && !(cdb0_valid && cdb0_tag == cdb1_tag));
    assign env_ok = cdb0_ok && cdb1_ok && (sym_watch_reg != 5'd0);

    // Golden expected read value of watched_reg (with same-cycle retire bypass, slot 1 > slot 0)
    wire [31:0] g_watch_rf_bypass =
        (wb_en1 && rob_ret_dest_reg[1] == watched_reg) ? rob_ret_value[1] :
        (wb_en0 && rob_ret_dest_reg[0] == watched_reg) ? rob_ret_value[0] :
        g_watch_rf_val;
    wire g_watch_rf_known = g_watch_rf_init ||
        (wb_en1 && rob_ret_dest_reg[1] == watched_reg) ||
        (wb_en0 && rob_ret_dest_reg[0] == watched_reg);

    always_ff @(posedge clock) begin
        if (reset) begin
            past_valid      <= 1'b0;
            watched_reg     <= sym_watch_reg;
            g_head          <= 4'd0;
            g_tail          <= 4'd0;
            g_count         <= 5'd0;
            g_watch_mapped  <= 1'b0;
            g_watch_tag     <= 4'd0;
            g_watch_rf_init <= 1'b0;
            g_watch_rf_val  <= 32'd0;
            g_slot_live     <= 16'b0;
            g_slot_ready    <= 16'b0;
            g_wrapped       <= 1'b0;
        end else if (flush) begin
            past_valid     <= 1'b1;
            g_head         <= 4'd0;
            g_tail         <= 4'd0;
            g_count        <= 5'd0;
            g_watch_mapped <= 1'b0;
            g_slot_live    <= 16'b0;
            g_slot_ready   <= 16'b0;
        end else begin
            past_valid <= 1'b1;

            // Golden arch regfile update on retire (slot 0 then slot 1 -> WAW slot 1 wins)
            if (wb_en0 && rob_ret_dest_reg[0] == watched_reg) begin
                g_watch_rf_val  <= rob_ret_value[0];
                g_watch_rf_init <= 1'b1;
            end
            if (wb_en1 && rob_ret_dest_reg[1] == watched_reg) begin
                g_watch_rf_val  <= rob_ret_value[1];
                g_watch_rf_init <= 1'b1;
            end

            // Golden map_table update for watched_reg: commit clears iff tag matches, then dispatch overwrites
            if (ret0 && rob_ret_has_dest[0] && (rob_ret_dest_reg[0] == watched_reg) &&
                g_watch_mapped && (g_watch_tag == rob_ret_dest_tag[0])) begin
                g_watch_mapped <= 1'b0;
            end
            if (ret1 && rob_ret_has_dest[1] && (rob_ret_dest_reg[1] == watched_reg) &&
                g_watch_mapped && (g_watch_tag == rob_ret_dest_tag[1])) begin
                g_watch_mapped <= 1'b0;
            end
            if (d0 && disp_hd_arr[0] && (disp_rd0 == watched_reg)) begin
                g_watch_mapped <= 1'b1;
                g_watch_tag    <= g_tail;
            end
            if (d1 && disp_hd_arr[1] && (disp_rd1 == watched_reg)) begin
                g_watch_mapped <= 1'b1;
                g_watch_tag    <= g_tail + 4'd1;
            end

            // Golden ROB slot tracking
            if (cdb0_valid) g_slot_ready[cdb0_tag] <= 1'b1;
            if (cdb1_valid) g_slot_ready[cdb1_tag] <= 1'b1;
            if (ret0) begin g_slot_live[g_head] <= 1'b0; g_slot_ready[g_head] <= 1'b0; end
            if (ret1) begin g_slot_live[g_head + 4'd1] <= 1'b0; g_slot_ready[g_head + 4'd1] <= 1'b0; end
            if (d0) begin g_slot_live[g_tail] <= 1'b1; g_slot_ready[g_tail] <= 1'b0; end
            if (d1) begin g_slot_live[g_tail + 4'd1] <= 1'b1; g_slot_ready[g_tail + 4'd1] <= 1'b0; end

            if (({1'b0, g_tail} + {4'b0, d0} + {4'b0, d1}) >= 5'd16) g_wrapped <= 1'b1;
            g_tail  <= g_tail  + {3'b0, d0} + {3'b0, d1};
            g_head  <= g_head  + {3'b0, ret0} + {3'b0, ret1};
            g_count <= g_count + {4'b0, d0} + {4'b0, d1} - {4'b0, ret0} - {4'b0, ret1};
        end
    end

    // Assertions
    assign p4_x0_always_zero = (rf_out_x0 == 32'd0) &&
                               (!(disp_rs1_0 == 5'd0) || !mt_s1_m0) &&
                               (!(disp_rs1_1 == 5'd0) || !mt_s1_m1);

    assign p4_rob_count_matches_ptrs = !past_valid || (
        (rob_tail_tag == g_tail) &&
        (rob_full == (g_count > 5'd14)) &&
        (!rob_ret_valid[0] || (rob_ret_dest_tag[0] == g_head)) &&
        (!rob_ret_valid[1] || (rob_ret_dest_tag[1] == (g_head + 4'd1)))
    );

    // Check map_table lookup on watched_reg (including intra-bundle RAW forwarding on slot 1!)
    wire slot1_raw_on_watch = d0 && disp_hd_arr[0] && (disp_rd0 == watched_reg);
    wire exp_s1_m1_watch    = slot1_raw_on_watch ? 1'b1 : g_watch_mapped;
    wire [3:0] exp_s1_t1_watch = slot1_raw_on_watch ? g_tail : g_watch_tag;

    assign p4_rename_matches_golden = !past_valid || (
        (!(disp_rs1_0 == watched_reg) || ((mt_s1_m0 == g_watch_mapped) && (!g_watch_mapped || mt_s1_t0 == g_watch_tag))) &&
        (!(disp_rs1_1 == watched_reg) || ((mt_s1_m1 == exp_s1_m1_watch) && (!exp_s1_m1_watch || mt_s1_t1 == exp_s1_t1_watch)))
    );

    // Check architectural regfile value on watched_reg (including dual-retire WAW!)
    assign p3_dual_retire_arch_reg_exact = !past_valid || !g_watch_rf_known || (rf_out_watch == g_watch_rf_bypass);

    // Covers
    assign c_intra_bundle_raw_waw = past_valid && d0 && d1 && disp_hd_arr[0] && disp_hd_arr[1] &&
                                    (disp_rd0 == watched_reg) && (disp_rd1 == watched_reg) && (disp_rs1_1 == watched_reg);
    assign c_dual_retire_same_rd  = past_valid && wb_en0 && wb_en1 && (rob_ret_dest_reg[0] == watched_reg) &&
                                    (rob_ret_dest_reg[1] == watched_reg) && (rob_ret_value[0] != rob_ret_value[1]);
    assign c_dual_retire_diff_rd  = past_valid && wb_en0 && wb_en1 && (rob_ret_dest_reg[0] != rob_ret_dest_reg[1]);
    assign c_rob_wraparound       = past_valid && g_wrapped;

endmodule
