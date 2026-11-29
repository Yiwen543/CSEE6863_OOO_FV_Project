`include "verilog/sys_defs.svh"

// Black-box formal harness for LSQ.sv (LQ_SZ=8, SQ_SZ=8 production config)
// Covers:
//   * P7 / H3: Unique live load completion + exact byte-lane golden miter
//              (LB/LBU/LH/LHU/LW, youngest-older forwarding, partial-overlap wait,
//               1-cycle inflight_store handover window)
//   * L3:      No duplicate BUS_STORE re-issue on delayed load rsp cycle
//   * P2 / H4: sq_has_committed_stores exactness + flush preserves committed stores
//   * P8:      Committed store safety (no loss, no speculative issue, no dup)
//              + bounded drain under !load_candidate_valid && dcache_req_ready
//              + discriminative covers (Tx1 handover, Tx2 two distinct overlapping
//                stores, P8 blocked-then-drained, flush+retire, store-during-load-rsp)
module fv_lsq_wrap (
    input  logic        clock,
    input  logic        reset,
    input  logic        flush,

    // Symbolic watched word address (30-bit word address = addr[31:2])
    input  logic [29:0] sym_word_addr,

    // Dispatch inputs (from stage_id)
    input  logic        lsq_dispatch_en,
    input  logic        disp_is_load,
    input  logic        disp_is_store,
    input  logic [3:0]  disp_rob_tag,
    input  MEM_SIZE     disp_mem_size,
    input  logic        disp_rd_unsigned,

    // EX -> LSQ address/data inputs
    input  logic        ex_valid,
    input  logic [3:0]  ex_lsq_idx,
    input  logic [3:0]  ex_rob_tag,
    input  logic [31:0] ex_addr,
    input  logic [31:0] ex_store_data,

    // D-Cache interface controls (environment models real dcache.sv protocol)
    input  logic        dcache_req_ready,
    input  logic        dcache_same_cycle_hit,
    input  logic        dcache_delayed_rsp_en,
    input  logic [2:0]  dcache_delayed_rsp_slot,
    input  logic [31:0] dcache_other_load_data,

    // Retire -> LSQ store commit
    input  logic        store_retire_en,

    // Outputs to formal top
    output logic        env_ok,
    output logic        p7_load_comp_unique_live,
    output logic        p7_byte_lane_exact,
    output logic        p_l3_no_store_dup_on_rsp,
    output logic        p2_h4_committed_store_flag,
    output logic        p_no_spec_store_to_dcache,
    output logic        p8_watched_store_not_lost,
    output logic        p8_bounded_drain_8,

    // Legacy + high-discriminative transaction covers
    output logic        c_forward_overlap_two_stores,
    output logic        c_inflight_handover_load,
    output logic        c_flush_with_store_retire,
    output logic        c_store_during_load_rsp,
    output logic        c_tx1_handover_load,
    output logic        c_tx2a_two_stores_fwd,
    output logic        c_p8_blocked_then_drained,

    // Witness observation ports for trace/figure extraction
    output logic        obs_load_comp_valid,
    output logic [3:0]  obs_load_comp_tag,
    output logic [31:0] obs_load_comp_val,
    output logic        obs_load_via_fwd,
    output logic        obs_load_via_cache,
    output logic        obs_dc_accept_store,
    output logic        obs_dc_accept_load,
    output logic [31:0] obs_dc_req_addr,
    output logic [31:0] obs_dc_req_store_data,
    output logic [1:0]  obs_dc_req_size,
    output logic [3:0]  obs_dc_req_lsq_idx,
    output logic        obs_sq_has_committed,
    output logic        obs_sq_empty,
    output logic [31:0] obs_ref_mem_word,
    output logic [31:0] obs_golden_load_val,
    output logic        obs_tx1_handover_active,
    output logic [3:0]  obs_older_overlap_cnt
);

    // DUT wires
    LSQ_DISPATCH_PACKET dispatch_pkt;
    EX_LSQ_PACKET       ex_lsq_pkt;
    logic               lq_full, sq_full;
    logic [3:0]         dispatch_lq_idx, dispatch_sq_idx;
    logic               dcache_req_valid;
    DCACHE_REQ_PACKET     dcache_req_pkt;
    DCACHE_RSP_PACKET     dcache_rsp_pkt;
    logic               load_complete_valid;
    logic [3:0]         load_complete_tag;
    logic [31:0]        load_complete_value;
    logic               sq_empty, sq_has_committed_stores;

    always_comb begin
        dispatch_pkt = '0;
        dispatch_pkt.valid       = lsq_dispatch_en;
        dispatch_pkt.is_load     = disp_is_load;
        dispatch_pkt.is_store    = disp_is_store;
        dispatch_pkt.rob_tag     = disp_rob_tag;
        dispatch_pkt.mem_size    = disp_mem_size;
        dispatch_pkt.rd_unsigned = disp_rd_unsigned;

        ex_lsq_pkt = '0;
        ex_lsq_pkt.valid      = ex_valid;
        ex_lsq_pkt.lsq_idx    = ex_lsq_idx;
        ex_lsq_pkt.rob_tag    = ex_rob_tag;
        ex_lsq_pkt.addr       = ex_addr;
        ex_lsq_pkt.store_data = ex_store_data;
    end

    LSQ dut (
        .clock                  (clock),
        .reset                  (reset),
        .flush                  (flush),
        .lsq_dispatch_en        (lsq_dispatch_en),
        .dispatch_pkt           (dispatch_pkt),
        .lq_full                (lq_full),
        .sq_full                (sq_full),
        .dispatch_lq_idx        (dispatch_lq_idx),
        .dispatch_sq_idx        (dispatch_sq_idx),
        .ex_lsq_pkt             (ex_lsq_pkt),
        .dcache_req_ready       (dcache_req_ready),
        .dcache_req_valid       (dcache_req_valid),
        .dcache_req_pkt         (dcache_req_pkt),
        .dcache_rsp_pkt         (dcache_rsp_pkt),
        .load_complete_valid    (load_complete_valid),
        .load_complete_tag      (load_complete_tag),
        .load_complete_value    (load_complete_value),
        .store_retire_en        (store_retire_en),
        .store_retire_rob_tag   (4'd0),
        .sq_empty               (sq_empty),
        .sq_has_committed_stores(sq_has_committed_stores)
    );

    // =========================================================================
    // Independent Golden Byte-Lane Reference Model for watched_word
    // =========================================================================
    logic        past_valid;
    logic [29:0] watched_word;
    logic [3:0][7:0] ref_mem_bytes;

    logic        m_lq_valid      [7:0];
    logic [3:0]  m_lq_rob_tag    [7:0];
    MEM_SIZE     m_lq_size       [7:0];
    logic        m_lq_unsigned   [7:0];
    logic        m_lq_addr_rdy   [7:0];
    logic [31:0] m_lq_addr       [7:0];
    logic [31:0] m_lq_age        [7:0];
    logic        m_lq_in_dc      [7:0];
    logic [31:0] m_lq_dc_data    [7:0];

    logic        m_sq_valid      [7:0];
    logic [3:0]  m_sq_rob_tag    [7:0];
    MEM_SIZE     m_sq_size       [7:0];
    logic        m_sq_addr_rdy   [7:0];
    logic [31:0] m_sq_addr       [7:0];
    logic [31:0] m_sq_data       [7:0];
    logic        m_sq_retired    [7:0];
    logic [31:0] m_sq_age        [7:0];
    logic [31:0] m_age_cnt;

    // P8 watched committed store tracker
    logic        p8_watch_valid;
    logic [2:0]  p8_watch_sq_idx;
    logic        p8_watch_was_blocked;
    logic [3:0]  p8_wait_rdy_cnt;

    // Transaction 1 (H3 handover window) tracker
    logic        tx1_handover_active;
    logic [31:0] tx1_store_age;
    logic [31:0] tx1_store_word;
    logic [3:0]  tx1_store_bmask;
    logic [3:0][7:0] tx1_pre_mem_bytes;

    function automatic logic [31:0] ref_extract_word(
        input logic [3:0][7:0] wbytes,
        input logic [1:0] off,
        input MEM_SIZE msz,
        input logic rd_u
    );
        logic [7:0]  b;
        logic [15:0] h;
        begin
            b = wbytes[off];
            h = off[1] ? {wbytes[3], wbytes[2]} : {wbytes[1], wbytes[0]};
            case (msz)
                BYTE:    ref_extract_word = rd_u ? {24'b0, b} : {{24{b[7]}}, b};
                HALF:    ref_extract_word = rd_u ? {16'b0, h} : {{16{h[15]}}, h};
                default: ref_extract_word = {wbytes[3], wbytes[2], wbytes[1], wbytes[0]};
            endcase
        end
    endfunction

    function automatic logic [3:0] ref_bmask(input logic [1:0] off, input MEM_SIZE msz);
        case (msz)
            BYTE:    ref_bmask = 4'b0001 << off;
            HALF:    ref_bmask = off[1] ? 4'b1100 : 4'b0011;
            default: ref_bmask = 4'b1111;
        endcase
    endfunction

    wire dc_accept       = dcache_req_valid && dcache_req_ready;
    wire dc_accept_load  = dc_accept && (dcache_req_pkt.command == BUS_LOAD);
    wire dc_accept_store = dc_accept && (dcache_req_pkt.command == BUS_STORE);
    wire delayed_rsp_fire = dcache_delayed_rsp_en && m_lq_in_dc[dcache_delayed_rsp_slot];
    wire [2:0] dc_sq_idx = dcache_req_pkt.lsq_idx[2:0];

    wire [31:0] dc_hit_load_val = (dcache_req_pkt.addr[31:2] == watched_word) ?
        ref_extract_word(ref_mem_bytes, dcache_req_pkt.addr[1:0], dcache_req_pkt.mem_size, dcache_req_pkt.rd_unsigned)
        : dcache_other_load_data;

    always_comb begin
        dcache_rsp_pkt = '0;
        if (delayed_rsp_fire) begin
            dcache_rsp_pkt.valid     = 1'b1;
            dcache_rsp_pkt.load_data = m_lq_dc_data[dcache_delayed_rsp_slot];
            dcache_rsp_pkt.rob_tag   = m_lq_rob_tag[dcache_delayed_rsp_slot];
            dcache_rsp_pkt.lsq_idx   = {1'b0, dcache_delayed_rsp_slot};
        end else if (dc_accept_load && dcache_same_cycle_hit) begin
            dcache_rsp_pkt.valid     = 1'b1;
            dcache_rsp_pkt.load_data = dc_hit_load_val;
            dcache_rsp_pkt.rob_tag   = dcache_req_pkt.rob_tag;
            dcache_rsp_pkt.lsq_idx   = dcache_req_pkt.lsq_idx;
        end
    end

    // Find oldest unretired SQ entry & whether any committed SQ exists
    logic        m_has_unretired_sq;
    logic [2:0]  m_oldest_unret_idx;
    logic [31:0] m_oldest_unret_age;
    logic        m_has_committed_sq;
    always_comb begin
        integer i;
        i = 0;
        m_has_unretired_sq = 1'b0;
        m_oldest_unret_idx = 3'd0;
        m_oldest_unret_age = 32'hffff_ffff;
        m_has_committed_sq = 1'b0;
        for (i = 0; i < 8; i = i + 1) begin
            if (m_sq_valid[i] && !m_sq_retired[i]) begin
                if (!m_has_unretired_sq || (m_sq_age[i] < m_oldest_unret_age)) begin
                    m_has_unretired_sq = 1'b1;
                    m_oldest_unret_idx = i[2:0];
                    m_oldest_unret_age = m_sq_age[i];
                end
            end
            if (m_sq_valid[i] && m_sq_retired[i]) begin
                m_has_committed_sq = 1'b1;
            end
        end
    end

    // Compute exact matching LQ count & golden expected value for any completing watched load
    logic        comp_lq_found;
    logic [3:0]  comp_lq_cnt;
    logic [2:0]  comp_lq_idx;
    logic [3:0][7:0] golden_bytes;
    logic [31:0] golden_byte_age [3:0];
    logic [3:0]  golden_byte_from_sq;
    logic [3:0]  older_overlap_store_cnt;
    logic [3:0]  older_distinct_val_overlap_cnt;
    logic        older_overlap_data_diff;
    logic [7:0]  older_first_ovl_byte;

    always_comb begin
        logic [3:0] sm, lm;
        logic [3:0][7:0] sb;
        integer i, s, b;
        sm = 4'b0000;
        lm = 4'b0000;
        sb = '0;
        i = 0; s = 0; b = 0;
        comp_lq_found = 1'b0;
        comp_lq_cnt   = 4'd0;
        comp_lq_idx   = 3'd0;
        older_overlap_store_cnt        = 4'd0;
        older_distinct_val_overlap_cnt = 4'd0;
        older_overlap_data_diff        = 1'b0;
        older_first_ovl_byte           = 8'h00;

        if (load_complete_valid) begin
            for (i = 0; i < 8; i = i + 1) begin
                if (m_lq_valid[i] && (m_lq_rob_tag[i] == load_complete_tag)) begin
                    comp_lq_cnt = comp_lq_cnt + 4'd1;
                    if (!comp_lq_found) begin
                        comp_lq_found = 1'b1;
                        comp_lq_idx   = i[2:0];
                    end
                end
            end
        end

        for (b = 0; b < 4; b = b + 1) begin
            golden_bytes[b]        = ref_mem_bytes[b];
            golden_byte_age[b]     = 32'd0;
            golden_byte_from_sq[b] = 1'b0;
        end

        if (comp_lq_found && m_lq_addr_rdy[comp_lq_idx] && (m_lq_addr[comp_lq_idx][31:2] == watched_word)) begin
            lm = ref_bmask(m_lq_addr[comp_lq_idx][1:0], m_lq_size[comp_lq_idx]);
            for (s = 0; s < 8; s = s + 1) begin
                sm = 4'b0000;
                sb = '0;
                if (m_sq_valid[s] && m_sq_addr_rdy[s] &&
                    (m_sq_age[s] < m_lq_age[comp_lq_idx]) &&
                    (m_sq_addr[s][31:2] == watched_word)) begin
                    sm = ref_bmask(m_sq_addr[s][1:0], m_sq_size[s]);
                    if ((sm & lm) != 4'b0000) begin
                        if (older_overlap_store_cnt == 4'd0)
                            older_first_ovl_byte = m_sq_data[s][7:0];
                        else if (m_sq_data[s][7:0] != older_first_ovl_byte)
                            older_overlap_data_diff = 1'b1;
                        older_overlap_store_cnt = older_overlap_store_cnt + 4'd1;
                        if (m_sq_data[s][7:0] != 8'h00 && m_sq_data[s][7:0] != 8'h44)
                            older_distinct_val_overlap_cnt = older_distinct_val_overlap_cnt + 4'd1;
                    end
                    case (m_sq_size[s])
                        BYTE: sb[m_sq_addr[s][1:0]] = m_sq_data[s][7:0];
                        HALF: begin
                            if (m_sq_addr[s][1]) begin
                                sb[2] = m_sq_data[s][7:0];
                                sb[3] = m_sq_data[s][15:8];
                            end else begin
                                sb[0] = m_sq_data[s][7:0];
                                sb[1] = m_sq_data[s][15:8];
                            end
                        end
                        default: begin
                            sb[0] = m_sq_data[s][7:0];
                            sb[1] = m_sq_data[s][15:8];
                            sb[2] = m_sq_data[s][23:16];
                            sb[3] = m_sq_data[s][31:24];
                        end
                    endcase
                    for (b = 0; b < 4; b = b + 1) begin
                        if (sm[b] && (!golden_byte_from_sq[b] || (m_sq_age[s] > golden_byte_age[b]))) begin
                            golden_byte_from_sq[b] = 1'b1;
                            golden_byte_age[b]     = m_sq_age[s];
                            golden_bytes[b]        = sb[b];
                        end
                    end
                end
            end
        end
    end

    wire [31:0] golden_load_val = ref_extract_word(
        golden_bytes, m_lq_addr[comp_lq_idx][1:0], m_lq_size[comp_lq_idx], m_lq_unsigned[comp_lq_idx]);

    // Check ROB tag uniqueness among live LQ and unretired SQ entries (guaranteed by ROB)
    logic rob_tag_in_use;
    always_comb begin
        integer i;
        i = 0;
        rob_tag_in_use = 1'b0;
        for (i = 0; i < 8; i = i + 1) begin
            if (m_lq_valid[i] && (m_lq_rob_tag[i] == disp_rob_tag)) rob_tag_in_use = 1'b1;
            if (m_sq_valid[i] && !m_sq_retired[i] && (m_sq_rob_tag[i] == disp_rob_tag)) rob_tag_in_use = 1'b1;
        end
    end

    wire disp_legal = !lsq_dispatch_en || (
        (disp_is_load ^ disp_is_store) &&
        !lq_full && !sq_full && !flush &&
        !rob_tag_in_use &&
        ((disp_mem_size == BYTE) || (disp_mem_size == HALF) || (disp_mem_size == WORD))
    );

    wire ex_aligned = (ex_lsq_idx < 4'd8) ? (
        (m_lq_size[ex_lsq_idx[2:0]] == BYTE) ||
        (m_lq_size[ex_lsq_idx[2:0]] == HALF && ex_addr[0] == 1'b0) ||
        (m_lq_size[ex_lsq_idx[2:0]] == WORD && ex_addr[1:0] == 2'b00)
    ) : (
        (m_sq_size[ex_lsq_idx[2:0]] == BYTE) ||
        (m_sq_size[ex_lsq_idx[2:0]] == HALF && ex_addr[0] == 1'b0) ||
        (m_sq_size[ex_lsq_idx[2:0]] == WORD && ex_addr[1:0] == 2'b00)
    );

    wire ex_legal = !ex_valid || (
        ex_aligned && (
            (ex_lsq_idx < 4'd8 && m_lq_valid[ex_lsq_idx[2:0]] && !m_lq_addr_rdy[ex_lsq_idx[2:0]] && (m_lq_rob_tag[ex_lsq_idx[2:0]] == ex_rob_tag)) ||
            (ex_lsq_idx >= 4'd8 && m_sq_valid[ex_lsq_idx[2:0]] && !m_sq_addr_rdy[ex_lsq_idx[2:0]] && (m_sq_rob_tag[ex_lsq_idx[2:0]] == ex_rob_tag))
        )
    );

    // In-order ROB retirement contract (A_ROB_INORDER_STORE_RETIRE):
    // A store cannot retire from the ROB while any older load is still live/incomplete in LQ
    // (discovered via k=7 BMC CEX where an illegal early store_retire_en drained a younger
    // store past an older in-flight delayed load miss).
    logic has_older_lq_than_retire_sq;
    always_comb begin
        integer i;
        i = 0;
        has_older_lq_than_retire_sq = 1'b0;
        if (m_has_unretired_sq) begin
            for (i = 0; i < 8; i = i + 1) begin
                if (m_lq_valid[i] && (m_lq_age[i] < m_sq_age[m_oldest_unret_idx])) begin
                    has_older_lq_than_retire_sq = 1'b1;
                end
            end
        end
    end

    wire retire_legal = !store_retire_en ||
                        (m_has_unretired_sq && m_sq_addr_rdy[m_oldest_unret_idx] && !has_older_lq_than_retire_sq);
    wire dc_protocol_legal = !(delayed_rsp_fire && dcache_req_valid && (dcache_req_pkt.command == BUS_LOAD) && dcache_req_ready);

    assign env_ok = disp_legal && ex_legal && retire_legal && dc_protocol_legal;

    // L3 duplicate store & speculative store detection
    wire dup_store_sent  = dc_accept_store && !m_sq_valid[dc_sq_idx];
    wire spec_store_sent = dc_accept_store && m_sq_valid[dc_sq_idx] && !m_sq_retired[dc_sq_idx];

    // Next ref_mem_bytes after dc_accept_store (for tx1 tracking)
    logic [3:0][7:0] next_ref_mem_bytes;
    always_comb begin
        next_ref_mem_bytes = ref_mem_bytes;
        if (dc_accept_store && (dcache_req_pkt.addr[31:2] == watched_word)) begin
            case (dcache_req_pkt.mem_size)
                BYTE: next_ref_mem_bytes[dcache_req_pkt.addr[1:0]] = dcache_req_pkt.store_data[7:0];
                HALF: begin
                    if (dcache_req_pkt.addr[1]) begin
                        next_ref_mem_bytes[2] = dcache_req_pkt.store_data[7:0];
                        next_ref_mem_bytes[3] = dcache_req_pkt.store_data[15:8];
                    end else begin
                        next_ref_mem_bytes[0] = dcache_req_pkt.store_data[7:0];
                        next_ref_mem_bytes[1] = dcache_req_pkt.store_data[15:8];
                    end
                end
                default: begin
                    next_ref_mem_bytes[0] = dcache_req_pkt.store_data[7:0];
                    next_ref_mem_bytes[1] = dcache_req_pkt.store_data[15:8];
                    next_ref_mem_bytes[2] = dcache_req_pkt.store_data[23:16];
                    next_ref_mem_bytes[3] = dcache_req_pkt.store_data[31:24];
                end
            endcase
        end
    end

    // Identify whether a drain slot was actually free for SQ (no load winning the port)
    wire sq_drain_slot_open = dcache_req_ready &&
                              !(dcache_req_valid && (dcache_req_pkt.command == BUS_LOAD)) &&
                              !(load_complete_valid && !dcache_rsp_pkt.valid);

    always_ff @(posedge clock) begin
        if (reset) begin
            past_valid           <= 1'b0;
            watched_word         <= sym_word_addr;
            ref_mem_bytes        <= {8'h11, 8'h22, 8'h33, 8'h44};
            m_age_cnt            <= 32'd0;
            p8_watch_valid       <= 1'b0;
            p8_watch_sq_idx      <= 3'd0;
            p8_watch_was_blocked <= 1'b0;
            p8_wait_rdy_cnt      <= 4'd0;
            tx1_handover_active  <= 1'b0;
            tx1_store_age        <= 32'd0;
            tx1_store_word       <= 32'd0;
            tx1_store_bmask      <= 4'b0;
            tx1_pre_mem_bytes    <= {8'h11, 8'h22, 8'h33, 8'h44};
            for (int i = 0; i < 8; i++) begin
                m_lq_valid[i]    <= 1'b0;
                m_lq_rob_tag[i]  <= 4'd0;
                m_lq_size[i]     <= WORD;
                m_lq_unsigned[i] <= 1'b0;
                m_lq_addr_rdy[i] <= 1'b0;
                m_lq_addr[i]     <= 32'd0;
                m_lq_age[i]      <= 32'd0;
                m_lq_in_dc[i]    <= 1'b0;
                m_lq_dc_data[i]  <= 32'd0;

                m_sq_valid[i]    <= 1'b0;
                m_sq_rob_tag[i]  <= 4'd0;
                m_sq_size[i]     <= WORD;
                m_sq_addr_rdy[i] <= 1'b0;
                m_sq_addr[i]     <= 32'd0;
                m_sq_data[i]     <= 32'd0;
                m_sq_retired[i]  <= 1'b0;
                m_sq_age[i]      <= 32'd0;
            end
        end else begin
            past_valid <= 1'b1;

            // 1. Store retire
            if (store_retire_en && m_has_unretired_sq) begin
                m_sq_retired[m_oldest_unret_idx] <= 1'b1;
                if (!p8_watch_valid) begin
                    p8_watch_valid       <= 1'b1;
                    p8_watch_sq_idx      <= m_oldest_unret_idx;
                    p8_watch_was_blocked <= 1'b0;
                    p8_wait_rdy_cnt      <= 4'd0;
                end
            end

            // 2. EX arrival (ignored on flush)
            if (ex_valid && !flush) begin
                if (ex_lsq_idx < 4'd8) begin
                    m_lq_addr_rdy[ex_lsq_idx[2:0]] <= 1'b1;
                    m_lq_addr[ex_lsq_idx[2:0]]     <= ex_addr;
                end else begin
                    m_sq_addr_rdy[ex_lsq_idx[2:0]] <= 1'b1;
                    m_sq_addr[ex_lsq_idx[2:0]]     <= ex_addr;
                    m_sq_data[ex_lsq_idx[2:0]]     <= ex_store_data;
                end
            end

            // 3. Dispatch
            if (lsq_dispatch_en && !flush) begin
                if (disp_is_load) begin
                    m_lq_valid[dispatch_lq_idx[2:0]]    <= 1'b1;
                    m_lq_rob_tag[dispatch_lq_idx[2:0]]  <= disp_rob_tag;
                    m_lq_size[dispatch_lq_idx[2:0]]     <= disp_mem_size;
                    m_lq_unsigned[dispatch_lq_idx[2:0]] <= disp_rd_unsigned;
                    m_lq_addr_rdy[dispatch_lq_idx[2:0]] <= 1'b0;
                    m_lq_age[dispatch_lq_idx[2:0]]      <= m_age_cnt;
                    m_lq_in_dc[dispatch_lq_idx[2:0]]    <= 1'b0;
                    m_age_cnt <= m_age_cnt + 32'd1;
                end else if (disp_is_store) begin
                    m_sq_valid[dispatch_sq_idx[2:0]]    <= 1'b1;
                    m_sq_rob_tag[dispatch_sq_idx[2:0]]  <= disp_rob_tag;
                    m_sq_size[dispatch_sq_idx[2:0]]     <= disp_mem_size;
                    m_sq_addr_rdy[dispatch_sq_idx[2:0]] <= 1'b0;
                    m_sq_retired[dispatch_sq_idx[2:0]]  <= 1'b0;
                    m_sq_age[dispatch_sq_idx[2:0]]      <= m_age_cnt;
                    m_age_cnt <= m_age_cnt + 32'd1;
                end
            end

            // 4. D-Cache BUS_STORE acceptance (always clears SQ slot in fixed LSQ.sv)
            if (dc_accept_store) begin
                ref_mem_bytes         <= next_ref_mem_bytes;
                m_sq_valid[dc_sq_idx] <= 1'b0;
                if (dcache_req_pkt.addr[31:2] == watched_word &&
                    (next_ref_mem_bytes != ref_mem_bytes)) begin
                    tx1_handover_active <= 1'b1;
                    tx1_store_age       <= m_sq_age[dc_sq_idx];
                    tx1_store_word      <= {next_ref_mem_bytes[3], next_ref_mem_bytes[2],
                                            next_ref_mem_bytes[1], next_ref_mem_bytes[0]};
                    tx1_store_bmask     <= ref_bmask(dcache_req_pkt.addr[1:0], dcache_req_pkt.mem_size);
                    tx1_pre_mem_bytes   <= ref_mem_bytes;
                end
            end else if (tx1_handover_active && dcache_req_ready) begin
                // Mirrors LSQ.sv:562 inflight_store_valid clearing on dcache_req_ready
                tx1_handover_active <= 1'b0;
            end

            // P8 watch progression
            if (p8_watch_valid) begin
                if (dc_accept_store && (dc_sq_idx == p8_watch_sq_idx)) begin
                    p8_watch_valid <= 1'b0;
                end else begin
                    if (!dcache_req_ready) p8_watch_was_blocked <= 1'b1;
                    if (sq_drain_slot_open && (p8_wait_rdy_cnt < 4'd15))
                        p8_wait_rdy_cnt <= p8_wait_rdy_cnt + 4'd1;
                end
            end

            // 5. D-Cache BUS_LOAD acceptance (if delayed miss)
            if (dc_accept_load && !dcache_same_cycle_hit && !delayed_rsp_fire) begin
                m_lq_in_dc[dcache_req_pkt.lsq_idx[2:0]]   <= 1'b1;
                m_lq_dc_data[dcache_req_pkt.lsq_idx[2:0]] <= dc_hit_load_val;
            end
            if (delayed_rsp_fire) begin
                m_lq_in_dc[dcache_delayed_rsp_slot] <= 1'b0;
            end

            // 6. Load completion frees LQ slot in mirror
            if (load_complete_valid && comp_lq_found) begin
                m_lq_valid[comp_lq_idx] <= 1'b0;
                m_lq_in_dc[comp_lq_idx] <= 1'b0;
            end

            // 7. Flush clears all LQ and all unretired SQ (preserving committed & same-cycle retired)
            if (flush) begin
                for (int i = 0; i < 8; i++) begin
                    m_lq_valid[i] <= 1'b0;
                    m_lq_in_dc[i] <= 1'b0;
                    if (!(m_sq_valid[i] &&
                          (m_sq_retired[i] || (store_retire_en && m_has_unretired_sq && (i[2:0] == m_oldest_unret_idx))) &&
                          !(dc_accept_store && (i[2:0] == dc_sq_idx)))) begin
                        m_sq_valid[i] <= 1'b0;
                    end
                end
            end
        end
    end

    // =========================================================================
    // Unconditional Safety Assertions
    // =========================================================================
    // P7-a: Every valid load completion matches EXACTLY ONE live, addr-ready LQ entry
    //       (eliminates any !comp_lq_found masking hole!)
    assign p7_load_comp_unique_live =
        !past_valid || !load_complete_valid ||
        ((comp_lq_cnt == 4'd1) && m_lq_addr_rdy[comp_lq_idx]);

    // P7-b: Exact byte-lane golden value on watched_word (forwarding OR cache read)
    assign p7_byte_lane_exact =
        !past_valid || !load_complete_valid || (comp_lq_cnt != 4'd1) ||
        (m_lq_addr[comp_lq_idx][31:2] != watched_word) ||
        (load_complete_value == golden_load_val);

    // L3: Never re-issue an already-drained SQ slot (even on delayed load rsp cycle)
    assign p_l3_no_store_dup_on_rsp = !past_valid || !dup_store_sent;

    // Never issue a speculative (unretired) store to D-cache
    assign p_no_spec_store_to_dcache = !past_valid || !spec_store_sent;

    // P2/H4: sq_has_committed_stores matches mirror committed store presence
    assign p2_h4_committed_store_flag = !past_valid || (sq_has_committed_stores == m_has_committed_sq);

    // P8 Safety: Watched committed store is never silently dropped (sq_has_committed_stores stays 1)
    assign p8_watched_store_not_lost =
        !past_valid || !p8_watch_valid || sq_has_committed_stores;

    // P8 Bounded Drain: Under open store-drain slots (dcache_req_ready && no load winning port),
    // oldest-first drain guarantees watched committed store drains within <= SQ_SZ (8) open slots
    assign p8_bounded_drain_8 =
        !past_valid || !p8_watch_valid || (p8_wait_rdy_cnt < 4'd8);

    // =========================================================================
    // Legacy + High-Discriminative Transaction Covers
    // =========================================================================
    assign c_forward_overlap_two_stores =
        past_valid && load_complete_valid && (comp_lq_cnt == 4'd1) &&
        (m_lq_addr[comp_lq_idx][31:2] == watched_word) &&
        !dcache_rsp_pkt.valid && (golden_byte_from_sq != 4'b0);

    assign c_inflight_handover_load  = past_valid && dc_accept_store;
    assign c_flush_with_store_retire = past_valid && flush && store_retire_en && m_has_unretired_sq;
    assign c_store_during_load_rsp   = past_valid && delayed_rsp_fire && dc_accept_store;

    // Transaction 1 (Discriminative H3 Handover):
    // Older committed store to watched_word modified backing memory & entered handover window;
    // younger load reads an OVERLAPPING byte lane during handover and observes the NEW post-store value!
    wire [31:0] tx1_pre_load_val = ref_extract_word(
        tx1_pre_mem_bytes, m_lq_addr[comp_lq_idx][1:0], m_lq_size[comp_lq_idx], m_lq_unsigned[comp_lq_idx]);
    wire [31:0] cur_mem_load_val = ref_extract_word(
        ref_mem_bytes, m_lq_addr[comp_lq_idx][1:0], m_lq_size[comp_lq_idx], m_lq_unsigned[comp_lq_idx]);

    assign c_tx1_handover_load =
        past_valid && tx1_handover_active &&
        load_complete_valid && (comp_lq_cnt == 4'd1) &&
        (m_lq_addr[comp_lq_idx][31:2] == watched_word) &&
        (m_lq_age[comp_lq_idx] > tx1_store_age) &&
        ((ref_bmask(m_lq_addr[comp_lq_idx][1:0], m_lq_size[comp_lq_idx]) & tx1_store_bmask) != 4'b0) &&
        (load_complete_value == golden_load_val) &&
        (load_complete_value != tx1_pre_load_val);

    // Transaction 2a (Discriminative Two Distinct Older Overlapping Stores -> Forwarding):
    // At least TWO distinct older SQ entries with DIFFERENT store bytes overlap the younger load
    // on watched_word; load forwards and observes a value strictly distinct from backing memory!
    assign c_tx2a_two_stores_fwd =
        past_valid && load_complete_valid && (comp_lq_cnt == 4'd1) &&
        (m_lq_addr[comp_lq_idx][31:2] == watched_word) &&
        !dcache_rsp_pkt.valid &&
        (older_overlap_store_cnt >= 4'd2) &&
        older_overlap_data_diff &&
        (older_distinct_val_overlap_cnt >= 4'd2) &&
        (load_complete_value == golden_load_val) &&
        (load_complete_value != cur_mem_load_val);

    // P8 Blocked-Then-Drained cover: watched committed store blocked by !dcache_req_ready, then drains
    assign c_p8_blocked_then_drained =
        past_valid && p8_watch_valid && p8_watch_was_blocked &&
        dc_accept_store && (dc_sq_idx == p8_watch_sq_idx);

    // Observation outputs
    assign obs_load_comp_valid     = load_complete_valid;
    assign obs_load_comp_tag       = load_complete_tag;
    assign obs_load_comp_val       = load_complete_value;
    assign obs_load_via_fwd        = load_complete_valid && !dcache_rsp_pkt.valid;
    assign obs_load_via_cache      = load_complete_valid && dcache_rsp_pkt.valid;
    assign obs_dc_accept_store     = dc_accept_store;
    assign obs_dc_accept_load      = dc_accept_load;
    assign obs_dc_req_addr         = dcache_req_pkt.addr;
    assign obs_dc_req_store_data   = dcache_req_pkt.store_data;
    assign obs_dc_req_size         = dcache_req_pkt.mem_size;
    assign obs_dc_req_lsq_idx      = dcache_req_pkt.lsq_idx;
    assign obs_sq_has_committed    = sq_has_committed_stores;
    assign obs_sq_empty            = sq_empty;
    assign obs_ref_mem_word        = {ref_mem_bytes[3], ref_mem_bytes[2], ref_mem_bytes[1], ref_mem_bytes[0]};
    assign obs_golden_load_val     = golden_load_val;
    assign obs_tx1_handover_active = tx1_handover_active;
    assign obs_older_overlap_cnt   = older_overlap_store_cnt;

endmodule
