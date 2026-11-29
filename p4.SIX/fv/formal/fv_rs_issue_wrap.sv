`include "verilog/sys_defs.svh"

// Formal harness for RS + stage_is (P6 / N1):
// Tracks one specific ready, un-flushed instruction ("watched_inst") placed in RS.
// Under fair FU availability (ex_ready == 1 every cycle) and continuous competition
// from newly dispatched ready instructions:
// - Wait counter counts cycles watched_inst remains valid & ready in RS without grant.
// - In the baseline fixed-priority scan (stage_is.sv:37), watched_inst in slot >= 2
//   can starve past ANY bound K (e.g. K = 8 >= RS_SZ) when slots 0..1 are repeatedly refilled!
// - With oldest-first (age-based) issue selection, watched_inst MUST be granted within
//   at most RS_SZ cycles (bounded liveness => unbounded starvation freedom!).
module fv_rs_issue_wrap (
    input  logic        clock,
    input  logic        reset,
    input  logic        flush,

    input  logic        disp_en_0, disp_en_1,
    input  logic [3:0]  disp_tag_0, disp_tag_1,
    input  logic        disp_s1_rdy_0, disp_s2_rdy_0,
    input  logic        disp_s1_rdy_1, disp_s2_rdy_1,
    input  logic [3:0]  disp_s1_tag_0, disp_s2_tag_0,
    input  logic [3:0]  disp_s1_tag_1, disp_s2_tag_1,

    input  logic        cdb0_valid, cdb1_valid,
    input  logic [3:0]  cdb0_tag, cdb1_tag,
    input  logic [31:0] cdb0_val, cdb1_val,

    input  logic        ex_ready,
    input  logic        start_watch_slot0,
    input  logic        start_watch_slot1,

    output logic        env_ok,
    output logic        p6_bounded_issue_8,     // watched ready inst must issue within 8 ex_ready cycles
    output logic        p_no_double_issue_same_tag,
    output logic        c_watched_issued,
    output logic        c_waited_then_issued,
    output logic        c_starved_8_cycles
);
    logic        issue_en_in [1:0];
    ID_IS_PACKET issue_pkt_in [1:0];
    logic        rs_full;
    logic        complete_valid [1:0];
    logic [3:0]  complete_tag [1:0];
    logic [31:0] complete_value [1:0];
    logic        issue_en;
    logic [2:0]  issue_idx;
    ID_IS_PACKET rs_table [`RS_SZ-1:0];
    logic [`RS_SZ-1:0] rs_older [`RS_SZ-1:0];
    IS_EX_PACKET is_packet;

    assign issue_en_in[0] = disp_en_0;
    assign issue_en_in[1] = disp_en_1;
    assign complete_valid[0] = cdb0_valid;
    assign complete_valid[1] = cdb1_valid;
    assign complete_tag[0]   = cdb0_tag;
    assign complete_tag[1]   = cdb1_tag;
    assign complete_value[0] = cdb0_val;
    assign complete_value[1] = cdb1_val;

    always_comb begin
        issue_pkt_in[0] = '0;
        issue_pkt_in[0].valid      = disp_en_0;
        issue_pkt_in[0].dest_tag   = disp_tag_0;
        issue_pkt_in[0].src1_ready = disp_s1_rdy_0;
        issue_pkt_in[0].src1_tag   = disp_s1_tag_0;
        issue_pkt_in[0].src2_ready = disp_s2_rdy_0;
        issue_pkt_in[0].src2_tag   = disp_s2_tag_0;

        issue_pkt_in[1] = '0;
        issue_pkt_in[1].valid      = disp_en_1;
        issue_pkt_in[1].dest_tag   = disp_tag_1;
        issue_pkt_in[1].src1_ready = disp_s1_rdy_1;
        issue_pkt_in[1].src1_tag   = disp_s1_tag_1;
        issue_pkt_in[1].src2_ready = disp_s2_rdy_1;
        issue_pkt_in[1].src2_tag   = disp_s2_tag_1;
    end

    rs u_rs (
        .clock(clock), .reset(reset), .flush(flush),
        .issue_en(issue_en_in), .issue_pkt(issue_pkt_in),
        .rs_full(rs_full),
        .complete_valid(complete_valid), .complete_tag(complete_tag), .complete_value(complete_value),
        .issue_clear_en(issue_en), .issue_clear_idx(issue_idx),
        .rs_table(rs_table),
        .rs_older(rs_older)
    );

    stage_is u_is (
        .rs_table(rs_table),
        .rs_older(rs_older),
        .cdb_valid(cdb0_valid), .cdb_tag(cdb0_tag), .cdb_value(cdb0_val),
        .cdb1_valid(cdb1_valid), .cdb1_tag(cdb1_tag), .cdb1_value(cdb1_val),
        .ex_ready(ex_ready),
        .issue_en(issue_en), .issue_idx(issue_idx), .is_packet(is_packet)
    );

    // Track one specific ready instruction (unique tag = 4'hF) after dispatch
    logic       past_valid;
    logic       watch_active;
    logic [4:0] wait_ex_ready_cnt;
    logic       watch_already_issued;

    wire watch_disp_0 = disp_en_0 && start_watch_slot0 && !watch_active && !watch_already_issued &&
                        disp_s1_rdy_0 && disp_s2_rdy_0 && (disp_tag_0 == 4'hF);
    wire watch_disp_1 = disp_en_1 && start_watch_slot1 && !watch_disp_0 && !watch_active && !watch_already_issued &&
                        disp_s1_rdy_1 && disp_s2_rdy_1 && (disp_tag_1 == 4'hF);
    wire watch_granted = watch_active && issue_en && (is_packet.dest_tag == 4'hF);

    // Legal dispatch assumptions:
    // - Never dispatch when rs_full or flush
    // - disp_en_1 requires disp_en_0 (in-order bundle)
    // - Tag 4'hF is reserved uniquely for the single watched instruction
    wire disp_ok = (!disp_en_0 && !disp_en_1) || (!rs_full && !flush);
    wire bundle_ok = !disp_en_1 || disp_en_0;
    wire tag_unique_ok =
        (!disp_en_0 || (disp_tag_0 != 4'hF) || watch_disp_0) &&
        (!disp_en_1 || (disp_tag_1 != 4'hF) || watch_disp_1);

    assign env_ok = disp_ok && bundle_ok && tag_unique_ok;

    always_ff @(posedge clock) begin
        if (reset || flush) begin
            past_valid           <= !reset;
            watch_active         <= 1'b0;
            wait_ex_ready_cnt    <= 5'd0;
            watch_already_issued <= 1'b0;
        end else begin
            past_valid <= 1'b1;
            if (watch_disp_0 || watch_disp_1) begin
                watch_active      <= 1'b1;
                wait_ex_ready_cnt <= 5'd0;
            end else if (watch_granted) begin
                watch_active         <= 1'b0;
                watch_already_issued <= 1'b1;
            end else if (watch_active && ex_ready) begin
                if (wait_ex_ready_cnt < 5'd31)
                    wait_ex_ready_cnt <= wait_ex_ready_cnt + 5'd1;
            end
        end
    end

    // Under oldest-first scheduling in an 8-entry RS, once watched_inst is in RS and ready,
    // at most RS_SZ-1 = 7 older instructions can issue before it, so it MUST issue by wait_cnt == 8!
    assign p6_bounded_issue_8        = !past_valid || !(watch_active && (wait_ex_ready_cnt >= 5'd8));
    assign p_no_double_issue_same_tag = !past_valid || !(watch_already_issued && issue_en && (is_packet.dest_tag == 4'hF));
    assign c_watched_issued          = past_valid && watch_granted;
    assign c_waited_then_issued      = past_valid && watch_granted && (wait_ex_ready_cnt >= 5'd3);
    assign c_starved_8_cycles        = past_valid && watch_active && (wait_ex_ready_cnt >= 5'd8);

endmodule
