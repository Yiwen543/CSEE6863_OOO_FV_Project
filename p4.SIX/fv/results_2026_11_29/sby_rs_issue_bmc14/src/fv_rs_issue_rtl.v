module rs (
	clock,
	reset,
	flush,
	issue_en,
	issue_pkt,
	rs_full,
	complete_valid,
	complete_tag,
	complete_value,
	issue_clear_en,
	issue_clear_idx,
	rs_table,
	rs_older
);
	reg _sv2v_0;
	input wire clock;
	input wire reset;
	input wire flush;
	input wire [1:0] issue_en;
	input wire [405:0] issue_pkt;
	output reg rs_full;
	input wire [1:0] complete_valid;
	input wire [7:0] complete_tag;
	input wire [63:0] complete_value;
	input wire issue_clear_en;
	input wire [2:0] issue_clear_idx;
	output reg [1623:0] rs_table;
	output reg [63:0] rs_older;
	localparam signed [31:0] RS_IDX_W = 3;
	reg [3:0] free_count;
	always @(*) begin
		if (_sv2v_0)
			;
		free_count = 0;
		begin : sv2v_autoblock_1
			reg signed [31:0] i;
			for (i = 0; i < 8; i = i + 1)
				if (!rs_table[(i * 203) + 202] || (issue_clear_en && (i[2:0] == issue_clear_idx)))
					free_count = free_count + 1;
		end
		rs_full = free_count < 2;
	end
	reg [2:0] free_idx_0;
	reg [2:0] free_idx_1;
	always @(*) begin : sv2v_autoblock_2
		reg [0:1] _sv2v_jump;
		_sv2v_jump = 2'b00;
		if (_sv2v_0)
			;
		free_idx_0 = 0;
		free_idx_1 = 0;
		begin : sv2v_autoblock_3
			reg signed [31:0] i;
			begin : sv2v_autoblock_4
				reg signed [31:0] _sv2v_value_on_break;
				for (i = 0; i < 8; i = i + 1)
					if (_sv2v_jump < 2'b10) begin
						_sv2v_jump = 2'b00;
						if (!rs_table[(i * 203) + 202] || (issue_clear_en && (i[2:0] == issue_clear_idx))) begin
							free_idx_0 = i[2:0];
							_sv2v_jump = 2'b10;
						end
						_sv2v_value_on_break = i;
					end
				if (!(_sv2v_jump < 2'b10))
					i = _sv2v_value_on_break;
				if (_sv2v_jump != 2'b11)
					_sv2v_jump = 2'b00;
			end
		end
		if (_sv2v_jump == 2'b00) begin : sv2v_autoblock_5
			reg signed [31:0] i;
			begin : sv2v_autoblock_6
				reg signed [31:0] _sv2v_value_on_break;
				for (i = 0; i < 8; i = i + 1)
					if (_sv2v_jump < 2'b10) begin
						_sv2v_jump = 2'b00;
						if ((!rs_table[(i * 203) + 202] || (issue_clear_en && (i[2:0] == issue_clear_idx))) && (i[2:0] != free_idx_0)) begin
							free_idx_1 = i[2:0];
							_sv2v_jump = 2'b10;
						end
						_sv2v_value_on_break = i;
					end
				if (!(_sv2v_jump < 2'b10))
					i = _sv2v_value_on_break;
				if (_sv2v_jump != 2'b11)
					_sv2v_jump = 2'b00;
			end
		end
	end
	always @(posedge clock)
		if (reset || flush) begin : sv2v_autoblock_7
			reg signed [31:0] i;
			for (i = 0; i < 8; i = i + 1)
				begin
					rs_table[(i * 203) + 202] <= 1'b0;
					rs_older[i * 8+:8] <= 1'sb0;
				end
		end
		else begin
			if (issue_clear_en) begin
				rs_table[(issue_clear_idx * 203) + 202] <= 1'b0;
				rs_older[issue_clear_idx * 8+:8] <= 1'sb0;
				begin : sv2v_autoblock_8
					reg signed [31:0] i;
					for (i = 0; i < 8; i = i + 1)
						rs_older[(i * 8) + issue_clear_idx] <= 1'b0;
				end
			end
			begin : sv2v_autoblock_9
				reg signed [31:0] i;
				for (i = 0; i < 8; i = i + 1)
					if (rs_table[(i * 203) + 202] && !(issue_clear_en && (i[2:0] == issue_clear_idx))) begin
						if ((!rs_table[(i * 203) + 77] && complete_valid[0]) && (rs_table[(i * 203) + 44-:4] == complete_tag[0+:4])) begin
							rs_table[(i * 203) + 77] <= 1'b1;
							rs_table[(i * 203) + 76-:32] <= complete_value[0+:32];
						end
						else if ((!rs_table[(i * 203) + 77] && complete_valid[1]) && (rs_table[(i * 203) + 44-:4] == complete_tag[4+:4])) begin
							rs_table[(i * 203) + 77] <= 1'b1;
							rs_table[(i * 203) + 76-:32] <= complete_value[32+:32];
						end
						if ((!rs_table[(i * 203) + 40] && complete_valid[0]) && (rs_table[(i * 203) + 7-:4] == complete_tag[0+:4])) begin
							rs_table[(i * 203) + 40] <= 1'b1;
							rs_table[(i * 203) + 39-:32] <= complete_value[0+:32];
						end
						else if ((!rs_table[(i * 203) + 40] && complete_valid[1]) && (rs_table[(i * 203) + 7-:4] == complete_tag[4+:4])) begin
							rs_table[(i * 203) + 40] <= 1'b1;
							rs_table[(i * 203) + 39-:32] <= complete_value[32+:32];
						end
					end
			end
			if (issue_en[0]) begin
				rs_table[free_idx_0 * 203+:203] <= issue_pkt[0+:203];
				if ((!issue_pkt[77] && complete_valid[0]) && (issue_pkt[44-:4] == complete_tag[0+:4])) begin
					rs_table[(free_idx_0 * 203) + 77] <= 1'b1;
					rs_table[(free_idx_0 * 203) + 76-:32] <= complete_value[0+:32];
				end
				else if ((!issue_pkt[77] && complete_valid[1]) && (issue_pkt[44-:4] == complete_tag[4+:4])) begin
					rs_table[(free_idx_0 * 203) + 77] <= 1'b1;
					rs_table[(free_idx_0 * 203) + 76-:32] <= complete_value[32+:32];
				end
				if ((!issue_pkt[40] && complete_valid[0]) && (issue_pkt[7-:4] == complete_tag[0+:4])) begin
					rs_table[(free_idx_0 * 203) + 40] <= 1'b1;
					rs_table[(free_idx_0 * 203) + 39-:32] <= complete_value[0+:32];
				end
				else if ((!issue_pkt[40] && complete_valid[1]) && (issue_pkt[7-:4] == complete_tag[4+:4])) begin
					rs_table[(free_idx_0 * 203) + 40] <= 1'b1;
					rs_table[(free_idx_0 * 203) + 39-:32] <= complete_value[32+:32];
				end
				rs_older[free_idx_0 * 8+:8] <= 1'sb0;
				begin : sv2v_autoblock_10
					reg signed [31:0] i;
					for (i = 0; i < 8; i = i + 1)
						if ((rs_table[(i * 203) + 202] && !(issue_clear_en && (i[2:0] == issue_clear_idx))) && (i[2:0] != free_idx_0))
							rs_older[(i * 8) + free_idx_0] <= 1'b1;
						else
							rs_older[(i * 8) + free_idx_0] <= 1'b0;
				end
			end
			if (issue_en[1]) begin
				rs_table[free_idx_1 * 203+:203] <= issue_pkt[203+:203];
				if ((!issue_pkt[280] && complete_valid[0]) && (issue_pkt[247-:4] == complete_tag[0+:4])) begin
					rs_table[(free_idx_1 * 203) + 77] <= 1'b1;
					rs_table[(free_idx_1 * 203) + 76-:32] <= complete_value[0+:32];
				end
				else if ((!issue_pkt[280] && complete_valid[1]) && (issue_pkt[247-:4] == complete_tag[4+:4])) begin
					rs_table[(free_idx_1 * 203) + 77] <= 1'b1;
					rs_table[(free_idx_1 * 203) + 76-:32] <= complete_value[32+:32];
				end
				if ((!issue_pkt[243] && complete_valid[0]) && (issue_pkt[210-:4] == complete_tag[0+:4])) begin
					rs_table[(free_idx_1 * 203) + 40] <= 1'b1;
					rs_table[(free_idx_1 * 203) + 39-:32] <= complete_value[0+:32];
				end
				else if ((!issue_pkt[243] && complete_valid[1]) && (issue_pkt[210-:4] == complete_tag[4+:4])) begin
					rs_table[(free_idx_1 * 203) + 40] <= 1'b1;
					rs_table[(free_idx_1 * 203) + 39-:32] <= complete_value[32+:32];
				end
				rs_older[free_idx_1 * 8+:8] <= 1'sb0;
				begin : sv2v_autoblock_11
					reg signed [31:0] i;
					for (i = 0; i < 8; i = i + 1)
						if (((rs_table[(i * 203) + 202] && !(issue_clear_en && (i[2:0] == issue_clear_idx))) && (i[2:0] != free_idx_1)) || (issue_en[0] && (i[2:0] == free_idx_0)))
							rs_older[(i * 8) + free_idx_1] <= 1'b1;
						else
							rs_older[(i * 8) + free_idx_1] <= 1'b0;
				end
			end
		end
	initial _sv2v_0 = 0;
endmodule
module stage_is (
	rs_table,
	rs_older,
	cdb_valid,
	cdb_tag,
	cdb_value,
	cdb1_valid,
	cdb1_tag,
	cdb1_value,
	ex_ready,
	issue_en,
	issue_idx,
	is_packet
);
	reg _sv2v_0;
	input wire [1623:0] rs_table;
	input wire [63:0] rs_older;
	input wire cdb_valid;
	input wire [3:0] cdb_tag;
	input wire [31:0] cdb_value;
	input wire cdb1_valid;
	input wire [3:0] cdb1_tag;
	input wire [31:0] cdb1_value;
	input wire ex_ready;
	output reg issue_en;
	output reg [2:0] issue_idx;
	output reg [192:0] is_packet;
	localparam signed [31:0] RS_IDX_W = 3;
	reg [7:0] slot_ready;
	reg [31:0] slot_src1_val [7:0];
	reg [31:0] slot_src2_val [7:0];
	always @(*) begin : sv2v_autoblock_1
		reg s1_rdy;
		reg s2_rdy;
		reg [31:0] s1_val;
		reg [31:0] s2_val;
		if (_sv2v_0)
			;
		slot_ready = 1'sb0;
		begin : sv2v_autoblock_2
			reg signed [31:0] i;
			for (i = 0; i < 8; i = i + 1)
				begin
					slot_src1_val[i] = 1'sb0;
					slot_src2_val[i] = 1'sb0;
					s1_rdy = 1'b0;
					s2_rdy = 1'b0;
					s1_val = 1'sb0;
					s2_val = 1'sb0;
					if (rs_table[(i * 203) + 202]) begin
						if ((!rs_table[(i * 203) + 77] && cdb_valid) && (rs_table[(i * 203) + 44-:4] == cdb_tag)) begin
							s1_rdy = 1'b1;
							s1_val = cdb_value;
						end
						else if ((!rs_table[(i * 203) + 77] && cdb1_valid) && (rs_table[(i * 203) + 44-:4] == cdb1_tag)) begin
							s1_rdy = 1'b1;
							s1_val = cdb1_value;
						end
						else begin
							s1_rdy = rs_table[(i * 203) + 77];
							s1_val = rs_table[(i * 203) + 76-:32];
						end
						if ((!rs_table[(i * 203) + 40] && cdb_valid) && (rs_table[(i * 203) + 7-:4] == cdb_tag)) begin
							s2_rdy = 1'b1;
							s2_val = cdb_value;
						end
						else if ((!rs_table[(i * 203) + 40] && cdb1_valid) && (rs_table[(i * 203) + 7-:4] == cdb1_tag)) begin
							s2_rdy = 1'b1;
							s2_val = cdb1_value;
						end
						else begin
							s2_rdy = rs_table[(i * 203) + 40];
							s2_val = rs_table[(i * 203) + 39-:32];
						end
						slot_ready[i] = s1_rdy && s2_rdy;
						slot_src1_val[i] = s1_val;
						slot_src2_val[i] = s2_val;
					end
				end
		end
	end
	always @(*) begin : sv2v_autoblock_3
		reg has_older_ready;
		if (_sv2v_0)
			;
		issue_en = 1'b0;
		issue_idx = 1'sb0;
		is_packet = 1'sb0;
		has_older_ready = 1'b0;
		if (ex_ready) begin : sv2v_autoblock_4
			reg signed [31:0] i;
			for (i = 0; i < 8; i = i + 1)
				begin
					has_older_ready = 1'b0;
					begin : sv2v_autoblock_5
						reg signed [31:0] j;
						for (j = 0; j < 8; j = j + 1)
							if (slot_ready[j] && rs_older[(j * 8) + i])
								has_older_ready = 1'b1;
					end
					if ((!issue_en && slot_ready[i]) && !has_older_ready) begin
						issue_en = 1'b1;
						issue_idx = i[2:0];
						is_packet[192] = 1'b1;
						is_packet[191-:32] = rs_table[(i * 203) + 201-:32];
						is_packet[159-:32] = rs_table[(i * 203) + 169-:32];
						is_packet[127-:32] = rs_table[(i * 203) + 137-:32];
						is_packet[95-:2] = rs_table[(i * 203) + 105-:2];
						is_packet[93-:4] = rs_table[(i * 203) + 103-:4];
						is_packet[89-:5] = rs_table[(i * 203) + 99-:5];
						is_packet[84] = rs_table[(i * 203) + 94];
						is_packet[83-:5] = rs_table[(i * 203) + 93-:5];
						is_packet[78-:4] = rs_table[(i * 203) + 88-:4];
						is_packet[74] = rs_table[(i * 203) + 84];
						is_packet[73] = rs_table[(i * 203) + 83];
						is_packet[72] = rs_table[(i * 203) + 82];
						is_packet[71] = rs_table[(i * 203) + 81];
						is_packet[70] = rs_table[(i * 203) + 80];
						is_packet[69] = rs_table[(i * 203) + 79];
						is_packet[68] = rs_table[(i * 203) + 78];
						is_packet[3-:4] = rs_table[(i * 203) + 3-:4];
						is_packet[67-:32] = slot_src1_val[i];
						is_packet[35-:32] = slot_src2_val[i];
					end
				end
		end
	end
	initial _sv2v_0 = 0;
endmodule
module fv_rs_issue_wrap (
	clock,
	reset,
	flush,
	disp_en_0,
	disp_en_1,
	disp_tag_0,
	disp_tag_1,
	disp_s1_rdy_0,
	disp_s2_rdy_0,
	disp_s1_rdy_1,
	disp_s2_rdy_1,
	disp_s1_tag_0,
	disp_s2_tag_0,
	disp_s1_tag_1,
	disp_s2_tag_1,
	cdb0_valid,
	cdb1_valid,
	cdb0_tag,
	cdb1_tag,
	cdb0_val,
	cdb1_val,
	ex_ready,
	start_watch_slot0,
	start_watch_slot1,
	env_ok,
	p6_bounded_issue_8,
	p_no_double_issue_same_tag,
	c_watched_issued,
	c_waited_then_issued,
	c_starved_8_cycles
);
	reg _sv2v_0;
	input wire clock;
	input wire reset;
	input wire flush;
	input wire disp_en_0;
	input wire disp_en_1;
	input wire [3:0] disp_tag_0;
	input wire [3:0] disp_tag_1;
	input wire disp_s1_rdy_0;
	input wire disp_s2_rdy_0;
	input wire disp_s1_rdy_1;
	input wire disp_s2_rdy_1;
	input wire [3:0] disp_s1_tag_0;
	input wire [3:0] disp_s2_tag_0;
	input wire [3:0] disp_s1_tag_1;
	input wire [3:0] disp_s2_tag_1;
	input wire cdb0_valid;
	input wire cdb1_valid;
	input wire [3:0] cdb0_tag;
	input wire [3:0] cdb1_tag;
	input wire [31:0] cdb0_val;
	input wire [31:0] cdb1_val;
	input wire ex_ready;
	input wire start_watch_slot0;
	input wire start_watch_slot1;
	output wire env_ok;
	output wire p6_bounded_issue_8;
	output wire p_no_double_issue_same_tag;
	output wire c_watched_issued;
	output wire c_waited_then_issued;
	output wire c_starved_8_cycles;
	wire [1:0] issue_en_in;
	reg [405:0] issue_pkt_in;
	wire rs_full;
	wire [1:0] complete_valid;
	wire [7:0] complete_tag;
	wire [63:0] complete_value;
	wire issue_en;
	wire [2:0] issue_idx;
	wire [1623:0] rs_table;
	wire [63:0] rs_older;
	wire [192:0] is_packet;
	assign issue_en_in[0] = disp_en_0;
	assign issue_en_in[1] = disp_en_1;
	assign complete_valid[0] = cdb0_valid;
	assign complete_valid[1] = cdb1_valid;
	assign complete_tag[0+:4] = cdb0_tag;
	assign complete_tag[4+:4] = cdb1_tag;
	assign complete_value[0+:32] = cdb0_val;
	assign complete_value[32+:32] = cdb1_val;
	always @(*) begin
		if (_sv2v_0)
			;
		issue_pkt_in[0+:203] = 1'sb0;
		issue_pkt_in[202] = disp_en_0;
		issue_pkt_in[88-:4] = disp_tag_0;
		issue_pkt_in[77] = disp_s1_rdy_0;
		issue_pkt_in[44-:4] = disp_s1_tag_0;
		issue_pkt_in[40] = disp_s2_rdy_0;
		issue_pkt_in[7-:4] = disp_s2_tag_0;
		issue_pkt_in[203+:203] = 1'sb0;
		issue_pkt_in[405] = disp_en_1;
		issue_pkt_in[291-:4] = disp_tag_1;
		issue_pkt_in[280] = disp_s1_rdy_1;
		issue_pkt_in[247-:4] = disp_s1_tag_1;
		issue_pkt_in[243] = disp_s2_rdy_1;
		issue_pkt_in[210-:4] = disp_s2_tag_1;
	end
	rs u_rs(
		.clock(clock),
		.reset(reset),
		.flush(flush),
		.issue_en(issue_en_in),
		.issue_pkt(issue_pkt_in),
		.rs_full(rs_full),
		.complete_valid(complete_valid),
		.complete_tag(complete_tag),
		.complete_value(complete_value),
		.issue_clear_en(issue_en),
		.issue_clear_idx(issue_idx),
		.rs_table(rs_table),
		.rs_older(rs_older)
	);
	stage_is u_is(
		.rs_table(rs_table),
		.rs_older(rs_older),
		.cdb_valid(cdb0_valid),
		.cdb_tag(cdb0_tag),
		.cdb_value(cdb0_val),
		.cdb1_valid(cdb1_valid),
		.cdb1_tag(cdb1_tag),
		.cdb1_value(cdb1_val),
		.ex_ready(ex_ready),
		.issue_en(issue_en),
		.issue_idx(issue_idx),
		.is_packet(is_packet)
	);
	reg past_valid;
	reg watch_active;
	reg [4:0] wait_ex_ready_cnt;
	reg watch_already_issued;
	wire watch_disp_0 = (((((disp_en_0 && start_watch_slot0) && !watch_active) && !watch_already_issued) && disp_s1_rdy_0) && disp_s2_rdy_0) && (disp_tag_0 == 4'hf);
	wire watch_disp_1 = ((((((disp_en_1 && start_watch_slot1) && !watch_disp_0) && !watch_active) && !watch_already_issued) && disp_s1_rdy_1) && disp_s2_rdy_1) && (disp_tag_1 == 4'hf);
	wire watch_granted = (watch_active && issue_en) && (is_packet[78-:4] == 4'hf);
	wire disp_ok = (!disp_en_0 && !disp_en_1) || (!rs_full && !flush);
	wire bundle_ok = !disp_en_1 || disp_en_0;
	wire tag_unique_ok = ((!disp_en_0 || (disp_tag_0 != 4'hf)) || watch_disp_0) && ((!disp_en_1 || (disp_tag_1 != 4'hf)) || watch_disp_1);
	assign env_ok = (disp_ok && bundle_ok) && tag_unique_ok;
	always @(posedge clock)
		if (reset || flush) begin
			past_valid <= !reset;
			watch_active <= 1'b0;
			wait_ex_ready_cnt <= 5'd0;
			watch_already_issued <= 1'b0;
		end
		else begin
			past_valid <= 1'b1;
			if (watch_disp_0 || watch_disp_1) begin
				watch_active <= 1'b1;
				wait_ex_ready_cnt <= 5'd0;
			end
			else if (watch_granted) begin
				watch_active <= 1'b0;
				watch_already_issued <= 1'b1;
			end
			else if (watch_active && ex_ready) begin
				if (wait_ex_ready_cnt < 5'd31)
					wait_ex_ready_cnt <= wait_ex_ready_cnt + 5'd1;
			end
		end
	assign p6_bounded_issue_8 = !past_valid || !(watch_active && (wait_ex_ready_cnt >= 5'd8));
	assign p_no_double_issue_same_tag = !past_valid || !((watch_already_issued && issue_en) && (is_packet[78-:4] == 4'hf));
	assign c_watched_issued = past_valid && watch_granted;
	assign c_waited_then_issued = (past_valid && watch_granted) && (wait_ex_ready_cnt >= 5'd3);
	assign c_starved_8_cycles = (past_valid && watch_active) && (wait_ex_ready_cnt >= 5'd8);
	initial _sv2v_0 = 0;
endmodule
