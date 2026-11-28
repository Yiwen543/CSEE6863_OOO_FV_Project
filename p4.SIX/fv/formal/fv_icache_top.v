module fv_icache_top (
    input  wire        clock,
    input  wire        reset,
    input  wire [3:0]  Imem2proc_response,
    input  wire [63:0] Imem2proc_data,
    input  wire [3:0]  Imem2proc_tag,
    input  wire [31:0] proc2Icache_addr,
    input  wire        mem_grant
);
    wire env_ok, p_no_drop_launch_rsp, p_launch_addr_matches_req, c_launch_accept_and_hit;

    fv_icache_wrap u_wrap (
        .clock(clock), .reset(reset),
        .Imem2proc_response(Imem2proc_response),
        .Imem2proc_data(Imem2proc_data),
        .Imem2proc_tag(Imem2proc_tag),
        .proc2Icache_addr(proc2Icache_addr),
        .mem_grant(mem_grant),
        .env_ok(env_ok),
        .p_no_drop_launch_rsp(p_no_drop_launch_rsp),
        .p_launch_addr_matches_req(p_launch_addr_matches_req),
        .c_launch_accept_and_hit(c_launch_accept_and_hit)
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
            assert(p_no_drop_launch_rsp);
            assert(p_launch_addr_matches_req);
            cover(c_launch_accept_and_hit);
        end
    end
`endif
endmodule
