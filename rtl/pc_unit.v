`timescale 1ns/1ps

module pc_unit (
    input  wire       clk,
    input  wire       rst,
    input  wire       pc_en,
    input  wire       pc_load,
    input  wire [7:0] branch_addr,
    output reg  [7:0] pc
);
    always @(posedge clk) begin
        if (rst)
            pc <= 8'h00;
        else if (pc_load)
            pc <= branch_addr;
        else if (pc_en)
            pc <= pc + 8'd1;
    end
endmodule
