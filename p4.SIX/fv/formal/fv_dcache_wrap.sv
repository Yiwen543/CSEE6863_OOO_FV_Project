`include "verilog/sys_defs.svh"

// Pure black-box formal harness for dcache + victim_cache (zero hierarchical refs!).
// Tracks a symbolic watched cache line (watched_key, including legal address 0x0000).
// Models a compliant pipelined test/mem.sv memory with legal backpressure (response == 0).
module fv_dcache_wrap (
    input  logic             clock,
    input  logic             reset,
    input  logic             flush,

    input  logic [12:0]      sym_line_key,

    input  logic             req_valid,
    input  BUS_COMMAND       req_cmd,
    input  logic [15:0]      req_addr_lo,
    input  logic [31:0]      req_store_data,
    input  MEM_SIZE          req_mem_size,
    input  logic             req_rd_unsigned,
    input  logic [3:0]       req_rob_tag,
    input  logic [3:0]       req_lsq_idx,

    input  logic             mem_accept_req,
    input  logic [3:0]       mem_alloc_tag,
    input  logic             mem_return_en,
    input  logic [3:0]       mem_return_tag,
    input  logic [63:0]      mem_other_data,

    output logic             env_ok,
    output logic             p10_load_rsp_coherent,
    output logic             p10_mem_store_coherent,
    output logic             p9_no_phantom_bus_after_flush,
    output logic             c_load_hit,
    output logic             c_store_hit_bp,
    output logic             c_low_addr_zero_load,
    output logic             c_store_miss_drain
);

    DCACHE_REQ_PACKET req;
    always_comb begin
        req             = '0;
        req.valid       = req_valid;
        req.command     = req_cmd;
        req.addr        = {16'b0, req_addr_lo};
        req.store_data  = req_store_data;
        req.mem_size    = req_mem_size;
        req.rd_unsigned = req_rd_unsigned;
        req.rob_tag     = req_rob_tag;
        req.lsq_idx     = req_lsq_idx;
    end

    logic             req_ready;
    DCACHE_RSP_PACKET rsp;
    logic [3:0]       Dmem2proc_response;
    logic [63:0]      Dmem2proc_data;
    logic [3:0]       Dmem2proc_tag;
    logic [1:0]       proc2Dmem_command;
    logic [`XLEN-1:0] proc2Dmem_addr;
    logic [63:0]      proc2Dmem_data;
    logic             store_pending;

    dcache dut (
        .clock              (clock),
        .reset              (reset),
        .flush              (flush),
        .req_valid          (req_valid),
        .req                (req),
        .req_ready          (req_ready),
        .rsp                (rsp),
        .Dmem2proc_response (Dmem2proc_response),
        .Dmem2proc_data     (Dmem2proc_data),
        .Dmem2proc_tag      (Dmem2proc_tag),
        .proc2Dmem_command  (proc2Dmem_command),
        .proc2Dmem_addr     (proc2Dmem_addr),
        .proc2Dmem_data     (proc2Dmem_data),
        .store_pending      (store_pending)
    );

    function automatic logic [63:0] ref_merge(
        input logic [63:0] line, input logic [31:0] addr,
        input logic [31:0] sdata, input MEM_SIZE msz);
        logic [63:0] res;
        begin
            res = line;
            case (msz)
                BYTE: begin
                    case (addr[2:0])
                        3'd0: res[7:0]   = sdata[7:0];
                        3'd1: res[15:8]  = sdata[7:0];
                        3'd2: res[23:16] = sdata[7:0];
                        3'd3: res[31:24] = sdata[7:0];
                        3'd4: res[39:32] = sdata[7:0];
                        3'd5: res[47:40] = sdata[7:0];
                        3'd6: res[55:48] = sdata[7:0];
                        3'd7: res[63:56] = sdata[7:0];
                    endcase
                end
                HALF: begin
                    case (addr[2:1])
                        2'd0: res[15:0]  = sdata[15:0];
                        2'd1: res[31:16] = sdata[15:0];
                        2'd2: res[47:32] = sdata[15:0];
                        2'd3: res[63:48] = sdata[15:0];
                    endcase
                end
                default: begin
                    if (addr[2]) res[63:32] = sdata;
                    else         res[31:0]  = sdata;
                end
            endcase
            ref_merge = res;
        end
    endfunction

    function automatic logic [31:0] ref_extract(
        input logic [63:0] line, input logic [31:0] addr,
        input MEM_SIZE msz, input logic rd_u);
        logic [7:0]  b;
        logic [15:0] h;
        logic [31:0] w;
        begin
            case (addr[2:0])
                3'd0: b = line[7:0];
                3'd1: b = line[15:8];
                3'd2: b = line[23:16];
                3'd3: b = line[31:24];
                3'd4: b = line[39:32];
                3'd5: b = line[47:40];
                3'd6: b = line[55:48];
                3'd7: b = line[63:56];
            endcase
            case (addr[2:1])
                2'd0: h = line[15:0];
                2'd1: h = line[31:16];
                2'd2: h = line[47:32];
                2'd3: h = line[63:48];
            endcase
            w = addr[2] ? line[63:32] : line[31:0];
            case (msz)
                BYTE:    ref_extract = rd_u ? {24'b0, b} : {{24{b[7]}}, b};
                HALF:    ref_extract = rd_u ? {16'b0, h} : {{16{h[15]}}, h};
                default: ref_extract = w;
            endcase
        end
    endfunction

    logic [12:0] watched_key;
    logic [63:0] shadow_line;
    logic [63:0] mem_line;

    // 4-tag subset of 1..15 is plenty to exhaustively cover 4-entry MSHR concurrency
    logic [4:1]  tag_busy;
    logic [4:1]  tag_is_watched;
    logic [63:0] tag_data [4:1];

    wire bus_valid_cmd    = (proc2Dmem_command == BUS_LOAD) || (proc2Dmem_command == BUS_STORE);
    wire bus_addr_aligned = (proc2Dmem_addr[2:0] == 3'b0) && (proc2Dmem_addr < `MEM_SIZE_IN_BYTES);

    wire tag_alloc_in_range = (mem_alloc_tag >= 4'd1) && (mem_alloc_tag <= 4'd4);
    wire tag_ret_in_range   = (mem_return_tag >= 4'd1) && (mem_return_tag <= 4'd4);

    wire can_alloc_tag = bus_valid_cmd && bus_addr_aligned && mem_accept_req &&
                         tag_alloc_in_range && !tag_busy[mem_alloc_tag[2:0]];
    assign Dmem2proc_response = can_alloc_tag ? mem_alloc_tag : 4'd0;

    wire can_ret_tag = mem_return_en && tag_ret_in_range && tag_busy[mem_return_tag[2:0]];
    assign Dmem2proc_tag  = can_ret_tag ? mem_return_tag : 4'd0;
    assign Dmem2proc_data = can_ret_tag ?
                            (tag_is_watched[mem_return_tag[2:0]] ? tag_data[mem_return_tag[2:0]] : mem_other_data)
                            : 64'b0;

    // Track in-flight load to watched_key and active LQ slot mask (LSQ invariant:
    // each LQ entry can have at most one in-flight BUS_LOAD in dcache at a time).
    logic        past_valid, prev_flush;
    logic        pend_ld_valid;
    logic [31:0] pend_ld_expect;
    logic [3:0]  pend_ld_rob_tag;
    logic [3:0]  pend_ld_lsq_idx;
    logic [15:0] inflight_lsq_mask;

    wire req_fire = req_valid && req_ready;
    wire req_watched = (req_addr_lo[15:3] == watched_key);
    wire same_cycle_ld_rsp = req_fire && (req_cmd == BUS_LOAD) && rsp.valid &&
                             (rsp.rob_tag == req_rob_tag) && (rsp.lsq_idx == req_lsq_idx);

    // Legal LSQ & memory interface assumptions
    wire req_cmd_legal = !req_valid || (req_cmd == BUS_LOAD) || (req_cmd == BUS_STORE);
    wire req_sz_legal  = !req_valid || (req_mem_size == BYTE) || (req_mem_size == HALF) || (req_mem_size == WORD);
    wire req_aligned   = !req_valid || (req_mem_size == BYTE) ||
                         (req_mem_size == HALF && req_addr_lo[0] == 1'b0) ||
                         (req_mem_size == WORD && req_addr_lo[1:0] == 2'b00);
    // In real LSQ, a load to watched_key is never issued while a store to watched_key
    // hasn't updated shadow yet (wait: LSQ drains retired stores before younger loads if
    // same word, and dcache stalls same-line requests while store-miss MSHR is active).
    // Also LSQ does not issue a brand-new speculative load on a flush cycle if gated,
    // wait — CURRENT LSQ.sv DOES NOT gate dcache_req_valid with !flush! So we do NOT
    // assume !flush for req_valid! That way we catch BOTH N2 paths!
    // CEGER refinement from upstream LSQ+ROB contract:
    // While watched load miss (pend_ld_rob_tag, pend_ld_lsq_idx) is in flight,
    // no other load may reuse its exact (rob_tag, lsq_idx) pair, and LSQ stalls
    // younger loads/stores to the same line while pend_ld_valid or store_pending.
    wire no_load_while_pend_watched = !(req_valid && (req_cmd == BUS_LOAD) && req_watched && pend_ld_valid);
    wire no_tag_collision_pend_ld   = !(req_valid && (req_cmd == BUS_LOAD) && inflight_lsq_mask[req_lsq_idx]);
    wire mem_ctrl_legal = (!mem_accept_req || (tag_alloc_in_range && !tag_busy[mem_alloc_tag[2:0]])) &&
                          (!mem_return_en  || (tag_ret_in_range && tag_busy[mem_return_tag[2:0]]));

    assign env_ok = req_cmd_legal && req_sz_legal && req_aligned &&
                    no_load_while_pend_watched && no_tag_collision_pend_ld && mem_ctrl_legal;

    always_ff @(posedge clock) begin
        if (reset) begin
            past_valid     <= 1'b0;
            prev_flush     <= 1'b0;
            watched_key    <= sym_line_key;
            shadow_line    <= 64'h0123_4567_89ab_cdef;
            mem_line       <= 64'h0123_4567_89ab_cdef;
            tag_busy       <= '0;
            tag_is_watched <= '0;
            for (int t = 1; t <= 4; t++) tag_data[t] <= '0;
            pend_ld_valid     <= 1'b0;
            pend_ld_expect    <= '0;
            pend_ld_rob_tag   <= '0;
            pend_ld_lsq_idx   <= '0;
            inflight_lsq_mask <= 16'b0;
        end else begin
            past_valid <= 1'b1;
            prev_flush <= flush;

            if (can_ret_tag) begin
                tag_busy[mem_return_tag[2:0]] <= 1'b0;
            end
            if (can_alloc_tag) begin
                if (proc2Dmem_command == BUS_LOAD) begin
                    tag_busy[mem_alloc_tag[2:0]]       <= 1'b1;
                    tag_is_watched[mem_alloc_tag[2:0]] <= (proc2Dmem_addr[15:3] == watched_key);
                    tag_data[mem_alloc_tag[2:0]]       <= mem_line;
                end else if (proc2Dmem_command == BUS_STORE) begin
                    if (proc2Dmem_addr[15:3] == watched_key) begin
                        mem_line <= proc2Dmem_data;
                    end
                end
            end

            if (req_fire && (req_cmd == BUS_STORE) && req_watched) begin
                shadow_line <= ref_merge(shadow_line, {16'b0, req_addr_lo}, req_store_data, req_mem_size);
            end

            if (flush) begin
                pend_ld_valid     <= 1'b0;
                inflight_lsq_mask <= 16'b0;
            end else begin
                if (rsp.valid) begin
                    inflight_lsq_mask[rsp.lsq_idx] <= 1'b0;
                end
                if (req_fire && (req_cmd == BUS_LOAD) && !same_cycle_ld_rsp) begin
                    inflight_lsq_mask[req_lsq_idx] <= 1'b1;
                end
                if (rsp.valid && pend_ld_valid &&
                    (rsp.rob_tag == pend_ld_rob_tag) && (rsp.lsq_idx == pend_ld_lsq_idx)) begin
                    pend_ld_valid <= 1'b0;
                end
                if (req_fire && (req_cmd == BUS_LOAD) && req_watched && !same_cycle_ld_rsp) begin
                    pend_ld_valid   <= 1'b1;
                    pend_ld_expect  <= ref_extract(shadow_line, {16'b0, req_addr_lo}, req_mem_size, req_rd_unsigned);
                    pend_ld_rob_tag <= req_rob_tag;
                    pend_ld_lsq_idx <= req_lsq_idx;
                end
            end
        end
    end

    wire [31:0] expect_same_cycle = ref_extract(shadow_line, {16'b0, req_addr_lo}, req_mem_size, req_rd_unsigned);

    // P10 Load Coherence: catches N2 zombie-MSHR corrupting line 0x0000 AND any L1/VC/merge bug!
    assign p10_load_rsp_coherent = !past_valid || (
        (!same_cycle_ld_rsp || !req_watched || (rsp.load_data == expect_same_cycle)) &&
        (!(rsp.valid && pend_ld_valid && (rsp.rob_tag == pend_ld_rob_tag) && (rsp.lsq_idx == pend_ld_lsq_idx)) ||
         (rsp.load_data == pend_ld_expect))
    );

    // P10 Store Coherence (catches C1): whenever dcache reports !store_pending, backing memory MUST equal shadow!
    assign p10_mem_store_coherent = !past_valid || store_pending || (mem_line == shadow_line);

    // P9: On the cycle immediately after flush (when no committed store is pending),
    // dcache must NOT drive a speculative BUS_LOAD from a surviving/newly-allocated flush-cycle load MSHR!
    assign p9_no_phantom_bus_after_flush = !past_valid || !prev_flush || store_pending ||
                                           (proc2Dmem_command != BUS_LOAD);

    // Covers
    assign c_load_hit           = past_valid && same_cycle_ld_rsp && req_watched;
    assign c_store_hit_bp       = past_valid && req_valid && (req_cmd == BUS_STORE) && req_watched && !mem_accept_req;
    assign c_low_addr_zero_load = past_valid && (watched_key == 13'd0) && same_cycle_ld_rsp && req_watched;
    assign c_store_miss_drain   = past_valid && (proc2Dmem_command == BUS_STORE) && can_alloc_tag && (proc2Dmem_addr[15:3] == watched_key);

endmodule
