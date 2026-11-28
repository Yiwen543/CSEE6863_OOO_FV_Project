/////////////////////////////////////////////////////////////////////////
//                                                                     //
//   Modulename :  victim_cache.sv                                     //
//                                                                     //
//  Description :  Fully-associative FIFO victim cache for dcache.     //
//                 Sits next to the main L1 dcache. When L1 evicts a   //
//                 line, it pushes that line here. On an L1 miss,      //
//                 dcache combinationally queries the VC first; a VC   //
//                 hit swaps the requested line back into L1 (dcache   //
//                 handles the swap), avoiding a memory round trip.    //
//                                                                     //
//                 Design choices :      
//                   - 4 entries, fully associative                    //
//                   - FIFO replacement (head = oldest)                //
//                   - Tag is the full main-cache tag + index          //
//                     (13 bits = addr[15:3] minus the line offset),   //
//                     so the same key that identifies a line in L1    //
//                     also identifies it here.                        //
//                   - Combinational lookup, synchronous update.       //
//                                                                     //
/////////////////////////////////////////////////////////////////////////

`include "verilog/sys_defs.svh"

`define VC_SIZE     4
`define VC_IDX_BITS $clog2(`VC_SIZE)

// Single victim-cache entry. "key" is the concatenated {tag, index}
// of the main dcache line (= addr[15:3]); it uniquely identifies a
// line independent of the main cache's set mapping, so even if L1
// changes its indexing scheme the VC stays correct.
typedef struct packed {
    logic [63:0] data;
    logic [12:0] key;
    logic        valid;
} VC_ENTRY;

module victim_cache (
    input  logic        clock,
    input  logic        reset,

    // lookup_key = addr[15:3] of the line being queried.
    input  logic        lookup_en,
    input  logic [12:0] lookup_key,
    output logic        lookup_hit,
    output logic [63:0] lookup_data,
    // One-hot index of the hit entry — the owner (dcache) uses this
    // together with `remove_en` to evict the line from the VC when
    // it swaps the line back into L1.
    output logic [`VC_IDX_BITS-1:0] lookup_idx,

    // Remove the entry at `remove_idx` (asserted the cycle after
    // dcache decides to accept a VC hit and swap it into L1).
    input  logic                       remove_en,
    input  logic [`VC_IDX_BITS-1:0]    remove_idx,

    // Insert a newly evicted L1 line into the VC (push into FIFO).
    // If the FIFO is full, the oldest entry is simply dropped — that
    // corresponds to a line that was evicted once and has since become
    // "stale" from the VC's point of view.
    input  logic        insert_en,
    input  logic [12:0] insert_key,
    input  logic [63:0] insert_data
);

    VC_ENTRY [`VC_SIZE-1:0] entries;

    // Lookup — purely combinational over all entries.
    logic [`VC_SIZE-1:0] hit_vec;
    always_comb begin
        for (int i = 0; i < `VC_SIZE; i++) begin
            hit_vec[i] = lookup_en &&
                         entries[i].valid &&
                         (entries[i].key == lookup_key);
        end
    end

    // Priority-encode hit_vec into an index. Only one bit can ever be
    // high (invariant: no two VC entries share a key — see insert
    // logic below), so the priority order is irrelevant for correctness.
    always_comb begin
        lookup_idx = '0;
        for (int i = 0; i < `VC_SIZE; i++) begin
            if (hit_vec[i]) lookup_idx = i[`VC_IDX_BITS-1:0];
        end
    end

    assign lookup_hit  = |hit_vec;
    assign lookup_data = entries[lookup_idx].data;

    // FIFO write pointer. On insert, we overwrite entries[wr_ptr] and
    // advance. On remove (VC hit swap), we simply invalidate that
    // slot; we do NOT compact the FIFO, which keeps the pointer logic
    // trivial at the cost of a few holes.
    logic [`VC_IDX_BITS-1:0] wr_ptr;

    // Does the incoming insert collide with an existing entry sharing
    // the same key? This can happen if L1 evicts a line, the VC keeps
    // it, L1 refills the same line, and L1 evicts it again. Without
    // dedup we'd have two copies of the same key in the VC, which
    // would make lookup ambiguous if one later gets stale data.
    // Policy: invalidate any prior match before the fresh insert wins.
    logic [`VC_SIZE-1:0] dup_vec;
    always_comb begin
        for (int i = 0; i < `VC_SIZE; i++) begin
            dup_vec[i] = insert_en &&
                         entries[i].valid &&
                         (entries[i].key == insert_key);
        end
    end

    always_ff @(posedge clock) begin
        if (reset) begin
            for (int i = 0; i < `VC_SIZE; i++) begin
                entries[i] <= '0;
            end
            wr_ptr <= '0;
        end else begin
            // 1. Remove (VC hit swap-out) — invalidate the slot.
            if (remove_en) begin
                entries[remove_idx].valid <= 1'b0;
            end

            // 2. Dedup any prior copy of the same key.
            for (int i = 0; i < `VC_SIZE; i++) begin
                if (dup_vec[i]) begin
                    entries[i].valid <= 1'b0;
                end
            end

            // 3. Insert the fresh line into the FIFO slot.
            if (insert_en) begin
                entries[wr_ptr].data  <= insert_data;
                entries[wr_ptr].key   <= insert_key;
                entries[wr_ptr].valid <= 1'b1;
                wr_ptr                <= wr_ptr + 1'b1; // wraps naturally (2-bit for VC_SIZE=4)
            end
        end
    end

endmodule
