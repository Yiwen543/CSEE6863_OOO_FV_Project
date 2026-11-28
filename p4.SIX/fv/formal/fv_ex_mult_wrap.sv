`include "verilog/sys_defs.svh"
`include "verilog/ISA.svh"

module fv_ex_mult_wrap (
    input  logic        clock,
    input  logic        reset,
    input  logic [31:0] opa,
    input  logic [31:0] opb,
    input  ALU_FUNC     alu_func,
    input  logic [2:0]  br_func,
    input  logic        mult_start,
    input  ALU_FUNC     mult_func,

    output logic        env_ok,
    output logic        p_alu_equiv,
    output logic        p_branch_equiv,
    output logic        p_mult_equiv,
    output logic        c_mult_done
);
    logic [31:0] alu_res;
    logic        br_take;
    logic [31:0] mult_res;
    logic        mult_done;

    ex_alu u_alu (.opa(opa), .opb(opb), .func(alu_func), .result(alu_res));
    ex_conditional_branch u_br (.func(br_func), .rs1(opa), .rs2(opb), .take(br_take));
    mult u_mult (.clock(clock), .reset(reset), .mcand(opa), .mplier(opb), .func(mult_func), .start(mult_start), .result(mult_res), .done(mult_done));

    // Golden ALU
    logic [31:0] g_alu;
    always_comb begin
        case (alu_func)
            ALU_ADD:  g_alu = opa + opb;
            ALU_SUB:  g_alu = opa - opb;
            ALU_AND:  g_alu = opa & opb;
            ALU_OR:   g_alu = opa | opb;
            ALU_XOR:  g_alu = opa ^ opb;
            ALU_SLT:  g_alu = ($signed(opa) < $signed(opb)) ? 32'd1 : 32'd0;
            ALU_SLTU: g_alu = (opa < opb) ? 32'd1 : 32'd0;
            ALU_SRL:  g_alu = opa >> opb[4:0];
            ALU_SLL:  g_alu = opa << opb[4:0];
            ALU_SRA:  g_alu = $signed(opa) >>> opb[4:0];
            default:  g_alu = 32'hfacebeec;
        endcase
    end

    // Golden Branch
    logic g_br;
    always_comb begin
        case (br_func)
            3'b000: g_br = (opa == opb);
            3'b001: g_br = (opa != opb);
            3'b100: g_br = ($signed(opa) < $signed(opb));
            3'b101: g_br = ($signed(opa) >= $signed(opb));
            3'b110: g_br = (opa < opb);
            3'b111: g_br = (opa >= opb);
            default: g_br = 1'b0;
        endcase
    end

    // Golden 4-stage pipelined multiplier reference
    // RV32M semantics: MUL (low 32), MULH (s*s high 32), MULHSU (s*u high 32), MULHU (u*u high 32)
    logic [3:0]  g_vld;
    logic [31:0] g_res [3:0];

    function automatic logic [31:0] gold_mul(input logic [31:0] a, input logic [31:0] b, input ALU_FUNC f);
        logic signed [63:0] sa, sb, p_ss, p_su;
        logic [63:0]        ua, ub, p_uu;
        begin
            sa = {{32{a[31]}}, a};
            sb = {{32{b[31]}}, b};
            ua = {32'b0, a};
            ub = {32'b0, b};
            p_ss = sa * sb;
            p_su = sa * $signed(ub);
            p_uu = ua * ub;
            case (f)
                ALU_MUL:    gold_mul = p_ss[31:0];
                ALU_MULH:   gold_mul = p_ss[63:32];
                ALU_MULHSU: gold_mul = p_su[63:32];
                ALU_MULHU:  gold_mul = p_uu[63:32];
                default:    gold_mul = p_uu[31:0];
            endcase
        end
    endfunction

    wire [31:0] g_mul_in = gold_mul(opa, opb, mult_func);

    always_ff @(posedge clock) begin
        if (reset) begin
            g_vld <= 4'b0;
            for (int i = 0; i < 4; i++) g_res[i] <= 32'd0;
        end else begin
            g_vld <= {g_vld[2:0], mult_start};
            g_res[0] <= g_mul_in;
            g_res[1] <= g_res[0];
            g_res[2] <= g_res[1];
            g_res[3] <= g_res[2];
        end
    end

    assign env_ok = (mult_func == ALU_MUL) || (mult_func == ALU_MULH) ||
                    (mult_func == ALU_MULHSU) || (mult_func == ALU_MULHU);

    assign p_alu_equiv    = (alu_res == g_alu);
    assign p_branch_equiv = (br_take == g_br);
    assign p_mult_equiv   = (mult_done == g_vld[3]) && (!mult_done || (mult_res == g_res[3]));
    assign c_mult_done    = mult_done;
endmodule
