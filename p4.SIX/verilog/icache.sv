/////////////////////////////////////////////////////////////////////////
//                                                                     //
//   Modulename :  icache.sv                                           //
//                                                                     //
//  Description :  The instruction cache module that reroutes memory   //
//                 accesses to decrease misses.                        //
//                                                                     //
/////////////////////////////////////////////////////////////////////////

`include "verilog/sys_defs.svh"

// Internal macros, no other file should need these
`define CACHE_LINES 32
`define CACHE_LINE_BITS $clog2(`CACHE_LINES)

typedef struct packed {
    logic [63:0]                  data;
    // (13 bits) since only need 16 bits to access all memory and 3 are the offset
    logic [12-`CACHE_LINE_BITS:0] tags;
    logic                         valid;
} ICACHE_ENTRY;

/**
 * A quick overview of the cache and memory:
 *
 * We've increased the memory latency from 1 cycle to 100ns. which will be
 * multiple cycles for any reasonable processor. Thus, memory can have multiple
 * transactions pending and coordinates them via memory tags (different meaning
 * than cache tags) which represent a transaction it's working on. Memory tags
 * are 4 bits long since 15 mem accesses can be live at one time, and only one
 * access happens per cycle.
 *
 * On a request, memory *responds* with the tag it will use for that request
 * then ceiling(100ns/clock period) cycles later, it will return the data with
 * the corresponding tag. The 0 tag is a sentinel value and unused. It would be
 * very difficult to push your clock period past 100ns/15=6.66ns, so 15 tags is
 * sufficient.
 *
 * This cache coordinates those memory tags to speed up fetching reused data.
 *
 * Note that this cache is blocking, and will wait on one memory request before
 * sending another (unless the input address changes, in which case it abandons
 * that request). Implementing a non-blocking cache can count towards simple
 * feature points, but will require careful management of memory tags.
 */

module icache (
    input clock,
    input reset,

    // From memory
    input [3:0]  Imem2proc_response, // Should be zero unless there is a response
    input [63:0] Imem2proc_data,
    input [3:0]  Imem2proc_tag,
    input        mem_grant,

    // From fetch stage
    input [`XLEN-1:0] proc2Icache_addr,

    // To memory
    output logic [1:0]       proc2Imem_command,
    output logic [`XLEN-1:0] proc2Imem_addr,

    // To fetch stage
    output logic [63:0] Icache_data_out, // Data is mem[proc2Icache_addr]
    output logic        Icache_valid_out // When valid is high
);

    // ---- Cache data ---- //

    ICACHE_ENTRY [`CACHE_LINES-1:0] icache_data;

    // ---- Addresses and final outputs ---- //

    // Note: cache tags, not memory tags
    logic [12-`CACHE_LINE_BITS:0] current_tag, last_tag;
    logic [12-`CACHE_LINE_BITS:0] request_tag, prefetch_tag;
    logic [12-`CACHE_LINE_BITS:0] prefetch_addr_tag;
    logic [`CACHE_LINE_BITS - 1:0] current_index, last_index;
    logic [`CACHE_LINE_BITS - 1:0] request_index, prefetch_index;
    logic [`CACHE_LINE_BITS - 1:0] prefetch_addr_index;
    logic [`XLEN-1:0] request_addr, prefetch_addr;

    // PREFETCH: next-line prefetch is based on the next cache line address,
    // not on PC+4. The lower 3 bits are the byte offset within one 64-bit line.
    wire [`XLEN-1:0] next_line_addr = {proc2Icache_addr[`XLEN-1:3] + 1'b1, 3'b0};

    assign {current_tag, current_index} = proc2Icache_addr[15:3];
    assign {prefetch_tag, prefetch_index} = next_line_addr[15:3];
    assign {prefetch_addr_tag, prefetch_addr_index} = prefetch_addr[15:3];

    assign Icache_data_out = icache_data[current_index].data;
    assign Icache_valid_out = icache_data[current_index].valid &&
                              (icache_data[current_index].tags == current_tag);

    // ---- Main cache logic ---- //

    logic [3:0] current_mem_tag; // The current memory tag we might be waiting on
    logic request_outstanding; // Whether icache has one outstanding memory request
    logic request_is_prefetch; // PREFETCH: identify whether the outstanding request is a prefetch
    logic prefetch_pending; // PREFETCH: one-entry pending buffer for the next-line prefetch

    wire got_mem_data = request_outstanding &&
                        (current_mem_tag == Imem2proc_tag) &&
                        (current_mem_tag != 0);

    wire changed_addr = (current_index != last_index) || (current_tag != last_tag);
    wire demand_miss = !Icache_valid_out;

    // PREFETCH: skip prefetching if the next line is already cached, already pending,
    // or already being fetched.
    wire prefetch_hit = icache_data[prefetch_index].valid &&
                        (icache_data[prefetch_index].tags == prefetch_tag);
    wire prefetch_matches_pending = prefetch_pending &&
                                    (prefetch_addr[15:3] == next_line_addr[15:3]);
    wire prefetch_matches_request = request_outstanding &&
                                    (request_addr[15:3] == next_line_addr[15:3]);

    // Keep driving the memory request until memory returns a non-zero response tag.
    wire waiting_for_mem_tag = request_outstanding && (current_mem_tag == 0);

    // Demand misses always have priority over prefetch.
    // Use state-based comparison (request_matches_demand) rather than edge-based
    // changed_addr so that if a redirect lands on a !mem_grant cycle, icache does
    // not forget the redirect and re-fetch the abandoned line once mem_grant rises.
    wire request_matches_demand = request_outstanding &&
                                  (request_index == current_index) &&
                                  (request_tag   == current_tag);
    wire want_demand = demand_miss && !request_matches_demand;
    wire want_prefetch = !request_outstanding && !want_demand && prefetch_pending;
    wire launch_demand = mem_grant && want_demand;
    wire launch_prefetch = mem_grant && want_prefetch;

    // PREFETCH: after a normal icache hit, buffer one next-line candidate.
    wire queue_prefetch = changed_addr && Icache_valid_out &&
                          !prefetch_hit &&
                          !prefetch_matches_pending &&
                          !prefetch_matches_request;

    assign proc2Imem_command = (waiting_for_mem_tag || want_demand || want_prefetch) ?
                               BUS_LOAD : BUS_NONE;
    // Bug I1 fix: prioritize launch_demand addr over stale waiting_for_mem_tag when
    // fetch_pc changes, and capture Imem2proc_response on the launch cycle itself so
    // the memory tag granted on negedge is never discarded (eliminating duplicate loads).
    assign proc2Imem_addr    = want_demand         ? {proc2Icache_addr[`XLEN-1:3], 3'b0} :
                               waiting_for_mem_tag ? request_addr :
                                                     prefetch_addr;

    // ---- Cache state registers ---- //

    always_ff @(posedge clock) begin
        if (reset) begin
            last_index       <= -1; // These are -1 to get ball rolling when
            last_tag         <= -1; // reset goes low because addr "changes"
            current_mem_tag  <= 0;
            request_outstanding <= 0;
            request_is_prefetch <= 0;
            prefetch_pending <= 0;
            request_index    <= '0;
            request_tag      <= '0;
            request_addr     <= '0;
            prefetch_addr    <= '0;
            icache_data      <= 0; // Set all cache data to 0 (including valid bits)
        end else begin
            last_index       <= current_index;
            last_tag         <= current_tag;

            if (waiting_for_mem_tag && (Imem2proc_response != 0)) begin
                current_mem_tag <= Imem2proc_response;
            end

            if (got_mem_data) begin
                icache_data[request_index].data  <= Imem2proc_data;
                icache_data[request_index].tags  <= request_tag;
                icache_data[request_index].valid <= 1;
                current_mem_tag    <= 0;
                request_outstanding <= 0;
                request_is_prefetch <= 0;
            end

            if (launch_demand) begin
                current_mem_tag     <= Imem2proc_response;
                request_outstanding <= 1;
                request_is_prefetch <= 0;
                request_index       <= current_index;
                request_tag         <= current_tag;
                request_addr        <= {proc2Icache_addr[`XLEN-1:3], 3'b0};
            end else if (launch_prefetch) begin
                // PREFETCH: issue the buffered next-line request only when no demand miss exists.
                current_mem_tag     <= Imem2proc_response;
                request_outstanding <= 1;
                request_is_prefetch <= 1;
                // Use the buffered prefetch address for all request metadata.
                // Otherwise a changed fetch PC can mismatch request_addr vs index/tag.
                request_index       <= prefetch_addr_index;
                request_tag         <= prefetch_addr_tag;
                request_addr        <= prefetch_addr;
                prefetch_pending    <= 0;
            end

            if (queue_prefetch) begin
                // PREFETCH: remember exactly one next-line candidate.
                prefetch_addr    <= next_line_addr;
                prefetch_pending <= 1;
            end
        end
    end

endmodule // icache
