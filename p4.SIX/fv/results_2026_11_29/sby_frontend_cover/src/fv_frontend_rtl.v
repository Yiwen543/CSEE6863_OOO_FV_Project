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
module fv_frontend_wrap (
	clock,
	reset,
	fetch_pc_0,
	inst_0,
	inst_1,
	valid_0,
	valid_1,
	bp_update_en,
	bp_update_pc,
	bp_actual_taken,
	bp_actual_target,
	bp_update_pred_taken,
	bp_update_ghr,
	pipeline_flush,
	ras_update_tos,
	env_ok,
	p5_h2_nonbranch_never_taken,
	p5_ras_call_ret_match,
	p_f1_ras_not_corrupted_on_good_retire,
	p_f2_ghr_restored_on_target_mispred,
	c_btb_alias_blocked,
	c_ras_call_then_ret
);
	input wire clock;
	input wire reset;
	input wire [31:0] fetch_pc_0;
	input wire [31:0] inst_0;
	input wire [31:0] inst_1;
	input wire valid_0;
	input wire valid_1;
	input wire bp_update_en;
	input wire [31:0] bp_update_pc;
	input wire bp_actual_taken;
	input wire [31:0] bp_actual_target;
	input wire bp_update_pred_taken;
	input wire [4:0] bp_update_ghr;
	input wire pipeline_flush;
	input wire [4:0] ras_update_tos;
	output wire env_ok;
	output wire p5_h2_nonbranch_never_taken;
	output wire p5_ras_call_ret_match;
	output wire p_f1_ras_not_corrupted_on_good_retire;
	output wire p_f2_ghr_restored_on_target_mispred;
	output wire c_btb_alias_blocked;
	output wire c_ras_call_then_ret;
	wire is_branch_0 = ((inst_0[6:0] == 7'b1100011) || (inst_0[6:0] == 7'b1101111)) || (inst_0[6:0] == 7'b1100111);
	wire is_branch_1 = ((inst_1[6:0] == 7'b1100011) || (inst_1[6:0] == 7'b1101111)) || (inst_1[6:0] == 7'b1100111);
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
	wire signed [4:0] ras_update_tos_s;
	assign ras_update_tos_s = ras_update_tos;
	wire pred_taken_0_final = (is_ret_0 && ras_valid_0 ? 1'b1 : pred_taken_0);
	wire valid_1_ras = valid_1 && !pred_taken_0_final;
	branch_predictor u_bp(
		.clk(clock),
		.reset(reset),
		.fetch_pc_0(fetch_pc_0),
		.fetch_pc_1(fetch_pc_0 + 32'd4),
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
		.flush(pipeline_flush),
		.update_pc(bp_update_pc),
		.actual_taken(bp_actual_taken),
		.actual_target(bp_actual_target),
		.update_pred_taken(bp_update_pred_taken),
		.update_ghr(bp_update_ghr)
	);
	ras #(.DEPTH(16)) u_ras(
		.clk(clock),
		.reset(reset),
		.inst_0(inst_0),
		.inst_1(inst_1),
		.pc_0(fetch_pc_0),
		.pc_1(fetch_pc_0 + 32'd4),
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
		.update_en(pipeline_flush),
		.update_tos(ras_update_tos_s)
	);
	reg past_valid;
	reg prev_was_pure_call;
	reg [31:0] prev_call_ret_pc;
	reg prev_good_br_retire;
	reg signed [4:0] prev_tos_after_call;
	reg prev_target_mispred;
	reg [4:0] prev_expected_ghr;
	always @(posedge clock)
		if (reset) begin
			past_valid <= 1'b0;
			prev_was_pure_call <= 1'b0;
			prev_call_ret_pc <= 1'sb0;
			prev_good_br_retire <= 1'b0;
			prev_tos_after_call <= -5'sd1;
			prev_target_mispred <= 1'b0;
			prev_expected_ghr <= 1'sb0;
		end
		else begin
			past_valid <= 1'b1;
			prev_was_pure_call <= ((is_call_0 && !is_ret_0) && !valid_1_ras) && !pipeline_flush;
			prev_call_ret_pc <= fetch_pc_0 + 32'd4;
			prev_good_br_retire <= bp_update_en && !pipeline_flush;
			prev_tos_after_call <= (pred_tos_0 == -5'sd1 ? 5'sd0 : {1'b0, pred_tos_0[3:0] + 4'd1});
			prev_target_mispred <= ((bp_update_en && pipeline_flush) && bp_actual_taken) && bp_update_pred_taken;
			prev_expected_ghr <= {bp_update_ghr[3:0], bp_actual_taken};
		end
	assign env_ok = ((fetch_pc_0[1:0] == 2'b00) && (!valid_1 || (valid_0 && !fetch_pc_0[2]))) && (!pipeline_flush || bp_update_en);
	assign p5_h2_nonbranch_never_taken = ((!valid_0 || is_branch_0) || !pred_taken_0_final) && ((!valid_1 || is_branch_1) || !pred_taken_1);
	assign p5_ras_call_ret_match = (!past_valid || !((prev_was_pure_call && !prev_good_br_retire) && is_ret_0)) || (ras_valid_0 && (ras_target_0 == prev_call_ret_pc));
	assign p_f1_ras_not_corrupted_on_good_retire = (!past_valid || !(prev_was_pure_call && prev_good_br_retire)) || (pred_tos_0 == prev_tos_after_call);
	assign p_f2_ghr_restored_on_target_mispred = (!past_valid || !prev_target_mispred) || (pred_ghr_0 == prev_expected_ghr);
	assign c_btb_alias_blocked = ((past_valid && valid_0) && !is_branch_0) && !pred_taken_0;
	assign c_ras_call_then_ret = (((past_valid && prev_was_pure_call) && is_ret_0) && ras_valid_0) && (ras_target_0 == prev_call_ret_pc);
endmodule