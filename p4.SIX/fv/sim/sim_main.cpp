#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>

#include "Vsim_top.h"
#include "verilated.h"

static constexpr int MEM_BYTES = 64 * 1024;
static constexpr int MEM_LINES = MEM_BYTES / 8;
static constexpr int NUM_MEM_TAGS = 15;

// Matches test/mem.sv CACHE_MODE semantics (sampled on negedge clk)
struct PipeMem {
    uint64_t mem[MEM_LINES];
    uint64_t loaded_data[NUM_MEM_TAGS + 1];
    uint16_t cycles_left[NUM_MEM_TAGS + 1];
    bool     waiting_for_bus[NUM_MEM_TAGS + 1];
    uint16_t latency = 12; // ceil(100.0/8.5) ~ 12
    int      bp_period = 0; // if > 0, deny response every bp_period cycles (legal backpressure)
    uint64_t step_cnt = 0;

    uint8_t  mem2proc_response = 0;
    uint64_t mem2proc_data = 0;
    uint8_t  mem2proc_tag = 0;

    void reset() {
        std::memset(mem, 0, sizeof(mem));
        std::memset(loaded_data, 0, sizeof(loaded_data));
        std::memset(cycles_left, 0, sizeof(cycles_left));
        std::memset(waiting_for_bus, 0, sizeof(waiting_for_bus));
        mem2proc_response = 0;
        mem2proc_data = 0;
        mem2proc_tag = 0;
        step_cnt = 0;
    }

    bool load_hex(const std::string& path) {
        std::ifstream f(path);
        if (!f.is_open()) return false;
        std::string line;
        int idx = 0;
        while (std::getline(f, line) && idx < MEM_LINES) {
            // Trim whitespace and comments
            auto pos = line.find("//");
            if (pos != std::string::npos) line = line.substr(0, pos);
            std::stringstream ss(line);
            std::string tok;
            while (ss >> tok && idx < MEM_LINES) {
                if (tok[0] == '@') {
                    idx = std::stoul(tok.substr(1), nullptr, 16);
                } else {
                    mem[idx++] = std::stoull(tok, nullptr, 16);
                }
            }
        }
        return true;
    }

    // negedge clock step (exact mirror of test/mem.sv)
    void negedge_step(uint8_t cmd, uint32_t addr, uint64_t data) {
        step_cnt++;
        uint8_t  next_tag = 0;
        uint8_t  next_resp = 0;
        uint64_t next_data = 0;
        bool     bus_filled = false;
        bool     valid_addr = ((addr & 7u) == 0u) && (addr < MEM_BYTES);
        bool     force_bp = (bp_period > 0) && ((step_cnt % bp_period) == 0);
        bool     acquire_tag = ((cmd == 1 || cmd == 2) && valid_addr && !force_bp);

        for (int i = 1; i <= NUM_MEM_TAGS; i++) {
            if (cycles_left[i] > 0) {
                cycles_left[i]--;
            } else if (acquire_tag && !waiting_for_bus[i]) {
                next_resp = static_cast<uint8_t>(i);
                acquire_tag = false;
                cycles_left[i] = latency;
                if (cmd == 1) { // BUS_LOAD
                    waiting_for_bus[i] = true;
                    loaded_data[i] = mem[addr >> 3];
                } else { // BUS_STORE
                    mem[addr >> 3] = data;
                }
            }
            if ((cycles_left[i] == 0) && waiting_for_bus[i] && !bus_filled) {
                bus_filled = true;
                next_tag = static_cast<uint8_t>(i);
                next_data = loaded_data[i];
                waiting_for_bus[i] = false;
            }
        }
        mem2proc_response = next_resp;
        mem2proc_data = next_data;
        mem2proc_tag = next_tag;
    }
};

// Golden In-Order RV32IM Reference Simulator matching decoder.sv + stage_ex.sv + stage_decode.sv
struct GoldenStepResult {
    uint32_t pc = 0;
    uint32_t inst = 0;
    bool     wb_en = false;
    uint8_t  rd = 0;
    uint32_t wb_data = 0;
    bool     is_halt = false;
    bool     is_illegal = false;
};

struct GoldenCPU {
    uint32_t regs[32];
    uint8_t  mem[MEM_BYTES];
    uint32_t pc = 0;

