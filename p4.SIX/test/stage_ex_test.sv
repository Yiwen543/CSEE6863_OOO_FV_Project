`include "verilog/sys_defs.svh"
`include "verilog/ISA.svh"

module stage_ex_test;
    logic           clock, reset;
    logic           ex_ready;
    IS_EX_PACKET    ex_input;
    EX_CDB_PACKET   cdb_output;
    EX_LSQ_PACKET   ex_lsq_pkt;

    logic [31:0] expected_mult_result;

    function automatic INST make_b_inst(
        input logic [2:0] funct3,
        input logic [12:0] imm
    );
        INST tmp;
        begin
            tmp.inst     = 32'b0;
            tmp.b.of     = imm[12];
            tmp.b.s      = imm[10:5];
            tmp.b.rs2    = 5'd0;
            tmp.b.rs1    = 5'd0;
            tmp.b.funct3 = funct3;
            tmp.b.et     = imm[4:1];
            tmp.b.f      = imm[11];
            tmp.b.opcode = `RV32_BRANCH;
            return tmp;
        end
    endfunction

    function automatic INST make_i_inst(
        input logic [6:0] opcode,
        input logic [2:0] funct3,
        input logic [11:0] imm
    );
        INST tmp;
        begin
            tmp.inst      = 32'b0;
            tmp.i.imm     = imm;
            tmp.i.rs1     = 5'd0;
            tmp.i.funct3  = funct3;
            tmp.i.rd      = 5'd0;
            tmp.i.opcode  = opcode;
            return tmp;
        end
    endfunction

    `ifndef SYNTH
    stage_ex dut (
    `else
    stage_ex dut (
    `endif
        .clock     (clock),
        .reset     (reset),
        .flush     (1'b0),
        .ex_input  (ex_input),
        .ex_ready  (ex_ready),
        .cdb_output(cdb_output),
        .ex_lsq_pkt(ex_lsq_pkt)
    );

    always #5 clock = ~clock;

    task automatic clear_input;
        begin
            ex_input = '0;
        end
    endtask

    initial begin
        clock = 1'b0;
        reset = 1'b1;
        clear_input();
        expected_mult_result = 32'hffff_ffeb;

        @(negedge clock);
        reset = 1'b0;

        // 1. Basic ALU path: 5 + 7 = 12
        ex_input.valid      = 1'b1;
        ex_input.rs1_value  = 32'd5;
        ex_input.rs2_value  = 32'd7;
        ex_input.opa_select = OPA_IS_RS1;
        ex_input.opb_select = OPB_IS_RS2;
        ex_input.alu_func   = ALU_ADD;
        ex_input.dest_tag   = 4'd3;
        #1;
        if (!cdb_output.valid || !cdb_output.done || cdb_output.result != 32'd12 ||
            cdb_output.dest_tag != 4'd3 || cdb_output.branch_taken) begin
            $display("@@@ Incorrect: ALU add path failed");
            $finish;
        end
        clear_input();

        // 2. Conditional branch path: BEQ taken to PC + 16
        ex_input.valid       = 1'b1;
        ex_input.inst        = make_b_inst(3'b000, 13'd16);
        ex_input.PC          = 32'h100;
        ex_input.NPC         = 32'h104;
        ex_input.rs1_value   = 32'd9;
        ex_input.rs2_value   = 32'd9;
        ex_input.opa_select  = OPA_IS_PC;
        ex_input.opb_select  = OPB_IS_B_IMM;
        ex_input.alu_func    = ALU_ADD;
        ex_input.cond_branch = 1'b1;
        ex_input.dest_tag    = 4'd4;
        #1;
        if (!cdb_output.valid || !cdb_output.branch_taken || cdb_output.branch_target != 32'h110) begin
            $display("@@@ Incorrect: conditional branch path failed");
            $finish;
        end
        clear_input();

        // 3. JALR path: result should be NPC, target should clear bit 0
        ex_input.valid         = 1'b1;
        ex_input.inst          = make_i_inst(`RV32_JALR_OP, 3'b000, 12'd12);
        ex_input.PC            = 32'h200;
        ex_input.NPC           = 32'h204;
        ex_input.rs1_value     = 32'h301;
        ex_input.opa_select    = OPA_IS_RS1;
        ex_input.opb_select    = OPB_IS_I_IMM;
        ex_input.alu_func      = ALU_ADD;
        ex_input.uncond_branch = 1'b1;
        ex_input.dest_tag      = 4'd5;
        #1;
        if (!cdb_output.valid || !cdb_output.branch_taken || cdb_output.result != 32'h204 ||
            cdb_output.branch_target != 32'h30c) begin
            $display("@@@ Incorrect: JALR path failed");
            $finish;
        end
        clear_input();

        // 4. MUL path: signed low 32 bits of (-3) * 7 = 0xffff_ffeb
        @(negedge clock);
        ex_input.valid      = 1'b1;
        ex_input.rs1_value  = 32'hffff_fffd;
        ex_input.rs2_value  = 32'd7;
        ex_input.opa_select = OPA_IS_RS1;
        ex_input.opb_select = OPB_IS_RS2;
        ex_input.alu_func   = ALU_MUL;
        ex_input.dest_tag   = 4'd6;

        @(negedge clock);
        ex_input.valid = 1'b0;

        if (ex_ready) begin
            $display("@@@ Incorrect: EX should be busy while multiply is in flight");
            $finish;
        end

        repeat (`MULT_STAGES + 2) begin
            @(negedge clock);
            if (cdb_output.valid) begin
                if (!cdb_output.done || cdb_output.dest_tag != 4'd6 ||
                    cdb_output.result != expected_mult_result) begin
                    $display("@@@ Incorrect: multiply result path failed");
                    $finish;
                end

                @(negedge clock);
                if (!ex_ready) begin
                    $display("@@@ Incorrect: EX did not become ready after multiply completed");
                    $finish;
                end

                $display("@@@ Passed");
                $finish;
            end
        end

        $display("@@@ Incorrect: timed out waiting for multiply result");
        $finish;
    end

endmodule
