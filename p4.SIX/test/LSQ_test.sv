`include "verilog/sys_defs.svh"

module LSQ_test;
    localparam int LSQ_IDX_W = $clog2(`LSQ_SZ);
    localparam int ROB_IDX_W = $clog2(`ROB_SZ);

    logic                       clock;
    logic                       reset;
    logic                       flush;

    logic                       lsq_dispatch_en;
    LSQ_DISPATCH_PACKET         dispatch_pkt;
    logic                       lq_full;
    logic                       sq_full;
    logic [LSQ_IDX_W-1:0]       dispatch_lq_idx;
    logic [LSQ_IDX_W-1:0]       dispatch_sq_idx;

    EX_LSQ_PACKET               ex_lsq_pkt;

    logic                       dcache_req_ready;
    logic                       dcache_req_valid;
    DCACHE_REQ_PACKET           dcache_req_pkt;
    DCACHE_RSP_PACKET           dcache_rsp_pkt;

    logic                       load_complete_valid;
    logic [ROB_IDX_W-1:0]       load_complete_tag;
    logic [`XLEN-1:0]           load_complete_value;

    logic                       store_retire_en;
    logic [ROB_IDX_W-1:0]       store_retire_rob_tag;

    logic [LSQ_IDX_W-1:0]       store_idx;
    logic [LSQ_IDX_W-1:0]       load_idx;
    logic [LSQ_IDX_W-1:0]       keep_store_idx;
    logic [LSQ_IDX_W-1:0]       drop_store_idx;

    LSQ dut (
        .clock               (clock),
        .reset               (reset),
        .flush               (flush),
        .lsq_dispatch_en     (lsq_dispatch_en),
        .dispatch_pkt        (dispatch_pkt),
        .lq_full             (lq_full),
        .sq_full             (sq_full),
        .dispatch_lq_idx     (dispatch_lq_idx),
        .dispatch_sq_idx     (dispatch_sq_idx),
        .ex_lsq_pkt          (ex_lsq_pkt),
        .dcache_req_ready    (dcache_req_ready),
        .dcache_req_valid    (dcache_req_valid),
        .dcache_req_pkt      (dcache_req_pkt),
        .dcache_rsp_pkt      (dcache_rsp_pkt),
        .load_complete_valid (load_complete_valid),
        .load_complete_tag   (load_complete_tag),
        .load_complete_value (load_complete_value),
        .store_retire_en     (store_retire_en),
        .store_retire_rob_tag(store_retire_rob_tag)
    );

    always #5 clock = ~clock;

    task automatic fail(input string message);
        begin
            $display("@@@ Incorrect: %s", message);
            $finish;
        end
    endtask

    task automatic check_ok(input logic cond, input string message);
        begin
            if (!cond) begin
                fail(message);
            end
        end
    endtask

    task automatic clear_inputs;
        begin
            lsq_dispatch_en      = 1'b0;
            dispatch_pkt         = '0;
            ex_lsq_pkt           = '0;
            dcache_req_ready     = 1'b0;
            dcache_rsp_pkt       = '0;
            store_retire_en      = 1'b0;
            store_retire_rob_tag = '0;
            flush                = 1'b0;
        end
    endtask

    task automatic reset_dut;
        begin
            clear_inputs();
            reset = 1'b1;
            repeat (2) @(negedge clock);
            reset = 1'b0;
            #1;
            check_ok(!lq_full && !sq_full, "LSQ should come out of reset empty");
        end
    endtask

    task automatic dispatch_store_entry(
        input logic [ROB_IDX_W-1:0] rob_tag,
        input MEM_SIZE              mem_size,
        output logic [LSQ_IDX_W-1:0] idx
    );
        begin
            @(negedge clock);
            lsq_dispatch_en         = 1'b1;
            dispatch_pkt            = '0;
            dispatch_pkt.valid      = 1'b1;
            dispatch_pkt.is_store   = 1'b1;
            dispatch_pkt.rob_tag    = rob_tag;
            dispatch_pkt.mem_size   = mem_size;
            #1;
            idx = dispatch_sq_idx;
            @(posedge clock);
            #1;
            lsq_dispatch_en = 1'b0;
            dispatch_pkt    = '0;
        end
    endtask

    task automatic dispatch_load_entry(
        input logic [ROB_IDX_W-1:0] rob_tag,
        input MEM_SIZE              mem_size,
        input logic                 rd_unsigned,
        output logic [LSQ_IDX_W-1:0] idx
    );
        begin
            @(negedge clock);
            lsq_dispatch_en          = 1'b1;
            dispatch_pkt             = '0;
            dispatch_pkt.valid       = 1'b1;
            dispatch_pkt.is_load     = 1'b1;
            dispatch_pkt.rob_tag     = rob_tag;
            dispatch_pkt.mem_size    = mem_size;
            dispatch_pkt.rd_unsigned = rd_unsigned;
            #1;
            idx = dispatch_lq_idx;
            @(posedge clock);
            #1;
            lsq_dispatch_en = 1'b0;
            dispatch_pkt    = '0;
        end
    endtask

    task automatic send_ex_update(
        input logic [LSQ_IDX_W-1:0] idx,
        input logic [ROB_IDX_W-1:0] rob_tag,
        input logic [`XLEN-1:0]     addr,
        input logic [`XLEN-1:0]     store_data
    );
        begin
            @(negedge clock);
            ex_lsq_pkt            = '0;
            ex_lsq_pkt.valid      = 1'b1;
            ex_lsq_pkt.lsq_idx    = idx;
            ex_lsq_pkt.rob_tag    = rob_tag;
            ex_lsq_pkt.addr       = addr;
            ex_lsq_pkt.store_data = store_data;
            @(posedge clock);
            #1;
            ex_lsq_pkt = '0;
        end
    endtask

    task automatic retire_store_once(input logic [ROB_IDX_W-1:0] rob_tag);
        begin
            @(negedge clock);
            store_retire_en      = 1'b1;
            store_retire_rob_tag = rob_tag;
            @(posedge clock);
            #1;
            store_retire_en      = 1'b0;
            store_retire_rob_tag = '0;
        end
    endtask

    task automatic pulse_flush;
        begin
            @(negedge clock);
            flush = 1'b1;
            @(posedge clock);
            #1;
            flush = 1'b0;
        end
    endtask

    initial begin
        clock = 1'b0;
        reset = 1'b0;
        clear_inputs();

        reset_dut();

        // 1. Store must not issue until retire marks it architecturally safe.
        dispatch_store_entry(ROB_IDX_W'(3), WORD, store_idx);
        send_ex_update(store_idx, ROB_IDX_W'(3), 32'h0000_1000, 32'hdead_beef);

        check_ok(!dcache_req_valid, "store issued before retire");

        retire_store_once(ROB_IDX_W'(3));
        check_ok(dcache_req_valid, "retired store should become a dcache candidate");
        check_ok(dcache_req_pkt.command == BUS_STORE, "retired store should issue BUS_STORE");
        check_ok(dcache_req_pkt.addr == 32'h0000_1000, "store issued with wrong address");
        check_ok(dcache_req_pkt.store_data == 32'hdead_beef, "store issued with wrong data");
        check_ok(dcache_req_pkt.rob_tag == ROB_IDX_W'(3), "store issued with wrong ROB tag");
        check_ok(dcache_req_pkt.lsq_idx == store_idx, "store issued with wrong LSQ index");

        reset_dut();

        // 2. A younger load must wait for an older store whose address is still unknown.
        dispatch_store_entry(ROB_IDX_W'(5), WORD, store_idx);
        dispatch_load_entry(ROB_IDX_W'(6), WORD, 1'b0, load_idx);
        send_ex_update(load_idx, ROB_IDX_W'(6), 32'h0000_2000, '0);

        check_ok(!dcache_req_valid, "load bypassed an older store with unresolved address");
        check_ok(!load_complete_valid, "load should not complete while older store address is unresolved");

        // Once the older store resolves to a different word, the load may bypass it.
        send_ex_update(store_idx, ROB_IDX_W'(5), 32'h0000_3000, 32'h1111_1111);
        check_ok(dcache_req_valid, "load should issue once older non-conflicting store resolves");
        check_ok(dcache_req_pkt.command == BUS_LOAD, "bypassing load should issue BUS_LOAD");
        check_ok(dcache_req_pkt.addr == 32'h0000_2000, "load issued with wrong address");
        check_ok(dcache_req_pkt.rob_tag == ROB_IDX_W'(6), "load issued with wrong ROB tag");
        check_ok(dcache_req_pkt.lsq_idx == load_idx, "load issued with wrong LSQ index");

        reset_dut();

        // 3. Store-to-load forwarding should complete the load without touching dcache.
        dispatch_store_entry(ROB_IDX_W'(7), WORD, store_idx);
        dispatch_load_entry(ROB_IDX_W'(8), WORD, 1'b0, load_idx);
        send_ex_update(store_idx, ROB_IDX_W'(7), 32'h0000_4000, 32'h1234_5678);
        send_ex_update(load_idx, ROB_IDX_W'(8), 32'h0000_4000, '0);

        check_ok(load_complete_valid, "load should complete via store-to-load forwarding");
        check_ok(load_complete_tag == ROB_IDX_W'(8), "forwarded load completed with wrong ROB tag");
        check_ok(load_complete_value == 32'h1234_5678, "forwarded load returned wrong value");
        check_ok(!dcache_req_valid, "forwarded load should not generate a dcache request");

        reset_dut();

        // 4. Partial overlap is intentionally conservative and must stall the load.
        dispatch_store_entry(ROB_IDX_W'(9), BYTE, store_idx);
        dispatch_load_entry(ROB_IDX_W'(10), HALF, 1'b1, load_idx);
        send_ex_update(store_idx, ROB_IDX_W'(9), 32'h0000_5001, 32'h0000_00aa);
        send_ex_update(load_idx, ROB_IDX_W'(10), 32'h0000_5000, '0);

        check_ok(!load_complete_valid, "partially overlapping load should not forward");
        check_ok(!dcache_req_valid, "partially overlapping load should stall instead of issuing");

        reset_dut();

        // 5. Normal load miss path: issue to dcache, then consume the returned data.
        dispatch_load_entry(ROB_IDX_W'(11), WORD, 1'b0, load_idx);
        send_ex_update(load_idx, ROB_IDX_W'(11), 32'h0000_6000, '0);

        dcache_req_ready = 1'b1;
        #1;
        check_ok(dcache_req_valid, "ready load should request dcache access");
        check_ok(dcache_req_pkt.command == BUS_LOAD, "load miss path should issue BUS_LOAD");
        check_ok(dcache_req_pkt.addr == 32'h0000_6000, "load miss path used wrong address");
        check_ok(dcache_req_pkt.rob_tag == ROB_IDX_W'(11), "load miss path used wrong ROB tag");
        @(posedge clock);
        #1;
        dcache_req_ready = 1'b0;

        @(negedge clock);
        dcache_rsp_pkt           = '0;
        dcache_rsp_pkt.valid     = 1'b1;
        dcache_rsp_pkt.lsq_idx   = load_idx;
        dcache_rsp_pkt.rob_tag   = ROB_IDX_W'(11);
        dcache_rsp_pkt.load_data = 32'hcafe_babe;
        #1;
        check_ok(load_complete_valid, "load response should complete the issued load");
        check_ok(load_complete_tag == ROB_IDX_W'(11), "dcache response completed wrong ROB tag");
        check_ok(load_complete_value == 32'hcafe_babe, "dcache response returned wrong load data");
        @(posedge clock);
        #1;
        dcache_rsp_pkt = '0;

        reset_dut();

        // 6. Flush should keep retired stores but discard speculative loads/stores.
        dispatch_store_entry(ROB_IDX_W'(12), WORD, keep_store_idx);
        send_ex_update(keep_store_idx, ROB_IDX_W'(12), 32'h0000_7000, 32'hfeed_face);
        retire_store_once(ROB_IDX_W'(12));

        dispatch_load_entry(ROB_IDX_W'(13), WORD, 1'b0, load_idx);
        send_ex_update(load_idx, ROB_IDX_W'(13), 32'h0000_7010, '0);

        dispatch_store_entry(ROB_IDX_W'(14), WORD, drop_store_idx);
        send_ex_update(drop_store_idx, ROB_IDX_W'(14), 32'h0000_7020, 32'h0bad_f00d);

        pulse_flush();
        check_ok(dcache_req_valid, "flush should preserve retired store work");
        check_ok(dcache_req_pkt.command == BUS_STORE, "flush should only leave retired store issueable");
        check_ok(dcache_req_pkt.rob_tag == ROB_IDX_W'(12), "flush kept the wrong store");
        check_ok(dcache_req_pkt.addr == 32'h0000_7000, "flush-preserved store has wrong address");
        check_ok(dcache_req_pkt.store_data == 32'hfeed_face, "flush-preserved store has wrong data");
        check_ok(dcache_req_pkt.lsq_idx == keep_store_idx, "flush-preserved store has wrong LSQ index");

        $display("@@@ Passed");
        $finish;
    end
endmodule
