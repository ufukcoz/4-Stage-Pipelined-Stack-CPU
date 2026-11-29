// alu.v -- Member D. Combinational ALU. SUB = NOS - TOS (design point #7).
`include "defs.vh"
`ifndef ALU_ADD
`define ALU_ADD      3'b000
`define ALU_SUB      3'b001
`define ALU_AND      3'b010
`define ALU_OR       3'b011
`define ALU_PASS_IMM 3'b100
`endif

module alu #(
    parameter DATA_W = 16
) (
    input  [2:0]        alu_op,
    input  [DATA_W-1:0] tos,      // operand b (top of stack)
    input  [DATA_W-1:0] nos,      // operand a (next of stack)
    input  [7:0]        imm,      // 8-bit immediate (PUSH)
    output reg [DATA_W-1:0] result,
    output              zero      // result == 0
);
    wire [DATA_W-1:0] imm_sext = {{(DATA_W-8){imm[7]}}, imm};

    always @* begin
        case (alu_op)
            `ALU_ADD:      result = nos + tos;
            `ALU_SUB:      result = nos - tos;
            `ALU_AND:      result = nos & tos;
            `ALU_OR:       result = nos | tos;
            `ALU_PASS_IMM: result = imm_sext;
            default:       result = {DATA_W{1'b0}};
        endcase
    end

    assign zero = (result == {DATA_W{1'b0}});
endmodule
