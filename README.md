# 4-Stage Pipelined Stack CPU

A 16-bit, zero-register, 4-stage pipelined stack processor implemented in Verilog HDL. Because the ISA has no data memory (`LOAD`/`STORE`), the pipeline omits the `MEM` stage and runs as **IF -> ID -> EX -> WB**, using a 16x16 hardware LIFO stack as the sole data store.

## Team & Contributions

| Member | Role | Owned Modules & Deliverables |
| :--- | :--- | :--- |
| **Melike** (Member A) | IF Stage & Top-Level Integration | `pc`, `instruction_rom`, `if_id_register`, `top_stack_cpu` integration |
| **Tolga** (Member B) | ID Stage & Control Unit | `decoder`, 7-state `control_unit` FSM, `id_ex_register`, interactive FSM diagram (`docs/member_b_fsm_diagram.html`) |
| **Ufuk** (Member C) | WB Stage & Hardware Stack | `ex_wb_register`, `wb_stage`, 16x16 `hardware_stack` with write-through, `tb/tb_stack.v`, `scripts/plot_waveforms.py`, interactive web simulator (`docs/index.html`) |
| **Sıla** (Member D) | EX Stage & System Verification | `alu`, `branch_unit`, end-to-end testbench (`tb/tb_system_all.v`), CPI and performance analysis |

## Interactive Tools & Diagrams

- **Pipeline Simulator (Ufuk):** <a href="https://ufukcoz.github.io/4-Stage-Pipelined-Stack-CPU/" target="_blank" rel="noopener noreferrer">ufukcoz.github.io/4-Stage-Pipelined-Stack-CPU</a>
- **Control Unit FSM Diagram (Tolga):** <a href="https://ufukcoz.github.io/4-Stage-Pipelined-Stack-CPU/member_b_fsm_diagram.html" target="_blank" rel="noopener noreferrer">ufukcoz.github.io/4-Stage-Pipelined-Stack-CPU/member_b_fsm_diagram.html</a>

The browser simulator steps through the RTL cycle by cycle, includes all 7 verification programs, and supports assembling custom instructions.

## Architecture Overview

| Stage | Owner | Primary Modules | Responsibilities |
| :--- | :--- | :--- | :--- |
| **IF** | Melike | `pc`, `instruction_rom`, `if_id_register` | Maintains an 8-bit PC indexing a 256x16 instruction ROM (`0x00`–`0xFF`); selects `PC + 1` or the EX branch target. |
| **ID** | Tolga | `decoder`, `control_unit`, `id_ex_register` | Decodes `[15:12]` opcode and `[7:0]` immediate/address, reads `TOS`/`NOS` combinationally from the stack, and evaluates hazards, faults, and halt requests via a 7-state FSM. |
| **EX** | Sıla | `alu`, `branch_unit` | Sign-extends 8-bit immediates to 16 bits, executes ALU operations (`NOS op TOS`), and resolves `JMP` / `JZ` branches. |
| **WB** | Ufuk | `ex_wb_register`, `wb_stage`, `hardware_stack` | Gates invalid bubbles (`valid == 0 -> NONE`) and commits `PUSH`, `POP1`, or `REPLACE2` updates to the 16x16 stack on `posedge clk`. |

### Pipeline Registers & Top-Level Integration (Melike, Tolga, Ufuk)

- **`IF/ID` (Melike):** Latches the 16-bit fetched instruction and `valid` flag. Controlled by `ifid_en` (stall hold) and `ifid_flush` (bubble injection).
- **`ID/EX` (Tolga):** Latches `valid`, `alu_op[2:0]`, `stack_op[2:0]`, `is_jmp`, `is_jz`, `tos[15:0]`, `nos[15:0]`, and `imm[7:0]`. Cleared to a bubble on `idex_flush` or synchronous reset.
- **`EX/WB` (Ufuk):** Latches `valid`, `alu_result[15:0]`, and `stack_op[2:0]`. Cleared to a bubble on `exwb_flush` or synchronous reset.
- **`top_stack_cpu` (Melike):** Connects all four pipeline stages, computes `depth_eff_total` by combining WB `depth_eff` with the EX-stage delta, and routes control, branch, and write-through feedback buses.

## Instruction Set Architecture (16-bit)

All instructions use a fixed 16-bit word format:

```text
 opcode (4 bits) | [11:8] unused (4'b0000) | [7:0] imm / addr (8 bits)
```

Binary ALU operations follow Forth operand ordering (`NOS op TOS`), where `TOS = mem[SP-1]` and `NOS = mem[SP-2]`.

