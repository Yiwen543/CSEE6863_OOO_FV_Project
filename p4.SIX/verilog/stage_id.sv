`include "verilog/sys_defs.svh"

// ====================================================================
// 指令分发与重命名阶段 (ID / Dispatch)
// 修复了非对称派发时的 LSQ 索引错位问题
// ====================================================================
module stage_id (
    input  logic         clock, reset,

    input  DECODE_DISPATCH_PACKET decode_dispatch_reg [1:0],

    input  logic         wb_regfile_en [1:0],
    input  logic [4:0]   wb_regfile_idx [1:0],
    input  logic [31:0]  wb_regfile_data [1:0],

    input  logic         rs_full, rob_full, lq_full, sq_full,

    output logic [4:0]   mt_src1_reg_0, mt_src2_reg_0, mt_src1_reg_1, mt_src2_reg_1,
    input  logic         mt_src1_mapped_0, mt_src2_mapped_0, mt_src1_mapped_1, mt_src2_mapped_1,
    input  logic [$clog2(`ROB_SZ)-1:0] mt_src1_tag_0, mt_src2_tag_0, mt_src1_tag_1, mt_src2_tag_1,

    input  logic [$clog2(`ROB_SZ)-1:0] rob_tail_tag,
    input  logic [$clog2(`LSQ_SZ)-1:0] dispatch_lq_idx, dispatch_sq_idx,

    output logic [$clog2(`ROB_SZ)-1:0] rob_src1_lookup_tag_0, rob_src2_lookup_tag_0,
    output logic [$clog2(`ROB_SZ)-1:0] rob_src1_lookup_tag_1, rob_src2_lookup_tag_1,
    input  logic         rob_src1_ready_0, rob_src2_ready_0, rob_src1_ready_1, rob_src2_ready_1,
    input  logic [31:0]  rob_src1_value_0, rob_src2_value_0, rob_src1_value_1, rob_src2_value_1,

    output logic         mt_dispatch_en_0, mt_dispatch_has_dest_0,
    output logic [4:0]   mt_dispatch_dest_reg_0,
    output logic [$clog2(`ROB_SZ)-1:0] mt_dispatch_dest_tag_0,

    output logic         mt_dispatch_en_1, mt_dispatch_has_dest_1,
    output logic [4:0]   mt_dispatch_dest_reg_1,
    output logic [$clog2(`ROB_SZ)-1:0] mt_dispatch_dest_tag_1,

    output logic         rob_dispatch_en [1:0], rob_dispatch_has_dest [1:0],
    output logic [4:0]   rob_dispatch_dest_reg [1:0],
    output logic         rob_dispatch_halt [1:0], rob_dispatch_illegal [1:0],
    output logic         rob_dispatch_is_branch [1:0], rob_dispatch_is_store [1:0],
    output logic         rob_dispatch_pred_taken [1:0],
    output logic [31:0]  rob_dispatch_pred_target [1:0],

    output logic         rs_dispatch_en [1:0],
    output ID_IS_PACKET  id_packet_out [1:0],

    output logic         lsq_dispatch_en [1:0],
    output LSQ_DISPATCH_PACKET lsq_dispatch_pkt [1:0],

    output logic         dispatch_stall
);

    logic [31:0] rs1_value_0, rs2_value_0, rs1_value_1, rs2_value_1;

    assign mt_src1_reg_0 = decode_dispatch_reg[0].src1_reg_idx;
    assign mt_src2_reg_0 = decode_dispatch_reg[0].src2_reg_idx;
    assign mt_src1_reg_1 = decode_dispatch_reg[1].src1_reg_idx;
    assign mt_src2_reg_1 = decode_dispatch_reg[1].src2_reg_idx;

    assign rob_src1_lookup_tag_0 = mt_src1_tag_0;
    assign rob_src2_lookup_tag_0 = mt_src2_tag_0;
    assign rob_src1_lookup_tag_1 = mt_src1_tag_1;
    assign rob_src2_lookup_tag_1 = mt_src2_tag_1;

    assign dispatch_stall = (decode_dispatch_reg[0].valid || decode_dispatch_reg[1].valid) &&
                            (rs_full || rob_full || lq_full || sq_full);

    regfile regfile_0 (
        .clock      (clock),
        .reset      (reset),
        .read_idx_1 (mt_src1_reg_0), .read_idx_2 (mt_src2_reg_0),
        .read_idx_3 (mt_src1_reg_1), .read_idx_4 (mt_src2_reg_1),
        .write_en_1 (wb_regfile_en[0]), .write_idx_1(wb_regfile_idx[0]), .write_data_1(wb_regfile_data[0]),
        .write_en_2 (wb_regfile_en[1]), .write_idx_2(wb_regfile_idx[1]), .write_data_2(wb_regfile_data[1]),
        .read_out_1 (rs1_value_0), .read_out_2 (rs2_value_0),
        .read_out_3 (rs1_value_1), .read_out_4 (rs2_value_1)
    );

    logic [$clog2(`ROB_SZ)-1:0] rob_tag_0, rob_tag_1;
    assign rob_tag_0 = rob_tail_tag;
    assign rob_tag_1 = rob_tail_tag + 1;

    always_comb begin
        id_packet_out = '{default: '0}; rs_dispatch_en = '{default: '0}; 
        rob_dispatch_en = '{default: '0}; lsq_dispatch_en = '{default: '0}; 
        lsq_dispatch_pkt = '{default: '0};

        mt_dispatch_en_0 = 1'b0; mt_dispatch_has_dest_0 = 1'b0;
        mt_dispatch_dest_reg_0 = `ZERO_REG; mt_dispatch_dest_tag_0 = '0;
        
        mt_dispatch_en_1 = 1'b0; mt_dispatch_has_dest_1 = 1'b0;
        mt_dispatch_dest_reg_1 = `ZERO_REG; mt_dispatch_dest_tag_1 = '0;

        rob_dispatch_has_dest = '{default: '0}; rob_dispatch_dest_reg = '{default: `ZERO_REG};
        rob_dispatch_halt = '{default: '0}; rob_dispatch_illegal = '{default: '0};
        rob_dispatch_is_branch = '{default: '0}; rob_dispatch_is_store = '{default: '0};
        rob_dispatch_pred_taken = '{default: '0}; rob_dispatch_pred_target = '{default: '0};

        // ========================================================
        // Inst 0
        // ========================================================
        if (decode_dispatch_reg[0].valid && !dispatch_stall) begin
            rs_dispatch_en[0]  = 1'b1;
            rob_dispatch_en[0] = 1'b1;

            id_packet_out[0].opa_select    = decode_dispatch_reg[0].opa_select;
            id_packet_out[0].opb_select    = decode_dispatch_reg[0].opb_select;
            id_packet_out[0].alu_func      = decode_dispatch_reg[0].alu_func;
            id_packet_out[0].rd_mem        = decode_dispatch_reg[0].rd_mem;
            id_packet_out[0].wr_mem        = decode_dispatch_reg[0].wr_mem;
            id_packet_out[0].cond_branch   = decode_dispatch_reg[0].cond_branch;
            id_packet_out[0].uncond_branch = decode_dispatch_reg[0].uncond_branch;
            id_packet_out[0].csr_op        = decode_dispatch_reg[0].csr_op;
            id_packet_out[0].halt          = decode_dispatch_reg[0].halt;
            id_packet_out[0].illegal       = decode_dispatch_reg[0].illegal;
            id_packet_out[0].valid         = 1'b1;
            id_packet_out[0].inst          = decode_dispatch_reg[0].inst;
            id_packet_out[0].PC            = decode_dispatch_reg[0].PC;
            id_packet_out[0].NPC           = decode_dispatch_reg[0].NPC;
            id_packet_out[0].has_dest      = decode_dispatch_reg[0].has_dest;
            id_packet_out[0].dest_reg_idx  = decode_dispatch_reg[0].has_dest ? decode_dispatch_reg[0].dest_reg_idx : `ZERO_REG;
            id_packet_out[0].dest_tag      = rob_tag_0; 

            if (decode_dispatch_reg[0].rd_mem || decode_dispatch_reg[0].wr_mem) begin
                lsq_dispatch_en[0] = 1'b1;
                lsq_dispatch_pkt[0].valid = 1'b1;
                lsq_dispatch_pkt[0].is_load = decode_dispatch_reg[0].rd_mem;
                lsq_dispatch_pkt[0].is_store = decode_dispatch_reg[0].wr_mem;
                lsq_dispatch_pkt[0].rob_tag = rob_tag_0;
                lsq_dispatch_pkt[0].mem_size = MEM_SIZE'(decode_dispatch_reg[0].inst.i.funct3[1:0]);
                lsq_dispatch_pkt[0].rd_unsigned = decode_dispatch_reg[0].rd_mem && decode_dispatch_reg[0].inst.i.funct3[2];
                id_packet_out[0].lsq_idx = decode_dispatch_reg[0].rd_mem ? dispatch_lq_idx : dispatch_sq_idx;
            end

            if (mt_src1_reg_0 == `ZERO_REG) begin
                id_packet_out[0].src1_ready = 1'b1; id_packet_out[0].src1_value = '0;
            end else if (!mt_src1_mapped_0) begin
                id_packet_out[0].src1_ready = 1'b1; id_packet_out[0].src1_value = rs1_value_0;
            end else if (rob_src1_ready_0) begin
                id_packet_out[0].src1_ready = 1'b1; id_packet_out[0].src1_value = rob_src1_value_0; id_packet_out[0].src1_tag = mt_src1_tag_0;
            end else begin
                id_packet_out[0].src1_ready = 1'b0; id_packet_out[0].src1_tag = mt_src1_tag_0;
            end

            if (mt_src2_reg_0 == `ZERO_REG) begin
                id_packet_out[0].src2_ready = 1'b1; id_packet_out[0].src2_value = '0;
            end else if (!mt_src2_mapped_0) begin
                id_packet_out[0].src2_ready = 1'b1; id_packet_out[0].src2_value = rs2_value_0;
            end else if (rob_src2_ready_0) begin
                id_packet_out[0].src2_ready = 1'b1; id_packet_out[0].src2_value = rob_src2_value_0; id_packet_out[0].src2_tag = mt_src2_tag_0;
            end else begin
                id_packet_out[0].src2_ready = 1'b0; id_packet_out[0].src2_tag = mt_src2_tag_0;
            end

            mt_dispatch_en_0 = 1'b1;
            mt_dispatch_has_dest_0 = decode_dispatch_reg[0].has_dest && (decode_dispatch_reg[0].dest_reg_idx != `ZERO_REG);
            mt_dispatch_dest_reg_0 = decode_dispatch_reg[0].dest_reg_idx;
            mt_dispatch_dest_tag_0 = rob_tag_0;

            rob_dispatch_has_dest[0] = mt_dispatch_has_dest_0;
            rob_dispatch_dest_reg[0] = mt_dispatch_has_dest_0 ? decode_dispatch_reg[0].dest_reg_idx : `ZERO_REG;
            rob_dispatch_halt[0]     = decode_dispatch_reg[0].halt;
            rob_dispatch_illegal[0]  = decode_dispatch_reg[0].illegal;
            rob_dispatch_is_branch[0]= decode_dispatch_reg[0].cond_branch | decode_dispatch_reg[0].uncond_branch;
            rob_dispatch_is_store[0] = decode_dispatch_reg[0].wr_mem;
            rob_dispatch_pred_taken[0] = decode_dispatch_reg[0].pred_taken;
            rob_dispatch_pred_target[0]= decode_dispatch_reg[0].pred_target;
        end

        // ========================================================
        // Inst 1 (附带极简对齐 LSQ 索引逻辑)
        // ========================================================
        if (decode_dispatch_reg[1].valid && !dispatch_stall && 
            !(decode_dispatch_reg[0].halt | decode_dispatch_reg[0].illegal) &&
            !((decode_dispatch_reg[0].rd_mem | decode_dispatch_reg[0].wr_mem) && (decode_dispatch_reg[1].rd_mem | decode_dispatch_reg[1].wr_mem))) begin
            
            rs_dispatch_en[1]  = 1'b1;
            rob_dispatch_en[1] = 1'b1;

            id_packet_out[1].opa_select    = decode_dispatch_reg[1].opa_select;
            id_packet_out[1].opb_select    = decode_dispatch_reg[1].opb_select;
            id_packet_out[1].alu_func      = decode_dispatch_reg[1].alu_func;
            id_packet_out[1].rd_mem        = decode_dispatch_reg[1].rd_mem;
            id_packet_out[1].wr_mem        = decode_dispatch_reg[1].wr_mem;
            id_packet_out[1].cond_branch   = decode_dispatch_reg[1].cond_branch;
            id_packet_out[1].uncond_branch = decode_dispatch_reg[1].uncond_branch;
            id_packet_out[1].csr_op        = decode_dispatch_reg[1].csr_op;
            id_packet_out[1].halt          = decode_dispatch_reg[1].halt;
            id_packet_out[1].illegal       = decode_dispatch_reg[1].illegal;
            id_packet_out[1].valid         = 1'b1;
            id_packet_out[1].inst          = decode_dispatch_reg[1].inst;
            id_packet_out[1].PC            = decode_dispatch_reg[1].PC;
            id_packet_out[1].NPC           = decode_dispatch_reg[1].NPC;
            id_packet_out[1].has_dest      = decode_dispatch_reg[1].has_dest;
            id_packet_out[1].dest_reg_idx  = decode_dispatch_reg[1].has_dest ? decode_dispatch_reg[1].dest_reg_idx : `ZERO_REG;
            id_packet_out[1].dest_tag      = rob_tag_1; 

            // 【终极修复】：因为前面保证了不会两条同时是内存指令，
            // 所以 Inst 1 如果是内存指令，它一定占据的是 CURRENT index，绝对不能 +1！
            if (decode_dispatch_reg[1].rd_mem || decode_dispatch_reg[1].wr_mem) begin
                lsq_dispatch_en[1] = 1'b1;
                lsq_dispatch_pkt[1].valid = 1'b1;
                lsq_dispatch_pkt[1].is_load = decode_dispatch_reg[1].rd_mem;
                lsq_dispatch_pkt[1].is_store = decode_dispatch_reg[1].wr_mem;
                lsq_dispatch_pkt[1].rob_tag = rob_tag_1;
                lsq_dispatch_pkt[1].mem_size = MEM_SIZE'(decode_dispatch_reg[1].inst.i.funct3[1:0]);
                lsq_dispatch_pkt[1].rd_unsigned = decode_dispatch_reg[1].rd_mem && decode_dispatch_reg[1].inst.i.funct3[2];
                // 修复在这里！取消了 + 1'b1
                id_packet_out[1].lsq_idx = decode_dispatch_reg[1].rd_mem ? dispatch_lq_idx : dispatch_sq_idx;
            end

            if (decode_dispatch_reg[1].rs1_depends_on_prev) begin
                id_packet_out[1].src1_ready = 1'b0;
                id_packet_out[1].src1_tag   = rob_tag_0;
            end else if (mt_src1_reg_1 == `ZERO_REG) begin
                id_packet_out[1].src1_ready = 1'b1; id_packet_out[1].src1_value = '0;
            end else if (!mt_src1_mapped_1) begin
                id_packet_out[1].src1_ready = 1'b1; id_packet_out[1].src1_value = rs1_value_1;
            end else if (rob_src1_ready_1) begin
                id_packet_out[1].src1_ready = 1'b1; id_packet_out[1].src1_value = rob_src1_value_1; id_packet_out[1].src1_tag = mt_src1_tag_1;
            end else begin
                id_packet_out[1].src1_ready = 1'b0; id_packet_out[1].src1_tag = mt_src1_tag_1;
            end

            if (decode_dispatch_reg[1].rs2_depends_on_prev) begin
                id_packet_out[1].src2_ready = 1'b0;
                id_packet_out[1].src2_tag   = rob_tag_0;
            end else if (mt_src2_reg_1 == `ZERO_REG) begin
                id_packet_out[1].src2_ready = 1'b1; id_packet_out[1].src2_value = '0;
            end else if (!mt_src2_mapped_1) begin
                id_packet_out[1].src2_ready = 1'b1; id_packet_out[1].src2_value = rs2_value_1;
            end else if (rob_src2_ready_1) begin
                id_packet_out[1].src2_ready = 1'b1; id_packet_out[1].src2_value = rob_src2_value_1; id_packet_out[1].src2_tag = mt_src2_tag_1;
            end else begin
                id_packet_out[1].src2_ready = 1'b0; id_packet_out[1].src2_tag = mt_src2_tag_1;
            end

            mt_dispatch_en_1 = 1'b1;
            mt_dispatch_has_dest_1 = decode_dispatch_reg[1].has_dest && (decode_dispatch_reg[1].dest_reg_idx != `ZERO_REG);
            mt_dispatch_dest_reg_1 = decode_dispatch_reg[1].dest_reg_idx;
            mt_dispatch_dest_tag_1 = rob_tag_1;

            rob_dispatch_has_dest[1] = mt_dispatch_has_dest_1;
            rob_dispatch_dest_reg[1] = mt_dispatch_has_dest_1 ? decode_dispatch_reg[1].dest_reg_idx : `ZERO_REG;
            rob_dispatch_halt[1]     = decode_dispatch_reg[1].halt;
            rob_dispatch_illegal[1]  = decode_dispatch_reg[1].illegal;
            rob_dispatch_is_branch[1]= decode_dispatch_reg[1].cond_branch | decode_dispatch_reg[1].uncond_branch;
            rob_dispatch_is_store[1] = decode_dispatch_reg[1].wr_mem;
            rob_dispatch_pred_taken[1] = decode_dispatch_reg[1].pred_taken;
            rob_dispatch_pred_target[1]= decode_dispatch_reg[1].pred_target;
        end
    end
endmodule
