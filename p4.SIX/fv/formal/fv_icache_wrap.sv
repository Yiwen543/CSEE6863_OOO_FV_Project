`include "verilog/sys_defs.svh"

// Formal wrapper for icache.sv (Bug I1: non-zero Imem2proc_response on launch_demand
// must NOT be discarded, and proc2Imem_addr must match current miss address, not stale tag).
module fv_icache_wrap (
    input  logic        clock,
    input  logic        reset,
    input  logic [3:0]  Imem2proc_response,
    input  logic [63:0] Imem2proc_data,
    input  logic [3:0]  Imem2proc_tag,
    input  logic [31:0] proc2Icache_addr,
    input  logic        mem_grant,

    output logic        env_ok,
    output logic        p_no_drop_launch_rsp,
    output logic        p_launch_addr_matches_req,
    output logic        c_launch_accept_and_hit
);
    logic [1:0]  proc2Imem_command;
    logic [31:0] proc2Imem_addr;
    logic [63:0] Icache_data_out;
    logic        Icache_valid_out;

    icache dut (
        .clock             (clock),
        .reset             (reset),
        .Imem2proc_response(Imem2proc_response),
        .Imem2proc_data    (Imem2proc_data),
        .Imem2proc_tag     (Imem2proc_tag),
        .proc2Icache_addr  (proc2Icache_addr),
        .mem_grant         (mem_grant),
        .proc2Imem_command (proc2Imem_command),
        .proc2Imem_addr    (proc2Imem_addr),
        .Icache_data_out   (Icache_data_out),
        .Icache_valid_out  (Icache_valid_out)
    );

    // Legal bus & 64KB address-space assumptions:
    // - proc2Icache_addr lies within 64KB memory space (bits [31:16] == 0)
    // - Imem2proc_response is non-zero only when a BUS_LOAD was driven & granted
    // - Imem2proc_tag != Imem2proc_response on the exact same cycle (mem latency >= 1)
    wire bus_load_issued = (proc2Imem_command == BUS_LOAD) && mem_grant;
    assign env_ok = (proc2Icache_addr[31:16] == 16'b0) &&
                    ((Imem2proc_response == 4'd0) || bus_load_issued) &&
                    ((Imem2proc_response == 4'd0) || (Imem2proc_tag != Imem2proc_response));

    // Track whether a BUS_LOAD was accepted (response != 0) on the previous cycle
    logic       prev_accepted;
    logic [3:0] prev_tag;
    logic [31:0] prev_line_addr;
    logic       accepted_and_returned;

    always_ff @(posedge clock) begin
        if (reset) begin
            prev_accepted         <= 1'b0;
            prev_tag              <= 4'd0;
            prev_line_addr        <= 32'd0;
            accepted_and_returned <= 1'b0;
        end else begin
            if (bus_load_issued && (Imem2proc_response != 4'd0)) begin
                prev_accepted  <= 1'b1;
                prev_tag       <= Imem2proc_response;
                prev_line_addr <= proc2Imem_addr;
            end else if (prev_accepted && ((Imem2proc_tag == prev_tag) ||
                                           (proc2Icache_addr[15:3] != prev_line_addr[15:3]))) begin
                prev_accepted         <= 1'b0;
                if (Imem2proc_tag == prev_tag)
                    accepted_and_returned <= 1'b1;
            end
        end
    end

    // Property I1-a: If a BUS_LOAD was just accepted on cycle T (and not flushed/returned yet),
    // icache MUST NOT immediately re-issue another BUS_LOAD for the SAME line on cycle T+1!
    // (Baseline icache dropped Imem2proc_response on launch_demand and immediately re-issued!)
    assign p_no_drop_launch_rsp =
        !(prev_accepted && (proc2Icache_addr[31:3] == prev_line_addr[31:3]) &&
          (proc2Imem_command == BUS_LOAD));

    // Property I1-b: Any demand BUS_LOAD emitted when cache misses must target the aligned request line
    assign p_launch_addr_matches_req =
        !((proc2Imem_command == BUS_LOAD) && !Icache_valid_out && !prev_accepted) ||
        (proc2Imem_addr == {proc2Icache_addr[31:3], 3'b0});

    assign c_launch_accept_and_hit = accepted_and_returned && Icache_valid_out;
endmodule
