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
  reg [0:0] PI_bp_actual_taken;
  reg [3:0] PI_mem_tag;
  reg [31:0] PI_bp_update_pc;
  reg [0:0] PI_fetch_en;
  reg [63:0] PI_mem_data;
  reg [3:0] PI_mem_response;
  reg [4:0] PI_ras_update_tos;
  reg [0:0] PI_bp_update_en;
  reg [31:0] PI_redirect_target;
  reg [0:0] PI_reset;
  reg [4:0] PI_bp_update_ghr;
  reg [0:0] PI_fetch_mem_grant;
  reg [0:0] PI_redirect_valid;
  reg [31:0] PI_bp_actual_target;
  wire [0:0] PI_clock = clock;
  reg [0:0] PI_bp_update_pred_taken;
  fv_stage_fetch_top UUT (
    .bp_actual_taken(PI_bp_actual_taken),
    .mem_tag(PI_mem_tag),
    .bp_update_pc(PI_bp_update_pc),
    .fetch_en(PI_fetch_en),
    .mem_data(PI_mem_data),
    .mem_response(PI_mem_response),
    .ras_update_tos(PI_ras_update_tos),
    .bp_update_en(PI_bp_update_en),
    .redirect_target(PI_redirect_target),
    .reset(PI_reset),
    .bp_update_ghr(PI_bp_update_ghr),
    .fetch_mem_grant(PI_fetch_mem_grant),
    .redirect_valid(PI_redirect_valid),
    .bp_actual_target(PI_bp_actual_target),
    .clock(PI_clock),
    .bp_update_pred_taken(PI_bp_update_pred_taken)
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
    // UUT.$auto$async2sync.\cc:107:execute$25933  = 1'b0;
    // UUT.$auto$async2sync.\cc:116:execute$25925  = 1'b1;
    // UUT.$auto$async2sync.\cc:116:execute$25931  = 1'b1;
    // UUT.$auto$async2sync.\cc:116:execute$25937  = 1'b1;
    UUT.f_init = 1'b1;
    UUT.u_wrap.await_redir_fetch = 1'b0;
    UUT.u_wrap.await_redir_pc = 32'b00000000000000000001000000000000;
    UUT.u_wrap.btb_sh_ghr = 5'b11111;
    UUT.u_wrap.btb_sh_pc = 32'b00000000000000000000000000000000;
    UUT.u_wrap.btb_sh_target = 32'b00000000000000000000000000000100;
    UUT.u_wrap.btb_sh_trained = 1'b0;
    UUT.u_wrap.dut.bp.\bht[0]  = 2'b10;
    UUT.u_wrap.dut.bp.\bht[10]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[11]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[12]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[13]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[14]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[15]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[16]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[17]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[18]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[19]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[1]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[20]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[21]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[22]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[23]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[24]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[25]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[26]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[27]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[28]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[29]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[2]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[30]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[31]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[3]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[4]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[5]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[6]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[7]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[8]  = 2'b00;
    UUT.u_wrap.dut.bp.\bht[9]  = 2'b00;
    UUT.u_wrap.dut.bp.\btb[0]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[10]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[11]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[12]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[13]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[14]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[15]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[16]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[17]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[18]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[19]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[1]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[20]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[21]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[22]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[23]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[24]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[25]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[26]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[27]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[28]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[29]  = 32'b00000000000000000000000010000000;
    UUT.u_wrap.dut.bp.\btb[2]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[30]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[31]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[3]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[4]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[5]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[6]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[7]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[8]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb[9]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[0]  = 25'b0000000000000000000000100;
    UUT.u_wrap.dut.bp.\btb_tag[10]  = 25'b0000000000000000000000001;
    UUT.u_wrap.dut.bp.\btb_tag[11]  = 25'b0000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[12]  = 25'b0000000000000000000000010;
    UUT.u_wrap.dut.bp.\btb_tag[13]  = 25'b0000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[14]  = 25'b0000000000000000000000001;
    UUT.u_wrap.dut.bp.\btb_tag[15]  = 25'b0000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[16]  = 25'b0000000000000000000000010;
    UUT.u_wrap.dut.bp.\btb_tag[17]  = 25'b0000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[18]  = 25'b0000000000000000000000001;
    UUT.u_wrap.dut.bp.\btb_tag[19]  = 25'b0000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[1]  = 25'b0000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[20]  = 25'b0000000000000000000000001;
    UUT.u_wrap.dut.bp.\btb_tag[21]  = 25'b0000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[22]  = 25'b0000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[23]  = 25'b0100000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[24]  = 25'b0000000000000000000000011;
    UUT.u_wrap.dut.bp.\btb_tag[25]  = 25'b0000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[26]  = 25'b0000000000000000000000001;
    UUT.u_wrap.dut.bp.\btb_tag[27]  = 25'b0000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[28]  = 25'b0000000000000000000000010;
    UUT.u_wrap.dut.bp.\btb_tag[29]  = 25'b0000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[2]  = 25'b0000000000000000000000001;
    UUT.u_wrap.dut.bp.\btb_tag[30]  = 25'b0000000000000000000000001;
    UUT.u_wrap.dut.bp.\btb_tag[31]  = 25'b0000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[3]  = 25'b0000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[4]  = 25'b0000000000000000000000010;
    UUT.u_wrap.dut.bp.\btb_tag[5]  = 25'b0000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[6]  = 25'b0000000000000000000000001;
    UUT.u_wrap.dut.bp.\btb_tag[7]  = 25'b0000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_tag[8]  = 25'b0000000000000000000000011;
    UUT.u_wrap.dut.bp.\btb_tag[9]  = 25'b0000000000000000000000000;
    UUT.u_wrap.dut.bp.\btb_valid[0]  = 1'b1;
    UUT.u_wrap.dut.bp.\btb_valid[10]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[11]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[12]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[13]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[14]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[15]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[16]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[17]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[18]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[19]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[1]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[20]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[21]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[22]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[23]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[24]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[25]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[26]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[27]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[28]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[29]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[2]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[30]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[31]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[3]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[4]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[5]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[6]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[7]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[8]  = 1'b0;
    UUT.u_wrap.dut.bp.\btb_valid[9]  = 1'b0;
    UUT.u_wrap.dut.bp.ghr = 5'b10000;
    UUT.u_wrap.dut.icache_0.current_mem_tag = 4'b0000;
    UUT.u_wrap.dut.icache_0.icache_data = 2336'b00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000;
    UUT.u_wrap.dut.icache_0.last_index = 5'b00001;
    UUT.u_wrap.dut.icache_0.last_tag = 8'b00000000;
    UUT.u_wrap.dut.icache_0.prefetch_addr = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.icache_0.prefetch_pending = 1'b0;
    UUT.u_wrap.dut.icache_0.request_addr = 32'b00000000000000000000000000001000;
    UUT.u_wrap.dut.icache_0.request_index = 5'b00001;
    UUT.u_wrap.dut.icache_0.request_outstanding = 1'b0;
    UUT.u_wrap.dut.icache_0.request_tag = 8'b00000000;
    UUT.u_wrap.dut.pc_reg = 32'b00000000000000001000000000000000;
    UUT.u_wrap.dut.ras_0.\stack[0]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.ras_0.\stack[10]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.ras_0.\stack[11]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.ras_0.\stack[12]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.ras_0.\stack[13]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.ras_0.\stack[14]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.ras_0.\stack[15]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.ras_0.\stack[1]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.ras_0.\stack[2]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.ras_0.\stack[3]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.ras_0.\stack[4]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.ras_0.\stack[5]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.ras_0.\stack[6]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.ras_0.\stack[7]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.ras_0.\stack[8]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.ras_0.\stack[9]  = 32'b00000000000000000000000000000000;
    UUT.u_wrap.dut.ras_0.tos = 5'b10000;
    UUT.u_wrap.past_valid = 1'b0;
    UUT.u_wrap.prev_ghr = 5'b00000;
    UUT.u_wrap.prev_stalled = 1'b0;
    UUT.u_wrap.saw_pred_taken_then_target_mispred = 1'b0;

    // state 0
    PI_bp_actual_taken = 1'b1;
    PI_mem_tag = 4'b0000;
    PI_bp_update_pc = 32'b00000000000000000000000000000000;
    PI_fetch_en = 1'b0;
    PI_mem_data = 64'b0000000000000000000000000000000000000000000000000000000000000001;
    PI_mem_response = 4'b1000;
    PI_ras_update_tos = 5'b10000;
    PI_bp_update_en = 1'b1;
    PI_redirect_target = 32'b00000000000000000000000001000000;
    PI_reset = 1'b1;
    PI_bp_update_ghr = 5'b10000;
    PI_fetch_mem_grant = 1'b1;
    PI_redirect_valid = 1'b0;
    PI_bp_actual_target = 32'b00000000000000000000000000000000;
    PI_bp_update_pred_taken = 1'b1;
  end
  always @(posedge clock) begin
    // state 1
    if (cycle == 0) begin
      PI_bp_actual_taken <= 1'b1;
      PI_mem_tag <= 4'b0000;
      PI_bp_update_pc <= 32'b00000000000000000000000010110100;
      PI_fetch_en <= 1'b0;
      PI_mem_data <= 64'b0000000000000000000000000000000000000000000000000000000000000001;
      PI_mem_response <= 4'b1000;
      PI_ras_update_tos <= 5'b00000;
      PI_bp_update_en <= 1'b1;
      PI_redirect_target <= 32'b00000000000000000000000000001100;
      PI_reset <= 1'b0;
      PI_bp_update_ghr <= 5'b10000;
      PI_fetch_mem_grant <= 1'b1;
      PI_redirect_valid <= 1'b1;
      PI_bp_actual_target <= 32'b00000000000000000000000010000000;
      PI_bp_update_pred_taken <= 1'b1;
    end

    // state 2
    if (cycle == 1) begin
      PI_bp_actual_taken <= 1'b1;
      PI_mem_tag <= 4'b1000;
      PI_bp_update_pc <= 32'b00000000000000000000000000000100;
      PI_fetch_en <= 1'b0;
      PI_mem_data <= 64'b0000000000000000000000000000000000000000000000000000000000000001;
      PI_mem_response <= 4'b0000;
      PI_ras_update_tos <= 5'b00000;
      PI_bp_update_en <= 1'b1;
      PI_redirect_target <= 32'b00000000000000000000000000001000;
      PI_reset <= 1'b0;
      PI_bp_update_ghr <= 5'b11110;
      PI_fetch_mem_grant <= 1'b0;
      PI_redirect_valid <= 1'b1;
      PI_bp_actual_target <= 32'b00000000000000000000000000000100;
      PI_bp_update_pred_taken <= 1'b1;
    end

    // state 3
    if (cycle == 2) begin
      PI_bp_actual_taken <= 1'b0;
      PI_mem_tag <= 4'b0001;
      PI_bp_update_pc <= 32'b00000000000000000000000000000000;
      PI_fetch_en <= 1'b1;
      PI_mem_data <= 64'b0000000000000000000000000000000000000000000000000000000000000000;
      PI_mem_response <= 4'b0000;
      PI_ras_update_tos <= 5'b10000;
      PI_bp_update_en <= 1'b1;
      PI_redirect_target <= 32'b00000000000000000000000100000000;
      PI_reset <= 1'b0;
      PI_bp_update_ghr <= 5'b00000;
      PI_fetch_mem_grant <= 1'b0;
      PI_redirect_valid <= 1'b0;
      PI_bp_actual_target <= 32'b00000000000000000000000000000000;
      PI_bp_update_pred_taken <= 1'b1;
    end

    // state 4
    if (cycle == 3) begin
      PI_bp_actual_taken <= 1'b1;
      PI_mem_tag <= 4'b0001;
      PI_bp_update_pc <= 32'b00000000000000000000000000000000;
      PI_fetch_en <= 1'b0;
      PI_mem_data <= 64'b0000000000000000000000000000000000000000000000000000000000000001;
      PI_mem_response <= 4'b0000;
      PI_ras_update_tos <= 5'b00000;
      PI_bp_update_en <= 1'b1;
      PI_redirect_target <= 32'b00000000000000000000000100000000;
      PI_reset <= 1'b0;
      PI_bp_update_ghr <= 5'b10000;
      PI_fetch_mem_grant <= 1'b0;
      PI_redirect_valid <= 1'b1;
      PI_bp_actual_target <= 32'b00000000000000000000000000000000;
      PI_bp_update_pred_taken <= 1'b1;
    end

    genclock <= cycle < 4;
    cycle <= cycle + 1;
  end
endmodule