| Opcode | Mnemonic | ALU Op | WB `stack_op` | Min Depth | Behavior |
| :---: | :--- | :--- | :---: | :---: | :--- |
| `0x0` | `NOP` | — | `NONE` | 0 | No operation |
| `0x1` | `PUSH imm` | `PASS_IMM` | `PUSH` | 0 | Sign-extend `imm[7:0]` to 16 bits and push onto stack (`SP + 1`) |
| `0x2` | `POP` | — | `POP1` | 1 | Discard `TOS` (`SP - 1`) |
| `0x3` | `ADD` | `ADD` | `REPLACE2` | 2 | Replace `NOS`, `TOS` with `NOS + TOS` (`SP - 1`) |
| `0x4` | `SUB` | `SUB` | `REPLACE2` | 2 | Replace `NOS`, `TOS` with `NOS - TOS` (`SP - 1`) |
| `0x5` | `AND` | `AND` | `REPLACE2` | 2 | Replace `NOS`, `TOS` with `NOS & TOS` (`SP - 1`) |
| `0x6` | `OR` | `OR` | `REPLACE2` | 2 | Replace `NOS`, `TOS` with `NOS \| TOS` (`SP - 1`) |
| `0x9` | `JMP addr` | — | `NONE` | 0 | Unconditional branch to `addr[7:0]` |
| `0xA` | `JZ addr` | — | `POP1` | 1 | Pop `TOS`; branch to `addr[7:0]` if `TOS == 0` |
| `0xF` | `HALT` | — | `NONE` | 0 | Drain in-flight instructions and enter `S_HALTED` |

All unassigned opcodes (`0x7`, `0x8`, `0xB`–`0xE`) are flagged as illegal in ID and transition the CPU to `S_ERROR`.

## Control Unit, Hazards & Exception Handling (Tolga)

The control unit implements a 7-state FSM: `S_RESET`, `S_RUN`, `S_STALL`, `S_FLUSH`, `S_DRAIN`, `S_HALTED`, and `S_ERROR`.

### Data Hazards & 1-Cycle Stall Policy
- **WB-to-ID dependency (0 stalls):** Combinational write-through in `hardware_stack.v` forwards the post-write `TOS`, `NOS`, and `depth_eff` to ID within the same clock cycle.
- **EX-to-ID dependency (1-cycle stall):** If a valid instruction in EX modifies the stack (`stack_op != NONE`) and the instruction in ID reads the stack (`ADD`, `SUB`, `AND`, `OR`, `JZ`), the FSM enters `S_STALL` for one cycle, freezing `PC` and `IF/ID` while injecting a bubble into `ID/EX`. On the following cycle, the writer moves to WB and supplies the updated operands via write-through.

### Control Hazards (Branches — Sıla & Tolga)
Branches are resolved in EX by `branch_unit` (`branch_taken = valid && (is_jmp || (is_jz && tos == 0))`). When taken:
- `pc_load` updates `PC` to `branch_addr[7:0]`.
- `ifid_flush` and `idex_flush` discard the two speculatively fetched instructions (`S_FLUSH`, 2-cycle penalty).
- ID-stage error checks are masked during a taken branch so wrong-path instructions cannot trigger spurious faults.

### Halt Drain Sequence
When `HALT` is decoded in ID, the FSM flushes `IF/ID` and `ID/EX`. If instructions are still active in EX or WB, it holds in `S_DRAIN` until `pipe_empty` (`!idex_valid && !exwb_valid`) becomes high, then enters sticky `S_HALTED` and asserts `halted`.

### Early Depth Tracking & Sticky `S_ERROR` Freeze
- **Two-layer effective depth:** `hardware_stack.v` computes `depth_eff` (`SP` adjusted for an active WB operation). `top_stack_cpu` folds in the EX-stage delta (`+1` for `PUSH`, `-1` for `POP1`/`REPLACE2`) to produce `depth_eff_total`.
- **Early ID fault checks:** ID checks `depth_eff_total < min_depth` (underflow) and `PUSH && depth_eff_total >= 16` (overflow), in addition to WB boundary checks inside `hardware_stack.v`.
- **Loop-free freeze:** Any fault asserts `error` immediately, flushes all three pipeline registers, and latches into sticky `S_ERROR`. The `stack_freeze` signal is driven directly from the registered `S_ERROR` state rather than combinational fault flags, avoiding combinational loops between the stack and control unit. Once frozen, `SP` and `mem[0:15]` remain locked until synchronous `rst`.

## Hardware Stack & Writeback Stage (Ufuk)

`hardware_stack.v` contains a 16-entry, 16-bit register array (`mem[0:15]`) and a 5-bit pointer `SP` (`0` = empty, `16` = full). `SP` always points to the next free slot.

- **Bubble gating (`wb_stage.v`):** `wb_stack_op = valid ? stack_op : STACK_OP_NONE`, ensuring reset states, branch flushes, and stall bubbles cannot alter stack state.
- **Active guard (`hardware_stack.v`):** `do_op = valid && !freeze && !rst`. Illegal WB operations assert `overflow_err` or `underflow_err` while blocking updates to `SP` and `mem`.
- **Single-cycle `REPLACE2`:** Arithmetic and logic instructions consume two operands and write their result back to `mem[SP-2]` while decrementing `SP` by 1 in a single clock edge.

