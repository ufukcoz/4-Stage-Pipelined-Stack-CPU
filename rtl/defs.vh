//==============================================================================
// defs.vh - Shared project definitions (single source of truth)
//
// Owner note (Member A): This file is the agreed interface contract from the
// design report (Section 5 / 9 / 10) and roadmap design decisions.
// Member C created a minimal compatible skeleton because no repository or
// defs.vh existed yet. Member A may extend this file; keep encodings stable.
//==============================================================================

`ifndef DEFS_VH
`define DEFS_VH

// ----------------------------------------------------------------------------
// Architecture parameters
// ----------------------------------------------------------------------------
`define DATA_W        16
`define INSTR_W       16
`define STACK_DEPTH   16
`define SP_W          5
`define PC_W          8
`define OPCODE_W      4
`define IMM_W         8
`define ALU_OP_W      3
`define STACK_OP_W    3
`define STATE_W       3

// ----------------------------------------------------------------------------
// Instruction opcodes (Section 5.2)
// ----------------------------------------------------------------------------
`define OP_NOP   4'b0000
`define OP_PUSH  4'b0001
`define OP_POP   4'b0010
`define OP_ADD   4'b0011
`define OP_SUB   4'b0100
`define OP_AND   4'b0101
`define OP_OR    4'b0110
`define OP_DUP   4'b0111  // bonus (disabled -> ERROR)
`define OP_SWAP  4'b1000  // bonus (disabled -> ERROR)
`define OP_JMP   4'b1001
`define OP_JZ    4'b1010
`define OP_HALT  4'b1111

// ----------------------------------------------------------------------------
// ALU operation codes
// ----------------------------------------------------------------------------
`define ALU_ADD       3'b000
`define ALU_SUB       3'b001
`define ALU_AND       3'b010
`define ALU_OR        3'b011
`define ALU_PASS_IMM  3'b100
`define ALU_PASS_TOS  3'b101

// ----------------------------------------------------------------------------
// Stack operation codes (Section 6 WB table)
// ----------------------------------------------------------------------------
`define STACK_OP_NONE     3'b000
`define STACK_OP_PUSH     3'b001
`define STACK_OP_POP1     3'b010
`define STACK_OP_REPLACE2 3'b011

// ----------------------------------------------------------------------------
// Control FSM state codes (Section 9.1)
// ----------------------------------------------------------------------------
`define S_RESET   3'b000
`define S_RUN     3'b001
`define S_STALL   3'b010
`define S_FLUSH   3'b011
`define S_DRAIN   3'b100
`define S_HALTED  3'b101
`define S_ERROR   3'b110

`endif // DEFS_VH
