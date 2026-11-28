`include "verilog/sys_defs.svh"

typedef struct packed {
    logic                       valid;
    logic [$clog2(`ROB_SZ)-1:0] rob_tag;
    MEM_SIZE                    mem_size;
    logic                       rd_unsigned;
    logic                       addr_ready;
    logic [`XLEN-1:0]           addr;
    logic                       issued;
    logic [31:0]                age;
} LQ_ENTRY;

typedef struct packed {
    logic                       valid;
    logic [$clog2(`ROB_SZ)-1:0] rob_tag;
    MEM_SIZE                    mem_size;
    logic                       addr_ready;
    logic [`XLEN-1:0]           addr;
    logic [`XLEN-1:0]           store_data;
    logic                       store_retired;
    logic                       issued;
    logic [31:0]                age;
} SQ_ENTRY;

module LSQ (
    input  logic                          clock,
    input  logic                          reset,
    input  logic                          flush,

    input  logic                          lsq_dispatch_en,
    input  LSQ_DISPATCH_PACKET            dispatch_pkt,
    output logic                          lq_full,
    output logic                          sq_full,
    output logic [$clog2(`LSQ_SZ)-1:0]    dispatch_lq_idx,
    output logic [$clog2(`LSQ_SZ)-1:0]    dispatch_sq_idx,

    input  EX_LSQ_PACKET                  ex_lsq_pkt,

    input  logic                          dcache_req_ready,
    output logic                          dcache_req_valid,
    output DCACHE_REQ_PACKET              dcache_req_pkt,
    input  DCACHE_RSP_PACKET              dcache_rsp_pkt,

    output logic                          load_complete_valid,
    output logic [$clog2(`ROB_SZ)-1:0]    load_complete_tag,
    output logic [`XLEN-1:0]              load_complete_value,

    input  logic                          store_retire_en,
    input  logic [$clog2(`ROB_SZ)-1:0]    store_retire_rob_tag,

    output logic                          sq_empty,
    // True if SQ contains any retired-but-not-yet-issued store. This is
    // what WFI retire gating needs to wait for — speculative stores that
    // never got to the retire stage are irrelevant (they'll be flushed
    // or simply never drain), and gating on them causes hangs when
    // fetch keeps speculating past the WFI.
    output logic                          sq_has_committed_stores
);

    localparam int LSQ_IDX_W = $clog2(`LSQ_SZ);
    localparam int LQ_IDX_W  = $clog2(`LQ_SZ);
    localparam int SQ_IDX_W  = $clog2(`SQ_SZ);

    LQ_ENTRY lq_table   [`LQ_SZ-1:0];
    LQ_ENTRY lq_table_n [`LQ_SZ-1:0];
    SQ_ENTRY sq_table   [`SQ_SZ-1:0];
    SQ_ENTRY sq_table_n [`SQ_SZ-1:0];

    logic [31:0] age_counter, age_counter_n;

    logic                  lq_free_valid;
    logic [LQ_IDX_W-1:0]   lq_free_idx;
    logic                  sq_free_valid;
    logic [SQ_IDX_W-1:0]   sq_free_idx;

    logic                  ex_hits_lq;
    logic                  ex_hits_sq;
    logic [LQ_IDX_W-1:0]   ex_lq_idx;
    logic [SQ_IDX_W-1:0]   ex_sq_idx;

    logic                  rsp_hits_lq;
    logic [LQ_IDX_W-1:0]   rsp_lq_idx;
    logic                  valid_load_rsp;

    logic                  load_candidate_valid;
    logic [LQ_IDX_W-1:0]   load_candidate_idx;
    logic                  load_candidate_forward;
    logic [`XLEN-1:0]      load_candidate_value;
    logic [31:0]           load_candidate_age;

    logic                  store_candidate_valid;
    logic [SQ_IDX_W-1:0]   store_candidate_idx;
    logic [31:0]           store_candidate_age;

    logic                  request_fire;
    logic                  forward_candidate_fire;
    logic                  forward_fire;
    logic                  rsp_matches_new_load_issue;
    logic                  store_issue_fire;

    integer                flush_scan;

    // Track one in-flight retired store after it has left SQ but before dcache
    // returns to IDLE. This keeps forwarding precise across dcache WAIT_STORE.
    logic                  inflight_store_valid, inflight_store_valid_n;
    logic [31:0]           inflight_store_age, inflight_store_age_n;
    logic [`XLEN-1:0]      inflight_store_addr, inflight_store_addr_n;
    logic [`XLEN-1:0]      inflight_store_data, inflight_store_data_n;
    MEM_SIZE               inflight_store_mem_size, inflight_store_mem_size_n;

    // 根据地址的最低两位和操作大小，生成 4-bit 掩码 (用于判断重叠冲突)
    function automatic logic [3:0] byte_mask(
        input logic [`XLEN-1:0] addr,
        input MEM_SIZE          mem_size
    );
        begin
            case (mem_size)
                BYTE: byte_mask = 4'b0001 << addr[1:0];
                HALF: byte_mask = addr[1] ? 4'b1100 : 4'b0011;
                default: byte_mask = 4'b1111;
            endcase
        end
    endfunction

    //对齐存储数据（Store Data Alignment）
    function automatic logic [`XLEN-1:0] store_word_image(
        input logic [`XLEN-1:0] addr,
        input logic [`XLEN-1:0] store_data,
        input MEM_SIZE          mem_size
    );
        logic [`XLEN-1:0] word_image;
        begin
            word_image = '0;

            case (mem_size)
                BYTE: begin
                    case (addr[1:0])
                        2'd0: word_image[7:0]   = store_data[7:0];
                        2'd1: word_image[15:8]  = store_data[7:0];
                        2'd2: word_image[23:16] = store_data[7:0];
                        default: word_image[31:24] = store_data[7:0];
                    endcase
                end
                HALF: begin
                    if (addr[1]) begin
                        word_image[31:16] = store_data[15:0];
                    end else begin
                        word_image[15:0] = store_data[15:0];
                    end
                end
                default: begin
                    word_image = store_data;
                end
            endcase

            store_word_image = word_image;
        end
    endfunction

    // Load 提取函数：从 32 位的 Cache 数据(或前递数据)中抠出想要的字节/半字，并做符号扩展
    function automatic logic [`XLEN-1:0] extract_load_data(
        input logic [`XLEN-1:0] word_data,
        input logic [`XLEN-1:0] addr,
        input MEM_SIZE          mem_size,
        input logic             rd_unsigned
    );
        logic [`XLEN-1:0] data_out;
        logic [7:0]        byte_data;
        logic [15:0]       half_data;
        begin
            data_out = '0;

            case (mem_size)
                BYTE: begin
                    case (addr[1:0])
                        2'd0: byte_data = word_data[7:0];
                        2'd1: byte_data = word_data[15:8];
                        2'd2: byte_data = word_data[23:16];
                        default: byte_data = word_data[31:24];
                    endcase
                    data_out[7:0] = byte_data;
                    if (!rd_unsigned) begin
                        data_out[`XLEN-1:8] = {(`XLEN-8){byte_data[7]}};
                    end
                end
                HALF: begin
                    half_data = addr[1] ? word_data[31:16] : word_data[15:0];
                    data_out[15:0] = half_data;
                    if (!rd_unsigned) begin
                        data_out[`XLEN-1:16] = {(`XLEN-16){half_data[15]}};
                    end
                end
                default: begin
                    data_out = word_data;
                end
            endcase

            extract_load_data = data_out;
        end
    endfunction

    assign dispatch_lq_idx = {{(LSQ_IDX_W-LQ_IDX_W){1'b0}}, lq_free_idx};
    assign dispatch_sq_idx = `LQ_SZ + {{(LSQ_IDX_W-SQ_IDX_W){1'b0}}, sq_free_idx};

    // 解析 EX 阶段送来的 index，判断是属于 LQ 还是 SQ
    assign ex_hits_lq = ex_lsq_pkt.lsq_idx < `LQ_SZ;
    assign ex_hits_sq = !ex_hits_lq;
    assign ex_lq_idx  = ex_lsq_pkt.lsq_idx[LQ_IDX_W-1:0];
    assign ex_sq_idx  = ex_lsq_pkt.lsq_idx[SQ_IDX_W-1:0] - SQ_IDX_W'(`LQ_SZ);

    // 解析 Cache 返回响应，看是哪个 Load
    assign rsp_hits_lq   = dcache_rsp_pkt.lsq_idx < `LQ_SZ;
    assign rsp_lq_idx    = dcache_rsp_pkt.lsq_idx[LQ_IDX_W-1:0];
    // On flush cycles, suppress speculative load requests to dcache while still
    // allowing committed store drains to proceed.
    wire load_req_candidate = !flush && load_candidate_valid && !load_candidate_forward;
    assign dcache_req_valid = load_req_candidate ? 1'b1
                                                 : (!flush && load_candidate_valid) ? 1'b0
                                                                                    : store_candidate_valid;
    assign request_fire = dcache_req_valid && dcache_req_ready;
    assign forward_candidate_fire = !flush && load_candidate_valid && load_candidate_forward;
    // dcache 在 load hit 时会同拍返回 rsp；此时 issued 还没写回 lq_table。
    assign rsp_matches_new_load_issue = request_fire &&
                                        load_req_candidate &&
                                        rsp_hits_lq &&
                                        (rsp_lq_idx == load_candidate_idx);
    // Match both LSQ index and ROB tag to avoid accepting a stale response
    // after index reuse (especially around flush / long-latency miss cases).
    assign valid_load_rsp = dcache_rsp_pkt.valid &&
                            rsp_hits_lq &&
                            lq_table[rsp_lq_idx].valid &&
                            (dcache_rsp_pkt.rob_tag == lq_table[rsp_lq_idx].rob_tag) &&
                            (lq_table[rsp_lq_idx].issued ||
                             rsp_matches_new_load_issue);
    // 每拍只允许一个 load completion：
    // 若 dcache 同拍返回，则优先处理该响应，前递的 load 延后一拍再完成。
    assign forward_fire = !valid_load_rsp && forward_candidate_fire;
    // Bug L3 fix: dcache can accept a BUS_STORE on the same cycle it returns a
    // delayed load miss response on rsp! Do NOT gate store_issue_fire with !valid_load_rsp,
    // otherwise dcache consumes the store while LSQ leaves it in SQ and re-issues it!
    assign store_issue_fire = request_fire &&
                              !(!flush && load_candidate_valid) &&
                              store_candidate_valid;

    assign load_complete_valid = valid_load_rsp || forward_fire;
    assign load_complete_tag   = valid_load_rsp ? dcache_rsp_pkt.rob_tag
                                                : lq_table[load_candidate_idx].rob_tag;
    assign load_complete_value = valid_load_rsp ? dcache_rsp_pkt.load_data
                                                : load_candidate_value;

    always_comb begin
        integer lq_free_scan;
        integer sq_free_scan;

        lq_free_valid = 1'b0;
        lq_free_idx   = '0;
        for (lq_free_scan = 0; lq_free_scan < `LQ_SZ; lq_free_scan = lq_free_scan + 1) begin
            if (!lq_free_valid && !lq_table[lq_free_scan].valid) begin
                lq_free_valid = 1'b1;
                lq_free_idx   = lq_free_scan[LQ_IDX_W-1:0];
            end
        end

        sq_free_valid = 1'b0;
        sq_free_idx   = '0;
        for (sq_free_scan = 0; sq_free_scan < `SQ_SZ; sq_free_scan = sq_free_scan + 1) begin
            if (!sq_free_valid && !sq_table[sq_free_scan].valid) begin
                sq_free_valid = 1'b1;
                sq_free_idx   = sq_free_scan[SQ_IDX_W-1:0];
            end
        end

        lq_full = !lq_free_valid;
        sq_full = !sq_free_valid;

        sq_empty = 1'b1;
        sq_has_committed_stores = 1'b0;
        for (int sq_empty_scan = 0; sq_empty_scan < `SQ_SZ; sq_empty_scan++) begin
            if (sq_table[sq_empty_scan].valid) sq_empty = 1'b0;
            if (sq_table[sq_empty_scan].valid &&
                sq_table[sq_empty_scan].store_retired &&
                !sq_table[sq_empty_scan].issued) begin
                sq_has_committed_stores = 1'b1;
            end
        end
    end

    //store-load-forwarding
    always_comb begin
        integer lq_candidate_scan;
        integer sq_dep_scan;

        load_candidate_valid   = 1'b0;
        load_candidate_idx     = '0;
        load_candidate_forward = 1'b0;
        load_candidate_value   = '0;
        load_candidate_age     = 32'hffff_ffff;

        // 遍历所有 Load 指令
        for (lq_candidate_scan = 0;
             lq_candidate_scan < `LQ_SZ;
             lq_candidate_scan = lq_candidate_scan + 1) begin
            logic                 load_blocked;
            logic                 forward_found;
            logic [`XLEN-1:0]     forward_word;
            logic [31:0]          forward_age;
            logic [3:0]           load_mask;

            if (!lq_table[lq_candidate_scan].valid ||
                !lq_table[lq_candidate_scan].addr_ready ||
                lq_table[lq_candidate_scan].issued) begin
                continue;
            end

            load_blocked  = 1'b0;
            forward_found = 1'b0;
            forward_word  = '0;
            forward_age   = '0;
            load_mask     = byte_mask(lq_table[lq_candidate_scan].addr,
                                      lq_table[lq_candidate_scan].mem_size);

            // 内部循环：遍历所有 Store，检查是否存在数据依赖 (Dependency Check)
            for (sq_dep_scan = 0; sq_dep_scan < `SQ_SZ; sq_dep_scan = sq_dep_scan + 1) begin
                logic [3:0] store_mask;
                logic [3:0] overlap_mask;

                store_mask   = 4'b0000;
                overlap_mask = 4'b0000;

                // 排除无效的 Store，以及比当前 Load 年轻的 Store (时间倒流是不可能的)
                if (!sq_table[sq_dep_scan].valid ||
                    (sq_table[sq_dep_scan].age >= lq_table[lq_candidate_scan].age)) begin
                    continue;
                end

                // 如果遇到比我老，但地址还没算出来的 Store -> 极度危险！阻塞 Load (等它算出来再说)
                if (!sq_table[sq_dep_scan].addr_ready) begin
                    load_blocked = 1'b1;
                    continue;
                end

                if (sq_table[sq_dep_scan].addr[`XLEN-1:2] !=
                    lq_table[lq_candidate_scan].addr[`XLEN-1:2]) begin
                    continue;
                end

                store_mask   = byte_mask(sq_table[sq_dep_scan].addr, sq_table[sq_dep_scan].mem_size);
                overlap_mask = store_mask & load_mask;

                if (overlap_mask == 4'b0000) begin
                    continue;
                end

                if (overlap_mask != load_mask) begin
                    load_blocked = 1'b1;
                end else if (!forward_found || (sq_table[sq_dep_scan].age > forward_age)) begin
                    //age > forward_age 就是在确保随着循环扫描，我们不断更新替换，最终拿到的是最新的那个完全覆盖的 Store 的数据。
                    forward_found = 1'b1;
                    forward_age   = sq_table[sq_dep_scan].age;
                    forward_word  = store_word_image(
                        sq_table[sq_dep_scan].addr,
                        sq_table[sq_dep_scan].store_data,
                        sq_table[sq_dep_scan].mem_size
                    );
                end
            end

            // Also consider the single store currently in dcache's pipeline.
            begin
                logic [3:0] inflight_store_mask;
                logic [3:0] inflight_overlap_mask;
                inflight_store_mask   = 4'b0000;
                inflight_overlap_mask = 4'b0000;
                if (inflight_store_valid &&
                    (inflight_store_age < lq_table[lq_candidate_scan].age) &&
                    (inflight_store_addr[`XLEN-1:2] == lq_table[lq_candidate_scan].addr[`XLEN-1:2])) begin
                    inflight_store_mask   = byte_mask(inflight_store_addr, inflight_store_mem_size);
                    inflight_overlap_mask = inflight_store_mask & load_mask;

                    if (inflight_overlap_mask != 4'b0000) begin
                        if (inflight_overlap_mask != load_mask) begin
                            load_blocked = 1'b1;
                        end else if (!forward_found || (inflight_store_age > forward_age)) begin
                            forward_found = 1'b1;
                            forward_age   = inflight_store_age;
                            forward_word  = store_word_image(
                                inflight_store_addr,
                                inflight_store_data,
                                inflight_store_mem_size
                            );
                        end
                    end
                end
            end

            if (!load_blocked && (lq_table[lq_candidate_scan].age < load_candidate_age)) begin
                load_candidate_valid   = 1'b1;
                load_candidate_idx     = lq_candidate_scan[LQ_IDX_W-1:0];
                load_candidate_forward = forward_found;
                load_candidate_age     = lq_table[lq_candidate_scan].age;
                if (forward_found) begin
                    load_candidate_value = extract_load_data(
                        forward_word,
                        lq_table[lq_candidate_scan].addr,
                        lq_table[lq_candidate_scan].mem_size,
                        lq_table[lq_candidate_scan].rd_unsigned
                    );
                end else begin
                    load_candidate_value = '0;
                end
            end
        end
    end

    always_comb begin
        integer sq_candidate_scan;

        store_candidate_valid = 1'b0;
        store_candidate_idx   = '0;
        store_candidate_age   = 32'hffff_ffff;

        for (sq_candidate_scan = 0;
             sq_candidate_scan < `SQ_SZ;
             sq_candidate_scan = sq_candidate_scan + 1) begin
            if (sq_table[sq_candidate_scan].valid &&
                sq_table[sq_candidate_scan].addr_ready &&
                sq_table[sq_candidate_scan].store_retired &&
                !sq_table[sq_candidate_scan].issued &&
                (sq_table[sq_candidate_scan].age < store_candidate_age)) begin
                store_candidate_valid = 1'b1;
                store_candidate_idx   = sq_candidate_scan[SQ_IDX_W-1:0];
                store_candidate_age   = sq_table[sq_candidate_scan].age;
            end
        end
    end

    always_comb begin
        dcache_req_pkt = '0;

        if (load_req_candidate) begin
            dcache_req_pkt.valid       = 1'b1;
            dcache_req_pkt.command     = BUS_LOAD;
            dcache_req_pkt.addr        = lq_table[load_candidate_idx].addr;
            dcache_req_pkt.mem_size    = lq_table[load_candidate_idx].mem_size;
            dcache_req_pkt.rd_unsigned = lq_table[load_candidate_idx].rd_unsigned;
            dcache_req_pkt.rob_tag     = lq_table[load_candidate_idx].rob_tag;
            dcache_req_pkt.lsq_idx     = {{(LSQ_IDX_W-LQ_IDX_W){1'b0}}, load_candidate_idx};
        end else if (!(!flush && load_candidate_valid) && store_candidate_valid) begin
            dcache_req_pkt.valid       = 1'b1;
            dcache_req_pkt.command     = BUS_STORE;
            dcache_req_pkt.addr        = sq_table[store_candidate_idx].addr;
            dcache_req_pkt.store_data  = sq_table[store_candidate_idx].store_data;
            dcache_req_pkt.mem_size    = sq_table[store_candidate_idx].mem_size;
            dcache_req_pkt.rd_unsigned = 1'b0;
            dcache_req_pkt.rob_tag     = sq_table[store_candidate_idx].rob_tag;
            dcache_req_pkt.lsq_idx     = `LQ_SZ + {{(LSQ_IDX_W-SQ_IDX_W){1'b0}}, store_candidate_idx};
        end
    end

    always_comb begin
        integer next_lq_scan;
        integer next_sq_scan;
        integer retire_scan;
        logic [SQ_IDX_W-1:0] retire_sq_idx;
        logic [31:0]         retire_sq_age;
        logic                retire_sq_found;

        retire_scan     = 0;
        retire_sq_idx   = '0;
        retire_sq_age   = 32'hffff_ffff;
        retire_sq_found = 1'b0;

        age_counter_n = age_counter;
        inflight_store_valid_n    = inflight_store_valid;
        inflight_store_age_n      = inflight_store_age;
        inflight_store_addr_n     = inflight_store_addr;
        inflight_store_data_n     = inflight_store_data;
        inflight_store_mem_size_n = inflight_store_mem_size;

        for (next_lq_scan = 0; next_lq_scan < `LQ_SZ; next_lq_scan = next_lq_scan + 1) begin
            lq_table_n[next_lq_scan] = lq_table[next_lq_scan];
        end
        for (next_sq_scan = 0; next_sq_scan < `SQ_SZ; next_sq_scan = next_sq_scan + 1) begin
            sq_table_n[next_sq_scan] = sq_table[next_sq_scan];
        end

        if (store_retire_en) begin
            // ROB 按程序序退休 store。这里按 age 找到最老且尚未退休的 SQ 项，
            // 比按 rob_tag 全匹配更稳健（可避免 tag 回绕时误标记多项）。
            retire_sq_idx   = '0;
            retire_sq_age   = 32'hffff_ffff;
            retire_sq_found = 1'b0;
            for (retire_scan = 0; retire_scan < `SQ_SZ; retire_scan = retire_scan + 1) begin
                if (sq_table[retire_scan].valid &&
                    !sq_table[retire_scan].store_retired &&
                    (!retire_sq_found || (sq_table[retire_scan].age < retire_sq_age))) begin
                    retire_sq_found = 1'b1;
                    retire_sq_idx   = retire_scan[SQ_IDX_W-1:0];
                    retire_sq_age   = sq_table[retire_scan].age;
                end
            end
            if (retire_sq_found) begin
                sq_table_n[retire_sq_idx].store_retired = 1'b1;
            end
        end

        // Ignore EX->LSQ address/data updates on flush cycles so wrong-path
        // packets cannot mutate surviving retired-store state.
        if (ex_lsq_pkt.valid && !flush) begin
            if (ex_hits_lq && lq_table[ex_lq_idx].valid) begin
                lq_table_n[ex_lq_idx].addr_ready = 1'b1;
                lq_table_n[ex_lq_idx].addr       = ex_lsq_pkt.addr;
            end else if (ex_hits_sq && sq_table[ex_sq_idx].valid) begin
                sq_table_n[ex_sq_idx].addr_ready = 1'b1;
                sq_table_n[ex_sq_idx].addr       = ex_lsq_pkt.addr;
                sq_table_n[ex_sq_idx].store_data = ex_lsq_pkt.store_data;
            end
        end

        if (lsq_dispatch_en) begin
            if (dispatch_pkt.is_load && lq_free_valid) begin
                lq_table_n[lq_free_idx].valid       = dispatch_pkt.valid;
                lq_table_n[lq_free_idx].rob_tag     = dispatch_pkt.rob_tag;
                lq_table_n[lq_free_idx].mem_size    = dispatch_pkt.mem_size;
                lq_table_n[lq_free_idx].rd_unsigned = dispatch_pkt.rd_unsigned;
                lq_table_n[lq_free_idx].addr_ready  = 1'b0;
                lq_table_n[lq_free_idx].addr        = '0;
                lq_table_n[lq_free_idx].issued      = 1'b0;
                lq_table_n[lq_free_idx].age         = age_counter;
                age_counter_n                       = age_counter + 1'b1;
            end else if (dispatch_pkt.is_store && sq_free_valid) begin
                sq_table_n[sq_free_idx].valid         = dispatch_pkt.valid;
                sq_table_n[sq_free_idx].rob_tag       = dispatch_pkt.rob_tag;
                sq_table_n[sq_free_idx].mem_size      = dispatch_pkt.mem_size;
                sq_table_n[sq_free_idx].addr_ready    = 1'b0;
                sq_table_n[sq_free_idx].addr          = '0;
                sq_table_n[sq_free_idx].store_data    = '0;
                sq_table_n[sq_free_idx].store_retired = 1'b0;
                sq_table_n[sq_free_idx].issued        = 1'b0;
                sq_table_n[sq_free_idx].age           = age_counter;
                age_counter_n                         = age_counter + 1'b1;
            end
        end

        if (valid_load_rsp) begin
            lq_table_n[rsp_lq_idx] = '0;
        end
        if (forward_fire) begin
            lq_table_n[load_candidate_idx] = '0;
        end else if (request_fire && load_req_candidate &&
                     !(valid_load_rsp && (rsp_lq_idx == load_candidate_idx))) begin
            lq_table_n[load_candidate_idx].issued = 1'b1;
        end
        // Bug L3 fix: always pop the SQ entry when dcache accepts the BUS_STORE,
        // even if a delayed load miss returns on dcache_rsp_pkt in the same cycle.
        if (store_issue_fire) begin
            sq_table_n[store_candidate_idx] = '0;
        end

        // dcache_req_ready rises only when dcache returns to IDLE, which
        // indicates any previously issued store request is no longer in flight.
        if (inflight_store_valid && dcache_req_ready && !store_issue_fire) begin
            inflight_store_valid_n = 1'b0;
        end

        if (store_issue_fire) begin
            inflight_store_valid_n    = 1'b1;
            inflight_store_age_n      = sq_table[store_candidate_idx].age;
            inflight_store_addr_n     = sq_table[store_candidate_idx].addr;
            inflight_store_data_n     = sq_table[store_candidate_idx].store_data;
            inflight_store_mem_size_n = sq_table[store_candidate_idx].mem_size;
        end
    end

    always_ff @(posedge clock) begin
        integer reset_lq_scan;
        integer reset_sq_scan;

        if (reset) begin
            age_counter <= '0;
            inflight_store_valid    <= 1'b0;
            inflight_store_age      <= '0;
            inflight_store_addr     <= '0;
            inflight_store_data     <= '0;
            inflight_store_mem_size <= WORD;
            for (reset_lq_scan = 0; reset_lq_scan < `LQ_SZ; reset_lq_scan = reset_lq_scan + 1) begin
                lq_table[reset_lq_scan] <= '0;
            end
            for (reset_sq_scan = 0; reset_sq_scan < `SQ_SZ; reset_sq_scan = reset_sq_scan + 1) begin
                sq_table[reset_sq_scan] <= '0;
            end
        end else if (flush) begin
            age_counter <= age_counter_n;
            inflight_store_valid    <= inflight_store_valid_n;
            inflight_store_age      <= inflight_store_age_n;
            inflight_store_addr     <= inflight_store_addr_n;
            inflight_store_data     <= inflight_store_data_n;
            inflight_store_mem_size <= inflight_store_mem_size_n;
            for (reset_lq_scan = 0; reset_lq_scan < `LQ_SZ; reset_lq_scan = reset_lq_scan + 1) begin
                lq_table[reset_lq_scan] <= '0;
            end
            for (flush_scan = 0; flush_scan < `SQ_SZ; flush_scan = flush_scan + 1) begin
                if (sq_table_n[flush_scan].valid &&
                    sq_table_n[flush_scan].store_retired &&
                    !sq_table_n[flush_scan].issued) begin
                    sq_table[flush_scan] <= sq_table_n[flush_scan];
                end else begin
                    sq_table[flush_scan] <= '0;
                end
            end
        end else begin
            age_counter <= age_counter_n;
            inflight_store_valid    <= inflight_store_valid_n;
            inflight_store_age      <= inflight_store_age_n;
            inflight_store_addr     <= inflight_store_addr_n;
            inflight_store_data     <= inflight_store_data_n;
            inflight_store_mem_size <= inflight_store_mem_size_n;
            for (reset_lq_scan = 0; reset_lq_scan < `LQ_SZ; reset_lq_scan = reset_lq_scan + 1) begin
                lq_table[reset_lq_scan] <= lq_table_n[reset_lq_scan];
            end
            for (reset_sq_scan = 0; reset_sq_scan < `SQ_SZ; reset_sq_scan = reset_sq_scan + 1) begin
                sq_table[reset_sq_scan] <= sq_table_n[reset_sq_scan];
            end
        end
    end

endmodule
