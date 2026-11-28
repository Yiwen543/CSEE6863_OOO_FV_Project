`include "verilog/sys_defs.svh"

module unit_lsq_top (
    input  logic        clock,
    input  logic        reset,
    input  logic        flush,
    input  logic        lsq_dispatch_en,
    input  logic        disp_is_load,
    input  logic        disp_is_store,
    input  logic [3:0]  disp_rob_tag,
    input  logic [1:0]  disp_mem_size,
    input  logic        disp_rd_unsigned,
    output logic        lq_full,
    output logic        sq_full,
    output logic        sq_empty,
    output logic        sq_has_committed_stores,
    output logic [3:0]  dispatch_lq_idx,
    output logic [3:0]  dispatch_sq_idx,

    input  logic        ex_valid,
    input  logic [3:0]  ex_lsq_idx,
    input  logic [3:0]  ex_rob_tag,
    input  logic [31:0] ex_addr,
    input  logic [31:0] ex_store_data,

    input  logic        dcache_req_ready,
    output logic        dcache_req_valid,
    output logic [1:0]  dcache_req_cmd,
    output logic [31:0] dcache_req_addr,
    output logic [31:0] dcache_req_store_data,
    output logic [1:0]  dcache_req_mem_size,
    output logic [3:0]  dcache_req_rob_tag,
    output logic [3:0]  dcache_req_lsq_idx,

    input  logic        dcache_rsp_valid,
    input  logic [31:0] dcache_rsp_load_data,
    input  logic [3:0]  dcache_rsp_rob_tag,
    input  logic [3:0]  dcache_rsp_lsq_idx,

    output logic        load_complete_valid,
    output logic [3:0]  load_complete_tag,
    output logic [31:0] load_complete_value,

    input  logic        store_retire_en
);
    LSQ_DISPATCH_PACKET dpkt;
    EX_LSQ_PACKET       epkt;
    DCACHE_REQ_PACKET   req_pkt;
    DCACHE_RSP_PACKET   rsp_pkt;

    always_comb begin
        dpkt = '0;
        dpkt.valid       = lsq_dispatch_en;
        dpkt.is_load     = disp_is_load;
        dpkt.is_store    = disp_is_store;
        dpkt.rob_tag     = disp_rob_tag;
        dpkt.mem_size    = MEM_SIZE'(disp_mem_size);
        dpkt.rd_unsigned = disp_rd_unsigned;

        epkt = '0;
        epkt.valid      = ex_valid;
        epkt.lsq_idx    = ex_lsq_idx;
        epkt.rob_tag    = ex_rob_tag;
        epkt.addr       = ex_addr;
        epkt.store_data = ex_store_data;

        rsp_pkt = '0;
        rsp_pkt.valid     = dcache_rsp_valid;
        rsp_pkt.load_data = dcache_rsp_load_data;
        rsp_pkt.rob_tag   = dcache_rsp_rob_tag;
        rsp_pkt.lsq_idx   = dcache_rsp_lsq_idx;
    end

    LSQ dut (
        .clock(clock), .reset(reset), .flush(flush),
        .lsq_dispatch_en(lsq_dispatch_en), .dispatch_pkt(dpkt),
        .lq_full(lq_full), .sq_full(sq_full), .sq_empty(sq_empty),
        .dispatch_lq_idx(dispatch_lq_idx), .dispatch_sq_idx(dispatch_sq_idx),
        .ex_lsq_pkt(epkt),
        .dcache_req_ready(dcache_req_ready),
        .dcache_req_valid(dcache_req_valid),
        .dcache_req_pkt(req_pkt),
        .dcache_rsp_pkt(rsp_pkt),
        .load_complete_valid(load_complete_valid),
        .load_complete_tag(load_complete_tag),
        .load_complete_value(load_complete_value),
        .store_retire_en(store_retire_en),
        .store_retire_rob_tag(4'd0),
        .sq_has_committed_stores(sq_has_committed_stores)
    );

    assign dcache_req_cmd        = req_pkt.command;
    assign dcache_req_addr       = req_pkt.addr;
    assign dcache_req_store_data = req_pkt.store_data;
    assign dcache_req_mem_size   = req_pkt.mem_size;
    assign dcache_req_rob_tag    = req_pkt.rob_tag;
    assign dcache_req_lsq_idx    = req_pkt.lsq_idx;
endmodule
