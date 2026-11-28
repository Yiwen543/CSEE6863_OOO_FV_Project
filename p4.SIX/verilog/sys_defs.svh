`ifndef __SYS_DEFS_SVH__
`define __SYS_DEFS_SVH__

`timescale 1ns/100ps

// ====================================================================
// 核心架构参数 (Core Architecture Parameters)
// ====================================================================
`define N 2 // 开启双发射

`define ROB_SZ 16  
`define RS_SZ 8   
`define PHYS_REG_SZ (32 + `ROB_SZ) 
`define BRANCH_PRED_SZ 32 
`define LQ_SZ 8          
`define SQ_SZ 8          
`define LSQ_SZ (`LQ_SZ + `SQ_SZ) 

`define NUM_FU_ALU 2    
`define NUM_FU_MULT 1   
`define NUM_FU_LOAD 1   
`define NUM_FU_STORE 1  
`define MULT_STAGES 4

`define FALSE 1'h0
`define TRUE  1'h1
`define XLEN 32
`define ZERO_REG 5'd0
`define NOP 32'h00000013

// 内存系统定义
`define CACHE_MODE
`define MEM_LATENCY_IN_CYCLES (100.0/`CLOCK_PERIOD+0.49999)
`define NUM_MEM_TAGS 15
`define MEM_SIZE_IN_BYTES (64*1024)
`define MEM_64BIT_LINES   (`MEM_SIZE_IN_BYTES/8)

// 缓存与分支预测宏定义
`define DCACHE_WAYS      2
`define DCACHE_SETS      16
`define DCACHE_IDX_BITS  $clog2(`DCACHE_SETS)
`define DCACHE_WAY_BITS  $clog2(`DCACHE_WAYS)
`define DCACHE_TAG_BITS  (13 - `DCACHE_IDX_BITS)

`define VC_SIZE     4
`define VC_IDX_BITS $clog2(`VC_SIZE)

`define GHR_W 5 // 队友 Gshare 的全局历史长度

`define RAS_DEPTH 16
`define RAS_PTR_W 4   // $clog2(RAS_DEPTH)

// ====================================================================
// 数据结构定义 (Structs & Unions)
// ====================================================================

typedef struct packed {
    logic        ready;
    logic [31:0] inst;           
    logic        has_dest;
    logic [4:0]  dest_reg;       
    logic [31:0] value;
    logic [31:0] NPC;            
    logic        halt;
    logic        illegal;
    logic        is_branch;
    logic        branch_taken;
    logic [31:0] branch_target;
    logic        is_store;
    logic        pred_taken;
    logic [31:0] pred_target;    
} ROB_ENTRY_PACKET;

typedef union packed {
    logic [7:0][7:0]  byte_level;
    logic [3:0][15:0] half_level;
    logic [1:0][31:0] word_level;
} EXAMPLE_CACHE_BLOCK;

typedef enum logic [1:0] { BYTE = 2'h0, HALF = 2'h1, WORD = 2'h2, DOUBLE = 2'h3 } MEM_SIZE;
typedef enum logic [1:0] { BUS_NONE = 2'h0, BUS_LOAD = 2'h1, BUS_STORE = 2'h2 } BUS_COMMAND;

typedef enum logic [3:0] {
    INST_ADDR_MISALIGN  = 4'h0, INST_ACCESS_FAULT   = 4'h1, ILLEGAL_INST        = 4'h2, BREAKPOINT          = 4'h3,
    LOAD_ADDR_MISALIGN  = 4'h4, LOAD_ACCESS_FAULT   = 4'h5, STORE_ADDR_MISALIGN = 4'h6, STORE_ACCESS_FAULT  = 4'h7,
    ECALL_U_MODE        = 4'h8, ECALL_S_MODE        = 4'h9, NO_ERROR            = 4'ha, ECALL_M_MODE        = 4'hb,
    INST_PAGE_FAULT     = 4'hc, LOAD_PAGE_FAULT     = 4'hd, HALTED_ON_WFI       = 4'he, STORE_PAGE_FAULT    = 4'hf
} EXCEPTION_CODE;

typedef union packed {
    logic [31:0] inst;
    struct packed { logic [6:0] funct7; logic [4:0] rs2; logic [4:0] rs1; logic [2:0] funct3; logic [4:0] rd; logic [6:0] opcode; } r;
    struct packed { logic [11:0] imm; logic [4:0]  rs1; logic [2:0]  funct3; logic [4:0]  rd; logic [6:0]  opcode; } i;
    struct packed { logic [6:0] off; logic [4:0] rs2; logic [4:0] rs1; logic [2:0] funct3; logic [4:0] set; logic [6:0] opcode; } s;
    struct packed { logic of; logic [5:0]  s; logic [4:0]  rs2; logic [4:0]  rs1; logic [2:0]  funct3; logic [3:0]  et; logic f; logic [6:0]  opcode; } b;
    struct packed { logic [19:0] imm; logic [4:0]  rd; logic [6:0]  opcode; } u;
    struct packed { logic of; logic [9:0]  et; logic s; logic [7:0]  f; logic [4:0]  rd; logic [6:0]  opcode; } j;
} INST; 

typedef enum logic [1:0] { OPA_IS_RS1 = 2'h0, OPA_IS_NPC = 2'h1, OPA_IS_PC = 2'h2, OPA_IS_ZERO = 2'h3 } ALU_OPA_SELECT;
typedef enum logic [3:0] { OPB_IS_RS2 = 4'h0, OPB_IS_I_IMM = 4'h1, OPB_IS_S_IMM = 4'h2, OPB_IS_B_IMM = 4'h3, OPB_IS_U_IMM = 4'h4, OPB_IS_J_IMM = 4'h5 } ALU_OPB_SELECT;
typedef enum logic [4:0] { ALU_ADD=5'h00, ALU_SUB=5'h01, ALU_SLT=5'h02, ALU_SLTU=5'h03, ALU_AND=5'h04, ALU_OR=5'h05, ALU_XOR=5'h06, ALU_SLL=5'h07, ALU_SRL=5'h08, ALU_SRA=5'h09, ALU_MUL=5'h0a, ALU_MULH=5'h0b, ALU_MULHSU=5'h0c, ALU_MULHU=5'h0d, ALU_DIV=5'h0e, ALU_DIVU=5'h0f, ALU_REM=5'h10, ALU_REMU=5'h11 } ALU_FUNC;

// ====================================================================
// 流水线包裹 (Pipeline Packets)
// ====================================================================

typedef struct packed {
    INST              inst;
    logic [`XLEN-1:0] PC;
    logic [`XLEN-1:0] NPC;
    logic             valid;
    logic             pred_taken;
    logic [`XLEN-1:0] pred_target;
    logic [`GHR_W-1:0] pred_ghr;
    logic [`RAS_PTR_W:0] pred_tos;  // RAS tos snapshot for mispredict recovery
} FETCH_PACKET;

typedef struct packed {
    INST              inst;
    logic [`XLEN-1:0] PC;
    logic [`XLEN-1:0] NPC;
    logic             valid;
    logic             pred_taken;
    logic [`XLEN-1:0] pred_target;
    logic [`GHR_W-1:0] pred_ghr;
    logic [`RAS_PTR_W:0] pred_tos;
} IF_ID_PACKET;

typedef struct packed {
    logic        valid;
    INST         inst;
    logic [`XLEN-1:0] PC;
    logic [`XLEN-1:0] NPC;
    logic        pred_taken;
    logic [`XLEN-1:0] pred_target;
    logic [`GHR_W-1:0] pred_ghr;
    ALU_OPA_SELECT opa_select;
    ALU_OPB_SELECT opb_select;
    ALU_FUNC       alu_func;
    logic        has_dest;
    logic [4:0]  dest_reg_idx;
    logic        rd_mem;
    logic        wr_mem;
    logic        cond_branch;
    logic        uncond_branch;
    logic        csr_op;
    logic        halt;
    logic        illegal;
    logic [4:0]  src1_reg_idx;
    logic [4:0]  src2_reg_idx;
    logic        rs1_depends_on_prev;
    logic        rs2_depends_on_prev;
    logic [`RAS_PTR_W:0] pred_tos;
} DECODE_DISPATCH_PACKET;

typedef struct packed {
    logic        valid;
    INST         inst;
    logic [`XLEN-1:0] PC;
    logic [`XLEN-1:0] NPC; 
    ALU_OPA_SELECT opa_select;
    ALU_OPB_SELECT opb_select;
    ALU_FUNC       alu_func;
    logic        has_dest;
    logic [4:0]  dest_reg_idx;
    logic [$clog2(`ROB_SZ)-1:0] dest_tag;
    logic        rd_mem;
    logic        wr_mem;
    logic        cond_branch;
    logic        uncond_branch;
    logic        csr_op;
    logic        halt;
    logic        illegal;
    logic             src1_ready;
    logic [`XLEN-1:0] src1_value;
    logic [$clog2(`ROB_SZ)-1:0] src1_tag;
    logic             src2_ready;
    logic [`XLEN-1:0] src2_value;
    logic [$clog2(`ROB_SZ)-1:0] src2_tag;
    logic [$clog2(`LSQ_SZ)-1:0] lsq_idx;
} ID_IS_PACKET;

typedef struct packed {
    logic        valid;
    INST         inst;
    logic [`XLEN-1:0] PC;
    logic [`XLEN-1:0] NPC;
    ALU_OPA_SELECT opa_select;
    ALU_OPB_SELECT opb_select;
    ALU_FUNC       alu_func;
    logic        has_dest;
    logic [4:0]  dest_reg_idx;
    logic [$clog2(`ROB_SZ)-1:0] dest_tag;
    logic        rd_mem;
    logic        wr_mem;
    logic        cond_branch;
    logic        uncond_branch;
    logic        csr_op;
    logic        halt;
    logic        illegal;
    logic [`XLEN-1:0] rs1_value;
    logic [`XLEN-1:0] rs2_value;
    logic [$clog2(`LSQ_SZ)-1:0] lsq_idx;
} IS_EX_PACKET;

typedef struct packed {
    logic             valid;
    logic             done;
    logic [$clog2(`ROB_SZ)-1:0] dest_tag;
    logic [`XLEN-1:0] result;
    logic             branch_taken;
    logic [`XLEN-1:0] branch_target;
} EX_CDB_PACKET;

typedef struct packed { logic fetch_en; logic redirect_valid; logic [`XLEN-1:0] redirect_target; } FETCH_CTRL_PACKET;
typedef struct packed { logic [3:0] response; logic [63:0] data; logic [3:0] tag; } FETCH_MEM_IN_PACKET;
typedef struct packed { BUS_COMMAND command; logic [`XLEN-1:0] addr; } FETCH_MEM_OUT_PACKET;
typedef struct packed { logic valid; logic is_load; logic is_store; logic [$clog2(`ROB_SZ)-1:0] rob_tag; MEM_SIZE mem_size; logic rd_unsigned; } LSQ_DISPATCH_PACKET;
typedef struct packed { logic valid; logic [$clog2(`LSQ_SZ)-1:0] lsq_idx; logic [$clog2(`ROB_SZ)-1:0] rob_tag; logic [`XLEN-1:0] addr; logic [`XLEN-1:0] store_data; } EX_LSQ_PACKET;
typedef struct packed { logic valid; BUS_COMMAND command; logic [`XLEN-1:0] addr; logic [`XLEN-1:0] store_data; MEM_SIZE mem_size; logic rd_unsigned; logic [$clog2(`ROB_SZ)-1:0] rob_tag; logic [$clog2(`LSQ_SZ)-1:0] lsq_idx; } DCACHE_REQ_PACKET;
typedef struct packed { logic valid; logic [`XLEN-1:0] load_data; logic [$clog2(`ROB_SZ)-1:0] rob_tag; logic [$clog2(`LSQ_SZ)-1:0] lsq_idx; } DCACHE_RSP_PACKET;

`endif // __SYS_DEFS_SVH__
