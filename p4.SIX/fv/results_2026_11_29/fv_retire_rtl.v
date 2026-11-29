module stage_retire (
	clock,
	reset,
	flush,
	rob_retire_valid,
	rob_retire_has_dest,
	rob_retire_dest_reg,
	rob_retire_value,
	rob_retire_npc,
	rob_retire_halt,
	rob_retire_illegal,
	rob_retire_is_store,
	rob_retire_dest_tag,
	rob_retire_branch_target,
	rob_retire_is_branch,
	rob_retire_branch_taken,
	rob_retire_pred_taken,
	rob_retire_pred_target,
	rob_retire_en,
	wb_regfile_en,
	wb_regfile_idx,
	wb_regfile_data,
	mt_commit_en,
	mt_commit_has_dest,
	mt_commit_dest_reg,
	mt_commit_dest_tag,
	retire_fire,
	retire_halt,
	retire_illegal,
	store_retire_en,
	store_retire_rob_tag,
	sq_empty,
	sq_has_committed_stores,
	dcache_store_pending,
	branch_flush_en,
	branch_flush_pc,
	bp_update_en,
	bp_update_pc,
	bp_actual_taken,
	bp_actual_target,
	bp_update_pred_taken,
	bp_update_rob_tag
);
	reg _sv2v_0;
	input wire clock;
	input wire reset;
	input wire flush;
	input wire [1:0] rob_retire_valid;
	input wire [1:0] rob_retire_has_dest;
	input wire [9:0] rob_retire_dest_reg;
	input wire [63:0] rob_retire_value;
	input wire [63:0] rob_retire_npc;
	input wire [1:0] rob_retire_halt;
	input wire [1:0] rob_retire_illegal;
	input wire [1:0] rob_retire_is_store;
	input wire [7:0] rob_retire_dest_tag;
	input wire [63:0] rob_retire_branch_target;
	input wire [1:0] rob_retire_is_branch;
	input wire [1:0] rob_retire_branch_taken;
	input wire [1:0] rob_retire_pred_taken;
	input wire [63:0] rob_retire_pred_target;
	output reg [1:0] rob_retire_en;
	output reg [1:0] wb_regfile_en;
	output reg [9:0] wb_regfile_idx;
	output reg [63:0] wb_regfile_data;
	output reg [1:0] mt_commit_en;
	output reg [1:0] mt_commit_has_dest;
	output reg [9:0] mt_commit_dest_reg;
	output reg [7:0] mt_commit_dest_tag;
	output reg [1:0] retire_fire;
	output reg [1:0] retire_halt;
	output reg [1:0] retire_illegal;
	output reg [1:0] store_retire_en;
	output reg [7:0] store_retire_rob_tag;
	input wire sq_empty;
	input wire sq_has_committed_stores;
	input wire dcache_store_pending;
	output reg branch_flush_en;
	output reg [31:0] branch_flush_pc;
	output reg bp_update_en;
	output reg [31:0] bp_update_pc;
	output reg bp_actual_taken;
	output reg [31:0] bp_actual_target;
	output reg bp_update_pred_taken;
	output reg [3:0] bp_update_rob_tag;
	wire wfi_stall_0;
	wire wfi_stall_1;
	assign wfi_stall_0 = (rob_retire_valid[0] && rob_retire_halt[0]) && (sq_has_committed_stores || dcache_store_pending);
	assign wfi_stall_1 = (rob_retire_valid[1] && rob_retire_halt[1]) && (sq_has_committed_stores || dcache_store_pending);
	reg flush_from_0;
	reg flush_from_1;
	reg [31:0] flush_pc_0;
	reg [31:0] flush_pc_1;
	wire structural_store_conflict;
	assign structural_store_conflict = rob_retire_is_store[0] && rob_retire_is_store[1];
	wire exception_in_0;
	wire exception_in_1;
	assign exception_in_0 = rob_retire_halt[0] || rob_retire_illegal[0];
	assign exception_in_1 = rob_retire_halt[1] || rob_retire_illegal[1];
	wire retire0_will_fire;
	wire retire1_will_fire;
	assign retire0_will_fire = rob_retire_valid[0] && !wfi_stall_0;
	assign retire1_will_fire = ((((rob_retire_valid[1] && !wfi_stall_1) && retire0_will_fire) && !exception_in_0) && !structural_store_conflict) && !exception_in_1;
	always @(*) begin
		if (_sv2v_0)
			;
		flush_from_0 = 1'b0;
		flush_pc_0 = 1'sb0;
		flush_from_1 = 1'b0;
		flush_pc_1 = 1'sb0;
		if (retire0_will_fire) begin
			if (rob_retire_is_branch[0]) begin
				if ((rob_retire_branch_taken[0] != rob_retire_pred_taken[0]) || (rob_retire_branch_taken[0] && (rob_retire_branch_target[0+:32] != rob_retire_pred_target[0+:32]))) begin
					flush_from_0 = 1'b1;
					flush_pc_0 = (rob_retire_branch_taken[0] ? rob_retire_branch_target[0+:32] : rob_retire_npc[0+:32]);
				end
			end
			else if (rob_retire_pred_taken[0]) begin
				flush_from_0 = 1'b1;
				flush_pc_0 = rob_retire_npc[0+:32];
			end
		end
		if (retire1_will_fire && !flush_from_0) begin
			if (rob_retire_is_branch[1]) begin
				if ((rob_retire_branch_taken[1] != rob_retire_pred_taken[1]) || (rob_retire_branch_taken[1] && (rob_retire_branch_target[32+:32] != rob_retire_pred_target[32+:32]))) begin
					flush_from_1 = 1'b1;
					flush_pc_1 = (rob_retire_branch_taken[1] ? rob_retire_branch_target[32+:32] : rob_retire_npc[32+:32]);
				end
			end
			else if (rob_retire_pred_taken[1]) begin
				flush_from_1 = 1'b1;
				flush_pc_1 = rob_retire_npc[32+:32];
			end
		end
	end
	always @(*) begin
		if (_sv2v_0)
			;
		branch_flush_en = flush_from_0 | flush_from_1;
		branch_flush_pc = (flush_from_0 ? flush_pc_0 : flush_pc_1);
		retire_fire[0] = rob_retire_valid[0] && !wfi_stall_0;
		rob_retire_en[0] = retire_fire[0];
		wb_regfile_en[0] = (retire_fire[0] && rob_retire_has_dest[0]) && (rob_retire_dest_reg[0+:5] != 5'd0);
		wb_regfile_idx[0+:5] = rob_retire_dest_reg[0+:5];
		wb_regfile_data[0+:32] = rob_retire_value[0+:32];
		mt_commit_en[0] = retire_fire[0];
		mt_commit_has_dest[0] = rob_retire_has_dest[0];
		mt_commit_dest_reg[0+:5] = rob_retire_dest_reg[0+:5];
		mt_commit_dest_tag[0+:4] = rob_retire_dest_tag[0+:4];
		retire_halt[0] = retire_fire[0] && rob_retire_halt[0];
		retire_illegal[0] = retire_fire[0] && rob_retire_illegal[0];
		store_retire_en[0] = retire_fire[0] && rob_retire_is_store[0];
		store_retire_rob_tag[0+:4] = rob_retire_dest_tag[0+:4];
		retire_fire[1] = (((((rob_retire_valid[1] && !wfi_stall_1) && !flush_from_0) && retire_fire[0]) && !exception_in_0) && !structural_store_conflict) && !exception_in_1;
		rob_retire_en[1] = retire_fire[1];
		wb_regfile_en[1] = (retire_fire[1] && rob_retire_has_dest[1]) && (rob_retire_dest_reg[5+:5] != 5'd0);
		wb_regfile_idx[5+:5] = rob_retire_dest_reg[5+:5];
		wb_regfile_data[32+:32] = rob_retire_value[32+:32];
		mt_commit_en[1] = retire_fire[1];
		mt_commit_has_dest[1] = rob_retire_has_dest[1];
		mt_commit_dest_reg[5+:5] = rob_retire_dest_reg[5+:5];
		mt_commit_dest_tag[4+:4] = rob_retire_dest_tag[4+:4];
		retire_halt[1] = retire_fire[1] && rob_retire_halt[1];
		retire_illegal[1] = retire_fire[1] && rob_retire_illegal[1];
		store_retire_en[1] = retire_fire[1] && rob_retire_is_store[1];
		store_retire_rob_tag[4+:4] = rob_retire_dest_tag[4+:4];
		if ((flush_from_1 && retire_fire[1]) && rob_retire_is_branch[1]) begin
			bp_update_en = 1'b1;
			bp_update_pc = rob_retire_npc[32+:32] - 4;
			bp_actual_taken = rob_retire_branch_taken[1];
			bp_actual_target = rob_retire_branch_target[32+:32];
			bp_update_pred_taken = rob_retire_pred_taken[1];
			bp_update_rob_tag = rob_retire_dest_tag[4+:4];
		end
		else if (retire_fire[0] && rob_retire_is_branch[0]) begin
			bp_update_en = 1'b1;
			bp_update_pc = rob_retire_npc[0+:32] - 4;
			bp_actual_taken = rob_retire_branch_taken[0];
			bp_actual_target = rob_retire_branch_target[0+:32];
			bp_update_pred_taken = rob_retire_pred_taken[0];
			bp_update_rob_tag = rob_retire_dest_tag[0+:4];
		end
		else if (retire_fire[1] && rob_retire_is_branch[1]) begin
			bp_update_en = 1'b1;
			bp_update_pc = rob_retire_npc[32+:32] - 4;
			bp_actual_taken = rob_retire_branch_taken[1];
			bp_actual_target = rob_retire_branch_target[32+:32];
			bp_update_pred_taken = rob_retire_pred_taken[1];
			bp_update_rob_tag = rob_retire_dest_tag[4+:4];
		end
		else begin
			bp_update_en = 1'b0;
			bp_update_pc = 1'sb0;
			bp_actual_taken = 1'b0;
			bp_actual_target = 1'sb0;
			bp_update_pred_taken = 1'b0;
			bp_update_rob_tag = 1'sb0;
		end
	end
	initial _sv2v_0 = 0;
endmodule
module fv_retire_wrap (
	clock,
	reset,
	flush,
	rob_retire_valid_0,
	rob_retire_valid_1,
	rob_retire_has_dest_0,
	rob_retire_has_dest_1,
	rob_retire_dest_reg_0,
	rob_retire_dest_reg_1,
	rob_retire_value_0,
	rob_retire_value_1,
	rob_retire_npc_0,
	rob_retire_npc_1,
	rob_retire_halt_0,
	rob_retire_halt_1,
	rob_retire_illegal_0,
	rob_retire_illegal_1,
	rob_retire_is_store_0,
	rob_retire_is_store_1,
	rob_retire_dest_tag_0,
	rob_retire_dest_tag_1,
	rob_retire_branch_target_0,
	rob_retire_branch_target_1,
	rob_retire_is_branch_0,
	rob_retire_is_branch_1,
	rob_retire_branch_taken_0,
	rob_retire_branch_taken_1,
	rob_retire_pred_taken_0,
	rob_retire_pred_taken_1,
	rob_retire_pred_target_0,
	rob_retire_pred_target_1,
	sq_empty,
	sq_has_committed_stores,
	dcache_store_pending,
	env_ok,
	p1_no_phantom_flush,
	p1_in_order_retire,
	p1_slot0_mispred_blocks_slot1,
	p1_no_dual_store,
	p1_x0_no_wb,
	p2_wfi_waits_committed,
	p2_wfi_not_blocked_by_spec_sq,
	p_r1_no_retire_after_halt0,
	p_r2_slot1_mispred_recovery,
	c_dual_retire,
	c_slot1_blocked_by_slot0,
	c_slot1_target_mispred_recovery,
	c_wfi_blocked_then_released,
	c_wfi_spec_sq_ok
);
	input wire clock;
	input wire reset;
	input wire flush;
	input wire rob_retire_valid_0;
	input wire rob_retire_valid_1;
	input wire rob_retire_has_dest_0;
	input wire rob_retire_has_dest_1;
	input wire [4:0] rob_retire_dest_reg_0;
	input wire [4:0] rob_retire_dest_reg_1;
	input wire [31:0] rob_retire_value_0;
	input wire [31:0] rob_retire_value_1;
	input wire [31:0] rob_retire_npc_0;
	input wire [31:0] rob_retire_npc_1;
	input wire rob_retire_halt_0;
	input wire rob_retire_halt_1;
	input wire rob_retire_illegal_0;
	input wire rob_retire_illegal_1;
	input wire rob_retire_is_store_0;
	input wire rob_retire_is_store_1;
	input wire [3:0] rob_retire_dest_tag_0;
	input wire [3:0] rob_retire_dest_tag_1;
	input wire [31:0] rob_retire_branch_target_0;
	input wire [31:0] rob_retire_branch_target_1;
	input wire rob_retire_is_branch_0;
	input wire rob_retire_is_branch_1;
	input wire rob_retire_branch_taken_0;
	input wire rob_retire_branch_taken_1;
	input wire rob_retire_pred_taken_0;
	input wire rob_retire_pred_taken_1;
	input wire [31:0] rob_retire_pred_target_0;
	input wire [31:0] rob_retire_pred_target_1;
	input wire sq_empty;
	input wire sq_has_committed_stores;
	input wire dcache_store_pending;
	output wire env_ok;
	output wire p1_no_phantom_flush;
	output wire p1_in_order_retire;
	output wire p1_slot0_mispred_blocks_slot1;
	output wire p1_no_dual_store;
	output wire p1_x0_no_wb;
	output wire p2_wfi_waits_committed;
	output wire p2_wfi_not_blocked_by_spec_sq;
	output wire p_r1_no_retire_after_halt0;
	output wire p_r2_slot1_mispred_recovery;
	output wire c_dual_retire;
	output wire c_slot1_blocked_by_slot0;
	output wire c_slot1_target_mispred_recovery;
	output wire c_wfi_blocked_then_released;
	output wire c_wfi_spec_sq_ok;
	wire [1:0] rob_retire_valid;
	wire [1:0] rob_retire_has_dest;
	wire [9:0] rob_retire_dest_reg;
	wire [63:0] rob_retire_value;
	wire [63:0] rob_retire_npc;
	wire [1:0] rob_retire_halt;
	wire [1:0] rob_retire_illegal;
	wire [1:0] rob_retire_is_store;
	wire [7:0] rob_retire_dest_tag;
	wire [63:0] rob_retire_branch_target;
	wire [1:0] rob_retire_is_branch;
	wire [1:0] rob_retire_branch_taken;
	wire [1:0] rob_retire_pred_taken;
	wire [63:0] rob_retire_pred_target;
	assign rob_retire_valid[0] = rob_retire_valid_0;
	assign rob_retire_valid[1] = rob_retire_valid_1;
	assign rob_retire_has_dest[0] = rob_retire_has_dest_0;
	assign rob_retire_has_dest[1] = rob_retire_has_dest_1;
	assign rob_retire_dest_reg[0+:5] = rob_retire_dest_reg_0;
	assign rob_retire_dest_reg[5+:5] = rob_retire_dest_reg_1;
	assign rob_retire_value[0+:32] = rob_retire_value_0;
	assign rob_retire_value[32+:32] = rob_retire_value_1;
	assign rob_retire_npc[0+:32] = rob_retire_npc_0;
	assign rob_retire_npc[32+:32] = rob_retire_npc_1;
	assign rob_retire_halt[0] = rob_retire_halt_0;
	assign rob_retire_halt[1] = rob_retire_halt_1;
	assign rob_retire_illegal[0] = rob_retire_illegal_0;
	assign rob_retire_illegal[1] = rob_retire_illegal_1;
	assign rob_retire_is_store[0] = rob_retire_is_store_0;
	assign rob_retire_is_store[1] = rob_retire_is_store_1;
	assign rob_retire_dest_tag[0+:4] = rob_retire_dest_tag_0;
	assign rob_retire_dest_tag[4+:4] = rob_retire_dest_tag_1;
	assign rob_retire_branch_target[0+:32] = rob_retire_branch_target_0;
	assign rob_retire_branch_target[32+:32] = rob_retire_branch_target_1;
	assign rob_retire_is_branch[0] = rob_retire_is_branch_0;
	assign rob_retire_is_branch[1] = rob_retire_is_branch_1;
	assign rob_retire_branch_taken[0] = rob_retire_branch_taken_0;
	assign rob_retire_branch_taken[1] = rob_retire_branch_taken_1;
	assign rob_retire_pred_taken[0] = rob_retire_pred_taken_0;
	assign rob_retire_pred_taken[1] = rob_retire_pred_taken_1;
	assign rob_retire_pred_target[0+:32] = rob_retire_pred_target_0;
	assign rob_retire_pred_target[32+:32] = rob_retire_pred_target_1;
	wire [1:0] rob_retire_en;
	wire [1:0] wb_regfile_en;
	wire [9:0] wb_regfile_idx;
	wire [63:0] wb_regfile_data;
	wire [1:0] mt_commit_en;
	wire [1:0] mt_commit_has_dest;
	wire [9:0] mt_commit_dest_reg;
	wire [7:0] mt_commit_dest_tag;
	wire [1:0] retire_fire;
	wire [1:0] retire_halt;
	wire [1:0] retire_illegal;
	wire [1:0] store_retire_en;
	wire [7:0] store_retire_rob_tag;
	wire branch_flush_en;
	wire [31:0] branch_flush_pc;
	wire bp_update_en;
	wire [31:0] bp_update_pc;
	wire bp_actual_taken;
	wire [31:0] bp_actual_target;
	wire bp_update_pred_taken;
	wire [3:0] bp_update_rob_tag;
	stage_retire dut(
		.clock(clock),
		.reset(reset),
		.flush(flush),
		.rob_retire_valid(rob_retire_valid),
		.rob_retire_has_dest(rob_retire_has_dest),
		.rob_retire_dest_reg(rob_retire_dest_reg),
		.rob_retire_value(rob_retire_value),
		.rob_retire_npc(rob_retire_npc),
		.rob_retire_halt(rob_retire_halt),
		.rob_retire_illegal(rob_retire_illegal),
		.rob_retire_is_store(rob_retire_is_store),
		.rob_retire_dest_tag(rob_retire_dest_tag),
		.rob_retire_branch_target(rob_retire_branch_target),
		.rob_retire_is_branch(rob_retire_is_branch),
		.rob_retire_branch_taken(rob_retire_branch_taken),
		.rob_retire_pred_taken(rob_retire_pred_taken),
		.rob_retire_pred_target(rob_retire_pred_target),
		.rob_retire_en(rob_retire_en),
		.wb_regfile_en(wb_regfile_en),
		.wb_regfile_idx(wb_regfile_idx),
		.wb_regfile_data(wb_regfile_data),
		.mt_commit_en(mt_commit_en),
		.mt_commit_has_dest(mt_commit_has_dest),
		.mt_commit_dest_reg(mt_commit_dest_reg),
		.mt_commit_dest_tag(mt_commit_dest_tag),
		.retire_fire(retire_fire),
		.retire_halt(retire_halt),
		.retire_illegal(retire_illegal),
		.store_retire_en(store_retire_en),
		.store_retire_rob_tag(store_retire_rob_tag),
		.sq_empty(sq_empty),
		.sq_has_committed_stores(sq_has_committed_stores),
		.dcache_store_pending(dcache_store_pending),
		.branch_flush_en(branch_flush_en),
		.branch_flush_pc(branch_flush_pc),
		.bp_update_en(bp_update_en),
		.bp_update_pc(bp_update_pc),
		.bp_actual_taken(bp_actual_taken),
		.bp_actual_target(bp_actual_target),
		.bp_update_pred_taken(bp_update_pred_taken),
		.bp_update_rob_tag(bp_update_rob_tag)
	);
	wire mis_0 = (rob_retire_is_branch_0 ? (rob_retire_branch_taken_0 != rob_retire_pred_taken_0) || (rob_retire_branch_taken_0 && (rob_retire_branch_target_0 != rob_retire_pred_target_0)) : rob_retire_pred_taken_0);
	wire mis_1 = (rob_retire_is_branch_1 ? (rob_retire_branch_taken_1 != rob_retire_pred_taken_1) || (rob_retire_branch_taken_1 && (rob_retire_branch_target_1 != rob_retire_pred_target_1)) : rob_retire_pred_taken_1);
	wire [31:0] expect_flush_pc_1 = (rob_retire_branch_taken_1 ? rob_retire_branch_target_1 : rob_retire_npc_1);
	reg prev_wfi_blocked;
	wire wfi_blocked_now = ((rob_retire_valid_0 && rob_retire_halt_0) && (sq_has_committed_stores || dcache_store_pending)) && !retire_halt[0];
	always @(posedge clock)
		if (reset)
			prev_wfi_blocked <= 1'b0;
		else
			prev_wfi_blocked <= wfi_blocked_now;
	assign env_ok = (((((rob_retire_dest_tag_1 == (rob_retire_dest_tag_0 + 4'd1)) && !(rob_retire_halt_0 && (rob_retire_is_branch_0 || rob_retire_is_store_0))) && !(rob_retire_illegal_0 && (rob_retire_is_branch_0 || rob_retire_is_store_0))) && !(rob_retire_halt_1 && (rob_retire_is_branch_1 || rob_retire_is_store_1))) && !(rob_retire_illegal_1 && (rob_retire_is_branch_1 || rob_retire_is_store_1))) && !(sq_empty && sq_has_committed_stores);
	assign p1_no_phantom_flush = (!branch_flush_en || (retire_fire[0] && mis_0)) || (retire_fire[1] && mis_1);
	assign p1_in_order_retire = !retire_fire[1] || retire_fire[0];
	assign p1_slot0_mispred_blocks_slot1 = !(retire_fire[0] && mis_0) || !retire_fire[1];
	assign p1_no_dual_store = !(store_retire_en[0] && store_retire_en[1]);
	assign p1_x0_no_wb = !(wb_regfile_en[0] && (wb_regfile_idx[0+:5] == 5'd0)) && !(wb_regfile_en[1] && (wb_regfile_idx[5+:5] == 5'd0));
	assign p2_wfi_waits_committed = !(retire_halt[0] && (sq_has_committed_stores || dcache_store_pending));
	assign p2_wfi_not_blocked_by_spec_sq = !((((rob_retire_valid_0 && rob_retire_halt_0) && !sq_empty) && !sq_has_committed_stores) && !dcache_store_pending) || retire_halt[0];
	assign p_r1_no_retire_after_halt0 = !((retire_halt[0] || retire_illegal[0]) && retire_fire[1]);
	assign p_r2_slot1_mispred_recovery = !((retire_fire[1] && rob_retire_is_branch_1) && mis_1) || (((((((branch_flush_en && (branch_flush_pc == expect_flush_pc_1)) && bp_update_en) && (bp_update_rob_tag == rob_retire_dest_tag_1)) && (bp_update_pc == (rob_retire_npc_1 - 32'd4))) && (bp_actual_taken == rob_retire_branch_taken_1)) && (bp_actual_target == rob_retire_branch_target_1)) && (bp_update_pred_taken == rob_retire_pred_taken_1));
	assign c_dual_retire = ((retire_fire[0] && retire_fire[1]) && wb_regfile_en[0]) && wb_regfile_en[1];
	assign c_slot1_blocked_by_slot0 = ((rob_retire_valid_0 && rob_retire_valid_1) && (((retire_fire[0] && mis_0) || retire_halt[0]) || retire_illegal[0])) && !retire_fire[1];
	assign c_slot1_target_mispred_recovery = (((((((((retire_fire[0] && rob_retire_is_branch_0) && !mis_0) && retire_fire[1]) && rob_retire_is_branch_1) && rob_retire_branch_taken_1) && rob_retire_pred_taken_1) && (rob_retire_branch_target_1 != rob_retire_pred_target_1)) && branch_flush_en) && (branch_flush_pc == rob_retire_branch_target_1)) && (bp_update_rob_tag == rob_retire_dest_tag_1);
	assign c_wfi_blocked_then_released = ((prev_wfi_blocked && retire_halt[0]) && !sq_has_committed_stores) && !dcache_store_pending;
	assign c_wfi_spec_sq_ok = retire_halt[0] && !sq_empty;
endmodule