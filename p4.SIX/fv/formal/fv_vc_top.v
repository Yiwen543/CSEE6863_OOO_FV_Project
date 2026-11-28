module fv_vc_top (
    input  wire        clock,
    input  wire        reset,
    input  wire        lookup_en,
    input  wire [12:0] lookup_key,
    input  wire        remove_en,
    input  wire [1:0]  remove_idx,
    input  wire        insert_en,
    input  wire [12:0] insert_key,
    input  wire [63:0] insert_data
);
    wire env_ok, p_onehot0_hit, p_lookup_matches_shadow, c_hit_and_swap;

    fv_vc_wrap u_wrap (
        .clock(clock), .reset(reset),
        .lookup_en(lookup_en), .lookup_key(lookup_key),
        .remove_en(remove_en), .remove_idx(remove_idx),
        .insert_en(insert_en), .insert_key(insert_key), .insert_data(insert_data),
        .env_ok(env_ok),
        .p_onehot0_hit(p_onehot0_hit),
        .p_lookup_matches_shadow(p_lookup_matches_shadow),
        .c_hit_and_swap(c_hit_and_swap)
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
            assert(p_onehot0_hit);
            assert(p_lookup_matches_shadow);
            cover(c_hit_and_swap);
        end
    end
`endif
endmodule
