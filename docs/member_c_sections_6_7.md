# Member C Report Contribution — Sections 6 and 7

**Author:** Member C (Hardware Stack and Writeback)  
**Branch:** `feature/member-c-hardware-stack`  
**Language:** English  
**Date:** 16 November 2026

This document is the Member C draft for the project design report sections covering the pipeline Writeback stage and the hardware stack. It follows the architecture in *Stack Processor Project – Detailed Design Report* and the decisions in *End-to-End Roadmap*.

---

## Document Conflict Note (resolved for Member C)

| Topic | Design report | Roadmap | Decision taken |
| --- | --- | --- | --- |
| Write-through | Required so WB does not cause a stall | Second-tier; may fall back to a 2-cycle stall if not ready by 29 Nov | **Implemented write-through**, as required by the design report and by Member C’s assignment |
| Week-1 stack | First version without write-through | Same | Delivered the **complete** stack with write-through so unit tests can cover it now |
| `depth_eff` | Mentioned in roadmap decision #3 | Stack should account for the WB write; EX pending writes are combined by the control unit | Stack exports `depth` and `depth_eff` (WB-adjusted). Member B must fold any EX-stage PUSH into the final hazard check |

No silent architecture change was made beyond the encodings frozen in `rtl/defs.vh` (needed because the repository did not yet exist).

---

## 6. Pipeline Stages (Member C focus: WB)

The processor uses a **4-stage pipeline**: IF → ID → EX → WB. There is **no MEM stage** because there is no data memory; the only data store is the hardware stack, updated in WB.

### 6.1 WB (Writeback and Stack Update)

The EX/WB pipeline register carries:

| Field | Width | Meaning |
| --- | --- | --- |
| `alu_result` | 16 | Result or immediate to write |
| `stack_op` | 3 | NONE / PUSH / POP1 / REPLACE2 |
| `valid` | 1 | 0 = bubble; must not modify the stack |

The WB stage (`wb_stage.v`) maps these fields to the stack ports:

- `wb_data = alu_result`
- `wb_valid = valid`
- `wb_stack_op = valid ? stack_op : NONE`

