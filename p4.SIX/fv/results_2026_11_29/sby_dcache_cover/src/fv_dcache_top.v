module fv_dcache_top (
    input  wire        clock,
    input  wire        reset,
    input  wire        flush,
    input  wire [12:0] sym_line_key,
    input  wire        req_valid,
    input  wire [1:0]  req_cmd,
    input  wire [15:0] req_addr_lo,
    input  wire [31:0] req_store_data,
    input  wire [1:0]  req_mem_size,
    input  wire        req_rd_unsigned,
    input  wire [3:0]  req_rob_tag,
    input  wire [3:0]  req_lsq_idx,
    input  wire        mem_accept_req,
    input  wire [3:0]  mem_alloc_tag,
    input  wire        mem_return_en,
    input  wire [3:0]  mem_return_tag,
    input  wire [63:0] mem_other_data
);
    wire env_ok;
    wire p10_load_rsp_coherent, p10_mem_store_coherent, p9_no_phantom_bus_after_flush;
    wire c_load_hit, c_store_hit_bp, c_low_addr_zero_load, c_store_miss_drain;

    fv_dcache_wrap u_wrap (
        .clock(clock), .reset(reset), .flush(flush),
        .sym_line_key(sym_line_key),
        .req_valid(req_valid), .req_cmd(req_cmd), .req_addr_lo(req_addr_lo),
        .req_store_data(req_store_data), .req_mem_size(req_mem_size),
        .req_rd_unsigned(req_rd_unsigned), .req_rob_tag(req_rob_tag), .req_lsq_idx(req_lsq_idx),
        .mem_accept_req(mem_accept_req), .mem_alloc_tag(mem_alloc_tag),
        .mem_return_en(mem_return_en), .mem_return_tag(mem_return_tag),
        .mem_other_data(mem_other_data),
        .env_ok(env_ok),
        .p10_load_rsp_coherent(p10_load_rsp_coherent),
        .p10_mem_store_coherent(p10_mem_store_coherent),
        .p9_no_phantom_bus_after_flush(p9_no_phantom_bus_after_flush),
        .c_load_hit(c_load_hit),
        .c_store_hit_bp(c_store_hit_bp),
        .c_low_addr_zero_load(c_low_addr_zero_load),
        .c_store_miss_drain(c_store_miss_drain)
    );

`ifdef FORMAL
    reg f_init;
    initial f_init = 1'b1;
    always @(posedge clock) f_init <= 1'b0;

    always @(posedge clock) begin
        if (f_init) assume(reset);
        else        assume(!reset);
        assume(env_ok);

        if (!reset) begin
            // All 3 P9/P10 assertions unconditionally enabled (discharges LSQ.sv:562 visibility contract)
            assert(p10_load_rsp_coherent);
            assert(p10_mem_store_coherent);
            assert(p9_no_phantom_bus_after_flush);
            cover(c_load_hit);
            cover(c_store_hit_bp);
            cover(c_low_addr_zero_load);
            cover(c_store_miss_drain);
        end
    end
`endif
endmodule
