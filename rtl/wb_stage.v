//==============================================================================
// wb_stage.v - Writeback stage glue logic (Member C)
//
// Connects the EX/WB pipeline register outputs to hardware_stack.
// Invalid / bubble entries force STACK_OP_NONE so the stack is not modified.
// The freeze input is driven by the control unit when FSM is in S_ERROR.
//==============================================================================

`timescale 1ns / 1ps
`include "defs.vh"

module wb_stage (
    input  wire [`DATA_W-1:0]     alu_result,
    input  wire [`STACK_OP_W-1:0] stack_op,
    input  wire                   valid,

    output wire [`DATA_W-1:0]     wb_data,
    output wire [`STACK_OP_W-1:0] wb_stack_op,
    output wire                   wb_valid
);

    assign wb_data     = alu_result;
    assign wb_valid    = valid;
    // Bubbles must never modify the stack (decision #6)
    assign wb_stack_op = valid ? stack_op : `STACK_OP_NONE;

endmodule
