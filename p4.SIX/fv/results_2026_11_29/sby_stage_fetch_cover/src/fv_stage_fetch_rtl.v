module icache (
	clock,
	reset,
	Imem2proc_response,
	Imem2proc_data,
	Imem2proc_tag,
	mem_grant,
	proc2Icache_addr,
	proc2Imem_command,
	proc2Imem_addr,
	Icache_data_out,
	Icache_valid_out
);
	input clock;
	input reset;
	input [3:0] Imem2proc_response;
	input [63:0] Imem2proc_data;
	input [3:0] Imem2proc_tag;
	input mem_grant;
	input [31:0] proc2Icache_addr;
	output wire [1:0] proc2Imem_command;
	output wire [31:0] proc2Imem_addr;
	output wire [63:0] Icache_data_out;
	output wire Icache_valid_out;
	reg [2335:0] icache_data;
	wire [7:0] current_tag;
	reg [7:0] last_tag;
	reg [7:0] request_tag;
	wire [7:0] prefetch_tag;
	wire [7:0] prefetch_addr_tag;
	wire [4:0] current_index;
	reg [4:0] last_index;
	reg [4:0] request_index;
	wire [4:0] prefetch_index;
	wire [4:0] prefetch_addr_index;
	reg [31:0] request_addr;
	reg [31:0] prefetch_addr;
	wire [31:0] next_line_addr = {proc2Icache_addr[31:3] + 1'b1, 3'b000};
	assign {current_tag, current_index} = proc2Icache_addr[15:3];
	assign {prefetch_tag, prefetch_index} = next_line_addr[15:3];
	assign {prefetch_addr_tag, prefetch_addr_index} = prefetch_addr[15:3];
	assign Icache_data_out = icache_data[(current_index * 73) + 72-:64];
	assign Icache_valid_out = icache_data[current_index * 73] && (icache_data[(current_index * 73) + 8-:8] == current_tag);
	reg [3:0] current_mem_tag;
	reg request_outstanding;
	reg request_is_prefetch;
	reg prefetch_pending;
	wire got_mem_data = (request_outstanding && (current_mem_tag == Imem2proc_tag)) && (current_mem_tag != 0);
	wire changed_addr = (current_index != last_index) || (current_tag != last_tag);
	wire demand_miss = !Icache_valid_out;
	wire prefetch_hit = icache_data[prefetch_index * 73] && (icache_data[(prefetch_index * 73) + 8-:8] == prefetch_tag);
	wire prefetch_matches_pending = prefetch_pending && (prefetch_addr[15:3] == next_line_addr[15:3]);
	wire prefetch_matches_request = request_outstanding && (request_addr[15:3] == next_line_addr[15:3]);
	wire waiting_for_mem_tag = request_outstanding && (current_mem_tag == 0);
	wire request_matches_demand = (request_outstanding && (request_index == current_index)) && (request_tag == current_tag);
	wire want_demand = demand_miss && !request_matches_demand;
	wire want_prefetch = (!request_outstanding && !want_demand) && prefetch_pending;
	wire launch_demand = mem_grant && want_demand;
	wire launch_prefetch = mem_grant && want_prefetch;
	wire queue_prefetch = (((changed_addr && Icache_valid_out) && !prefetch_hit) && !prefetch_matches_pending) && !prefetch_matches_request;
	assign proc2Imem_command = ((waiting_for_mem_tag || want_demand) || want_prefetch ? 2'h1 : 2'h0);
	assign proc2Imem_addr = (want_demand ? {proc2Icache_addr[31:3], 3'b000} : (waiting_for_mem_tag ? request_addr : prefetch_addr));
	always @(posedge clock)
		if (reset) begin
			last_index <= -1;
			last_tag <= -1;
			current_mem_tag <= 0;
			request_outstanding <= 0;
			request_is_prefetch <= 0;
			prefetch_pending <= 0;
			request_index <= 1'sb0;
			request_tag <= 1'sb0;
			request_addr <= 1'sb0;
			prefetch_addr <= 1'sb0;
			icache_data <= 0;
		end
		else begin
			last_index <= current_index;
			last_tag <= current_tag;
			if (waiting_for_mem_tag && (Imem2proc_response != 0))
				current_mem_tag <= Imem2proc_response;
			if (got_mem_data) begin
				icache_data[(request_index * 73) + 72-:64] <= Imem2proc_data;
				icache_data[(request_index * 73) + 8-:8] <= request_tag;
				icache_data[request_index * 73] <= 1;
				current_mem_tag <= 0;
				request_outstanding <= 0;
				request_is_prefetch <= 0;
			end
			if (launch_demand) begin
				current_mem_tag <= Imem2proc_response;
				request_outstanding <= 1;
				request_is_prefetch <= 0;
				request_index <= current_index;
				request_tag <= current_tag;
				request_addr <= {proc2Icache_addr[31:3], 3'b000};
			end
			else if (launch_prefetch) begin
				current_mem_tag <= Imem2proc_response;
				request_outstanding <= 1;
				request_is_prefetch <= 1;
				request_index <= prefetch_addr_index;
				request_tag <= prefetch_addr_tag;
				request_addr <= prefetch_addr;
				prefetch_pending <= 0;
			end
			if (queue_prefetch) begin
				prefetch_addr <= next_line_addr;
				prefetch_pending <= 1;
			end
		end
endmodule
module branch_predictor (
	clk,
	reset,
	fetch_pc_0,
	fetch_pc_1,
	fetch_valid_0,
	fetch_valid_1,
	is_branch_inst_0,
	is_branch_inst_1,
	pred_taken_0,
	pred_taken_1,
	pred_target_0,
	pred_target_1,
	out_pred_ghr_0,
	out_pred_ghr_1,
	update_en,
	flush,
	update_pc,
	actual_taken,
	actual_target,
	update_pred_taken,
	update_ghr
);
	parameter TABLE_SIZE = 32;
	input wire clk;
	input wire reset;
	input wire [31:0] fetch_pc_0;
	input wire [31:0] fetch_pc_1;
	input wire fetch_valid_0;
	input wire fetch_valid_1;
	input wire is_branch_inst_0;
	input wire is_branch_inst_1;
	output wire pred_taken_0;
	output wire pred_taken_1;
	output wire [31:0] pred_target_0;
	output wire [31:0] pred_target_1;
	output wire [4:0] out_pred_ghr_0;
	output wire [4:0] out_pred_ghr_1;
	input wire update_en;
	input wire flush;
	input wire [31:0] update_pc;
	input wire actual_taken;
	input wire [31:0] actual_target;
	input wire update_pred_taken;
	input wire [4:0] update_ghr;
	localparam signed [31:0] IDX_BITS = 5;
	localparam signed [31:0] TAG_BITS = 25;
	reg [4:0] ghr;
	assign out_pred_ghr_0 = ghr;
	assign out_pred_ghr_1 = (fetch_valid_0 && is_branch_inst_0 ? {ghr[3:0], pred_taken_0} : ghr);
	reg btb_valid [TABLE_SIZE - 1:0];
	reg [24:0] btb_tag [TABLE_SIZE - 1:0];
	reg [31:0] btb [TABLE_SIZE - 1:0];
	reg [1:0] bht [TABLE_SIZE - 1:0];
	wire [4:0] fetch_idx_0;
	wire [4:0] fetch_idx_1;
	wire [4:0] update_idx;
	wire [24:0] fetch_tag_0;
	wire [24:0] fetch_tag_1;
	wire [24:0] update_tag;
	assign fetch_idx_0 = fetch_pc_0[6:2] ^ out_pred_ghr_0;
	assign fetch_tag_0 = fetch_pc_0[31:7];
	assign fetch_idx_1 = fetch_pc_1[6:2] ^ out_pred_ghr_1;
	assign fetch_tag_1 = fetch_pc_1[31:7];
	assign update_idx = update_pc[6:2] ^ update_ghr;
	assign update_tag = update_pc[31:7];
	wire btb_hit_0;
	wire btb_hit_1;
	assign btb_hit_0 = btb_valid[fetch_idx_0] && (btb_tag[fetch_idx_0] == fetch_tag_0);
	assign pred_taken_0 = (is_branch_inst_0 && btb_hit_0) && (bht[fetch_idx_0][1] == 1'b1);
	assign pred_target_0 = (is_branch_inst_0 && btb_hit_0 ? btb[fetch_idx_0] : 32'b00000000000000000000000000000000);
	assign btb_hit_1 = btb_valid[fetch_idx_1] && (btb_tag[fetch_idx_1] == fetch_tag_1);
	assign pred_taken_1 = (is_branch_inst_1 && btb_hit_1) && (bht[fetch_idx_1][1] == 1'b1);
	assign pred_target_1 = (is_branch_inst_1 && btb_hit_1 ? btb[fetch_idx_1] : 32'b00000000000000000000000000000000);
	always @(posedge clk)
		if (reset) begin
			ghr <= 1'sb0;
			begin : sv2v_autoblock_1
				reg signed [31:0] i;
				for (i = 0; i < TABLE_SIZE; i = i + 1)
					begin
						bht[i] <= 2'b01;
						btb_valid[i] <= 1'b0;
						btb_tag[i] <= 1'sb0;
						btb[i] <= 32'b00000000000000000000000000000000;
					end
			end
		end
		else begin
			if (update_en && (flush || (actual_taken != update_pred_taken)))
				ghr <= {update_ghr[3:0], actual_taken};
			else if ((((fetch_valid_0 && is_branch_inst_0) && fetch_valid_1) && is_branch_inst_1) && !pred_taken_0)
				ghr <= {ghr[2:0], pred_taken_0, pred_taken_1};
			else if (fetch_valid_0 && is_branch_inst_0)
				ghr <= {ghr[3:0], pred_taken_0};
			else if (fetch_valid_1 && is_branch_inst_1)
				ghr <= {ghr[3:0], pred_taken_1};
			if (update_en) begin
				if (actual_taken) begin
					btb_valid[update_idx] <= 1'b1;
					btb_tag[update_idx] <= update_tag;
					btb[update_idx] <= actual_target;
					if (bht[update_idx] != 2'b11)
						bht[update_idx] <= bht[update_idx] + 1'b1;
				end
				else if (bht[update_idx] != 2'b00)
					bht[update_idx] <= bht[update_idx] - 1'b1;
			end
		end
endmodule
module ras (
	clk,
	reset,
	inst_0,
	inst_1,
	pc_0,
	pc_1,
	valid_0,
	valid_1,
	ras_target_0,
	ras_target_1,
	ras_valid_0,
	ras_valid_1,
	is_call_0,
	is_call_1,
	is_ret_0,
	is_ret_1,
	pred_tos_0,
	pred_tos_1,
	update_en,
	update_tos
);
	reg _sv2v_0;
	parameter DEPTH = 16;
	parameter PTR_W = $clog2(DEPTH);
	input wire clk;
	input wire reset;
	input wire [31:0] inst_0;
	input wire [31:0] inst_1;
	input wire [31:0] pc_0;
	input wire [31:0] pc_1;
	input wire valid_0;
	input wire valid_1;
	output wire [31:0] ras_target_0;
	output wire [31:0] ras_target_1;
	output wire ras_valid_0;
	output wire ras_valid_1;
	output wire is_call_0;
	output wire is_call_1;
	output wire is_ret_0;
	output wire is_ret_1;
	output wire signed [PTR_W:0] pred_tos_0;
	output wire signed [PTR_W:0] pred_tos_1;
	input wire update_en;
	input wire signed [PTR_W:0] update_tos;
	reg [31:0] stack [DEPTH - 1:0];
	reg signed [PTR_W:0] tos;
	wire [6:0] op0;
	wire [6:0] op1;
	wire [4:0] rd0;
	wire [4:0] rd1;
	wire [4:0] rs10;
	wire [4:0] rs11;
	assign op0 = inst_0[6:0];
	assign rd0 = inst_0[11:7];
	assign rs10 = inst_0[19:15];
	assign op1 = inst_1[6:0];
	assign rd1 = inst_1[11:7];
	assign rs11 = inst_1[19:15];
	assign is_call_0 = valid_0 && (((op0 == 7'b1101111) || (op0 == 7'b1100111)) && (rd0 == 5'd1));
	assign is_call_1 = valid_1 && (((op1 == 7'b1101111) || (op1 == 7'b1100111)) && (rd1 == 5'd1));
	assign is_ret_0 = valid_0 && ((op0 == 7'b1100111) && (rs10 == 5'd1));
	assign is_ret_1 = valid_1 && ((op1 == 7'b1100111) && (rs11 == 5'd1));
	function automatic signed [PTR_W:0] push_tos;
		input reg signed [PTR_W:0] t;
		push_tos = {1'b0, t[PTR_W - 1:0] + 1'b1};
	endfunction
	reg signed [PTR_W:0] tos_mid;
	always @(*) begin
		if (_sv2v_0)
			;
		if (is_call_0 && is_ret_0)
			tos_mid = (tos >= 0 ? tos : {PTR_W + 1 {1'b0}});
		else if (is_call_0)
			tos_mid = push_tos(tos);
		else if (is_ret_0)
			tos_mid = (tos >= 0 ? tos - 1 : tos);
		else
			tos_mid = tos;
	end
	reg signed [PTR_W:0] tos_final;
	always @(*) begin
		if (_sv2v_0)
			;
		if (is_call_1 && is_ret_1)
			tos_final = (tos_mid >= 0 ? tos_mid : {PTR_W + 1 {1'b0}});
		else if (is_call_1)
			tos_final = push_tos(tos_mid);
		else if (is_ret_1)
			tos_final = (tos_mid >= 0 ? tos_mid - 1 : tos_mid);
		else
			tos_final = tos_mid;
	end
	assign ras_valid_0 = tos >= 0;
	assign ras_target_0 = (ras_valid_0 ? stack[tos[PTR_W - 1:0]] : {32 {1'sb0}});
	assign ras_valid_1 = tos_mid >= 0;
	assign ras_target_1 = (ras_valid_1 ? stack[tos_mid[PTR_W - 1:0]] : {32 {1'sb0}});
	assign pred_tos_0 = tos;
	assign pred_tos_1 = tos_mid;
	always @(posedge clk)
		if (reset) begin
			tos <= -1;
			begin : sv2v_autoblock_1
				reg signed [31:0] i;
				for (i = 0; i < DEPTH; i = i + 1)
					stack[i] <= 1'sb0;
			end
		end
		else if (update_en)
			tos <= update_tos;
		else begin
			if (is_call_0 && is_ret_0) begin
				if (!((is_call_1 && is_ret_1) && (tos >= 0)))
					stack[(tos >= 0 ? tos[PTR_W - 1:0] : {PTR_W * 1 {1'sb0}})] <= pc_0 + 4;
			end
			else if (is_call_0)
				stack[tos[PTR_W - 1:0] + 1'b1] <= pc_0 + 4;
			if (is_call_1 && is_ret_1)
				stack[(tos_mid >= 0 ? tos_mid[PTR_W - 1:0] : {PTR_W * 1 {1'sb0}})] <= pc_1 + 4;
			else if (is_call_1)
				stack[tos_mid[PTR_W - 1:0] + 1'b1] <= pc_1 + 4;
			tos <= tos_final;
		end
	initial _sv2v_0 = 0;
endmodule
module stage_fetch (
	clock,
	reset,
	fetch_ctrl,
	fetch_mem_in,
	fetch_mem_grant,
	bp_update_en,
	bp_update_pc,
	bp_actual_taken,
	bp_actual_target,
	bp_update_pred_taken,
	bp_update_ghr,
	ras_update_tos,
	fetch_mem_out,
	fetch_pkt
);
	reg _sv2v_0;
	input wire clock;
	input wire reset;
	input wire [33:0] fetch_ctrl;
	input wire [71:0] fetch_mem_in;
	input wire fetch_mem_grant;
	input wire bp_update_en;
	input wire [31:0] bp_update_pc;
	input wire bp_actual_taken;
	input wire [31:0] bp_actual_target;
	input wire bp_update_pred_taken;
	input wire [4:0] bp_update_ghr;
	input wire [4:0] ras_update_tos;
	output wire [33:0] fetch_mem_out;
	output reg [279:0] fetch_pkt;
	wire [31:0] fetch_pc;
	reg [31:0] pc_reg;
	reg [31:0] next_pc;
	wire [1:0] proc2Imem_command;
	wire [31:0] proc2Imem_addr;
	wire [63:0] icache_data_out;
	wire icache_valid_out;
	wire pred_taken_0;
	wire pred_taken_1;
	wire [31:0] pred_target_0;
	wire [31:0] pred_target_1;
	wire [4:0] pred_ghr_0;
	wire [4:0] pred_ghr_1;
	wire ras_valid_0;
	wire ras_valid_1;
	wire [31:0] ras_target_0;
	wire [31:0] ras_target_1;
	wire is_call_0;
	wire is_call_1;
	wire is_ret_0;
	wire is_ret_1;
	wire signed [4:0] pred_tos_0;
	wire signed [4:0] pred_tos_1;
	wire pred_taken_0_final;
	wire pred_taken_1_final;
	wire [31:0] pred_target_0_final;
	wire [31:0] pred_target_1_final;
	wire [31:0] inst_0;
	wire [31:0] inst_1;
	wire valid_0;
	wire valid_1;
	wire is_branch_0;
	wire is_branch_1;
	wire valid_1_ras;
	assign fetch_pc = (fetch_ctrl[32] ? fetch_ctrl[31-:32] : pc_reg);
	icache icache_0(
		.clock(clock),
		.reset(reset),
		.Imem2proc_response(fetch_mem_in[71-:4]),
		.Imem2proc_data(fetch_mem_in[67-:64]),
		.Imem2proc_tag(fetch_mem_in[3-:4]),
		.mem_grant(fetch_mem_grant),
		.proc2Icache_addr(fetch_pc),
		.proc2Imem_command(proc2Imem_command),
		.proc2Imem_addr(proc2Imem_addr),
		.Icache_data_out(icache_data_out),
		.Icache_valid_out(icache_valid_out)
	);
	assign fetch_mem_out[33-:2] = proc2Imem_command;
	assign fetch_mem_out[31-:32] = proc2Imem_addr;
	assign inst_0 = (fetch_pc[2] ? icache_data_out[63:32] : icache_data_out[31:0]);
	assign inst_1 = icache_data_out[63:32];
	assign valid_0 = (fetch_ctrl[33] && icache_valid_out) && !fetch_ctrl[32];
	assign valid_1 = valid_0 && !fetch_pc[2];
	assign is_branch_0 = ((inst_0[6:0] == 7'b1100011) || (inst_0[6:0] == 7'b1101111)) || (inst_0[6:0] == 7'b1100111);
	assign is_branch_1 = ((inst_1[6:0] == 7'b1100011) || (inst_1[6:0] == 7'b1101111)) || (inst_1[6:0] == 7'b1100111);
	wire signed [4:0] ras_update_tos_s;
	assign ras_update_tos_s = ras_update_tos;
	assign valid_1_ras = valid_1 && !pred_taken_0_final;
	branch_predictor bp(
		.clk(clock),
		.reset(reset),
		.fetch_pc_0(fetch_pc),
		.fetch_pc_1(fetch_pc + 4),
		.fetch_valid_0(valid_0),
		.fetch_valid_1(valid_1_ras),
		.is_branch_inst_0(is_branch_0),
		.is_branch_inst_1(is_branch_1),
		.pred_taken_0(pred_taken_0),
		.pred_taken_1(pred_taken_1),
		.pred_target_0(pred_target_0),
		.pred_target_1(pred_target_1),
		.out_pred_ghr_0(pred_ghr_0),
		.out_pred_ghr_1(pred_ghr_1),
		.update_en(bp_update_en),
		.flush(fetch_ctrl[32]),
		.update_pc(bp_update_pc),
		.actual_taken(bp_actual_taken),
		.actual_target(bp_actual_target),
		.update_pred_taken(bp_update_pred_taken),
		.update_ghr(bp_update_ghr)
	);
	ras #(.DEPTH(16)) ras_0(
		.clk(clock),
		.reset(reset),
		.inst_0(inst_0),
		.inst_1(inst_1),
		.pc_0(fetch_pc),
		.pc_1(fetch_pc + 4),
		.valid_0(valid_0),
		.valid_1(valid_1_ras),
		.ras_target_0(ras_target_0),
		.ras_target_1(ras_target_1),
		.ras_valid_0(ras_valid_0),
		.ras_valid_1(ras_valid_1),
		.is_call_0(is_call_0),
		.is_call_1(is_call_1),
		.is_ret_0(is_ret_0),
		.is_ret_1(is_ret_1),
		.pred_tos_0(pred_tos_0),
		.pred_tos_1(pred_tos_1),
		.update_en(fetch_ctrl[32]),
		.update_tos(ras_update_tos_s)
	);
	assign pred_taken_0_final = (is_ret_0 && ras_valid_0 ? 1'b1 : pred_taken_0);
	assign pred_target_0_final = (is_ret_0 && ras_valid_0 ? ras_target_0 : pred_target_0);
	assign pred_taken_1_final = (is_ret_1 && ras_valid_1 ? 1'b1 : pred_taken_1);
	assign pred_target_1_final = (is_ret_1 && ras_valid_1 ? ras_target_1 : pred_target_1);
	always @(*) begin
		if (_sv2v_0)
			;
		if (valid_0 && pred_taken_0_final)
			next_pc = pred_target_0_final;
		else if (valid_1 && pred_taken_1_final)
			next_pc = pred_target_1_final;
		else if (valid_1)
			next_pc = fetch_pc + 8;
		else
			next_pc = fetch_pc + 4;
	end
	always @(posedge clock)
		if (reset)
			pc_reg <= 1'sb0;
		else if (fetch_ctrl[32])
			pc_reg <= fetch_ctrl[31-:32];
		else if (fetch_ctrl[33] && icache_valid_out)
			pc_reg <= next_pc;
	always @(*) begin
		if (_sv2v_0)
			;
		fetch_pkt[0+:140] = 1'sb0;
		fetch_pkt[140+:140] = 1'sb0;
		fetch_pkt[139-:32] = 32'h00000013;
		fetch_pkt[279-:32] = 32'h00000013;
		fetch_pkt[107-:32] = fetch_pc;
		fetch_pkt[75-:32] = fetch_pc + 4;
		fetch_pkt[42] = pred_taken_0_final;
		fetch_pkt[41-:32] = pred_target_0_final;
		fetch_pkt[9-:5] = pred_ghr_0;
		fetch_pkt[4-:5] = pred_tos_0;
		if (valid_0) begin
			fetch_pkt[139-:32] = inst_0;
			fetch_pkt[43] = 1'b1;
		end
		fetch_pkt[247-:32] = fetch_pc + 4;
		fetch_pkt[215-:32] = fetch_pc + 8;
		fetch_pkt[182] = pred_taken_1_final;
		fetch_pkt[181-:32] = pred_target_1_final;
		fetch_pkt[149-:5] = pred_ghr_1;
		fetch_pkt[144-:5] = pred_tos_1;
		if (valid_1 && !pred_taken_0_final) begin
			fetch_pkt[279-:32] = inst_1;
			fetch_pkt[183] = 1'b1;
		end
	end
	initial _sv2v_0 = 0;
endmodule
module fv_stage_fetch_wrap (
	clock,
	reset,
	fetch_en,
	redirect_valid,
	redirect_target,
	fetch_mem_grant,
	mem_response,
	mem_tag,
	mem_data,
	bp_update_en,
	bp_update_pc,
	bp_actual_taken,
	bp_actual_target,
	bp_update_pred_taken,
	bp_update_ghr,
	ras_update_tos,
	env_ok,
	p5_btb_alias_no_redirect,
	p5_slot0_taken_squashes_slot1,
	p5_stall_holds_pc_and_history,
	p5_target_mispred_recovers_all,
	p5_f1_good_retire_preserves_ras,
	c_true_btb_alias_blocked,
	c_target_only_mispred_recover_fetch,
	c_stall_freezes_ghr_ras,
	obs_pkt0_valid,
	obs_pkt1_valid,
	obs_pkt0_pc,
	obs_pkt0_inst,
	obs_pkt0_pred_taken,
	obs_pkt0_pred_target,
	obs_pkt0_pred_ghr,
	obs_pkt0_pred_tos,
	obs_btb_alias_trained
);
	reg _sv2v_0;
	input wire clock;
	input wire reset;
	input wire fetch_en;
	input wire redirect_valid;
	input wire [31:0] redirect_target;
	input wire fetch_mem_grant;
	input wire [3:0] mem_response;
	input wire [3:0] mem_tag;
	input wire [63:0] mem_data;
	input wire bp_update_en;
	input wire [31:0] bp_update_pc;
	input wire bp_actual_taken;
	input wire [31:0] bp_actual_target;
	input wire bp_update_pred_taken;
	input wire [4:0] bp_update_ghr;
	input wire [4:0] ras_update_tos;
	output wire env_ok;
	output wire p5_btb_alias_no_redirect;
	output wire p5_slot0_taken_squashes_slot1;
	output wire p5_stall_holds_pc_and_history;
	output wire p5_target_mispred_recovers_all;
	output wire p5_f1_good_retire_preserves_ras;
	output wire c_true_btb_alias_blocked;
	output wire c_target_only_mispred_recover_fetch;
	output wire c_stall_freezes_ghr_ras;
	output wire obs_pkt0_valid;
	output wire obs_pkt1_valid;
	output wire [31:0] obs_pkt0_pc;
	output wire [31:0] obs_pkt0_inst;
	output wire obs_pkt0_pred_taken;
	output wire [31:0] obs_pkt0_pred_target;
	output wire [4:0] obs_pkt0_pred_ghr;
	output wire [4:0] obs_pkt0_pred_tos;
	output wire obs_btb_alias_trained;
	reg [33:0] fetch_ctrl;
	reg [71:0] fetch_mem_in;
	wire [33:0] fetch_mem_out;
	wire [279:0] fetch_pkt;
	always @(*) begin
		if (_sv2v_0)
			;
		fetch_ctrl = 1'sb0;
		fetch_ctrl[33] = fetch_en;
		fetch_ctrl[32] = redirect_valid;
		fetch_ctrl[31-:32] = redirect_target;
		fetch_mem_in = 1'sb0;
		fetch_mem_in[71-:4] = mem_response;
		fetch_mem_in[3-:4] = mem_tag;
		fetch_mem_in[67-:64] = mem_data;
	end
	stage_fetch dut(
		.clock(clock),
		.reset(reset),
		.fetch_ctrl(fetch_ctrl),
		.fetch_mem_in(fetch_mem_in),
		.fetch_mem_grant(fetch_mem_grant),
		.bp_update_en(bp_update_en),
		.bp_update_pc(bp_update_pc),
		.bp_actual_taken(bp_actual_taken),
		.bp_actual_target(bp_actual_target),
		.bp_update_pred_taken(bp_update_pred_taken),
		.bp_update_ghr(bp_update_ghr),
		.ras_update_tos(ras_update_tos),
		.fetch_mem_out(fetch_mem_out),
		.fetch_pkt(fetch_pkt)
	);
	assign obs_pkt0_valid = fetch_pkt[43];
	assign obs_pkt1_valid = fetch_pkt[183];
	assign obs_pkt0_pc = fetch_pkt[107-:32];
	assign obs_pkt0_inst = fetch_pkt[139-:32];
	assign obs_pkt0_pred_taken = fetch_pkt[42];
	assign obs_pkt0_pred_target = fetch_pkt[41-:32];
	assign obs_pkt0_pred_ghr = fetch_pkt[9-:5];
	assign obs_pkt0_pred_tos = fetch_pkt[4-:5];
	wire [6:0] op0 = fetch_pkt[114-:7];
	wire [6:0] op1 = fetch_pkt[254-:7];
	wire pkt0_is_br = ((op0 == 7'b1100011) || (op0 == 7'b1101111)) || (op0 == 7'b1100111);
	wire pkt1_is_br = ((op1 == 7'b1100011) || (op1 == 7'b1101111)) || (op1 == 7'b1100111);
	wire pkt0_is_pure_call = ((fetch_pkt[43] && ((op0 == 7'b1101111) || (op0 == 7'b1100111))) && (fetch_pkt[119-:5] == 5'd1)) && !((op0 == 7'b1100111) && (fetch_pkt[127-:5] == 5'd1));
	reg btb_sh_trained;
	reg [31:0] btb_sh_pc;
	reg [4:0] btb_sh_ghr;
	reg [31:0] btb_sh_target;
	reg past_valid;
	reg prev_nonbr0_accepted;
	reg [31:0] prev_nonbr0_expected_pc;
	reg prev_stalled;
	reg [31:0] prev_pc;
	reg [4:0] prev_ghr;
	reg [4:0] prev_tos;
	reg prev_target_mispred;
	reg [31:0] prev_redir_target;
	reg [4:0] prev_expect_ghr;
	reg [4:0] prev_expect_tos;
	reg await_redir_fetch;
	reg [31:0] await_redir_pc;
	reg prev_call0_good_retire;
	reg [4:0] prev_expect_call_tos;
	reg saw_pred_taken_then_target_mispred;
	wire signed [4:0] tos0_s = fetch_pkt[4-:5];
	wire [4:0] next_call_tos = (tos0_s == -5'sd1 ? 5'd0 : {1'b0, fetch_pkt[3-:4] + 4'd1});
	wire signed [4:0] ras_upd_s = ras_update_tos;
	wire bus_load_issued = (fetch_mem_out[33-:2] == 2'h1) && fetch_mem_grant;
	assign env_ok = ((((((((redirect_target[31:16] == 16'b0000000000000000) && (redirect_target[1:0] == 2'b00)) && (bp_update_pc[31:16] == 16'b0000000000000000)) && (bp_update_pc[1:0] == 2'b00)) && (bp_actual_target[31:16] == 16'b0000000000000000)) && (bp_actual_target[1:0] == 2'b00)) && (!redirect_valid || ((ras_upd_s >= -5'sd1) && (ras_upd_s <= 5'sd15)))) && ((mem_response == 4'd0) || bus_load_issued)) && ((mem_response == 4'd0) || (mem_tag != mem_response));
	wire stall_no_update = (!redirect_valid && !bp_update_en) && !fetch_pkt[43];
	wire target_only_mispred_now = ((redirect_valid && bp_update_en) && bp_actual_taken) && bp_update_pred_taken;
	wire btb_idx_match = (fetch_pkt[82-:5] ^ fetch_pkt[9-:5]) == (btb_sh_pc[6:2] ^ btb_sh_ghr);
	wire btb_tag_match = fetch_pkt[107-:25] == btb_sh_pc[31:7];
	assign obs_btb_alias_trained = btb_sh_trained;
	always @(posedge clock)
		if (reset) begin
			past_valid <= 1'b0;
			btb_sh_trained <= 1'b0;
			btb_sh_pc <= 32'b00000000000000000000000000000000;
			btb_sh_ghr <= 5'b00000;
			btb_sh_target <= 32'b00000000000000000000000000000000;
			prev_nonbr0_accepted <= 1'b0;
			prev_nonbr0_expected_pc <= 32'b00000000000000000000000000000000;
			prev_stalled <= 1'b0;
			prev_pc <= 32'b00000000000000000000000000000000;
			prev_ghr <= 5'b00000;
			prev_tos <= 5'b11111;
			prev_target_mispred <= 1'b0;
			prev_redir_target <= 32'b00000000000000000000000000000000;
			prev_expect_ghr <= 5'b00000;
			prev_expect_tos <= 5'b11111;
			await_redir_fetch <= 1'b0;
			await_redir_pc <= 32'b00000000000000000000000000000000;
			prev_call0_good_retire <= 1'b0;
			prev_expect_call_tos <= 5'b00000;
			saw_pred_taken_then_target_mispred <= 1'b0;
		end
		else begin
			past_valid <= 1'b1;
			if ((bp_update_en && bp_actual_taken) && (bp_actual_target != 32'b00000000000000000000000000000000)) begin
				btb_sh_trained <= 1'b1;
				btb_sh_pc <= bp_update_pc;
				btb_sh_ghr <= bp_update_ghr;
				btb_sh_target <= bp_actual_target;
			end
			prev_nonbr0_accepted <= ((fetch_pkt[43] && !pkt0_is_br) && !(fetch_pkt[183] && fetch_pkt[182])) && !redirect_valid;
			prev_nonbr0_expected_pc <= (fetch_pkt[183] ? fetch_pkt[107-:32] + 32'd8 : fetch_pkt[107-:32] + 32'd4);
			prev_stalled <= stall_no_update;
			prev_pc <= fetch_pkt[107-:32];
			prev_ghr <= fetch_pkt[9-:5];
			prev_tos <= fetch_pkt[4-:5];
			prev_target_mispred <= target_only_mispred_now;
			prev_redir_target <= redirect_target;
			prev_expect_ghr <= {bp_update_ghr[3:0], bp_actual_taken};
			prev_expect_tos <= ras_update_tos;
			if (target_only_mispred_now) begin
				await_redir_fetch <= 1'b1;
				await_redir_pc <= redirect_target;
				if (btb_sh_trained && (redirect_target != btb_sh_target))
					saw_pred_taken_then_target_mispred <= 1'b1;
			end
			else if (redirect_valid) begin
				await_redir_fetch <= 1'b0;
				saw_pred_taken_then_target_mispred <= 1'b0;
			end
			else if (fetch_pkt[43])
				await_redir_fetch <= 1'b0;
			prev_call0_good_retire <= ((pkt0_is_pure_call && !fetch_pkt[183]) && bp_update_en) && !redirect_valid;
			prev_expect_call_tos <= next_call_tos;
		end
	assign p5_btb_alias_no_redirect = (((!fetch_pkt[43] || pkt0_is_br) || !fetch_pkt[42]) && ((!fetch_pkt[183] || pkt1_is_br) || !fetch_pkt[182])) && (((!past_valid || !prev_nonbr0_accepted) || redirect_valid) || (fetch_pkt[107-:32] == prev_nonbr0_expected_pc));
	assign p5_slot0_taken_squashes_slot1 = !(fetch_pkt[43] && fetch_pkt[42]) || !fetch_pkt[183];
	assign p5_stall_holds_pc_and_history = ((!past_valid || !prev_stalled) || redirect_valid) || (((fetch_pkt[107-:32] == prev_pc) && (fetch_pkt[9-:5] == prev_ghr)) && (fetch_pkt[4-:5] == prev_tos));
	assign p5_target_mispred_recovers_all = (((!past_valid || !prev_target_mispred) || redirect_valid) || (((fetch_pkt[107-:32] == prev_redir_target) && (fetch_pkt[9-:5] == prev_expect_ghr)) && (fetch_pkt[4-:5] == prev_expect_tos))) && ((!await_redir_fetch || redirect_valid) || (fetch_pkt[107-:32] == await_redir_pc));
	assign p5_f1_good_retire_preserves_ras = ((!past_valid || !prev_call0_good_retire) || redirect_valid) || (fetch_pkt[4-:5] == prev_expect_call_tos);
	assign c_true_btb_alias_blocked = (((((past_valid && btb_sh_trained) && fetch_pkt[43]) && !pkt0_is_br) && btb_idx_match) && btb_tag_match) && !fetch_pkt[42];
	assign c_target_only_mispred_recover_fetch = ((((past_valid && await_redir_fetch) && saw_pred_taken_then_target_mispred) && fetch_pkt[43]) && (fetch_pkt[107-:32] == await_redir_pc)) && (await_redir_pc != 32'b00000000000000000000000000000000);
	assign c_stall_freezes_ghr_ras = (((past_valid && prev_stalled) && !redirect_valid) && (fetch_pkt[107-:32] != 32'b00000000000000000000000000000000)) && (fetch_pkt[9-:5] == prev_ghr);
	initial _sv2v_0 = 0;
endmodule