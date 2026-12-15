// -----------------------------------------------------------------------------
// tb_control_fsm.v  --  Member B Self-Checking Unit Testbench
//
// Tests:
//   1. Decoder truth table for all 10 mandatory opcodes + illegal opcodes + bubble
//   2. All 7 FSM states & transitions (RESET, RUN, STALL, FLUSH, DRAIN, HALTED, ERROR)
//   3. Mealy same-cycle stall & flush outputs (Decision #1)
//   4. Priority conflicts: error > branch_taken > hazard > HALT
//   5. Branch taken inside S_DRAIN returns to execution (Decision #2)
//   6. depth_eff underflow/overflow checks (Decision #3)
//   7. Wrong-path ID error suppression when branch_taken=1 (Decision #4)
//   8. Sticky S_ERROR / S_HALTED until synchronous rst (Decision #8)
//   9. id_ex_register normal latch + bubble on reset/flush/!id_valid (Decision #6)
//
// Output convention: prints "ALL PASS" or "FAIL: <reason>"
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
`include "defs.vh"

module tb_control_fsm;

    // Clock & Reset
    reg clk;
    reg rst;

    // Inputs to control_unit
    reg  [3:0] id_opcode;
    reg        id_valid;
    reg        ex_valid;
    reg  [2:0] ex_stack_op;
    reg        wb_valid;
    reg        branch_taken;
    reg  [4:0] depth_eff;
    reg        wb_underflow_err;
    reg        wb_overflow_err;

    // Outputs from control_unit
    wire [2:0] dec_alu_op;
    wire [2:0] dec_stack_op;
    wire       dec_uses_stack;
    wire       dec_writes_stack;
    wire       dec_is_branch;
    wire       dec_is_jmp;
    wire       dec_is_jz;
    wire       dec_is_halt;
    wire [1:0] dec_min_depth;
    wire       dec_illegal_op;

    wire       pc_en;
    wire       pc_load;
    wire       ifid_en;
    wire       ifid_flush;
    wire       idex_flush;
    wire       exwb_flush;
    wire       stack_freeze;
    wire       halted;
    wire       error;
    wire [2:0] fsm_state;

    // Signals for id_ex_register test
    reg  [15:0] reg_id_tos;
    reg  [15:0] reg_id_nos;
    reg  [7:0]  reg_id_imm;
    wire        reg_ex_valid;
    wire [2:0]  reg_ex_alu_op;
    wire [2:0]  reg_ex_stack_op;
    wire        reg_ex_is_jmp;
    wire        reg_ex_is_jz;
    wire [15:0] reg_ex_tos;
    wire [15:0] reg_ex_nos;
    wire [7:0]  reg_ex_imm;

    // Instantiate DUT 1: control_unit
    control_unit dut_ctrl (
        .clk              (clk),
        .rst              (rst),
        .id_opcode        (id_opcode),
        .id_valid         (id_valid),
        .ex_valid         (ex_valid),
        .ex_stack_op      (ex_stack_op),
        .wb_valid         (wb_valid),
        .branch_taken     (branch_taken),
        .depth_eff        (depth_eff),
        .wb_underflow_err (wb_underflow_err),
        .wb_overflow_err  (wb_overflow_err),
        .dec_alu_op       (dec_alu_op),
        .dec_stack_op     (dec_stack_op),
        .dec_uses_stack   (dec_uses_stack),
        .dec_writes_stack (dec_writes_stack),
        .dec_is_branch    (dec_is_branch),
        .dec_is_jmp       (dec_is_jmp),
        .dec_is_jz        (dec_is_jz),
        .dec_is_halt      (dec_is_halt),
        .dec_min_depth    (dec_min_depth),
        .dec_illegal_op   (dec_illegal_op),
        .pc_en            (pc_en),
        .pc_load          (pc_load),
        .ifid_en          (ifid_en),
        .ifid_flush       (ifid_flush),
        .idex_flush       (idex_flush),
        .exwb_flush       (exwb_flush),
        .stack_freeze     (stack_freeze),
        .halted           (halted),
        .error            (error),
        .fsm_state        (fsm_state)
    );

    // Instantiate DUT 2: id_ex_register
    id_ex_register #(.DATA_W(16)) dut_idex (
        .clk         (clk),
        .rst         (rst),
        .flush       (idex_flush),
        .id_valid    (id_valid),
        .id_alu_op   (dec_alu_op),
        .id_stack_op (dec_stack_op),
        .id_is_jmp   (dec_is_jmp),
        .id_is_jz    (dec_is_jz),
        .id_tos      (reg_id_tos),
        .id_nos      (reg_id_nos),
        .id_imm      (reg_id_imm),
        .ex_valid    (reg_ex_valid),
        .ex_alu_op   (reg_ex_alu_op),
        .ex_stack_op (reg_ex_stack_op),
        .ex_is_jmp   (reg_ex_is_jmp),
        .ex_is_jz    (reg_ex_is_jz),
        .ex_tos      (reg_ex_tos),
        .ex_nos      (reg_ex_nos),
        .ex_imm      (reg_ex_imm)
    );

    // 10ns clock period
    initial clk = 1'b0;
    always #5 clk = ~clk;

    integer err_count;

    // Helper: reset inputs to benign defaults
    task clear_inputs;
        begin
            id_opcode        = `OP_NOP;
            id_valid         = 1'b0;
            ex_valid         = 1'b0;
            ex_stack_op      = `STACK_NONE;
            wb_valid         = 1'b0;
            branch_taken     = 1'b0;
            depth_eff        = 5'd4;
            wb_underflow_err = 1'b0;
            wb_overflow_err  = 1'b0;
            reg_id_tos       = 16'h0000;
            reg_id_nos       = 16'h0000;
            reg_id_imm       = 8'h00;
        end
    endtask

    // Helper: advance one clock cycle and let combinational logic settle
    task tick;
        begin
            @(posedge clk);
            #1;
        end
    endtask

    // Helper: synchronous reset -> S_RESET -> S_RUN
    task do_reset_to_run;
        begin
            clear_inputs();
            rst = 1'b1;
            tick();
            if (fsm_state !== `S_RESET) begin
                $display("FAIL: expected S_RESET after rst, got %0d", fsm_state);
                err_count = err_count + 1;
            end
            rst = 1'b0;
            tick();
            if (fsm_state !== `S_RUN) begin
                $display("FAIL: expected S_RUN 1 cycle after S_RESET, got %0d", fsm_state);
                err_count = err_count + 1;
            end
        end
    endtask

    // Helper: assert condition
    task check_cond;
        input cond;
        input [255:0] msg;
        begin
            if (!cond) begin
                $display("FAIL: %0s (time=%0t, state=%0d)", msg, $time, fsm_state);
                err_count = err_count + 1;
            end
        end
    endtask

    initial begin
        $dumpfile("tb_control_fsm.vcd");
        $dumpvars(0, tb_control_fsm);

        err_count = 0;
        do_reset_to_run();

        // =====================================================================
        // TEST 1: Combinational Decoder (all 10 mandatory opcodes + illegal)
        // =====================================================================
        id_valid = 1'b1;

        id_opcode = `OP_NOP; #1;
        check_cond(dec_stack_op == `STACK_NONE && !dec_uses_stack && !dec_writes_stack && !dec_illegal_op, "DEC NOP");

        id_opcode = `OP_PUSH; #1;
        check_cond(dec_alu_op == `ALU_PASS_IMM && dec_stack_op == `STACK_PUSH && !dec_uses_stack && dec_writes_stack && dec_min_depth == 2'd0 && !dec_illegal_op, "DEC PUSH");

        id_opcode = `OP_POP; #1;
        check_cond(dec_stack_op == `STACK_POP1 && !dec_uses_stack && dec_writes_stack && dec_min_depth == 2'd1 && !dec_illegal_op, "DEC POP");

        id_opcode = `OP_ADD; #1;
        check_cond(dec_alu_op == `ALU_ADD && dec_stack_op == `STACK_REPLACE2 && dec_uses_stack && dec_writes_stack && dec_min_depth == 2'd2 && !dec_illegal_op, "DEC ADD");

        id_opcode = `OP_SUB; #1;
        check_cond(dec_alu_op == `ALU_SUB && dec_stack_op == `STACK_REPLACE2 && dec_uses_stack && dec_writes_stack && dec_min_depth == 2'd2 && !dec_illegal_op, "DEC SUB");

        id_opcode = `OP_AND; #1;
        check_cond(dec_alu_op == `ALU_AND && dec_stack_op == `STACK_REPLACE2 && dec_uses_stack && dec_writes_stack && dec_min_depth == 2'd2 && !dec_illegal_op, "DEC AND");

        id_opcode = `OP_OR; #1;
        check_cond(dec_alu_op == `ALU_OR && dec_stack_op == `STACK_REPLACE2 && dec_uses_stack && dec_writes_stack && dec_min_depth == 2'd2 && !dec_illegal_op, "DEC OR");

        id_opcode = `OP_JMP; #1;
        check_cond(dec_stack_op == `STACK_NONE && dec_is_branch && dec_is_jmp && !dec_is_jz && !dec_illegal_op, "DEC JMP");

        id_opcode = `OP_JZ; #1;
        check_cond(dec_stack_op == `STACK_POP1 && dec_uses_stack && dec_writes_stack && dec_is_branch && !dec_is_jmp && dec_is_jz && dec_min_depth == 2'd1 && !dec_illegal_op, "DEC JZ");

        id_opcode = `OP_HALT; #1;
        check_cond(dec_stack_op == `STACK_NONE && dec_is_halt && !dec_illegal_op, "DEC HALT");

        // Disabled bonus opcodes & undefined opcodes -> illegal
        id_opcode = 4'h7; #1; check_cond(dec_illegal_op == 1'b1, "DEC DUP illegal");
        id_opcode = 4'h8; #1; check_cond(dec_illegal_op == 1'b1, "DEC SWAP illegal");
        id_opcode = 4'hB; #1; check_cond(dec_illegal_op == 1'b1, "DEC 0xB illegal");
        id_opcode = 4'hE; #1; check_cond(dec_illegal_op == 1'b1, "DEC 0xE illegal");

        // Bubble (id_valid = 0) ignores opcode
        id_valid = 1'b0; id_opcode = 4'hE; #1;
        check_cond(!dec_illegal_op && dec_stack_op == `STACK_NONE, "DEC bubble inert");

        // =====================================================================
        // TEST 2: 1-Cycle Data Hazard Stall (Mealy same-cycle, Decision #1)
        // =====================================================================
        do_reset_to_run();
        // PUSH in EX, ADD in ID -> hazard!
        id_valid = 1'b1; id_opcode = `OP_ADD; depth_eff = 5'd2;
        ex_valid = 1'b1; ex_stack_op = `STACK_PUSH;
        #1;
        check_cond(!pc_en && !ifid_en && !ifid_flush && idex_flush && !exwb_flush, "STALL Mealy outputs");
        tick();
        check_cond(fsm_state == `S_STALL, "STALL state entered");
        check_cond(reg_ex_valid == 1'b0 && reg_ex_stack_op == `STACK_NONE, "ID/EX bubble on stall");

        // Next cycle: EX is now bubble -> hazard clears, returns to S_RUN
        ex_valid = 1'b0; ex_stack_op = `STACK_NONE;
        reg_id_tos = 16'h0003; reg_id_nos = 16'h0005; reg_id_imm = 8'h00;
        #1;
        check_cond(pc_en && ifid_en && !idex_flush, "STALL clears same cycle");
        tick();
        check_cond(fsm_state == `S_RUN, "STALL -> RUN");
        check_cond(reg_ex_valid == 1'b1 && reg_ex_alu_op == `ALU_ADD && reg_ex_tos == 16'h0003 && reg_ex_nos == 16'h0005, "ID/EX latched ADD");

        // Back-to-back PUSH: NO stall!
        id_valid = 1'b1; id_opcode = `OP_PUSH; depth_eff = 5'd3;
        ex_valid = 1'b1; ex_stack_op = `STACK_PUSH;
        #1;
        check_cond(pc_en && ifid_en && !idex_flush, "Back-to-back PUSH 0 stall");
        tick();
        check_cond(fsm_state == `S_RUN, "Back-to-back PUSH stays RUN");

        // =====================================================================
        // TEST 3: Branch Flush (Mealy same-cycle, Decision #1)
        // =====================================================================
        do_reset_to_run();
        id_valid = 1'b1; id_opcode = `OP_PUSH; depth_eff = 5'd2;
        branch_taken = 1'b1;
        #1;
        check_cond(pc_en && pc_load && ifid_flush && idex_flush && !exwb_flush, "FLUSH Mealy outputs");
        tick();
        check_cond(fsm_state == `S_FLUSH, "FLUSH state entered");
        check_cond(reg_ex_valid == 1'b0, "ID/EX flushed to bubble");

        // Next cycle: branch_taken drops -> back to S_RUN
        branch_taken = 1'b0; id_valid = 1'b0;
        tick();
        check_cond(fsm_state == `S_RUN, "FLUSH -> RUN");

        // =====================================================================
        // TEST 4: Priority Conflicts (error > branch > hazard > HALT)
        // =====================================================================
        // 4a. branch_taken + hazard -> branch wins!
        do_reset_to_run();
        id_valid = 1'b1; id_opcode = `OP_ADD; depth_eff = 5'd2;
        ex_valid = 1'b1; ex_stack_op = `STACK_PUSH;
        branch_taken = 1'b1;
        #1;
        check_cond(pc_en && pc_load && ifid_flush && idex_flush, "Priority: branch > hazard");
        tick();
        check_cond(fsm_state == `S_FLUSH, "Priority: branch > hazard state");

        // 4b. branch_taken + HALT -> branch wins!
        do_reset_to_run();
        id_valid = 1'b1; id_opcode = `OP_HALT;
        branch_taken = 1'b1;
        #1;
        check_cond(pc_en && pc_load && ifid_flush && idex_flush, "Priority: branch > HALT");
        tick();
        check_cond(fsm_state == `S_FLUSH, "Priority: branch > HALT state");

        // 4c. Decision #4: branch_taken + ID error (wrong path) -> branch wins, NO error!
        do_reset_to_run();
        id_valid = 1'b1; id_opcode = `OP_ADD; depth_eff = 5'd0; // would underflow!
        branch_taken = 1'b1;
        #1;
        check_cond(!error && pc_load && ifid_flush && idex_flush, "Decision #4: wrong-path error suppressed");
        tick();
        check_cond(fsm_state == `S_FLUSH && !error, "Decision #4: enters S_FLUSH not S_ERROR");

        // 4d. wb_error + branch_taken -> error wins! (WB is older than branch)
        do_reset_to_run();
        wb_underflow_err = 1'b1;
        branch_taken = 1'b1;
        #1;
        check_cond(error && stack_freeze && !pc_en, "Priority: wb_error > branch");
        tick();
        check_cond(fsm_state == `S_ERROR && error, "Priority: wb_error -> S_ERROR");

        // =====================================================================
        // TEST 5: HALT -> DRAIN -> HALTED and Decision #2 (branch in DRAIN)
        // =====================================================================
        // 5a. Normal HALT -> DRAIN -> HALTED
        do_reset_to_run();
        id_valid = 1'b1; id_opcode = `OP_HALT;
        ex_valid = 1'b1; wb_valid = 1'b1;
        tick();
        check_cond(fsm_state == `S_DRAIN && !halted, "HALT -> S_DRAIN");
        id_valid = 1'b0; ex_valid = 1'b0; wb_valid = 1'b1; // 1 cycle left in WB
        tick();
        check_cond(fsm_state == `S_DRAIN, "S_DRAIN waits for WB");
        wb_valid = 1'b0; // pipeline empty
        tick();
        check_cond(fsm_state == `S_HALTED && halted && !pc_en, "S_DRAIN -> S_HALTED");
        // Sticky until reset
        tick();
        check_cond(fsm_state == `S_HALTED && halted, "S_HALTED sticky");

        // 5b. Decision #2: branch_taken while in S_DRAIN -> S_FLUSH -> S_RUN
        do_reset_to_run();
        id_valid = 1'b1; id_opcode = `OP_HALT;
        ex_valid = 1'b1;
        tick();
        check_cond(fsm_state == `S_DRAIN, "Entered S_DRAIN");
        id_valid = 1'b0; branch_taken = 1'b1;
        #1;
        check_cond(pc_en && pc_load && ifid_flush && idex_flush, "Decision #2: DRAIN branch outputs");
        tick();
        check_cond(fsm_state == `S_FLUSH, "Decision #2: DRAIN -> S_FLUSH");
        branch_taken = 1'b0; ex_valid = 1'b0;
        tick();
        check_cond(fsm_state == `S_RUN, "Decision #2: S_FLUSH -> S_RUN");

        // =====================================================================
        // TEST 6: Error Detection (Illegal, Underflow, Overflow) & Sticky ERROR
        // =====================================================================
        // 6a. Underflow via depth_eff (ADD on depth_eff=1)
        do_reset_to_run();
        id_valid = 1'b1; id_opcode = `OP_ADD; depth_eff = 5'd1;
        #1;
        check_cond(error && stack_freeze, "Underflow detected same cycle");
        tick();
        check_cond(fsm_state == `S_ERROR && error && stack_freeze, "Underflow -> S_ERROR");
        // Sticky even after clearing inputs
        clear_inputs();
        tick();
        check_cond(fsm_state == `S_ERROR && error && stack_freeze, "S_ERROR sticky until rst");

        // 6b. Overflow via depth_eff (17th PUSH when depth_eff=16)
        do_reset_to_run();
        id_valid = 1'b1; id_opcode = `OP_PUSH; depth_eff = 5'd16;
        #1;
        check_cond(error && stack_freeze, "Overflow detected same cycle");
        tick();
        check_cond(fsm_state == `S_ERROR, "Overflow -> S_ERROR");

        // 6c. Illegal opcode (DUP = 0x7, bonus off) -> S_ERROR
        do_reset_to_run();
        id_valid = 1'b1; id_opcode = 4'h7; depth_eff = 5'd2;
        #1;
        check_cond(error && stack_freeze, "Illegal opcode detected same cycle");
        tick();
        check_cond(fsm_state == `S_ERROR, "Illegal opcode -> S_ERROR");

        // =====================================================================
        // Summary
        // =====================================================================
        if (err_count == 0)
            $display("ALL PASS");
        else
            $display("FAIL: %0d assertion(s) failed", err_count);

        $finish;
    end

endmodule
