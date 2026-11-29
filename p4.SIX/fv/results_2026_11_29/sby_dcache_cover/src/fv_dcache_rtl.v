module victim_cache (
	clock,
	reset,
	lookup_en,
	lookup_key,
	lookup_hit,
	lookup_data,
	lookup_idx,
	remove_en,
	remove_idx,
	insert_en,
	insert_key,
	insert_data
);
	reg _sv2v_0;
	input wire clock;
	input wire reset;
	input wire lookup_en;
	input wire [12:0] lookup_key;
	output wire lookup_hit;
	output wire [63:0] lookup_data;
	output reg [1:0] lookup_idx;
	input wire remove_en;
	input wire [1:0] remove_idx;
	input wire insert_en;
	input wire [12:0] insert_key;
	input wire [63:0] insert_data;
	reg [311:0] entries;
	reg [3:0] hit_vec;
	always @(*) begin
		if (_sv2v_0)
			;
		begin : sv2v_autoblock_1
			reg signed [31:0] i;
			for (i = 0; i < 4; i = i + 1)
				hit_vec[i] = (lookup_en && entries[i * 78]) && (entries[(i * 78) + 13-:13] == lookup_key);
		end
	end
	always @(*) begin
		if (_sv2v_0)
			;
		lookup_idx = 1'sb0;
		begin : sv2v_autoblock_2
			reg signed [31:0] i;
			for (i = 0; i < 4; i = i + 1)
				if (hit_vec[i])
					lookup_idx = i[1:0];
		end
	end
	assign lookup_hit = |hit_vec;
	assign lookup_data = entries[(lookup_idx * 78) + 77-:64];
	reg [1:0] wr_ptr;
	reg [3:0] dup_vec;
	always @(*) begin
		if (_sv2v_0)
			;
		begin : sv2v_autoblock_3
			reg signed [31:0] i;
			for (i = 0; i < 4; i = i + 1)
				dup_vec[i] = (insert_en && entries[i * 78]) && (entries[(i * 78) + 13-:13] == insert_key);
		end
	end
	always @(posedge clock)
		if (reset) begin
			begin : sv2v_autoblock_4
				reg signed [31:0] i;
				for (i = 0; i < 4; i = i + 1)
					entries[i * 78+:78] <= 1'sb0;
			end
			wr_ptr <= 1'sb0;
		end
		else begin
			if (remove_en)
				entries[remove_idx * 78] <= 1'b0;
			begin : sv2v_autoblock_5
				reg signed [31:0] i;
				for (i = 0; i < 4; i = i + 1)
					if (dup_vec[i])
						entries[i * 78] <= 1'b0;
			end
			if (insert_en) begin
				entries[(wr_ptr * 78) + 77-:64] <= insert_data;
				entries[(wr_ptr * 78) + 13-:13] <= insert_key;
				entries[wr_ptr * 78] <= 1'b1;
				wr_ptr <= wr_ptr + 1'b1;
			end
		end
	initial _sv2v_0 = 0;
