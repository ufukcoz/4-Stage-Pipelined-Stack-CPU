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
    wire [7:0] pc;
    wire [15:0] fetched_instr;

    wire pc_en, pc_load, ifid_en, ifid_flush;
    wire [7:0] branch_addr;
    wire pc_load_eff;
    wire ifid_flush_eff;
    wire [7:0] branch_addr_eff;
    wire [15:0] id_instr;
    wire id_valid;

    wire stack_empty, stack_full, underflow_err, overflow_err;
    wire [15:0] tos, nos;
    wire [4:0] stack_depth, depth_eff;

    reg ex_valid;
    reg [2:0] ex_stack_op;
    reg [2:0] ex_alu_op;
    reg ex_is_jmp, ex_is_jz;
    reg [7:0] ex_target;
    reg [15:0] ex_tos, ex_nos, ex_imm;

    wire [3:0] id_op;
    wire [7:0] id_imm;
    wire [15:0] alu_result;
    wire branch_taken;
    wire [7:0] ex_branch_addr;

    wire control_halted, control_error;
    wire [2:0] control_state;
    reg [31:0] cycles, retired;

    assign halted = control_halted;
    assign error = control_error;
    assign stack_top = tos;
    assign depth = stack_depth;
    assign cycle_count = cycles;
    assign retired_count = retired;

    pc_unit pc_u(.clk(clk), .rst(rst), .pc_en(pc_en), .pc_load(pc_load_eff),
                 .branch_addr(branch_addr_eff), .pc(pc));

    instruction_memory #(.INIT_FILE(INIT_FILE)) imem(.addr(pc), .instr(fetched_instr));

    if_id_register ifid(.clk(clk), .rst(rst), .ifid_en(ifid_en),
                        .ifid_flush(ifid_flush_eff), .if_instr(fetched_instr),
                        .id_instr(id_instr), .id_valid(id_valid));

    assign id_op = id_instr[15:12];
    assign id_imm = id_instr[7:0];

    wb_stage wb(.clk(clk), .rst(rst), .flush(ifid_flush_eff),
                .freeze(control_error),
                .ex_alu_result(alu_result),
                .ex_stack_op(ex_stack_op),
                .ex_valid(ex_valid),
                .tos(tos), .nos(nos),
                .empty(stack_empty), .full(stack_full),
                .stack_depth(stack_depth), .depth_eff(depth_eff),
                .underflow_err(underflow_err), .overflow_err(overflow_err));

    reg ex_op_is_halt;

    control_unit cu(.clk(clk), .rst(rst), .id_valid(id_valid), .id_instr(id_instr),
                    .tos(tos), .nos(nos), .empty(stack_empty), .full(stack_full),
                    .depth_eff(depth_eff), .underflow_err(underflow_err),
                    .overflow_err(overflow_err), .ex_halt(ex_valid && ex_op_is_halt),
                    .pc_en(pc_en), .pc_load(pc_load), .branch_addr(branch_addr),
                    .ifid_en(ifid_en), .ifid_flush(ifid_flush), .state(control_state),
                    .halted(control_halted), .error(control_error), .flush());

    always @(posedge clk) begin
        if (rst) begin
            ex_valid <= 0; ex_stack_op <= `STACK_NONE;
            ex_alu_op <= `ALU_ADD; ex_is_jmp <= 0; ex_is_jz <= 0;
            ex_target <= 0; ex_tos <= 0; ex_nos <= 0; ex_imm <= 0;
            ex_op_is_halt <= 0;
        end else if (ifid_flush_eff) begin
            ex_valid <= 0; ex_stack_op <= `STACK_NONE;
            ex_alu_op <= `ALU_ADD; ex_is_jmp <= 0; ex_is_jz <= 0;
            ex_target <= 0; ex_tos <= 0; ex_nos <= 0; ex_imm <= 0;
            ex_op_is_halt <= 0;
        end else begin
            ex_valid <= id_valid;
            ex_tos <= tos; ex_nos <= nos; ex_imm <= {8'h00,id_imm};
            ex_target <= id_imm;
            ex_is_jmp <= (id_op == `OP_JMP);
            ex_is_jz <= (id_op == `OP_JZ);
            ex_op_is_halt <= (id_op == `OP_HALT);
            ex_stack_op <= `STACK_NONE; ex_alu_op <= `ALU_ADD;
            case (id_op)
                `OP_PUSH: begin ex_stack_op <= `STACK_PUSH; ex_alu_op <= `ALU_PASS_IMM; end
                `OP_POP:  ex_stack_op <= `STACK_POP1;
                `OP_ADD: begin ex_stack_op <= `STACK_REPLACE2; ex_alu_op <= `ALU_ADD; end
                `OP_SUB: begin ex_stack_op <= `STACK_REPLACE2; ex_alu_op <= `ALU_SUB; end
                `OP_AND: begin ex_stack_op <= `STACK_REPLACE2; ex_alu_op <= `ALU_AND; end
                `OP_OR: begin ex_stack_op <= `STACK_REPLACE2; ex_alu_op <= `ALU_OR; end
                default: ex_stack_op <= `STACK_NONE;
            endcase
        end
    end

    alu alu_u(.alu_op(ex_alu_op), .tos(ex_tos), .nos(ex_nos),
              .imm(ex_imm[7:0]), .result(alu_result));

    branch_unit branch_u(.valid(ex_valid), .is_jmp(ex_is_jmp), .is_jz(ex_is_jz),
                         .tos(ex_tos), .target(ex_target),
                         .branch_taken(branch_taken), .branch_addr(ex_branch_addr));

    assign pc_load_eff = pc_load || (ex_valid && branch_taken);
    assign branch_addr_eff = (ex_valid && branch_taken) ? ex_branch_addr : branch_addr;
    assign ifid_flush_eff = ifid_flush || (ex_valid && branch_taken);

    always @(posedge clk) begin
        if (rst) begin cycles <= 0; retired <= 0; end
        else begin
            cycles <= cycles + 1;
            if (ex_valid) retired <= retired + 1;
        end
    end
endmodule
