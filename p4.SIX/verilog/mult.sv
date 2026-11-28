// This is a pipelined multiplier for the RV32 M-extension multiply ops.
// It accepts 32-bit operands plus ALU_FUNC and returns the final 32-bit value
// for MUL / MULH / MULHSU / MULHU after the pipeline finishes.

`include "verilog/sys_defs.svh"

module mult (
    input clock, reset,
    input [31:0] mcand, mplier,
    input ALU_FUNC func,
    input start,

    output logic [31:0] result,
    output done
);

    logic [`MULT_STAGES-2:0] internal_dones;
    logic [`MULT_STAGES-2:0] internal_negates, internal_use_highs;
    logic [(64*(`MULT_STAGES-1))-1:0] internal_product_sums, internal_mcands, internal_mpliers;
    logic [63:0] mcand_out, mplier_out; // unused, just for wiring
    logic        negate_out, use_high_out;

    logic        sign_a, sign_b;
    logic        negate_in, use_high_in;
    logic [31:0] abs_mcand, abs_mplier;
    logic [63:0] abs_mcand_64, abs_mplier_64;
    logic [63:0] corrected_product, raw_product;

    always_comb begin
        sign_a      = 1'b0;
        sign_b      = 1'b0;
        use_high_in = 1'b0;

        case (func)
            ALU_MUL: begin
                sign_a = 1'b1;
                sign_b = 1'b1;
            end
            ALU_MULH: begin
                sign_a      = 1'b1;
                sign_b      = 1'b1;
                use_high_in = 1'b1;
            end
            ALU_MULHSU: begin
                sign_a      = 1'b1;
                use_high_in = 1'b1;
            end
            ALU_MULHU: begin
                use_high_in = 1'b1;
            end
            default: begin
                sign_a      = 1'b0;
                sign_b      = 1'b0;
                use_high_in = 1'b0;
            end
        endcase

        abs_mcand = (sign_a && mcand[31]) ? (~mcand + 32'd1) : mcand;
        abs_mplier = (sign_b && mplier[31]) ? (~mplier + 32'd1) : mplier;
        negate_in = (sign_a && mcand[31]) ^ (sign_b && mplier[31]);
    end

    assign abs_mcand_64 = {32'b0, abs_mcand};
    assign abs_mplier_64 = {32'b0, abs_mplier};

    // instantiate an array of mult_stage modules
    // this uses concatenation syntax for internal wiring, see lab 2 slides
    mult_stage mstage [`MULT_STAGES-1:0] (
        .clock (clock),
        .reset (reset),
        .start       ({internal_dones,        start}), // forward prev done as next start
        .prev_sum    ({internal_product_sums, 64'h0}), // start the sum at 0
        .mplier      ({internal_mpliers,      abs_mplier_64}),
        .mcand       ({internal_mcands,       abs_mcand_64}),
        .negate_in   ({internal_negates,      negate_in}),
        .use_high_in ({internal_use_highs,    use_high_in}),
        .product_sum ({raw_product,           internal_product_sums}),
        .next_mplier ({mplier_out, internal_mpliers}),
        .next_mcand  ({mcand_out,  internal_mcands}),
        .negate_out  ({negate_out, internal_negates}),
        .use_high_out({use_high_out, internal_use_highs}),
        .done        ({done,       internal_dones}) // done when the final stage is done
    );

    assign corrected_product = negate_out ? (~raw_product + 64'd1) : raw_product;

    always_comb begin
        result = corrected_product[31:0];
        if (use_high_out) begin
            result = corrected_product[63:32];
        end
    end

endmodule