endmodule
module dcache (
	clock,
	reset,
	flush,
	req_valid,
	req,
	req_ready,
	rsp,
	Dmem2proc_response,
	Dmem2proc_data,
	Dmem2proc_tag,
	proc2Dmem_command,
	proc2Dmem_addr,
	proc2Dmem_data,
	store_pending
);
	reg _sv2v_0;
	input wire clock;
	input wire reset;
	input wire flush;
	input wire req_valid;
	input wire [77:0] req;
	output reg req_ready;
	output reg [40:0] rsp;
	input wire [3:0] Dmem2proc_response;
	input wire [63:0] Dmem2proc_data;
	input wire [3:0] Dmem2proc_tag;
	output reg [1:0] proc2Dmem_command;
	output reg [31:0] proc2Dmem_addr;
	output reg [63:0] proc2Dmem_data;
	output wire store_pending;
	reg [2367:0] dcache_data;
	reg [15:0] lru;
	reg [651:0] mshr;
	wire [8:0] req_tag;
	wire [3:0] req_index;
	assign {req_tag, req_index} = req[58:46];
	wire request_active;
	assign request_active = req_valid && req[77];
	wire [1:0] req_hit_way;
	wire req_hit;
	wire [0:0] req_hit_idx;
	genvar _gv_gw_1;
	generate
		for (_gv_gw_1 = 0; _gv_gw_1 < 2; _gv_gw_1 = _gv_gw_1 + 1) begin : gen_hit
			localparam gw = _gv_gw_1;
			assign req_hit_way[gw] = dcache_data[((req_index * 2) + gw) * 74] && (dcache_data[(((req_index * 2) + gw) * 74) + 9-:9] == req_tag);
		end
	endgenerate
	assign req_hit = |req_hit_way;
	assign req_hit_idx = req_hit_way[1];
	reg [0:0] victim_way;
	always @(*) begin
		if (_sv2v_0)
			;
		if (!dcache_data[(req_index * 2) * 74])
			victim_way = 1'b0;
		else if (!dcache_data[((req_index * 2) + 1) * 74])
			victim_way = 1'b1;
		else
			victim_way = lru[req_index];
	end
	wire victim_way_was_valid;
	assign victim_way_was_valid = dcache_data[((req_index * 2) + victim_way) * 74];
	function automatic [31:0] extract_load_data;
		input reg [63:0] line;
		input reg [31:0] addr;
		input reg [1:0] mem_size;
		input reg rd_unsigned;
		reg [63:0] c;
		reg [31:0] data_out;
		begin
			c = line;
			data_out = 1'sb0;
			case (mem_size)
				2'h0: begin
					data_out[7:0] = c[0 + (addr[2:0] * 8)+:8];
					if (!rd_unsigned)
						data_out[31:8] = {24 {c[0 + ((addr[2:0] * 8) + 7)]}};
				end
				2'h1: begin
					data_out[15:0] = c[0 + (addr[2:1] * 16)+:16];
					if (!rd_unsigned)
						data_out[31:16] = {16 {c[0 + ((addr[2:1] * 16) + 15)]}};
				end
				default: data_out = c[0 + (addr[2] * 32)+:32];
			endcase
			extract_load_data = data_out;
		end
	endfunction
	function automatic [63:0] merge_store_data;
		input reg [63:0] line;
		input reg [31:0] addr;
		input reg [31:0] store_data;
		input reg [1:0] mem_size;
		reg [63:0] c;
		begin
			c = line;
			case (mem_size)
				2'h0: c[0 + (addr[2:0] * 8)+:8] = store_data[7:0];
				2'h1: c[0 + (addr[2:1] * 16)+:16] = store_data[15:0];
				default: c[0 + (addr[2] * 32)+:32] = store_data[31:0];
			endcase
			merge_store_data = c;
		end
	endfunction
	wire vc_lookup_hit;
	wire [63:0] vc_lookup_data;
	wire [1:0] vc_lookup_idx;
	reg vc_remove_en;
	reg [1:0] vc_remove_idx;
	reg vc_insert_en;
	reg [12:0] vc_insert_key;
	reg [63:0] vc_insert_data;
	victim_cache vc(
		.clock(clock),
		.reset(reset),
		.lookup_en(request_active),
		.lookup_key({req_tag, req_index}),
		.lookup_hit(vc_lookup_hit),
		.lookup_data(vc_lookup_data),
		.lookup_idx(vc_lookup_idx),
		.remove_en(vc_remove_en),
		.remove_idx(vc_remove_idx),
		.insert_en(vc_insert_en),
		.insert_key(vc_insert_key),
		.insert_data(vc_insert_data)
	);
	wire [63:0] merged_hit_store_line;
	assign merged_hit_store_line = merge_store_data(dcache_data[(((req_index * 2) + req_hit_idx) * 74) + 73-:64], req[74-:32], req[42-:32], req[10-:2]);
	wire [63:0] merged_vc_store_line;
	assign merged_vc_store_line = merge_store_data(vc_lookup_data, req[74-:32], req[42-:32], req[10-:2]);
	reg mshr_has_free;
	reg [1:0] mshr_free_idx;
	always @(*) begin
		if (_sv2v_0)
			;
		mshr_has_free = 1'b0;
		mshr_free_idx = 1'sb0;
		begin : sv2v_autoblock_1
			reg signed [31:0] i;
			for (i = 0; i < 4; i = i + 1)
				if (!mshr_has_free && (mshr[(i * 163) + 162-:2] == 2'd0)) begin
					mshr_has_free = 1'b1;
					mshr_free_idx = i[1:0];
				end
		end
	end
	reg mshr_inflight_line_conflict;
	always @(*) begin
		if (_sv2v_0)
			;
		mshr_inflight_line_conflict = 1'b0;
		begin : sv2v_autoblock_2
			reg signed [31:0] i;
			for (i = 0; i < 4; i = i + 1)
				if (((mshr[(i * 163) + 162-:2] != 2'd0) && (mshr[(i * 163) + 156-:9] == req_tag)) && (mshr[(i * 163) + 147-:4] == req_index))
					mshr_inflight_line_conflict = 1'b1;
		end
	end
	reg mshr_drive_bus;
	reg [1:0] mshr_drive_idx;
	reg [1:0] mshr_drive_cmd;
	always @(*) begin
		if (_sv2v_0)
			;
		mshr_drive_bus = 1'b0;
		mshr_drive_idx = 1'sb0;
		mshr_drive_cmd = 2'h0;
		begin : sv2v_autoblock_3
			reg signed [31:0] i;
			for (i = 0; i < 4; i = i + 1)
				if (!mshr_drive_bus && (mshr[(i * 163) + 162-:2] == 2'd3)) begin
					mshr_drive_bus = 1'b1;
					mshr_drive_idx = i[1:0];
					mshr_drive_cmd = 2'h2;
				end
		end
		begin : sv2v_autoblock_4
			reg signed [31:0] i;
			for (i = 0; i < 4; i = i + 1)
				if (!mshr_drive_bus && (mshr[(i * 163) + 162-:2] == 2'd1)) begin
					mshr_drive_bus = 1'b1;
					mshr_drive_idx = i[1:0];
					mshr_drive_cmd = 2'h1;
				end
		end
	end
	reg mshr_resp_match;
	reg [1:0] mshr_resp_idx;
	always @(*) begin
		if (_sv2v_0)
			;
		mshr_resp_match = 1'b0;
		mshr_resp_idx = 1'sb0;
		if (Dmem2proc_tag != 4'b0000) begin : sv2v_autoblock_5
			reg signed [31:0] i;
			for (i = 0; i < 4; i = i + 1)
				if ((!mshr_resp_match && (mshr[(i * 163) + 162-:2] == 2'd2)) && (mshr[(i * 163) + 160-:4] == Dmem2proc_tag)) begin
					mshr_resp_match = 1'b1;
					mshr_resp_idx = i[1:0];
				end
		end
	end
	wire mshr_resp_to_lsq;
	assign mshr_resp_to_lsq = (mshr_resp_match && !mshr[(mshr_resp_idx * 163) + 64]) && (mshr[(mshr_resp_idx * 163) + 141-:2] == 2'h1);
	wire mshr_resp_set_conflict;
	assign mshr_resp_set_conflict = mshr_resp_match && (mshr[(mshr_resp_idx * 163) + 147-:4] == req_index);
	wire [63:0] mshr_resp_merged_store;
	assign mshr_resp_merged_store = merge_store_data(Dmem2proc_data, mshr[(mshr_resp_idx * 163) + 139-:32], mshr[(mshr_resp_idx * 163) + 107-:32], mshr[(mshr_resp_idx * 163) + 75-:2]);
	wire store_hit_can_fire_now;
	assign store_hit_can_fire_now = !mshr_drive_bus;
	always @(*) begin
		if (_sv2v_0)
			;
		if (!request_active)
			req_ready = 1'b1;
		else if (mshr_resp_set_conflict)
			req_ready = 1'b0;
		else if (req[76-:2] == 2'h1) begin
			if (flush || mshr_resp_to_lsq)
				req_ready = 1'b0;
			else if (req_hit)
				req_ready = 1'b1;
			else if (vc_lookup_hit)
				req_ready = 1'b1;
			else
				req_ready = mshr_has_free && !mshr_inflight_line_conflict;
		end
		else if (req[76-:2] == 2'h2) begin
			if (req_hit)
				req_ready = (store_hit_can_fire_now && mshr_has_free) && !mshr_inflight_line_conflict;
			else if (vc_lookup_hit)
				req_ready = (store_hit_can_fire_now && mshr_has_free) && !mshr_inflight_line_conflict;
			else
				req_ready = (mshr_has_free && !mshr_inflight_line_conflict) && store_hit_can_fire_now;
		end
		else
			req_ready = 1'b1;
	end
	wire request_fire;
	assign request_fire = request_active && req_ready;
	wire vc_swap_fire;
	assign vc_swap_fire = ((request_fire && !req_hit) && vc_lookup_hit) && ((req[76-:2] == 2'h1) || (req[76-:2] == 2'h2));
	wire store_hit_fires_bus_now;
	assign store_hit_fires_bus_now = (request_fire && (req[76-:2] == 2'h2)) && (req_hit || vc_lookup_hit);
	always @(*) begin
		if (_sv2v_0)
			;
		proc2Dmem_command = 2'h0;
		proc2Dmem_addr = 1'sb0;
		proc2Dmem_data = 1'sb0;
		if (mshr_drive_bus) begin
			proc2Dmem_command = mshr_drive_cmd;
			proc2Dmem_addr = {16'b0000000000000000, mshr[(mshr_drive_idx * 163) + 156-:9], mshr[(mshr_drive_idx * 163) + 147-:4], 3'b000};
			proc2Dmem_data = mshr[(mshr_drive_idx * 163) + 63-:64];
		end
		else if (store_hit_fires_bus_now) begin
			proc2Dmem_command = 2'h2;
			proc2Dmem_addr = {req[74:46], 3'b000};
			proc2Dmem_data = (req_hit ? merged_hit_store_line : merged_vc_store_line);
		end
	end
	reg mshr_any_store_pending;
	always @(*) begin
		if (_sv2v_0)
			;
		mshr_any_store_pending = 1'b0;
		begin : sv2v_autoblock_6
			reg signed [31:0] i;
			for (i = 0; i < 4; i = i + 1)
				if ((mshr[(i * 163) + 162-:2] != 2'd0) && mshr[(i * 163) + 64])
					mshr_any_store_pending = 1'b1;
		end
	end
	assign store_pending = mshr_any_store_pending;
	always @(*) begin
		if (_sv2v_0)
			;
		rsp = 1'sb0;
		if ((request_fire && (req[76-:2] == 2'h1)) && req_hit) begin
			rsp[40] = 1'b1;
			rsp[39-:32] = extract_load_data(dcache_data[(((req_index * 2) + req_hit_idx) * 74) + 73-:64], req[74-:32], req[10-:2], req[8]);
			rsp[7-:4] = req[7-:4];
			rsp[3-:4] = req[3-:4];
		end
		else if (vc_swap_fire && (req[76-:2] == 2'h1)) begin
			rsp[40] = 1'b1;
			rsp[39-:32] = extract_load_data(vc_lookup_data, req[74-:32], req[10-:2], req[8]);
			rsp[7-:4] = req[7-:4];
			rsp[3-:4] = req[3-:4];
		end
		else if ((mshr_resp_match && !mshr[(mshr_resp_idx * 163) + 64]) && (mshr[(mshr_resp_idx * 163) + 141-:2] == 2'h1)) begin
			rsp[40] = 1'b1;
			rsp[39-:32] = extract_load_data(Dmem2proc_data, mshr[(mshr_resp_idx * 163) + 139-:32], mshr[(mshr_resp_idx * 163) + 75-:2], mshr[(mshr_resp_idx * 163) + 73]);
			rsp[7-:4] = mshr[(mshr_resp_idx * 163) + 72-:4];
			rsp[3-:4] = mshr[(mshr_resp_idx * 163) + 68-:4];
		end
	end
	wire mshr_refill_overwrites_valid_line;
	assign mshr_refill_overwrites_valid_line = mshr_resp_match && dcache_data[((mshr[(mshr_resp_idx * 163) + 147-:4] * 2) + mshr[(mshr_resp_idx * 163) + 143]) * 74];
	always @(*) begin
		if (_sv2v_0)
			;
		vc_remove_en = 1'b0;
		vc_remove_idx = 1'sb0;
		vc_insert_en = 1'b0;
		vc_insert_key = 1'sb0;
		vc_insert_data = 1'sb0;
		if (vc_swap_fire) begin
			vc_remove_en = 1'b1;
			vc_remove_idx = vc_lookup_idx;
			if (victim_way_was_valid) begin
				vc_insert_en = 1'b1;
				vc_insert_key = {dcache_data[(((req_index * 2) + victim_way) * 74) + 9-:9], req_index};
				vc_insert_data = dcache_data[(((req_index * 2) + victim_way) * 74) + 73-:64];
			end
		end
		else if (mshr_refill_overwrites_valid_line) begin
			vc_insert_en = 1'b1;
			vc_insert_key = {dcache_data[(((mshr[(mshr_resp_idx * 163) + 147-:4] * 2) + mshr[(mshr_resp_idx * 163) + 143]) * 74) + 9-:9], mshr[(mshr_resp_idx * 163) + 147-:4]};
			vc_insert_data = dcache_data[(((mshr[(mshr_resp_idx * 163) + 147-:4] * 2) + mshr[(mshr_resp_idx * 163) + 143]) * 74) + 73-:64];
		end
	end
	always @(posedge clock)
		if (reset) begin
			begin : sv2v_autoblock_7
				reg signed [31:0] s;
				for (s = 0; s < 16; s = s + 1)
					begin
						begin : sv2v_autoblock_8
							reg signed [31:0] w;
							for (w = 0; w < 2; w = w + 1)
								dcache_data[((s * 2) + w) * 74+:74] <= 1'sb0;
						end
						lru[s] <= 1'b0;
					end
			end
			begin : sv2v_autoblock_9
				reg signed [31:0] i;
				for (i = 0; i < 4; i = i + 1)
					mshr[i * 163+:163] <= 1'sb0;
			end
		end
		else begin
			if (flush) begin : sv2v_autoblock_10
				reg signed [31:0] i;
				for (i = 0; i < 4; i = i + 1)
					if ((mshr[(i * 163) + 162-:2] != 2'd0) && !mshr[(i * 163) + 64])
						mshr[i * 163+:163] <= 1'sb0;
			end
			if (request_fire) begin
				if ((req[76-:2] == 2'h1) && !flush) begin
					if (req_hit)
						lru[req_index] <= ~req_hit_idx;
					else if (vc_lookup_hit) begin
						dcache_data[(((req_index * 2) + victim_way) * 74) + 73-:64] <= vc_lookup_data;
						dcache_data[(((req_index * 2) + victim_way) * 74) + 9-:9] <= req_tag;
						dcache_data[((req_index * 2) + victim_way) * 74] <= 1'b1;
						lru[req_index] <= ~victim_way;
					end
					else begin
						mshr[(mshr_free_idx * 163) + 162-:2] <= 2'd1;
						mshr[(mshr_free_idx * 163) + 160-:4] <= 1'sb0;
						mshr[(mshr_free_idx * 163) + 156-:9] <= req_tag;
						mshr[(mshr_free_idx * 163) + 147-:4] <= req_index;
						mshr[(mshr_free_idx * 163) + 143] <= victim_way;
						mshr[(mshr_free_idx * 163) + 142-:78] <= req;
						mshr[(mshr_free_idx * 163) + 64] <= 1'b0;
						mshr[(mshr_free_idx * 163) + 63-:64] <= 1'sb0;
					end
				end
				else if (req[76-:2] == 2'h2) begin
					if (req_hit) begin
						dcache_data[(((req_index * 2) + req_hit_idx) * 74) + 73-:64] <= merged_hit_store_line;
						dcache_data[(((req_index * 2) + req_hit_idx) * 74) + 9-:9] <= req_tag;
						dcache_data[((req_index * 2) + req_hit_idx) * 74] <= 1'b1;
						lru[req_index] <= ~req_hit_idx;
						if (Dmem2proc_response == 4'b0000) begin
							mshr[(mshr_free_idx * 163) + 162-:2] <= 2'd3;
							mshr[(mshr_free_idx * 163) + 160-:4] <= 1'sb0;
							mshr[(mshr_free_idx * 163) + 156-:9] <= req_tag;
							mshr[(mshr_free_idx * 163) + 147-:4] <= req_index;
							mshr[(mshr_free_idx * 163) + 143] <= req_hit_idx;
							mshr[(mshr_free_idx * 163) + 142-:78] <= req;
							mshr[(mshr_free_idx * 163) + 64] <= 1'b1;
							mshr[(mshr_free_idx * 163) + 63-:64] <= merged_hit_store_line;
						end
					end
					else if (vc_lookup_hit) begin
						dcache_data[(((req_index * 2) + victim_way) * 74) + 73-:64] <= merged_vc_store_line;
						dcache_data[(((req_index * 2) + victim_way) * 74) + 9-:9] <= req_tag;
						dcache_data[((req_index * 2) + victim_way) * 74] <= 1'b1;
						lru[req_index] <= ~victim_way;
						if (Dmem2proc_response == 4'b0000) begin
							mshr[(mshr_free_idx * 163) + 162-:2] <= 2'd3;
							mshr[(mshr_free_idx * 163) + 160-:4] <= 1'sb0;
							mshr[(mshr_free_idx * 163) + 156-:9] <= req_tag;
							mshr[(mshr_free_idx * 163) + 147-:4] <= req_index;
							mshr[(mshr_free_idx * 163) + 143] <= victim_way;
							mshr[(mshr_free_idx * 163) + 142-:78] <= req;
							mshr[(mshr_free_idx * 163) + 64] <= 1'b1;
							mshr[(mshr_free_idx * 163) + 63-:64] <= merged_vc_store_line;
						end
					end
					else begin
						mshr[(mshr_free_idx * 163) + 162-:2] <= 2'd1;
						mshr[(mshr_free_idx * 163) + 160-:4] <= 1'sb0;
						mshr[(mshr_free_idx * 163) + 156-:9] <= req_tag;
						mshr[(mshr_free_idx * 163) + 147-:4] <= req_index;
						mshr[(mshr_free_idx * 163) + 143] <= victim_way;
						mshr[(mshr_free_idx * 163) + 142-:78] <= req;
						mshr[(mshr_free_idx * 163) + 64] <= 1'b1;
						mshr[(mshr_free_idx * 163) + 63-:64] <= 1'sb0;
					end
				end
			end
			if (mshr_drive_bus && (Dmem2proc_response != 4'b0000)) begin
				if (mshr_drive_cmd == 2'h1) begin
					if (!(flush && !mshr[(mshr_drive_idx * 163) + 64])) begin
						mshr[(mshr_drive_idx * 163) + 162-:2] <= 2'd2;
						mshr[(mshr_drive_idx * 163) + 160-:4] <= Dmem2proc_response;
					end
				end
				else
					mshr[mshr_drive_idx * 163+:163] <= 1'sb0;
			end
			if (mshr_resp_match) begin
				if (mshr[(mshr_resp_idx * 163) + 64]) begin
					dcache_data[(((mshr[(mshr_resp_idx * 163) + 147-:4] * 2) + mshr[(mshr_resp_idx * 163) + 143]) * 74) + 73-:64] <= mshr_resp_merged_store;
					dcache_data[(((mshr[(mshr_resp_idx * 163) + 147-:4] * 2) + mshr[(mshr_resp_idx * 163) + 143]) * 74) + 9-:9] <= mshr[(mshr_resp_idx * 163) + 156-:9];
					dcache_data[((mshr[(mshr_resp_idx * 163) + 147-:4] * 2) + mshr[(mshr_resp_idx * 163) + 143]) * 74] <= 1'b1;
					lru[mshr[(mshr_resp_idx * 163) + 147-:4]] <= ~mshr[(mshr_resp_idx * 163) + 143];
					mshr[(mshr_resp_idx * 163) + 162-:2] <= 2'd3;
					mshr[(mshr_resp_idx * 163) + 63-:64] <= mshr_resp_merged_store;
				end
				else begin
					dcache_data[(((mshr[(mshr_resp_idx * 163) + 147-:4] * 2) + mshr[(mshr_resp_idx * 163) + 143]) * 74) + 73-:64] <= Dmem2proc_data;
					dcache_data[(((mshr[(mshr_resp_idx * 163) + 147-:4] * 2) + mshr[(mshr_resp_idx * 163) + 143]) * 74) + 9-:9] <= mshr[(mshr_resp_idx * 163) + 156-:9];
					dcache_data[((mshr[(mshr_resp_idx * 163) + 147-:4] * 2) + mshr[(mshr_resp_idx * 163) + 143]) * 74] <= 1'b1;
					lru[mshr[(mshr_resp_idx * 163) + 147-:4]] <= ~mshr[(mshr_resp_idx * 163) + 143];
					mshr[mshr_resp_idx * 163+:163] <= 1'sb0;
				end
			end
		end
	initial _sv2v_0 = 0;
endmodule
module fv_dcache_wrap (
	clock,
	reset,
	flush,
	sym_line_key,
	req_valid,
	req_cmd,
	req_addr_lo,
	req_store_data,
	req_mem_size,
	req_rd_unsigned,
	req_rob_tag,
	req_lsq_idx,
	mem_accept_req,
	mem_alloc_tag,
	mem_return_en,
	mem_return_tag,
	mem_other_data,
	env_ok,
	p10_load_rsp_coherent,
	p10_mem_store_coherent,
	p9_no_phantom_bus_after_flush,
	c_load_hit,
	c_store_hit_bp,
	c_low_addr_zero_load,
	c_store_miss_drain
);
	reg _sv2v_0;
	input wire clock;
	input wire reset;
	input wire flush;
	input wire [12:0] sym_line_key;
	input wire req_valid;
	input wire [1:0] req_cmd;
	input wire [15:0] req_addr_lo;
	input wire [31:0] req_store_data;
	input wire [1:0] req_mem_size;
	input wire req_rd_unsigned;
	input wire [3:0] req_rob_tag;
	input wire [3:0] req_lsq_idx;
	input wire mem_accept_req;
	input wire [3:0] mem_alloc_tag;
	input wire mem_return_en;
	input wire [3:0] mem_return_tag;
	input wire [63:0] mem_other_data;
	output wire env_ok;
	output wire p10_load_rsp_coherent;
	output wire p10_mem_store_coherent;
	output wire p9_no_phantom_bus_after_flush;
	output wire c_load_hit;
	output wire c_store_hit_bp;
	output wire c_low_addr_zero_load;
	output wire c_store_miss_drain;
	reg [77:0] req;
	always @(*) begin
		if (_sv2v_0)
			;
		req = 1'sb0;
		req[77] = req_valid;
		req[76-:2] = req_cmd;
		req[74-:32] = {16'b0000000000000000, req_addr_lo};
		req[42-:32] = req_store_data;
		req[10-:2] = req_mem_size;
		req[8] = req_rd_unsigned;
		req[7-:4] = req_rob_tag;
		req[3-:4] = req_lsq_idx;
	end
	wire req_ready;
	wire [40:0] rsp;
	wire [3:0] Dmem2proc_response;
	wire [63:0] Dmem2proc_data;
	wire [3:0] Dmem2proc_tag;
	wire [1:0] proc2Dmem_command;
	wire [31:0] proc2Dmem_addr;
	wire [63:0] proc2Dmem_data;
	wire store_pending;
	dcache dut(
		.clock(clock),
		.reset(reset),
		.flush(flush),
		.req_valid(req_valid),
		.req(req),
		.req_ready(req_ready),
		.rsp(rsp),
		.Dmem2proc_response(Dmem2proc_response),
		.Dmem2proc_data(Dmem2proc_data),
		.Dmem2proc_tag(Dmem2proc_tag),
		.proc2Dmem_command(proc2Dmem_command),
		.proc2Dmem_addr(proc2Dmem_addr),
		.proc2Dmem_data(proc2Dmem_data),
		.store_pending(store_pending)
	);
	function automatic [63:0] ref_merge;
		input reg [63:0] line;
		input reg [31:0] addr;
		input reg [31:0] sdata;
		input reg [1:0] msz;
		reg [63:0] res;
		begin
			res = line;
			case (msz)
				2'h0:
					case (addr[2:0])
						3'd0: res[7:0] = sdata[7:0];
						3'd1: res[15:8] = sdata[7:0];
						3'd2: res[23:16] = sdata[7:0];
						3'd3: res[31:24] = sdata[7:0];
						3'd4: res[39:32] = sdata[7:0];
						3'd5: res[47:40] = sdata[7:0];
						3'd6: res[55:48] = sdata[7:0];
						3'd7: res[63:56] = sdata[7:0];
					endcase
				2'h1:
					case (addr[2:1])
						2'd0: res[15:0] = sdata[15:0];
						2'd1: res[31:16] = sdata[15:0];
						2'd2: res[47:32] = sdata[15:0];
						2'd3: res[63:48] = sdata[15:0];
					endcase
				default:
					if (addr[2])
						res[63:32] = sdata;
					else
						res[31:0] = sdata;
			endcase
			ref_merge = res;
		end
	endfunction
	function automatic [31:0] ref_extract;
		input reg [63:0] line;
		input reg [31:0] addr;
		input reg [1:0] msz;
		input reg rd_u;
		reg [7:0] b;
		reg [15:0] h;
		reg [31:0] w;
		begin
			case (addr[2:0])
				3'd0: b = line[7:0];
				3'd1: b = line[15:8];
				3'd2: b = line[23:16];
				3'd3: b = line[31:24];
				3'd4: b = line[39:32];
				3'd5: b = line[47:40];
				3'd6: b = line[55:48];
				3'd7: b = line[63:56];
			endcase
			case (addr[2:1])
				2'd0: h = line[15:0];
				2'd1: h = line[31:16];
				2'd2: h = line[47:32];
				2'd3: h = line[63:48];
			endcase
			w = (addr[2] ? line[63:32] : line[31:0]);
			case (msz)
				2'h0: ref_extract = (rd_u ? {24'b000000000000000000000000, b} : {{24 {b[7]}}, b});
				2'h1: ref_extract = (rd_u ? {16'b0000000000000000, h} : {{16 {h[15]}}, h});
				default: ref_extract = w;
			endcase
		end
	endfunction
	reg [12:0] watched_key;
	reg [63:0] shadow_line;
	reg [63:0] mem_line;
	reg [4:1] tag_busy;
	reg [4:1] tag_is_watched;
	reg [63:0] tag_data [4:1];
	wire bus_valid_cmd = (proc2Dmem_command == 2'h1) || (proc2Dmem_command == 2'h2);
	wire bus_addr_aligned = (proc2Dmem_addr[2:0] == 3'b000) && (proc2Dmem_addr < 65536);
	wire tag_alloc_in_range = (mem_alloc_tag >= 4'd1) && (mem_alloc_tag <= 4'd4);
	wire tag_ret_in_range = (mem_return_tag >= 4'd1) && (mem_return_tag <= 4'd4);
	wire can_alloc_tag = (((bus_valid_cmd && bus_addr_aligned) && mem_accept_req) && tag_alloc_in_range) && !tag_busy[mem_alloc_tag[2:0]];
	assign Dmem2proc_response = (can_alloc_tag ? mem_alloc_tag : 4'd0);
	wire can_ret_tag = (mem_return_en && tag_ret_in_range) && tag_busy[mem_return_tag[2:0]];
	assign Dmem2proc_tag = (can_ret_tag ? mem_return_tag : 4'd0);
	assign Dmem2proc_data = (can_ret_tag ? (tag_is_watched[mem_return_tag[2:0]] ? tag_data[mem_return_tag[2:0]] : mem_other_data) : 64'b0000000000000000000000000000000000000000000000000000000000000000);
	reg past_valid;
	reg prev_flush;
	reg pend_ld_valid;
	reg [31:0] pend_ld_expect;
	reg [3:0] pend_ld_rob_tag;
	reg [3:0] pend_ld_lsq_idx;
	reg [15:0] inflight_lsq_mask;
	wire req_fire = req_valid && req_ready;
	wire req_watched = req_addr_lo[15:3] == watched_key;
	wire same_cycle_ld_rsp = (((req_fire && (req_cmd == 2'h1)) && rsp[40]) && (rsp[7-:4] == req_rob_tag)) && (rsp[3-:4] == req_lsq_idx);
	wire req_cmd_legal = (!req_valid || (req_cmd == 2'h1)) || (req_cmd == 2'h2);
	wire req_sz_legal = ((!req_valid || (req_mem_size == 2'h0)) || (req_mem_size == 2'h1)) || (req_mem_size == 2'h2);
	wire req_aligned = ((!req_valid || (req_mem_size == 2'h0)) || ((req_mem_size == 2'h1) && (req_addr_lo[0] == 1'b0))) || ((req_mem_size == 2'h2) && (req_addr_lo[1:0] == 2'b00));
	wire no_load_while_pend_watched = !(((req_valid && (req_cmd == 2'h1)) && req_watched) && pend_ld_valid);
	wire no_tag_collision_pend_ld = !((req_valid && (req_cmd == 2'h1)) && inflight_lsq_mask[req_lsq_idx]);
	wire mem_ctrl_legal = (!mem_accept_req || (tag_alloc_in_range && !tag_busy[mem_alloc_tag[2:0]])) && (!mem_return_en || (tag_ret_in_range && tag_busy[mem_return_tag[2:0]]));
	assign env_ok = ((((req_cmd_legal && req_sz_legal) && req_aligned) && no_load_while_pend_watched) && no_tag_collision_pend_ld) && mem_ctrl_legal;
	always @(posedge clock)
		if (reset) begin
			past_valid <= 1'b0;
			prev_flush <= 1'b0;
			watched_key <= sym_line_key;
			shadow_line <= 64'h0123456789abcdef;
			mem_line <= 64'h0123456789abcdef;
			tag_busy <= 1'sb0;
			tag_is_watched <= 1'sb0;
			begin : sv2v_autoblock_1
				reg signed [31:0] t;
				for (t = 1; t <= 4; t = t + 1)
					tag_data[t] <= 1'sb0;
			end
			pend_ld_valid <= 1'b0;
			pend_ld_expect <= 1'sb0;
			pend_ld_rob_tag <= 1'sb0;
			pend_ld_lsq_idx <= 1'sb0;
			inflight_lsq_mask <= 16'b0000000000000000;
		end
		else begin
			past_valid <= 1'b1;
			prev_flush <= flush;
			if (can_ret_tag)
				tag_busy[mem_return_tag[2:0]] <= 1'b0;
			if (can_alloc_tag) begin
				if (proc2Dmem_command == 2'h1) begin
					tag_busy[mem_alloc_tag[2:0]] <= 1'b1;
					tag_is_watched[mem_alloc_tag[2:0]] <= proc2Dmem_addr[15:3] == watched_key;
					tag_data[mem_alloc_tag[2:0]] <= mem_line;
				end
				else if (proc2Dmem_command == 2'h2) begin
					if (proc2Dmem_addr[15:3] == watched_key)
						mem_line <= proc2Dmem_data;
				end
			end
			if ((req_fire && (req_cmd == 2'h2)) && req_watched)
				shadow_line <= ref_merge(shadow_line, {16'b0000000000000000, req_addr_lo}, req_store_data, req_mem_size);
			if (flush) begin
				pend_ld_valid <= 1'b0;
				inflight_lsq_mask <= 16'b0000000000000000;
			end
			else begin
				if (rsp[40])
					inflight_lsq_mask[rsp[3-:4]] <= 1'b0;
				if ((req_fire && (req_cmd == 2'h1)) && !same_cycle_ld_rsp)
					inflight_lsq_mask[req_lsq_idx] <= 1'b1;
				if (((rsp[40] && pend_ld_valid) && (rsp[7-:4] == pend_ld_rob_tag)) && (rsp[3-:4] == pend_ld_lsq_idx))
					pend_ld_valid <= 1'b0;
				if (((req_fire && (req_cmd == 2'h1)) && req_watched) && !same_cycle_ld_rsp) begin
					pend_ld_valid <= 1'b1;
					pend_ld_expect <= ref_extract(shadow_line, {16'b0000000000000000, req_addr_lo}, req_mem_size, req_rd_unsigned);
					pend_ld_rob_tag <= req_rob_tag;
					pend_ld_lsq_idx <= req_lsq_idx;
				end
			end
		end
	wire [31:0] expect_same_cycle = ref_extract(shadow_line, {16'b0000000000000000, req_addr_lo}, req_mem_size, req_rd_unsigned);
	assign p10_load_rsp_coherent = !past_valid || (((!same_cycle_ld_rsp || !req_watched) || (rsp[39-:32] == expect_same_cycle)) && (!(((rsp[40] && pend_ld_valid) && (rsp[7-:4] == pend_ld_rob_tag)) && (rsp[3-:4] == pend_ld_lsq_idx)) || (rsp[39-:32] == pend_ld_expect)));
	assign p10_mem_store_coherent = (!past_valid || store_pending) || (mem_line == shadow_line);
	assign p9_no_phantom_bus_after_flush = ((!past_valid || !prev_flush) || store_pending) || (proc2Dmem_command != 2'h1);
	assign c_load_hit = (past_valid && same_cycle_ld_rsp) && req_watched;
	assign c_store_hit_bp = (((past_valid && req_valid) && (req_cmd == 2'h2)) && req_watched) && !mem_accept_req;
	assign c_low_addr_zero_load = ((past_valid && (watched_key == 13'd0)) && same_cycle_ld_rsp) && req_watched;
	assign c_store_miss_drain = ((past_valid && (proc2Dmem_command == 2'h2)) && can_alloc_tag) && (proc2Dmem_addr[15:3] == watched_key);
	initial _sv2v_0 = 0;
endmodule
