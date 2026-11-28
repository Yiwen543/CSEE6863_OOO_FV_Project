`include "verilog/sys_defs.svh"

module stage_decode (
    input  IF_ID_PACKET           if_id_reg [1:0],
    output DECODE_DISPATCH_PACKET decode_packet_out [1:0]
);
    ALU_OPA_SELECT opa_0, opa_1; ALU_OPB_SELECT opb_0, opb_1; ALU_FUNC alu_0, alu_1;
    logic has_dest_0, has_dest_1; logic rd_0, rd_1; logic wr_0, wr_1;
    logic cond_0, cond_1; logic uncond_0, uncond_1; logic csr_0, csr_1;
    logic halt_0, halt_1; logic ill_0, ill_1;

    decoder decoder_0 (.inst(if_id_reg[0].inst), .valid(if_id_reg[0].valid), .opa_select(opa_0), .opb_select(opb_0), .alu_func(alu_0), .has_dest(has_dest_0), .rd_mem(rd_0), .wr_mem(wr_0), .cond_branch(cond_0), .uncond_branch(uncond_0), .csr_op(csr_0), .halt(halt_0), .illegal(ill_0));
    decoder decoder_1 (.inst(if_id_reg[1].inst), .valid(if_id_reg[1].valid), .opa_select(opa_1), .opb_select(opb_1), .alu_func(alu_1), .has_dest(has_dest_1), .rd_mem(rd_1), .wr_mem(wr_1), .cond_branch(cond_1), .uncond_branch(uncond_1), .csr_op(csr_1), .halt(halt_1), .illegal(ill_1));

    always_comb begin
        decode_packet_out[0].valid         = if_id_reg[0].valid; 
        decode_packet_out[0].inst          = if_id_reg[0].inst; 
        decode_packet_out[0].PC            = if_id_reg[0].PC; 
        decode_packet_out[0].NPC           = if_id_reg[0].NPC; 
        decode_packet_out[0].pred_taken    = if_id_reg[0].pred_taken;
        decode_packet_out[0].pred_target   = if_id_reg[0].pred_target;
        decode_packet_out[0].pred_ghr      = if_id_reg[0].pred_ghr;
        decode_packet_out[0].pred_tos      = if_id_reg[0].pred_tos;
        decode_packet_out[0].dest_reg_idx  = if_id_reg[0].inst.r.rd; 
        decode_packet_out[0].src1_reg_idx  = if_id_reg[0].inst.r.rs1; 
        decode_packet_out[0].src2_reg_idx  = if_id_reg[0].inst.r.rs2; 
        decode_packet_out[0].opa_select    = opa_0; decode_packet_out[0].opb_select    = opb_0; decode_packet_out[0].alu_func      = alu_0;
        decode_packet_out[0].has_dest      = has_dest_0; decode_packet_out[0].rd_mem        = rd_0; decode_packet_out[0].wr_mem        = wr_0;
        decode_packet_out[0].cond_branch   = cond_0; decode_packet_out[0].uncond_branch = uncond_0; decode_packet_out[0].csr_op        = csr_0;
        decode_packet_out[0].halt          = halt_0; decode_packet_out[0].illegal       = ill_0;
        decode_packet_out[0].rs1_depends_on_prev = 1'b0; decode_packet_out[0].rs2_depends_on_prev = 1'b0;

        // 【防坠崖真视之眼】：强行拦截 RISC-V 停机指令（仅在 valid 时生效）！
        if (if_id_reg[0].valid && (if_id_reg[0].inst == 32'h10500073 || if_id_reg[0].inst == 32'h00100073)) begin
            decode_packet_out[0].halt    = 1'b1;
            decode_packet_out[0].illegal = 1'b0;
        end

        decode_packet_out[1].valid         = if_id_reg[1].valid; 
        decode_packet_out[1].inst          = if_id_reg[1].inst; 
        decode_packet_out[1].PC            = if_id_reg[1].PC; 
        decode_packet_out[1].NPC           = if_id_reg[1].NPC; 
        decode_packet_out[1].pred_taken    = if_id_reg[1].pred_taken;
        decode_packet_out[1].pred_target   = if_id_reg[1].pred_target;
        decode_packet_out[1].pred_ghr      = if_id_reg[1].pred_ghr;
        decode_packet_out[1].pred_tos      = if_id_reg[1].pred_tos;
        decode_packet_out[1].dest_reg_idx  = if_id_reg[1].inst.r.rd; 
        decode_packet_out[1].src1_reg_idx  = if_id_reg[1].inst.r.rs1; 
        decode_packet_out[1].src2_reg_idx  = if_id_reg[1].inst.r.rs2; 
        decode_packet_out[1].opa_select    = opa_1; decode_packet_out[1].opb_select    = opb_1; decode_packet_out[1].alu_func      = alu_1;
        decode_packet_out[1].has_dest      = has_dest_1; decode_packet_out[1].rd_mem        = rd_1; decode_packet_out[1].wr_mem        = wr_1;
        decode_packet_out[1].cond_branch   = cond_1; decode_packet_out[1].uncond_branch = uncond_1; decode_packet_out[1].csr_op        = csr_1;
        decode_packet_out[1].halt          = halt_1; decode_packet_out[1].illegal       = ill_1;
        decode_packet_out[1].rs1_depends_on_prev = 1'b0; decode_packet_out[1].rs2_depends_on_prev = 1'b0;
        
        // 【防坠崖真视之眼】：强行拦截 RISC-V 停机指令（仅在 valid 时生效）！
        if (if_id_reg[1].valid && (if_id_reg[1].inst == 32'h10500073 || if_id_reg[1].inst == 32'h00100073)) begin
            decode_packet_out[1].halt    = 1'b1;
            decode_packet_out[1].illegal = 1'b0;
        end
        
        // 组内冒险检测
        if (decode_packet_out[0].valid && decode_packet_out[0].has_dest && (decode_packet_out[0].dest_reg_idx != `ZERO_REG)) begin
            if (decode_packet_out[1].src1_reg_idx == decode_packet_out[0].dest_reg_idx) decode_packet_out[1].rs1_depends_on_prev = 1'b1;
            if (decode_packet_out[1].src2_reg_idx == decode_packet_out[0].dest_reg_idx) decode_packet_out[1].rs2_depends_on_prev = 1'b1;
        end
        
`ifdef DEBUG_DECODE
        if (decode_packet_out[0].valid) $display("DECODE DEBUG 0: PC=%x inst=%x has_dest=%b dest=%d rs1=%d rs2=%d", decode_packet_out[0].PC, decode_packet_out[0].inst, decode_packet_out[0].has_dest, decode_packet_out[0].dest_reg_idx, decode_packet_out[0].src1_reg_idx, decode_packet_out[0].src2_reg_idx);
        if (decode_packet_out[1].valid) $display("DECODE DEBUG 1: PC=%x inst=%x has_dest=%b dest=%d rs1=%d rs2=%d", decode_packet_out[1].PC, decode_packet_out[1].inst, decode_packet_out[1].has_dest, decode_packet_out[1].dest_reg_idx, decode_packet_out[1].src1_reg_idx, decode_packet_out[1].src2_reg_idx);
`endif
    end
endmodule
