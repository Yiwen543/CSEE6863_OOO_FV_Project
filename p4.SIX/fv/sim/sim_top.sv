`include "verilog/sys_defs.svh"

module sim_top (
    input  logic        clock,
    input  logic        reset,

    // External memory interface (driven by C++ memory model matching test/mem.sv)
    input  logic [3:0]  mem2proc_response,
    input  logic [63:0] mem2proc_data,
    input  logic [3:0]  mem2proc_tag,

    output logic [1:0]       proc2mem_command,
    output logic [`XLEN-1:0] proc2mem_addr,
    output logic [63:0]      proc2mem_data,

    // Standard top-level commit outputs (both slot 0 and slot 1 after N3 fix)
    output logic [3:0]       pipeline_completed_insts,
    output EXCEPTION_CODE    pipeline_error_status,
    output logic [4:0]       pipeline_commit_wr_idx,
    output logic [`XLEN-1:0] pipeline_commit_wr_data,
    output logic             pipeline_commit_wr_en,
    output logic [`XLEN-1:0] pipeline_commit_NPC,
    output logic             pipeline_commit_valid_0,
    output logic             pipeline_commit_valid_1,
    output logic [4:0]       pipeline_commit_wr_idx_1,
    output logic [`XLEN-1:0] pipeline_commit_wr_data_1,
    output logic             pipeline_commit_wr_en_1,
    output logic [`XLEN-1:0] pipeline_commit_NPC_1,

    // Hierarchical observation probes (read-only) for dual-slot retire & regfile checking
    output logic             retire_en_0,
    output logic             retire_en_1,
    output logic [31:0]      retire_npc_0,
    output logic [31:0]      retire_npc_1,
    output logic [31:0]      retire_inst_0,
    output logic [31:0]      retire_inst_1,
    output logic             wb_en_0,
    output logic             wb_en_1,
    output logic [4:0]       wb_idx_0,
    output logic [4:0]       wb_idx_1,
    output logic [31:0]      wb_data_0,
    output logic [31:0]      wb_data_1,
    output logic             retire_halt_0,
    output logic             retire_halt_1,
    output logic             retire_illegal_0,
    output logic             retire_illegal_1,
    output logic             flush_obs,
    output logic             store_retire_0,
    output logic             store_retire_1,
    output logic             lsq_valid_load_rsp,
    output logic             lsq_dcache_req_valid,
    output logic             lsq_dcache_req_ready,
    output logic [1:0]       lsq_dcache_req_cmd,
    output logic             lsq_store_issue_fire,
    output logic             dcache_store_hit_fires,
    output logic [3:0]       dcache_mshr_zombie_vec,
    output logic             icache_launch_demand,
    output logic             icache_waiting_tag,
    output logic [3:0]       icache_mem_rsp,
    output logic             ras_update_en_obs,
    output logic [31:0]      arch_regs [31:0]
);

    logic [`XLEN-1:0] if_NPC_dbg, if_id_NPC_dbg, id_ex_NPC_dbg, ex_mem_NPC_dbg, mem_wb_NPC_dbg;
    logic [31:0]      if_inst_dbg, if_id_inst_dbg, id_ex_inst_dbg, ex_mem_inst_dbg, mem_wb_inst_dbg;
    logic             if_valid_dbg, if_id_valid_dbg, id_ex_valid_dbg, ex_mem_valid_dbg, mem_wb_valid_dbg;
    IS_EX_PACKET      is_ex_reg_dbg;

    pipeline core (
        .clock                    (clock),
        .reset                    (reset),
        .mem2proc_response        (mem2proc_response),
        .mem2proc_data            (mem2proc_data),
        .mem2proc_tag             (mem2proc_tag),
        .proc2mem_command         (proc2mem_command),
        .proc2mem_addr            (proc2mem_addr),
        .proc2mem_data            (proc2mem_data),
        .pipeline_completed_insts (pipeline_completed_insts),
        .pipeline_error_status    (pipeline_error_status),
        .pipeline_commit_wr_idx   (pipeline_commit_wr_idx),
        .pipeline_commit_wr_data  (pipeline_commit_wr_data),
        .pipeline_commit_wr_en    (pipeline_commit_wr_en),
        .pipeline_commit_NPC      (pipeline_commit_NPC),
        .pipeline_commit_valid_0  (pipeline_commit_valid_0),
        .pipeline_commit_valid_1  (pipeline_commit_valid_1),
        .pipeline_commit_wr_idx_1 (pipeline_commit_wr_idx_1),
        .pipeline_commit_wr_data_1(pipeline_commit_wr_data_1),
        .pipeline_commit_wr_en_1  (pipeline_commit_wr_en_1),
        .pipeline_commit_NPC_1    (pipeline_commit_NPC_1),
        .if_NPC_dbg               (if_NPC_dbg),
        .if_inst_dbg              (if_inst_dbg),
        .if_valid_dbg             (if_valid_dbg),
        .if_id_NPC_dbg            (if_id_NPC_dbg),
        .if_id_inst_dbg           (if_id_inst_dbg),
        .if_id_valid_dbg          (if_id_valid_dbg),
        .id_ex_NPC_dbg            (id_ex_NPC_dbg),
        .id_ex_inst_dbg           (id_ex_inst_dbg),
        .id_ex_valid_dbg          (id_ex_valid_dbg),
        .is_ex_reg_dbg            (is_ex_reg_dbg),
        .ex_mem_NPC_dbg           (ex_mem_NPC_dbg),
        .ex_mem_inst_dbg          (ex_mem_inst_dbg),
        .ex_mem_valid_dbg         (ex_mem_valid_dbg),
        .mem_wb_NPC_dbg           (mem_wb_NPC_dbg),
        .mem_wb_inst_dbg          (mem_wb_inst_dbg),
        .mem_wb_valid_dbg         (mem_wb_valid_dbg)
    );

    assign retire_en_0      = core.rob_retire_en[0];
    assign retire_en_1      = core.rob_retire_en[1];
    assign retire_npc_0     = core.rob_retire_npc[0];
    assign retire_npc_1     = core.rob_retire_npc[1];
    assign retire_inst_0    = core.rob_retire_inst[0].inst;
    assign retire_inst_1    = core.rob_retire_inst[1].inst;
    assign wb_en_0          = core.wb_regfile_en[0];
    assign wb_en_1          = core.wb_regfile_en[1];
    assign wb_idx_0         = core.wb_regfile_idx[0];
    assign wb_idx_1         = core.wb_regfile_idx[1];
    assign wb_data_0        = core.wb_regfile_data[0];
    assign wb_data_1        = core.wb_regfile_data[1];
    assign retire_halt_0    = core.retire_halt[0];
    assign retire_halt_1    = core.retire_halt[1];
    assign retire_illegal_0 = core.retire_illegal[0];
    assign retire_illegal_1 = core.retire_illegal[1];
    assign flush_obs        = core.pipeline_flush;
    assign store_retire_0   = core.store_retire_en[0];
    assign store_retire_1   = core.store_retire_en[1];

    assign lsq_valid_load_rsp   = core.lsq_0.valid_load_rsp;
    assign lsq_dcache_req_valid = core.lsq_0.dcache_req_valid;
    assign lsq_dcache_req_ready = core.lsq_0.dcache_req_ready;
    assign lsq_dcache_req_cmd   = core.lsq_0.dcache_req_pkt.command;
    assign lsq_store_issue_fire = core.lsq_0.store_issue_fire;
    assign dcache_store_hit_fires = core.dcache_0.store_hit_fires_bus_now;

    genvar m;
    generate
        for (m = 0; m < 4; m = m + 1) begin : gen_zombie
            // Zombie MSHR: LOAD_WAIT_DATA with cleared orig_req.valid == 0
            assign dcache_mshr_zombie_vec[m] =
                (core.dcache_0.mshr[m].phase == MSHR_LOAD_WAIT_DATA) &&
                (!core.dcache_0.mshr[m].orig_req.valid);
        end
    endgenerate

    assign icache_launch_demand = core.fetch_0.icache_0.launch_demand;
    assign icache_waiting_tag   = core.fetch_0.icache_0.waiting_for_mem_tag;
    assign icache_mem_rsp       = core.fetch_0.icache_0.Imem2proc_response;
    assign ras_update_en_obs    = core.fetch_0.ras_0.update_en;

    genvar r;
    generate
        for (r = 0; r < 32; r = r + 1) begin : gen_regs
            assign arch_regs[r] = (r == 0) ? 32'b0 : core.id_0.regfile_0.registers[r];
        end
    endgenerate

endmodule