Bubbles, flushes, and reset force `valid = 0` and `stack_op = NONE` (roadmap decision #6).

### 6.2 Stack operation table (WB)

| `stack_op` | Code | Write | SP update | Typical instructions |
| --- | --- | --- | --- | --- |
| NONE | `000` | none | unchanged | NOP, JMP, HALT, bubbles |
| PUSH | `001` | `mem[SP] <= data` | SP + 1 | PUSH imm |
| POP1 | `010` | none | SP − 1 | POP, JZ |
| REPLACE2 | `011` | `mem[SP-2] <= result` | SP − 1 | ADD, SUB, AND, OR |

---

## 7. Hardware Stack Design (`hardware_stack.v`)

### 7.1 Structure

- Memory: `reg [15:0] mem [0:15]`
- Stack pointer `SP[4:0]` points to the **next empty** location
- After reset: `SP = 0`, memory cleared, `empty = 1`

### 7.2 SP, TOS, and NOS

- `depth = SP` (also exported as `stack_depth` for the control unit)
- Combinational base reads:
  - `TOS = mem[SP-1]` when `SP >= 1`, else 0
  - `NOS = mem[SP-2]` when `SP >= 2`, else 0

### 7.3 Write-through mechanism

When WB performs a legal stack write in the current cycle, TOS/NOS (and `depth_eff`) reflect that write **in the same cycle**, before the next instruction in ID needs a stall for the WB result.

| Current WB op | Combinational TOS | Combinational NOS | `depth_eff` |
| --- | --- | --- | --- |
| PUSH | `data_in` | previous TOS | `depth + 1` |
| POP1 | previous NOS | `mem[SP-3]` (or 0) | `depth - 1` |
| REPLACE2 | `data_in` | `mem[SP-3]` (or 0) | `depth - 1` |
| NONE / bubble / freeze | from memory | from memory | `depth` |

This matches the hazard rule: an instruction in WB does not cause a stall when write-through is present; only a stack-writing instruction in **EX** stalls a stack-reading instruction in **ID**.

### 7.4 Underflow and overflow detection

| Condition | Flag | Stack update |
| --- | --- | --- |
| PUSH while `depth == 16` | `overflow_err = 1` | blocked |
| POP1 while `depth < 1` | `underflow_err = 1` | blocked |
| REPLACE2 while `depth < 2` | `underflow_err = 1` | blocked |

Flags are combinational for the current WB request. The control FSM (Member B) latches them into the sticky `error` / `S_ERROR` state.

### 7.5 Reset and ERROR behavior (decision #8)

- **Reset:** synchronous, active-high; clears SP and memory in one cycle path; EX/WB becomes a bubble.
- **ERROR (`freeze = 1`):** SP and memory hold; push/pop/replace are ignored; error flags from new ops are suppressed while frozen. Only reset clears the architectural freeze at the stack boundary (FSM sticky `error` is owned by Member B).

### 7.6 Module files (Member C)

| File | Role |
| --- | --- |
| `rtl/hardware_stack.v` | Stack memory, SP, write-through, flags, `depth_eff` |
| `rtl/ex_wb_register.v` | EX/WB pipeline register |
| `rtl/wb_stage.v` | WB glue; forces NONE on bubbles |
| `tb/tb_stack.v` | Self-checking unit testbench |
| `rtl/defs.vh` | Shared encodings (minimal skeleton until Member A freezes the repo copy) |

---

## Test scenarios and verification results

**Simulator:** Icarus Verilog 12.0 (`iverilog -Wall` + `vvp`)  
**Command used:**

```text
iverilog -Wall -Irtl -o build/tb_stack.vvp tb/tb_stack.v rtl/hardware_stack.v rtl/ex_wb_register.v rtl/wb_stage.v
vvp build/tb_stack.vvp
```

| # | Scenario | Result |
| --- | --- | --- |
| 1 | Reset behavior | PASS |
| 2 | Initial empty stack | PASS |
| 3 | Single PUSH | PASS |
| 4 | Multiple consecutive PUSH | PASS |
| 5 | TOS and NOS correctness | PASS |
| 6 | POP1 | PASS |
| 7 | REPLACE2 | PASS |
| 8 | Write-through | PASS |
| 9 | Depth tracking | PASS |
| 10 | Full stack detection | PASS |
| 11 | Overflow detection | PASS |
| 12 | Underflow detection | PASS |
| 13 | Boundaries at depth 0 and 16 | PASS (covered in tests 10 and 12) |
| 14 | Frozen in ERROR | PASS |
| 15 | Bubbles do not modify stack | PASS |
| 16 | Valid PUSH after bubble | PASS |

**Compilation:** exit code 0, no `-Wall` warnings after adding per-module `` `timescale ``.  
**Simulation final line:** `ALL TESTS PASSED`

### Actual run log (16 Nov 2026)

```text
TEST 1: Reset behavior
TEST 2: Initial empty stack
TEST 3: Single PUSH
TEST 4: Multiple consecutive PUSH
TEST 5: TOS and NOS correctness
TEST 6: POP1 operation
TEST 7: REPLACE2 operation
TEST 8: Write-through behavior
TEST 9: Stack depth tracking
TEST 10: Full stack detection / fill to 16
TEST 11: Overflow detection
TEST 12: Underflow detection / depth 0
TEST 14: Stack frozen in ERROR state
TEST 15: Bubbles do not modify the stack
TEST 16: Valid PUSH after bubble still works
ALL TESTS PASSED
```

---

## Integration remaining for other members

- **Member A:** Own/merge `defs.vh`, wire `hardware_stack` / EX/WB / WB into `top_stack_cpu.v`, Makefile system targets.
- **Member B:** Drive `freeze` from `S_ERROR`, consume `depth` / `depth_eff` / error flags, ensure bubbles use `valid=0`.
- **Member D:** Provide `alu_result` into EX/WB; system tests for empty-stack ADD and full-stack PUSH.
