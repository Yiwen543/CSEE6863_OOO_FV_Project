`include "verilog/sys_defs.svh"

module pipeline (
    input  logic        clock,
    input  logic        reset,

    // Memory interface
    input  logic [3:0]  mem2proc_response,
    input  logic [63:0] mem2proc_data,
    input  logic [3:0]  mem2proc_tag,

    output logic [1:0]       proc2mem_command,
    output logic [`XLEN-1:0] proc2mem_addr,
    output logic [63:0]      proc2mem_data,
`ifndef CACHE_MODE
    output MEM_SIZE          proc2mem_size,
`endif

    // Retirement / commit outputs (slot 0 preserved for backward compatibility + slot 1 for Bug N3 fix)
    output logic [3:0]            pipeline_completed_insts,
    output EXCEPTION_CODE         pipeline_error_status,
    output logic [4:0]            pipeline_commit_wr_idx,
    output logic [`XLEN-1:0]      pipeline_commit_wr_data,
    output logic                  pipeline_commit_wr_en,
    output logic [`XLEN-1:0]      pipeline_commit_NPC,
    output logic                  pipeline_commit_valid_0,
    output logic                  pipeline_commit_valid_1,
    output logic [4:0]            pipeline_commit_wr_idx_1,
    output logic [`XLEN-1:0]      pipeline_commit_wr_data_1,
    output logic                  pipeline_commit_wr_en_1,
    output logic [`XLEN-1:0]      pipeline_commit_NPC_1,

    // Debug outputs
    output logic [`XLEN-1:0] if_NPC_dbg,
    output logic [31:0]      if_inst_dbg,
    output logic             if_valid_dbg,
    output logic [`XLEN-1:0] if_id_NPC_dbg,
    output logic [31:0]      if_id_inst_dbg,
    output logic             if_id_valid_dbg,
    output logic [`XLEN-1:0] id_ex_NPC_dbg,
    output logic [31:0]      id_ex_inst_dbg,
    output logic             id_ex_valid_dbg,
    output IS_EX_PACKET      is_ex_reg_dbg,
    output logic [`XLEN-1:0] ex_mem_NPC_dbg,
    output logic [31:0]      ex_mem_inst_dbg,
    output logic             ex_mem_valid_dbg,
    output logic [`XLEN-1:0] mem_wb_NPC_dbg,
    output logic [31:0]      mem_wb_inst_dbg,
    output logic             mem_wb_valid_dbg
);

    // ================================================================
    // Pipeline-stage packet wires
    // ================================================================
    FETCH_CTRL_PACKET       fetch_ctrl;
    FETCH_MEM_IN_PACKET     fetch_mem_in;
    FETCH_MEM_OUT_PACKET    fetch_mem_out;
    FETCH_PACKET            fetch_pkt        [1:0];
    FETCH_PACKET            if_id_reg        [1:0];
    DECODE_DISPATCH_PACKET  decode_pkt       [1:0];
    DECODE_DISPATCH_PACKET  decode_dispatch_reg [1:0];

    // ================================================================
    // Dispatch / front-end control
    // ================================================================
    logic dispatch_stall, dispatch_fire, front_stall, decode_push;
    logic inst0_fire, inst1_fire;
    logic inst0_stops_machine;
    logic is_mem_0, is_mem_1, lsq_collision;
    logic lq_full, sq_full;
    logic dispatch_reg_will_be_empty;

    assign is_mem_0 = decode_dispatch_reg[0].rd_mem | decode_dispatch_reg[0].wr_mem;
    assign is_mem_1 = decode_dispatch_reg[1].rd_mem | decode_dispatch_reg[1].wr_mem;

    // Block dispatch when both slots are memory ops, or the LSQ is full
    assign lsq_collision = (is_mem_0 & is_mem_1) |
                           ((is_mem_0 | is_mem_1) & (lq_full | sq_full));

    assign inst0_stops_machine     = decode_dispatch_reg[0].valid &&
                                     (decode_dispatch_reg[0].halt | decode_dispatch_reg[0].illegal);
    assign inst0_fire              = decode_dispatch_reg[0].valid && !dispatch_stall;
    assign inst1_fire              = decode_dispatch_reg[1].valid && !dispatch_stall
                                     && !lsq_collision && !inst0_stops_machine;
    assign dispatch_reg_will_be_empty = !decode_dispatch_reg[0].valid ||
                                        (inst0_fire && (!decode_dispatch_reg[1].valid || inst1_fire));
    assign decode_push             = (if_id_reg[0].valid || if_id_reg[1].valid)
                                     && dispatch_reg_will_be_empty;
    assign front_stall             = !dispatch_reg_will_be_empty;
    assign dispatch_fire           = (decode_dispatch_reg[0].valid || decode_dispatch_reg[1].valid)
                                     && !dispatch_stall;
    assign fetch_ctrl.fetch_en     = ~front_stall;

    // ================================================================
    // Map table signals
    // ================================================================
    logic [4:0]               mt_src1_reg_0, mt_src2_reg_0;
    logic [4:0]               mt_src1_reg_1, mt_src2_reg_1;
    logic                     mt_src1_mapped_0, mt_src2_mapped_0;
    logic                     mt_src1_mapped_1, mt_src2_mapped_1;
    logic [$clog2(`ROB_SZ)-1:0] mt_src1_tag_0, mt_src2_tag_0;
    logic [$clog2(`ROB_SZ)-1:0] mt_src1_tag_1, mt_src2_tag_1;
    logic                     mt_dispatch_en_0, mt_dispatch_has_dest_0;
    logic [4:0]               mt_dispatch_dest_reg_0;
    logic [$clog2(`ROB_SZ)-1:0] mt_dispatch_dest_tag_0;
    logic                     mt_dispatch_en_1, mt_dispatch_has_dest_1;
    logic [4:0]               mt_dispatch_dest_reg_1;
    logic [$clog2(`ROB_SZ)-1:0] mt_dispatch_dest_tag_1;
    logic                     mt_commit_en    [1:0];
    logic                     mt_commit_has_dest [1:0];
    logic [4:0]               mt_commit_dest_reg  [1:0];
    logic [$clog2(`ROB_SZ)-1:0] mt_commit_dest_tag [1:0];

    // ================================================================
    // ROB signals
    // ================================================================
    logic [$clog2(`ROB_SZ)-1:0] rob_tail_tag;
    logic [$clog2(`ROB_SZ)-1:0] next_rob_tag;
    logic [$clog2(`ROB_SZ)-1:0] rob_src1_lookup_tag_0, rob_src2_lookup_tag_0;
    logic [$clog2(`ROB_SZ)-1:0] rob_src1_lookup_tag_1, rob_src2_lookup_tag_1;
    logic                        rob_src1_ready_0, rob_src2_ready_0;
    logic                        rob_src1_ready_1, rob_src2_ready_1;
    logic [31:0]                 rob_src1_value_0, rob_src2_value_0;
    logic [31:0]                 rob_src1_value_1, rob_src2_value_1;
    logic                        rob_dispatch_en      [1:0];
    logic                        rob_dispatch_has_dest [1:0];
    logic [4:0]                  rob_dispatch_dest_reg [1:0];
    logic                        rob_dispatch_halt     [1:0];
    logic                        rob_dispatch_illegal  [1:0];
    logic                        rob_dispatch_is_branch [1:0];
    logic                        rob_dispatch_is_store  [1:0];
    logic                        rob_dispatch_pred_taken [1:0];
    logic [31:0]                 rob_dispatch_pred_target [1:0];
    INST                         rob_dispatch_inst_in [1:0];
    logic [31:0]                 rob_dispatch_npc_in  [1:0];
    logic                        rob_full;

    assign next_rob_tag         = rob_tail_tag + 1;
    assign rob_dispatch_inst_in[0] = decode_dispatch_reg[0].inst;
    assign rob_dispatch_inst_in[1] = decode_dispatch_reg[1].inst;
    assign rob_dispatch_npc_in[0]  = decode_dispatch_reg[0].NPC;
    assign rob_dispatch_npc_in[1]  = decode_dispatch_reg[1].NPC;

    // ================================================================
    // Retire signals
    // ================================================================
    logic                        rob_retire_en      [1:0];
    logic                        rob_retire_valid   [1:0];
    logic                        rob_retire_has_dest [1:0];
    logic [4:0]                  rob_retire_dest_reg [1:0];
    INST                         rob_retire_inst     [1:0];
    logic [31:0]                 rob_retire_value    [1:0];
    logic [31:0]                 rob_retire_npc      [1:0];
    logic                        rob_retire_halt     [1:0];
    logic                        rob_retire_illegal  [1:0];
    logic                        rob_retire_is_store [1:0];
    logic                        rob_retire_is_branch [1:0];
    logic                        rob_retire_branch_taken [1:0];
    logic [31:0]                 rob_retire_branch_target [1:0];
    logic                        rob_retire_pred_taken  [1:0];
    logic [31:0]                 rob_retire_pred_target [1:0];
    logic [$clog2(`ROB_SZ)-1:0]  rob_retire_dest_tag [1:0];
    logic                        retire_fire    [1:0];
    logic                        retire_halt    [1:0];
    logic                        retire_illegal [1:0];
    logic                        store_retire_en      [1:0];
    logic [$clog2(`ROB_SZ)-1:0]  store_retire_rob_tag [1:0];
    logic                        wb_regfile_en  [1:0];
    logic [4:0]                  wb_regfile_idx [1:0];
    logic [31:0]                 wb_regfile_data [1:0];

    // ================================================================
    // Branch predictor / flush signals
    // ================================================================
    logic                        pipeline_flush;
    logic                        branch_flush_en;
    logic [31:0]                 branch_flush_pc;
    logic                        bp_update_en;
    logic [31:0]                 bp_update_pc;
    logic                        bp_actual_taken;
    logic [31:0]                 bp_actual_target;
    logic                        bp_update_pred_taken;
    logic [`GHR_W-1:0]           bp_update_ghr;
    logic [$clog2(`ROB_SZ)-1:0]  bp_update_rob_tag;

    // Shadow arrays: store per-ROB-slot snapshots for mispredict recovery
    // (mirrors the ROB index space without touching the ROB itself)
    logic [`ROB_SZ-1:0][`GHR_W-1:0]    shadow_pred_ghr;
    logic [`ROB_SZ-1:0][`RAS_PTR_W:0]  shadow_pred_tos;

    always_ff @(posedge clock) begin
        if (reset || pipeline_flush) begin
            shadow_pred_ghr <= '0;
            shadow_pred_tos <= '0;
        end else begin
            if (rob_dispatch_en[0]) begin
                shadow_pred_ghr[rob_tail_tag] <= decode_dispatch_reg[0].pred_ghr;
                shadow_pred_tos[rob_tail_tag] <= decode_dispatch_reg[0].pred_tos;
            end
            if (rob_dispatch_en[1]) begin
                shadow_pred_ghr[next_rob_tag] <= decode_dispatch_reg[1].pred_ghr;
                shadow_pred_tos[next_rob_tag] <= decode_dispatch_reg[1].pred_tos;
            end
        end
    end

    logic [`RAS_PTR_W:0] ras_update_tos;
    assign bp_update_ghr  = shadow_pred_ghr[bp_update_rob_tag];
    assign ras_update_tos = shadow_pred_tos[bp_update_rob_tag];

    assign pipeline_flush            = branch_flush_en;
    assign fetch_ctrl.redirect_valid  = pipeline_flush;
    assign fetch_ctrl.redirect_target = branch_flush_pc;

    // ================================================================
    // RS / issue signals
    // ================================================================
    logic rs_full;
    ID_IS_PACKET  rs_table [`RS_SZ-1:0];
    logic [`RS_SZ-1:0] rs_older [`RS_SZ-1:0];
    logic         rs_dispatch_en [1:0];
    logic         issue_en;
    logic [$clog2(`RS_SZ)-1:0] issue_idx;
    IS_EX_PACKET  is_pkt, is_ex_reg;
    EX_CDB_PACKET ex_cdb_output, complete_reg;
    EX_LSQ_PACKET ex_lsq_pkt;
    logic         ex_ready;
    ID_IS_PACKET  id_is_pkt [1:0];

    // ================================================================
    // LSQ / dcache signals
    // ================================================================
    logic                       sq_empty;
    logic [$clog2(`LSQ_SZ)-1:0] dispatch_lq_idx, dispatch_sq_idx;
    logic                       lsq_dispatch_en [1:0];
    LSQ_DISPATCH_PACKET         lsq_dispatch_pkt [1:0];
    logic                       lsq_single_en;
    LSQ_DISPATCH_PACKET         lsq_single_pkt;
    logic                       sq_has_committed_stores;
    logic                       lsq_load_complete_valid;
    logic [$clog2(`ROB_SZ)-1:0] lsq_load_complete_tag;
    logic [31:0]                lsq_load_complete_value;

    assign lsq_single_en  = lsq_dispatch_en[0] | lsq_dispatch_en[1];
    assign lsq_single_pkt = lsq_dispatch_en[0] ? lsq_dispatch_pkt[0] : lsq_dispatch_pkt[1];

    DCACHE_REQ_PACKET  dcache_req_pkt;
    DCACHE_RSP_PACKET  dcache_rsp_pkt;
    logic              dcache_req_ready, dcache_req_valid;
    logic              dcache_store_pending;
    logic [3:0]        dcache_mem_response, dcache_mem_tag;
    logic [63:0]       dcache_mem_data, proc2Dmem_data;
    logic [1:0]        proc2Dmem_command;
    logic [`XLEN-1:0]  proc2Dmem_addr;

    // ================================================================
    // Memory bus arbitration (dcache has priority over fetch)
    // ================================================================
    logic fetch_mem_grant;
    logic mem_req_from_dcache, mem_req_from_fetch;
    logic mem_rsp_to_dcache,   mem_rsp_to_fetch;
    logic [`NUM_MEM_TAGS:0] mem_tag_owner_valid, mem_tag_owner_is_dcache;

    assign mem_req_from_dcache = (proc2Dmem_command != BUS_NONE);
    assign mem_req_from_fetch  = !mem_req_from_dcache && (fetch_mem_out.command != BUS_NONE);
    assign mem_rsp_to_dcache   = (mem2proc_tag != 4'b0) &&  mem_tag_owner_valid[mem2proc_tag]
                                                         &&  mem_tag_owner_is_dcache[mem2proc_tag];
    assign mem_rsp_to_fetch    = (mem2proc_tag != 4'b0) &&  mem_tag_owner_valid[mem2proc_tag]
                                                         && !mem_tag_owner_is_dcache[mem2proc_tag];

    assign fetch_mem_in.response = (mem2proc_response != 4'b0 && mem_req_from_fetch)
                                   ? mem2proc_response : 4'b0;
    assign fetch_mem_in.data     = mem_rsp_to_fetch ? mem2proc_data : 64'b0;
    assign fetch_mem_in.tag      = mem_rsp_to_fetch ? mem2proc_tag  : 4'b0;

    assign dcache_mem_response   = (mem2proc_response != 4'b0 && mem_req_from_dcache)
                                   ? mem2proc_response : 4'b0;
    assign dcache_mem_data       = mem_rsp_to_dcache ? mem2proc_data : 64'b0;
    assign dcache_mem_tag        = mem_rsp_to_dcache ? mem2proc_tag  : 4'b0;

    assign fetch_mem_grant       = (proc2Dmem_command == BUS_NONE);

    always_ff @(posedge clock) begin
        if (reset) begin
            for (int i = 0; i <= `NUM_MEM_TAGS; i++) begin
                mem_tag_owner_valid[i]     <= 0;
                mem_tag_owner_is_dcache[i] <= 0;
            end
        end else begin
            if ((mem2proc_tag != 0) && mem_tag_owner_valid[mem2proc_tag]) begin
                mem_tag_owner_valid[mem2proc_tag]     <= 0;
                mem_tag_owner_is_dcache[mem2proc_tag] <= 0;
            end
            // Bug M1 fix: test/mem.sv only returns mem2proc_tag for BUS_LOAD transactions,
            // never for BUS_STORE. Only record tag ownership for accepted BUS_LOAD commands.
            if (mem2proc_response != 0 && (proc2mem_command == BUS_LOAD)) begin
                mem_tag_owner_valid[mem2proc_response]     <= 1;
                mem_tag_owner_is_dcache[mem2proc_response] <= mem_req_from_dcache;
            end
        end
    end

    always_comb begin
        if (proc2Dmem_command != BUS_NONE) begin
            proc2mem_command = proc2Dmem_command;
            proc2mem_addr    = proc2Dmem_addr;
            proc2mem_data    = proc2Dmem_data;
        end else begin
            proc2mem_command = fetch_mem_out.command;
            proc2mem_addr    = fetch_mem_out.addr;
            proc2mem_data    = 64'b0;
        end
    end

`ifndef CACHE_MODE
    assign proc2mem_size = DOUBLE;
`endif

    // ================================================================
    // Dual-CDB completion bus
    //   Port 0: EX-side result (ALU / mult / store-address)
    //   Port 1: LSQ load-completion FIFO drain
    // ================================================================
    localparam int LOAD_COMPLETE_FIFO_SZ    = 128;
    localparam int LOAD_COMPLETE_FIFO_PTR_W = $clog2(LOAD_COMPLETE_FIFO_SZ);
    localparam int LOAD_COMPLETE_FIFO_CNT_W = $clog2(LOAD_COMPLETE_FIFO_SZ + 1);

    EX_CDB_PACKET load_complete_fifo [LOAD_COMPLETE_FIFO_SZ-1:0];
    EX_CDB_PACKET load_complete_enq_pkt, load_complete_head_pkt, complete_input_pkt;
    logic         load_complete_select;
    logic         load_complete_fifo_empty, load_complete_fifo_full;
    logic         load_complete_push, load_complete_pop;
    logic [LOAD_COMPLETE_FIFO_PTR_W-1:0] load_complete_head, load_complete_tail;
    logic [LOAD_COMPLETE_FIFO_CNT_W-1:0] load_complete_count;

    logic sys_complete_valid  [1:0];
    logic [$clog2(`ROB_SZ)-1:0] sys_complete_tag [1:0];
    logic [31:0]               sys_complete_value [1:0];
    logic                      sys_complete_branch_taken  [1:0];
    logic [31:0]               sys_complete_branch_target [1:0];
    logic                      complete_enable, complete_valid;
    logic                      rob_complete_valid, rs_complete_valid, issue_complete_valid;
    logic [$clog2(`ROB_SZ)-1:0] rob_complete_tag, rs_complete_tag, issue_complete_tag;
    logic [31:0]               rob_complete_value, rs_complete_value, issue_complete_value;
    logic                      rob_complete_branch_taken;
    logic [31:0]               rob_complete_branch_target;

    // Debug
    logic  rob_complete_dbg_valid [1:0];
    INST   rob_complete_dbg_inst  [1:0];
    logic [31:0] rob_complete_dbg_npc [1:0];

    assign complete_enable = 1'b1;

    always_ff @(posedge clock) begin
        if (reset || pipeline_flush) begin
            complete_reg <= '0;
        end else if (complete_enable) begin
            complete_reg       <= ex_cdb_output;
            complete_reg.valid <= ex_cdb_output.valid && ex_cdb_output.done;
            complete_reg.done  <= ex_cdb_output.valid && ex_cdb_output.done;
        end
    end

    always_comb begin
        load_complete_enq_pkt          = '0;
        load_complete_enq_pkt.valid    = 1;
        load_complete_enq_pkt.done     = 1;
        load_complete_enq_pkt.dest_tag = lsq_load_complete_tag;
        load_complete_enq_pkt.result   = lsq_load_complete_value;
    end

    assign load_complete_fifo_empty = (load_complete_count == '0);
    assign load_complete_fifo_full  = (load_complete_count == LOAD_COMPLETE_FIFO_CNT_W'(LOAD_COMPLETE_FIFO_SZ));
    assign load_complete_head_pkt   =  load_complete_fifo[load_complete_head];
    assign load_complete_select     = !load_complete_fifo_empty;
    assign load_complete_pop        =  load_complete_select;
    assign load_complete_push       =  lsq_load_complete_valid
                                       && (!load_complete_fifo_full || load_complete_pop);

    always_ff @(posedge clock) begin
        if (reset || pipeline_flush) begin
            load_complete_head  <= '0;
            load_complete_tail  <= '0;
            load_complete_count <= '0;
        end else begin
            if (load_complete_push)
                load_complete_fifo[load_complete_tail] <= load_complete_enq_pkt;
            case ({load_complete_push, load_complete_pop})
                2'b10: begin
                    load_complete_tail  <= load_complete_tail  + 1;
                    load_complete_count <= load_complete_count + 1;
                end
                2'b01: begin
                    load_complete_head  <= load_complete_head  + 1;
                    load_complete_count <= load_complete_count - 1;
                end
                2'b11: begin
                    load_complete_tail <= load_complete_tail + 1;
                    load_complete_head <= load_complete_head + 1;
                end
                default: begin end
            endcase
        end
    end

    // complete_input_pkt feeds stage_complete's RS bypass bus.
    // Port 0 (EX result) takes priority for back-to-back ALU deps.
    assign complete_input_pkt = complete_reg.valid    ? complete_reg :
                                load_complete_select  ? load_complete_head_pkt : '0;

    // CDB port 0: EX-side result
    assign sys_complete_valid[0]         = complete_reg.valid;
    assign sys_complete_tag[0]           = complete_reg.dest_tag;
    assign sys_complete_value[0]         = complete_reg.result;
    assign sys_complete_branch_taken[0]  = complete_reg.branch_taken;
    assign sys_complete_branch_target[0] = complete_reg.branch_target;

    // CDB port 1: load-FIFO drain
    assign sys_complete_valid[1]         = load_complete_select;
    assign sys_complete_tag[1]           = load_complete_head_pkt.dest_tag;
    assign sys_complete_value[1]         = load_complete_head_pkt.result;
    assign sys_complete_branch_taken[1]  = 1'b0;
    assign sys_complete_branch_target[1] = '0;

    // ================================================================
    // Stage instantiations
    // ================================================================

    // --- Fetch ---
    stage_fetch fetch_0 (
        .clock              (clock),
        .reset              (reset),
        .fetch_ctrl         (fetch_ctrl),
        .fetch_mem_in       (fetch_mem_in),
        .fetch_mem_grant    (fetch_mem_grant),
        .bp_update_en       (bp_update_en),
        .bp_update_pc       (bp_update_pc),
        .bp_actual_taken    (bp_actual_taken),
        .bp_actual_target   (bp_actual_target),
        .bp_update_pred_taken(bp_update_pred_taken),
        .bp_update_ghr      (bp_update_ghr),
        .ras_update_tos     (ras_update_tos),
        .fetch_mem_out      (fetch_mem_out),
        .fetch_pkt          (fetch_pkt)
    );

    always_ff @(posedge clock) begin
        if (reset || pipeline_flush) begin
            if_id_reg[0] <= '0;
            if_id_reg[1] <= '0;
        end else if (!front_stall) begin
            if_id_reg <= fetch_pkt;
        end
    end

    // --- Decode ---
    stage_decode decode_0 (
        .if_id_reg       (if_id_reg),
        .decode_packet_out(decode_pkt)
    );

    always_ff @(posedge clock) begin
        if (reset || pipeline_flush) begin
            decode_dispatch_reg[0] <= '0;
            decode_dispatch_reg[1] <= '0;
        end else begin
            if (decode_push) begin
                decode_dispatch_reg[0] <= decode_pkt[0];
                decode_dispatch_reg[1] <= decode_pkt[1];
            end else begin
                if (inst0_fire && inst1_fire) begin
                    decode_dispatch_reg[0] <= '0;
                    decode_dispatch_reg[1] <= '0;
                end else if (inst0_fire && !inst1_fire) begin
                    decode_dispatch_reg[0] <= decode_dispatch_reg[1];
                    decode_dispatch_reg[1] <= '0;
                end
            end
        end
    end

    // --- Dispatch (ID) ---
    stage_id id_0 (
        .clock              (clock),
        .reset              (reset),
        .decode_dispatch_reg(decode_dispatch_reg),
        .wb_regfile_en      (wb_regfile_en),
        .wb_regfile_idx     (wb_regfile_idx),
        .wb_regfile_data    (wb_regfile_data),
        .rs_full            (rs_full),
        .rob_full           (rob_full),
        .lq_full            (lq_full),
        .sq_full            (sq_full),
        .mt_src1_reg_0      (mt_src1_reg_0),      .mt_src2_reg_0      (mt_src2_reg_0),
        .mt_src1_reg_1      (mt_src1_reg_1),      .mt_src2_reg_1      (mt_src2_reg_1),
        .mt_src1_mapped_0   (mt_src1_mapped_0),   .mt_src2_mapped_0   (mt_src2_mapped_0),
        .mt_src1_mapped_1   (mt_src1_mapped_1),   .mt_src2_mapped_1   (mt_src2_mapped_1),
        .mt_src1_tag_0      (mt_src1_tag_0),      .mt_src2_tag_0      (mt_src2_tag_0),
        .mt_src1_tag_1      (mt_src1_tag_1),      .mt_src2_tag_1      (mt_src2_tag_1),
        .rob_tail_tag       (rob_tail_tag),
        .dispatch_lq_idx    (dispatch_lq_idx),    .dispatch_sq_idx    (dispatch_sq_idx),
        .rob_src1_lookup_tag_0(rob_src1_lookup_tag_0), .rob_src2_lookup_tag_0(rob_src2_lookup_tag_0),
        .rob_src1_lookup_tag_1(rob_src1_lookup_tag_1), .rob_src2_lookup_tag_1(rob_src2_lookup_tag_1),
        .rob_src1_ready_0   (rob_src1_ready_0),   .rob_src2_ready_0   (rob_src2_ready_0),
        .rob_src1_ready_1   (rob_src1_ready_1),   .rob_src2_ready_1   (rob_src2_ready_1),
        .rob_src1_value_0   (rob_src1_value_0),   .rob_src2_value_0   (rob_src2_value_0),
        .rob_src1_value_1   (rob_src1_value_1),   .rob_src2_value_1   (rob_src2_value_1),
        .mt_dispatch_en_0   (mt_dispatch_en_0),   .mt_dispatch_has_dest_0(mt_dispatch_has_dest_0),
        .mt_dispatch_dest_reg_0(mt_dispatch_dest_reg_0), .mt_dispatch_dest_tag_0(mt_dispatch_dest_tag_0),
        .mt_dispatch_en_1   (mt_dispatch_en_1),   .mt_dispatch_has_dest_1(mt_dispatch_has_dest_1),
        .mt_dispatch_dest_reg_1(mt_dispatch_dest_reg_1), .mt_dispatch_dest_tag_1(mt_dispatch_dest_tag_1),
        .rob_dispatch_en    (rob_dispatch_en),    .rob_dispatch_has_dest (rob_dispatch_has_dest),
        .rob_dispatch_dest_reg(rob_dispatch_dest_reg),
        .rob_dispatch_halt  (rob_dispatch_halt),  .rob_dispatch_illegal  (rob_dispatch_illegal),
        .rob_dispatch_is_branch(rob_dispatch_is_branch), .rob_dispatch_is_store(rob_dispatch_is_store),
        .rob_dispatch_pred_taken(rob_dispatch_pred_taken), .rob_dispatch_pred_target(rob_dispatch_pred_target),
        .rs_dispatch_en     (rs_dispatch_en),
        .lsq_dispatch_en    (lsq_dispatch_en),    .lsq_dispatch_pkt   (lsq_dispatch_pkt),
        .id_packet_out      (id_is_pkt),
        .dispatch_stall     (dispatch_stall)
    );

    // --- Map Table ---
    map_table mt_0 (
        .clock              (clock),
        .reset              (reset),
        .flush              (pipeline_flush),
        .src1_reg_0         (mt_src1_reg_0),      .src2_reg_0         (mt_src2_reg_0),
        .src1_reg_1         (mt_src1_reg_1),      .src2_reg_1         (mt_src2_reg_1),
        .src1_mapped_0      (mt_src1_mapped_0),   .src2_mapped_0      (mt_src2_mapped_0),
        .src1_mapped_1      (mt_src1_mapped_1),   .src2_mapped_1      (mt_src2_mapped_1),
        .src1_tag_0         (mt_src1_tag_0),      .src2_tag_0         (mt_src2_tag_0),
        .src1_tag_1         (mt_src1_tag_1),      .src2_tag_1         (mt_src2_tag_1),
        .dispatch_en_0      (mt_dispatch_en_0),   .dispatch_has_dest_0(mt_dispatch_has_dest_0),
        .dispatch_dest_reg_0(mt_dispatch_dest_reg_0), .dispatch_dest_tag_0(mt_dispatch_dest_tag_0),
        .dispatch_en_1      (mt_dispatch_en_1),   .dispatch_has_dest_1(mt_dispatch_has_dest_1),
        .dispatch_dest_reg_1(mt_dispatch_dest_reg_1), .dispatch_dest_tag_1(mt_dispatch_dest_tag_1),
        .commit_en_0        (mt_commit_en[0]),    .commit_has_dest_0  (mt_commit_has_dest[0]),
        .commit_dest_reg_0  (mt_commit_dest_reg[0]), .commit_dest_tag_0(mt_commit_dest_tag[0]),
        .commit_en_1        (mt_commit_en[1]),    .commit_has_dest_1  (mt_commit_has_dest[1]),
        .commit_dest_reg_1  (mt_commit_dest_reg[1]), .commit_dest_tag_1(mt_commit_dest_tag[1])
    );

    // --- ROB ---
    rob rob_0 (
        .clock              (clock),
        .reset              (reset),
        .pipeline_flush     (pipeline_flush),
        .dispatch_en        (rob_dispatch_en),    .dispatch_has_dest  (rob_dispatch_has_dest),
        .dispatch_dest_reg  (rob_dispatch_dest_reg),
        .dispatch_inst      (rob_dispatch_inst_in), .dispatch_npc      (rob_dispatch_npc_in),
        .dispatch_halt      (rob_dispatch_halt),  .dispatch_illegal   (rob_dispatch_illegal),
        .dispatch_is_branch (rob_dispatch_is_branch), .dispatch_is_store(rob_dispatch_is_store),
        .dispatch_pred_taken(rob_dispatch_pred_taken), .dispatch_pred_target(rob_dispatch_pred_target),
        .rob_full           (rob_full),
        .tail_tag           (rob_tail_tag),
        .src1_lookup_tag_0  (rob_src1_lookup_tag_0), .src2_lookup_tag_0(rob_src2_lookup_tag_0),
        .src1_lookup_tag_1  (rob_src1_lookup_tag_1), .src2_lookup_tag_1(rob_src2_lookup_tag_1),
        .src1_lookup_ready_0(rob_src1_ready_0),  .src2_lookup_ready_0(rob_src2_ready_0),
        .src1_lookup_ready_1(rob_src1_ready_1),  .src2_lookup_ready_1(rob_src2_ready_1),
        .src1_lookup_value_0(rob_src1_value_0),  .src2_lookup_value_0(rob_src2_value_0),
        .src1_lookup_value_1(rob_src1_value_1),  .src2_lookup_value_1(rob_src2_value_1),
        .complete_valid     (sys_complete_valid), .complete_tag       (sys_complete_tag),
        .complete_value     (sys_complete_value),
        .complete_branch_taken (sys_complete_branch_taken),
        .complete_branch_target(sys_complete_branch_target),
        .retire_en          (rob_retire_en),
        .retire_valid       (rob_retire_valid),   .retire_has_dest    (rob_retire_has_dest),
        .retire_dest_reg    (rob_retire_dest_reg), .retire_inst       (rob_retire_inst),
        .retire_value       (rob_retire_value),   .retire_npc         (rob_retire_npc),
        .retire_halt        (rob_retire_halt),    .retire_illegal     (rob_retire_illegal),
        .retire_is_store    (rob_retire_is_store),
        .retire_is_branch   (rob_retire_is_branch), .retire_branch_taken(rob_retire_branch_taken),
        .retire_branch_target(rob_retire_branch_target),
        .retire_pred_taken  (rob_retire_pred_taken), .retire_pred_target(rob_retire_pred_target),
        .retire_dest_tag    (rob_retire_dest_tag),
        .complete_dbg_valid (rob_complete_dbg_valid),
        .complete_dbg_inst  (rob_complete_dbg_inst),
        .complete_dbg_npc   (rob_complete_dbg_npc)
    );

    // --- Reservation Station ---
    rs rs_0 (
        .clock          (clock),
        .reset          (reset),
        .flush          (pipeline_flush),
        .issue_en       (rs_dispatch_en),
        .issue_pkt      (id_is_pkt),
        .rs_full        (rs_full),
        .complete_valid (sys_complete_valid),
        .complete_tag   (sys_complete_tag),
        .complete_value (sys_complete_value),
        .issue_clear_en (issue_en),
        .issue_clear_idx(issue_idx),
        .rs_table       (rs_table),
        .rs_older       (rs_older)
    );

    // --- Issue ---
    stage_is is_0 (
        .rs_table       (rs_table),
        .rs_older       (rs_older),
        .cdb_valid      (issue_complete_valid), .cdb_tag  (issue_complete_tag),  .cdb_value  (issue_complete_value),
        .cdb1_valid     (sys_complete_valid[1]), .cdb1_tag (sys_complete_tag[1]), .cdb1_value (sys_complete_value[1]),
        .ex_ready       (ex_ready),
        .issue_en       (issue_en),
        .issue_idx      (issue_idx),
        .is_packet      (is_pkt)
    );

    always_ff @(posedge clock) begin
        if (reset || pipeline_flush) is_ex_reg <= '0;
        else if (ex_ready)           is_ex_reg <= is_pkt;
    end

    // --- Execute ---
    stage_ex ex_0 (
        .clock      (clock),
        .reset      (reset),
        .flush      (pipeline_flush),
        .ex_input   (is_ex_reg),
        .ex_ready   (ex_ready),
        .cdb_output (ex_cdb_output),
        .ex_lsq_pkt (ex_lsq_pkt)
    );

    // --- LSQ ---
    LSQ lsq_0 (
        .clock              (clock),
        .reset              (reset),
        .flush              (pipeline_flush),
        .lsq_dispatch_en    (lsq_single_en),
        .dispatch_pkt       (lsq_single_pkt),
        .lq_full            (lq_full),
        .sq_full            (sq_full),
        .sq_empty           (sq_empty),
        .dispatch_lq_idx    (dispatch_lq_idx),
        .dispatch_sq_idx    (dispatch_sq_idx),
        .ex_lsq_pkt         (ex_lsq_pkt),
        .dcache_req_ready   (dcache_req_ready),
        .dcache_req_valid   (dcache_req_valid),
        .dcache_req_pkt     (dcache_req_pkt),
        .dcache_rsp_pkt     (dcache_rsp_pkt),
        .load_complete_valid(lsq_load_complete_valid),
        .load_complete_tag  (lsq_load_complete_tag),
        .load_complete_value(lsq_load_complete_value),
        .store_retire_en    (store_retire_en[0] | store_retire_en[1]),
        .store_retire_rob_tag(store_retire_en[0] ? store_retire_rob_tag[0] : store_retire_rob_tag[1]),
        .sq_has_committed_stores(sq_has_committed_stores)
    );

    // --- D-Cache ---
    dcache dcache_0 (
        .clock             (clock),
        .reset             (reset),
        .flush             (pipeline_flush),
        .req_valid         (dcache_req_valid),
        .req               (dcache_req_pkt),
        .req_ready         (dcache_req_ready),
        .rsp               (dcache_rsp_pkt),
        .Dmem2proc_response(dcache_mem_response),
        .Dmem2proc_data    (dcache_mem_data),
        .Dmem2proc_tag     (dcache_mem_tag),
        .proc2Dmem_command (proc2Dmem_command),
        .proc2Dmem_addr    (proc2Dmem_addr),
        .proc2Dmem_data    (proc2Dmem_data),
        .store_pending     (dcache_store_pending)
    );

    // --- Complete ---
    stage_complete complete_0 (
        .clock                 (clock),
        .reset                 (reset),
        .flush                 (pipeline_flush),
        .ex_cdb_in             (complete_input_pkt),
        .complete_valid        (complete_valid),
        .rob_complete_valid    (rob_complete_valid),
        .rob_complete_tag      (rob_complete_tag),
        .rob_complete_value    (rob_complete_value),
        .rob_complete_branch_taken  (),
        .rob_complete_branch_target (),
        .rs_complete_valid     (rs_complete_valid),
        .rs_complete_tag       (rs_complete_tag),
        .rs_complete_value     (rs_complete_value),
        .issue_complete_valid  (issue_complete_valid),
        .issue_complete_tag    (issue_complete_tag),
        .issue_complete_value  (issue_complete_value),
        .complete_pkt_out      ()
    );

    // --- Retire ---
    stage_retire retire_0 (
        .clock                  (clock),
        .reset                  (reset),
        .flush                  (pipeline_flush),
        .rob_retire_valid       (rob_retire_valid),
        .rob_retire_has_dest    (rob_retire_has_dest),
        .rob_retire_dest_reg    (rob_retire_dest_reg),
        .rob_retire_value       (rob_retire_value),
        .rob_retire_npc         (rob_retire_npc),
        .rob_retire_halt        (rob_retire_halt),
        .rob_retire_illegal     (rob_retire_illegal),
        .rob_retire_is_store    (rob_retire_is_store),
        .rob_retire_dest_tag    (rob_retire_dest_tag),
        .rob_retire_branch_target(rob_retire_branch_target),
        .rob_retire_is_branch   (rob_retire_is_branch),
        .rob_retire_branch_taken(rob_retire_branch_taken),
        .rob_retire_pred_taken  (rob_retire_pred_taken),
        .rob_retire_pred_target (rob_retire_pred_target),
        .sq_empty               (sq_empty),
        .branch_flush_en        (branch_flush_en),
        .branch_flush_pc        (branch_flush_pc),
        .bp_update_en           (bp_update_en),
        .bp_update_pc           (bp_update_pc),
        .bp_actual_taken        (bp_actual_taken),
        .bp_actual_target       (bp_actual_target),
        .bp_update_pred_taken   (bp_update_pred_taken),
        .bp_update_rob_tag      (bp_update_rob_tag),
        .rob_retire_en          (rob_retire_en),
        .wb_regfile_en          (wb_regfile_en),
        .wb_regfile_idx         (wb_regfile_idx),
        .wb_regfile_data        (wb_regfile_data),
        .mt_commit_en           (mt_commit_en),
        .mt_commit_has_dest     (mt_commit_has_dest),
        .mt_commit_dest_reg     (mt_commit_dest_reg),
        .mt_commit_dest_tag     (mt_commit_dest_tag),
        .retire_fire            (retire_fire),
        .retire_halt            (retire_halt),
        .retire_illegal         (retire_illegal),
        .store_retire_en        (store_retire_en),
        .store_retire_rob_tag   (store_retire_rob_tag),
        .sq_has_committed_stores(sq_has_committed_stores),
        .dcache_store_pending   (dcache_store_pending)
    );

    // ================================================================
    // Commit outputs & error status
    // ================================================================
    assign pipeline_completed_insts = {3'b0, rob_retire_en[0]} + {3'b0, rob_retire_en[1]};

    // Use gated retire_halt/illegal (not raw ROB head bits) so WFI waits
    // for pending stores to drain before signalling halt to the testbench.
    always_comb begin
        if      (retire_illegal[0] || retire_illegal[1]) pipeline_error_status = ILLEGAL_INST;
        else if (retire_halt[0]    || retire_halt[1])    pipeline_error_status = HALTED_ON_WFI;
        else                                             pipeline_error_status = NO_ERROR;
    end

    // Bug N3 fix: expose both retired commit channels cleanly without dropping slot 1.
    // Slot 0 uses the original port names (gated by rob_retire_en[0]) and slot 1 uses *_1.
    assign pipeline_commit_valid_0   = rob_retire_en[0];
    assign pipeline_commit_wr_en     = wb_regfile_en[0];
    assign pipeline_commit_wr_idx    = wb_regfile_idx[0];
    assign pipeline_commit_wr_data   = wb_regfile_data[0];
    assign pipeline_commit_NPC       = rob_retire_npc[0];

    assign pipeline_commit_valid_1   = rob_retire_en[1];
    assign pipeline_commit_wr_en_1   = wb_regfile_en[1];
    assign pipeline_commit_wr_idx_1  = wb_regfile_idx[1];
    assign pipeline_commit_wr_data_1 = wb_regfile_data[1];
    assign pipeline_commit_NPC_1     = rob_retire_npc[1];

    // ================================================================
    // Debug signal assignments
    // ================================================================
    assign if_NPC_dbg       = if_id_reg[0].NPC;
    assign if_inst_dbg      = if_id_reg[0].inst.inst;
    assign if_valid_dbg     = if_id_reg[0].valid;
    assign if_id_NPC_dbg    = decode_dispatch_reg[0].NPC;
    assign if_id_inst_dbg   = decode_dispatch_reg[0].inst.inst;
    assign if_id_valid_dbg  = decode_dispatch_reg[0].valid;
    assign is_ex_reg_dbg    = is_ex_reg;
    assign ex_mem_NPC_dbg   = rob_complete_dbg_npc[0];
    assign ex_mem_inst_dbg  = rob_complete_dbg_inst[0].inst;
    assign ex_mem_valid_dbg = rob_complete_dbg_valid[0];
    assign mem_wb_NPC_dbg   = rob_retire_npc[0];
    assign mem_wb_inst_dbg  = rob_retire_inst[0].inst;
    assign mem_wb_valid_dbg = rob_retire_valid[0];
    // id_ex signals (between decode-dispatch and IS) not directly available
    assign id_ex_NPC_dbg    = '0;
    assign id_ex_inst_dbg   = '0;
    assign id_ex_valid_dbg  = '0;

endmodule
