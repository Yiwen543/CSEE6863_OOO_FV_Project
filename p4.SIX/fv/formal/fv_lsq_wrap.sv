`include "verilog/sys_defs.svh"

// Pure black-box formal harness for LSQ.sv (works on real LQ_SZ=8, SQ_SZ=8!).
// Models:
//  - Symbolic watched word address (watched_word_addr) with 4 byte-lane reference memory
//  - Compliant dcache responder (accepts BUS_LOAD/BUS_STORE when dcache_req_ready=1,
//    supports same-cycle load hit OR delayed load miss response, and updates backing word
//    memory when BUS_STORE is accepted)
//  - Checks:
//    * P7 / H3: Byte-lane exact forwarding & dcache load value (LB/LBU/LH/LHU/LW)
//    * L3: No duplicate/dropped store issue when dcache accepts BUS_STORE on valid_load_rsp cycle
//    * P2 / H4: sq_has_committed_stores exactness (speculative stores never stall WFI)
//    * Flush+Retire: committed store survives flush and fires once; speculative store never fires
module fv_lsq_wrap (
    input  logic        clock,
    input  logic        reset,
    input  logic        flush,

    input  logic [29:0] sym_word_addr,

    // Dispatch interface
    input  logic        lsq_dispatch_en,
    input  logic        disp_is_load,
    input  logic        disp_is_store,
    input  logic [3:0]  disp_rob_tag,
    input  MEM_SIZE     disp_mem_size,
    input  logic        disp_rd_unsigned,

    // EX -> LSQ address/data arrival
    input  logic        ex_valid,
    input  logic [3:0]  ex_lsq_idx,
    input  logic [3:0]  ex_rob_tag,
    input  logic [31:0] ex_addr,
    input  logic [31:0] ex_store_data,

    // D-Cache handshake controls
    input  logic        dcache_req_ready,
    input  logic        dcache_same_cycle_hit,  // for BUS_LOAD: return rsp same cycle
    input  logic        dcache_delayed_rsp_en,  // return one previously accepted pending load
    input  logic [2:0]  dcache_delayed_rsp_slot,
    input  logic [31:0] dcache_other_load_data,

    // Retire store commit
    input  logic        store_retire_en,

    // Outputs
    output logic        env_ok,
    output logic        p7_byte_lane_exact,
    output logic        p_l3_no_store_dup_on_rsp,
    output logic        p2_h4_committed_store_flag,
    output logic        p_no_spec_store_to_dcache,
    output logic        c_forward_overlap_two_stores,
    output logic        c_inflight_handover_load,
    output logic        c_flush_with_store_retire,
    output logic        c_store_during_load_rsp
);

    LSQ_DISPATCH_PACKET dispatch_pkt;
    always_comb begin
        dispatch_pkt             = '0;
        dispatch_pkt.valid       = lsq_dispatch_en;
        dispatch_pkt.is_load     = disp_is_load;
        dispatch_pkt.is_store    = disp_is_store;
        dispatch_pkt.rob_tag     = disp_rob_tag;
        dispatch_pkt.mem_size    = disp_mem_size;
        dispatch_pkt.rd_unsigned = disp_rd_unsigned;
    end

    EX_LSQ_PACKET ex_lsq_pkt;
    always_comb begin
        ex_lsq_pkt            = '0;
        ex_lsq_pkt.valid      = ex_valid;
        ex_lsq_pkt.lsq_idx    = ex_lsq_idx;
        ex_lsq_pkt.rob_tag    = ex_rob_tag;
        ex_lsq_pkt.addr       = ex_addr;
        ex_lsq_pkt.store_data = ex_store_data;
    end

    logic        lq_full, sq_full, sq_empty, sq_has_committed_stores;
    logic [3:0]  dispatch_lq_idx, dispatch_sq_idx;
    logic        dcache_req_valid;
    DCACHE_REQ_PACKET dcache_req_pkt;
    DCACHE_RSP_PACKET dcache_rsp_pkt;
    logic        load_complete_valid;
    logic [3:0]  load_complete_tag;
    logic [31:0] load_complete_value;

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
    // Independent Golden Byte-Lane Reference Model for watched_word_addr
    // =========================================================================
    logic        past_valid;
    logic [29:0] watched_word;
    logic [3:0][7:0] ref_mem_bytes; // 4 byte lanes of backing memory at watched_word

    // Mirror active LQ/SQ entries in the harness to compute golden expected load value
    // (purely from external dispatch/EX/retire/flush/dcache-accept events!)
    logic        m_lq_valid      [7:0];
    logic [3:0]  m_lq_rob_tag    [7:0];
    MEM_SIZE     m_lq_size       [7:0];
    logic        m_lq_unsigned   [7:0];
    logic        m_lq_addr_rdy   [7:0];
    logic [31:0] m_lq_addr       [7:0];
    logic [31:0] m_lq_age        [7:0];
    logic        m_lq_in_dc      [7:0]; // sent to dcache, awaiting delayed rsp
    logic [31:0] m_lq_dc_data    [7:0]; // data snapshotted by dcache upon BUS_LOAD accept

    logic        m_sq_valid      [7:0];
    logic [3:0]  m_sq_rob_tag    [7:0];
    MEM_SIZE     m_sq_size       [7:0];
    logic        m_sq_addr_rdy   [7:0];
    logic [31:0] m_sq_addr       [7:0];
    logic [31:0] m_sq_data       [7:0];
    logic        m_sq_retired    [7:0];
    logic        m_sq_sent_dc    [7:0]; // already accepted by dcache!
    logic [31:0] m_sq_age        [7:0];
    logic [31:0] m_age_cnt;

    // Helper to extract byte/half/word with sign/zero extension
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

    // D-Cache response generation (compliant with dcache.sv):
    // - If dcache_delayed_rsp_en && m_lq_in_dc[slot], return delayed response
    // - Else if BUS_LOAD accepted this cycle && dcache_same_cycle_hit, return same-cycle hit
    wire dc_accept = dcache_req_valid && dcache_req_ready;
    wire dc_accept_load  = dc_accept && (dcache_req_pkt.command == BUS_LOAD);
    wire dc_accept_store = dc_accept && (dcache_req_pkt.command == BUS_STORE);
    wire delayed_rsp_fire = dcache_delayed_rsp_en && m_lq_in_dc[dcache_delayed_rsp_slot];

    // Note: in dcache.sv, when mshr_resp_to_lsq=1, req_ready=0 for BUS_LOAD,
    // BUT req_ready CAN BE 1 for BUS_STORE! That's the EXACT real dcache.sv protocol!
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

    // Find oldest unretired store in mirror SQ
    logic        m_has_unretired_sq;
    logic [2:0]  m_oldest_unret_idx;
    logic [31:0] m_oldest_unret_age;
    logic        m_has_committed_sq;
    always_comb begin
        m_has_unretired_sq = 1'b0;
        m_oldest_unret_idx = 3'd0;
        m_oldest_unret_age = 32'hffff_ffff;
        m_has_committed_sq = 1'b0;
        for (int i = 0; i < 8; i++) begin
            if (m_sq_valid[i] && !m_sq_retired[i]) begin
                if (!m_has_unretired_sq || (m_sq_age[i] < m_oldest_unret_age)) begin
                    m_has_unretired_sq = 1'b1;
                    m_oldest_unret_idx = i[2:0];
                    m_oldest_unret_age = m_sq_age[i];
                end
            end
            if (m_sq_valid[i] && m_sq_retired[i] && !m_sq_sent_dc[i]) begin
                m_has_committed_sq = 1'b1;
            end
        end
    end

    // Compute golden expected value for any completing watched load
    logic        comp_lq_found;
    logic [2:0]  comp_lq_idx;
    logic [3:0][7:0] golden_bytes;
    logic [31:0] golden_byte_age [3:0];
    logic [3:0]  golden_byte_from_sq;

    always_comb begin
        logic [3:0] sm;
        logic [3:0][7:0] sb;
        integer i, s, b;
        sm = 4'b0000;
        sb = '0;
        i = 0; s = 0; b = 0;
        comp_lq_found = 1'b0;
        comp_lq_idx   = 3'd0;
        if (load_complete_valid) begin
            for (i = 0; i < 8; i = i + 1) begin
                if (!comp_lq_found && m_lq_valid[i] && (m_lq_rob_tag[i] == load_complete_tag)) begin
                    comp_lq_found = 1'b1;
                    comp_lq_idx   = i[2:0];
                end
            end
        end

        // Start from backing memory bytes
        for (b = 0; b < 4; b = b + 1) begin
            golden_bytes[b]        = ref_mem_bytes[b];
            golden_byte_age[b]     = 32'd0;
            golden_byte_from_sq[b] = 1'b0;
        end
        // Overlay every older valid SQ entry (not yet drained to ref_mem_bytes) at watched_word
        if (comp_lq_found && m_lq_addr_rdy[comp_lq_idx] && (m_lq_addr[comp_lq_idx][31:2] == watched_word)) begin
            for (s = 0; s < 8; s = s + 1) begin
                sm = 4'b0000;
                sb = '0;
                if (m_sq_valid[s] && !m_sq_sent_dc[s] && m_sq_addr_rdy[s] &&
                    (m_sq_age[s] < m_lq_age[comp_lq_idx]) &&
                    (m_sq_addr[s][31:2] == watched_word)) begin
                    sm = ref_bmask(m_sq_addr[s][1:0], m_sq_size[s]);
                    case (m_sq_size[s])
                        BYTE: begin
                            sb[m_sq_addr[s][1:0]] = m_sq_data[s][7:0];
                        end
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

    // Check if an incoming ROB tag is currently unique among active LQ/SQ entries (guaranteed by ROB)
    logic rob_tag_in_use;
    always_comb begin
        rob_tag_in_use = 1'b0;
        for (int i = 0; i < 8; i++) begin
            if (m_lq_valid[i] && (m_lq_rob_tag[i] == disp_rob_tag)) rob_tag_in_use = 1'b1;
            if (m_sq_valid[i] && !m_sq_retired[i] && (m_sq_rob_tag[i] == disp_rob_tag)) rob_tag_in_use = 1'b1;
        end
    end

    // Legal upstream pipeline/dcache contract assumptions (derived directly from stage_id, ROB, dcache.sv):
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

    // EX updates an allocated, not-yet-addr-ready entry with matching rob_tag
    wire ex_legal = !ex_valid || (
        ex_aligned && (
            (ex_lsq_idx < 4'd8 && m_lq_valid[ex_lsq_idx[2:0]] && !m_lq_addr_rdy[ex_lsq_idx[2:0]] && (m_lq_rob_tag[ex_lsq_idx[2:0]] == ex_rob_tag)) ||
            (ex_lsq_idx >= 4'd8 && m_sq_valid[ex_lsq_idx[2:0]] && !m_sq_addr_rdy[ex_lsq_idx[2:0]] && (m_sq_rob_tag[ex_lsq_idx[2:0]] == ex_rob_tag))
        )
    );

    // ROB retires a store only if an unretired store exists AND its EX address/data already arrived (ROB ready=1)
    wire retire_legal = !store_retire_en || (m_has_unretired_sq && m_sq_addr_rdy[m_oldest_unret_idx]);

    // Real dcache.sv protocol (dcache.sv:346): when delayed load rsp drives rsp port,
    // dcache sets req_ready=0 for BUS_LOAD, while BUS_STORE CAN still have req_ready=1!
    wire dc_protocol_legal = !(delayed_rsp_fire && dcache_req_valid && (dcache_req_pkt.command == BUS_LOAD) && dcache_req_ready);

    assign env_ok = disp_legal && ex_legal && retire_legal && dc_protocol_legal;

    // Detect L3 bug: dcache accepts BUS_STORE for an SQ slot that was ALREADY sent to dcache,
    // OR dcache accepts BUS_STORE while LSQ fails to pop it (we check duplicate send on same SQ slot!)
    logic dup_store_sent;
    logic spec_store_sent;
    wire [2:0] dc_sq_idx = dcache_req_pkt.lsq_idx[2:0];

    always_comb begin
        dup_store_sent  = dc_accept_store && (!m_sq_valid[dc_sq_idx] || m_sq_sent_dc[dc_sq_idx]);
        spec_store_sent = dc_accept_store && m_sq_valid[dc_sq_idx] && !m_sq_retired[dc_sq_idx];
    end

    // Track state updates
    always_ff @(posedge clock) begin
        if (reset) begin
            past_valid    <= 1'b0;
            watched_word  <= sym_word_addr;
            ref_mem_bytes <= {8'h11, 8'h22, 8'h33, 8'h44};
            m_age_cnt     <= 32'd0;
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
                m_sq_sent_dc[i]  <= 1'b0;
                m_sq_age[i]      <= 32'd0;
            end
        end else begin
            past_valid <= 1'b1;

            // 1. Store retire
            if (store_retire_en && m_has_unretired_sq) begin
                m_sq_retired[m_oldest_unret_idx] <= 1'b1;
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
                    m_sq_sent_dc[dispatch_sq_idx[2:0]]  <= 1'b0;
                    m_sq_age[dispatch_sq_idx[2:0]]      <= m_age_cnt;
                    m_age_cnt <= m_age_cnt + 32'd1;
                end
            end

            // 4. D-Cache BUS_STORE acceptance updates backing memory & marks SQ sent
            if (dc_accept_store) begin
                if (dcache_req_pkt.addr[31:2] == watched_word) begin
                    case (dcache_req_pkt.mem_size)
                        BYTE: ref_mem_bytes[dcache_req_pkt.addr[1:0]] <= dcache_req_pkt.store_data[7:0];
                        HALF: begin
                            if (dcache_req_pkt.addr[1]) begin
                                ref_mem_bytes[2] <= dcache_req_pkt.store_data[7:0];
                                ref_mem_bytes[3] <= dcache_req_pkt.store_data[15:8];
                            end else begin
                                ref_mem_bytes[0] <= dcache_req_pkt.store_data[7:0];
                                ref_mem_bytes[1] <= dcache_req_pkt.store_data[15:8];
                            end
                        end
                        default: begin
                            ref_mem_bytes[0] <= dcache_req_pkt.store_data[7:0];
                            ref_mem_bytes[1] <= dcache_req_pkt.store_data[15:8];
                            ref_mem_bytes[2] <= dcache_req_pkt.store_data[23:16];
                            ref_mem_bytes[3] <= dcache_req_pkt.store_data[31:24];
                        end
                    endcase
                end
                m_sq_sent_dc[dc_sq_idx] <= 1'b1;
                // Only clear mirror SQ slot if LSQ will actually free it on this cycle
                // (so if L3 fails to free it, the next cycle catches dup_store_sent!)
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

            // Free mirror SQ when actually drained and not duplicated
            // Note: on normal store drain, LSQ clears sq_table[dc_sq_idx]; if it did,
            // future dispatch can reuse dc_sq_idx. We free m_sq_valid when !dup_store_sent
            // and !delayed_rsp_fire (Wait: keep m_sq_sent_dc=1 if delayed_rsp_fire so L3 triggers!).
            if (dc_accept_store && !delayed_rsp_fire) begin
                m_sq_valid[dc_sq_idx]   <= 1'b0;
                m_sq_sent_dc[dc_sq_idx] <= 1'b0;
            end

            // 7. Flush clears all LQ and all unretired SQ (preserving retired & same-cycle retired)
            if (flush) begin
                for (int i = 0; i < 8; i++) begin
                    m_lq_valid[i] <= 1'b0;
                    m_lq_in_dc[i] <= 1'b0;
                    if (!(m_sq_valid[i] && (m_sq_retired[i] || (store_retire_en && m_has_unretired_sq && (i == m_oldest_unret_idx))) &&
                          !(dc_accept_store && !delayed_rsp_fire && (i == dc_sq_idx)))) begin
                        m_sq_valid[i]   <= 1'b0;
                        m_sq_sent_dc[i] <= 1'b0;
                    end
                end
            end
        end
    end

    // Assertions
    assign p7_byte_lane_exact = !past_valid || !load_complete_valid || !comp_lq_found ||
                                (m_lq_addr[comp_lq_idx][31:2] != watched_word) ||
                                (load_complete_value == golden_load_val);

    assign p_l3_no_store_dup_on_rsp = !past_valid || !dup_store_sent;
    assign p_no_spec_store_to_dcache = !past_valid || !spec_store_sent;
    assign p2_h4_committed_store_flag = !past_valid || (sq_has_committed_stores == m_has_committed_sq);

    // Covers
    assign c_forward_overlap_two_stores = past_valid && load_complete_valid && comp_lq_found &&
                                          (m_lq_addr[comp_lq_idx][31:2] == watched_word) &&
                                          !dcache_rsp_pkt.valid && (golden_byte_from_sq != 4'b0);
    assign c_inflight_handover_load     = past_valid && dc_accept_store;
    assign c_flush_with_store_retire    = past_valid && flush && store_retire_en && m_has_unretired_sq;
    assign c_store_during_load_rsp      = past_valid && delayed_rsp_fire && dc_accept_store;

endmodule
