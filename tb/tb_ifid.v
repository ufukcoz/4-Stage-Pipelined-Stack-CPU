// tb_ifid.v -- Member D. Self-checking testbench for if_id_register.
// Inputs change 1 time unit after the rising edge, checks after the edge.
module tb_ifid;
    initial begin $dumpfile("tb_ifid.vcd"); $dumpvars(0, tb_ifid); end
    reg clk; initial clk = 1'b0; always #5 clk = ~clk;

    reg         rst, en, flush;
    reg  [15:0] if_instr;
    wire [15:0] id_instr;
    wire        id_valid;

    if_id_register dut (.clk(clk), .rst(rst), .ifid_en(en), .ifid_flush(flush),
                        .if_instr(if_instr), .id_instr(id_instr), .id_valid(id_valid));

    integer errors = 0, checks = 0;

    task chk(input [8*16-1:0] what, input [15:0] got, input [15:0] exp);
        begin
            checks = checks + 1;
            if (got !== exp) begin
                errors = errors + 1;
                $display("FAIL %0s: got %h, expected %h (time %0t)", what, got, exp, $time);
            end
        end
    endtask

    task step(input r, input e, input f, input [15:0] i);
        begin
            rst = r; en = e; flush = f; if_instr = i;
            @(posedge clk); #1;
        end
    endtask

    initial begin
        rst = 1; en = 0; flush = 0; if_instr = 16'h0000;
        @(posedge clk); #1;
        chk("reset instr", id_instr, 16'h0000);
        chk("reset valid", id_valid, 16'h0000);

        step(0,1,0,16'h1005);                       // load PUSH 5
        chk("load instr", id_instr, 16'h1005);
        chk("load valid", id_valid, 16'h0001);

        step(0,0,0,16'h1003);                       // stall: hold
        chk("hold instr", id_instr, 16'h1005);
        chk("hold valid", id_valid, 16'h0001);

        step(0,1,0,16'h3000);                       // load ADD
        chk("load2 instr", id_instr, 16'h3000);

        step(0,1,1,16'h4000);                       // flush with en=1 -> bubble
        chk("flush instr", id_instr, 16'h0000);
        chk("flush valid", id_valid, 16'h0000);

        step(0,1,0,16'h4000);                       // load again after flush
        chk("reload instr", id_instr, 16'h4000);
        chk("reload valid", id_valid, 16'h0001);

        step(0,0,1,16'h5000);                       // flush beats stall
        chk("flush>stall i", id_instr, 16'h0000);
        chk("flush>stall v", id_valid, 16'h0000);

        step(0,1,0,16'h6000);
        step(1,1,0,16'h7000);                       // reset beats load
        chk("rst>load instr", id_instr, 16'h0000);
        chk("rst>load valid", id_valid, 16'h0000);

        if (errors == 0) $display("ALL PASS (%0d checks)", checks);
        else             $display("FAIL: %0d of %0d checks failed", errors, checks);
        $finish;
    end
endmodule
