#!/usr/bin/env python3
"""Generate directed RV32IM .mem tests to reproduce/verify subtle OoO bugs on p4.SIX."""
import os

OUT_DIR = "/Users/yiwenchen/Desktop/CSEE6863/P6_RISCV_project/project4/p4.SIX/fv/sim/directed_tests"
os.makedirs(OUT_DIR, exist_ok=True)

def r_type(funct7, rs2, rs1, funct3, rd, opcode=0x33):
    return ((funct7 & 0x7f) << 25) | ((rs2 & 0x1f) << 20) | ((rs1 & 0x1f) << 15) | ((funct3 & 7) << 12) | ((rd & 0x1f) << 7) | (opcode & 0x7f)

def i_type(imm, rs1, funct3, rd, opcode):
    return ((imm & 0xfff) << 20) | ((rs1 & 0x1f) << 15) | ((funct3 & 7) << 12) | ((rd & 0x1f) << 7) | (opcode & 0x7f)

def s_type(imm, rs2, rs1, funct3, opcode=0x23):
    imm &= 0xfff
    return (((imm >> 5) & 0x7f) << 25) | ((rs2 & 0x1f) << 20) | ((rs1 & 0x1f) << 15) | ((funct3 & 7) << 12) | ((imm & 0x1f) << 7) | (opcode & 0x7f)

def b_type(imm, rs2, rs1, funct3, opcode=0x63):
    imm &= 0x1fff
    b12   = (imm >> 12) & 1
    b10_5 = (imm >> 5) & 0x3f
    b4_1  = (imm >> 1) & 0xf
    b11   = (imm >> 11) & 1
    return (b12 << 31) | (b10_5 << 25) | ((rs2 & 0x1f) << 20) | ((rs1 & 0x1f) << 15) | ((funct3 & 7) << 12) | (b4_1 << 8) | (b11 << 7) | (opcode & 0x7f)

def u_type(imm20, rd, opcode):
    return ((imm20 & 0xfffff) << 12) | ((rd & 0x1f) << 7) | (opcode & 0x7f)

def j_type(imm, rd, opcode=0x6f):
    imm &= 0x1fffff
    b20    = (imm >> 20) & 1
    b10_1  = (imm >> 1) & 0x3ff
    b11    = (imm >> 11) & 1
    b19_12 = (imm >> 12) & 0xff
    return (b20 << 31) | (b10_1 << 21) | (b11 << 20) | (b19_12 << 12) | ((rd & 0x1f) << 7) | (opcode & 0x7f)

NOP = i_type(0, 0, 0, 0, 0x13)
WFI = 0x10500073

ADDI = lambda rd, rs1, imm: i_type(imm, rs1, 0, rd, 0x13)
ADD  = lambda rd, rs1, rs2: r_type(0x00, rs2, rs1, 0, rd)
MUL  = lambda rd, rs1, rs2: r_type(0x01, rs2, rs1, 0, rd)
MULH = lambda rd, rs1, rs2: r_type(0x01, rs2, rs1, 1, rd)
MULHSU = lambda rd, rs1, rs2: r_type(0x01, rs2, rs1, 2, rd)
MULHU = lambda rd, rs1, rs2: r_type(0x01, rs2, rs1, 3, rd)
LUI  = lambda rd, imm20: u_type(imm20, rd, 0x37)
SW   = lambda rs2, imm, rs1: s_type(imm, rs2, rs1, 2)
SH   = lambda rs2, imm, rs1: s_type(imm, rs2, rs1, 1)
SB   = lambda rs2, imm, rs1: s_type(imm, rs2, rs1, 0)
LW   = lambda rd, imm, rs1: i_type(imm, rs1, 2, rd, 0x03)
LH   = lambda rd, imm, rs1: i_type(imm, rs1, 1, rd, 0x03)
LHU  = lambda rd, imm, rs1: i_type(imm, rs1, 5, rd, 0x03)
LB   = lambda rd, imm, rs1: i_type(imm, rs1, 0, rd, 0x03)
LBU  = lambda rd, imm, rs1: i_type(imm, rs1, 4, rd, 0x03)
BEQ  = lambda rs1, rs2, off: b_type(off, rs2, rs1, 0)
BNE  = lambda rs1, rs2, off: b_type(off, rs2, rs1, 1)
JAL  = lambda rd, off: j_type(off, rd)
JALR = lambda rd, rs1, imm: i_type(imm, rs1, 0, rd, 0x67)

