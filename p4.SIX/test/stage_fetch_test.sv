`include "verilog/sys_defs.svh"

module stage_fetch_test;
    logic               clock, reset;
    FETCH_CTRL_PACKET   fetch_ctrl;
    FETCH_MEM_IN_PACKET fetch_mem_in;
    FETCH_MEM_OUT_PACKET fetch_mem_out;
    FETCH_PACKET         fetch_pkt;
    logic               fetch_mem_grant;

    logic [63:0] line0, line1;

    `ifndef SYNTH
    stage_fetch dut (
    `else
    stage_fetch dut (
    `endif
        .clock        (clock),
        .reset        (reset),
        .fetch_ctrl   (fetch_ctrl),
        .fetch_mem_in (fetch_mem_in),
        .fetch_mem_grant(fetch_mem_grant),
        .fetch_mem_out(fetch_mem_out),
        .fetch_pkt    (fetch_pkt)
    );

    always #5 clock = ~clock;

    task automatic clear_mem_inputs;
        begin
            fetch_mem_in = '0;
        end
    endtask

    task automatic drive_refill(
        input logic [`XLEN-1:0] expected_addr,
        input logic [3:0]       mem_tag,
        input logic [63:0]      line_data
    );
        begin
            repeat (6) begin
                @(negedge clock);
                if (fetch_mem_out.command == BUS_LOAD && fetch_mem_out.addr == expected_addr) begin
                    fetch_mem_in.response = mem_tag;
                    @(negedge clock);
                    fetch_mem_in.response = '0;
                    fetch_mem_in.tag      = mem_tag;
                    fetch_mem_in.data     = line_data;
                    @(negedge clock);
                    clear_mem_inputs();
                    disable drive_refill;
                end
            end

            $display("@@@ Incorrect: fetch never requested refill for address %h", expected_addr);
            $finish;
        end
    endtask

    task automatic wait_for_fetch_valid(
        input logic [`XLEN-1:0] expected_pc,
        input logic [31:0]      expected_inst
    );
        begin
            repeat (40) begin
                @(negedge clock);
                if (fetch_pkt.valid) begin
                    if (fetch_pkt.PC != expected_pc || fetch_pkt.inst.inst != expected_inst) begin
                        $display("@@@ Incorrect: fetch valid for unexpected PC/inst. PC=%h inst=%h",
                                 fetch_pkt.PC, fetch_pkt.inst.inst);
                        $finish;
                    end
                    disable wait_for_fetch_valid;
                end
            end

            $display("@@@ Incorrect: timed out waiting for fetch valid at PC %h", expected_pc);
            $finish;
        end
    endtask

    initial begin
        clock = 1'b0;
        reset = 1'b1;
        fetch_ctrl = '0;
        fetch_ctrl.fetch_en = 1'b1;
        fetch_mem_grant = 1'b1;
        clear_mem_inputs();

        line0 = 64'h2222_2222_1111_1111;
        line1 = 64'h4444_4444_3333_3333;

        @(negedge clock);
        reset = 1'b0;

        // First access should miss on address 0 and eventually refill line 0.
        fork
            drive_refill(32'h0000_0000, 4'd3, line0);
            wait_for_fetch_valid(32'h0, 32'h1111_1111);
        join

        // The next fetch should hit in the same cache line and return the upper half.
        @(posedge clock);
        wait_for_fetch_valid(32'h4, 32'h2222_2222);

        // Redirect to a new line and make sure fetch squashes current output until refill.
        fetch_ctrl.redirect_valid  = 1'b1;
        fetch_ctrl.redirect_target = 32'h10;
        @(negedge clock);
        fetch_ctrl.redirect_valid  = 1'b0;

        if (fetch_pkt.valid) begin
            $display("@@@ Incorrect: fetch should squash output on redirect");
            $finish;
        end

        fork
            drive_refill(32'h0000_0010, 4'd5, line1);
            wait_for_fetch_valid(32'h10, 32'h3333_3333);
        join

        $display("@@@ Passed");
        $finish;
    end

endmodule
