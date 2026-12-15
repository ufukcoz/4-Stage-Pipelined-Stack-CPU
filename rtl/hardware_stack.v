//==============================================================================
// hardware_stack.v - Hardware LIFO stack with write-through TOS/NOS
//
// Member C: Hardware Stack and Writeback (WB) Stage
//
// Specs (design report Section 7 + roadmap decisions #3, #6, #8):
//   - DATA_W = 16, STACK_DEPTH = 16, SP is 5 bits
//   - SP points to the next empty location
//   - TOS = mem[SP-1], NOS = mem[SP-2] (combinational, with write-through)
//   - Ops: NONE, PUSH, POP1, REPLACE2
//   - Bubbles (valid=0) must not modify the stack
//   - freeze=1 (ERROR state) freezes SP and memory until reset
//   - depth_eff accounts for the current-cycle WB write
//==============================================================================

`timescale 1ns / 1ps
`include "defs.vh"

module hardware_stack (
    input  wire                   clk,
    input  wire                   rst,           // synchronous, active-high
    input  wire                   freeze,        // ERROR: freeze stack updates
    input  wire                   valid,         // WB entry is valid (not a bubble)
    input  wire [`STACK_OP_W-1:0] stack_op,
    input  wire [`DATA_W-1:0]     data_in,       // wb_data / alu_result

    output wire [`DATA_W-1:0]     tos,
    output wire [`DATA_W-1:0]     nos,
    output wire [`SP_W-1:0]       depth,         // stack_depth == SP
    output wire [`SP_W-1:0]       depth_eff,     // depth after current WB op
    output wire                   empty,
    output wire                   full,
    output wire                   underflow_err,
    output wire                   overflow_err
);

    //--------------------------------------------------------------------------
    // Storage: mem[0] is the stack bottom; SP is next free index
    //--------------------------------------------------------------------------
    reg [`DATA_W-1:0] mem [0:`STACK_DEPTH-1];
    reg [`SP_W-1:0]   sp;

    integer i;

    //--------------------------------------------------------------------------
    // Combinational helpers from registered state
    //--------------------------------------------------------------------------
    wire [`SP_W-1:0] sp_m1 = sp - 5'd1;
    wire [`SP_W-1:0] sp_m2 = sp - 5'd2;
    wire [`SP_W-1:0] sp_m3 = sp - 5'd3;

    wire [`DATA_W-1:0] mem_tos = (sp >= 5'd1) ? mem[sp_m1] : {`DATA_W{1'b0}};
    wire [`DATA_W-1:0] mem_nos = (sp >= 5'd2) ? mem[sp_m2] : {`DATA_W{1'b0}};
    wire [`DATA_W-1:0] mem_nn  = (sp >= 5'd3) ? mem[sp_m3] : {`DATA_W{1'b0}};

    assign depth = sp;
    assign empty = (sp == 5'd0);
    assign full  = (sp == `STACK_DEPTH);

    // Active write request (ignored when bubble or frozen)
    wire do_op = valid && !freeze && !rst;

    wire want_push     = do_op && (stack_op == `STACK_OP_PUSH);
    wire want_pop1     = do_op && (stack_op == `STACK_OP_POP1);
    wire want_replace2 = do_op && (stack_op == `STACK_OP_REPLACE2);

    // Boundary checks (design decision #3 / #8)
    wire overflow_cond  = want_push && full;
    wire underflow_pop  = want_pop1 && (sp < 5'd1);
    wire underflow_rep  = want_replace2 && (sp < 5'd2);
    wire underflow_cond = underflow_pop || underflow_rep;

    assign overflow_err  = overflow_cond;
    assign underflow_err = underflow_cond;

    // Commit only when the requested op is legal
    wire do_push     = want_push && !overflow_cond;
    wire do_pop1     = want_pop1 && !underflow_pop;
    wire do_replace2 = want_replace2 && !underflow_rep;

    //--------------------------------------------------------------------------
    // depth_eff: registered depth adjusted by the current-cycle WB write
    // (Member B uses this for min_depth / consecutive-PUSH hazard checks.
    //  EX-stage pending writes are combined by the control unit on top of this.)
    //--------------------------------------------------------------------------
    reg [`SP_W-1:0] depth_eff_r;

    always @* begin
        depth_eff_r = sp;
        if (do_push)
            depth_eff_r = sp + 5'd1;
        else if (do_pop1 || do_replace2)
            depth_eff_r = sp - 5'd1;
    end

    assign depth_eff = depth_eff_r;

    //--------------------------------------------------------------------------
    // Write-through TOS / NOS (same-cycle visibility of WB write)
    //--------------------------------------------------------------------------
    reg [`DATA_W-1:0] tos_r;
    reg [`DATA_W-1:0] nos_r;

    always @* begin
        // Default: read from registered memory / SP
        tos_r = mem_tos;
        nos_r = mem_nos;

        if (do_push) begin
            // New TOS is the pushed value; previous TOS becomes NOS
            tos_r = data_in;
            nos_r = mem_tos;
        end
        else if (do_pop1) begin
            // Drop TOS; previous NOS becomes TOS
            tos_r = mem_nos;
            nos_r = mem_nn;
        end
        else if (do_replace2) begin
            // Replace top two with one result
            tos_r = data_in;
            nos_r = mem_nn;
        end
    end

    assign tos = tos_r;
    assign nos = nos_r;

    //--------------------------------------------------------------------------
    // Sequential update of SP and memory
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (rst) begin
            sp <= 5'd0;
            for (i = 0; i < `STACK_DEPTH; i = i + 1)
                mem[i] <= {`DATA_W{1'b0}};
        end
        else if (!freeze) begin
            if (do_push) begin
                mem[sp] <= data_in;
                sp      <= sp + 5'd1;
            end
            else if (do_pop1) begin
                sp <= sp - 5'd1;
            end
            else if (do_replace2) begin
                mem[sp_m2] <= data_in;
                sp         <= sp - 5'd1;
            end
            // NONE / illegal / bubble: hold state
        end
        // freeze==1: hold SP and memory (ERROR state)
    end

endmodule
