`include "defs.vh"

module control_unit (
    input  wire        clk,
    input  wire        rst,
    input  wire        id_valid,
    input  wire [15:0] id_instr,
    input  wire [15:0] tos,
    input  wire [15:0] nos,
    input  wire        empty,
    input  wire        full,
    input  wire [4:0]  depth_eff,
    input  wire        underflow_err,
    input  wire        overflow_err,
    input  wire        ex_halt,
    output wire        pc_en,
    output wire        pc_load,
    output wire [7:0]  branch_addr,
    output wire        ifid_en,
    output wire        ifid_flush,
    output reg  [2:0]  state,
    output reg         halted,
    output reg         error,
    output wire        flush
);
    wire [3:0] op = id_instr[15:12];
    wire [7:0] imm = id_instr[7:0];
    assign pc_en = !rst && state == `S_RUN && id_valid;
    assign pc_load = id_valid && (op == `OP_JMP || (op == `OP_JZ && tos == 16'h0000));
    assign branch_addr = imm;
    assign ifid_en = state == `S_RUN;
    assign ifid_flush = pc_load || ex_halt;
    assign flush = pc_load || ex_halt;

    always @(posedge clk) begin
        if (rst) begin state <= `S_RESET; halted <= 0; error <= 0; end
        else begin
            case (state)
                `S_RESET: state <= `S_RUN;
                `S_RUN: begin
                    if (ex_halt) begin halted <= 1; state <= `S_HALTED; end
                    else if (underflow_err || overflow_err) begin error <= 1; state <= `S_ERROR; end
                end
                `S_ERROR: if (rst) state <= `S_RESET;
                `S_HALTED: state <= `S_HALTED;
                default: state <= `S_RUN;
            endcase
        end
    end
endmodule
