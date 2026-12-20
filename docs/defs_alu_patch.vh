// defs.vh dosyasina eklenecek satirlar (B ile birlikte onaylayin)
`ifndef ALU_ADD
`define ALU_ADD      3'b000   // nos + tos
`define ALU_SUB      3'b001   // nos - tos
`define ALU_AND      3'b010   // nos & tos
`define ALU_OR       3'b011   // nos | tos
`define ALU_PASS_IMM 3'b100   // sign_extend(imm8)
`endif
`ifndef OP_JMP
`define OP_JMP 4'h9
`define OP_JZ  4'hA
`endif
