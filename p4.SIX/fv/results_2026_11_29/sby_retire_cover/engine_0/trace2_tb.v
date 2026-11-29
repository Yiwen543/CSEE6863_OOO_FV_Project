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
  reg [3:0] PI_rob_retire_dest_tag_1;
  reg [31:0] PI_rob_retire_branch_target_0;
  reg [0:0] PI_dcache_store_pending;
  reg [3:0] PI_rob_retire_dest_tag_0;
  reg [0:0] PI_reset;
  reg [31:0] PI_rob_retire_branch_target_1;
  reg [31:0] PI_rob_retire_npc_1;
  reg [0:0] PI_rob_retire_has_dest_1;
  reg [0:0] PI_sq_empty;
  reg [0:0] PI_flush;
  reg [0:0] PI_rob_retire_is_branch_1;
  reg [0:0] PI_rob_retire_branch_taken_0;
  reg [0:0] PI_rob_retire_valid_1;
  reg [0:0] PI_rob_retire_is_store_1;
  reg [0:0] PI_rob_retire_is_store_0;
  reg [31:0] PI_rob_retire_pred_target_0;
  reg [0:0] PI_sq_has_committed_stores;
  reg [31:0] PI_rob_retire_value_1;
  reg [4:0] PI_rob_retire_dest_reg_1;
  reg [0:0] PI_rob_retire_halt_0;
  reg [0:0] PI_rob_retire_pred_taken_0;
  reg [0:0] PI_rob_retire_pred_taken_1;
  reg [31:0] PI_rob_retire_pred_target_1;
  reg [31:0] PI_rob_retire_value_0;
  reg [0:0] PI_rob_retire_has_dest_0;
  wire [0:0] PI_clock = clock;
  reg [31:0] PI_rob_retire_npc_0;
  reg [0:0] PI_rob_retire_valid_0;
  reg [0:0] PI_rob_retire_branch_taken_1;
  reg [4:0] PI_rob_retire_dest_reg_0;
  reg [0:0] PI_rob_retire_illegal_0;
  reg [0:0] PI_rob_retire_halt_1;
  reg [0:0] PI_rob_retire_is_branch_0;
  reg [0:0] PI_rob_retire_illegal_1;
  fv_retire_top UUT (
    .rob_retire_dest_tag_1(PI_rob_retire_dest_tag_1),
    .rob_retire_branch_target_0(PI_rob_retire_branch_target_0),
    .dcache_store_pending(PI_dcache_store_pending),
    .rob_retire_dest_tag_0(PI_rob_retire_dest_tag_0),
    .reset(PI_reset),
    .rob_retire_branch_target_1(PI_rob_retire_branch_target_1),
    .rob_retire_npc_1(PI_rob_retire_npc_1),
    .rob_retire_has_dest_1(PI_rob_retire_has_dest_1),
    .sq_empty(PI_sq_empty),
    .flush(PI_flush),
    .rob_retire_is_branch_1(PI_rob_retire_is_branch_1),
    .rob_retire_branch_taken_0(PI_rob_retire_branch_taken_0),
    .rob_retire_valid_1(PI_rob_retire_valid_1),
    .rob_retire_is_store_1(PI_rob_retire_is_store_1),
    .rob_retire_is_store_0(PI_rob_retire_is_store_0),
    .rob_retire_pred_target_0(PI_rob_retire_pred_target_0),
    .sq_has_committed_stores(PI_sq_has_committed_stores),
    .rob_retire_value_1(PI_rob_retire_value_1),
    .rob_retire_dest_reg_1(PI_rob_retire_dest_reg_1),
    .rob_retire_halt_0(PI_rob_retire_halt_0),
    .rob_retire_pred_taken_0(PI_rob_retire_pred_taken_0),
    .rob_retire_pred_taken_1(PI_rob_retire_pred_taken_1),
    .rob_retire_pred_target_1(PI_rob_retire_pred_target_1),
    .rob_retire_value_0(PI_rob_retire_value_0),
    .rob_retire_has_dest_0(PI_rob_retire_has_dest_0),
    .clock(PI_clock),
    .rob_retire_npc_0(PI_rob_retire_npc_0),
    .rob_retire_valid_0(PI_rob_retire_valid_0),
    .rob_retire_branch_taken_1(PI_rob_retire_branch_taken_1),
    .rob_retire_dest_reg_0(PI_rob_retire_dest_reg_0),
    .rob_retire_illegal_0(PI_rob_retire_illegal_0),
    .rob_retire_halt_1(PI_rob_retire_halt_1),
    .rob_retire_is_branch_0(PI_rob_retire_is_branch_0),
    .rob_retire_illegal_1(PI_rob_retire_illegal_1)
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
    // UUT.$auto$async2sync.\cc:107:execute$549  = 1'b0;
    // UUT.$auto$async2sync.\cc:116:execute$547  = 1'b1;
    // UUT.$auto$async2sync.\cc:116:execute$553  = 1'b1;
    // UUT.$auto$async2sync.\cc:116:execute$559  = 1'b1;
    // UUT.$auto$async2sync.\cc:116:execute$565  = 1'b1;
    // UUT.$auto$async2sync.\cc:116:execute$571  = 1'b1;
    UUT.f_init = 1'b1;
    UUT.u_wrap.prev_wfi_blocked = 1'b0;

    // state 0
    PI_rob_retire_dest_tag_1 = 4'b1001;
    PI_rob_retire_branch_target_0 = 32'b00001000000000000000000000000000;
    PI_dcache_store_pending = 1'b0;
    PI_rob_retire_dest_tag_0 = 4'b1000;
    PI_reset = 1'b1;
    PI_rob_retire_branch_target_1 = 32'b00000000000000000000000000010000;
    PI_rob_retire_npc_1 = 32'b00000000000000000000000100000000;
    PI_rob_retire_has_dest_1 = 1'b0;
    PI_sq_empty = 1'b0;
    PI_flush = 1'b0;
    PI_rob_retire_is_branch_1 = 1'b1;
    PI_rob_retire_branch_taken_0 = 1'b1;
    PI_rob_retire_valid_1 = 1'b0;
    PI_rob_retire_is_store_1 = 1'b1;
    PI_rob_retire_is_store_0 = 1'b1;
    PI_rob_retire_pred_target_0 = 32'b00000000000000000000000000000000;
    PI_sq_has_committed_stores = 1'b0;
    PI_rob_retire_value_1 = 32'b00000000000000000000000000000000;
    PI_rob_retire_dest_reg_1 = 5'b00001;
    PI_rob_retire_halt_0 = 1'b0;
    PI_rob_retire_pred_taken_0 = 1'b1;
    PI_rob_retire_pred_taken_1 = 1'b1;
    PI_rob_retire_pred_target_1 = 32'b00000000000000000000000000000000;
    PI_rob_retire_value_0 = 32'b00000000000000000000000000000000;
    PI_rob_retire_has_dest_0 = 1'b0;
    PI_rob_retire_npc_0 = 32'b00000000000000000000000000000001;
    PI_rob_retire_valid_0 = 1'b0;
    PI_rob_retire_branch_taken_1 = 1'b1;
    PI_rob_retire_dest_reg_0 = 5'b00010;
    PI_rob_retire_illegal_0 = 1'b0;
    PI_rob_retire_halt_1 = 1'b0;
    PI_rob_retire_is_branch_0 = 1'b0;
    PI_rob_retire_illegal_1 = 1'b0;
  end
  always @(posedge clock) begin
    // state 1
    if (cycle == 0) begin
      PI_rob_retire_dest_tag_1 <= 4'b0000;
      PI_rob_retire_branch_target_0 <= 32'b00000000000000000000000000000010;
      PI_dcache_store_pending <= 1'b0;
      PI_rob_retire_dest_tag_0 <= 4'b1111;
      PI_reset <= 1'b0;
      PI_rob_retire_branch_target_1 <= 32'b00000000000000000000000000000010;
      PI_rob_retire_npc_1 <= 32'b00000000000000000000000000000001;
      PI_rob_retire_has_dest_1 <= 1'b1;
      PI_sq_empty <= 1'b0;
      PI_flush <= 1'b0;
      PI_rob_retire_is_branch_1 <= 1'b1;
      PI_rob_retire_branch_taken_0 <= 1'b0;
      PI_rob_retire_valid_1 <= 1'b1;
      PI_rob_retire_is_store_1 <= 1'b0;
      PI_rob_retire_is_store_0 <= 1'b0;
      PI_rob_retire_pred_target_0 <= 32'b00000000000000000000000000000000;
      PI_sq_has_committed_stores <= 1'b1;
      PI_rob_retire_value_1 <= 32'b00000000000000000000000000000000;
      PI_rob_retire_dest_reg_1 <= 5'b00001;
      PI_rob_retire_halt_0 <= 1'b1;
      PI_rob_retire_pred_taken_0 <= 1'b0;
      PI_rob_retire_pred_taken_1 <= 1'b1;
      PI_rob_retire_pred_target_1 <= 32'b00000000000000000000000000000000;
      PI_rob_retire_value_0 <= 32'b00000000000000000000000000000000;
      PI_rob_retire_has_dest_0 <= 1'b1;
      PI_rob_retire_npc_0 <= 32'b00000000000000000000000000000001;
      PI_rob_retire_valid_0 <= 1'b1;
      PI_rob_retire_branch_taken_1 <= 1'b1;
      PI_rob_retire_dest_reg_0 <= 5'b00001;
      PI_rob_retire_illegal_0 <= 1'b0;
      PI_rob_retire_halt_1 <= 1'b0;
      PI_rob_retire_is_branch_0 <= 1'b0;
      PI_rob_retire_illegal_1 <= 1'b0;
    end

    // state 2
    if (cycle == 1) begin
      PI_rob_retire_dest_tag_1 <= 4'b1110;
      PI_rob_retire_branch_target_0 <= 32'b00000000000000000000000000000001;
      PI_dcache_store_pending <= 1'b0;
      PI_rob_retire_dest_tag_0 <= 4'b1101;
      PI_reset <= 1'b0;
      PI_rob_retire_branch_target_1 <= 32'b00000000000000000000000000000010;
      PI_rob_retire_npc_1 <= 32'b00000000000000000000000000000001;
      PI_rob_retire_has_dest_1 <= 1'b0;
      PI_sq_empty <= 1'b1;
      PI_flush <= 1'b0;
      PI_rob_retire_is_branch_1 <= 1'b1;
      PI_rob_retire_branch_taken_0 <= 1'b0;
      PI_rob_retire_valid_1 <= 1'b0;
      PI_rob_retire_is_store_1 <= 1'b0;
      PI_rob_retire_is_store_0 <= 1'b0;
      PI_rob_retire_pred_target_0 <= 32'b00000000000000000000000000000000;
      PI_sq_has_committed_stores <= 1'b0;
      PI_rob_retire_value_1 <= 32'b00000000000000000000000000000000;
      PI_rob_retire_dest_reg_1 <= 5'b01000;
      PI_rob_retire_halt_0 <= 1'b1;
      PI_rob_retire_pred_taken_0 <= 1'b0;
      PI_rob_retire_pred_taken_1 <= 1'b1;
      PI_rob_retire_pred_target_1 <= 32'b00000000000000000000000000000000;
      PI_rob_retire_value_0 <= 32'b00000000000000000000000000000000;
      PI_rob_retire_has_dest_0 <= 1'b0;
      PI_rob_retire_npc_0 <= 32'b00000000000000000100000000000000;
      PI_rob_retire_valid_0 <= 1'b1;
      PI_rob_retire_branch_taken_1 <= 1'b1;
      PI_rob_retire_dest_reg_0 <= 5'b10000;
      PI_rob_retire_illegal_0 <= 1'b1;
      PI_rob_retire_halt_1 <= 1'b0;
      PI_rob_retire_is_branch_0 <= 1'b0;
      PI_rob_retire_illegal_1 <= 1'b0;
    end

    // state 3
    if (cycle == 2) begin
      PI_rob_retire_dest_tag_1 <= 4'b1110;
      PI_rob_retire_branch_target_0 <= 32'b00001000000000000000000000000000;
      PI_dcache_store_pending <= 1'b0;
      PI_rob_retire_dest_tag_0 <= 4'b1101;
      PI_reset <= 1'b0;
      PI_rob_retire_branch_target_1 <= 32'b00000000000000000000000000000010;
      PI_rob_retire_npc_1 <= 32'b00000000000000000000000000000001;
      PI_rob_retire_has_dest_1 <= 1'b0;
      PI_sq_empty <= 1'b0;
      PI_flush <= 1'b0;
      PI_rob_retire_is_branch_1 <= 1'b0;
      PI_rob_retire_branch_taken_0 <= 1'b0;
      PI_rob_retire_valid_1 <= 1'b0;
      PI_rob_retire_is_store_1 <= 1'b0;
      PI_rob_retire_is_store_0 <= 1'b0;
      PI_rob_retire_pred_target_0 <= 32'b00000000000000000000000000000000;
      PI_sq_has_committed_stores <= 1'b0;
      PI_rob_retire_value_1 <= 32'b00000000000000000000000000000000;
      PI_rob_retire_dest_reg_1 <= 5'b00001;
      PI_rob_retire_halt_0 <= 1'b0;
      PI_rob_retire_pred_taken_0 <= 1'b0;
      PI_rob_retire_pred_taken_1 <= 1'b1;
      PI_rob_retire_pred_target_1 <= 32'b00000000000000000000000000000000;
      PI_rob_retire_value_0 <= 32'b00000000000000000000000000000000;
      PI_rob_retire_has_dest_0 <= 1'b0;
      PI_rob_retire_npc_0 <= 32'b00000000000000000000000000000001;
      PI_rob_retire_valid_0 <= 1'b1;
      PI_rob_retire_branch_taken_1 <= 1'b1;
      PI_rob_retire_dest_reg_0 <= 5'b00010;
      PI_rob_retire_illegal_0 <= 1'b0;
      PI_rob_retire_halt_1 <= 1'b0;
      PI_rob_retire_is_branch_0 <= 1'b0;
      PI_rob_retire_illegal_1 <= 1'b0;
    end

    genclock <= cycle < 3;
    cycle <= cycle + 1;
  end
endmodule
