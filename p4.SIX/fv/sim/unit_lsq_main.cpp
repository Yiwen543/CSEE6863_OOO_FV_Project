#include <cstdint>
#include <cstdio>
#include "Vunit_lsq_top.h"
#include "verilated.h"

static void step(Vunit_lsq_top* t) {
    t->clock = 0; t->eval();
    t->clock = 1; t->eval();
}

static void clear_inputs(Vunit_lsq_top* t) {
    t->flush = 0;
    t->lsq_dispatch_en = 0; t->disp_is_load = 0; t->disp_is_store = 0;
    t->disp_rob_tag = 0; t->disp_mem_size = 2; t->disp_rd_unsigned = 0;
    t->ex_valid = 0; t->ex_lsq_idx = 0; t->ex_rob_tag = 0; t->ex_addr = 0; t->ex_store_data = 0;
    t->dcache_req_ready = 1;
    t->dcache_rsp_valid = 0; t->dcache_rsp_load_data = 0; t->dcache_rsp_rob_tag = 0; t->dcache_rsp_lsq_idx = 0;
    t->store_retire_en = 0;
}

int main() {
    auto* t = new Vunit_lsq_top;
    int fails = 0;

    // -----------------------------------------------------------------
    // Test 1: L3 — Store issued to dcache on same cycle as delayed Load RSP
    // -----------------------------------------------------------------
    clear_inputs(t);
    t->reset = 1; step(t); step(t); t->reset = 0;

    // Cycle 1: Dispatch Load (rob=1, lq_idx=0)
    clear_inputs(t);
    t->lsq_dispatch_en = 1; t->disp_is_load = 1; t->disp_rob_tag = 1; t->disp_mem_size = 2;
    step(t);
    // Cycle 2: Dispatch Store (rob=2, sq_idx=8)
    clear_inputs(t);
    t->lsq_dispatch_en = 1; t->disp_is_store = 1; t->disp_rob_tag = 2; t->disp_mem_size = 2;
    step(t);
    // Cycle 3: EX addr for Load (0x0440)
    clear_inputs(t);
    t->ex_valid = 1; t->ex_lsq_idx = 0; t->ex_rob_tag = 1; t->ex_addr = 0x0440;
    step(t);
    // Cycle 4: Load issues to dcache (miss, no same-cycle rsp); EX addr for Store (0x0400, data=0xCAFE)
    clear_inputs(t);
    t->dcache_req_ready = 1;
    t->ex_valid = 1; t->ex_lsq_idx = 8; t->ex_rob_tag = 2; t->ex_addr = 0x0400; t->ex_store_data = 0xCAFEBABE;
    t->clock = 0; t->eval();
    bool load_issued = (t->dcache_req_valid && t->dcache_req_cmd == 1);
    t->clock = 1; t->eval();
    // Cycle 5: Retire Store (rob=2) while dcache_req_ready=0
    clear_inputs(t);
    t->dcache_req_ready = 0;
    t->store_retire_en = 1;
    step(t);
    // Cycle 6: Delayed Load RSP returns (rob=1, lq_idx=0) AND dcache_req_ready=1 accepts BUS_STORE!
    clear_inputs(t);
    t->dcache_req_ready = 1;
    t->dcache_rsp_valid = 1; t->dcache_rsp_load_data = 0x11223344; t->dcache_rsp_rob_tag = 1; t->dcache_rsp_lsq_idx = 0;
    t->clock = 0; t->eval();
    bool store_accepted_cyc6 = (t->dcache_req_valid && t->dcache_req_cmd == 2 && t->dcache_req_rob_tag == 2);
    t->clock = 1; t->eval();
    // Cycle 7: Check if LSQ STILL drives the EXACT SAME BUS_STORE a second time!
    clear_inputs(t);
    t->dcache_req_ready = 1;
    t->clock = 0; t->eval();
    bool store_reissued_cyc7 = (t->dcache_req_valid && t->dcache_req_cmd == 2 && t->dcache_req_rob_tag == 2);
    t->clock = 1; t->eval();

    std::printf("[LSQ_L3] load_issued=%d store_accepted_cyc6=%d store_reissued_cyc7=%d -> %s\n",
                (int)load_issued, (int)store_accepted_cyc6, (int)store_reissued_cyc7,
                (load_issued && store_accepted_cyc6 && !store_reissued_cyc7) ? "PASS" : "FAIL (BUG L3!)");
    if (!(load_issued && store_accepted_cyc6 && !store_reissued_cyc7)) fails++;

    // -----------------------------------------------------------------
    // Test 2: Flush + store_retire_en same cycle + speculative store never drains
    // -----------------------------------------------------------------
    clear_inputs(t);
    t->reset = 1; step(t); step(t); t->reset = 0;
    // Dispatch store A (rob=1, sq=8) and store B (rob=2, sq=9)
    clear_inputs(t); t->lsq_dispatch_en = 1; t->disp_is_store = 1; t->disp_rob_tag = 1; step(t);
    clear_inputs(t); t->lsq_dispatch_en = 1; t->disp_is_store = 1; t->disp_rob_tag = 2; step(t);
    clear_inputs(t); t->ex_valid = 1; t->ex_lsq_idx = 8; t->ex_rob_tag = 1; t->ex_addr = 0x500; t->ex_store_data = 0xAAAA0001; step(t);
    clear_inputs(t); t->ex_valid = 1; t->ex_lsq_idx = 9; t->ex_rob_tag = 2; t->ex_addr = 0x504; t->ex_store_data = 0xBBBB0002; step(t);
    // Same cycle: store A retires AND branch in slot 1 flushes (store B is wrong-path!)
    clear_inputs(t); t->store_retire_en = 1; t->flush = 1; step(t);
    // Next cycle: only store A must fire to dcache; after firing, SQ must be completely empty!
    clear_inputs(t); t->dcache_req_ready = 1;
    t->clock = 0; t->eval();
    bool stA_fires = t->dcache_req_valid && (t->dcache_req_cmd == 2) && (t->dcache_req_addr == 0x500);
    t->clock = 1; t->eval();
    clear_inputs(t); t->dcache_req_ready = 1;
    t->clock = 0; t->eval();
    bool stB_blocked = !t->dcache_req_valid && t->sq_empty && !t->sq_has_committed_stores;
    t->clock = 1; t->eval();
    std::printf("[LSQ_FLUSH_RETIRE] stA_fires=%d stB_blocked_and_empty=%d -> %s\n",
                (int)stA_fires, (int)stB_blocked, (stA_fires && stB_blocked) ? "PASS" : "FAIL");
    if (!(stA_fires && stB_blocked)) fails++;

    // -----------------------------------------------------------------
    // Test 3: H3 inflight_store handover cycle forwarding
    // -----------------------------------------------------------------
    clear_inputs(t);
    t->reset = 1; step(t); step(t); t->reset = 0;
    // Store A (rob=1, sq=8) + Load B (rob=2, lq=0) to same addr 0x600
    clear_inputs(t); t->lsq_dispatch_en = 1; t->disp_is_store = 1; t->disp_rob_tag = 1; step(t);
    clear_inputs(t); t->lsq_dispatch_en = 1; t->disp_is_load  = 1; t->disp_rob_tag = 2; step(t);
    clear_inputs(t); t->ex_valid = 1; t->ex_lsq_idx = 8; t->ex_rob_tag = 1; t->ex_addr = 0x600; t->ex_store_data = 0x13572468; step(t);
    // Retire store A while dcache_req_ready=0 so it waits in SQ
    clear_inputs(t); t->store_retire_en = 1; t->dcache_req_ready = 0; step(t);
    // Store A fires to dcache (leaves SQ -> enters inflight_store!) on same cycle Load B gets EX addr
    clear_inputs(t); t->dcache_req_ready = 1;
    t->ex_valid = 1; t->ex_lsq_idx = 0; t->ex_rob_tag = 2; t->ex_addr = 0x600;
    step(t);
    // Next cycle: dcache_req_ready=0 (dcache busy in WAIT_STORE), Load B MUST forward 0x13572468 from inflight_store!
    clear_inputs(t); t->dcache_req_ready = 0;
    t->clock = 0; t->eval();
    bool h3_fwd_ok = t->load_complete_valid && (t->load_complete_tag == 2) && (t->load_complete_value == 0x13572468);
    t->clock = 1; t->eval();
    std::printf("[LSQ_H3_HANDOVER] h3_fwd_ok=%d val=0x%08x -> %s\n",
                (int)h3_fwd_ok, t->load_complete_value, h3_fwd_ok ? "PASS" : "FAIL");
    if (!h3_fwd_ok) fails++;

    delete t;
    return fails ? 1 : 0;
}
