module LSQ (
	clock,
	reset,
	flush,
	lsq_dispatch_en,
	dispatch_pkt,
	lq_full,
	sq_full,
	dispatch_lq_idx,
	dispatch_sq_idx,
	ex_lsq_pkt,
	dcache_req_ready,
	dcache_req_valid,
	dcache_req_pkt,
	dcache_rsp_pkt,
	load_complete_valid,
	load_complete_tag,
	load_complete_value,
	store_retire_en,
	store_retire_rob_tag,
	sq_empty,
	sq_has_committed_stores
);
	reg _sv2v_0;
	input wire clock;
	input wire reset;
	input wire flush;
	input wire lsq_dispatch_en;
	input wire [9:0] dispatch_pkt;
	output reg lq_full;
	output reg sq_full;
	output wire [3:0] dispatch_lq_idx;
	output wire [3:0] dispatch_sq_idx;
	input wire [72:0] ex_lsq_pkt;
	input wire dcache_req_ready;
	output wire dcache_req_valid;
	output reg [77:0] dcache_req_pkt;
	input wire [40:0] dcache_rsp_pkt;
	output wire load_complete_valid;
	output wire [3:0] load_complete_tag;
	output wire [31:0] load_complete_value;
	input wire store_retire_en;
	input wire [3:0] store_retire_rob_tag;
	output reg sq_empty;
	output reg sq_has_committed_stores;
	localparam signed [31:0] LSQ_IDX_W = 4;
	localparam signed [31:0] LQ_IDX_W = 3;
	localparam signed [31:0] SQ_IDX_W = 3;
	reg [73:0] lq_table [7:0];
	reg [73:0] lq_table_n [7:0];
	reg [105:0] sq_table [7:0];
	reg [105:0] sq_table_n [7:0];
	reg [31:0] age_counter;
	reg [31:0] age_counter_n;
	reg lq_free_valid;
	reg [2:0] lq_free_idx;
	reg sq_free_valid;
	reg [2:0] sq_free_idx;
	wire ex_hits_lq;
	wire ex_hits_sq;
	wire [2:0] ex_lq_idx;
	wire [2:0] ex_sq_idx;
	wire rsp_hits_lq;
	wire [2:0] rsp_lq_idx;
	wire valid_load_rsp;
	reg load_candidate_valid;
	reg [2:0] load_candidate_idx;
	reg load_candidate_forward;
	reg [31:0] load_candidate_value;
	reg [31:0] load_candidate_age;
	reg store_candidate_valid;
	reg [2:0] store_candidate_idx;
	reg [31:0] store_candidate_age;
	wire request_fire;
	wire forward_candidate_fire;
	wire forward_fire;
	wire rsp_matches_new_load_issue;
	wire store_issue_fire;
	integer flush_scan;
	reg inflight_store_valid;
	reg inflight_store_valid_n;
	reg [31:0] inflight_store_age;
	reg [31:0] inflight_store_age_n;
	reg [31:0] inflight_store_addr;
	reg [31:0] inflight_store_addr_n;
	reg [31:0] inflight_store_data;
	reg [31:0] inflight_store_data_n;
	reg [1:0] inflight_store_mem_size;
	reg [1:0] inflight_store_mem_size_n;
	function automatic [3:0] byte_mask;
		input reg [31:0] addr;
		input reg [1:0] mem_size;
		case (mem_size)
			2'h0: byte_mask = 4'b0001 << addr[1:0];
			2'h1: byte_mask = (addr[1] ? 4'b1100 : 4'b0011);
			default: byte_mask = 4'b1111;
		endcase
	endfunction
	function automatic [31:0] store_word_image;
		input reg [31:0] addr;
		input reg [31:0] store_data;
		input reg [1:0] mem_size;
		reg [31:0] word_image;
		begin
			word_image = 1'sb0;
			case (mem_size)
				2'h0:
					case (addr[1:0])
						2'd0: word_image[7:0] = store_data[7:0];
						2'd1: word_image[15:8] = store_data[7:0];
						2'd2: word_image[23:16] = store_data[7:0];
						default: word_image[31:24] = store_data[7:0];
					endcase
				2'h1:
					if (addr[1])
						word_image[31:16] = store_data[15:0];
					else
						word_image[15:0] = store_data[15:0];
				default: word_image = store_data;
			endcase
			store_word_image = word_image;
		end
	endfunction
	function automatic [31:0] extract_load_data;
		input reg [31:0] word_data;
		input reg [31:0] addr;
		input reg [1:0] mem_size;
		input reg rd_unsigned;
		reg [31:0] data_out;
		reg [7:0] byte_data;
		reg [15:0] half_data;
		begin
			data_out = 1'sb0;
			case (mem_size)
				2'h0: begin
					case (addr[1:0])
						2'd0: byte_data = word_data[7:0];
						2'd1: byte_data = word_data[15:8];
						2'd2: byte_data = word_data[23:16];
						default: byte_data = word_data[31:24];
					endcase
					data_out[7:0] = byte_data;
					if (!rd_unsigned)
						data_out[31:8] = {24 {byte_data[7]}};
				end
				2'h1: begin
					half_data = (addr[1] ? word_data[31:16] : word_data[15:0]);
					data_out[15:0] = half_data;
					if (!rd_unsigned)
						data_out[31:16] = {16 {half_data[15]}};
				end
				default: data_out = word_data;
			endcase
			extract_load_data = data_out;
		end
	endfunction
	assign dispatch_lq_idx = {{LSQ_IDX_W - LQ_IDX_W {1'b0}}, lq_free_idx};
	assign dispatch_sq_idx = 8 + {{LSQ_IDX_W - SQ_IDX_W {1'b0}}, sq_free_idx};
	assign ex_hits_lq = ex_lsq_pkt[71-:4] < 8;
	assign ex_hits_sq = !ex_hits_lq;
	assign ex_lq_idx = ex_lsq_pkt[70:68];
	assign ex_sq_idx = ex_lsq_pkt[70:68] - 3'sd0;
	assign rsp_hits_lq = dcache_rsp_pkt[3-:4] < 8;
	assign rsp_lq_idx = dcache_rsp_pkt[2:0];
	wire load_req_candidate = (!flush && load_candidate_valid) && !load_candidate_forward;
	assign dcache_req_valid = (load_req_candidate ? 1'b1 : (!flush && load_candidate_valid ? 1'b0 : store_candidate_valid));
	assign request_fire = dcache_req_valid && dcache_req_ready;
	assign forward_candidate_fire = (!flush && load_candidate_valid) && load_candidate_forward;
	assign rsp_matches_new_load_issue = ((request_fire && load_req_candidate) && rsp_hits_lq) && (rsp_lq_idx == load_candidate_idx);
	assign valid_load_rsp = (((dcache_rsp_pkt[40] && rsp_hits_lq) && lq_table[rsp_lq_idx][73]) && (dcache_rsp_pkt[7-:4] == lq_table[rsp_lq_idx][72-:4])) && (lq_table[rsp_lq_idx][32] || rsp_matches_new_load_issue);
	assign forward_fire = !valid_load_rsp && forward_candidate_fire;
	assign store_issue_fire = (request_fire && !(!flush && load_candidate_valid)) && store_candidate_valid;
	assign load_complete_valid = valid_load_rsp || forward_fire;
	assign load_complete_tag = (valid_load_rsp ? dcache_rsp_pkt[7-:4] : lq_table[load_candidate_idx][72-:4]);
	assign load_complete_value = (valid_load_rsp ? dcache_rsp_pkt[39-:32] : load_candidate_value);
	always @(*) begin : sv2v_autoblock_1
		integer lq_free_scan;
		integer sq_free_scan;
		if (_sv2v_0)
			;
		lq_free_valid = 1'b0;
		lq_free_idx = 1'sb0;
		for (lq_free_scan = 0; lq_free_scan < 8; lq_free_scan = lq_free_scan + 1)
			if (!lq_free_valid && !lq_table[lq_free_scan][73]) begin
				lq_free_valid = 1'b1;
				lq_free_idx = lq_free_scan[2:0];
			end
		sq_free_valid = 1'b0;
		sq_free_idx = 1'sb0;
		for (sq_free_scan = 0; sq_free_scan < 8; sq_free_scan = sq_free_scan + 1)
			if (!sq_free_valid && !sq_table[sq_free_scan][105]) begin
				sq_free_valid = 1'b1;
				sq_free_idx = sq_free_scan[2:0];
			end
		lq_full = !lq_free_valid;
		sq_full = !sq_free_valid;
		sq_empty = 1'b1;
		sq_has_committed_stores = 1'b0;
		begin : sv2v_autoblock_2
			reg signed [31:0] sq_empty_scan;
			for (sq_empty_scan = 0; sq_empty_scan < 8; sq_empty_scan = sq_empty_scan + 1)
				begin
					if (sq_table[sq_empty_scan][105])
						sq_empty = 1'b0;
					if ((sq_table[sq_empty_scan][105] && sq_table[sq_empty_scan][33]) && !sq_table[sq_empty_scan][32])
						sq_has_committed_stores = 1'b1;
				end
		end
	end
	always @(*) begin : sv2v_autoblock_3
		reg [0:1] _sv2v_jump;
		_sv2v_jump = 2'b00;
		begin : sv2v_autoblock_4
			integer lq_candidate_scan;
			integer sq_dep_scan;
			if (_sv2v_0)
				;
			load_candidate_valid = 1'b0;
			load_candidate_idx = 1'sb0;
			load_candidate_forward = 1'b0;
			load_candidate_value = 1'sb0;
			load_candidate_age = 32'hffffffff;
			begin : sv2v_autoblock_5
				integer _sv2v_value_on_break;
				for (lq_candidate_scan = 0; lq_candidate_scan < 8; lq_candidate_scan = lq_candidate_scan + 1)
					if (_sv2v_jump < 2'b10) begin
						_sv2v_jump = 2'b00;
						begin : sv2v_autoblock_6
							reg load_blocked;
							reg forward_found;
							reg [31:0] forward_word;
							reg [31:0] forward_age;
							reg [3:0] load_mask;
							if ((!lq_table[lq_candidate_scan][73] || !lq_table[lq_candidate_scan][65]) || lq_table[lq_candidate_scan][32])
								_sv2v_jump = 2'b01;
							if (_sv2v_jump == 2'b00) begin
								load_blocked = 1'b0;
								forward_found = 1'b0;
								forward_word = 1'sb0;
								forward_age = 1'sb0;
								load_mask = byte_mask(lq_table[lq_candidate_scan][64-:32], lq_table[lq_candidate_scan][68-:2]);
								begin : sv2v_autoblock_7
									integer _sv2v_value_on_break;
									reg [0:1] _sv2v_jump_1;
									_sv2v_jump_1 = _sv2v_jump;
									for (sq_dep_scan = 0; sq_dep_scan < 8; sq_dep_scan = sq_dep_scan + 1)
										if (_sv2v_jump < 2'b10) begin
											_sv2v_jump = 2'b00;
											begin : sv2v_autoblock_8
												reg [3:0] store_mask;
												reg [3:0] overlap_mask;
												store_mask = 4'b0000;
												overlap_mask = 4'b0000;
												if (!sq_table[sq_dep_scan][105] || (sq_table[sq_dep_scan][31-:32] >= lq_table[lq_candidate_scan][31-:32]))
													_sv2v_jump = 2'b01;
												if (_sv2v_jump == 2'b00) begin
													if (!sq_table[sq_dep_scan][98]) begin
														load_blocked = 1'b1;
														_sv2v_jump = 2'b01;
													end
													if (_sv2v_jump == 2'b00) begin
														if (sq_table[sq_dep_scan][97:68] != lq_table[lq_candidate_scan][64:35])
															_sv2v_jump = 2'b01;
														if (_sv2v_jump == 2'b00) begin
															store_mask = byte_mask(sq_table[sq_dep_scan][97-:32], sq_table[sq_dep_scan][100-:2]);
															overlap_mask = store_mask & load_mask;
															if (overlap_mask == 4'b0000)
																_sv2v_jump = 2'b01;
															if (_sv2v_jump == 2'b00) begin
																if (overlap_mask != load_mask)
																	load_blocked = 1'b1;
																else if (!forward_found || (sq_table[sq_dep_scan][31-:32] > forward_age)) begin
																	forward_found = 1'b1;
																	forward_age = sq_table[sq_dep_scan][31-:32];
																	forward_word = store_word_image(sq_table[sq_dep_scan][97-:32], sq_table[sq_dep_scan][65-:32], sq_table[sq_dep_scan][100-:2]);
																end
															end
														end
													end
												end
											end
											_sv2v_value_on_break = sq_dep_scan;
										end
									if (!(_sv2v_jump < 2'b10))
										sq_dep_scan = _sv2v_value_on_break;
									if (_sv2v_jump != 2'b11)
										_sv2v_jump = _sv2v_jump_1;
								end
								if (_sv2v_jump == 2'b00) begin
									begin : sv2v_autoblock_9
										reg [3:0] inflight_store_mask;
										reg [3:0] inflight_overlap_mask;
										inflight_store_mask = 4'b0000;
										inflight_overlap_mask = 4'b0000;
										if ((inflight_store_valid && (inflight_store_age < lq_table[lq_candidate_scan][31-:32])) && (inflight_store_addr[31:2] == lq_table[lq_candidate_scan][64:35])) begin
											inflight_store_mask = byte_mask(inflight_store_addr, inflight_store_mem_size);
											inflight_overlap_mask = inflight_store_mask & load_mask;
											if (inflight_overlap_mask != 4'b0000) begin
												if (inflight_overlap_mask != load_mask)
													load_blocked = 1'b1;
												else if (!forward_found || (inflight_store_age > forward_age)) begin
													forward_found = 1'b1;
													forward_age = inflight_store_age;
													forward_word = store_word_image(inflight_store_addr, inflight_store_data, inflight_store_mem_size);
												end
											end
										end
									end
									if (!load_blocked && (lq_table[lq_candidate_scan][31-:32] < load_candidate_age)) begin
										load_candidate_valid = 1'b1;
										load_candidate_idx = lq_candidate_scan[2:0];
										load_candidate_forward = forward_found;
										load_candidate_age = lq_table[lq_candidate_scan][31-:32];
										if (forward_found)
											load_candidate_value = extract_load_data(forward_word, lq_table[lq_candidate_scan][64-:32], lq_table[lq_candidate_scan][68-:2], lq_table[lq_candidate_scan][66]);
										else
											load_candidate_value = 1'sb0;
									end
								end
							end
						end
						_sv2v_value_on_break = lq_candidate_scan;
					end
				if (!(_sv2v_jump < 2'b10))
					lq_candidate_scan = _sv2v_value_on_break;
				if (_sv2v_jump != 2'b11)
					_sv2v_jump = 2'b00;
			end
		end
	end
	always @(*) begin : sv2v_autoblock_10
		integer sq_candidate_scan;
		if (_sv2v_0)
			;
		store_candidate_valid = 1'b0;
		store_candidate_idx = 1'sb0;
		store_candidate_age = 32'hffffffff;
		for (sq_candidate_scan = 0; sq_candidate_scan < 8; sq_candidate_scan = sq_candidate_scan + 1)
			if ((((sq_table[sq_candidate_scan][105] && sq_table[sq_candidate_scan][98]) && sq_table[sq_candidate_scan][33]) && !sq_table[sq_candidate_scan][32]) && (sq_table[sq_candidate_scan][31-:32] < store_candidate_age)) begin
				store_candidate_valid = 1'b1;
				store_candidate_idx = sq_candidate_scan[2:0];
				store_candidate_age = sq_table[sq_candidate_scan][31-:32];
			end
	end
	always @(*) begin
		if (_sv2v_0)
			;
		dcache_req_pkt = 1'sb0;
		if (load_req_candidate) begin
			dcache_req_pkt[77] = 1'b1;
			dcache_req_pkt[76-:2] = 2'h1;
			dcache_req_pkt[74-:32] = lq_table[load_candidate_idx][64-:32];
			dcache_req_pkt[10-:2] = lq_table[load_candidate_idx][68-:2];
			dcache_req_pkt[8] = lq_table[load_candidate_idx][66];
			dcache_req_pkt[7-:4] = lq_table[load_candidate_idx][72-:4];
			dcache_req_pkt[3-:4] = {{LSQ_IDX_W - LQ_IDX_W {1'b0}}, load_candidate_idx};
		end
		else if (!(!flush && load_candidate_valid) && store_candidate_valid) begin
			dcache_req_pkt[77] = 1'b1;
			dcache_req_pkt[76-:2] = 2'h2;
			dcache_req_pkt[74-:32] = sq_table[store_candidate_idx][97-:32];
			dcache_req_pkt[42-:32] = sq_table[store_candidate_idx][65-:32];
			dcache_req_pkt[10-:2] = sq_table[store_candidate_idx][100-:2];
			dcache_req_pkt[8] = 1'b0;
			dcache_req_pkt[7-:4] = sq_table[store_candidate_idx][104-:4];
			dcache_req_pkt[3-:4] = 8 + {{LSQ_IDX_W - SQ_IDX_W {1'b0}}, store_candidate_idx};
		end
	end
	always @(*) begin : sv2v_autoblock_11
		integer next_lq_scan;
		integer next_sq_scan;
		integer retire_scan;
		reg [2:0] retire_sq_idx;
		reg [31:0] retire_sq_age;
		reg retire_sq_found;
		if (_sv2v_0)
			;
		retire_scan = 0;
		retire_sq_idx = 1'sb0;
		retire_sq_age = 32'hffffffff;
		retire_sq_found = 1'b0;
		age_counter_n = age_counter;
		inflight_store_valid_n = inflight_store_valid;
		inflight_store_age_n = inflight_store_age;
		inflight_store_addr_n = inflight_store_addr;
		inflight_store_data_n = inflight_store_data;
		inflight_store_mem_size_n = inflight_store_mem_size;
		for (next_lq_scan = 0; next_lq_scan < 8; next_lq_scan = next_lq_scan + 1)
			lq_table_n[next_lq_scan] = lq_table[next_lq_scan];
		for (next_sq_scan = 0; next_sq_scan < 8; next_sq_scan = next_sq_scan + 1)
			sq_table_n[next_sq_scan] = sq_table[next_sq_scan];
		if (store_retire_en) begin
			retire_sq_idx = 1'sb0;
			retire_sq_age = 32'hffffffff;
			retire_sq_found = 1'b0;
			for (retire_scan = 0; retire_scan < 8; retire_scan = retire_scan + 1)
				if ((sq_table[retire_scan][105] && !sq_table[retire_scan][33]) && (!retire_sq_found || (sq_table[retire_scan][31-:32] < retire_sq_age))) begin
					retire_sq_found = 1'b1;
					retire_sq_idx = retire_scan[2:0];
					retire_sq_age = sq_table[retire_scan][31-:32];
				end
			if (retire_sq_found)
				sq_table_n[retire_sq_idx][33] = 1'b1;
		end
		if (ex_lsq_pkt[72] && !flush) begin
			if (ex_hits_lq && lq_table[ex_lq_idx][73]) begin
				lq_table_n[ex_lq_idx][65] = 1'b1;
				lq_table_n[ex_lq_idx][64-:32] = ex_lsq_pkt[63-:32];
			end
			else if (ex_hits_sq && sq_table[ex_sq_idx][105]) begin
				sq_table_n[ex_sq_idx][98] = 1'b1;
				sq_table_n[ex_sq_idx][97-:32] = ex_lsq_pkt[63-:32];
				sq_table_n[ex_sq_idx][65-:32] = ex_lsq_pkt[31-:32];
			end
		end
		if (lsq_dispatch_en) begin
			if (dispatch_pkt[8] && lq_free_valid) begin
				lq_table_n[lq_free_idx][73] = dispatch_pkt[9];
				lq_table_n[lq_free_idx][72-:4] = dispatch_pkt[6-:4];
				lq_table_n[lq_free_idx][68-:2] = dispatch_pkt[2-:2];
				lq_table_n[lq_free_idx][66] = dispatch_pkt[0];
				lq_table_n[lq_free_idx][65] = 1'b0;
				lq_table_n[lq_free_idx][64-:32] = 1'sb0;
				lq_table_n[lq_free_idx][32] = 1'b0;
				lq_table_n[lq_free_idx][31-:32] = age_counter;
				age_counter_n = age_counter + 1'b1;
			end
			else if (dispatch_pkt[7] && sq_free_valid) begin
				sq_table_n[sq_free_idx][105] = dispatch_pkt[9];
				sq_table_n[sq_free_idx][104-:4] = dispatch_pkt[6-:4];
				sq_table_n[sq_free_idx][100-:2] = dispatch_pkt[2-:2];
				sq_table_n[sq_free_idx][98] = 1'b0;
				sq_table_n[sq_free_idx][97-:32] = 1'sb0;
				sq_table_n[sq_free_idx][65-:32] = 1'sb0;
				sq_table_n[sq_free_idx][33] = 1'b0;
				sq_table_n[sq_free_idx][32] = 1'b0;
				sq_table_n[sq_free_idx][31-:32] = age_counter;
				age_counter_n = age_counter + 1'b1;
			end
		end
		if (valid_load_rsp)
			lq_table_n[rsp_lq_idx] = 1'sb0;
		if (forward_fire)
			lq_table_n[load_candidate_idx] = 1'sb0;
		else if ((request_fire && load_req_candidate) && !(valid_load_rsp && (rsp_lq_idx == load_candidate_idx)))
			lq_table_n[load_candidate_idx][32] = 1'b1;
		if (store_issue_fire)
			sq_table_n[store_candidate_idx] = 1'sb0;
		if ((inflight_store_valid && dcache_req_ready) && !store_issue_fire)
			inflight_store_valid_n = 1'b0;
		if (store_issue_fire) begin
			inflight_store_valid_n = 1'b1;
			inflight_store_age_n = sq_table[store_candidate_idx][31-:32];
			inflight_store_addr_n = sq_table[store_candidate_idx][97-:32];
			inflight_store_data_n = sq_table[store_candidate_idx][65-:32];
			inflight_store_mem_size_n = sq_table[store_candidate_idx][100-:2];
		end
	end
	always @(posedge clock) begin : sv2v_autoblock_12
		integer reset_lq_scan;
		integer reset_sq_scan;
		if (reset) begin
			age_counter <= 1'sb0;
			inflight_store_valid <= 1'b0;
			inflight_store_age <= 1'sb0;
			inflight_store_addr <= 1'sb0;
			inflight_store_data <= 1'sb0;
			inflight_store_mem_size <= 2'h2;
			for (reset_lq_scan = 0; reset_lq_scan < 8; reset_lq_scan = reset_lq_scan + 1)
				lq_table[reset_lq_scan] <= 1'sb0;
			for (reset_sq_scan = 0; reset_sq_scan < 8; reset_sq_scan = reset_sq_scan + 1)
				sq_table[reset_sq_scan] <= 1'sb0;
		end
		else if (flush) begin
			age_counter <= age_counter_n;
			inflight_store_valid <= inflight_store_valid_n;
			inflight_store_age <= inflight_store_age_n;
			inflight_store_addr <= inflight_store_addr_n;
			inflight_store_data <= inflight_store_data_n;
			inflight_store_mem_size <= inflight_store_mem_size_n;
			for (reset_lq_scan = 0; reset_lq_scan < 8; reset_lq_scan = reset_lq_scan + 1)
				lq_table[reset_lq_scan] <= 1'sb0;
			for (flush_scan = 0; flush_scan < 8; flush_scan = flush_scan + 1)
				if ((sq_table_n[flush_scan][105] && sq_table_n[flush_scan][33]) && !sq_table_n[flush_scan][32])
					sq_table[flush_scan] <= sq_table_n[flush_scan];
				else
					sq_table[flush_scan] <= 1'sb0;
		end
		else begin
			age_counter <= age_counter_n;
			inflight_store_valid <= inflight_store_valid_n;
			inflight_store_age <= inflight_store_age_n;
			inflight_store_addr <= inflight_store_addr_n;
			inflight_store_data <= inflight_store_data_n;
			inflight_store_mem_size <= inflight_store_mem_size_n;
			for (reset_lq_scan = 0; reset_lq_scan < 8; reset_lq_scan = reset_lq_scan + 1)
				lq_table[reset_lq_scan] <= lq_table_n[reset_lq_scan];
			for (reset_sq_scan = 0; reset_sq_scan < 8; reset_sq_scan = reset_sq_scan + 1)
				sq_table[reset_sq_scan] <= sq_table_n[reset_sq_scan];
		end
	end
	initial _sv2v_0 = 0;
endmodule
module fv_lsq_wrap (
	clock,
	reset,
	flush,
	sym_word_addr,
	lsq_dispatch_en,
	disp_is_load,
	disp_is_store,
	disp_rob_tag,
	disp_mem_size,
	disp_rd_unsigned,
	ex_valid,
	ex_lsq_idx,
	ex_rob_tag,
	ex_addr,
	ex_store_data,
	dcache_req_ready,
	dcache_same_cycle_hit,
	dcache_delayed_rsp_en,
	dcache_delayed_rsp_slot,
	dcache_other_load_data,
	store_retire_en,
	env_ok,
	p7_load_comp_unique_live,
	p7_byte_lane_exact,
	p_l3_no_store_dup_on_rsp,
	p2_h4_committed_store_flag,
	p_no_spec_store_to_dcache,
	p8_watched_store_not_lost,
	p8_bounded_drain_8,
	c_forward_overlap_two_stores,
	c_inflight_handover_load,
	c_flush_with_store_retire,
	c_store_during_load_rsp,
	c_tx1_handover_load,
	c_tx2a_two_stores_fwd,
	c_p8_blocked_then_drained,
	obs_load_comp_valid,
	obs_load_comp_tag,
	obs_load_comp_val,
	obs_load_via_fwd,
	obs_load_via_cache,
	obs_dc_accept_store,
	obs_dc_accept_load,
	obs_dc_req_addr,
	obs_dc_req_store_data,
	obs_dc_req_size,
	obs_dc_req_lsq_idx,
	obs_sq_has_committed,
	obs_sq_empty,
	obs_ref_mem_word,
	obs_golden_load_val,
	obs_tx1_handover_active,
	obs_older_overlap_cnt
);
	reg _sv2v_0;
	input wire clock;
	input wire reset;
	input wire flush;
	input wire [29:0] sym_word_addr;
	input wire lsq_dispatch_en;
	input wire disp_is_load;
	input wire disp_is_store;
	input wire [3:0] disp_rob_tag;
	input wire [1:0] disp_mem_size;
	input wire disp_rd_unsigned;
	input wire ex_valid;
	input wire [3:0] ex_lsq_idx;
	input wire [3:0] ex_rob_tag;
	input wire [31:0] ex_addr;
	input wire [31:0] ex_store_data;
	input wire dcache_req_ready;
	input wire dcache_same_cycle_hit;
	input wire dcache_delayed_rsp_en;
	input wire [2:0] dcache_delayed_rsp_slot;
	input wire [31:0] dcache_other_load_data;
	input wire store_retire_en;
	output wire env_ok;
	output wire p7_load_comp_unique_live;
	output wire p7_byte_lane_exact;
	output wire p_l3_no_store_dup_on_rsp;
	output wire p2_h4_committed_store_flag;
	output wire p_no_spec_store_to_dcache;
	output wire p8_watched_store_not_lost;
	output wire p8_bounded_drain_8;
	output wire c_forward_overlap_two_stores;
	output wire c_inflight_handover_load;
	output wire c_flush_with_store_retire;
	output wire c_store_during_load_rsp;
	output wire c_tx1_handover_load;
	output wire c_tx2a_two_stores_fwd;
	output wire c_p8_blocked_then_drained;
	output wire obs_load_comp_valid;
	output wire [3:0] obs_load_comp_tag;
	output wire [31:0] obs_load_comp_val;
	output wire obs_load_via_fwd;
	output wire obs_load_via_cache;
	output wire obs_dc_accept_store;
	output wire obs_dc_accept_load;
	output wire [31:0] obs_dc_req_addr;
	output wire [31:0] obs_dc_req_store_data;
	output wire [1:0] obs_dc_req_size;
	output wire [3:0] obs_dc_req_lsq_idx;
	output wire obs_sq_has_committed;
	output wire obs_sq_empty;
	output wire [31:0] obs_ref_mem_word;
	output wire [31:0] obs_golden_load_val;
	output wire obs_tx1_handover_active;
	output wire [3:0] obs_older_overlap_cnt;
	reg [9:0] dispatch_pkt;
	reg [72:0] ex_lsq_pkt;
	wire lq_full;
	wire sq_full;
	wire [3:0] dispatch_lq_idx;
	wire [3:0] dispatch_sq_idx;
	wire dcache_req_valid;
	wire [77:0] dcache_req_pkt;
	reg [40:0] dcache_rsp_pkt;
	wire load_complete_valid;
	wire [3:0] load_complete_tag;
	wire [31:0] load_complete_value;
	wire sq_empty;
	wire sq_has_committed_stores;
	always @(*) begin
		if (_sv2v_0)
			;
		dispatch_pkt = 1'sb0;
		dispatch_pkt[9] = lsq_dispatch_en;
		dispatch_pkt[8] = disp_is_load;
		dispatch_pkt[7] = disp_is_store;
		dispatch_pkt[6-:4] = disp_rob_tag;
		dispatch_pkt[2-:2] = disp_mem_size;
		dispatch_pkt[0] = disp_rd_unsigned;
		ex_lsq_pkt = 1'sb0;
		ex_lsq_pkt[72] = ex_valid;
		ex_lsq_pkt[71-:4] = ex_lsq_idx;
		ex_lsq_pkt[67-:4] = ex_rob_tag;
		ex_lsq_pkt[63-:32] = ex_addr;
		ex_lsq_pkt[31-:32] = ex_store_data;
	end
	LSQ dut(
		.clock(clock),
		.reset(reset),
		.flush(flush),
		.lsq_dispatch_en(lsq_dispatch_en),
		.dispatch_pkt(dispatch_pkt),
		.lq_full(lq_full),
		.sq_full(sq_full),
		.dispatch_lq_idx(dispatch_lq_idx),
		.dispatch_sq_idx(dispatch_sq_idx),
		.ex_lsq_pkt(ex_lsq_pkt),
		.dcache_req_ready(dcache_req_ready),
		.dcache_req_valid(dcache_req_valid),
		.dcache_req_pkt(dcache_req_pkt),
		.dcache_rsp_pkt(dcache_rsp_pkt),
		.load_complete_valid(load_complete_valid),
		.load_complete_tag(load_complete_tag),
		.load_complete_value(load_complete_value),
		.store_retire_en(store_retire_en),
		.store_retire_rob_tag(4'd0),
		.sq_empty(sq_empty),
		.sq_has_committed_stores(sq_has_committed_stores)
	);
	reg past_valid;
	reg [29:0] watched_word;
	reg [31:0] ref_mem_bytes;
	reg m_lq_valid [7:0];
	reg [3:0] m_lq_rob_tag [7:0];
	reg [1:0] m_lq_size [7:0];
	reg m_lq_unsigned [7:0];
	reg m_lq_addr_rdy [7:0];
	reg [31:0] m_lq_addr [7:0];
	reg [31:0] m_lq_age [7:0];
	reg m_lq_in_dc [7:0];
	reg [31:0] m_lq_dc_data [7:0];
	reg m_sq_valid [7:0];
	reg [3:0] m_sq_rob_tag [7:0];
	reg [1:0] m_sq_size [7:0];
	reg m_sq_addr_rdy [7:0];
	reg [31:0] m_sq_addr [7:0];
	reg [31:0] m_sq_data [7:0];
	reg m_sq_retired [7:0];
	reg [31:0] m_sq_age [7:0];
	reg [31:0] m_age_cnt;
	reg p8_watch_valid;
	reg [2:0] p8_watch_sq_idx;
	reg p8_watch_was_blocked;
	reg [3:0] p8_wait_rdy_cnt;
	reg tx1_handover_active;
	reg [31:0] tx1_store_age;
	reg [31:0] tx1_store_word;
	reg [3:0] tx1_store_bmask;
	reg [31:0] tx1_pre_mem_bytes;
	function automatic [31:0] ref_extract_word;
		input reg [31:0] wbytes;
		input reg [1:0] off;
		input reg [1:0] msz;
		input reg rd_u;
		reg [7:0] b;
		reg [15:0] h;
		begin
			b = wbytes[off * 8+:8];
			h = (off[1] ? {wbytes[24+:8], wbytes[16+:8]} : {wbytes[8+:8], wbytes[0+:8]});
			case (msz)
				2'h0: ref_extract_word = (rd_u ? {24'b000000000000000000000000, b} : {{24 {b[7]}}, b});
				2'h1: ref_extract_word = (rd_u ? {16'b0000000000000000, h} : {{16 {h[15]}}, h});
				default: ref_extract_word = {wbytes[24+:8], wbytes[16+:8], wbytes[8+:8], wbytes[0+:8]};
			endcase
		end
	endfunction
	function automatic [3:0] ref_bmask;
		input reg [1:0] off;
		input reg [1:0] msz;
		case (msz)
			2'h0: ref_bmask = 4'b0001 << off;
			2'h1: ref_bmask = (off[1] ? 4'b1100 : 4'b0011);
			default: ref_bmask = 4'b1111;
		endcase
	endfunction
	wire dc_accept = dcache_req_valid && dcache_req_ready;
	wire dc_accept_load = dc_accept && (dcache_req_pkt[76-:2] == 2'h1);
	wire dc_accept_store = dc_accept && (dcache_req_pkt[76-:2] == 2'h2);
	wire delayed_rsp_fire = dcache_delayed_rsp_en && m_lq_in_dc[dcache_delayed_rsp_slot];
	wire [2:0] dc_sq_idx = dcache_req_pkt[2:0];
	wire [31:0] dc_hit_load_val = (dcache_req_pkt[74:45] == watched_word ? ref_extract_word(ref_mem_bytes, dcache_req_pkt[44:43], dcache_req_pkt[10-:2], dcache_req_pkt[8]) : dcache_other_load_data);
	always @(*) begin
		if (_sv2v_0)
			;
		dcache_rsp_pkt = 1'sb0;
		if (delayed_rsp_fire) begin
			dcache_rsp_pkt[40] = 1'b1;
			dcache_rsp_pkt[39-:32] = m_lq_dc_data[dcache_delayed_rsp_slot];
			dcache_rsp_pkt[7-:4] = m_lq_rob_tag[dcache_delayed_rsp_slot];
			dcache_rsp_pkt[3-:4] = {1'b0, dcache_delayed_rsp_slot};
		end
		else if (dc_accept_load && dcache_same_cycle_hit) begin
			dcache_rsp_pkt[40] = 1'b1;
			dcache_rsp_pkt[39-:32] = dc_hit_load_val;
			dcache_rsp_pkt[7-:4] = dcache_req_pkt[7-:4];
			dcache_rsp_pkt[3-:4] = dcache_req_pkt[3-:4];
		end
	end
	reg m_has_unretired_sq;
	reg [2:0] m_oldest_unret_idx;
	reg [31:0] m_oldest_unret_age;
	reg m_has_committed_sq;
	always @(*) begin : sv2v_autoblock_1
		integer i;
		if (_sv2v_0)
			;
		i = 0;
		m_has_unretired_sq = 1'b0;
		m_oldest_unret_idx = 3'd0;
		m_oldest_unret_age = 32'hffffffff;
		m_has_committed_sq = 1'b0;
		for (i = 0; i < 8; i = i + 1)
			begin
				if (m_sq_valid[i] && !m_sq_retired[i]) begin
					if (!m_has_unretired_sq || (m_sq_age[i] < m_oldest_unret_age)) begin
						m_has_unretired_sq = 1'b1;
						m_oldest_unret_idx = i[2:0];
						m_oldest_unret_age = m_sq_age[i];
					end
				end
				if (m_sq_valid[i] && m_sq_retired[i])
					m_has_committed_sq = 1'b1;
			end
	end
	reg comp_lq_found;
	reg [3:0] comp_lq_cnt;
	reg [2:0] comp_lq_idx;
	reg [31:0] golden_bytes;
	reg [31:0] golden_byte_age [3:0];
	reg [3:0] golden_byte_from_sq;
	reg [3:0] older_overlap_store_cnt;
	reg [3:0] older_distinct_val_overlap_cnt;
	reg older_overlap_data_diff;
	reg [7:0] older_first_ovl_byte;
	always @(*) begin : sv2v_autoblock_2
		reg [3:0] sm;
		reg [3:0] lm;
		reg [31:0] sb;
		integer i;
		integer s;
		integer b;
		if (_sv2v_0)
			;
		sm = 4'b0000;
		lm = 4'b0000;
		sb = 1'sb0;
		i = 0;
		s = 0;
		b = 0;
		comp_lq_found = 1'b0;
		comp_lq_cnt = 4'd0;
		comp_lq_idx = 3'd0;
		older_overlap_store_cnt = 4'd0;
		older_distinct_val_overlap_cnt = 4'd0;
		older_overlap_data_diff = 1'b0;
		older_first_ovl_byte = 8'h00;
		if (load_complete_valid) begin
			for (i = 0; i < 8; i = i + 1)
				if (m_lq_valid[i] && (m_lq_rob_tag[i] == load_complete_tag)) begin
					comp_lq_cnt = comp_lq_cnt + 4'd1;
					if (!comp_lq_found) begin
						comp_lq_found = 1'b1;
						comp_lq_idx = i[2:0];
					end
				end
		end
		for (b = 0; b < 4; b = b + 1)
			begin
				golden_bytes[b * 8+:8] = ref_mem_bytes[b * 8+:8];
				golden_byte_age[b] = 32'd0;
				golden_byte_from_sq[b] = 1'b0;
			end
		if ((comp_lq_found && m_lq_addr_rdy[comp_lq_idx]) && (m_lq_addr[comp_lq_idx][31:2] == watched_word)) begin
			lm = ref_bmask(m_lq_addr[comp_lq_idx][1:0], m_lq_size[comp_lq_idx]);
			for (s = 0; s < 8; s = s + 1)
				begin
					sm = 4'b0000;
					sb = 1'sb0;
					if (((m_sq_valid[s] && m_sq_addr_rdy[s]) && (m_sq_age[s] < m_lq_age[comp_lq_idx])) && (m_sq_addr[s][31:2] == watched_word)) begin
						sm = ref_bmask(m_sq_addr[s][1:0], m_sq_size[s]);
						if ((sm & lm) != 4'b0000) begin
							if (older_overlap_store_cnt == 4'd0)
								older_first_ovl_byte = m_sq_data[s][7:0];
							else if (m_sq_data[s][7:0] != older_first_ovl_byte)
								older_overlap_data_diff = 1'b1;
							older_overlap_store_cnt = older_overlap_store_cnt + 4'd1;
							if ((m_sq_data[s][7:0] != 8'h00) && (m_sq_data[s][7:0] != 8'h44))
								older_distinct_val_overlap_cnt = older_distinct_val_overlap_cnt + 4'd1;
						end
						case (m_sq_size[s])
							2'h0: sb[m_sq_addr[s][1:0] * 8+:8] = m_sq_data[s][7:0];
							2'h1:
								if (m_sq_addr[s][1]) begin
									sb[16+:8] = m_sq_data[s][7:0];
									sb[24+:8] = m_sq_data[s][15:8];
								end
								else begin
									sb[0+:8] = m_sq_data[s][7:0];
									sb[8+:8] = m_sq_data[s][15:8];
								end
							default: begin
								sb[0+:8] = m_sq_data[s][7:0];
								sb[8+:8] = m_sq_data[s][15:8];
								sb[16+:8] = m_sq_data[s][23:16];
								sb[24+:8] = m_sq_data[s][31:24];
							end
						endcase
						for (b = 0; b < 4; b = b + 1)
							if (sm[b] && (!golden_byte_from_sq[b] || (m_sq_age[s] > golden_byte_age[b]))) begin
								golden_byte_from_sq[b] = 1'b1;
								golden_byte_age[b] = m_sq_age[s];
								golden_bytes[b * 8+:8] = sb[b * 8+:8];
							end
					end
				end
		end
	end
	wire [31:0] golden_load_val = ref_extract_word(golden_bytes, m_lq_addr[comp_lq_idx][1:0], m_lq_size[comp_lq_idx], m_lq_unsigned[comp_lq_idx]);
	reg rob_tag_in_use;
	always @(*) begin : sv2v_autoblock_3
		integer i;
		if (_sv2v_0)
			;
		i = 0;
		rob_tag_in_use = 1'b0;
		for (i = 0; i < 8; i = i + 1)
			begin
				if (m_lq_valid[i] && (m_lq_rob_tag[i] == disp_rob_tag))
					rob_tag_in_use = 1'b1;
				if ((m_sq_valid[i] && !m_sq_retired[i]) && (m_sq_rob_tag[i] == disp_rob_tag))
					rob_tag_in_use = 1'b1;
			end
	end
	wire disp_legal = !lsq_dispatch_en || ((((((disp_is_load ^ disp_is_store) && !lq_full) && !sq_full) && !flush) && !rob_tag_in_use) && (((disp_mem_size == 2'h0) || (disp_mem_size == 2'h1)) || (disp_mem_size == 2'h2)));
	wire ex_aligned = (ex_lsq_idx < 4'd8 ? ((m_lq_size[ex_lsq_idx[2:0]] == 2'h0) || ((m_lq_size[ex_lsq_idx[2:0]] == 2'h1) && (ex_addr[0] == 1'b0))) || ((m_lq_size[ex_lsq_idx[2:0]] == 2'h2) && (ex_addr[1:0] == 2'b00)) : ((m_sq_size[ex_lsq_idx[2:0]] == 2'h0) || ((m_sq_size[ex_lsq_idx[2:0]] == 2'h1) && (ex_addr[0] == 1'b0))) || ((m_sq_size[ex_lsq_idx[2:0]] == 2'h2) && (ex_addr[1:0] == 2'b00)));
	wire ex_legal = !ex_valid || (ex_aligned && (((((ex_lsq_idx < 4'd8) && m_lq_valid[ex_lsq_idx[2:0]]) && !m_lq_addr_rdy[ex_lsq_idx[2:0]]) && (m_lq_rob_tag[ex_lsq_idx[2:0]] == ex_rob_tag)) || ((((ex_lsq_idx >= 4'd8) && m_sq_valid[ex_lsq_idx[2:0]]) && !m_sq_addr_rdy[ex_lsq_idx[2:0]]) && (m_sq_rob_tag[ex_lsq_idx[2:0]] == ex_rob_tag))));
	reg has_older_lq_than_retire_sq;
	always @(*) begin : sv2v_autoblock_4
		integer i;
		if (_sv2v_0)
			;
		i = 0;
		has_older_lq_than_retire_sq = 1'b0;
		if (m_has_unretired_sq) begin
			for (i = 0; i < 8; i = i + 1)
				if (m_lq_valid[i] && (m_lq_age[i] < m_sq_age[m_oldest_unret_idx]))
					has_older_lq_than_retire_sq = 1'b1;
		end
	end
	wire retire_legal = !store_retire_en || ((m_has_unretired_sq && m_sq_addr_rdy[m_oldest_unret_idx]) && !has_older_lq_than_retire_sq);
	wire dc_protocol_legal = !(((delayed_rsp_fire && dcache_req_valid) && (dcache_req_pkt[76-:2] == 2'h1)) && dcache_req_ready);
	assign env_ok = ((disp_legal && ex_legal) && retire_legal) && dc_protocol_legal;
	wire dup_store_sent = dc_accept_store && !m_sq_valid[dc_sq_idx];
	wire spec_store_sent = (dc_accept_store && m_sq_valid[dc_sq_idx]) && !m_sq_retired[dc_sq_idx];
	reg [31:0] next_ref_mem_bytes;
	always @(*) begin
		if (_sv2v_0)
			;
		next_ref_mem_bytes = ref_mem_bytes;
		if (dc_accept_store && (dcache_req_pkt[74:45] == watched_word))
			case (dcache_req_pkt[10-:2])
				2'h0: next_ref_mem_bytes[dcache_req_pkt[44:43] * 8+:8] = dcache_req_pkt[18:11];
				2'h1:
					if (dcache_req_pkt[44]) begin
						next_ref_mem_bytes[16+:8] = dcache_req_pkt[18:11];
						next_ref_mem_bytes[24+:8] = dcache_req_pkt[26:19];
					end
					else begin
						next_ref_mem_bytes[0+:8] = dcache_req_pkt[18:11];
						next_ref_mem_bytes[8+:8] = dcache_req_pkt[26:19];
					end
				default: begin
					next_ref_mem_bytes[0+:8] = dcache_req_pkt[18:11];
					next_ref_mem_bytes[8+:8] = dcache_req_pkt[26:19];
					next_ref_mem_bytes[16+:8] = dcache_req_pkt[34:27];
					next_ref_mem_bytes[24+:8] = dcache_req_pkt[42:35];
				end
			endcase
	end
	wire sq_drain_slot_open = (dcache_req_ready && !(dcache_req_valid && (dcache_req_pkt[76-:2] == 2'h1))) && !(load_complete_valid && !dcache_rsp_pkt[40]);
	always @(posedge clock)
		if (reset) begin
			past_valid <= 1'b0;
			watched_word <= sym_word_addr;
			ref_mem_bytes <= 32'h11223344;
			m_age_cnt <= 32'd0;
			p8_watch_valid <= 1'b0;
			p8_watch_sq_idx <= 3'd0;
			p8_watch_was_blocked <= 1'b0;
			p8_wait_rdy_cnt <= 4'd0;
			tx1_handover_active <= 1'b0;
			tx1_store_age <= 32'd0;
			tx1_store_word <= 32'd0;
			tx1_store_bmask <= 4'b0000;
			tx1_pre_mem_bytes <= 32'h11223344;
			begin : sv2v_autoblock_5
				reg signed [31:0] i;
				for (i = 0; i < 8; i = i + 1)
					begin
						m_lq_valid[i] <= 1'b0;
						m_lq_rob_tag[i] <= 4'd0;
						m_lq_size[i] <= 2'h2;
						m_lq_unsigned[i] <= 1'b0;
						m_lq_addr_rdy[i] <= 1'b0;
						m_lq_addr[i] <= 32'd0;
						m_lq_age[i] <= 32'd0;
						m_lq_in_dc[i] <= 1'b0;
						m_lq_dc_data[i] <= 32'd0;
						m_sq_valid[i] <= 1'b0;
						m_sq_rob_tag[i] <= 4'd0;
						m_sq_size[i] <= 2'h2;
						m_sq_addr_rdy[i] <= 1'b0;
						m_sq_addr[i] <= 32'd0;
						m_sq_data[i] <= 32'd0;
						m_sq_retired[i] <= 1'b0;
						m_sq_age[i] <= 32'd0;
					end
			end
		end
		else begin
			past_valid <= 1'b1;
			if (store_retire_en && m_has_unretired_sq) begin
				m_sq_retired[m_oldest_unret_idx] <= 1'b1;
				if (!p8_watch_valid) begin
					p8_watch_valid <= 1'b1;
					p8_watch_sq_idx <= m_oldest_unret_idx;
					p8_watch_was_blocked <= 1'b0;
					p8_wait_rdy_cnt <= 4'd0;
				end
			end
			if (ex_valid && !flush) begin
				if (ex_lsq_idx < 4'd8) begin
					m_lq_addr_rdy[ex_lsq_idx[2:0]] <= 1'b1;
					m_lq_addr[ex_lsq_idx[2:0]] <= ex_addr;
				end
				else begin
					m_sq_addr_rdy[ex_lsq_idx[2:0]] <= 1'b1;
					m_sq_addr[ex_lsq_idx[2:0]] <= ex_addr;
					m_sq_data[ex_lsq_idx[2:0]] <= ex_store_data;
				end
			end
			if (lsq_dispatch_en && !flush) begin
				if (disp_is_load) begin
					m_lq_valid[dispatch_lq_idx[2:0]] <= 1'b1;
					m_lq_rob_tag[dispatch_lq_idx[2:0]] <= disp_rob_tag;
					m_lq_size[dispatch_lq_idx[2:0]] <= disp_mem_size;
					m_lq_unsigned[dispatch_lq_idx[2:0]] <= disp_rd_unsigned;
					m_lq_addr_rdy[dispatch_lq_idx[2:0]] <= 1'b0;
					m_lq_age[dispatch_lq_idx[2:0]] <= m_age_cnt;
					m_lq_in_dc[dispatch_lq_idx[2:0]] <= 1'b0;
					m_age_cnt <= m_age_cnt + 32'd1;
				end
				else if (disp_is_store) begin
					m_sq_valid[dispatch_sq_idx[2:0]] <= 1'b1;
					m_sq_rob_tag[dispatch_sq_idx[2:0]] <= disp_rob_tag;
					m_sq_size[dispatch_sq_idx[2:0]] <= disp_mem_size;
					m_sq_addr_rdy[dispatch_sq_idx[2:0]] <= 1'b0;
					m_sq_retired[dispatch_sq_idx[2:0]] <= 1'b0;
					m_sq_age[dispatch_sq_idx[2:0]] <= m_age_cnt;
					m_age_cnt <= m_age_cnt + 32'd1;
				end
			end
			if (dc_accept_store) begin
				ref_mem_bytes <= next_ref_mem_bytes;
				m_sq_valid[dc_sq_idx] <= 1'b0;
				if ((dcache_req_pkt[74:45] == watched_word) && (next_ref_mem_bytes != ref_mem_bytes)) begin
					tx1_handover_active <= 1'b1;
					tx1_store_age <= m_sq_age[dc_sq_idx];
					tx1_store_word <= {next_ref_mem_bytes[24+:8], next_ref_mem_bytes[16+:8], next_ref_mem_bytes[8+:8], next_ref_mem_bytes[0+:8]};
					tx1_store_bmask <= ref_bmask(dcache_req_pkt[44:43], dcache_req_pkt[10-:2]);
					tx1_pre_mem_bytes <= ref_mem_bytes;
				end
			end
			else if (tx1_handover_active && dcache_req_ready)
				tx1_handover_active <= 1'b0;
			if (p8_watch_valid) begin
				if (dc_accept_store && (dc_sq_idx == p8_watch_sq_idx))
					p8_watch_valid <= 1'b0;
				else begin
					if (!dcache_req_ready)
						p8_watch_was_blocked <= 1'b1;
					if (sq_drain_slot_open && (p8_wait_rdy_cnt < 4'd15))
						p8_wait_rdy_cnt <= p8_wait_rdy_cnt + 4'd1;
				end
			end
			if ((dc_accept_load && !dcache_same_cycle_hit) && !delayed_rsp_fire) begin
				m_lq_in_dc[dcache_req_pkt[2:0]] <= 1'b1;
				m_lq_dc_data[dcache_req_pkt[2:0]] <= dc_hit_load_val;
			end
			if (delayed_rsp_fire)
				m_lq_in_dc[dcache_delayed_rsp_slot] <= 1'b0;
			if (load_complete_valid && comp_lq_found) begin
				m_lq_valid[comp_lq_idx] <= 1'b0;
				m_lq_in_dc[comp_lq_idx] <= 1'b0;
			end
			if (flush) begin : sv2v_autoblock_6
				reg signed [31:0] i;
				for (i = 0; i < 8; i = i + 1)
					begin
						m_lq_valid[i] <= 1'b0;
						m_lq_in_dc[i] <= 1'b0;
						if (!((m_sq_valid[i] && (m_sq_retired[i] || ((store_retire_en && m_has_unretired_sq) && (i[2:0] == m_oldest_unret_idx)))) && !(dc_accept_store && (i[2:0] == dc_sq_idx))))
							m_sq_valid[i] <= 1'b0;
					end
			end
		end
	assign p7_load_comp_unique_live = (!past_valid || !load_complete_valid) || ((comp_lq_cnt == 4'd1) && m_lq_addr_rdy[comp_lq_idx]);
	assign p7_byte_lane_exact = (((!past_valid || !load_complete_valid) || (comp_lq_cnt != 4'd1)) || (m_lq_addr[comp_lq_idx][31:2] != watched_word)) || (load_complete_value == golden_load_val);
	assign p_l3_no_store_dup_on_rsp = !past_valid || !dup_store_sent;
	assign p_no_spec_store_to_dcache = !past_valid || !spec_store_sent;
	assign p2_h4_committed_store_flag = !past_valid || (sq_has_committed_stores == m_has_committed_sq);
	assign p8_watched_store_not_lost = (!past_valid || !p8_watch_valid) || sq_has_committed_stores;
	assign p8_bounded_drain_8 = (!past_valid || !p8_watch_valid) || (p8_wait_rdy_cnt < 4'd8);
	assign c_forward_overlap_two_stores = ((((past_valid && load_complete_valid) && (comp_lq_cnt == 4'd1)) && (m_lq_addr[comp_lq_idx][31:2] == watched_word)) && !dcache_rsp_pkt[40]) && (golden_byte_from_sq != 4'b0000);
	assign c_inflight_handover_load = past_valid && dc_accept_store;
	assign c_flush_with_store_retire = ((past_valid && flush) && store_retire_en) && m_has_unretired_sq;
	assign c_store_during_load_rsp = (past_valid && delayed_rsp_fire) && dc_accept_store;
	wire [31:0] tx1_pre_load_val = ref_extract_word(tx1_pre_mem_bytes, m_lq_addr[comp_lq_idx][1:0], m_lq_size[comp_lq_idx], m_lq_unsigned[comp_lq_idx]);
	wire [31:0] cur_mem_load_val = ref_extract_word(ref_mem_bytes, m_lq_addr[comp_lq_idx][1:0], m_lq_size[comp_lq_idx], m_lq_unsigned[comp_lq_idx]);
	assign c_tx1_handover_load = (((((((past_valid && tx1_handover_active) && load_complete_valid) && (comp_lq_cnt == 4'd1)) && (m_lq_addr[comp_lq_idx][31:2] == watched_word)) && (m_lq_age[comp_lq_idx] > tx1_store_age)) && ((ref_bmask(m_lq_addr[comp_lq_idx][1:0], m_lq_size[comp_lq_idx]) & tx1_store_bmask) != 4'b0000)) && (load_complete_value == golden_load_val)) && (load_complete_value != tx1_pre_load_val);
	assign c_tx2a_two_stores_fwd = ((((((((past_valid && load_complete_valid) && (comp_lq_cnt == 4'd1)) && (m_lq_addr[comp_lq_idx][31:2] == watched_word)) && !dcache_rsp_pkt[40]) && (older_overlap_store_cnt >= 4'd2)) && older_overlap_data_diff) && (older_distinct_val_overlap_cnt >= 4'd2)) && (load_complete_value == golden_load_val)) && (load_complete_value != cur_mem_load_val);
	assign c_p8_blocked_then_drained = (((past_valid && p8_watch_valid) && p8_watch_was_blocked) && dc_accept_store) && (dc_sq_idx == p8_watch_sq_idx);
	assign obs_load_comp_valid = load_complete_valid;
	assign obs_load_comp_tag = load_complete_tag;
	assign obs_load_comp_val = load_complete_value;
	assign obs_load_via_fwd = load_complete_valid && !dcache_rsp_pkt[40];
	assign obs_load_via_cache = load_complete_valid && dcache_rsp_pkt[40];
	assign obs_dc_accept_store = dc_accept_store;
	assign obs_dc_accept_load = dc_accept_load;
	assign obs_dc_req_addr = dcache_req_pkt[74-:32];
	assign obs_dc_req_store_data = dcache_req_pkt[42-:32];
	assign obs_dc_req_size = dcache_req_pkt[10-:2];
	assign obs_dc_req_lsq_idx = dcache_req_pkt[3-:4];
	assign obs_sq_has_committed = sq_has_committed_stores;
	assign obs_sq_empty = sq_empty;
	assign obs_ref_mem_word = {ref_mem_bytes[24+:8], ref_mem_bytes[16+:8], ref_mem_bytes[8+:8], ref_mem_bytes[0+:8]};
	assign obs_golden_load_val = golden_load_val;
	assign obs_tx1_handover_active = tx1_handover_active;
	assign obs_older_overlap_cnt = older_overlap_store_cnt;
	initial _sv2v_0 = 0;
endmodule
