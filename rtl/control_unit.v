// -----------------------------------------------------------------------------
// control_unit.v  --  Member B (Decoder + Hazard Unit + 7-State Pipeline FSM)
//
// Responsibilities:
//   1. Combinational Instruction Decoder (Section 9.4) for 10 mandatory opcodes.
//      Undefined opcodes (including disabled bonus DUP/SWAP) flag illegal_opcode.
//   2. Data Hazard Detection: 1-cycle stall when valid ID instruction reads the
//      stack (uses_stack) while valid EX instruction modifies the stack
//      (ex_stack_op != STACK_NONE). Write-through in WB avoids a 2nd stall.
//   3. Error Detection: illegal_opcode, underflow (depth_eff < min_depth),
//      overflow (PUSH when depth_eff >= 16), plus WB stack error flags.
//      ID-stage errors are suppressed when branch_taken == 1 (Decision #4).
//   4. 7-State Hybrid Mealy/Moore FSM:
//        States: S_RESET, S_RUN, S_STALL, S_FLUSH, S_DRAIN, S_HALTED, S_ERROR
//        Priority: error > branch_taken > hazard > HALT
//        Mealy outputs assert stall/flush/error in the SAME cycle (Decision #1).
//        branch_taken overrides S_DRAIN and returns to execution (Decision #2).
//        ERROR and HALTED are sticky until synchronous rst (Decision #8).
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
`include "defs.vh"

module control_unit (
    input               clk,
    input               rst,              // synchronous, active high

    // From IF/ID register (Member D)
    input  [3:0]        id_opcode,        // id_instr[15:12]
    input               id_valid,         // 0 = bubble in ID

    // From ID/EX register (Member B)
    input               ex_valid,         // 0 = bubble in EX
    input  [2:0]        ex_stack_op,      // EX instruction's stack operation

    // From EX/WB register (Member C)
    input               wb_valid,         // 0 = bubble in WB

    // From branch_unit in EX (Member D)
    input               branch_taken,     // 1 = JMP or taken JZ in EX

    // From hardware_stack (Member C)
    input  [4:0]        depth_eff,        // effective depth (WB + EX included)
    input               wb_underflow_err, // WB-stage underflow flag
    input               wb_overflow_err,  // WB-stage overflow flag

    // Decoded control signals (to ID/EX register)
    output reg [2:0]    dec_alu_op,
    output reg [2:0]    dec_stack_op,
    output reg          dec_uses_stack,
    output reg          dec_writes_stack,
    output reg          dec_is_branch,
    output reg          dec_is_jmp,
    output reg          dec_is_jz,
    output reg          dec_is_halt,
    output reg [1:0]    dec_min_depth,
    output reg          dec_illegal_op,

    // Pipeline control outputs (to PC, IF/ID, ID/EX, EX/WB, hardware_stack)
    output reg          pc_en,
    output reg          pc_load,
    output reg          ifid_en,
    output reg          ifid_flush,
    output reg          idex_flush,
    output reg          exwb_flush,
    output reg          stack_freeze,

    // Status outputs (to top_stack_cpu & testbenches)
    output reg          halted,
    output reg          error,
    output     [2:0]    fsm_state
);

    // -------------------------------------------------------------------------
    // 1. Combinational Instruction Decoder (Section 9.4)
    // -------------------------------------------------------------------------
    always @* begin
        // Safe defaults (bubble / NOP behavior)
        dec_alu_op       = `ALU_ADD;
        dec_stack_op     = `STACK_NONE;
        dec_uses_stack   = 1'b0;
        dec_writes_stack = 1'b0;
        dec_is_branch    = 1'b0;
        dec_is_jmp       = 1'b0;
        dec_is_jz        = 1'b0;
        dec_is_halt      = 1'b0;
        dec_min_depth    = 2'd0;
        dec_illegal_op   = 1'b0;

        if (id_valid) begin
            case (id_opcode)
                `OP_NOP: begin
                    dec_stack_op = `STACK_NONE;
                end

                `OP_PUSH: begin
                    dec_alu_op       = `ALU_PASS_IMM;
                    dec_stack_op     = `STACK_PUSH;
                    dec_writes_stack = 1'b1;
                end

                `OP_POP: begin
                    dec_stack_op     = `STACK_POP1;
                    dec_writes_stack = 1'b1;
                    dec_min_depth    = 2'd1;
                end

                `OP_ADD: begin
                    dec_alu_op       = `ALU_ADD;
                    dec_stack_op     = `STACK_REPLACE2;
                    dec_uses_stack   = 1'b1;
                    dec_writes_stack = 1'b1;
                    dec_min_depth    = 2'd2;
                end

                `OP_SUB: begin
                    dec_alu_op       = `ALU_SUB;
                    dec_stack_op     = `STACK_REPLACE2;
                    dec_uses_stack   = 1'b1;
                    dec_writes_stack = 1'b1;
                    dec_min_depth    = 2'd2;
                end

                `OP_AND: begin
                    dec_alu_op       = `ALU_AND;
                    dec_stack_op     = `STACK_REPLACE2;
                    dec_uses_stack   = 1'b1;
                    dec_writes_stack = 1'b1;
                    dec_min_depth    = 2'd2;
                end

                `OP_OR: begin
                    dec_alu_op       = `ALU_OR;
                    dec_stack_op     = `STACK_REPLACE2;
                    dec_uses_stack   = 1'b1;
                    dec_writes_stack = 1'b1;
                    dec_min_depth    = 2'd2;
                end

                `OP_JMP: begin
                    dec_stack_op     = `STACK_NONE;
                    dec_is_branch    = 1'b1;
                    dec_is_jmp       = 1'b1;
                end

                `OP_JZ: begin
                    // Decision #7: JZ reads TOS in EX and pops TOS in WB,
                    // so it both uses_stack and writes_stack (stalls next reader).
                    dec_stack_op     = `STACK_POP1;
                    dec_uses_stack   = 1'b1;
                    dec_writes_stack = 1'b1;
                    dec_is_branch    = 1'b1;
                    dec_is_jz        = 1'b1;
                    dec_min_depth    = 2'd1;
                end

                `OP_HALT: begin
                    dec_stack_op     = `STACK_NONE;
                    dec_is_halt      = 1'b1;
                end

                default: begin
                    // Decision #5: Undefined opcodes & disabled DUP/SWAP -> ERROR
                    dec_stack_op     = `STACK_NONE;
                    dec_illegal_op   = 1'b1;
                end
            endcase
        end
    end

    // -------------------------------------------------------------------------
    // 2. Hazard & Error Detection Logic (Combinational)
    // -------------------------------------------------------------------------
    wire ex_writes_stack = ex_valid && (ex_stack_op != `STACK_NONE);

    // 1-cycle stall: ID reads TOS/NOS while EX will modify the stack in WB
    wire hazard = id_valid && dec_uses_stack && ex_writes_stack;

    // ID-stage error checks using depth_eff (Decision #3)
    wire id_underflow = id_valid && (depth_eff < {3'b000, dec_min_depth});
    wire id_overflow  = id_valid && (dec_stack_op == `STACK_PUSH) && (depth_eff >= 5'd16);
    wire id_illegal   = id_valid && dec_illegal_op;

    // Decision #4: Suppress ID-stage errors when branch_taken == 1 (wrong path)
    wire id_error     = !branch_taken && (id_illegal || id_underflow || id_overflow);
    wire wb_error     = wb_underflow_err || wb_overflow_err;
    wire error_event  = wb_error || id_error;

    wire halt_req     = id_valid && dec_is_halt;
    wire pipe_empty   = !ex_valid && !wb_valid;

    // -------------------------------------------------------------------------
    // 3. FSM State Register (Sequential)
    // -------------------------------------------------------------------------
    reg [2:0] state, next_state;
    assign fsm_state = state;

    always @(posedge clk) begin
        if (rst)
            state <= `S_RESET;
        else
            state <= next_state;
    end

    // -------------------------------------------------------------------------
    // 4. FSM Next-State & Mealy/Moore Output Logic (Combinational)
    //    Priority: error > branch_taken > hazard > HALT
    // -------------------------------------------------------------------------
    always @* begin
        // Safe defaults
        next_state   = state;
        pc_en        = 1'b0;
        pc_load      = 1'b0;
        ifid_en      = 1'b0;
        ifid_flush   = 1'b0;
        idex_flush   = 1'b0;
        exwb_flush   = 1'b0;
        stack_freeze = 1'b0;
        halted       = 1'b0;
        error        = 1'b0;

        case (state)
            `S_RESET: begin
                // Decision #8: 1 cycle in S_RESET keeping pipeline clean
                pc_en        = 1'b0;
                ifid_flush   = 1'b1;
                idex_flush   = 1'b1;
                exwb_flush   = 1'b1;
                next_state   = `S_RUN;
            end

            `S_RUN,
            `S_STALL,
            `S_FLUSH: begin
                // Priority 1: Error
                if (error_event) begin
                    pc_en        = 1'b0;
                    ifid_en      = 1'b0;
                    ifid_flush   = 1'b1;
                    idex_flush   = 1'b1;
                    exwb_flush   = 1'b1;
                    stack_freeze = 1'b0; // registered S_ERROR drives stack_freeze (avoids comb loop)
                    error        = 1'b1;
                    next_state   = `S_ERROR;
                end
                // Priority 2: Branch taken in EX (Mealy same-cycle flush, Decision #1)
                else if (branch_taken) begin
                    pc_en        = 1'b1;
                    pc_load      = 1'b1;
                    ifid_en      = 1'b0;
                    ifid_flush   = 1'b1; // kill wrong-path instr in IF
                    idex_flush   = 1'b1; // kill wrong-path instr in ID
                    exwb_flush   = 1'b0; // allow JZ in EX to advance to WB (pop TOS)
                    next_state   = `S_FLUSH;
                end
                // Priority 3: Data hazard (Mealy same-cycle 1-cycle stall, Decision #1)
                else if (hazard) begin
                    pc_en        = 1'b0;
                    pc_load      = 1'b0;
                    ifid_en      = 1'b0; // hold ID instruction
                    ifid_flush   = 1'b0;
                    idex_flush   = 1'b1; // insert bubble into EX
                    exwb_flush   = 1'b0; // allow EX to advance to WB
                    next_state   = `S_STALL;
                end
                // Priority 4: HALT in ID
                else if (halt_req) begin
                    pc_en        = 1'b0;
                    pc_load      = 1'b0;
                    ifid_en      = 1'b0;
                    ifid_flush   = 1'b1; // clear HALT from IF/ID
                    idex_flush   = 1'b1; // insert bubble into EX
                    exwb_flush   = 1'b0; // let EX & WB finish
                    if (pipe_empty)
                        next_state = `S_HALTED;
                    else
                        next_state = `S_DRAIN;
                end
                // Normal execution
                else begin
                    pc_en        = 1'b1;
                    pc_load      = 1'b0;
                    ifid_en      = 1'b1;
                    ifid_flush   = 1'b0;
                    idex_flush   = 1'b0;
                    exwb_flush   = 1'b0;
                    next_state   = `S_RUN;
                end
            end

            `S_DRAIN: begin
                // Priority 1: Error while draining (e.g., WB error)
                if (wb_error) begin
                    pc_en        = 1'b0;
                    ifid_flush   = 1'b1;
                    idex_flush   = 1'b1;
                    exwb_flush   = 1'b1;
                    stack_freeze = 1'b0; // registered S_ERROR drives stack_freeze (avoids comb loop)
                    error        = 1'b1;
                    next_state   = `S_ERROR;
                end
                // Priority 2: Decision #2 -- older branch in EX taken during DRAIN!
                else if (branch_taken) begin
                    pc_en        = 1'b1;
                    pc_load      = 1'b1;
                    ifid_flush   = 1'b1;
                    idex_flush   = 1'b1;
                    exwb_flush   = 1'b0; // let JZ pop in WB
                    next_state   = `S_FLUSH;
                end
                // Pipeline drained -> HALTED
                else if (pipe_empty) begin
                    pc_en        = 1'b0;
                    ifid_flush   = 1'b1;
                    idex_flush   = 1'b1;
                    exwb_flush   = 1'b0;
                    next_state   = `S_HALTED;
                end
                // Keep draining
                else begin
                    pc_en        = 1'b0;
                    ifid_flush   = 1'b1;
                    idex_flush   = 1'b1;
                    exwb_flush   = 1'b0;
                    next_state   = `S_DRAIN;
                end
            end

            `S_HALTED: begin
                // Sticky until synchronous reset
                pc_en        = 1'b0;
                ifid_en      = 1'b0;
                ifid_flush   = 1'b0;
                idex_flush   = 1'b0;
                exwb_flush   = 1'b0;
                halted       = 1'b1;
                next_state   = `S_HALTED;
            end

            `S_ERROR: begin
                // Decision #8: Sticky until synchronous reset; freeze PC & stack
                pc_en        = 1'b0;
                ifid_en      = 1'b0;
                ifid_flush   = 1'b1;
                idex_flush   = 1'b1;
                exwb_flush   = 1'b1;
                stack_freeze = 1'b1;
                error        = 1'b1;
                next_state   = `S_ERROR;
            end

            default: begin
                next_state   = `S_RESET;
            end
        endcase
    end

endmodule