### Combinational Write-Through Behavior

| Active WB `stack_op` | Code | Memory Write (`posedge clk`) | `SP` Update | Combinational `tos` | Combinational `nos` | `depth_eff` |
| :--- | :---: | :--- | :---: | :--- | :--- | :---: |
| `NONE` / bubble / freeze | `000` | None | `SP` | `mem[SP-1]` | `mem[SP-2]` | `SP` |
| `PUSH` | `001` | `mem[SP] <= data_in` | `SP + 1` | `data_in` | `mem[SP-1]` | `SP + 1` |
| `POP1` | `010` | None | `SP - 1` | `mem[SP-2]` | `mem[SP-3]` | `SP - 1` |
| `REPLACE2` | `011` | `mem[SP-2] <= data_in` | `SP - 1` | `data_in` | `mem[SP-3]` | `SP - 1` |

Out-of-range reads (e.g., `mem[SP-2]` when `SP < 2`) return `16'h0000`. Synchronous reset clears `SP` and all 16 entries to zero.

## Verification (Ufuk & Sıla)

All RTL modules and testbenches compile with `iverilog -Wall` (Icarus Verilog 12.0) with zero warnings.

### Unit Testbench — `tb/tb_stack.v` (Ufuk)
All 16 hardware stack scenarios pass: synchronous reset, empty/full flags, single and multi-push, `TOS`/`NOS` ordering, `POP1`, `REPLACE2`, combinational write-through (`tos`, `nos`, `depth_eff`), depth tracking, full capacity (`depth = 16`), overflow and underflow protection, boundary conditions (`0` and `16`), `ERROR` freeze lock, bubble isolation (`valid = 0`), and post-bubble recovery.

### System Testbench & Performance Analysis — `tb/tb_system_all.v` (Sıla)
All 7 end-to-end programs pass:

| Program | Instruction Sequence / Target Behavior | Verified Final State | Result |
| :--- | :--- | :--- | :---: |
| `prog/sample_5_3.hex` | `PUSH 5, PUSH 3, ADD, PUSH 2, SUB, HALT` | `halted=1, top=6, depth=1` | PASS |
| `prog/push4.hex` | 4 consecutive `PUSH` instructions (0 stall cycles) | `halted=1, top=4, depth=4` | PASS |
| `prog/push_add.hex` | `PUSH 5, PUSH 3, ADD, HALT` (1-cycle EX stall + WB write-through) | `halted=1, top=8, depth=1` | PASS |
| `prog/jz_taken.hex` | `JZ` taken (`TOS == 0`) with 2-cycle flush | `halted=1, top=1, depth=1` | PASS |
| `prog/jz_not_taken.hex` | `JZ` not taken (`TOS != 0`) with `POP1` commit | `halted=1, top=7, depth=1` | PASS |
| `prog/empty_add.hex` | `ADD` on empty stack (early underflow + freeze) | `error=1, freeze=1, depth=0` | PASS |
| `prog/full_push.hex` | 17 consecutive `PUSH` instructions (early overflow + freeze) | `error=1, freeze=1, depth=15` | PASS |

In `full_push.hex`, the 17th `PUSH` is caught in ID via `depth_eff_total == 16` while the 16th `PUSH` is in EX (flushed by `exwb_flush`) and the 15th `PUSH` is in WB (commits cleanly before registered `S_ERROR` asserts `freeze`), locking the stack safely at `depth = 15` with no memory wrap-around.

## Running Simulations Locally

### Icarus Verilog

```bash
# Hardware stack unit testbench
iverilog -Wall -o sim_stack.out rtl/hardware_stack.v tb/tb_stack.v
vvp sim_stack.out

# Full system testbench (produces tb_system_all.vcd)
iverilog -Wall -o sim_sys.out rtl/*.v tb/tb_system_all.v
vvp sim_sys.out
```

### Waveform Generation

Requires Python 3 and `matplotlib`:

```bash
python scripts/plot_waveforms.py tb_system_all.vcd docs
```

## Repository Structure

```text
.
├── rtl/                        # Verilog RTL modules (IF, ID, EX, WB, stack, control unit, top)
├── tb/                         # Unit and system-level testbenches
├── prog/                       # Hex test programs (.hex)
├── scripts/
│   └── plot_waveforms.py       # VCD-to-PNG waveform plotting script
└── docs/
    ├── index.html              # Interactive 4-stage pipeline simulator (GitHub Pages)
    ├── member_b_fsm_diagram.html
    └── wave_*.png              # Generated simulation waveforms
```
