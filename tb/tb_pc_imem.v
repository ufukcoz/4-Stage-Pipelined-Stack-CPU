`timescale 1ns/1ps
module tb_pc_imem;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst=0, pc_en=0, pc_load=0;
    reg [7:0] branch_addr=0;
    wire [7:0] pc;
    wire [15:0] instr;

    pc_unit dut_pc(clk,rst,pc_en,pc_load,branch_addr,pc);
    instruction_memory #(.INIT_FILE("prog/sample_5_3.hex")) dut_imem(pc,instr);

    task check(input cond, input [8*64-1:0] why);
        begin
            if (!cond) begin
                $display("FAIL: %0s", why);
                $finish;
            end
        end
    endtask

    initial begin
        $dumpfile("tb/tb_pc_imem.vcd");
        $dumpvars(0,tb_pc_imem);
        rst=1; pc_en=1; pc_load=0; @(posedge clk); #1;
        check(pc==0,"reset");
        rst=0; pc_en=1; @(posedge clk); #1;
        check(pc==1 && instr==16'h1003,"increment and ROM word");
        pc_en=0; repeat(2) begin @(posedge clk); #1; check(pc==1,"pc stall"); end
        branch_addr=8'h7F; pc_load=1; pc_en=1; @(posedge clk); #1;
        check(pc==8'h7F,"branch load");
        pc_load=0; pc_en=1; @(posedge clk); #1;
        check(pc==8'h80,"increment after branch");
        pc_load=1; pc_en=1; branch_addr=8'h20; @(posedge clk); #1;
        pc_load=1; pc_en=0; branch_addr=8'h21; @(posedge clk); #1;
        check(pc==8'h21,"stall still load");
        rst=1; pc_load=0; pc_en=0; @(posedge clk); #1;
        check(pc==0,"reset again");
        rst=0;
        branch_addr=8'hff; pc_load=1; pc_en=0; @(posedge clk); #1;
        check(pc==8'hff,"blank ROM address loaded");
        pc_load=0;
        check(instr==16'h0000,"blank ROM location is NOP");
        rst=0;
        $display("ALL PASS");
        $finish;
    end
endmodule
