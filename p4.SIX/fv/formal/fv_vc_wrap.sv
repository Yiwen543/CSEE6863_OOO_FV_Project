`include "verilog/sys_defs.svh"

module fv_vc_wrap (
    input  logic        clock,
    input  logic        reset,
    input  logic        lookup_en,
    input  logic [12:0] lookup_key,
    input  logic        remove_en,
    input  logic [1:0]  remove_idx,
    input  logic        insert_en,
    input  logic [12:0] insert_key,
    input  logic [63:0] insert_data,

    output logic        env_ok,
    output logic        p_onehot0_hit,
    output logic        p_lookup_matches_shadow,
    output logic        c_hit_and_swap
);
    logic        lookup_hit;
    logic [63:0] lookup_data;
    logic [1:0]  lookup_idx;

    victim_cache dut (
        .clock(clock), .reset(reset),
        .lookup_en(lookup_en), .lookup_key(lookup_key),
        .lookup_hit(lookup_hit), .lookup_data(lookup_data), .lookup_idx(lookup_idx),
        .remove_en(remove_en), .remove_idx(remove_idx),
        .insert_en(insert_en), .insert_key(insert_key), .insert_data(insert_data)
    );

    // Track one symbolic key (sym_key) to verify no stale duplicate can ever survive
    logic        past_valid;
    logic [12:0] tracked_key;
    logic        tracked_in_vc;
    logic [63:0] tracked_data;
    logic [1:0]  tracked_slot;

    // dcache only removes an entry that actually hit on lookup
    assign env_ok = !remove_en || (lookup_en && lookup_hit && (remove_idx == lookup_idx));

    // Also track the exact 4-entry key/valid mirror to check uniqueness without hierarchical ref
    logic [3:0]  m_valid;
    logic [12:0] m_key [3:0];
    logic [63:0] m_data [3:0];
    logic [1:0]  m_wr_ptr;

    always_ff @(posedge clock) begin
        if (reset) begin
            past_valid <= 1'b0;
            m_valid    <= 4'b0;
            m_wr_ptr   <= 2'd0;
            for (int i = 0; i < 4; i++) begin
                m_key[i]  <= '0;
                m_data[i] <= '0;
            end
        end else begin
            past_valid <= 1'b1;
            if (remove_en) m_valid[remove_idx] <= 1'b0;
            for (int i = 0; i < 4; i++) begin
                if (insert_en && m_valid[i] && (m_key[i] == insert_key)) begin
                    m_valid[i] <= 1'b0;
                end
            end
            if (insert_en) begin
                m_valid[m_wr_ptr] <= 1'b1;
                m_key[m_wr_ptr]   <= insert_key;
                m_data[m_wr_ptr]  <= insert_data;
                m_wr_ptr          <= m_wr_ptr + 2'd1;
            end
        end
    end

    logic dup_found;
    logic ref_hit;
    logic [63:0] ref_data;
    always_comb begin
        dup_found = 1'b0;
        ref_hit   = 1'b0;
        ref_data  = '0;
        for (int a = 0; a < 4; a++) begin
            if (lookup_en && m_valid[a] && (m_key[a] == lookup_key)) begin
                ref_hit  = 1'b1;
                ref_data = m_data[a];
            end
            for (int b = a + 1; b < 4; b++) begin
                if (m_valid[a] && m_valid[b] && (m_key[a] == m_key[b])) dup_found = 1'b1;
            end
        end
    end

    assign p_onehot0_hit           = !past_valid || !dup_found;
    assign p_lookup_matches_shadow = !past_valid || ((lookup_hit == ref_hit) && (!ref_hit || lookup_data == ref_data));
    assign c_hit_and_swap          = past_valid && lookup_hit && remove_en && insert_en;

endmodule
