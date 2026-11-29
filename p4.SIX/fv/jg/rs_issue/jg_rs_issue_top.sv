`include "verilog/sys_defs.svh"

// Minimal integration top wiring real rs.sv + stage_is.sv for JasperGold FPV (P6 / N1)
module jg_rs_issue_top (
    input  logic        clock,
    input  logic        reset,
    input  logic        flush,
    input  logic        issue_en_in [1:0],
    input  ID_IS_PACKET issue_pkt_in [1:0],
    output logic        rs_full,
    input  logic        complete_valid [1:0],
    input  logic [3:0]  complete_tag [1:0],
    input  logic [31:0] complete_value [1:0],
    input  logic        ex_ready,
    output logic        issue_en,
    output logic [2:0]  issue_idx,
    output IS_EX_PACKET is_packet
);
    ID_IS_PACKET        rs_table [`RS_SZ-1:0];
    logic [`RS_SZ-1:0]  rs_older [`RS_SZ-1:0];

    rs u_rs (
        .clock           (clock),
        .reset           (reset),
        .flush           (flush),
        .issue_en        (issue_en_in),
        .issue_pkt       (issue_pkt_in),
        .rs_full         (rs_full),
        .complete_valid  (complete_valid),
        .complete_tag    (complete_tag),
        .complete_value  (complete_value),
        .issue_clear_en  (issue_en),
        .issue_clear_idx (issue_idx),
        .rs_table        (rs_table),
        .rs_older        (rs_older)
    );

    stage_is u_is (
        .rs_table   (rs_table),
        .rs_older   (rs_older),
        .cdb_valid  (complete_valid[0]),
        .cdb_tag    (complete_tag[0]),
        .cdb_value  (complete_value[0]),
        .cdb1_valid (complete_valid[1]),
        .cdb1_tag   (complete_tag[1]),
        .cdb1_value (complete_value[1]),
        .ex_ready   (ex_ready),
        .issue_en   (issue_en),
        .issue_idx  (issue_idx),
        .is_packet  (is_packet)
    );
endmodule