def write_mem(name, insts, extra_words=None):
    """Write 64-bit little-endian hex lines for test/mem.sv."""
    mem = {}
    for idx, w in enumerate(insts):
        mem[idx] = w & 0xffffffff
    if extra_words:
        for byte_addr, val in extra_words.items():
            mem[byte_addr // 4] = val & 0xffffffff
    max_w = max(mem.keys()) if mem else 0
    num_lines = (max_w // 2) + 2
    path = os.path.join(OUT_DIR, name)
    with open(path, "w") as f:
        for line in range(num_lines):
            lo = mem.get(line * 2, 0)
            hi = mem.get(line * 2 + 1, 0)
            f.write(f"{hi:08x}{lo:08x}\n")
    print(f"Wrote {path} ({len(insts)} insts)")

# 1. Test R1: WFI in slot 1 of bundle 1 (addr 0x0c), followed by ADDI x5, x0, 0x123 at addr 0x10!
# Line 0 (0x00, 0x04): ADDI x2, x0, 0x200; LW x1, 0(x2) (cold D-cache miss holds ROB head ~15 cyc)
# Line 1 (0x08, 0x0c): ADDI x3, x0, 1; WFI (slot 1 of bundle -> inst0_stops_machine=0!)
# Line 2 (0x10, 0x14): ADDI x5, x0, 0x123; ADDI x6, x0, 0x456 (enter ROB while LW is in flight!)
# When LW + ADDI x3 retire together, ROB[head]=WFI (slot 0) and ROB[head+1]=ADDI x5 (slot 1, ready).
# On baseline RTL, slot 0 WFI retires AND slot 1 ADDI x5 ALSO retires -> x5=0x123 (CORRUPT)!
t_r1 = [
    ADDI(2, 0, 0x200),     # 0x00
    LW(1, 0, 2),           # 0x04: cold D-cache miss (~15 cycles)
    ADDI(3, 0, 1),         # 0x08: retires in pair with LW
    WFI,                   # 0x0c: slot 1 of bundle 1 -> enters ROB!
    ADDI(5, 0, 0x123),     # 0x10: sits at ROB[head+1] behind WFI -> MUST NEVER RETIRE!
    ADDI(6, 0, 0x456),     # 0x14: MUST NEVER RETIRE!
]
write_mem("test_r1_wfi_slot1.mem", t_r1, extra_words={0x200: 0x00000042})

# 2. Test LSQ byte-lane forwarding, partial overlap, LB/LBU/LH/LHU/LW, younger store isolation
t_lsq = [
    ADDI(1, 0, 0x400),     # base addr 0x400
    LUI(2, 0x89abc),
    ADDI(2, 2, -0x211),    # x2 = 0x89abbdef (0x89abc000 - 0x211)
    SW(2, 0, 1),           # word store to 0x400: bytes [ef, bd, ab, 89]
    ADDI(3, 0, 0x77),
    SB(3, 1, 1),           # partial byte store to 0x401 -> bytes [ef, 77, ab, 89]
    LW(4, 0, 1),           # load word (must wait/merge -> 0x89ab77ef)
    LB(5, 0, 1),           # 0xffffffef
    LBU(6, 0, 1),          # 0x000000ef
    LB(7, 1, 1),           # 0x00000077
    LH(8, 0, 1),           # 0x000077ef
    LH(9, 2, 1),           # 0xffff89ab
    LHU(10, 2, 1),         # 0x000089ab
    ADDI(11, 0, -1),       # 0xffffffff
    SH(11, 2, 1),          # overwrite upper half [ff, ff] -> [ef, 77, ff, ff]
    LW(12, 0, 1),          # must see 0xffff77ef (and earlier loads MUST NOT see this younger store!)
    SW(12, 8, 1),          # store result to 0x408
    WFI,
]
write_mem("test_lsq_bytelane.mem", t_lsq)

# 3. Test Dual-Retire WAW & RAW (same rd & diff rd) + x0
t_ren = [
    ADDI(1, 0, 10),
    ADDI(1, 1, 20),        # intra-bundle RAW + WAW on x1 -> 30
    ADDI(0, 1, 99),        # write x0 -> ignored
    ADD(2, 0, 1),          # x2 = 0 + 30 = 30
    ADDI(3, 0, 100),
    ADDI(4, 0, 200),       # dual retire diff rd
    ADDI(5, 0, 1),
    ADDI(5, 0, 2),         # dual retire same rd (younger 2 must win)
    ADD(6, 5, 3),          # x6 = 102
    ADD(7, 6, 4),          # x7 = 302
    WFI,
]
write_mem("test_rename_waw_raw.mem", t_ren)

# 4. Test Multiplier edge cases (INT_MIN = 0x80000000, -1, 0, 0xffffffff)
t_mul = [
    LUI(1, 0x80000),       # x1 = 0x80000000 (-2^31)
    ADDI(2, 0, -1),        # x2 = 0xffffffff (-1)
    ADDI(3, 0, 0),         # x3 = 0
    MUL(4, 1, 2),
    MULH(5, 1, 2),
    MULHSU(6, 1, 2),
    MULHU(7, 1, 2),
    MUL(8, 1, 1),
    MULH(9, 1, 1),
    MULHSU(10, 1, 1),
    MULHU(11, 1, 1),
    MUL(12, 1, 3),
    MULH(13, 1, 3),
    MULHSU(14, 1, 3),
    MULHU(15, 2, 2),
    WFI,
]
write_mem("test_mult_edge.mem", t_mul)

# 5. Test L3: Trigger BUS_STORE while a delayed Load Miss returns on dcache_rsp_pkt!
# Slow load miss to 0x800 + earlier store to 0x400 (different cache set!) retiring while load is in flight
t_l3 = [
    ADDI(1, 0, 0x400),     # set 0
    ADDI(2, 0, 0x440),     # set 8 (different set!)
    ADDI(3, 0, 0x55),
    ADDI(4, 0, 0x66),
    LW(10, 0, 2),          # cold load miss to 0x440 (in flight ~12 cycles)
    MUL(11, 3, 4),         # delay store 1 slightly
    SW(3, 0, 1),           # store 1 to 0x400 (different set)
    SW(4, 4, 1),           # store 2 to 0x404
    MUL(12, 11, 3),
    SW(12, 8, 1),          # store 3 to 0x408
    LW(13, 0, 1),
    LW(14, 4, 1),
    LW(15, 8, 1),
    WFI,
]
write_mem("test_l3_store_rsp.mem", t_l3, extra_words={0x440: 0x12345678})

# 6. Test N2: Branch mispredict flush colliding with speculative load miss, then read addr 0x0000!
# Loop 8 times: branch taken 7 times (trains BHT to taken), 8th time not taken -> flush!
# On the wrong path (taken target), put a cold load miss to 0x1000 (contains 0xdeadbeef).
# Right after loop exit, load word from address 0x0000 (legal low address containing first instruction!).
t_n2 = [
    ADDI(1, 0, 8),         # 0x00: x1 = 8 (note: mem[0] = this instruction word!)
    ADDI(2, 0, 0x200),     # 0x04: cold address base
    ADDI(3, 0, 0),         # 0x08: loop counter
    # loop at 0x0c:
    ADDI(3, 3, 1),         # 0x0c
    MUL(4, 3, 3),          # 0x10: slow op before branch
    BNE(3, 1, -8),         # 0x14: if x3 != 8 goto 0x0c (taken 7x, then NT -> mispredict flush!)
    # fallthrough at 0x18 (actually executed on exit, speculated when NT):
    LW(6, 0, 0),           # 0x18: load from address 0x0000!!
    LW(7, 0, 2),           # 0x1c: load from 0x200
    WFI,                   # 0x20
]
# Better N2 trigger: branch NOT taken 4x, then TAKEN -> wrong path is fallthrough where cold loads sit!
t_n2_b = [
    ADDI(1, 0, 5),         # 0x00
    ADDI(2, 0, 0x300),     # 0x04: cold addr 0x300
    ADDI(3, 0, 0),         # 0x08
    # loop at 0x0c:
    ADDI(3, 3, 1),         # 0x0c
    MUL(4, 3, 1),          # 0x10
    BEQ(3, 1, 20),         # 0x14: taken ONLY when x3 == 5 -> target 0x28!
    # fallthrough (0x18..0x24): speculated while BEQ is resolving on iter 5!
    LW(5, 0, 2),           # 0x18: cold load miss (changes addr every iter)
    ADDI(2, 2, 8),         # 0x1c: advance to next cache line so EVERY iter misses!
    JAL(0, -20),           # 0x20: jump back to 0x0c (0x20 - 20 = 0x0c)
    NOP,                   # 0x24
    # target at 0x28:
    NOP,                   # 0x28
    NOP,                   # 0x2c
    NOP,                   # 0x30
    NOP,                   # 0x34
    NOP,                   # 0x38
    NOP,                   # 0x3c
    LW(10, 0, 0),          # 0x40: READ LEGAL ADDRESS 0x0000!!
    WFI,                   # 0x44
]
write_mem("test_n2_zombie_addr0.mem", t_n2_b, extra_words={0x300: 0xdeadbeef, 0x308: 0xcafebabe, 0x310: 0xbadc0ffe, 0x318: 0x11223344, 0x320: 0x55667788})

# 7. Test Nested Call/Return (RAS) + Branch in between
t_ras = [
    ADDI(10, 0, 0),        # 0x00
    JAL(1, 12),            # 0x04: call fn1 (0x10), x1 = 0x08
    ADDI(10, 10, 100),     # 0x08
    WFI,                   # 0x0c
    # fn1 at 0x10:
    ADDI(5, 1, 0),         # 0x10: save ra in x5
    ADDI(6, 0, 2),         # 0x14
    BEQ(6, 6, 4),          # 0x18: correctly predicted/taken branch
    NOP,                   # 0x1c
    JAL(1, 12),            # 0x20: call fn2 (0x2c), x1 = 0x24
    ADDI(1, 5, 0),         # 0x24: restore ra
    JALR(0, 1, 0),         # 0x28: ret to 0x08
    # fn2 at 0x2c:
    ADDI(10, 10, 42),      # 0x2c
    JALR(0, 1, 0),         # 0x30: ret to 0x24
]
write_mem("test_ras_nested.mem", t_ras)
