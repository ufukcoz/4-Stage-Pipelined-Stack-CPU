# 4-Stage Pipelined Stack CPU

A 16-bit, zero-register, 4-stage pipelined stack processor written in Verilog HDL. With no data memory (`LOAD`/`STORE`), the pipeline runs as **IF -> ID -> EX -> WB** around a 16x16 hardware LIFO stack.

## Team

- **Melike (Member A):** IF stage (`pc`, `instruction_rom`, `if_id_register`) and top-level integration (`top_stack_cpu`).
- **Tolga (Member B):** ID stage (`decoder`, 7-state `control_unit` FSM, `id_ex_register`) and FSM diagram.
- **Ufuk (Member C):** WB stage (`ex_wb_register`, `wb_stage`), 16x16 `hardware_stack` with write-through, unit testbench, waveform plots, and interactive web simulator.
- **Sıla (Member D):** EX stage (`alu`, `branch_unit`), system testbench (`tb_system_all.v`), and CPI/performance analysis.

## Live Demo & Diagrams

- **Pipeline Simulator (Ufuk):** <a href="https://ufukcoz.github.io/4-Stage-Pipelined-Stack-CPU/" target="_blank" rel="noopener noreferrer">ufukcoz.github.io/4-Stage-Pipelined-Stack-CPU</a>
- **Control Unit FSM Diagram (Tolga):** <a href="https://ufukcoz.github.io/4-Stage-Pipelined-Stack-CPU/member_b_fsm_diagram.html" target="_blank" rel="noopener noreferrer">ufukcoz.github.io/4-Stage-Pipelined-Stack-CPU/member_b_fsm_diagram.html</a>

## Architecture Summary

- **IF (Melike):** 8-bit PC fetching 16-bit instructions from a 256x16 ROM.
- **ID (Tolga):** Instruction decode, combinational stack read (`TOS`/`NOS`), and a 7-state control FSM (`S_RESET`, `S_RUN`, `S_STALL`, `S_FLUSH`, `S_DRAIN`, `S_HALTED`, `S_ERROR`).
- **EX (Sıla):** 16-bit ALU (`NOS op TOS`), 8-to-16-bit sign extension, and `JMP`/`JZ` branch resolution.
- **WB (Ufuk):** Bubble gating and single-cycle stack updates (`PUSH`, `POP1`, `REPLACE2`) with combinational write-through to ID.

**Pipeline highlights:** WB-to-ID write-through eliminates WB stalls, EX-to-ID hazards take a 1-cycle stall, taken branches incur a 2-cycle flush, and overflow/underflow/illegal opcodes lock the stack in sticky `S_ERROR`.

## Instruction Set (16-bit)

Format: `[15:12] opcode | [11:8] unused | [7:0] imm / addr`

| Opcode | Instruction | Description |
| :---: | :--- | :--- |
| `0x0` | `NOP` | No operation |
| `0x1` | `PUSH imm` | Sign-extend `imm` and push onto stack |
| `0x2` | `POP` | Pop `TOS` |
| `0x3`–`0x6` | `ADD`, `SUB`, `AND`, `OR` | Replace `NOS` and `TOS` with `NOS op TOS` |
| `0x9` | `JMP addr` | Unconditional jump to `addr` |
| `0xA` | `JZ addr` | Pop `TOS` and jump to `addr` if `TOS == 0` |
| `0xF` | `HALT` | Drain pipeline and halt |

## Verification & Usage

Compiled with `iverilog -Wall` (zero warnings). Both `tb/tb_stack.v` (16/16 unit tests) and `tb/tb_system_all.v` (7/7 end-to-end programs covering arithmetic, hazards, branches, overflow, and underflow) pass.

```bash
# Stack unit testbench
iverilog -Wall -o sim_stack.out rtl/hardware_stack.v tb/tb_stack.v && vvp sim_stack.out

# Full system testbench
iverilog -Wall -o sim_sys.out rtl/*.v tb/tb_system_all.v && vvp sim_sys.out

# Regenerate waveforms (requires Python 3 + matplotlib)
python scripts/plot_waveforms.py tb_system_all.vcd docs
```

## Structure

```text
rtl/      Verilog modules (IF, ID, EX, WB, stack, control unit, top)
tb/       Unit and system testbenches
prog/     Hex test programs (.hex)
scripts/  VCD-to-PNG waveform plotting script
docs/     Web simulator (index.html), FSM diagram, and waveforms
```
