// Task 2 -- miter for FIFO equivalence checking
// Part A: FIFO1 = fifo (fixed)       vs FIFO2 = fifo (fixed)   -> expect all asserts proven
// Part B: FIFO1 = fifo_buggy (orig)  vs FIFO2 = fifo (fixed)   -> change the FIFO1 module name below
// Part C: Part B + uncomment asm_never_idle                     -> bogus "proof" (over-constraint)
module TWOFIFOWRAPPER (
   input logic       clk,
   input logic       rst,
   input logic       in_read_ctrl,
   input logic       in_write_ctrl,
   input logic [7:0] in_write_data
);
   logic [7:0] d1, d2;
   logic       f1, f2, e1, e2;

   fifo FIFO1 (               // Part B: change "fifo" to "fifo_buggy"
      .clk(clk), .rst(rst), .in_read_ctrl(in_read_ctrl), .in_write_ctrl(in_write_ctrl),
      .in_write_data(in_write_data), .out_read_data(d1), .out_is_full(f1), .out_is_empty(e1));

   fifo FIFO2 (               // reference: fixed design
      .clk(clk), .rst(rst), .in_read_ctrl(in_read_ctrl), .in_write_ctrl(in_write_ctrl),
      .in_write_data(in_write_data), .out_read_data(d2), .out_is_full(f2), .out_is_empty(e2));

   // ---- environment: obey the reference FIFO's flags (same as Task 1.D) ----
   asm_no_rd_empty: assume property (@(posedge clk) disable iff (rst) e2 |-> !in_read_ctrl);
   asm_no_wr_full : assume property (@(posedge clk) disable iff (rst) f2 |-> !in_write_ctrl);

   // ---- Part C: over-constraint (uncomment) ----
   // asm_never_idle: assume property (@(posedge clk) disable iff (rst) in_read_ctrl || in_write_ctrl);

   // ---- output comparison ----
   a_full_eq : assert property (@(posedge clk) disable iff (rst) f1 == f2);
   a_empty_eq: assert property (@(posedge clk) disable iff (rst) e1 == e2);

   // Naive data comparison: expected to FAIL even for identical designs,
   // because out_read_data / fifo_data are not reset (arbitrary initial values).
   a_data_eq_naive: assert property (@(posedge clk) disable iff (rst) d1 == d2);

   // Refined data comparison: only after a legal read from a non-empty FIFO.
   logic rd_done;
   always_ff @(posedge clk) begin
      if (rst) rd_done <= 1'b0;
      else     rd_done <= in_read_ctrl && !e2;
   end
   a_data_eq: assert property (@(posedge clk) disable iff (rst) rd_done |-> d1 == d2);

   // ---- non-vacuity covers ----
   c_idle      : cover property (@(posedge clk) disable iff (rst) !in_read_ctrl && !in_write_ctrl);
   c_full      : cover property (@(posedge clk) disable iff (rst) f2);
   c_read_valid: cover property (@(posedge clk) disable iff (rst) rd_done);
endmodule
