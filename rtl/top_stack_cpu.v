// -----------------------------------------------------------------------------
// top_stack_cpu.v  --  4-Stage Pipelined Stack CPU Top-Level Integration
//
// Connects all four members' real RTL modules (no stubs):
//   - IF  (Member A): pc_unit, instruction_memory
//   - IF/ID (Member D): if_id_register
//   - ID  (Member B): control_unit, id_ex_register
//   - EX  (Member D): alu, branch_unit
//   - WB  (Member C): ex_wb_register, hardware_stack
// -----------------------------------------------------------------------------
`timescale 1ns/1ps
`include "defs.vh"

module top_stack_cpu #(
    parameter INIT_FILE = "prog/sample_5_3.hex"
) (
    input  wire        clk,
    input  wire        rst,
    output wire        halted,
    output wire        error,
    output wire [15:0] stack_top,
    output wire [4:0]  depth,
    output wire [31:0] cycle_count,
    output wire [31:0] retired_count
);
    // IF stage signals
    wire [7:0]  pc;
    wire [15:0] fetched_instr;

    // IF/ID signals
    wire [15:0] id_instr;
    wire        id_valid;

    // Control unit outputs
    wire [2:0]  dec_alu_op;
    wire [2:0]  dec_stack_op;
    wire        dec_is_jmp;
    wire        dec_is_jz;
    wire        pc_en;
    wire        pc_load;
    wire        ifid_en;
    wire        ifid_flush;
    wire        idex_flush;
    wire        exwb_flush;
    wire        stack_freeze;
    wire [2:0]  fsm_state;

    // ID/EX signals
    wire        ex_valid;
    wire [2:0]  ex_alu_op;
    wire [2:0]  ex_stack_op;
    wire        ex_is_jmp;
    wire        ex_is_jz;
    wire [15:0] ex_tos;
    wire [15:0] ex_nos;
    wire [7:0]  ex_imm;

    // EX stage outputs
    wire [15:0] alu_result;
    wire        branch_taken;
    wire [7:0]  branch_addr;

    // EX/WB signals
    wire [15:0] wb_alu_result;
    wire [2:0]  wb_stack_op;
    wire        wb_valid;

    // Hardware stack outputs
    wire [15:0] tos;
    wire [15:0] nos;
    wire [4:0]  stack_depth_eff;   // depth after current WB op (from hardware_stack)
    wire        wb_underflow_err;
    wire        wb_overflow_err;

    // Combine WB-adjusted depth_eff with pending EX-stage stack op (Decision #3)
    wire ex_inc = ex_valid && (ex_stack_op == `STACK_PUSH);
    wire ex_dec = ex_valid && ((ex_stack_op == `STACK_POP1) ||
                               (ex_stack_op == `STACK_REPLACE2));
    wire [4:0] depth_eff_total =
        ex_inc                                ? (stack_depth_eff + 5'd1) :
        (ex_dec && (stack_depth_eff != 5'd0)) ? (stack_depth_eff - 5'd1) :
                                                stack_depth_eff;

    // -------------------------------------------------------------------------
    // IF Stage (Member A)
    // -------------------------------------------------------------------------
    pc_unit u_pc (
        .clk         (clk),
        .rst         (rst),
        .pc_en       (pc_en),
        .pc_load     (pc_load),
        .branch_addr (branch_addr),
        .pc          (pc)
    );

    instruction_memory #(.INIT_FILE(INIT_FILE)) u_imem (
        .addr  (pc),
        .instr (fetched_instr)
    );

    // -------------------------------------------------------------------------
    // IF/ID Register (Member D)
    // -------------------------------------------------------------------------
    if_id_register u_if_id (
        .clk        (clk),
        .rst        (rst),
        .ifid_en    (ifid_en),
        .ifid_flush (ifid_flush),
        .if_instr   (fetched_instr),
        .id_instr   (id_instr),
        .id_valid   (id_valid)
    );

    // -------------------------------------------------------------------------
    // ID Stage: Control Unit & ID/EX Register (Member B)
    // -------------------------------------------------------------------------
    control_unit u_ctrl (
        .clk              (clk),
        .rst              (rst),
        .id_opcode        (id_instr[15:12]),
        .id_valid         (id_valid),
        .ex_valid         (ex_valid),
        .ex_stack_op      (ex_stack_op),
        .wb_valid         (wb_valid),
        .branch_taken     (branch_taken),
        .depth_eff        (depth_eff_total),
        .wb_underflow_err (wb_underflow_err),
        .wb_overflow_err  (wb_overflow_err),
        .dec_alu_op       (dec_alu_op),
        .dec_stack_op     (dec_stack_op),
        .dec_uses_stack   (),
        .dec_writes_stack (),
        .dec_is_branch    (),
        .dec_is_jmp       (dec_is_jmp),
        .dec_is_jz        (dec_is_jz),
        .dec_is_halt      (),
        .dec_min_depth    (),
        .dec_illegal_op   (),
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

    id_ex_register #(.DATA_W(16)) u_id_ex (
        .clk         (clk),
        .rst         (rst),
        .flush       (idex_flush),
        .id_valid    (id_valid),
        .id_alu_op   (dec_alu_op),
        .id_stack_op (dec_stack_op),
        .id_is_jmp   (dec_is_jmp),
        .id_is_jz    (dec_is_jz),
        .id_tos      (tos),
        .id_nos      (nos),
        .id_imm      (id_instr[7:0]),
        .ex_valid    (ex_valid),
        .ex_alu_op   (ex_alu_op),
        .ex_stack_op (ex_stack_op),
        .ex_is_jmp   (ex_is_jmp),
        .ex_is_jz    (ex_is_jz),
        .ex_tos      (ex_tos),
        .ex_nos      (ex_nos),
        .ex_imm      (ex_imm)
    );

    // -------------------------------------------------------------------------
    // EX Stage: ALU & Branch Unit (Member D)
    // -------------------------------------------------------------------------
    alu #(.DATA_W(16)) u_alu (
        .alu_op (ex_alu_op),
        .tos    (ex_tos),
        .nos    (ex_nos),
        .imm    (ex_imm),
        .result (alu_result),
        .zero   ()
    );

    branch_unit #(.DATA_W(16)) u_branch (
        .valid        (ex_valid),
        .is_jmp       (ex_is_jmp),
        .is_jz        (ex_is_jz),
        .tos          (ex_tos),
        .target       (ex_imm),
        .branch_taken (branch_taken),
        .branch_addr  (branch_addr)
    );

    // -------------------------------------------------------------------------
    // WB Stage: EX/WB Register & Hardware Stack (Member C)
    // -------------------------------------------------------------------------
    ex_wb_register u_ex_wb (
        .clk            (clk),
        .rst            (rst),
        .flush          (exwb_flush),
        .en             (1'b1),
        .alu_result_in  (alu_result),
        .stack_op_in    (ex_stack_op),
        .valid_in       (ex_valid),
        .alu_result_out (wb_alu_result),
        .stack_op_out   (wb_stack_op),
        .valid_out      (wb_valid)
    );

    hardware_stack u_stack (
        .clk           (clk),
        .rst           (rst),
        .freeze        (stack_freeze),
        .valid         (wb_valid),
        .stack_op      (wb_stack_op),
        .data_in       (wb_alu_result),
        .tos           (tos),
        .nos           (nos),
        .depth         (depth),
        .depth_eff     (stack_depth_eff),
        .empty         (),
        .full          (),
        .underflow_err (wb_underflow_err),
        .overflow_err  (wb_overflow_err)
    );

    // -------------------------------------------------------------------------
    // Top-level status & CPI counters
    // -------------------------------------------------------------------------
    assign stack_top = tos;

    reg [31:0] cycles, retired;
    assign cycle_count   = cycles;
    assign retired_count = retired;

    always @(posedge clk) begin
        if (rst) begin
            cycles  <= 32'd0;
            retired <= 32'd0;
        end else if (!halted && !error) begin
            cycles <= cycles + 32'd1;
            if (wb_valid && !stack_freeze)
                retired <= retired + 32'd1;
        end
    end

endmodule
