`include "verilog/sys_defs.svh"

// ====================================================================
// 指令选择阶段 (Issue Select)
// 遍历保留站 (RS)，利用无回绕相对年龄矩阵挑出最老且操作数全都 Ready 的指令，
// 消除固定最低索引饥饿 (Bug N1) 与 always_comb 局部静态变量锁存器 (Latch)！
// ====================================================================
module stage_is (
    input  ID_IS_PACKET       rs_table [`RS_SZ-1:0],
    input  logic [`RS_SZ-1:0] rs_older [`RS_SZ-1:0],

    // 旁路监听 CDB，防止刚算完的数据还差一拍才能进 RS
    // 双口 bypass：port 0 = EX 完成 (complete_reg), port 1 = LSQ load 完成
    input  logic        cdb_valid,
    input  logic [$clog2(`ROB_SZ)-1:0] cdb_tag,
    input  logic [31:0] cdb_value,
    input  logic        cdb1_valid,
    input  logic [$clog2(`ROB_SZ)-1:0] cdb1_tag,
    input  logic [31:0] cdb1_value,

    // EX 阶段是否空闲
    input  logic        ex_ready,

    // 输出挑选结果给 RS 用于清除，给 EX 用于执行
    output logic        issue_en,
    output logic [$clog2(`RS_SZ)-1:0] issue_idx,
    output IS_EX_PACKET is_packet
);
    localparam int RS_IDX_W = $clog2(`RS_SZ);

    logic [`RS_SZ-1:0] slot_ready;
    logic [31:0]       slot_src1_val [`RS_SZ-1:0];
    logic [31:0]       slot_src2_val [`RS_SZ-1:0];

    always_comb begin
        logic        s1_rdy, s2_rdy;
        logic [31:0] s1_val, s2_val;

        slot_ready = '0;
        for (int i = 0; i < `RS_SZ; i++) begin
            slot_src1_val[i] = '0;
            slot_src2_val[i] = '0;
            s1_rdy = 1'b0;
            s2_rdy = 1'b0;
            s1_val = '0;
            s2_val = '0;

            if (rs_table[i].valid) begin
                // Snooping: 旁路嗅探操作数 1（双 CDB）
                if (!rs_table[i].src1_ready && cdb_valid && (rs_table[i].src1_tag == cdb_tag)) begin
                    s1_rdy = 1'b1;
                    s1_val = cdb_value;
                end else if (!rs_table[i].src1_ready && cdb1_valid && (rs_table[i].src1_tag == cdb1_tag)) begin
                    s1_rdy = 1'b1;
                    s1_val = cdb1_value;
                end else begin
                    s1_rdy = rs_table[i].src1_ready;
                    s1_val = rs_table[i].src1_value;
                end

                // Snooping: 旁路嗅探操作数 2（双 CDB）
                if (!rs_table[i].src2_ready && cdb_valid && (rs_table[i].src2_tag == cdb_tag)) begin
                    s2_rdy = 1'b1;
                    s2_val = cdb_value;
                end else if (!rs_table[i].src2_ready && cdb1_valid && (rs_table[i].src2_tag == cdb1_tag)) begin
                    s2_rdy = 1'b1;
                    s2_val = cdb1_value;
                end else begin
                    s2_rdy = rs_table[i].src2_ready;
                    s2_val = rs_table[i].src2_value;
                end

                slot_ready[i]    = s1_rdy && s2_rdy;
                slot_src1_val[i] = s1_val;
                slot_src2_val[i] = s2_val;
            end
        end
    end

    // Oldest-first selection using wrap-free age matrix:
    // Slot i is selected if slot_ready[i] and no other ready slot j is strictly older than i.
    always_comb begin
        logic has_older_ready;

        issue_en  = 1'b0;
        issue_idx = '0;
        is_packet = '0;
        has_older_ready = 1'b0;

        if (ex_ready) begin
            for (int i = 0; i < `RS_SZ; i++) begin
                has_older_ready = 1'b0;
                for (int j = 0; j < `RS_SZ; j++) begin
                    if (slot_ready[j] && rs_older[j][i]) begin
                        has_older_ready = 1'b1;
                    end
                end
                if (!issue_en && slot_ready[i] && !has_older_ready) begin
                    issue_en  = 1'b1;
                    issue_idx = i[RS_IDX_W-1:0];

                    is_packet.valid         = 1'b1;
                    is_packet.inst          = rs_table[i].inst;
                    is_packet.PC            = rs_table[i].PC;
                    is_packet.NPC           = rs_table[i].NPC;
                    is_packet.opa_select    = rs_table[i].opa_select;
                    is_packet.opb_select    = rs_table[i].opb_select;
                    is_packet.alu_func      = rs_table[i].alu_func;
                    is_packet.has_dest      = rs_table[i].has_dest;
                    is_packet.dest_reg_idx  = rs_table[i].dest_reg_idx;
                    is_packet.dest_tag      = rs_table[i].dest_tag;
                    is_packet.rd_mem        = rs_table[i].rd_mem;
                    is_packet.wr_mem        = rs_table[i].wr_mem;
                    is_packet.cond_branch   = rs_table[i].cond_branch;
                    is_packet.uncond_branch = rs_table[i].uncond_branch;
                    is_packet.csr_op        = rs_table[i].csr_op;
                    is_packet.halt          = rs_table[i].halt;
                    is_packet.illegal       = rs_table[i].illegal;
                    is_packet.lsq_idx       = rs_table[i].lsq_idx;
                    is_packet.rs1_value     = slot_src1_val[i];
                    is_packet.rs2_value     = slot_src2_val[i];
                end
            end
        end
    end
endmodule
