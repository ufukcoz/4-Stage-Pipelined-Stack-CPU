// -----------------------------------------------------------------------------
// id_ex_register.v  --  Member B
//
// ID/EX pipeline register. Passes decoded control signals, stack operands
// (TOS, NOS), and 8-bit immediate/branch target from ID to EX.
//
// Bubble definition (Design Decision #6):
//   On rst, flush (stall or branch), or !id_valid:
//     ex_valid    <= 1'b0
//     ex_stack_op <= `STACK_NONE
//     ex_is_jmp   <= 1'b0
//     ex_is_jz    <= 1'b0
//     ex_alu_op   <= `ALU_ADD
//     ex_tos/nos  <= 0
//     ex_imm      <= 8'd0
//
// Interfaces directly with:
//   - Member B: control_unit (dec_* inputs, idex_flush)
//   - Member C: hardware_stack (tos, nos inputs; ex_valid, ex_stack_op outputs)
//   - Member D: alu (ex_alu_op, ex_tos, ex_nos, ex_imm)
//               branch_unit (ex_valid, ex_is_jmp, ex_is_jz, ex_tos, ex_imm)
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
`include "defs.vh"

module id_ex_register #(
    parameter DATA_W = 16
) (
    input                       clk,
    input                       rst,          // synchronous, active high
    input                       flush,        // 1 = insert bubble (stall/branch)

    // From ID stage (control_unit + hardware_stack + if_id_register)
    input                       id_valid,
    input  [2:0]                id_alu_op,
    input  [2:0]                id_stack_op,
    input                       id_is_jmp,
    input                       id_is_jz,
    input  [DATA_W-1:0]         id_tos,
    input  [DATA_W-1:0]         id_nos,
    input  [7:0]                id_imm,       // id_instr[7:0] (imm8 or branch target)

    // To EX stage (alu + branch_unit + ex_wb_register + control_unit + stack)
    output reg                  ex_valid,
    output reg [2:0]            ex_alu_op,
    output reg [2:0]            ex_stack_op,
    output reg                  ex_is_jmp,
    output reg                  ex_is_jz,
    output reg [DATA_W-1:0]     ex_tos,
    output reg [DATA_W-1:0]     ex_nos,
    output reg [7:0]            ex_imm
);

    always @(posedge clk) begin
        if (rst || flush || !id_valid) begin
            ex_valid    <= 1'b0;
            ex_alu_op   <= `ALU_ADD;
            ex_stack_op <= `STACK_NONE;
            ex_is_jmp   <= 1'b0;
            ex_is_jz    <= 1'b0;
            ex_tos      <= {DATA_W{1'b0}};
            ex_nos      <= {DATA_W{1'b0}};
            ex_imm      <= 8'd0;
        end else begin
            ex_valid    <= 1'b1;
            ex_alu_op   <= id_alu_op;
            ex_stack_op <= id_stack_op;
            ex_is_jmp   <= id_is_jmp;
            ex_is_jz    <= id_is_jz;
            ex_tos      <= id_tos;
            ex_nos      <= id_nos;
            ex_imm      <= id_imm;
        end
    end

endmodule
