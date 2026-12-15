// -----------------------------------------------------------------------------
// defs.vh  --  Single Source of Truth (Member B unified with C & D)
//
// 4-Stage Pipelined Stack CPU (IF -> ID -> EX -> WB)
// Mandatory ISA only (Bonus instructions DUP/SWAP disabled -> illegal opcode).
//
// Frozen Design Decisions (#1 - #8):
//   #1 Mealy same-cycle flush/stall: branch_taken and hazard assert flush/stall
//      combinationally in the same cycle; S_FLUSH and S_STALL remain visible states.
//   #2 Branch in S_DRAIN: branch_taken has priority over DRAIN -> flush & S_RUN.
//   #3 Overflow/Underflow check uses depth_eff (includes WB + EX effects).
//   #4 Wrong-path error suppression: branch_taken=1 suppresses ID-stage errors.
//   #5 Undefined opcodes (0x7, 0x8, 0xB..0xE) -> ERROR (not silent NOP).
//   #6 Bubble definition: stack_op = STACK_NONE, is_jmp = 0, is_jz = 0, valid = 0.
//   #7 16-bit signed wrap-around; SUB = NOS - TOS; JZ decision in EX, pop in WB;
//      JZ writes stack so it stalls a following stack-reading instruction.
//   #8 Synchronous reset (S_RESET = 1 cycle); ERROR freezes PC & stack until rst;
//      STACK_DEPTH = 16, depth width = 5 bits.
// -----------------------------------------------------------------------------
`ifndef DEFS_VH
`define DEFS_VH

// -----------------------------------------------------------------------------
// Architecture widths
// -----------------------------------------------------------------------------
`define DATA_W         16
`define INSTR_W        16
`define PC_W           8
`define STACK_DEPTH    16
`define DEPTH_W        5

// -----------------------------------------------------------------------------
// ISA Opcodes (instr[15:12]) -- 10 Mandatory Instructions
// -----------------------------------------------------------------------------
`define OP_NOP         4'h0   // 0000: No operation
`define OP_PUSH        4'h1   // 10ii: Push sign-extended 8-bit imm
`define OP_POP         4'h2   // 2000: Pop TOS
`define OP_ADD         4'h3   // 3000: NOS + TOS -> replace top 2
`define OP_SUB         4'h4   // 4000: NOS - TOS -> replace top 2
`define OP_AND         4'h5   // 5000: NOS & TOS -> replace top 2
`define OP_OR          4'h6   // 6000: NOS | TOS -> replace top 2
// 4'h7 (DUP), 4'h8 (SWAP): Bonus disabled -> illegal opcode -> ERROR
`define OP_JMP         4'h9   // 90aa: Unconditional jump to addr aa
`define OP_JZ          4'hA   // A0aa: Pop TOS; jump to addr aa if TOS == 0
// 4'hB .. 4'hE: Undefined -> illegal opcode -> ERROR
`define OP_HALT        4'hF   // F000: Drain pipeline and halt

// -----------------------------------------------------------------------------
// ALU Operation Codes (3-bit) -- matches Member D (alu.v)
// -----------------------------------------------------------------------------
`define ALU_ADD        3'b000 // nos + tos
`define ALU_SUB        3'b001 // nos - tos
`define ALU_AND        3'b010 // nos & tos
`define ALU_OR         3'b011 // nos | tos
`define ALU_PASS_IMM   3'b100 // sign_extend(imm8)

// -----------------------------------------------------------------------------
// Stack Operation Codes (3-bit) -- matches Member C (hardware_stack.v)
// -----------------------------------------------------------------------------
`define STACK_NONE     3'b000 // no stack modification
`define STACK_PUSH     3'b001 // mem[SP] <= data, SP + 1
`define STACK_POP1     3'b010 // SP - 1
`define STACK_REPLACE2 3'b011 // mem[SP-2] <= result, SP - 1

// -----------------------------------------------------------------------------
// Control Unit FSM States (3-bit, 7 states)
// -----------------------------------------------------------------------------
`define S_RESET        3'd0   // Synchronous reset (1 cycle)
`define S_RUN          3'd1   // Normal pipeline execution
`define S_STALL        3'd2   // 1-cycle data hazard stall
`define S_FLUSH        3'd3   // Branch taken flush (2-cycle penalty)
`define S_DRAIN        3'd4   // HALT received; draining EX and WB
`define S_HALTED       3'd5   // Pipeline empty; CPU halted until rst
`define S_ERROR        3'd6   // Fatal error; PC & stack frozen until rst

`endif
