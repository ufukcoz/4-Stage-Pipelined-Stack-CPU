# 4-Stage Pipelined Stack CPU

A zero-register, 16-bit, 4-stage pipelined stack processor implemented in Verilog HDL. Because the ISA has no data memory (`LOAD`/`STORE`), the pipeline omits the traditional `MEM` stage and runs as **IF → ID → EX → WB**, using a 16×16 hardware LIFO stack as the sole data store.

## Live Demo & Interactive Diagrams

- **Interactive Pipeline Simulator:** [ufukcoz.github.io/4-Stage-Pipelined-Stack-CPU](https://ufukcoz.github.io/4-Stage-Pipelined-Stack-CPU/)
- **Control Unit FSM Diagram:** [docs/member_b_fsm_diagram.html](https://github.com/ufukcoz/4-Stage-Pipelined-Stack-CPU/blob/main/docs/member_b_fsm_diagram.html)

The browser simulator mirrors the RTL cycle-by-cycle, supports stepping through all 7 system test programs, and includes a built-in assembler for custom programs.

## Architecture Overview

| Stage | Module(s) | Function |
| :--- | :--- | :--- |
| **IF** | `pc`, `instruction_rom`, `if_id_register` | 8-bit PC addressing a 256×16 instruction ROM (`0x00`–`0xFF`); selects `PC + 1` or branch target. |
| **ID** | `decoder`, `control_unit`, `id_ex_register` | Decodes `[15:12]` opcode and `[7:0]` immediate, reads `TOS`/`NOS` combinationally from the stack, and evaluates hazards and early overflow/underflow via a 7-state FSM. |
| **EX** | `alu`, `branch_unit`, `ex_wb_register` | Executes 16-bit arithmetic/logic (`NOS op TOS`), sign-extends 8-bit immediates, and resolves `JMP` / `JZ` branches. |
| **WB** | `wb_stage`, `hardware_stack` | Gates invalid bubbles (`valid == 0 → NONE`) and commits `PUSH`, `POP1`, or `REPLACE2` updates to the 16×16 stack on `posedge clk`. |

### Control Unit FSM States

`S_RESET` · `S_RUN` · `S_STALL` · `S_FLUSH` · `S_DRAIN` · `S_HALTED` · `S_ERROR`

- **Hazard handling:** Combinational write-through in `hardware_stack.v` forwards post-write `TOS`, `NOS`, and `depth_eff` from WB to ID in the same cycle, eliminating WB-to-ID stall cycles. Only an EX-stage stack write followed by an ID-stage stack read inserts a 1-cycle stall (`S_STALL`).
- **Branch resolution:** Taken `JMP` and `JZ` instructions in EX flush `IF/ID` and `ID/EX` (`S_FLUSH`, 2-cycle penalty).
- **Clean shutdown:** `HALT` transitions through `S_DRAIN` until in-flight instructions in EX and WB finish, then asserts `halted` in `S_HALTED`.
- **Error protection:** Stack overflow, stack underflow, and illegal opcodes assert `error` and latch into sticky `S_ERROR`. The registered `S_ERROR` state drives `stack_freeze`, locking SP and stack contents until synchronous reset without creating a combinational loop.

## Instruction Set Architecture (16-bit)

Encoding format: `[15:12] opcode | [11:8] unused (0) | [7:0] imm / addr`

| Opcode | Mnemonic | WB `stack_op` | Behavior |
| :---: | :--- | :---: | :--- |
| `0x0` | `NOP` | `NONE` | No operation |
| `0x1` | `PUSH imm` | `PUSH` | Sign-extend 8-bit `imm` to 16 bits and push onto stack (`SP + 1`) |
| `0x2` | `POP` | `POP1` | Discard `TOS` (`SP - 1`) |
| `0x3` | `ADD` | `REPLACE2` | Replace `NOS` and `TOS` with `NOS + TOS` (`SP - 1`) |
| `0x4` | `SUB` | `REPLACE2` | Replace `NOS` and `TOS` with `NOS - TOS` (`SP - 1`) |
| `0x5` | `AND` | `REPLACE2` | Replace `NOS` and `TOS` with `NOS & TOS` (`SP - 1`) |
| `0x6` | `OR` | `REPLACE2` | Replace `NOS` and `TOS` with `NOS \| TOS` (`SP - 1`) |
| `0x9` | `JMP addr` | `NONE` | Unconditional jump to `addr[7:0]` |
| `0xA` | `JZ addr` | `POP1` | Pop `TOS`; jump to `addr[7:0]` if `TOS == 0` |
| `0xF` | `HALT` | `NONE` | Drain pipeline and enter `S_HALTED` |

All unassigned opcodes are treated as illegal instructions and transition the CPU to `S_ERROR`.

## Hardware Stack & Write-Through Rules

`hardware_stack.v` stores 16 entries (`mem[0:15]`, 16-bit wide) indexed by a 5-bit pointer `SP` (`0` = empty, `16` = full).

| Active WB `stack_op` | Code | Memory Write | `SP` Update | Combinational `tos` | Combinational `nos` | `depth_eff` |
| :--- | :---: | :--- | :---: | :--- | :--- | :---: |
| `NONE` / bubble / freeze | `000` | None | `SP` | `mem[SP-1]` | `mem[SP-2]` | `SP` |
| `PUSH` | `001` | `mem[SP] <= data_in` | `SP + 1` | `data_in` | `mem[SP-1]` | `SP + 1` |
| `POP1` | `010` | None | `SP - 1` | `mem[SP-2]` | `mem[SP-3]` | `SP - 1` |
| `REPLACE2` | `011` | `mem[SP-2] <= data_in` | `SP - 1` | `data_in` | `mem[SP-3]` | `SP - 1` |

`top_stack_cpu` adds the in-flight EX-stage stack delta to `depth_eff` to compute `depth_eff_total`, enabling early overflow/underflow checks in ID.

## Verification Results

All RTL modules and testbenches compile cleanly with `iverilog -Wall` (Icarus Verilog 12.0, zero warnings).

- **Hardware Stack Unit Testbench (`tb/tb_stack.v`):** 16/16 verification scenarios PASS (reset, empty/full flags, single/multi push, `TOS`/`NOS` ordering, `POP1`, `REPLACE2`, combinational write-through, `depth_eff`, overflow/underflow guards, 0/16 boundaries, `ERROR` freeze, and bubble isolation).
- **System-Level Verification (`tb/tb_system_all.v`):** 7/7 test programs PASS.

| Program | Scenario Tested | Verified Final State | Status |
| :--- | :--- | :--- | :---: |
| `prog/sample_5_3.hex` | `PUSH 5, PUSH 3, ADD, PUSH 2, SUB, HALT` | `halted=1, top=6, depth=1` | PASS |
| `prog/push4.hex` | 4 consecutive `PUSH` instructions (0 stalls) | `halted=1, top=4, depth=4` | PASS |
| `prog/push_add.hex` | 1-cycle EX hazard stall + WB write-through | `halted=1, top=8, depth=1` | PASS |
| `prog/jz_taken.hex` | Taken `JZ` branch + 2-cycle pipeline flush | `halted=1, top=1, depth=1` | PASS |
| `prog/jz_not_taken.hex` | Not-taken `JZ` + `POP1` commit in WB | `halted=1, top=7, depth=1` | PASS |
| `prog/empty_add.hex` | `ADD` on empty stack (early underflow + freeze) | `error=1, freeze=1, depth=0` | PASS |
| `prog/full_push.hex` | 17× `PUSH` (early overflow via `depth_eff_total`) | `error=1, freeze=1, depth=15` | PASS |

## Simulation Waveforms

Generated from `tb_system_all.vcd` using `scripts/plot_waveforms.py`:

### 1. Write-Through & 1-Cycle Stall (`prog/push_add.hex`)
![Write-Through and 1-Cycle Stall](docs/wave_write_through.png)

### 2. Single-Cycle `REPLACE2` & Sample Program (`prog/sample_5_3.hex`)
![REPLACE2 Operation](docs/wave_replace2.png)

### 3. Stack Overflow & ERROR Freeze (`prog/full_push.hex`)
![Stack Overflow and Freeze](docs/wave_overflow.png)

### 4. Stack Underflow & ERROR Freeze (`prog/empty_add.hex`)
![Stack Underflow and Freeze](docs/wave_underflow.png)

## Running Locally

### Simulate with Icarus Verilog

```bash
# Unit test for hardware stack
iverilog -Wall -o sim_stack.out rtl/hardware_stack.v tb/tb_stack.v
vvp sim_stack.out

# Full system testbench (generates tb_system_all.vcd)
iverilog -Wall -o sim_sys.out rtl/*.v tb/tb_system_all.v
vvp sim_sys.out
```

### Regenerate Waveform Figures

Requires Python 3 and `matplotlib`:

```bash
python scripts/plot_waveforms.py tb_system_all.vcd docs
```

## Repository Layout

```text
.
├── rtl/                        # Verilog RTL modules (IF, ID, EX, WB, stack, control unit, top)
├── tb/                         # Unit and system-level testbenches
├── prog/                       # Hex test programs (.hex)
├── scripts/
│   └── plot_waveforms.py       # VCD-to-PNG waveform generator
└── docs/
    ├── index.html              # Interactive 4-stage pipeline simulator (GitHub Pages)
    ├── member_b_fsm_diagram.html
    ├── wave_write_through.png
    ├── wave_replace2.png
    ├── wave_overflow.png
    └── wave_underflow.png
```
