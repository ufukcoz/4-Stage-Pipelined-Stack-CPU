// tb_alu.v -- Member D. Self-checking testbench for alu + branch_unit.
`include "defs.vh"
`ifndef ALU_ADD
`define ALU_ADD      3'b000
`define ALU_SUB      3'b001
`define ALU_AND      3'b010
`define ALU_OR       3'b011
`define ALU_PASS_IMM 3'b100
`endif
module tb_alu;
    initial begin $dumpfile("tb_alu.vcd"); $dumpvars(0, tb_alu); end
    reg  [2:0]  alu_op;
    reg  [15:0] tos, nos;
    reg  [7:0]  imm;
    wire [15:0] result;
    wire        zero;
    alu dut (.alu_op(alu_op), .tos(tos), .nos(nos), .imm(imm), .result(result), .zero(zero));

    reg b_valid, b_jmp, b_jz;
    reg [15:0] b_tos;
    reg [7:0]  b_target;
    wire       b_taken;
    wire [7:0] b_addr;
    branch_unit bdut (.valid(b_valid), .is_jmp(b_jmp), .is_jz(b_jz), .tos(b_tos),
                      .target(b_target), .branch_taken(b_taken), .branch_addr(b_addr));

    integer errors = 0, checks = 0;

    task t_alu(input [2:0] op, input [15:0] n, input [15:0] t, input [7:0] i,
               input [15:0] exp_r, input exp_z);
        begin
            alu_op = op; nos = n; tos = t; imm = i; #1;
            checks = checks + 1;
            if (result !== exp_r || zero !== exp_z) begin
                errors = errors + 1;
                $display("FAIL alu op=%0d nos=%h tos=%h imm=%h: got %h z=%b, exp %h z=%b",
                         op, n, t, i, result, zero, exp_r, exp_z);
            end
        end
    endtask

    task t_br(input v, input j, input z, input [15:0] t, input exp_taken);
        begin
            b_valid = v; b_jmp = j; b_jz = z; b_tos = t; b_target = 8'h2A; #1;
            checks = checks + 1;
            if (b_taken !== exp_taken || b_addr !== 8'h2A) begin
                errors = errors + 1;
                $display("FAIL branch v=%b jmp=%b jz=%b tos=%h: taken=%b exp %b", v, j, z, t, b_taken, exp_taken);
            end
        end
    endtask

    initial begin
        // ADD
        t_alu(`ALU_ADD, 16'd5, 16'd3, 0, 16'd8, 0);
        t_alu(`ALU_ADD, 16'h7FFF, 16'h0001, 0, 16'h8000, 0);   // wrap
        t_alu(`ALU_ADD, 16'hFFFF, 16'h0001, 0, 16'h0000, 1);   // -1 + 1 = 0
        t_alu(`ALU_ADD, 16'h0000, 16'h0000, 0, 16'h0000, 1);
        // SUB = NOS - TOS (PUSH 7, PUSH 3, SUB -> 4)
        t_alu(`ALU_SUB, 16'd7, 16'd3, 0, 16'd4, 0);
        t_alu(`ALU_SUB, 16'd3, 16'd7, 0, 16'hFFFC, 0);         // -4
        t_alu(`ALU_SUB, 16'd9, 16'd9, 0, 16'd0, 1);
        t_alu(`ALU_SUB, 16'h8000, 16'h0001, 0, 16'h7FFF, 0);   // wrap
        t_alu(`ALU_SUB, 16'd5, 16'd2, 0, 16'd3, 0);            // sample 5.3: 8-2... style
        // AND / OR
        t_alu(`ALU_AND, 16'hF0F0, 16'h0FF0, 0, 16'h00F0, 0);
        t_alu(`ALU_AND, 16'hAAAA, 16'h5555, 0, 16'h0000, 1);
        t_alu(`ALU_OR,  16'hF0F0, 16'h0F0F, 0, 16'hFFFF, 0);
        t_alu(`ALU_OR,  16'h0000, 16'h0000, 0, 16'h0000, 1);
        // PASS_IMM with sign extension
        t_alu(`ALU_PASS_IMM, 16'h1234, 16'h5678, 8'h05, 16'h0005, 0);
        t_alu(`ALU_PASS_IMM, 16'h1234, 16'h5678, 8'h7F, 16'h007F, 0);
        t_alu(`ALU_PASS_IMM, 16'h1234, 16'h5678, 8'h80, 16'hFF80, 0);
        t_alu(`ALU_PASS_IMM, 16'h1234, 16'h5678, 8'hFF, 16'hFFFF, 0);
        t_alu(`ALU_PASS_IMM, 16'h1234, 16'h5678, 8'h00, 16'h0000, 1);
        // undefined op -> 0
        t_alu(3'b111, 16'h1234, 16'h5678, 8'hAA, 16'h0000, 1);
        // boundary values
        t_alu(`ALU_ADD, 16'd32767, 16'd0, 0, 16'd32767, 0);
        t_alu(`ALU_ADD, 16'h8000, 16'h8000, 0, 16'h0000, 1);   // -32768 + -32768 wraps to 0

        // branch unit
        t_br(1,1,0,16'h1234,1);   // JMP always
        t_br(1,0,1,16'h0000,1);   // JZ, tos == 0
        t_br(1,0,1,16'h0001,0);   // JZ, tos != 0
        t_br(1,0,1,16'h8000,0);   // JZ, only upper bit set
        t_br(1,0,0,16'h0000,0);   // neither JMP nor JZ
        t_br(0,1,0,16'h0000,0);   // bubble never branches
        t_br(0,0,1,16'h0000,0);

        if (errors == 0) $display("ALL PASS (%0d checks)", checks);
        else             $display("FAIL: %0d of %0d checks failed", errors, checks);
        $finish;
    end
endmodule
