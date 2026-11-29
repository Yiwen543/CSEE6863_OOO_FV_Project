`ifndef VERILATOR
module testbench;
  reg [4095:0] vcdfile;
  reg clock;
`else
module testbench(input clock, output reg genclock);
  initial genclock = 1;
`endif
  reg genclock = 1;
  reg [31:0] cycle = 0;
  reg [4:0] PI_bp_update_ghr;
  wire [0:0] PI_clock = clock;
  reg [31:0] PI_bp_update_pc;
  reg [0:0] PI_valid_0;
  reg [0:0] PI_bp_actual_taken;
  reg [31:0] PI_bp_actual_target;
  reg [0:0] PI_pipeline_flush;
  reg [4:0] PI_ras_update_tos;
  reg [31:0] PI_inst_1;
  reg [0:0] PI_reset;
  reg [0:0] PI_bp_update_pred_taken;
  reg [0:0] PI_bp_update_en;
  reg [31:0] PI_inst_0;
  reg [31:0] PI_fetch_pc_0;
  reg [0:0] PI_valid_1;
  fv_frontend_top UUT (
    .bp_update_ghr(PI_bp_update_ghr),
    .clock(PI_clock),
    .bp_update_pc(PI_bp_update_pc),
    .valid_0(PI_valid_0),
    .bp_actual_taken(PI_bp_actual_taken),
    .bp_actual_target(PI_bp_actual_target),
    .pipeline_flush(PI_pipeline_flush),
    .ras_update_tos(PI_ras_update_tos),
    .inst_1(PI_inst_1),
    .reset(PI_reset),
    .bp_update_pred_taken(PI_bp_update_pred_taken),
    .bp_update_en(PI_bp_update_en),
    .inst_0(PI_inst_0),
    .fetch_pc_0(PI_fetch_pc_0),
    .valid_1(PI_valid_1)
  );
`ifndef VERILATOR
  initial begin
    if ($value$plusargs("vcd=%s", vcdfile)) begin
      $dumpfile(vcdfile);
      $dumpvars(0, testbench);
    end
    #5 clock = 0;
    while (genclock) begin
      #5 clock = 0;
      #5 clock = 1;
    end
  end
`endif
  initial begin
`ifndef VERILATOR
    #1;
