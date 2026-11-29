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
  reg [0:0] PI_disp_s1_rdy_1;
  reg [0:0] PI_disp_s2_rdy_0;
  reg [3:0] PI_cdb0_tag;
  reg [0:0] PI_disp_s2_rdy_1;
  reg [3:0] PI_disp_tag_1;
  reg [3:0] PI_disp_s1_tag_1;
  reg [0:0] PI_disp_en_0;
  reg [0:0] PI_disp_s1_rdy_0;
  reg [0:0] PI_start_watch_slot0;
  reg [0:0] PI_reset;
  reg [0:0] PI_disp_en_1;
  reg [0:0] PI_ex_ready;
  reg [0:0] PI_cdb1_valid;
  reg [3:0] PI_disp_s2_tag_0;
  reg [0:0] PI_cdb0_valid;
  reg [0:0] PI_start_watch_slot1;
  reg [31:0] PI_cdb1_val;
  reg [3:0] PI_disp_s1_tag_0;
  reg [0:0] PI_flush;
  reg [3:0] PI_cdb1_tag;
  reg [3:0] PI_disp_s2_tag_1;
  wire [0:0] PI_clock = clock;
  reg [3:0] PI_disp_tag_0;
  reg [31:0] PI_cdb0_val;
  fv_rs_issue_top UUT (
    .disp_s1_rdy_1(PI_disp_s1_rdy_1),
    .disp_s2_rdy_0(PI_disp_s2_rdy_0),
    .cdb0_tag(PI_cdb0_tag),
    .disp_s2_rdy_1(PI_disp_s2_rdy_1),
    .disp_tag_1(PI_disp_tag_1),
    .disp_s1_tag_1(PI_disp_s1_tag_1),
    .disp_en_0(PI_disp_en_0),
    .disp_s1_rdy_0(PI_disp_s1_rdy_0),
    .start_watch_slot0(PI_start_watch_slot0),
    .reset(PI_reset),
    .disp_en_1(PI_disp_en_1),
    .ex_ready(PI_ex_ready),
    .cdb1_valid(PI_cdb1_valid),
    .disp_s2_tag_0(PI_disp_s2_tag_0),
    .cdb0_valid(PI_cdb0_valid),
    .start_watch_slot1(PI_start_watch_slot1),
    .cdb1_val(PI_cdb1_val),
    .disp_s1_tag_0(PI_disp_s1_tag_0),
    .flush(PI_flush),
    .cdb1_tag(PI_cdb1_tag),
    .disp_s2_tag_1(PI_disp_s2_tag_1),
    .clock(PI_clock),
    .disp_tag_0(PI_disp_tag_0),
    .cdb0_val(PI_cdb0_val)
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
    // UUT.$auto$async2sync.\cc:107:execute$7358  = 1'b0;
    // UUT.$auto$async2sync.\cc:116:execute$7356  = 1'b1;
    // UUT.$auto$async2sync.\cc:116:execute$7362  = 1'b1;
    UUT.f_init = 1'b1;
    UUT.u_wrap.past_valid = 1'b1;
    UUT.u_wrap.u_rs.rs_older = 64'b0000000000010011000101000000000001001001000010000000000000001000;
    UUT.u_wrap.u_rs.rs_table = 1624'b0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001000100000000000000000000000000100101000000100001101110011000000000010011000000000000000100000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000100000000000000000000000000000000000000000000100000000000000000000000000000000000000000000100000000000000000000000000000000001110000000001010000100001000011001100011001000010010100011000000000111000011000000000000101111001000110001100111100001010000000100000000001000000000000100001000000000001010010100011000001010010100000110000000000000000000000000000000001000010011001000001000010000100000100000001110000001010101011010110000000001100001000011011001000000000000100000010010000001000010010101000100001001010010000000000000100011011000000010000000000001000000000100000000000000010000000000001001000000000100000100000000000000001000001010010001010101001000100001000000000000000000000000000000100010001000010000100000101100100100000000000000000000000000000000000000001101000010000010110000101000000000000001000000000111101010000000000010000000000001000010000010100000000000000000000000000000000000000001100010100000000100000000100000010001000000100000000001010100100000000101010001000010000010001000000010000010000001101001000100000001000100000000000100000010000000000010000001000100010000000000000000100010000000000000000000000000001000000000000000000000000000000000000000000000000000000000000000000000000000000100000000000111001110100000000000100000000000000000000000000000101000000000000000000000000100000;
    UUT.u_wrap.wait_ex_ready_cnt = 5'b01000;
    UUT.u_wrap.watch_active = 1'b0;
    UUT.u_wrap.watch_already_issued = 1'b1;

    // state 0
    PI_disp_s1_rdy_1 = 1'b0;
    PI_disp_s2_rdy_0 = 1'b0;
    PI_cdb0_tag = 4'b0000;
    PI_disp_s2_rdy_1 = 1'b0;
    PI_disp_tag_1 = 4'b0000;
    PI_disp_s1_tag_1 = 4'b0000;
    PI_disp_en_0 = 1'b0;
    PI_disp_s1_rdy_0 = 1'b0;
    PI_start_watch_slot0 = 1'b0;
    PI_reset = 1'b1;
    PI_disp_en_1 = 1'b0;
    PI_ex_ready = 1'b0;
    PI_cdb1_valid = 1'b1;
    PI_disp_s2_tag_0 = 4'b0000;
    PI_cdb0_valid = 1'b0;
    PI_start_watch_slot1 = 1'b0;
    PI_cdb1_val = 32'b00000000010000001001000000100001;
    PI_disp_s1_tag_0 = 4'b0000;
    PI_flush = 1'b0;
    PI_cdb1_tag = 4'b0010;
    PI_disp_s2_tag_1 = 4'b0000;
    PI_disp_tag_0 = 4'b0000;
    PI_cdb0_val = 32'b00000000001000000000000100001000;
  end
  always @(posedge clock) begin
    // state 1
    if (cycle == 0) begin
      PI_disp_s1_rdy_1 <= 1'b0;
      PI_disp_s2_rdy_0 <= 1'b1;
      PI_cdb0_tag <= 4'b0100;
      PI_disp_s2_rdy_1 <= 1'b0;
      PI_disp_tag_1 <= 4'b0000;
      PI_disp_s1_tag_1 <= 4'b0100;
      PI_disp_en_0 <= 1'b1;
      PI_disp_s1_rdy_0 <= 1'b1;
      PI_start_watch_slot0 <= 1'b1;
      PI_reset <= 1'b0;
      PI_disp_en_1 <= 1'b0;
      PI_ex_ready <= 1'b0;
      PI_cdb1_valid <= 1'b1;
      PI_disp_s2_tag_0 <= 4'b0110;
      PI_cdb0_valid <= 1'b1;
      PI_start_watch_slot1 <= 1'b0;
      PI_cdb1_val <= 32'b00000000001000000000000100001000;
      PI_disp_s1_tag_0 <= 4'b1000;
      PI_flush <= 1'b0;
      PI_cdb1_tag <= 4'b0100;
      PI_disp_s2_tag_1 <= 4'b0000;
      PI_disp_tag_0 <= 4'b1111;
      PI_cdb0_val <= 32'b00000000000000000000000000100000;
    end

    // state 2
    if (cycle == 1) begin
      PI_disp_s1_rdy_1 <= 1'b0;
      PI_disp_s2_rdy_0 <= 1'b0;
      PI_cdb0_tag <= 4'b0000;
      PI_disp_s2_rdy_1 <= 1'b0;
      PI_disp_tag_1 <= 4'b0100;
      PI_disp_s1_tag_1 <= 4'b0000;
      PI_disp_en_0 <= 1'b0;
      PI_disp_s1_rdy_0 <= 1'b0;
      PI_start_watch_slot0 <= 1'b0;
      PI_reset <= 1'b0;
      PI_disp_en_1 <= 1'b0;
      PI_ex_ready <= 1'b1;
      PI_cdb1_valid <= 1'b1;
      PI_disp_s2_tag_0 <= 4'b0000;
      PI_cdb0_valid <= 1'b1;
      PI_start_watch_slot1 <= 1'b0;
      PI_cdb1_val <= 32'b00010000000000000000000000000000;
      PI_disp_s1_tag_0 <= 4'b0000;
      PI_flush <= 1'b1;
      PI_cdb1_tag <= 4'b0000;
      PI_disp_s2_tag_1 <= 4'b0000;
      PI_disp_tag_0 <= 4'b0000;
      PI_cdb0_val <= 32'b00000000000000000000000000000000;
    end

    // state 3
    if (cycle == 2) begin
      PI_disp_s1_rdy_1 <= 1'b0;
      PI_disp_s2_rdy_0 <= 1'b0;
      PI_cdb0_tag <= 4'b0000;
      PI_disp_s2_rdy_1 <= 1'b1;
      PI_disp_tag_1 <= 4'b0000;
      PI_disp_s1_tag_1 <= 4'b0000;
      PI_disp_en_0 <= 1'b0;
      PI_disp_s1_rdy_0 <= 1'b0;
      PI_start_watch_slot0 <= 1'b0;
      PI_reset <= 1'b0;
      PI_disp_en_1 <= 1'b0;
      PI_ex_ready <= 1'b0;
      PI_cdb1_valid <= 1'b0;
      PI_disp_s2_tag_0 <= 4'b0000;
      PI_cdb0_valid <= 1'b0;
      PI_start_watch_slot1 <= 1'b0;
      PI_cdb1_val <= 32'b00000000000000000000000000000001;
      PI_disp_s1_tag_0 <= 4'b0000;
      PI_flush <= 1'b0;
      PI_cdb1_tag <= 4'b0000;
      PI_disp_s2_tag_1 <= 4'b0000;
      PI_disp_tag_0 <= 4'b0000;
      PI_cdb0_val <= 32'b00000000000000000000000010000000;
    end

    genclock <= cycle < 3;
    cycle <= cycle + 1;
  end
endmodule
