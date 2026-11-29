// branch_unit.v -- Member D. Branch decision in EX: JMP always, JZ if TOS == 0.
module branch_unit #(
    parameter DATA_W = 16
) (
    input               valid,        // 0 = bubble: never branches
    input               is_jmp,
    input               is_jz,
    input  [DATA_W-1:0] tos,
    input  [7:0]        target,       // from ID/EX
    output              branch_taken,
    output [7:0]        branch_addr
);
    assign branch_taken = valid && (is_jmp || (is_jz && (tos == {DATA_W{1'b0}})));
    assign branch_addr  = target;
endmodule