`endif
    // UUT.$auto$async2sync.\cc:107:execute$20910  = 1'b0;
    // UUT.$auto$async2sync.\cc:116:execute$20908  = 1'b1;
    // UUT.$auto$async2sync.\cc:116:execute$20914  = 1'b1;
    UUT.f_init = 1'b1;
    UUT.u_wrap.past_valid = 1'b0;
    UUT.u_wrap.prev_call_ret_pc = 32'b00010000000000000000000000000000;
    UUT.u_wrap.prev_was_pure_call = 1'b0;
    UUT.u_wrap.u_bp.\bht[0]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[10]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[11]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[12]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[13]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[14]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[15]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[16]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[17]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[18]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[19]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[1]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[20]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[21]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[22]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[23]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[24]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[25]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[26]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[27]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[28]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[29]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[2]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[30]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[31]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[3]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[4]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[5]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[6]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[7]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[8]  = 2'b00;
    UUT.u_wrap.u_bp.\bht[9]  = 2'b00;
    UUT.u_wrap.u_bp.\btb_tag[0]  = 25'b0000000000000000100000000;
    UUT.u_wrap.u_bp.\btb_tag[10]  = 25'b0000000000000000000000010;
    UUT.u_wrap.u_bp.\btb_tag[11]  = 25'b0000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[12]  = 25'b0000000000000000000000010;
    UUT.u_wrap.u_bp.\btb_tag[13]  = 25'b0000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[14]  = 25'b0000000000000000000000001;
    UUT.u_wrap.u_bp.\btb_tag[15]  = 25'b0000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[16]  = 25'b0000000000000000000000001;
    UUT.u_wrap.u_bp.\btb_tag[17]  = 25'b0000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[18]  = 25'b0000000000000000000000100;
    UUT.u_wrap.u_bp.\btb_tag[19]  = 25'b0000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[1]  = 25'b0000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[20]  = 25'b0000000000000000000000001;
    UUT.u_wrap.u_bp.\btb_tag[21]  = 25'b0000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[22]  = 25'b1000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[23]  = 25'b0000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[24]  = 25'b0000000000000000000000001;
    UUT.u_wrap.u_bp.\btb_tag[25]  = 25'b0000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[26]  = 25'b0000000000000000000000010;
    UUT.u_wrap.u_bp.\btb_tag[27]  = 25'b0000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[28]  = 25'b0000000000000000000000010;
    UUT.u_wrap.u_bp.\btb_tag[29]  = 25'b0000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[2]  = 25'b0000100000000010000000000;
    UUT.u_wrap.u_bp.\btb_tag[30]  = 25'b0000000000000000000000001;
    UUT.u_wrap.u_bp.\btb_tag[31]  = 25'b0000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[3]  = 25'b0000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[4]  = 25'b0100000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[5]  = 25'b0000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[6]  = 25'b0000000000000000000001000;
    UUT.u_wrap.u_bp.\btb_tag[7]  = 25'b0000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_tag[8]  = 25'b0000000000100000000000000;
    UUT.u_wrap.u_bp.\btb_tag[9]  = 25'b0000000000000000000000000;
    UUT.u_wrap.u_bp.\btb_valid[0]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[10]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[11]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[12]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[13]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[14]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[15]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[16]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[17]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[18]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[19]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[1]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[20]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[21]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[22]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[23]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[24]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[25]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[26]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[27]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[28]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[29]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[2]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[30]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[31]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[3]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[4]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[5]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[6]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[7]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[8]  = 1'b0;
    UUT.u_wrap.u_bp.\btb_valid[9]  = 1'b0;
    UUT.u_wrap.u_bp.ghr = 5'b00000;
    UUT.u_wrap.u_ras.\stack[0]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.u_ras.\stack[10]  = 32'b00000000000000000000000000000001;
    UUT.u_wrap.u_ras.\stack[11]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.u_ras.\stack[12]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.u_ras.\stack[13]  = 32'b00000000000000000000000000000001;
    UUT.u_wrap.u_ras.\stack[14]  = 32'b00000000000000000000000000000010;
    UUT.u_wrap.u_ras.\stack[15]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.u_ras.\stack[1]  = 32'b00000000000000000010000000000000;
    UUT.u_wrap.u_ras.\stack[2]  = 32'b00010000000000000000010000000000;
    UUT.u_wrap.u_ras.\stack[3]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.u_ras.\stack[4]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.u_ras.\stack[5]  = 32'b00000000000000000000000000000001;
    UUT.u_wrap.u_ras.\stack[6]  = 32'b00000000000000000000000000000001;
    UUT.u_wrap.u_ras.\stack[7]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.u_ras.\stack[8]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.u_ras.\stack[9]  = 32'b00000000000000000000000000000100;
    UUT.u_wrap.u_ras.tos = 5'b11110;

    // state 0
    PI_bp_update_ghr = 5'b01111;
    PI_bp_update_pc = 32'b00000000000000000000000000000000;
    PI_valid_0 = 1'b0;
    PI_bp_actual_taken = 1'b1;
    PI_bp_actual_target = 32'b00000000000000000000000000000000;
    PI_pipeline_flush = 1'b0;
    PI_ras_update_tos = 5'b00000;
    PI_inst_1 = 32'b00000000000000001000000011100111;
    PI_reset = 1'b1;
    PI_bp_update_pred_taken = 1'b0;
    PI_bp_update_en = 1'b0;
    PI_inst_0 = 32'b00000000000000000000000010000000;
    PI_fetch_pc_0 = 32'b00000000000000000000000000001000;
    PI_valid_1 = 1'b0;
  end
  always @(posedge clock) begin
    // state 1
    if (cycle == 0) begin
      PI_bp_update_ghr <= 5'b01111;
      PI_bp_update_pc <= 32'b00000000000000000000000000000000;
      PI_valid_0 <= 1'b1;
      PI_bp_actual_taken <= 1'b1;
      PI_bp_actual_target <= 32'b00000000000000000000000000000000;
      PI_pipeline_flush <= 1'b0;
      PI_ras_update_tos <= 5'b00000;
      PI_inst_1 <= 32'b00000000000000001000000011100111;
      PI_reset <= 1'b0;
      PI_bp_update_pred_taken <= 1'b0;
      PI_bp_update_en <= 1'b1;
      PI_inst_0 <= 32'b00000000000010001000000011101111;
      PI_fetch_pc_0 <= 32'b11111111111111111111111111111100;
      PI_valid_1 <= 1'b0;
    end

    // state 2
    if (cycle == 1) begin
      PI_bp_update_ghr <= 5'b00000;
      PI_bp_update_pc <= 32'b00000000000000000000000100000000;
      PI_valid_0 <= 1'b1;
      PI_bp_actual_taken <= 1'b1;
      PI_bp_actual_target <= 32'b00000000000000000000000000000000;
      PI_pipeline_flush <= 1'b1;
      PI_ras_update_tos <= 5'b00100;
      PI_inst_1 <= 32'b00000000000000000000000001100111;
      PI_reset <= 1'b0;
      PI_bp_update_pred_taken <= 1'b1;
      PI_bp_update_en <= 1'b1;
      PI_inst_0 <= 32'b00000000000000001000000001100111;
      PI_fetch_pc_0 <= 32'b00000000000000000000000001000000;
      PI_valid_1 <= 1'b0;
    end

    // state 3
    if (cycle == 2) begin
      PI_bp_update_ghr <= 5'b01111;
      PI_bp_update_pc <= 32'b00000000000000000000000000000000;
      PI_valid_0 <= 1'b0;
      PI_bp_actual_taken <= 1'b1;
      PI_bp_actual_target <= 32'b00000000000000000000000000000000;
      PI_pipeline_flush <= 1'b0;
      PI_ras_update_tos <= 5'b00000;
      PI_inst_1 <= 32'b00000000000000001000000011100111;
      PI_reset <= 1'b0;
      PI_bp_update_pred_taken <= 1'b0;
      PI_bp_update_en <= 1'b0;
      PI_inst_0 <= 32'b00000000000000000000000010000000;
      PI_fetch_pc_0 <= 32'b00000000000000000000000000000000;
      PI_valid_1 <= 1'b0;
    end

    genclock <= cycle < 3;
    cycle <= cycle + 1;
  end
endmodule
