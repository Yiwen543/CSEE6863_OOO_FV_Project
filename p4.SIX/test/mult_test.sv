
`include "verilog/sys_defs.svh"

module testbench;

    logic [31:0] a, b, result;
    logic        clock, start, reset, done, correct;
    ALU_FUNC     func;
    integer i;
    logic [31:0] expected;

    function automatic [31:0] expected_mult_result(
        input ALU_FUNC    f,
        input logic [31:0] lhs,
        input logic [31:0] rhs
    );
        logic signed [31:0] signed_lhs, signed_rhs;
        logic signed [63:0] signed_prod, mixed_prod;
        logic        [63:0] unsigned_prod;
        begin
            signed_lhs    = lhs;
            signed_rhs    = rhs;
            signed_prod   = signed_lhs * signed_rhs;
            mixed_prod    = signed_lhs * $signed({1'b0, rhs});
            unsigned_prod = lhs * rhs;

            case (f)
                ALU_MUL:    expected_mult_result = signed_prod[31:0];
                ALU_MULH:   expected_mult_result = signed_prod[63:32];
                ALU_MULHSU: expected_mult_result = mixed_prod[63:32];
                ALU_MULHU:  expected_mult_result = unsigned_prod[63:32];
                default:    expected_mult_result = 32'hdead_beef;
            endcase
        end
    endfunction

    mult dut(
        .clock(clock),
        .reset(reset),
        .mcand(a),
        .mplier(b),
        .func(func),
        .start(start),
        .result(result),
        .done(done)
    );


    // CLOCK_PERIOD is defined on the commandline by the makefile
    always begin
        #(`CLOCK_PERIOD/2.0);
        clock = ~clock;
    end


    assign expected = expected_mult_result(func, a, b);
    assign correct = ~done || (expected === result);


    always @(posedge clock) begin
        #(`CLOCK_PERIOD*0.2); // a short wait to let signals stabilize
        if (!correct) begin
            $display("@@@ Incorrect at time %4.0f", $time);
            $display("@@@ done:%b func:%0d a:%h b:%h result:%h", done, func, a, b, result);
            $display("@@@ Expected result:%h", expected);
            $finish;
        end
    end


    // Some students have had problems just using "@(posedge done)" because their
    // "done" signals glitch (even though they are the output of a register). This
    // prevents that by making sure "done" is high at the clock edge.
    task wait_until_done;
        forever begin : wait_loop
            @(posedge done);
            @(negedge clock);
            if (done) begin
                disable wait_until_done;
            end
        end
    endtask


    initial begin
        $display("\nBeginning multiply-function testing:");

        reset = 1;
        clock = 0;
        a = 32'd2;
        b = 32'd3;
        func = ALU_MUL;
        start = 1;
        @(negedge clock);
        reset = 0;
        @(negedge clock);
        start = 0;
        wait_until_done();

        func = ALU_MULH;
        start = 1;
        a = 32'hffff_fffe; // -2
        b = 32'd3;
        @(negedge clock);
        start = 0;
        wait_until_done();

        func = ALU_MULHSU;
        start = 1;
        a = 32'hffff_fffd; // -3
        b = 32'd7;
        @(negedge clock);
        start = 0;
        wait_until_done();

        func = ALU_MULHU;
        start = 1;
        a = 32'hffff_ffff;
        b = 32'hffff_ffff;
        @(negedge clock);
        start = 0;
        wait_until_done();

        $display("\nBeginning random testing:");

        for (i = 0; i <= 15; i = i+1) begin
            case (i[1:0])
                2'b00: func = ALU_MUL;
                2'b01: func = ALU_MULH;
                2'b10: func = ALU_MULHSU;
                default: func = ALU_MULHU;
            endcase
            start = 1;
            a = $random;
            b = $random;
            @(negedge clock);
            start = 0;
            wait_until_done();
            $display("Time:%4.0f done:%b func:%0d a:%h b:%h result:%h expected:%h",
                     $time, done, func, a, b, result, expected);
        end

        $display("@@@ Passed\n");
        $finish;
    end

endmodule
