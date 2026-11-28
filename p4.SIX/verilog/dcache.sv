/////////////////////////////////////////////////////////////////////////
//                                                                     //
//   Modulename :  dcache.sv (non-blocking)                            //
//                                                                     //
//  Description :  L1 dcache with:                                     //
//                   - 2-way set-associative + true-LRU (1 bit/set)    //
//                   - 4-entry FIFO victim cache (combinational lookup)//
//                   - 4-entry MSHR for outstanding load/store-miss    //
//                                                                     //
//  Memory pipeline:                                                   //
//    Hit on L1 (load/store) → respond same cycle.                     //
//    L1 miss + VC hit → swap (same cycle, no memory).                 //
//    L1 miss + VC miss + MSHR slot free → allocate MSHR, fire later.  //
//    L1 miss + VC miss + MSHR full → req_ready=0 (back-pressure).     //
//                                                                     //
//  MSHR phases:                                                       //
//    INVALID         — slot free.                                     //
//    LOAD_FIRE       — drive BUS_LOAD until memory assigns mem_tag.   //
//    LOAD_WAIT_DATA  — wait for memory to return data with mem_tag.   //
//    STORE_FIRE      — (store-miss) refill done; drive BUS_STORE.     //
//                                                                     //
//  Bus priority each cycle:                                           //
//    1. MSHR with STORE_FIRE phase  (drain pending writebacks)        //
//    2. MSHR with LOAD_FIRE phase   (kick off new fetches)            //
//    3. Same-cycle store hit / VC store hit (req_ready gates this)    //
//                                                                     //
/////////////////////////////////////////////////////////////////////////

