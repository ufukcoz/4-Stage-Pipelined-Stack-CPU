//==============================================================================
// ex_wb_register.v - EX/WB pipeline register (Member C)
//
// Carries alu_result, stack_op, and valid from EX into WB.
// Bubble / flush convention (roadmap decision #6):
//   valid = 0, stack_op = NONE, alu_result = 0
//
// Note: IF/ID (Member D) and ID/EX (Member B) live in separate modules so that
// parallel work does not overwrite other members' pipeline registers.
//==============================================================================

`timescale 1ns / 1ps
`include "defs.vh"

module ex_wb_register (
    input  wire                   clk,
    input  wire                   rst,            // synchronous, active-high
    input  wire                   flush,          // force bubble into WB
    input  wire                   en,             // clock enable (normally 1)

    input  wire [`DATA_W-1:0]     alu_result_in,
    input  wire [`STACK_OP_W-1:0] stack_op_in,
    input  wire                   valid_in,

    output reg  [`DATA_W-1:0]     alu_result_out,
    output reg  [`STACK_OP_W-1:0] stack_op_out,
    output reg                    valid_out
);

    always @(posedge clk) begin
        if (rst || flush) begin
            alu_result_out <= {`DATA_W{1'b0}};
            stack_op_out   <= `STACK_OP_NONE;
            valid_out      <= 1'b0;
        end
        else if (en) begin
            alu_result_out <= alu_result_in;
            stack_op_out   <= stack_op_in;
            valid_out      <= valid_in;
        end
        // en==0: hold previous EX/WB values
    end

endmodule
