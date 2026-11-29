// -----------------------------------------------------------------------------
// if_id_register.v  --  Member D
//
// IF/ID pipeline register. Carries the fetched 16-bit instruction to ID.
//
//   * rst or ifid_flush  -> load a bubble: instr = NOP (0x0000), valid = 0
//   * ifid_en = 0        -> hold (stall): the register keeps its value
//   * otherwise          -> load if_instr, valid = 1
//   * Priority: rst / ifid_flush  >  ifid_en (a flush also beats a stall)
//   * A bubble (valid = 0) can never modify the stack (design decision #6).
// -----------------------------------------------------------------------------
module if_id_register #(
    parameter INSTR_W = 16
) (
    input                     clk,
    input                     rst,          // synchronous, active high
    input                     ifid_en,      // 1 = load, 0 = hold (stall)
    input                     ifid_flush,   // 1 = load a bubble

    input      [INSTR_W-1:0]  if_instr,     // from instruction_memory

    output reg [INSTR_W-1:0]  id_instr,
    output reg                id_valid
);

    always @(posedge clk) begin
        if (rst || ifid_flush) begin
            id_instr <= {INSTR_W{1'b0}};    // NOP
            id_valid <= 1'b0;
        end else if (ifid_en) begin
            id_instr <= if_instr;
            id_valid <= 1'b1;
        end
        // else: hold
    end

endmodule
