module fifo( clk, rst, in_read_ctrl, in_write_ctrl, in_write_data, 
             out_read_data, out_is_full, out_is_empty
             );

   
parameter
  ENTRIES = 4; 
  
localparam [31:0]  
  ENTRIES_LOG2 = $clog2(ENTRIES);
  
   input  logic       clk; 
   input  logic       rst;
   input  logic       in_read_ctrl;
   input  logic       in_write_ctrl;
   input  logic [7:0] in_write_data;
   output logic [7:0] out_read_data;
   output logic       out_is_full;
   output logic       out_is_empty;

   logic [ENTRIES_LOG2-1:0]  write_ptr;
   logic [ENTRIES_LOG2-1:0]  read_ptr;
   logic [ENTRIES-1:0] [7:0] fifo_data;
   logic [7:0]               head;
   logic [ENTRIES_LOG2:0]    number_of_current_entries; 
   
always_ff @(posedge clk) begin
   if (rst) begin
      write_ptr <= 0;
   end
   else if (in_write_ctrl) begin
      write_ptr <= write_ptr + 1'b1;
      fifo_data[write_ptr] <= in_write_data;
   end
end

always_comb begin
   head = fifo_data[read_ptr];
end
   
always_ff @(posedge clk) begin
   if (rst) begin
      read_ptr <= 0;
   end
   else if (in_read_ctrl) begin
      read_ptr <= read_ptr + 1'b1;
      out_read_data <= head;
   end
end

always_ff @(posedge clk) begin
   if (rst) begin
      number_of_current_entries <= 0;
      out_is_empty <= 1;
      out_is_full <= 0;
   end
   else if (in_read_ctrl & ~in_write_ctrl ) begin
      number_of_current_entries <= number_of_current_entries - 1'b1;
      out_is_full <= 0;
      out_is_empty <= (number_of_current_entries == 1'b1);       
   end
   else if (~in_read_ctrl & in_write_ctrl) begin
      number_of_current_entries <= number_of_current_entries + 1'b1;
      out_is_empty <= 0;
      out_is_full <= (number_of_current_entries == (ENTRIES-1'b1)); 
   end
    else if (~in_read_ctrl & ~in_write_ctrl) begin
      out_is_empty <= 0;
      out_is_full <= 0; 
   end
end
   

// =====================================================================
// Task 1 -- SVA (inline, concurrent)
// =====================================================================

// ---- Task 1.A: cover properties for number_of_current_entries ----
c_cnt0: cover property (@(posedge clk) number_of_current_entries == 0);
c_cnt1: cover property (@(posedge clk) number_of_current_entries == 1);
c_cnt2: cover property (@(posedge clk) number_of_current_entries == 2);
c_cnt3: cover property (@(posedge clk) number_of_current_entries == 3);
c_cnt4: cover property (@(posedge clk) number_of_current_entries == 4);
c_cnt5: cover property (@(posedge clk) number_of_current_entries == 5);
c_cnt6: cover property (@(posedge clk) number_of_current_entries == 6);

// ---- Task 1.D: environment assumptions (uncomment for step E) ----
// asm_no_rd_empty: assume property (@(posedge clk) disable iff (rst) out_is_empty |-> !in_read_ctrl);
// asm_no_wr_full : assume property (@(posedge clk) disable iff (rst) out_is_full  |-> !in_write_ctrl);

endmodule
   
