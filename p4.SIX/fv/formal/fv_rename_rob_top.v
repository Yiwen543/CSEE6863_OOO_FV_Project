module fv_rename_rob_top (
    input  wire        clock,
    input  wire        reset,
    input  wire        flush,
    input  wire        disp_v0, disp_v1,
    input  wire        disp_has_dest0, disp_has_dest1,
    input  wire [4:0]  disp_rd0, disp_rd1,
    input  wire [4:0]  disp_rs1_0, disp_rs2_0,
    input  wire [4:0]  disp_rs1_1, disp_rs2_1,
    input  wire        cdb0_valid, cdb1_valid,
    input  wire [3:0]  cdb0_tag, cdb1_tag,
    input  wire [31:0] cdb0_val, cdb1_val,
    input  wire        ret_allow_0, ret_allow_1,
    input  wire [4:0]  sym_watch_reg
);
    wire env_ok, p4_x0_always_zero, p4_rob_count_matches_ptrs, p4_rename_matches_golden, p3_dual_retire_arch_reg_exact;
    wire c_intra_bundle_raw_waw, c_dual_retire_same_rd, c_dual_retire_diff_rd, c_rob_wraparound;

    fv_rename_rob_wrap u_wrap (
        .clock(clock), .reset(reset), .flush(flush),
        .disp_v0(disp_v0), .disp_v1(disp_v1),
        .disp_has_dest0(disp_has_dest0), .disp_has_dest1(disp_has_dest1),
        .disp_rd0(disp_rd0), .disp_rd1(disp_rd1),
        .disp_rs1_0(disp_rs1_0), .disp_rs2_0(disp_rs2_0),
        .disp_rs1_1(disp_rs1_1), .disp_rs2_1(disp_rs2_1),
        .cdb0_valid(cdb0_valid), .cdb1_valid(cdb1_valid),
        .cdb0_tag(cdb0_tag), .cdb1_tag(cdb1_tag),
        .cdb0_val(cdb0_val), .cdb1_val(cdb1_val),
        .ret_allow_0(ret_allow_0), .ret_allow_1(ret_allow_1),
        .sym_watch_reg(sym_watch_reg),
        .env_ok(env_ok),
        .p4_x0_always_zero(p4_x0_always_zero),
        .p4_rob_count_matches_ptrs(p4_rob_count_matches_ptrs),
        .p4_rename_matches_golden(p4_rename_matches_golden),
        .p3_dual_retire_arch_reg_exact(p3_dual_retire_arch_reg_exact),
        .c_intra_bundle_raw_waw(c_intra_bundle_raw_waw),
        .c_dual_retire_same_rd(c_dual_retire_same_rd),
        .c_dual_retire_diff_rd(c_dual_retire_diff_rd),
        .c_rob_wraparound(c_rob_wraparound)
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
            assert(p4_x0_always_zero);
            assert(p4_rob_count_matches_ptrs);
            assert(p4_rename_matches_golden);
            assert(p3_dual_retire_arch_reg_exact);
            cover(c_intra_bundle_raw_waw);
            cover(c_dual_retire_same_rd);
            cover(c_dual_retire_diff_rd);
            cover(c_rob_wraparound);
        end
    end
`endif
endmodule
