
// This is one stage of the pipelined multiplier datapath.
// The arithmetic done in each stage is still an unsigned partial-product add;
// the signed/unsigned multiply flavor metadata is simply carried alongside it.

`include "verilog/sys_defs.svh"

module mult_stage (
    input clock, reset, start,
    input [63:0] prev_sum, mplier, mcand,
    input        negate_in,
    input        use_high_in,

    output logic [63:0] product_sum, next_mplier, next_mcand,
    output logic        negate_out,
    output logic        use_high_out,
    output logic done
);

    parameter SHIFT = 64/`MULT_STAGES;

    logic [63:0] partial_product, shifted_mplier, shifted_mcand;

    assign partial_product = mplier[SHIFT-1:0] * mcand;

    assign shifted_mplier = {SHIFT'('b0), mplier[63:SHIFT]};
    assign shifted_mcand = {mcand[63-SHIFT:0], SHIFT'('b0)};

    always_ff @(posedge clock) begin
        if (reset) begin
            product_sum   <= '0;
            next_mplier   <= '0;
            next_mcand    <= '0;
            done         <= 1'b0;
            negate_out   <= 1'b0;
            use_high_out <= 1'b0;
        end else begin
            product_sum   <= prev_sum + partial_product;
            next_mplier   <= shifted_mplier;
            next_mcand    <= shifted_mcand;
            negate_out    <= negate_in;
            use_high_out  <= use_high_in;
            done          <= start;
        end
    end

endmodule
