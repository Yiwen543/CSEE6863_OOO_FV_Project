module fv_lsq_top (
    input  wire        clock,
    input  wire        reset,
    input  wire        flush,
    input  wire [29:0] sym_word_addr,
    input  wire        lsq_dispatch_en,
    input  wire        disp_is_load,
    input  wire        disp_is_store,
    input  wire [3:0]  disp_rob_tag,
    input  wire [1:0]  disp_mem_size,
    input  wire        disp_rd_unsigned,
    input  wire        ex_valid,
    input  wire [3:0]  ex_lsq_idx,
    input  wire [3:0]  ex_rob_tag,
    input  wire [31:0] ex_addr,
    input  wire [31:0] ex_store_data,
    input  wire        dcache_req_ready,
    input  wire        dcache_same_cycle_hit,
    input  wire        dcache_delayed_rsp_en,
    input  wire [2:0]  dcache_delayed_rsp_slot,
    input  wire [31:0] dcache_other_load_data,
    input  wire        store_retire_en
);
    wire env_ok;
    wire p7_load_comp_unique_live, p7_byte_lane_exact;
    wire p_l3_no_store_dup_on_rsp, p2_h4_committed_store_flag, p_no_spec_store_to_dcache;
    wire p8_watched_store_not_lost, p8_bounded_drain_8;
    wire c_forward_overlap_two_stores, c_inflight_handover_load, c_flush_with_store_retire, c_store_during_load_rsp;
    wire c_tx1_handover_load, c_tx2a_two_stores_fwd, c_p8_blocked_then_drained;

    wire        obs_load_comp_valid, obs_load_via_fwd, obs_load_via_cache;
    wire        obs_dc_accept_store, obs_dc_accept_load, obs_sq_has_committed, obs_sq_empty, obs_tx1_handover_active;
    wire [3:0]  obs_load_comp_tag, obs_dc_req_lsq_idx, obs_older_overlap_cnt;
    wire [1:0]  obs_dc_req_size;
    wire [31:0] obs_load_comp_val, obs_dc_req_addr, obs_dc_req_store_data, obs_ref_mem_word, obs_golden_load_val;

    fv_lsq_wrap u_wrap (
        .clock(clock), .reset(reset), .flush(flush),
        .sym_word_addr(sym_word_addr),
        .lsq_dispatch_en(lsq_dispatch_en), .disp_is_load(disp_is_load), .disp_is_store(disp_is_store),
        .disp_rob_tag(disp_rob_tag), .disp_mem_size(disp_mem_size), .disp_rd_unsigned(disp_rd_unsigned),
        .ex_valid(ex_valid), .ex_lsq_idx(ex_lsq_idx), .ex_rob_tag(ex_rob_tag),
        .ex_addr(ex_addr), .ex_store_data(ex_store_data),
        .dcache_req_ready(dcache_req_ready), .dcache_same_cycle_hit(dcache_same_cycle_hit),
        .dcache_delayed_rsp_en(dcache_delayed_rsp_en), .dcache_delayed_rsp_slot(dcache_delayed_rsp_slot),
        .dcache_other_load_data(dcache_other_load_data),
        .store_retire_en(store_retire_en),
        .env_ok(env_ok),
        .p7_load_comp_unique_live(p7_load_comp_unique_live),
        .p7_byte_lane_exact(p7_byte_lane_exact),
        .p_l3_no_store_dup_on_rsp(p_l3_no_store_dup_on_rsp),
        .p2_h4_committed_store_flag(p2_h4_committed_store_flag),
        .p_no_spec_store_to_dcache(p_no_spec_store_to_dcache),
        .p8_watched_store_not_lost(p8_watched_store_not_lost),
        .p8_bounded_drain_8(p8_bounded_drain_8),
        .c_forward_overlap_two_stores(c_forward_overlap_two_stores),
        .c_inflight_handover_load(c_inflight_handover_load),
        .c_flush_with_store_retire(c_flush_with_store_retire),
        .c_store_during_load_rsp(c_store_during_load_rsp),
        .c_tx1_handover_load(c_tx1_handover_load),
        .c_tx2a_two_stores_fwd(c_tx2a_two_stores_fwd),
        .c_p8_blocked_then_drained(c_p8_blocked_then_drained),
        .obs_load_comp_valid(obs_load_comp_valid),
        .obs_load_comp_tag(obs_load_comp_tag),
        .obs_load_comp_val(obs_load_comp_val),
        .obs_load_via_fwd(obs_load_via_fwd),
        .obs_load_via_cache(obs_load_via_cache),
        .obs_dc_accept_store(obs_dc_accept_store),
        .obs_dc_accept_load(obs_dc_accept_load),
        .obs_dc_req_addr(obs_dc_req_addr),
        .obs_dc_req_store_data(obs_dc_req_store_data),
        .obs_dc_req_size(obs_dc_req_size),
        .obs_dc_req_lsq_idx(obs_dc_req_lsq_idx),
        .obs_sq_has_committed(obs_sq_has_committed),
        .obs_sq_empty(obs_sq_empty),
        .obs_ref_mem_word(obs_ref_mem_word),
        .obs_golden_load_val(obs_golden_load_val),
        .obs_tx1_handover_active(obs_tx1_handover_active),
        .obs_older_overlap_cnt(obs_older_overlap_cnt)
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
            // ALL 7 named assertions UNCONDITIONALLY enabled!
            assert(p7_load_comp_unique_live);
            assert(p7_byte_lane_exact);
            assert(p_l3_no_store_dup_on_rsp);
            assert(p2_h4_committed_store_flag);
            assert(p_no_spec_store_to_dcache);
            assert(p8_watched_store_not_lost);
            assert(p8_bounded_drain_8);

`ifdef COVER_TX1
            cover(c_tx1_handover_load);
`elsif COVER_TX2
            cover(c_tx2a_two_stores_fwd);
`elsif COVER_P8
            cover(c_p8_blocked_then_drained);
`else
            cover(c_forward_overlap_two_stores);
            cover(c_inflight_handover_load);
            cover(c_flush_with_store_retire);
            cover(c_store_during_load_rsp);
            cover(c_tx1_handover_load);
            cover(c_tx2a_two_stores_fwd);
            cover(c_p8_blocked_then_drained);
`endif
        end
    end
`endif
endmodule
