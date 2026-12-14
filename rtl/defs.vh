`ifndef DEFS_VH
`define DEFS_VH

`define DATA_W 16
`define STACK_DEPTH 16
`define PC_W 8

`define OP_NOP  4'h0
`define OP_PUSH 4'h1
`define OP_POP   4'h2
`define OP_ADD  4'h3
`define OP_SUB  4'h4
`define OP_AND  4'h5
`define OP_OR   4'h6
`define OP_DUP  4'h7
`define OP_SWAP 4'h8
`define OP_JMP  4'h9
`define OP_JZ   4'hA
`define OP_HALT 4'hF

`ifndef ALU_ADD
`define ALU_ADD      3'b000
`define ALU_SUB      3'b001
`define ALU_AND      3'b010
`define ALU_OR       3'b011
`define ALU_PASS_IMM 3'b100
`endif

`ifndef STACK_NONE
`define STACK_NONE     3'b000
`define STACK_PUSH     3'b001
`define STACK_POP1     3'b010
`define STACK_REPLACE2 3'b011
`endif

`define S_RESET  3'd0
`define S_RUN    3'd1
`define S_STALL  3'd2
`define S_FLUSH  3'd3
`define S_DRAIN  3'd4
`define S_HALTED 3'd5
`define S_ERROR  3'd6

`endif
