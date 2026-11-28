`include "verilog/sys_defs.svh"

module rs_test;
    logic clock, reset;

    logic        issue_en;
    ID_IS_PACKET issue_pkt;

    logic cdb_valid;
    logic [$clog2(`ROB_SZ)-1:0] cdb_tag;
    logic [31:0] cdb_value;

    logic rs_full;
    ID_IS_PACKET rs_table [`RS_SZ-1:0];

    logic issue_sel_en;
    logic [$clog2(`RS_SZ)-1:0] issue_idx;
    IS_EX_PACKET is_packet;
    logic ex_ready;

    `ifndef SYNTH
    rs #(.NUM_RS(`RS_SZ)) dut (
    `else
    rs dut (
    `endif
        .clock         (clock),
        .reset         (reset),
        .issue_en      (issue_en),
        .issue_pkt     (issue_pkt),
        .rs_full       (rs_full),
        .cdb_valid     (cdb_valid),
        .cdb_tag       (cdb_tag),
        .cdb_value     (cdb_value),
        .issue_clear_en(issue_sel_en),
        .issue_clear_idx(issue_idx),
        .rs_table      (rs_table)
    );

    stage_is stage_is_0 (
        .rs_table (rs_table),
        .cdb_valid(cdb_valid),
        .cdb_tag  (cdb_tag),
        .cdb_value(cdb_value),
        .ex_ready (ex_ready),
        .issue_en (issue_sel_en),
        .issue_idx(issue_idx),
        .is_packet(is_packet)
    );

    always #5 clock = ~clock;

    initial begin
        clock     = 1'b0;
        reset     = 1'b1;
        issue_en  = 1'b0;
        issue_pkt = '0;
        cdb_valid = 1'b0;
        cdb_tag   = '0;
        cdb_value = '0;
        ex_ready  = 1'b1;

        @(negedge clock);
        reset = 1'b0;

        issue_pkt           = '0;
        issue_pkt.valid     = 1'b1;
        issue_pkt.alu_func  = ALU_ADD;
        issue_pkt.dest_tag  = 10;
        issue_pkt.src1_ready = 1'b0;
        issue_pkt.src1_tag   = 4;
        issue_pkt.src2_ready = 1'b0;
        issue_pkt.src2_tag   = 5;

        issue_en = 1'b1;
        @(negedge clock);
        issue_en = 1'b0;

        if (issue_sel_en) begin
            $display("@@@ Incorrect: issued before operands are ready!");
            $finish;
        end

        cdb_valid = 1'b1;
        cdb_tag   = 4;
        cdb_value = 32'hAAAA;
        @(negedge clock);

        if (issue_sel_en) begin
            $display("@@@ Incorrect: issued with only one operand ready!");
            $finish;
        end

        cdb_tag   = 5;
        cdb_value = 32'hBBBB;
        @(negedge clock);
        cdb_valid = 1'b0;

        ex_ready = 1'b0;
        #1;
        if (issue_sel_en) begin
            $display("@@@ Incorrect: issued while EX was not ready!");
            $finish;
        end

        ex_ready = 1'b1;
        #1;
        if (issue_sel_en &&
            is_packet.dest_tag == 10 &&
            is_packet.rs1_value == 32'hAAAA &&
            is_packet.rs2_value == 32'hBBBB) begin
            $display("@@@Passed");
        end else begin
            $display("@@@ Incorrect: RS wakeup or stage_is issue logic failed!");
        end

        $finish;
    end
endmodule
