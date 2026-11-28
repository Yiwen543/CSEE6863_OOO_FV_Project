module fv_ex_mult_top (
    input  wire        clock,
    input  wire        reset,
    input  wire [31:0] opa,
    input  wire [31:0] opb,
    input  wire [4:0]  alu_func,
    input  wire [2:0]  br_func,
    input  wire        mult_start,
    input  wire [4:0]  mult_func
);
    wire env_ok, p_alu_equiv, p_branch_equiv, p_mult_equiv, c_mult_done;

    fv_ex_mult_wrap u_wrap (
        .clock(clock), .reset(reset),
        .opa(opa), .opb(opb), .alu_func(alu_func), .br_func(br_func),
        .mult_start(mult_start), .mult_func(mult_func),
        .env_ok(env_ok),
        .p_alu_equiv(p_alu_equiv),
        .p_branch_equiv(p_branch_equiv),
        .p_mult_equiv(p_mult_equiv),
        .c_mult_done(c_mult_done)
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
            assert(p_alu_equiv);
            assert(p_branch_equiv);
`ifdef CHECK_MULT
            assert(p_mult_equiv);
`endif
            cover(c_mult_done);
        end
    end
`endif
endmodule
