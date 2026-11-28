`include "verilog/sys_defs.svh"

// ====================================================================
// 保留站 (Reservation Station)
// 能够同时接纳 2 条新指令，并监听 CDB 广播来唤醒操作数
// ====================================================================
module rs (
    input  logic        clock, reset, flush,
    
    // 从 Dispatch 接收新指令
    input  logic        issue_en [1:0],
    input  ID_IS_PACKET issue_pkt [1:0],
    output logic        rs_full,
    
    // 监听 CDB 总线唤醒数据
    input  logic        complete_valid [1:0],
    input  logic [$clog2(`ROB_SZ)-1:0] complete_tag [1:0],
    input  logic [31:0] complete_value [1:0],
    
    // 发射给 EX 阶段后，清除对应的槽位
    input  logic        issue_clear_en,
    input  logic [$clog2(`RS_SZ)-1:0] issue_clear_idx,
    
    // 暴露整个表及无回绕相对年龄矩阵给 Select 逻辑去挑最老就绪指令
    // rs_older[a][b] == 1 表示槽位 a 中的有效指令严格比槽位 b 中的指令老 (Bug N1 fix)
    output ID_IS_PACKET rs_table [`RS_SZ-1:0],
    output logic [`RS_SZ-1:0] rs_older [`RS_SZ-1:0]
);
    localparam int RS_IDX_W = $clog2(`RS_SZ);

    // ====================================================================
    // 空位计算逻辑
    // ====================================================================
    logic [3:0] free_count;
    
    always_comb begin
        free_count = 0;
        for (int i = 0; i < `RS_SZ; i++) begin
            // 如果这个槽位是空的，或者这拍刚发射走腾出位置，就算作空位
            if (!rs_table[i].valid || (issue_clear_en && (i[RS_IDX_W-1:0] == issue_clear_idx))) begin
                free_count++;
            end
        end
        
        // 因为我们是双发射，如果剩余空位小于 2，就必须告诉前端堵住流水线
        rs_full = (free_count < 2);
    end

    // ====================================================================
    // 优先编码器：在 8 个槽位中快速定位 2 个空槽给新来的指令
    // ====================================================================
    logic [RS_IDX_W-1:0] free_idx_0, free_idx_1;
    
    always_comb begin
        free_idx_0 = 0; 
        free_idx_1 = 0;
        
        // 找第一个空位
        for (int i = 0; i < `RS_SZ; i++) begin
            if (!rs_table[i].valid || (issue_clear_en && (i[RS_IDX_W-1:0] == issue_clear_idx))) begin 
                free_idx_0 = i[RS_IDX_W-1:0]; 
                break; 
            end
        end
        
        // 找第二个空位 (跳过刚找到的第一个)
        for (int i = 0; i < `RS_SZ; i++) begin
            if ((!rs_table[i].valid || (issue_clear_en && (i[RS_IDX_W-1:0] == issue_clear_idx))) && (i[RS_IDX_W-1:0] != free_idx_0)) begin 
                free_idx_1 = i[RS_IDX_W-1:0]; 
                break; 
            end
        end
    end

    // ====================================================================
    // 核心时序逻辑
    // ====================================================================
    always_ff @(posedge clock) begin
        if (reset || flush) begin
            for (int i = 0; i < `RS_SZ; i++) begin
                rs_table[i].valid <= 1'b0;
                rs_older[i]       <= '0;
            end
        end else begin
            // 1. 发射走一条，清除它的槽位与年龄矩阵对应行列
            if (issue_clear_en) begin
                rs_table[issue_clear_idx].valid <= 1'b0;
                rs_older[issue_clear_idx]       <= '0;
                for (int i = 0; i < `RS_SZ; i++) begin
                    rs_older[i][issue_clear_idx] <= 1'b0;
                end
            end
            
            // 2. 监听 CDB 广播，唤醒没准备好的操作数（双口 CDB：port 0 = EX, port 1 = LSQ load）
            for (int i = 0; i < `RS_SZ; i++) begin
                if (rs_table[i].valid && !(issue_clear_en && (i[RS_IDX_W-1:0] == issue_clear_idx))) begin
                    if (!rs_table[i].src1_ready && complete_valid[0] && (rs_table[i].src1_tag == complete_tag[0])) begin
                        rs_table[i].src1_ready <= 1'b1;
                        rs_table[i].src1_value <= complete_value[0];
                    end else if (!rs_table[i].src1_ready && complete_valid[1] && (rs_table[i].src1_tag == complete_tag[1])) begin
                        rs_table[i].src1_ready <= 1'b1;
                        rs_table[i].src1_value <= complete_value[1];
                    end

                    if (!rs_table[i].src2_ready && complete_valid[0] && (rs_table[i].src2_tag == complete_tag[0])) begin
                        rs_table[i].src2_ready <= 1'b1;
                        rs_table[i].src2_value <= complete_value[0];
                    end else if (!rs_table[i].src2_ready && complete_valid[1] && (rs_table[i].src2_tag == complete_tag[1])) begin
                        rs_table[i].src2_ready <= 1'b1;
                        rs_table[i].src2_value <= complete_value[1];
                    end
                end
            end

            // 3. 把新派发来的指令填进刚才找到的两个空槽里（同时旁路 snoop 双 CDB 并维护年龄矩阵）
            if (issue_en[0]) begin
                rs_table[free_idx_0] <= issue_pkt[0];
                if (!issue_pkt[0].src1_ready && complete_valid[0] && (issue_pkt[0].src1_tag == complete_tag[0])) begin
                    rs_table[free_idx_0].src1_ready <= 1'b1;
                    rs_table[free_idx_0].src1_value <= complete_value[0];
                end else if (!issue_pkt[0].src1_ready && complete_valid[1] && (issue_pkt[0].src1_tag == complete_tag[1])) begin
                    rs_table[free_idx_0].src1_ready <= 1'b1;
                    rs_table[free_idx_0].src1_value <= complete_value[1];
                end
                if (!issue_pkt[0].src2_ready && complete_valid[0] && (issue_pkt[0].src2_tag == complete_tag[0])) begin
                    rs_table[free_idx_0].src2_ready <= 1'b1;
                    rs_table[free_idx_0].src2_value <= complete_value[0];
                end else if (!issue_pkt[0].src2_ready && complete_valid[1] && (issue_pkt[0].src2_tag == complete_tag[1])) begin
                    rs_table[free_idx_0].src2_ready <= 1'b1;
                    rs_table[free_idx_0].src2_value <= complete_value[1];
                end
                // All surviving older RS entries are older than free_idx_0; free_idx_0 is older than none yet
                rs_older[free_idx_0] <= '0;
                for (int i = 0; i < `RS_SZ; i++) begin
                    if (rs_table[i].valid && !(issue_clear_en && (i[RS_IDX_W-1:0] == issue_clear_idx)) && (i[RS_IDX_W-1:0] != free_idx_0)) begin
                        rs_older[i][free_idx_0] <= 1'b1;
                    end else begin
                        rs_older[i][free_idx_0] <= 1'b0;
                    end
                end
            end
            if (issue_en[1]) begin
                rs_table[free_idx_1] <= issue_pkt[1];
                if (!issue_pkt[1].src1_ready && complete_valid[0] && (issue_pkt[1].src1_tag == complete_tag[0])) begin
                    rs_table[free_idx_1].src1_ready <= 1'b1;
                    rs_table[free_idx_1].src1_value <= complete_value[0];
                end else if (!issue_pkt[1].src1_ready && complete_valid[1] && (issue_pkt[1].src1_tag == complete_tag[1])) begin
                    rs_table[free_idx_1].src1_ready <= 1'b1;
                    rs_table[free_idx_1].src1_value <= complete_value[1];
                end
                if (!issue_pkt[1].src2_ready && complete_valid[0] && (issue_pkt[1].src2_tag == complete_tag[0])) begin
                    rs_table[free_idx_1].src2_ready <= 1'b1;
                    rs_table[free_idx_1].src2_value <= complete_value[0];
                end else if (!issue_pkt[1].src2_ready && complete_valid[1] && (issue_pkt[1].src2_tag == complete_tag[1])) begin
                    rs_table[free_idx_1].src2_ready <= 1'b1;
                    rs_table[free_idx_1].src2_value <= complete_value[1];
                end
                // All surviving older entries + free_idx_0 (if dispatched this cycle) are older than free_idx_1
                rs_older[free_idx_1] <= '0;
                for (int i = 0; i < `RS_SZ; i++) begin
                    if ((rs_table[i].valid && !(issue_clear_en && (i[RS_IDX_W-1:0] == issue_clear_idx)) && (i[RS_IDX_W-1:0] != free_idx_1)) ||
                        (issue_en[0] && (i[RS_IDX_W-1:0] == free_idx_0))) begin
                        rs_older[i][free_idx_1] <= 1'b1;
                    end else begin
                        rs_older[i][free_idx_1] <= 1'b0;
                    end
                end
            end
        end
    end
endmodule
