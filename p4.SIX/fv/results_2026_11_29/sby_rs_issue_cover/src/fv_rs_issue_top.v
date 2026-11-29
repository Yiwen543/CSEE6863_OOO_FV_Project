module fv_rs_issue_top (
    input  wire        clock,
    input  wire        reset,
    input  wire        flush,
    input  wire        disp_en_0, disp_en_1,
    input  wire [3:0]  disp_tag_0, disp_tag_1,
    input  wire        disp_s1_rdy_0, disp_s2_rdy_0,
    input  wire        disp_s1_rdy_1, disp_s2_rdy_1,
    input  wire [3:0]  disp_s1_tag_0, disp_s2_tag_0,
    input  wire [3:0]  disp_s1_tag_1, disp_s2_tag_1,
    input  wire        cdb0_valid, cdb1_valid,
    input  wire [3:0]  cdb0_tag, cdb1_tag,
    input  wire [31:0] cdb0_val, cdb1_val,
    input  wire        ex_ready,
    input  wire        start_watch_slot0,
    input  wire        start_watch_slot1
);
    wire env_ok, p6_bounded_issue_8, p_no_double_issue_same_tag, c_watched_issued, c_waited_then_issued, c_starved_8_cycles;

    fv_rs_issue_wrap u_wrap (
        .clock(clock), .reset(reset), .flush(flush),
        .disp_en_0(disp_en_0), .disp_en_1(disp_en_1),
        .disp_tag_0(disp_tag_0), .disp_tag_1(disp_tag_1),
        .disp_s1_rdy_0(disp_s1_rdy_0), .disp_s2_rdy_0(disp_s2_rdy_0),
        .disp_s1_rdy_1(disp_s1_rdy_1), .disp_s2_rdy_1(disp_s2_rdy_1),
        .disp_s1_tag_0(disp_s1_tag_0), .disp_s2_tag_0(disp_s2_tag_0),
        .disp_s1_tag_1(disp_s1_tag_1), .disp_s2_tag_1(disp_s2_tag_1),
        .cdb0_valid(cdb0_valid), .cdb1_valid(cdb1_valid),
        .cdb0_tag(cdb0_tag), .cdb1_tag(cdb1_tag),
        .cdb0_val(cdb0_val), .cdb1_val(cdb1_val),
        .ex_ready(ex_ready),
        .start_watch_slot0(start_watch_slot0),
        .start_watch_slot1(start_watch_slot1),
        .env_ok(env_ok),
        .p6_bounded_issue_8(p6_bounded_issue_8),
        .p_no_double_issue_same_tag(p_no_double_issue_same_tag),
        .c_watched_issued(c_watched_issued),
        .c_waited_then_issued(c_waited_then_issued),
        .c_starved_8_cycles(c_starved_8_cycles)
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
            assert(p6_bounded_issue_8);
            assert(p_no_double_issue_same_tag);
            cover(c_watched_issued);
            cover(c_waited_then_issued);
        end
    end
`endif
endmodule