    void init_from_mem64(const uint64_t* lines) {
        std::memset(regs, 0, sizeof(regs));
        pc = 0;
        for (int i = 0; i < MEM_LINES; i++) {
            uint64_t v = lines[i];
            for (int b = 0; b < 8; b++) {
                mem[i * 8 + b] = static_cast<uint8_t>((v >> (b * 8)) & 0xFFu);
            }
        }
    }

    uint32_t read32(uint32_t addr) const {
        if (addr + 3 >= MEM_BYTES) return 0;
        return uint32_t(mem[addr]) |
               (uint32_t(mem[addr + 1]) << 8) |
               (uint32_t(mem[addr + 2]) << 16) |
               (uint32_t(mem[addr + 3]) << 24);
    }
    uint16_t read16(uint32_t addr) const {
        if (addr + 1 >= MEM_BYTES) return 0;
        return uint16_t(mem[addr]) | (uint16_t(mem[addr + 1]) << 8);
    }
    uint8_t read8(uint32_t addr) const {
        if (addr >= MEM_BYTES) return 0;
        return mem[addr];
    }
    void write8(uint32_t addr, uint8_t v) {
        if (addr < MEM_BYTES) mem[addr] = v;
    }
    void write16(uint32_t addr, uint16_t v) {
        if (addr + 1 < MEM_BYTES) {
            mem[addr]     = v & 0xFFu;
            mem[addr + 1] = (v >> 8) & 0xFFu;
        }
    }
    void write32(uint32_t addr, uint32_t v) {
        if (addr + 3 < MEM_BYTES) {
            mem[addr]     = v & 0xFFu;
            mem[addr + 1] = (v >> 8) & 0xFFu;
            mem[addr + 2] = (v >> 16) & 0xFFu;
            mem[addr + 3] = (v >> 24) & 0xFFu;
        }
    }

    static int32_t sext(uint32_t v, int bits) {
        uint32_t m = 1u << (bits - 1);
        return static_cast<int32_t>((v ^ m) - m);
    }

