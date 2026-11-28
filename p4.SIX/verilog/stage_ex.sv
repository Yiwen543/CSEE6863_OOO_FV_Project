`include "verilog/sys_defs.svh"
`include "verilog/ISA.svh"

module ex_alu (
    input [`XLEN-1:0] opa, opb,
    input ALU_FUNC    func,
    output logic [`XLEN-1:0] result
);
    logic signed [`XLEN-1:0] signed_opa, signed_opb;
    assign signed_opa = opa; assign signed_opb = opb;
    always_comb begin
        case (func)
            ALU_ADD:  result = opa + opb; ALU_SUB:  result = opa - opb;
            ALU_AND:  result = opa & opb; ALU_OR:   result = opa | opb; ALU_XOR:  result = opa ^ opb;
            ALU_SLT:  result = {31'b0, (signed_opa < signed_opb)}; ALU_SLTU: result = {31'b0, (opa < opb)};
            ALU_SRL:  result = opa >> opb[4:0]; ALU_SLL:  result = opa << opb[4:0]; ALU_SRA:  result = signed_opa >>> opb[4:0];
            default:  result = `XLEN'hfacebeec;
        endcase
    end
endmodule

module ex_conditional_branch (
    input [2:0] func, input [`XLEN-1:0] rs1, rs2, output logic take
);
    logic signed [`XLEN-1:0] signed_rs1, signed_rs2;
    assign signed_rs1 = rs1; assign signed_rs2 = rs2;
    always_comb begin
        case (func)
            3'b000: take = signed_rs1 == signed_rs2; 3'b001: take = signed_rs1 != signed_rs2;
            3'b100: take = signed_rs1 < signed_rs2;  3'b101: take = signed_rs1 >= signed_rs2;
            3'b110: take = rs1 < rs2;                3'b111: take = rs1 >= rs2;
            default: take = 1'b0;
        endcase
    end
endmodule

module stage_ex (
    input logic clock, reset, flush, input IS_EX_PACKET ex_input,
    output logic ex_ready, output EX_CDB_PACKET cdb_output, output EX_LSQ_PACKET ex_lsq_pkt
);
    IS_EX_PACKET mult_pkt_reg; logic mult_busy, take_conditional, input_is_mult, start_mult, mult_done;
    logic [`XLEN-1:0] opa_mux_out, opb_mux_out, alu_result; logic [31:0] mult_result_word;

    assign input_is_mult = (ex_input.alu_func == ALU_MUL || ex_input.alu_func == ALU_MULH || ex_input.alu_func == ALU_MULHSU || ex_input.alu_func == ALU_MULHU);
    assign ex_ready = !mult_busy; assign start_mult = ex_input.valid && ex_ready && input_is_mult;

    always_comb begin
        case (ex_input.opa_select) OPA_IS_RS1: opa_mux_out = ex_input.rs1_value; OPA_IS_NPC: opa_mux_out = ex_input.NPC; OPA_IS_PC: opa_mux_out = ex_input.PC; OPA_IS_ZERO: opa_mux_out = '0; default: opa_mux_out = '0; endcase
        case (ex_input.opb_select) OPB_IS_RS2: opb_mux_out = ex_input.rs2_value; OPB_IS_I_IMM: opb_mux_out = `RV32_signext_Iimm(ex_input.inst); OPB_IS_S_IMM: opb_mux_out = `RV32_signext_Simm(ex_input.inst); OPB_IS_B_IMM: opb_mux_out = `RV32_signext_Bimm(ex_input.inst); OPB_IS_U_IMM: opb_mux_out = `RV32_signext_Uimm(ex_input.inst); OPB_IS_J_IMM: opb_mux_out = `RV32_signext_Jimm(ex_input.inst); default: opb_mux_out = '0; endcase
    end

    ex_alu alu_0 (.opa(opa_mux_out), .opb(opb_mux_out), .func(ex_input.alu_func), .result(alu_result));
    
`ifdef DEBUG_EX
    always_ff @(posedge clock) if (ex_input.valid) $display("EX DEBUG: PC=%x inst=%x opa=%x opb=%x result=%x opb_sel=%d", ex_input.PC, ex_input.inst, opa_mux_out, opb_mux_out, alu_result, ex_input.opb_select);
`endif

    ex_conditional_branch cond_0 (.func(ex_input.inst.b.funct3), .rs1(ex_input.rs1_value), .rs2(ex_input.rs2_value), .take(take_conditional));
    mult mult_0 (.clock(clock), .reset(reset || flush), .mcand(ex_input.rs1_value), .mplier(ex_input.rs2_value), .func(ex_input.alu_func), .start(start_mult), .result(mult_result_word), .done(mult_done));

    always_ff @(posedge clock) begin if (reset || flush) begin mult_busy <= 0; mult_pkt_reg <= '0; end else if (start_mult) begin mult_busy <= 1; mult_pkt_reg <= ex_input; end else if (mult_done && mult_busy) mult_busy <= 0; end

    logic is_jal, is_jalr, is_branch;
    assign is_jal = (ex_input.inst[6:0] == 7'b1101111); assign is_jalr = (ex_input.inst[6:0] == 7'b1100111); assign is_branch = (ex_input.inst[6:0] == 7'b1100011);

`ifdef DEBUG_EX
    always_ff @(posedge clock) if (ex_input.valid && (is_branch || is_jal || is_jalr)) $display("BGE DEBUG: PC=%x rs1=%d rs2=%d take=%b", ex_input.PC, $signed(ex_input.rs1_value), $signed(ex_input.rs2_value), take_conditional);
`endif


    logic [`XLEN-1:0] target_addr;
    always_comb begin
        if (is_jal) target_addr = ex_input.PC + `RV32_signext_Jimm(ex_input.inst);
        else if (is_branch) target_addr = ex_input.PC + `RV32_signext_Bimm(ex_input.inst);
        else if (is_jalr) target_addr = (ex_input.rs1_value + `RV32_signext_Iimm(ex_input.inst)) & ~32'b1;
        else target_addr = '0;
    end

    always_comb begin
        cdb_output = '0; ex_lsq_pkt = '0;
        if (mult_busy && mult_done) begin cdb_output.valid = 1; cdb_output.done = 1; cdb_output.dest_tag = mult_pkt_reg.dest_tag; cdb_output.result = mult_result_word; end 
        else if (ex_input.valid && ex_ready && !input_is_mult) begin
            if (ex_input.rd_mem || ex_input.wr_mem) begin ex_lsq_pkt.valid = 1; ex_lsq_pkt.lsq_idx = ex_input.lsq_idx; ex_lsq_pkt.rob_tag = ex_input.dest_tag; ex_lsq_pkt.addr = alu_result; ex_lsq_pkt.store_data = ex_input.rs2_value; if (ex_input.wr_mem) begin cdb_output.valid = 1; cdb_output.done = 1; cdb_output.dest_tag = ex_input.dest_tag; end end 
            else begin
                cdb_output.valid = 1; cdb_output.done = 1; cdb_output.dest_tag = ex_input.dest_tag;
                if (is_jal || is_jalr) begin cdb_output.result = ex_input.NPC; cdb_output.branch_taken = 1; cdb_output.branch_target = target_addr; end 
                else if (is_branch) begin cdb_output.result = alu_result; cdb_output.branch_taken = take_conditional; cdb_output.branch_target = target_addr; end 
                else begin cdb_output.result = alu_result; end
            end
        end
    end
endmodule