`include "verilog/sys_defs.svh"

// L1 dcache geometry — total 32 entries split into 2 ways × 16 sets.
`define DCACHE_WAYS      2
`define DCACHE_SETS      16
`define DCACHE_IDX_BITS  $clog2(`DCACHE_SETS)
`define DCACHE_WAY_BITS  $clog2(`DCACHE_WAYS)
`define DCACHE_TAG_BITS  (13 - `DCACHE_IDX_BITS)

// MSHR config.
`define MSHR_SIZE      4
`define MSHR_IDX_BITS  $clog2(`MSHR_SIZE)

typedef struct packed {
    logic [63:0]                 data;
    logic [`DCACHE_TAG_BITS-1:0] tags;
    logic                        valid;
} DCACHE_ENTRY;

typedef enum logic [1:0] {
    MSHR_INVALID        = 2'd0,
    MSHR_LOAD_FIRE      = 2'd1, // BUS_LOAD pending; mem hasn't assigned a tag yet
    MSHR_LOAD_WAIT_DATA = 2'd2, // mem assigned a tag; awaiting refill data
    MSHR_STORE_FIRE     = 2'd3  // store-miss only: refill done, need to drive BUS_STORE
} MSHR_PHASE;

typedef struct packed {
    MSHR_PHASE                     phase;
    logic [3:0]                    mem_tag;       // mem's response tag (LOAD_WAIT_DATA only)
    logic [`DCACHE_TAG_BITS-1:0]   line_tag;
    logic [`DCACHE_IDX_BITS-1:0]   line_idx;
    logic [`DCACHE_WAY_BITS-1:0]   refill_way;
    DCACHE_REQ_PACKET              orig_req;      // for forwarding rsp to LSQ
    logic                          is_store_miss; // 1 = this MSHR also has to fire BUS_STORE
    logic [63:0]                   merged_store;  // store-miss only: merged refill+store line
} MSHR_ENTRY;

module dcache (
    input  logic             clock,
    input  logic             reset,
    input  logic             flush,

    // From LSQ
    input  logic             req_valid,
    input  DCACHE_REQ_PACKET req,
    output logic             req_ready,

    // To LSQ
    output DCACHE_RSP_PACKET rsp,

    // From memory
    input  logic [3:0]       Dmem2proc_response,
    input  logic [63:0]      Dmem2proc_data,
    input  logic [3:0]       Dmem2proc_tag,

    // To memory
    output logic [1:0]       proc2Dmem_command,
    output logic [`XLEN-1:0] proc2Dmem_addr,
    output logic [63:0]      proc2Dmem_data,

    // 1 if any committed store is still in flight (used by retire to gate WFI).
    output logic             store_pending
);

    // ==================================================================
    // L1 storage
    // ==================================================================
    DCACHE_ENTRY [`DCACHE_SETS-1:0][`DCACHE_WAYS-1:0] dcache_data;
    logic        [`DCACHE_SETS-1:0]                   lru;

    // ==================================================================
    // MSHR table
    // ==================================================================
    MSHR_ENTRY [`MSHR_SIZE-1:0] mshr;

    // ==================================================================
    // Decode incoming request (combinational).
    // ==================================================================
    logic [`DCACHE_TAG_BITS-1:0] req_tag;
    logic [`DCACHE_IDX_BITS-1:0] req_index;
    assign {req_tag, req_index} = req.addr[15:3];

    logic                        request_active;
    assign request_active = req_valid && req.valid;

    // L1 hit lookup — combinational over both ways.
    logic [`DCACHE_WAYS-1:0]     req_hit_way;
    logic                        req_hit;
    logic [`DCACHE_WAY_BITS-1:0] req_hit_idx;

    genvar gw;
    generate
        for (gw = 0; gw < `DCACHE_WAYS; gw = gw + 1) begin : gen_hit
            assign req_hit_way[gw] = dcache_data[req_index][gw].valid &&
                                     (dcache_data[req_index][gw].tags == req_tag);
        end
    endgenerate
    assign req_hit     = |req_hit_way;
    assign req_hit_idx = req_hit_way[1]; // 2-way: way1's hit bit IS the way index

    // Victim way for a miss: prefer invalid, else LRU.
    logic [`DCACHE_WAY_BITS-1:0] victim_way;
    always_comb begin
        if (!dcache_data[req_index][0].valid)
            victim_way = 1'b0;
        else if (!dcache_data[req_index][1].valid)
            victim_way = 1'b1;
        else
            victim_way = lru[req_index];
    end
    logic victim_way_was_valid;
    assign victim_way_was_valid = dcache_data[req_index][victim_way].valid;

    // ==================================================================
    // Helpers (load-extract / store-merge).
    // ==================================================================
    function automatic logic [`XLEN-1:0] extract_load_data(
        input logic [63:0] line, input logic [`XLEN-1:0] addr,
        input MEM_SIZE mem_size, input logic rd_unsigned);
        EXAMPLE_CACHE_BLOCK c;
        logic [`XLEN-1:0] data_out;
        begin
            c = EXAMPLE_CACHE_BLOCK'(line);
            data_out = '0;
            case (mem_size)
                BYTE: begin
                    data_out[7:0] = c.byte_level[addr[2:0]];
                    if (!rd_unsigned)
                        data_out[`XLEN-1:8] = {(`XLEN-8){c.byte_level[addr[2:0]][7]}};
                end
                HALF: begin
                    data_out[15:0] = c.half_level[addr[2:1]];
                    if (!rd_unsigned)
                        data_out[`XLEN-1:16] = {(`XLEN-16){c.half_level[addr[2:1]][15]}};
                end
                default: data_out = c.word_level[addr[2]];
            endcase
            extract_load_data = data_out;
        end
    endfunction

    function automatic logic [63:0] merge_store_data(
        input logic [63:0] line, input logic [`XLEN-1:0] addr,
        input logic [`XLEN-1:0] store_data, input MEM_SIZE mem_size);
        EXAMPLE_CACHE_BLOCK c;
        begin
            c = EXAMPLE_CACHE_BLOCK'(line);
            case (mem_size)
                BYTE: c.byte_level[addr[2:0]]   = store_data[7:0];
                HALF: c.half_level[addr[2:1]]   = store_data[15:0];
                default: c.word_level[addr[2]]  = store_data[31:0];
            endcase
            merge_store_data = c;
        end
    endfunction

    // ==================================================================
    // Victim cache instance (unchanged from blocking version).
    // ==================================================================
    logic        vc_lookup_hit;
    logic [63:0] vc_lookup_data;
    logic [1:0]  vc_lookup_idx;
    logic        vc_remove_en;
    logic [1:0]  vc_remove_idx;
    logic        vc_insert_en;
    logic [12:0] vc_insert_key;
    logic [63:0] vc_insert_data;

    victim_cache vc (
        .clock       (clock),
        .reset       (reset),
        .lookup_en   (request_active),
        .lookup_key  ({req_tag, req_index}),
        .lookup_hit  (vc_lookup_hit),
        .lookup_data (vc_lookup_data),
        .lookup_idx  (vc_lookup_idx),
        .remove_en   (vc_remove_en),
        .remove_idx  (vc_remove_idx),
        .insert_en   (vc_insert_en),
        .insert_key  (vc_insert_key),
        .insert_data (vc_insert_data)
    );

    logic [63:0] merged_hit_store_line;
    assign merged_hit_store_line = merge_store_data(
        dcache_data[req_index][req_hit_idx].data, req.addr, req.store_data, req.mem_size);

    logic [63:0] merged_vc_store_line;
    assign merged_vc_store_line = merge_store_data(
        vc_lookup_data, req.addr, req.store_data, req.mem_size);

    // ==================================================================
    // MSHR helper signals.
    // ==================================================================

    // (1) Free slot scan: lowest-numbered INVALID slot.
    logic                       mshr_has_free;
    logic [`MSHR_IDX_BITS-1:0]  mshr_free_idx;
    always_comb begin
        mshr_has_free = 1'b0;
        mshr_free_idx = '0;
        for (int i = 0; i < `MSHR_SIZE; i++) begin
            if (!mshr_has_free && mshr[i].phase == MSHR_INVALID) begin
                mshr_has_free = 1'b1;
                mshr_free_idx = i[`MSHR_IDX_BITS-1:0];
            end
        end
    end

    // (2) Inflight-line conflict: incoming request wants a line that
    // some MSHR is already fetching. Stall such requests so we don't
    // double-allocate / get out-of-order responses for the same line.
    logic mshr_inflight_line_conflict;
    always_comb begin
        mshr_inflight_line_conflict = 1'b0;
        for (int i = 0; i < `MSHR_SIZE; i++) begin
            if (mshr[i].phase != MSHR_INVALID &&
                mshr[i].line_tag == req_tag &&
                mshr[i].line_idx == req_index) begin
                mshr_inflight_line_conflict = 1'b1;
            end
        end
    end

    // (3) Pick MSHR to drive memory bus this cycle.
    //     Priority: STORE_FIRE > LOAD_FIRE.
    //     If picked, this cycle's bus is "reserved" for the MSHR;
    //     same-cycle store hit must defer (req_ready=0 for store hit).
    logic                       mshr_drive_bus;
    logic [`MSHR_IDX_BITS-1:0]  mshr_drive_idx;
    logic [1:0]                 mshr_drive_cmd; // BUS_LOAD or BUS_STORE
    always_comb begin
        mshr_drive_bus = 1'b0;
        mshr_drive_idx = '0;
        mshr_drive_cmd = BUS_NONE;
        // Pass 1: STORE_FIRE
        for (int i = 0; i < `MSHR_SIZE; i++) begin
            if (!mshr_drive_bus && mshr[i].phase == MSHR_STORE_FIRE) begin
                mshr_drive_bus = 1'b1;
                mshr_drive_idx = i[`MSHR_IDX_BITS-1:0];
                mshr_drive_cmd = BUS_STORE;
            end
        end
        // Pass 2: LOAD_FIRE (only if pass 1 didn't pick anything)
        for (int i = 0; i < `MSHR_SIZE; i++) begin
            if (!mshr_drive_bus && mshr[i].phase == MSHR_LOAD_FIRE) begin
                mshr_drive_bus = 1'b1;
                mshr_drive_idx = i[`MSHR_IDX_BITS-1:0];
                mshr_drive_cmd = BUS_LOAD;
            end
        end
    end

    // (4) Response matching: when memory returns data, find the MSHR
    // whose mem_tag matches Dmem2proc_tag.
    logic                       mshr_resp_match;
    logic [`MSHR_IDX_BITS-1:0]  mshr_resp_idx;
    always_comb begin
        mshr_resp_match = 1'b0;
        mshr_resp_idx   = '0;
        if (Dmem2proc_tag != 4'b0) begin
            for (int i = 0; i < `MSHR_SIZE; i++) begin
                if (!mshr_resp_match &&
                    mshr[i].phase == MSHR_LOAD_WAIT_DATA &&
                    mshr[i].mem_tag == Dmem2proc_tag) begin
                    mshr_resp_match = 1'b1;
                    mshr_resp_idx   = i[`MSHR_IDX_BITS-1:0];
                end
            end
        end
    end

    // True iff this cycle the matched MSHR will produce a load response
    // on the rsp port (load-only — store-miss MSHRs don't talk to LSQ
    // again, the original store_retire path does).
    logic mshr_resp_to_lsq;
    assign mshr_resp_to_lsq = mshr_resp_match &&
                              !mshr[mshr_resp_idx].is_store_miss &&
                              (mshr[mshr_resp_idx].orig_req.command == BUS_LOAD);

    // True iff a refilling MSHR will write L1 (data + tag + valid + LRU)
    // for the same SET as this cycle's incoming request. Defer the new
    // request to avoid two non-blocking assignments to the same flop in
    // the same cycle (race on dcache_data[s][w] / lru[s]).
    logic mshr_resp_set_conflict;
    assign mshr_resp_set_conflict =
        mshr_resp_match && (mshr[mshr_resp_idx].line_idx == req_index);

    // Pre-compute the merged store line for a store-miss refill so we
    // can use it in both the rsp/comb path and the ff-block without
    // declaring `automatic` inside an if.
    logic [63:0] mshr_resp_merged_store;
    assign mshr_resp_merged_store = merge_store_data(
        Dmem2proc_data,
        mshr[mshr_resp_idx].orig_req.addr,
        mshr[mshr_resp_idx].orig_req.store_data,
        mshr[mshr_resp_idx].orig_req.mem_size);

    // ==================================================================
    // req_ready (back-pressure to LSQ).
    // ==================================================================
    //   Always-serveable: L1 hit (load) and VC swap (load).
    //   Store hit / store-VC-hit: needs bus this cycle, so defer if
    //                              an MSHR is also driving the bus.
    //   Miss (load or store): needs MSHR slot + no inflight-line conflict.
    logic store_hit_can_fire_now;
    assign store_hit_can_fire_now = !mshr_drive_bus;

    always_comb begin
        if (!request_active) begin
            req_ready = 1'b1;
        end else if (mshr_resp_set_conflict) begin
            // Same-set L1 write race with refilling MSHR — defer.
            req_ready = 1'b0;
        end else if (req.command == BUS_LOAD) begin
            // Defer any new load while an MSHR is responding this cycle
            // — the rsp port is single-ported. On flush cycles, suppress
            // speculative load acceptance so no stale MSHR is allocated.
            if (flush || mshr_resp_to_lsq)
                req_ready = 1'b0;
            else if (req_hit)
                req_ready = 1'b1;
            else if (vc_lookup_hit)
                req_ready = 1'b1;
            else
                req_ready = mshr_has_free && !mshr_inflight_line_conflict;
        end else if (req.command == BUS_STORE) begin
            // Stores never write rsp.valid, so they don't care about
            // the rsp-port conflict. Require an available MSHR slot and
            // no inflight-line conflict even on store hit / VC hit so that
            // if main memory back-pressures (Dmem2proc_response == 0),
            // the write-through BUS_STORE is buffered in an MSHR and retried
            // without losing the committed store or forming a comb loop.
            if (req_hit)
                req_ready = store_hit_can_fire_now && mshr_has_free && !mshr_inflight_line_conflict;
            else if (vc_lookup_hit)
                req_ready = store_hit_can_fire_now && mshr_has_free && !mshr_inflight_line_conflict;
            else
                req_ready = mshr_has_free && !mshr_inflight_line_conflict
                            && store_hit_can_fire_now;
        end else begin
            req_ready = 1'b1; // BUS_NONE / unknown — accept as no-op
        end
    end

    logic request_fire;
    assign request_fire = request_active && req_ready;

    // True iff this is an L1-miss/VC-hit swap (load or store).
    logic vc_swap_fire;
    assign vc_swap_fire = request_fire && !req_hit && vc_lookup_hit &&
                          ((req.command == BUS_LOAD) || (req.command == BUS_STORE));

    // True iff this is a same-cycle store hit / store-VC-hit firing
    // BUS_STORE on the bus.
    logic store_hit_fires_bus_now;
    assign store_hit_fires_bus_now = request_fire && (req.command == BUS_STORE) &&
                                     (req_hit || vc_lookup_hit);

    // ==================================================================
    // Bus driver (one source per cycle).
    // ==================================================================
    always_comb begin
        proc2Dmem_command = BUS_NONE;
        proc2Dmem_addr    = '0;
        proc2Dmem_data    = '0;

        if (mshr_drive_bus) begin
            proc2Dmem_command = mshr_drive_cmd;
            proc2Dmem_addr    = {16'b0,
                                 mshr[mshr_drive_idx].line_tag,
                                 mshr[mshr_drive_idx].line_idx, 3'b0};
            // BUS_STORE drives merged_store; BUS_LOAD ignores the data line.
            proc2Dmem_data    = mshr[mshr_drive_idx].merged_store;
        end else if (store_hit_fires_bus_now) begin
            proc2Dmem_command = BUS_STORE;
            proc2Dmem_addr    = {req.addr[`XLEN-1:3], 3'b0};
            proc2Dmem_data    = req_hit ? merged_hit_store_line : merged_vc_store_line;
        end
    end

    // ==================================================================
    // store_pending — used by retire to gate WFI.
    // ==================================================================
    //   Any MSHR that's a store in any active phase keeps store_pending 1.
    //   Kept purely registered (Moore output) to avoid combinational loops
    //   through retire.wfi_stall -> branch_flush_en -> LSQ/dcache: while a
    //   same-cycle store hit is being issued, LSQ's sq_empty is still 0, and
    //   if memory back-pressures (Dmem2proc_response == 0), the store enters
    //   MSHR_STORE_FIRE on the next cycle so mshr_any_store_pending stays 1.
    logic mshr_any_store_pending;
    always_comb begin
        mshr_any_store_pending = 1'b0;
        for (int i = 0; i < `MSHR_SIZE; i++) begin
            if (mshr[i].phase != MSHR_INVALID && mshr[i].is_store_miss)
                mshr_any_store_pending = 1'b1;
        end
    end
    assign store_pending = mshr_any_store_pending;

    // ==================================================================
    // Response to LSQ.
    // ==================================================================
    //   L1 hit (load):              respond from L1 data this cycle.
    //   VC swap (load):             respond from VC data this cycle.
    //   MSHR data return (load):    respond from Dmem2proc_data this cycle
    //                                using the saved orig_req for tags.
    always_comb begin
        rsp = '0;

        if (request_fire && (req.command == BUS_LOAD) && req_hit) begin
            rsp.valid     = 1'b1;
            rsp.load_data = extract_load_data(
                dcache_data[req_index][req_hit_idx].data,
                req.addr, req.mem_size, req.rd_unsigned);
            rsp.rob_tag   = req.rob_tag;
            rsp.lsq_idx   = req.lsq_idx;
        end else if (vc_swap_fire && (req.command == BUS_LOAD)) begin
            rsp.valid     = 1'b1;
            rsp.load_data = extract_load_data(
                vc_lookup_data, req.addr, req.mem_size, req.rd_unsigned);
            rsp.rob_tag   = req.rob_tag;
            rsp.lsq_idx   = req.lsq_idx;
        end else if (mshr_resp_match &&
                     !mshr[mshr_resp_idx].is_store_miss &&
                     (mshr[mshr_resp_idx].orig_req.command == BUS_LOAD)) begin
            // Plain load miss whose data just came back.
            rsp.valid     = 1'b1;
            rsp.load_data = extract_load_data(
                Dmem2proc_data,
                mshr[mshr_resp_idx].orig_req.addr,
                mshr[mshr_resp_idx].orig_req.mem_size,
                mshr[mshr_resp_idx].orig_req.rd_unsigned);
            rsp.rob_tag   = mshr[mshr_resp_idx].orig_req.rob_tag;
            rsp.lsq_idx   = mshr[mshr_resp_idx].orig_req.lsq_idx;
        end
    end

    // ==================================================================
    // Victim cache control signals.
    //   - VC swap: remove the hit slot, push the L1 victim in.
    //   - MSHR refill that overwrites a valid L1 way: push that line into VC.
    // ==================================================================
    logic mshr_refill_overwrites_valid_line;
    assign mshr_refill_overwrites_valid_line =
        mshr_resp_match &&
        dcache_data[mshr[mshr_resp_idx].line_idx][mshr[mshr_resp_idx].refill_way].valid;

    always_comb begin
        vc_remove_en   = 1'b0;
        vc_remove_idx  = '0;
        vc_insert_en   = 1'b0;
        vc_insert_key  = '0;
        vc_insert_data = '0;

        if (vc_swap_fire) begin
            vc_remove_en  = 1'b1;
            vc_remove_idx = vc_lookup_idx;
            if (victim_way_was_valid) begin
                vc_insert_en   = 1'b1;
                vc_insert_key  = {dcache_data[req_index][victim_way].tags, req_index};
                vc_insert_data = dcache_data[req_index][victim_way].data;
            end
        end else if (mshr_refill_overwrites_valid_line) begin
            vc_insert_en   = 1'b1;
            vc_insert_key  = {dcache_data[mshr[mshr_resp_idx].line_idx]
                                         [mshr[mshr_resp_idx].refill_way].tags,
                              mshr[mshr_resp_idx].line_idx};
            vc_insert_data = dcache_data[mshr[mshr_resp_idx].line_idx]
                                        [mshr[mshr_resp_idx].refill_way].data;
        end
    end

    // ==================================================================
    // Sequential: L1 / LRU / MSHR / VC-driven updates.
    // ==================================================================
    always_ff @(posedge clock) begin
        if (reset) begin
            for (int s = 0; s < `DCACHE_SETS; s++) begin
                for (int w = 0; w < `DCACHE_WAYS; w++) begin
                    dcache_data[s][w] <= '0;
                end
                lru[s] <= 1'b0;
            end
            for (int i = 0; i < `MSHR_SIZE; i++) begin
                mshr[i] <= '0;
            end
        end else begin
            // ----------------------------------------------------------
            // Flush handling: drop speculative load MSHRs but keep
            // store-miss MSHRs (those are non-speculative committed
            // stores that must drain to memory).
            // ----------------------------------------------------------
            if (flush) begin
                for (int i = 0; i < `MSHR_SIZE; i++) begin
                    if (mshr[i].phase != MSHR_INVALID && !mshr[i].is_store_miss) begin
                        mshr[i] <= '0;
                    end
                end
                // L1 / LRU survive the flush — they hold architecturally
                // committed data, not speculative.
            end

            // ----------------------------------------------------------
            // Same-cycle L1/VC events triggered by the incoming request.
            // (Independent of flush; flush only zaps speculative MSHRs.)
            // ----------------------------------------------------------
            if (request_fire) begin
                if (req.command == BUS_LOAD && !flush) begin
                    if (req_hit) begin
                        // Load hit: bump LRU.
                        lru[req_index] <= ~req_hit_idx;
                    end else if (vc_lookup_hit) begin
                        // L1 miss + VC hit: install VC line in the chosen way.
                        dcache_data[req_index][victim_way].data  <= vc_lookup_data;
                        dcache_data[req_index][victim_way].tags  <= req_tag;
                        dcache_data[req_index][victim_way].valid <= 1'b1;
                        lru[req_index]                           <= ~victim_way;
                    end else begin
                        // L1 + VC miss: allocate MSHR for refill.
                        mshr[mshr_free_idx].phase         <= MSHR_LOAD_FIRE;
                        mshr[mshr_free_idx].mem_tag       <= '0;
                        mshr[mshr_free_idx].line_tag      <= req_tag;
                        mshr[mshr_free_idx].line_idx      <= req_index;
                        mshr[mshr_free_idx].refill_way    <= victim_way;
                        mshr[mshr_free_idx].orig_req      <= req;
                        mshr[mshr_free_idx].is_store_miss <= 1'b0;
                        mshr[mshr_free_idx].merged_store  <= '0;
                    end
                end else if (req.command == BUS_STORE) begin
                    if (req_hit) begin
                        // Store hit: write L1, BUS_STORE drives this cycle on
                        // the combinational bus path. If memory back-pressures
                        // (Dmem2proc_response == 0), buffer in an MSHR to retry.
                        dcache_data[req_index][req_hit_idx].data  <= merged_hit_store_line;
                        dcache_data[req_index][req_hit_idx].tags  <= req_tag;
                        dcache_data[req_index][req_hit_idx].valid <= 1'b1;
                        lru[req_index]                            <= ~req_hit_idx;
                        if (Dmem2proc_response == 4'b0) begin
                            mshr[mshr_free_idx].phase         <= MSHR_STORE_FIRE;
                            mshr[mshr_free_idx].mem_tag       <= '0;
                            mshr[mshr_free_idx].line_tag      <= req_tag;
                            mshr[mshr_free_idx].line_idx      <= req_index;
                            mshr[mshr_free_idx].refill_way    <= req_hit_idx;
                            mshr[mshr_free_idx].orig_req      <= req;
                            mshr[mshr_free_idx].is_store_miss <= 1'b1;
                            mshr[mshr_free_idx].merged_store  <= merged_hit_store_line;
                        end
                    end else if (vc_lookup_hit) begin
                        // Store-VC-hit: install merged line in L1, BUS_STORE drives
                        // bus combinationally this cycle; retry via MSHR if back-pressured.
                        dcache_data[req_index][victim_way].data  <= merged_vc_store_line;
                        dcache_data[req_index][victim_way].tags  <= req_tag;
                        dcache_data[req_index][victim_way].valid <= 1'b1;
                        lru[req_index]                           <= ~victim_way;
                        if (Dmem2proc_response == 4'b0) begin
                            mshr[mshr_free_idx].phase         <= MSHR_STORE_FIRE;
                            mshr[mshr_free_idx].mem_tag       <= '0;
                            mshr[mshr_free_idx].line_tag      <= req_tag;
                            mshr[mshr_free_idx].line_idx      <= req_index;
                            mshr[mshr_free_idx].refill_way    <= victim_way;
                            mshr[mshr_free_idx].orig_req      <= req;
                            mshr[mshr_free_idx].is_store_miss <= 1'b1;
                            mshr[mshr_free_idx].merged_store  <= merged_vc_store_line;
                        end
                    end else begin
                        // Store miss: allocate MSHR for refill+merge+writeback.
                        mshr[mshr_free_idx].phase         <= MSHR_LOAD_FIRE;
                        mshr[mshr_free_idx].mem_tag       <= '0;
                        mshr[mshr_free_idx].line_tag      <= req_tag;
                        mshr[mshr_free_idx].line_idx      <= req_index;
                        mshr[mshr_free_idx].refill_way    <= victim_way;
                        mshr[mshr_free_idx].orig_req      <= req;
                        mshr[mshr_free_idx].is_store_miss <= 1'b1;
                        // merged_store will be computed once refill comes
                        // back (in the LOAD_WAIT_DATA → STORE_FIRE handler).
                        mshr[mshr_free_idx].merged_store  <= '0;
                    end
                end
            end

            // ----------------------------------------------------------
            // MSHR phase transitions:
            // ----------------------------------------------------------
            //   LOAD_FIRE: if we drove the bus this cycle and memory
            //              returned a non-zero response, latch the tag
            //              and move to LOAD_WAIT_DATA — UNLESS flush
            //              just killed this speculative load MSHR!
            //   LOAD_WAIT_DATA: when Dmem2proc_tag matches our mem_tag,
            //              data is here. Refill L1; for store-miss
            //              compute merged line, advance to STORE_FIRE;
            //              for load, free.
            //   STORE_FIRE: if we drove the bus this cycle and memory
            //              returned a non-zero response, the BUS_STORE
            //              was accepted. Free the MSHR.
            // ----------------------------------------------------------
            if (mshr_drive_bus && Dmem2proc_response != 4'b0) begin
                if (mshr_drive_cmd == BUS_LOAD) begin
                    if (!(flush && !mshr[mshr_drive_idx].is_store_miss)) begin
                        mshr[mshr_drive_idx].phase   <= MSHR_LOAD_WAIT_DATA;
                        mshr[mshr_drive_idx].mem_tag <= Dmem2proc_response;
                    end
                end else begin // BUS_STORE: store-miss writeback accepted
                    mshr[mshr_drive_idx]         <= '0;
                end
            end

            if (mshr_resp_match) begin
                // Refill L1 with the returned data (or merged data for store-miss).
                if (mshr[mshr_resp_idx].is_store_miss) begin
                    dcache_data[mshr[mshr_resp_idx].line_idx]
                               [mshr[mshr_resp_idx].refill_way].data  <= mshr_resp_merged_store;
                    dcache_data[mshr[mshr_resp_idx].line_idx]
                               [mshr[mshr_resp_idx].refill_way].tags  <= mshr[mshr_resp_idx].line_tag;
                    dcache_data[mshr[mshr_resp_idx].line_idx]
                               [mshr[mshr_resp_idx].refill_way].valid <= 1'b1;
                    lru[mshr[mshr_resp_idx].line_idx]
                        <= ~mshr[mshr_resp_idx].refill_way;
                    // Advance to STORE_FIRE; remember merged data so the
                    // bus driver can put it on proc2Dmem_data when it
                    // wins arbitration.
                    mshr[mshr_resp_idx].phase        <= MSHR_STORE_FIRE;
                    mshr[mshr_resp_idx].merged_store <= mshr_resp_merged_store;
                end else begin
                    // Plain load: refill L1, free MSHR, response went out
                    // combinationally to LSQ this cycle.
                    dcache_data[mshr[mshr_resp_idx].line_idx]
                               [mshr[mshr_resp_idx].refill_way].data  <= Dmem2proc_data;
                    dcache_data[mshr[mshr_resp_idx].line_idx]
                               [mshr[mshr_resp_idx].refill_way].tags  <= mshr[mshr_resp_idx].line_tag;
                    dcache_data[mshr[mshr_resp_idx].line_idx]
                               [mshr[mshr_resp_idx].refill_way].valid <= 1'b1;
                    lru[mshr[mshr_resp_idx].line_idx]
                        <= ~mshr[mshr_resp_idx].refill_way;
                    mshr[mshr_resp_idx]              <= '0;
                end
            end
        end
    end

endmodule
