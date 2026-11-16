//==============================================================================
// tb_stack.v - Self-checking unit testbench for Member C modules
//
// Tests hardware_stack.v together with ex_wb_register.v and wb_stage.v so that
// write-through, bubbles, and ERROR freeze behave as in the real pipeline.
//
// At the end prints: ALL TESTS PASSED   or   FAIL: <reason>
//==============================================================================

`timescale 1ns / 1ps
`include "defs.vh"

module tb_stack;

    //--------------------------------------------------------------------------
    // Clock / reset
    //--------------------------------------------------------------------------
    reg clk;
    reg rst;

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk; // 100 MHz
    end

    //--------------------------------------------------------------------------
    // EX-side stimulus (inputs to EX/WB register)
    //--------------------------------------------------------------------------
    reg                   flush;
    reg                   en;
    reg [`DATA_W-1:0]     alu_result_in;
    reg [`STACK_OP_W-1:0] stack_op_in;
    reg                   valid_in;
    reg                   freeze;

    //--------------------------------------------------------------------------
    // EX/WB -> WB -> stack interconnect
    //--------------------------------------------------------------------------
    wire [`DATA_W-1:0]     alu_result_wb;
    wire [`STACK_OP_W-1:0] stack_op_wb;
    wire                   valid_wb;

    wire [`DATA_W-1:0]     wb_data;
    wire [`STACK_OP_W-1:0] wb_stack_op;
    wire                   wb_valid;

    wire [`DATA_W-1:0]     tos;
    wire [`DATA_W-1:0]     nos;
    wire [`SP_W-1:0]       depth;
    wire [`SP_W-1:0]       depth_eff;
    wire                   empty;
    wire                   full;
    wire                   underflow_err;
    wire                   overflow_err;

    ex_wb_register u_ex_wb (
        .clk            (clk),
        .rst            (rst),
        .flush          (flush),
        .en             (en),
        .alu_result_in  (alu_result_in),
        .stack_op_in    (stack_op_in),
        .valid_in       (valid_in),
        .alu_result_out (alu_result_wb),
        .stack_op_out   (stack_op_wb),
        .valid_out      (valid_wb)
    );

    wb_stage u_wb (
        .alu_result (alu_result_wb),
        .stack_op   (stack_op_wb),
        .valid      (valid_wb),
        .wb_data    (wb_data),
        .wb_stack_op(wb_stack_op),
        .wb_valid   (wb_valid)
    );

    hardware_stack u_stack (
        .clk           (clk),
        .rst           (rst),
        .freeze        (freeze),
        .valid         (wb_valid),
        .stack_op      (wb_stack_op),
        .data_in       (wb_data),
        .tos           (tos),
        .nos           (nos),
        .depth         (depth),
        .depth_eff     (depth_eff),
        .empty         (empty),
        .full          (full),
        .underflow_err (underflow_err),
        .overflow_err  (overflow_err)
    );

    //--------------------------------------------------------------------------
    // Self-check helpers
    //--------------------------------------------------------------------------
    integer errors;
    integer test_num;

    task fail;
        input [8*64-1:0] msg;
        begin
            $display("FAIL: %0s", msg);
            errors = errors + 1;
        end
    endtask

    task check_eq_int;
        input [8*48-1:0] name;
        input integer    actual;
        input integer    expected;
        begin
            if (actual !== expected) begin
                $display("  MISMATCH %0s: got %0d expected %0d", name, actual, expected);
                errors = errors + 1;
            end
        end
    endtask

    task check_eq_hex;
        input [8*48-1:0] name;
        input [`DATA_W-1:0] actual;
        input [`DATA_W-1:0] expected;
        begin
            if (actual !== expected) begin
                $display("  MISMATCH %0s: got 0x%04h expected 0x%04h", name, actual, expected);
                errors = errors + 1;
            end
        end
    endtask

    task check_eq_bit;
        input [8*48-1:0] name;
        input            actual;
        input            expected;
        begin
            if (actual !== expected) begin
                $display("  MISMATCH %0s: got %b expected %b", name, actual, expected);
                errors = errors + 1;
            end
        end
    endtask

    // Drive an EX-side operation that will appear in WB on the next cycle
    task issue_op;
        input [`STACK_OP_W-1:0] op;
        input [`DATA_W-1:0]     data;
        input                   v;
        begin
            @(negedge clk);
            flush         = 1'b0;
            en            = 1'b1;
            stack_op_in   = op;
            alu_result_in = data;
            valid_in      = v;
            @(posedge clk);
            #1; // allow write-through combinational settle
        end
    endtask

    // Issue NONE bubble into WB
    task issue_bubble;
        begin
            issue_op(`STACK_OP_NONE, 16'h0000, 1'b0);
        end
    endtask

    // Wait one cycle with no new EX write (hold EX/WB by issuing NONE valid=0)
    task idle_cycle;
        begin
            issue_bubble;
        end
    endtask

    //--------------------------------------------------------------------------
    // Main test sequence
    //--------------------------------------------------------------------------
    initial begin
        errors   = 0;
        test_num = 0;

        // Defaults
        rst           = 1'b1;
        flush         = 1'b0;
        en            = 1'b1;
        alu_result_in = 16'h0000;
        stack_op_in   = `STACK_OP_NONE;
        valid_in      = 1'b0;
        freeze        = 1'b0;

        //======================================================================
        // 1) Reset behavior
        //======================================================================
        test_num = 1;
        $display("TEST %0d: Reset behavior", test_num);
        repeat (3) @(posedge clk);
        rst = 1'b0;
        @(posedge clk);
        #1;
        check_eq_bit("empty_after_reset", empty, 1'b1);
        check_eq_bit("full_after_reset",  full,  1'b0);
        check_eq_int("depth_after_reset", depth, 0);
        check_eq_int("depth_eff_after_reset", depth_eff, 0);
        check_eq_hex("tos_after_reset", tos, 16'h0000);
        check_eq_hex("nos_after_reset", nos, 16'h0000);
        check_eq_bit("underflow_after_reset", underflow_err, 1'b0);
        check_eq_bit("overflow_after_reset",  overflow_err,  1'b0);
        check_eq_bit("valid_wb_after_reset",  valid_wb,      1'b0);

        //======================================================================
        // 2) Initial empty stack
        //======================================================================
        test_num = 2;
        $display("TEST %0d: Initial empty stack", test_num);
        check_eq_bit("empty", empty, 1'b1);
        check_eq_int("depth", depth, 0);

        //======================================================================
        // 3) Single PUSH
        //======================================================================
        test_num = 3;
        $display("TEST %0d: Single PUSH", test_num);
        // Cycle N: op enters EX/WB; Cycle N write-through visible in WB
        issue_op(`STACK_OP_PUSH, 16'h0005, 1'b1);
        // During WB of PUSH 5: write-through TOS must be 5, depth_eff=1
        check_eq_hex("tos_wt_push5", tos, 16'h0005);
        check_eq_int("depth_eff_push5", depth_eff, 1);
        check_eq_bit("empty_during_push5", empty, 1'b1); // registered depth still 0
        check_eq_int("depth_during_push5", depth, 0);
        // Next cycle: SP committed
        idle_cycle;
        check_eq_hex("tos_after_push5", tos, 16'h0005);
        check_eq_int("depth_after_push5", depth, 1);
        check_eq_bit("empty_after_push5", empty, 1'b0);

        //======================================================================
        // 4) Multiple consecutive PUSH
        //======================================================================
        test_num = 4;
        $display("TEST %0d: Multiple consecutive PUSH", test_num);
        issue_op(`STACK_OP_PUSH, 16'h0003, 1'b1);
        check_eq_hex("tos_wt_push3", tos, 16'h0003);
        check_eq_hex("nos_wt_push3", nos, 16'h0005);
        check_eq_int("depth_eff_push3", depth_eff, 2);
        idle_cycle;
        check_eq_hex("tos_after_push3", tos, 16'h0003);
        check_eq_hex("nos_after_push3", nos, 16'h0005);
        check_eq_int("depth_after_push3", depth, 2);

        issue_op(`STACK_OP_PUSH, 16'h00AA, 1'b1);
        check_eq_hex("tos_wt_pushAA", tos, 16'h00AA);
        check_eq_hex("nos_wt_pushAA", nos, 16'h0003);
        idle_cycle;
        check_eq_int("depth_after_3pushes", depth, 3);

        //======================================================================
        // 5) TOS and NOS correctness
        //======================================================================
        test_num = 5;
        $display("TEST %0d: TOS and NOS correctness", test_num);
        check_eq_hex("tos_stack_top", tos, 16'h00AA);
        check_eq_hex("nos_stack_next", nos, 16'h0003);

        //======================================================================
        // 6) POP1
        //======================================================================
        test_num = 6;
        $display("TEST %0d: POP1 operation", test_num);
        issue_op(`STACK_OP_POP1, 16'h0000, 1'b1);
        // Write-through: TOS becomes previous NOS (0x0003), NOS becomes 0x0005
        check_eq_hex("tos_wt_pop1", tos, 16'h0003);
        check_eq_hex("nos_wt_pop1", nos, 16'h0005);
        check_eq_int("depth_eff_pop1", depth_eff, 2);
        idle_cycle;
        check_eq_hex("tos_after_pop1", tos, 16'h0003);
        check_eq_hex("nos_after_pop1", nos, 16'h0005);
        check_eq_int("depth_after_pop1", depth, 2);

        //======================================================================
        // 7) REPLACE2
        //======================================================================
        test_num = 7;
        $display("TEST %0d: REPLACE2 operation", test_num);
        // Stack is [5, 3]; REPLACE2 with 8 (like ADD of 5+3)
        issue_op(`STACK_OP_REPLACE2, 16'h0008, 1'b1);
        check_eq_hex("tos_wt_replace2", tos, 16'h0008);
        check_eq_hex("nos_wt_replace2", nos, 16'h0000); // only one element left after
        check_eq_int("depth_eff_replace2", depth_eff, 1);
        idle_cycle;
        check_eq_hex("tos_after_replace2", tos, 16'h0008);
        check_eq_int("depth_after_replace2", depth, 1);

        //======================================================================
        // 8) Write-through behavior (PUSH then read same cycle)
        //======================================================================
        test_num = 8;
        $display("TEST %0d: Write-through behavior", test_num);
        issue_op(`STACK_OP_PUSH, 16'h0011, 1'b1);
        // Same cycle as WB PUSH: ID must see updated TOS/NOS via write-through.
        // Registered SP/depth still reflects the pre-commit state (1).
        check_eq_hex("wt_tos", tos, 16'h0011);
        check_eq_hex("wt_nos", nos, 16'h0008);
        check_eq_int("wt_depth_eff", depth_eff, 2);
        check_eq_int("depth_during_wt_push", depth, 1);
        idle_cycle;
        check_eq_int("depth_after_wt_push", depth, 2);

        // REPLACE2 write-through with two elements present
        issue_op(`STACK_OP_REPLACE2, 16'h0019, 1'b1); // 8+11 style -> 25
        check_eq_hex("wt_replace_tos", tos, 16'h0019);
        check_eq_int("wt_replace_depth_eff", depth_eff, 1);
        check_eq_int("depth_during_wt_replace", depth, 2);
        idle_cycle;
        check_eq_hex("tos_after_wt_replace", tos, 16'h0019);
        check_eq_int("depth_after_wt_replace", depth, 1);

        //======================================================================
        // 9) Stack depth tracking
        //======================================================================
        test_num = 9;
        $display("TEST %0d: Stack depth tracking", test_num);
        // Reset to known state
        @(negedge clk);
        rst = 1'b1;
        freeze = 1'b0;
        valid_in = 1'b0;
        stack_op_in = `STACK_OP_NONE;
        @(posedge clk);
        @(negedge clk);
        rst = 1'b0;
        @(posedge clk);
        #1;
        check_eq_int("depth_cleared", depth, 0);

        issue_op(`STACK_OP_PUSH, 16'h0001, 1'b1);
        idle_cycle;
        check_eq_int("depth_1", depth, 1);
        issue_op(`STACK_OP_PUSH, 16'h0002, 1'b1);
        idle_cycle;
        check_eq_int("depth_2", depth, 2);
        issue_op(`STACK_OP_PUSH, 16'h0003, 1'b1);
        idle_cycle;
        check_eq_int("depth_3", depth, 3);
        issue_op(`STACK_OP_POP1, 16'h0000, 1'b1);
        idle_cycle;
        check_eq_int("depth_2_after_pop", depth, 2);

        //======================================================================
        // 10) Full stack detection
        // 13) Boundary at depth 16
        //======================================================================
        test_num = 10;
        $display("TEST %0d: Full stack detection / fill to 16", test_num);
        @(negedge clk);
        rst = 1'b1;
        @(posedge clk);
        @(negedge clk);
        rst = 1'b0;
        @(posedge clk);
        #1;

        begin : fill_stack
            integer k;
            for (k = 0; k < 16; k = k + 1) begin
                issue_op(`STACK_OP_PUSH, k[15:0] + 16'h1000, 1'b1);
            end
        end
        // The 16th PUSH is sitting in WB; commit it with one idle cycle.
        idle_cycle;
        check_eq_int("depth_16", depth, 16);
        check_eq_bit("full_at_16", full, 1'b1);
        check_eq_bit("empty_at_16", empty, 1'b0);
        check_eq_hex("tos_at_full", tos, 16'h100F); // last pushed value

        //======================================================================
        // 11) Overflow detection
        //======================================================================
        test_num = 11;
        $display("TEST %0d: Overflow detection", test_num);
        issue_op(`STACK_OP_PUSH, 16'hDEAD, 1'b1);
        check_eq_bit("overflow_err_asserted", overflow_err, 1'b1);
        check_eq_int("depth_unchanged_on_overflow", depth, 16);
        check_eq_hex("tos_unchanged_on_overflow", tos, 16'h100F);
        check_eq_int("depth_eff_on_overflow", depth_eff, 16); // push rejected
        idle_cycle;
        check_eq_bit("overflow_cleared_when_idle", overflow_err, 1'b0);
        check_eq_int("depth_still_16", depth, 16);

        //======================================================================
        // 12) Underflow detection
        // 13) Boundary at depth 0
        //======================================================================
        test_num = 12;
        $display("TEST %0d: Underflow detection / depth 0", test_num);
        @(negedge clk);
        rst = 1'b1;
        @(posedge clk);
        @(negedge clk);
        rst = 1'b0;
        @(posedge clk);
        #1;
        check_eq_int("depth_0", depth, 0);
        check_eq_bit("empty_at_0", empty, 1'b1);

        issue_op(`STACK_OP_POP1, 16'h0000, 1'b1);
        check_eq_bit("underflow_pop_empty", underflow_err, 1'b1);
        check_eq_int("depth_still_0_pop", depth, 0);

        idle_cycle;
        issue_op(`STACK_OP_REPLACE2, 16'h00FF, 1'b1);
        check_eq_bit("underflow_replace_empty", underflow_err, 1'b1);
        check_eq_int("depth_still_0_replace", depth, 0);

        // Need exactly one element then REPLACE2 -> underflow
        idle_cycle;
        issue_op(`STACK_OP_PUSH, 16'h0007, 1'b1);
        idle_cycle;
        check_eq_int("depth_1_before_bad_replace", depth, 1);
        issue_op(`STACK_OP_REPLACE2, 16'h0099, 1'b1);
        check_eq_bit("underflow_replace_depth1", underflow_err, 1'b1);
        check_eq_int("depth_unchanged_bad_replace", depth, 1);
        check_eq_hex("tos_unchanged_bad_replace", tos, 16'h0007);

        //======================================================================
        // 14) Frozen in ERROR state
        //======================================================================
        test_num = 14;
        $display("TEST %0d: Stack frozen in ERROR state", test_num);
        // depth=1, TOS=7; freeze and attempt PUSH/POP
        @(negedge clk);
        freeze = 1'b1;
        issue_op(`STACK_OP_PUSH, 16'h0BAD, 1'b1);
        check_eq_int("depth_frozen_push", depth, 1);
        check_eq_hex("tos_frozen_push", tos, 16'h0007);
        check_eq_bit("no_overflow_when_frozen", overflow_err, 1'b0);

        issue_op(`STACK_OP_POP1, 16'h0000, 1'b1);
        check_eq_int("depth_frozen_pop", depth, 1);
        check_eq_hex("tos_frozen_pop", tos, 16'h0007);
        check_eq_bit("no_underflow_when_frozen", underflow_err, 1'b0);

        // Clear any op that was parked in EX/WB while frozen, then unfreeze.
        // Otherwise the parked POP1 would commit on the first unfrozen cycle.
        @(negedge clk);
        flush = 1'b1;
        valid_in = 1'b0;
        stack_op_in = `STACK_OP_NONE;
        @(posedge clk);
        #1;
        @(negedge clk);
        flush = 1'b0;
        freeze = 1'b0;
        idle_cycle;
        check_eq_int("depth_after_unfreeze", depth, 1);
        check_eq_hex("tos_after_unfreeze", tos, 16'h0007);

        //======================================================================
        // 15) Invalid / bubble entries do not modify the stack
        //======================================================================
        test_num = 15;
        $display("TEST %0d: Bubbles do not modify the stack", test_num);
        issue_op(`STACK_OP_PUSH, 16'h0BEE, 1'b0); // valid=0 bubble with PUSH encoding
        check_eq_int("depth_bubble_push", depth, 1);
        check_eq_hex("tos_bubble_push", tos, 16'h0007);
        check_eq_bit("wb_stack_op_forced_none", (wb_stack_op == `STACK_OP_NONE), 1'b1);

        // Flush EX/WB -> bubble
        @(negedge clk);
        flush = 1'b1;
        valid_in = 1'b1;
        stack_op_in = `STACK_OP_PUSH;
        alu_result_in = 16'h0ACE;
        @(posedge clk);
        #1;
        check_eq_bit("valid_wb_after_flush", valid_wb, 1'b0);
        check_eq_int("depth_after_flush", depth, 1);
        check_eq_hex("tos_after_flush", tos, 16'h0007);

        @(negedge clk);
        flush = 1'b0;
        valid_in = 1'b0;
        stack_op_in = `STACK_OP_NONE;

        //======================================================================
        // Extra: EX/WB then WB path for a committed PUSH after bubble
        //======================================================================
        test_num = 16;
        $display("TEST %0d: Valid PUSH after bubble still works", test_num);
        issue_op(`STACK_OP_PUSH, 16'h0031, 1'b1);
        idle_cycle;
        check_eq_int("depth_after_valid_push", depth, 2);
        check_eq_hex("tos_after_valid_push", tos, 16'h0031);
        check_eq_hex("nos_after_valid_push", nos, 16'h0007);

        //======================================================================
        // Summary
        //======================================================================
        #20;
        if (errors == 0) begin
            $display("ALL TESTS PASSED");
        end
        else begin
            $display("FAIL: %0d check(s) failed (last test section %0d)", errors, test_num);
        end
        $finish;
    end

    // Watchdog
    initial begin
        #200000;
        $display("FAIL: testbench watchdog timeout");
        $finish;
    end

endmodule
