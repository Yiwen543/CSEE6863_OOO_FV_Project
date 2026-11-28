#include <cstdint>
#include <cstdio>
#include "Vfv_rs_issue_wrap.h"
#include "verilated.h"

static void step(Vfv_rs_issue_wrap* t) {
    t->clock = 0; t->eval();
    t->clock = 1; t->eval();
}

int main() {
    auto* t = new Vfv_rs_issue_wrap;
    int fails = 0;

    // -----------------------------------------------------------------
    // Test 1: Isolated RS + stage_is (N1):
    // Dispatch 3 ready insts so watched_inst (tag=0xF) lands in slot 2!
    // Then every cycle while slot 0/1 frees, refill slot 0 with a younger ready inst.
    // Check if watched_inst starves past 8 cycles (and up to 50 cycles!).
    // -----------------------------------------------------------------
    t->reset = 1; t->flush = 0; t->ex_ready = 0;
    t->disp_en_0 = 0; t->disp_en_1 = 0;
    t->cdb0_valid = 0; t->cdb1_valid = 0;
    t->start_watch_slot0 = 0; t->start_watch_slot1 = 0;
    step(t); step(t);
    t->reset = 0;

    // Cycle 1: Fill slot 0 (tag=1) and slot 1 (tag=2) while ex_ready=0
    t->ex_ready = 0;
    t->disp_en_0 = 1; t->disp_tag_0 = 1; t->disp_s1_rdy_0 = 1; t->disp_s2_rdy_0 = 1;
    t->disp_en_1 = 1; t->disp_tag_1 = 2; t->disp_s1_rdy_1 = 1; t->disp_s2_rdy_1 = 1;
    step(t);

    // Cycle 2: Put watched_inst (tag=0xF) into slot 2!
    t->ex_ready = 0;
    t->disp_en_0 = 1; t->disp_tag_0 = 0xF; t->disp_s1_rdy_0 = 1; t->disp_s2_rdy_0 = 1;
    t->start_watch_slot0 = 1;
    t->disp_en_1 = 0;
    step(t);
    t->start_watch_slot0 = 0;

    // Cycles 3..52: ex_ready=1 every cycle, continuously dispatch 1 competing ready inst per cycle
    int issued_cycle = -1;
    bool violated_bound_8 = false;
    for (int cyc = 1; cyc <= 50; cyc++) {
        t->ex_ready = 1;
        t->disp_en_0 = 1; t->disp_tag_0 = (cyc % 14) + 1; t->disp_s1_rdy_0 = 1; t->disp_s2_rdy_0 = 1;
        t->disp_en_1 = 0;
        t->clock = 0; t->eval();
        if (!t->p6_bounded_issue_8) violated_bound_8 = true;
        if (t->c_watched_issued && issued_cycle < 0) issued_cycle = cyc;
        t->clock = 1; t->eval();
    }

    std::printf("[RS_N1_ISOLATED] watched_inst_in_slot2 issued_cycle=%d violated_bound_8=%d -> %s\n",
                issued_cycle, (int)violated_bound_8,
                (issued_cycle > 0 && !violated_bound_8) ? "PASS" : "FAIL (STARVED — BUG N1!)");
    if (!(issued_cycle > 0 && !violated_bound_8)) fails++;

    // -----------------------------------------------------------------
    // Test 2: Finite ROB (ROB_SZ=16) + In-Order Retire Backpressure Simulation:
    // Same scenario, EXCEPT once 13 younger insts have been dispatched behind watched_inst
    // (total ROB occupancy = 15 => rob_full=1 because watched_inst hasn't completed to retire!),
    // dispatch MUST stall (rob_full blocks new competing traffic).
    // Measure exact worst-case delay under finite ROB!
    // -----------------------------------------------------------------
    t->reset = 1; t->ex_ready = 0; t->disp_en_0 = 0; t->disp_en_1 = 0;
    step(t); step(t);
    t->reset = 0;

    // Fill slot 0 (tag=1, older) and slot 1 (tag=2, older)
    t->ex_ready = 0;
    t->disp_en_0 = 1; t->disp_tag_0 = 1; t->disp_s1_rdy_0 = 1; t->disp_s2_rdy_0 = 1;
    t->disp_en_1 = 1; t->disp_tag_1 = 2; t->disp_s1_rdy_1 = 1; t->disp_s2_rdy_1 = 1;
    step(t);
    // Put watched_inst (tag=0xF) in slot 2
    t->disp_en_0 = 1; t->disp_tag_0 = 0xF; t->disp_s1_rdy_0 = 1; t->disp_s2_rdy_0 = 1;
    t->start_watch_slot0 = 1; t->disp_en_1 = 0;
    step(t);
    t->start_watch_slot0 = 0;

    // After slots 0 and 1 issue & retire (2 older insts), watched_inst becomes ROB head!
    // At most ROB_SZ - 2 = 14 younger insts can enter ROB before rob_full stalls dispatch!
    int rob_younger_dispatched = 0;
    int issued_with_rob = -1;
    for (int cyc = 1; cyc <= 40; cyc++) {
        t->ex_ready = 1;
        bool rob_full_sim = (rob_younger_dispatched >= 14);
        t->disp_en_0 = !rob_full_sim;
        t->disp_tag_0 = (cyc % 14) + 1;
        t->disp_s1_rdy_0 = 1; t->disp_s2_rdy_0 = 1;
        t->disp_en_1 = 0;
        t->clock = 0; t->eval();
        if (t->c_watched_issued && issued_with_rob < 0) issued_with_rob = cyc;
        t->clock = 1; t->eval();
        if (!rob_full_sim && issued_with_rob < 0) rob_younger_dispatched++;
    }
    std::printf("[RS_N1_FINITE_ROB] watched_inst issued_cycle=%d (younger_dispatched=%d before rob_full)\n",
                issued_with_rob, rob_younger_dispatched);

    delete t;
    return fails ? 1 : 0;
}
