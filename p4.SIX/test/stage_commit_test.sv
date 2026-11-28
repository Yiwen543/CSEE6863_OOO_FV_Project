`include "verilog/sys_defs.svh"

module stage_commit_test;
    logic        rob_commit_valid;
    logic        rob_commit_has_dest;
    logic [4:0]  rob_commit_dest_reg;
    logic [31:0] rob_commit_value;
    logic        rob_commit_halt;
    logic        rob_commit_illegal;
    logic [$clog2(`ROB_SZ)-1:0] rob_commit_dest_tag;

    logic        rob_commit_en;
    logic        wb_regfile_en;
    logic [4:0]  wb_regfile_idx;
    logic [31:0] wb_regfile_data;
    logic        mt_commit_en;
    logic        mt_commit_has_dest;
    logic [4:0]  mt_commit_dest_reg;
    logic [$clog2(`ROB_SZ)-1:0] mt_commit_dest_tag;
    logic        commit_fire;
    logic        commit_halt_out;
    logic        commit_illegal_out;

    stage_commit dut (
        .rob_commit_valid   (rob_commit_valid),
        .rob_commit_has_dest(rob_commit_has_dest),
        .rob_commit_dest_reg(rob_commit_dest_reg),
        .rob_commit_value   (rob_commit_value),
        .rob_commit_halt    (rob_commit_halt),
        .rob_commit_illegal (rob_commit_illegal),
        .rob_commit_dest_tag(rob_commit_dest_tag),
        .rob_commit_en      (rob_commit_en),
        .wb_regfile_en      (wb_regfile_en),
        .wb_regfile_idx     (wb_regfile_idx),
        .wb_regfile_data    (wb_regfile_data),
        .mt_commit_en       (mt_commit_en),
        .mt_commit_has_dest (mt_commit_has_dest),
        .mt_commit_dest_reg (mt_commit_dest_reg),
        .mt_commit_dest_tag (mt_commit_dest_tag),
        .commit_fire        (commit_fire),
        .commit_halt        (commit_halt_out),
        .commit_illegal     (commit_illegal_out)
    );

    initial begin
        rob_commit_valid    = 1'b0;
        rob_commit_has_dest = 1'b0;
        rob_commit_dest_reg = `ZERO_REG;
        rob_commit_value    = '0;
        rob_commit_halt     = 1'b0;
        rob_commit_illegal  = 1'b0;
        rob_commit_dest_tag = '0;

        #1;
        if (rob_commit_en || wb_regfile_en || mt_commit_en || commit_fire ||
            commit_halt_out || commit_illegal_out) begin
            $display("@@@ Incorrect: commit stage should stay idle when ROB head is invalid");
            $finish;
        end

        rob_commit_valid    = 1'b1;
        rob_commit_has_dest = 1'b1;
        rob_commit_dest_reg = 5'd10;
        rob_commit_value    = 32'h1234_5678;
        rob_commit_dest_tag = 4'd7;
        #1;
        if (!rob_commit_en || !wb_regfile_en || !mt_commit_en || !commit_fire ||
            wb_regfile_idx != 5'd10 || wb_regfile_data != 32'h1234_5678 ||
            !mt_commit_has_dest || mt_commit_dest_reg != 5'd10 ||
            mt_commit_dest_tag != 4'd7) begin
            $display("@@@ Incorrect: normal commit path failed");
            $finish;
        end

        rob_commit_has_dest = 1'b0;
        rob_commit_dest_reg = `ZERO_REG;
        rob_commit_halt     = 1'b1;
        #1;
        if (!rob_commit_en || wb_regfile_en || !mt_commit_en || !commit_halt_out) begin
            $display("@@@ Incorrect: no-destination or halt commit path failed");
            $finish;
        end

        rob_commit_halt    = 1'b0;
        rob_commit_illegal = 1'b1;
        #1;
        if (!commit_illegal_out) begin
            $display("@@@ Incorrect: illegal commit status failed");
            $finish;
        end

        $display("@@@ Passed");
        $finish;
    end
endmodule
