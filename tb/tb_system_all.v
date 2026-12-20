// -----------------------------------------------------------------------------
// tb_system_all.v  --  End-to-End System Verification for top_stack_cpu
//
// Runs all 7 mandatory system test programs from prog/*.hex:
//   1. sample_5_3.hex   : PUSH 5, PUSH 3, ADD, PUSH 2, SUB, HALT -> top=6, depth=1, halted=1
//   2. push4.hex        : 4x PUSH, HALT                          -> top=4, depth=4, halted=1, 0 stalls
//   3. push_add.hex     : PUSH 5, PUSH 3, ADD, HALT              -> top=8, depth=1, halted=1, 1 stall
//   4. jz_taken.hex     : PUSH 0, JZ 4, PUSH 7, PUSH 7, PUSH 1   -> top=1, depth=1, halted=1
//   5. jz_not_taken.hex : PUSH 1, JZ 4, PUSH 7, HALT, PUSH 9     -> top=7, depth=1, halted=1
//   6. empty_add.hex    : ADD on empty stack                     -> error=1
//   7. full_push.hex    : 17th PUSH on full stack                -> error=1
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
`include "defs.vh"

module tb_system_all;
    reg clk;
    reg rst;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    // 7 parallel DUT instances (one per program)
    wire        h1, e1, h2, e2, h3, e3, h4, e4, h5, e5, h6, e6, h7, e7;
    wire [15:0] t1, t2, t3, t4, t5, t6, t7;
    wire [4:0]  d1, d2, d3, d4, d5, d6, d7;
    wire [31:0] c1, c2, c3, c4, c5, c6, c7;
    wire [31:0] r1, r2, r3, r4, r5, r6, r7;

    top_stack_cpu #(.INIT_FILE("prog/sample_5_3.hex"))   u_sample (.clk(clk), .rst(rst), .halted(h1), .error(e1), .stack_top(t1), .depth(d1), .cycle_count(c1), .retired_count(r1));
    top_stack_cpu #(.INIT_FILE("prog/push4.hex"))        u_push4  (.clk(clk), .rst(rst), .halted(h2), .error(e2), .stack_top(t2), .depth(d2), .cycle_count(c2), .retired_count(r2));
    top_stack_cpu #(.INIT_FILE("prog/push_add.hex"))     u_padd   (.clk(clk), .rst(rst), .halted(h3), .error(e3), .stack_top(t3), .depth(d3), .cycle_count(c3), .retired_count(r3));
    top_stack_cpu #(.INIT_FILE("prog/jz_taken.hex"))     u_jzt    (.clk(clk), .rst(rst), .halted(h4), .error(e4), .stack_top(t4), .depth(d4), .cycle_count(c4), .retired_count(r4));
    top_stack_cpu #(.INIT_FILE("prog/jz_not_taken.hex")) u_jznt   (.clk(clk), .rst(rst), .halted(h5), .error(e5), .stack_top(t5), .depth(d5), .cycle_count(c5), .retired_count(r5));
    top_stack_cpu #(.INIT_FILE("prog/empty_add.hex"))    u_eadd   (.clk(clk), .rst(rst), .halted(h6), .error(e6), .stack_top(t6), .depth(d6), .cycle_count(c6), .retired_count(r6));
    top_stack_cpu #(.INIT_FILE("prog/full_push.hex"))    u_fpush  (.clk(clk), .rst(rst), .halted(h7), .error(e7), .stack_top(t7), .depth(d7), .cycle_count(c7), .retired_count(r7));

    // Count stalls in push4 and push_add
    integer stalls_push4, stalls_push_add;
    always @(posedge clk) begin
        if (rst) begin
            stalls_push4    <= 0;
            stalls_push_add <= 0;
        end else begin
            if (u_push4.fsm_state == `S_STALL) stalls_push4    <= stalls_push4 + 1;
            if (u_padd.fsm_state  == `S_STALL) stalls_push_add <= stalls_push_add + 1;
        end
    end

    integer errs;

    initial begin
        $dumpfile("tb_system_all.vcd");
        $dumpvars(0, tb_system_all);

        errs = 0;
        rst  = 1'b1;
        repeat (2) @(posedge clk);
        #1;
        rst  = 1'b0;

        // Run enough cycles for all 7 programs (including 17-push overflow)
        repeat (40) @(posedge clk);
        #1;

        // 1. sample_5_3: top=6, depth=1, halted=1, error=0
        if (!(h1 && !e1 && t1 == 16'd6 && d1 == 5'd1)) begin
            $display("FAIL [sample_5_3]: halted=%b error=%b top=%0d depth=%0d", h1, e1, t1, d1);
            errs = errs + 1;
        end else
            $display("PASS [sample_5_3]   : top=%0d depth=%0d halted=%b cycles=%0d retired=%0d", t1, d1, h1, c1, r1);

        // 2. push4: top=4, depth=4, halted=1, error=0, 0 stalls
        if (!(h2 && !e2 && t2 == 16'd4 && d2 == 5'd4 && stalls_push4 == 0)) begin
            $display("FAIL [push4]: halted=%b error=%b top=%0d depth=%0d stalls=%0d", h2, e2, t2, d2, stalls_push4);
            errs = errs + 1;
        end else
            $display("PASS [push4]        : top=%0d depth=%0d stalls=%0d cycles=%0d retired=%0d", t2, d2, stalls_push4, c2, r2);

        // 3. push_add: top=8, depth=1, halted=1, error=0, 1 stall
        if (!(h3 && !e3 && t3 == 16'd8 && d3 == 5'd1 && stalls_push_add == 1)) begin
            $display("FAIL [push_add]: halted=%b error=%b top=%0d depth=%0d stalls=%0d", h3, e3, t3, d3, stalls_push_add);
            errs = errs + 1;
        end else
            $display("PASS [push_add]     : top=%0d depth=%0d stalls=%0d cycles=%0d retired=%0d", t3, d3, stalls_push_add, c3, r3);

        // 4. jz_taken: top=1, depth=1, halted=1, error=0
        if (!(h4 && !e4 && t4 == 16'd1 && d4 == 5'd1)) begin
            $display("FAIL [jz_taken]: halted=%b error=%b top=%0d depth=%0d", h4, e4, t4, d4);
            errs = errs + 1;
        end else
            $display("PASS [jz_taken]     : top=%0d depth=%0d halted=%b cycles=%0d retired=%0d", t4, d4, h4, c4, r4);

        // 5. jz_not_taken: top=7, depth=1, halted=1, error=0
        if (!(h5 && !e5 && t5 == 16'd7 && d5 == 5'd1)) begin
            $display("FAIL [jz_not_taken]: halted=%b error=%b top=%0d depth=%0d", h5, e5, t5, d5);
            errs = errs + 1;
        end else
            $display("PASS [jz_not_taken] : top=%0d depth=%0d halted=%b cycles=%0d retired=%0d", t5, d5, h5, c5, r5);

        // 6. empty_add: error=1
        if (!e6) begin
            $display("FAIL [empty_add]: halted=%b error=%b top=%0d depth=%0d", h6, e6, t6, d6);
            errs = errs + 1;
        end else
            $display("PASS [empty_add]    : error=%b depth=%0d cycles=%0d", e6, d6, c6);

        // 7. full_push: error=1
        if (!e7) begin
            $display("FAIL [full_push]: halted=%b error=%b top=%0d depth=%0d", h7, e7, t7, d7);
            errs = errs + 1;
        end else
            $display("PASS [full_push]    : error=%b depth=%0d cycles=%0d", e7, d7, c7);

        if (errs == 0)
            $display("ALL PASS");
        else
            $display("FAIL: %0d system test(s) failed", errs);

        $finish;
    end
endmodule