    GoldenStepResult step() {
        GoldenStepResult r;
        r.pc = pc;
        uint32_t inst = read32(pc);
        r.inst = inst;

        uint32_t opcode = inst & 0x7Fu;
        uint32_t rd     = (inst >> 7) & 0x1Fu;
        uint32_t funct3 = (inst >> 12) & 0x7u;
        uint32_t rs1    = (inst >> 15) & 0x1Fu;
        uint32_t rs2    = (inst >> 20) & 0x1Fu;
        uint32_t funct7 = (inst >> 25) & 0x7Fu;

        uint32_t v1 = regs[rs1];
        uint32_t v2 = regs[rs2];
        int32_t  imm_i = sext(inst >> 20, 12);
        int32_t  imm_s = sext(((inst >> 25) << 5) | ((inst >> 7) & 0x1Fu), 12);
        int32_t  imm_b = sext((((inst >> 31) & 1u) << 12) | (((inst >> 7) & 1u) << 11) |
                              (((inst >> 25) & 0x3Fu) << 5) | (((inst >> 8) & 0xFu) << 1), 13);
        uint32_t imm_u = inst & 0xFFFFF000u;
        int32_t  imm_j = sext((((inst >> 31) & 1u) << 20) | (((inst >> 12) & 0xFFu) << 12) |
                              (((inst >> 20) & 1u) << 11) | (((inst >> 21) & 0x3FFu) << 1), 21);

        uint32_t next_pc = pc + 4;

        // Matches stage_decode.sv WFI / EBREAK intercept
        if (inst == 0x10500073u || inst == 0x00100073u) {
            r.is_halt = true;
            pc = next_pc;
            return r;
        }

        switch (opcode) {
            case 0x37: // LUI
                r.wb_en = (rd != 0); r.rd = rd; r.wb_data = imm_u;
                break;
            case 0x17: // AUIPC
                r.wb_en = (rd != 0); r.rd = rd; r.wb_data = pc + imm_u;
                break;
            case 0x6F: // JAL
                r.wb_en = (rd != 0); r.rd = rd; r.wb_data = pc + 4;
                next_pc = pc + static_cast<uint32_t>(imm_j);
                break;
            case 0x67: // JALR
                if (funct3 == 0) {
                    r.wb_en = (rd != 0); r.rd = rd; r.wb_data = pc + 4;
                    next_pc = (v1 + static_cast<uint32_t>(imm_i)) & ~1u;
                } else {
                    r.is_illegal = true;
                }
                break;
            case 0x63: { // BRANCH
                bool take = false;
                switch (funct3) {
                    case 0: take = (v1 == v2); break;
                    case 1: take = (v1 != v2); break;
                    case 4: take = (int32_t(v1) <  int32_t(v2)); break;
                    case 5: take = (int32_t(v1) >= int32_t(v2)); break;
                    case 6: take = (v1 <  v2); break;
                    case 7: take = (v1 >= v2); break;
                    default: r.is_illegal = true; break;
                }
                if (take) next_pc = pc + static_cast<uint32_t>(imm_b);
                break;
            }
            case 0x03: { // LOAD
                uint32_t addr = v1 + static_cast<uint32_t>(imm_i);
                r.wb_en = (rd != 0); r.rd = rd;
                switch (funct3) {
                    case 0: r.wb_data = static_cast<uint32_t>(sext(read8(addr), 8)); break;
                    case 1: r.wb_data = static_cast<uint32_t>(sext(read16(addr), 16)); break;
                    case 2: r.wb_data = read32(addr); break;
                    case 4: r.wb_data = read8(addr); break;
                    case 5: r.wb_data = read16(addr); break;
                    default: r.is_illegal = true; r.wb_en = false; break;
                }
                break;
            }
            case 0x23: { // STORE
                uint32_t addr = v1 + static_cast<uint32_t>(imm_s);
                switch (funct3) {
                    case 0: write8(addr, v2 & 0xFFu); break;
                    case 1: write16(addr, v2 & 0xFFFFu); break;
                    case 2: write32(addr, v2); break;
                    default: r.is_illegal = true; break;
                }
                break;
            }
            case 0x13: { // OP-IMM
                r.wb_en = (rd != 0); r.rd = rd;
                uint32_t shamt = (inst >> 20) & 0x1Fu;
                switch (funct3) {
                    case 0: r.wb_data = v1 + static_cast<uint32_t>(imm_i); break;
                    case 2: r.wb_data = (int32_t(v1) < imm_i) ? 1u : 0u; break;
                    case 3: r.wb_data = (v1 < static_cast<uint32_t>(imm_i)) ? 1u : 0u; break;
                    case 4: r.wb_data = v1 ^ static_cast<uint32_t>(imm_i); break;
                    case 6: r.wb_data = v1 | static_cast<uint32_t>(imm_i); break;
                    case 7: r.wb_data = v1 & static_cast<uint32_t>(imm_i); break;
                    case 1:
                        if (funct7 == 0x00) r.wb_data = v1 << shamt;
                        else { r.is_illegal = true; r.wb_en = false; }
                        break;
                    case 5:
                        if (funct7 == 0x00) r.wb_data = v1 >> shamt;
                        else if (funct7 == 0x20) r.wb_data = static_cast<uint32_t>(int32_t(v1) >> shamt);
                        else { r.is_illegal = true; r.wb_en = false; }
                        break;
                    default: r.is_illegal = true; r.wb_en = false; break;
                }
                break;
            }
            case 0x33: { // OP / M-ext
                r.wb_en = (rd != 0); r.rd = rd;
                if (funct7 == 0x01) {
                    switch (funct3) {
                        case 0: { // MUL
                            int64_t p = int64_t(int32_t(v1)) * int64_t(int32_t(v2));
                            r.wb_data = static_cast<uint32_t>(p & 0xFFFFFFFFULL);
                            break;
                        }
                        case 1: { // MULH
                            int64_t p = int64_t(int32_t(v1)) * int64_t(int32_t(v2));
                            r.wb_data = static_cast<uint32_t>((uint64_t(p) >> 32) & 0xFFFFFFFFULL);
                            break;
                        }
                        case 2: { // MULHSU
                            int64_t p = int64_t(int32_t(v1)) * int64_t(uint64_t(v2));
                            r.wb_data = static_cast<uint32_t>((uint64_t(p) >> 32) & 0xFFFFFFFFULL);
                            break;
                        }
                        case 3: { // MULHU
                            uint64_t p = uint64_t(v1) * uint64_t(v2);
                            r.wb_data = static_cast<uint32_t>((p >> 32) & 0xFFFFFFFFULL);
                            break;
                        }
                        default: r.is_illegal = true; r.wb_en = false; break;
                    }
                } else {
                    switch (funct3) {
                        case 0:
                            if (funct7 == 0x00) r.wb_data = v1 + v2;
                            else if (funct7 == 0x20) r.wb_data = v1 - v2;
                            else { r.is_illegal = true; r.wb_en = false; }
                            break;
                        case 1:
                            if (funct7 == 0x00) r.wb_data = v1 << (v2 & 0x1Fu);
                            else { r.is_illegal = true; r.wb_en = false; }
                            break;
                        case 2:
                            if (funct7 == 0x00) r.wb_data = (int32_t(v1) < int32_t(v2)) ? 1u : 0u;
                            else { r.is_illegal = true; r.wb_en = false; }
                            break;
                        case 3:
                            if (funct7 == 0x00) r.wb_data = (v1 < v2) ? 1u : 0u;
                            else { r.is_illegal = true; r.wb_en = false; }
                            break;
                        case 4:
                            if (funct7 == 0x00) r.wb_data = v1 ^ v2;
                            else { r.is_illegal = true; r.wb_en = false; }
                            break;
                        case 5:
                            if (funct7 == 0x00) r.wb_data = v1 >> (v2 & 0x1Fu);
                            else if (funct7 == 0x20) r.wb_data = static_cast<uint32_t>(int32_t(v1) >> (v2 & 0x1Fu));
                            else { r.is_illegal = true; r.wb_en = false; }
                            break;
                        case 6:
                            if (funct7 == 0x00) r.wb_data = v1 | v2;
                            else { r.is_illegal = true; r.wb_en = false; }
                            break;
                        case 7:
                            if (funct7 == 0x00) r.wb_data = v1 & v2;
                            else { r.is_illegal = true; r.wb_en = false; }
                            break;
                        default: r.is_illegal = true; r.wb_en = false; break;
                    }
                }
                break;
            }
            case 0x73: // SYSTEM CSR (decoder.sv treats CSRRW/CSRRS/CSRRC as nop with csr_op=1, has_dest=0)
                if (funct3 == 1 || funct3 == 2 || funct3 == 3) {
                    // no architectural register write in decoder.sv
                } else {
                    r.is_illegal = true;
                }
                break;
            default:
                r.is_illegal = true;
                break;
        }

        if (r.wb_en && r.rd != 0) regs[r.rd] = r.wb_data;
        regs[0] = 0;
        pc = next_pc;
        return r;
    }
};

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);

    std::string mem_file;
    uint64_t max_cycles = 2500000;
    int latency = 12;
    int bp_period = 0;
    bool verbose = false;

    for (int i = 1; i < argc; i++) {
        std::string a = argv[i];
        if (a.rfind("--mem=", 0) == 0) mem_file = a.substr(6);
        else if (a.rfind("--max-cycles=", 0) == 0) max_cycles = std::stoull(a.substr(13));
        else if (a.rfind("--latency=", 0) == 0) latency = std::stoi(a.substr(10));
        else if (a.rfind("--bp=", 0) == 0) bp_period = std::stoi(a.substr(5));
        else if (a == "--verbose") verbose = true;
    }
    if (mem_file.empty()) {
        std::cerr << "Usage: sim_runner --mem=<file.mem> [--max-cycles=N] [--latency=L] [--bp=P] [--verbose]\n";
        return 2;
    }

    PipeMem pmem;
    pmem.reset();
    pmem.latency = static_cast<uint16_t>(latency);
    pmem.bp_period = bp_period;
    if (!pmem.load_hex(mem_file)) {
        std::cerr << "ERROR: cannot open " << mem_file << "\n";
        return 2;
    }

    GoldenCPU gold;
    gold.init_from_mem64(pmem.mem);

    auto* top = new Vsim_top;
    top->clock = 0;
    top->reset = 1;
    top->mem2proc_response = 0;
    top->mem2proc_data = 0;
    top->mem2proc_tag = 0;

    // 4 reset cycles
    for (int i = 0; i < 4; i++) {
        top->clock = 0; top->eval();
        top->clock = 1; top->eval();
    }
    top->reset = 0;
    top->clock = 0;
    top->eval();

    uint64_t cycles = 0;
    uint64_t retired = 0;
    uint64_t dual_wb_drops = 0;      // N3
    uint64_t zombie_mshr_hits = 0;   // N2
    uint64_t lsq_store_dup_hits = 0; // L3
    uint64_t store_hit_dropped = 0;  // C1
    uint64_t icache_rsp_dropped = 0; // I1
    uint64_t ras_nonflush_upd = 0;   // F1
    uint64_t halt_slot1_leaks = 0;   // R1
    uint64_t trace_mismatches = 0;

    bool halted = false;
    int  err_status = 0xA; // NO_ERROR

    while (cycles < max_cycles) {
        // Evaluate combinational outputs before negedge (mem.sv samples at negedge)
        top->clock = 0;
        top->eval();

        // Memory negedge step (updates mem2proc_* for next posedge)
        uint8_t  cmd  = top->proc2mem_command;
        uint32_t addr = top->proc2mem_addr;
        uint64_t data = top->proc2mem_data;
        bool     store_hit_now = top->dcache_store_hit_fires;

        pmem.negedge_step(cmd, addr, data);

        top->mem2proc_response = pmem.mem2proc_response;
        top->mem2proc_data     = pmem.mem2proc_data;
        top->mem2proc_tag      = pmem.mem2proc_tag;
        top->eval();

        // Sample all combinational retirement & hazard events right before posedge clock
        if (store_hit_now && pmem.mem2proc_response == 0) {
            store_hit_dropped++;
            if (verbose && store_hit_dropped <= 5) {
                std::printf("[C1] cyc=%llu store_hit_fires_bus_now=1 but mem2proc_response=0 addr=0x%08x\n",
                            (unsigned long long)cycles, addr);
            }
        }
        if (top->lsq_valid_load_rsp && top->lsq_dcache_req_valid && top->lsq_dcache_req_ready &&
            top->lsq_dcache_req_cmd == 2 && !top->lsq_store_issue_fire) {
            lsq_store_dup_hits++;
            if (verbose && lsq_store_dup_hits <= 5) {
                std::printf("[L3] cyc=%llu BUS_STORE accepted by dcache during valid_load_rsp but store_issue_fire=0!\n",
                            (unsigned long long)cycles);
            }
        }
        if (top->dcache_mshr_zombie_vec != 0) {
            zombie_mshr_hits++;
            if (verbose && zombie_mshr_hits <= 5) {
                std::printf("[N2] cyc=%llu Zombie MSHR detected! vec=0x%x\n",
                            (unsigned long long)cycles, (unsigned)top->dcache_mshr_zombie_vec);
            }
        }
        if (top->icache_launch_demand && !top->icache_waiting_tag && top->icache_mem_rsp != 0) {
            icache_rsp_dropped++;
        }
        if (top->ras_update_en_obs && !top->flush_obs) {
            ras_nonflush_upd++;
        }
        if (top->wb_en_0 && top->wb_en_1) {
            bool slot1_ok = (top->pipeline_commit_wr_en_1 == top->wb_en_1) &&
                            (top->pipeline_commit_wr_idx_1 == top->wb_idx_1) &&
                            (top->pipeline_commit_wr_data_1 == top->wb_data_1);
            if (!slot1_ok) dual_wb_drops++;
        }
        if ((top->retire_halt_0 || top->retire_illegal_0) && top->retire_en_1) {
            halt_slot1_leaks++;
            if (verbose && halt_slot1_leaks <= 5) {
                std::printf("[R1] cyc=%llu slot0 halt/illegal yet slot1 retired! PC1=0x%08x\n",
                            (unsigned long long)cycles, top->retire_npc_1 - 4);
            }
        }

        // Check each retiring slot against Golden RV32IM model
        auto check_slot = [&](int s, bool en, uint32_t npc, uint32_t inst,
                              bool wb_en, uint8_t wb_idx, uint32_t wb_data,
                              bool is_halt, bool is_ill) {
            if (!en) return;
            retired++;
            GoldenStepResult g = gold.step();
            uint32_t pc = npc - 4;
            bool ok = true;
            if (pc != g.pc) ok = false;
            if (is_halt != g.is_halt) ok = false;
            if (is_ill != g.is_illegal) ok = false;
            if (!g.is_halt && !g.is_illegal) {
                if (wb_en != g.wb_en) ok = false;
                if (wb_en && (wb_idx != g.rd || wb_data != g.wb_data)) ok = false;
            }
            if (!ok) {
                trace_mismatches++;
                if (trace_mismatches <= 10) {
                    std::printf("[MISMATCH] cyc=%llu slot=%d DUT(PC=%08x inst=%08x wb=%d r%d=%08x h=%d ill=%d) "
                                "GOLD(PC=%08x inst=%08x wb=%d r%d=%08x h=%d ill=%d)\n",
                                (unsigned long long)cycles, s,
                                pc, inst, (int)wb_en, (int)wb_idx, wb_data, (int)is_halt, (int)is_ill,
                                g.pc, g.inst, (int)g.wb_en, (int)g.rd, g.wb_data, (int)g.is_halt, (int)g.is_illegal);
                }
            }
        };

        check_slot(0, top->retire_en_0, top->retire_npc_0, top->retire_inst_0,
                   top->wb_en_0, top->wb_idx_0, top->wb_data_0,
                   top->retire_halt_0, top->retire_illegal_0);
        check_slot(1, top->retire_en_1, top->retire_npc_1, top->retire_inst_1,
                   top->wb_en_1, top->wb_idx_1, top->wb_data_1,
                   top->retire_halt_1, top->retire_illegal_1);

        err_status = top->pipeline_error_status;

        // Rising edge clock
        top->clock = 1;
        top->eval();
        cycles++;

        if (err_status != 0xA) { // != NO_ERROR
            halted = true;
            break;
        }
    }

    // Final architectural register and 64KB memory comparison
    int reg_diffs = 0;
    for (int r = 0; r < 32; r++) {
        uint32_t dut_r = top->arch_regs[r];
        if (dut_r != gold.regs[r]) {
            reg_diffs++;
            if (reg_diffs <= 8) {
                std::printf("[REG_DIFF] x%d DUT=0x%08x GOLD=0x%08x\n", r, dut_r, gold.regs[r]);
            }
        }
    }
    int mem_diffs = 0;
    for (int i = 0; i < MEM_LINES; i++) {
        uint64_t gline = 0;
        for (int b = 0; b < 8; b++) gline |= (uint64_t(gold.mem[i * 8 + b]) << (b * 8));
        if (pmem.mem[i] != gline) {
            mem_diffs++;
            if (mem_diffs <= 8) {
                std::printf("[MEM_DIFF] addr=0x%04x DUT=0x%016llx GOLD=0x%016llx\n",
                            i * 8, (unsigned long long)pmem.mem[i], (unsigned long long)gline);
            }
        }
    }

    std::printf("RESULT file=%s halted=%d status=0x%x cycles=%llu retired=%llu "
                "trace_err=%llu reg_err=%d mem_err=%d | "
                "N3_drops=%llu N2_zombie=%llu L3_dup_st=%llu C1_st_drop=%llu I1_ic_drop=%llu F1_ras_nf=%llu R1_halt_s1=%llu\n",
                mem_file.c_str(), (int)halted, err_status,
                (unsigned long long)cycles, (unsigned long long)retired,
                (unsigned long long)trace_mismatches, reg_diffs, mem_diffs,
                (unsigned long long)dual_wb_drops,
                (unsigned long long)zombie_mshr_hits,
                (unsigned long long)lsq_store_dup_hits,
                (unsigned long long)store_hit_dropped,
                (unsigned long long)icache_rsp_dropped,
                (unsigned long long)ras_nonflush_upd,
                (unsigned long long)halt_slot1_leaks);

    delete top;
    bool pass = halted && (err_status == 0xE) && (trace_mismatches == 0) && (reg_diffs == 0) && (mem_diffs == 0);
    return pass ? 0 : 1;
}
