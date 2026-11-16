# 4-Stage Pipelined Stack-Based Processor (Verilog HDL)

University project: zero-register, stack-based CPU with IF–ID–EX–WB pipeline and an FSM control unit.

## Repository status

This workspace was initialized from the project design documents because no GitHub repository URL or existing RTL tree was available yet. Member A owns the full repository bootstrap (`defs.vh` freeze, `top_stack_cpu.v`, system Makefile). Member C added the hardware-stack feature branch content below.

## Layout

```
rtl/   Verilog modules and defs.vh
tb/    Self-checking testbenches
prog/  Program hex files (Member A)
tools/ Optional assembler (bonus)
docs/  Report section drafts
```

## Member C modules

| File | Description |
| --- | --- |
| `rtl/hardware_stack.v` | 16×16 stack, SP, TOS/NOS, write-through, flags |
| `rtl/ex_wb_register.v` | EX/WB pipeline register |
| `rtl/wb_stage.v` | Writeback glue (bubbles → NONE) |
| `tb/tb_stack.v` | Self-checking stack/WB unit tests |
| `docs/member_c_sections_6_7.md` | Report sections 6–7 draft |

## Build and test (Member C)

Requires [Icarus Verilog](http://iverilog.icarus.com/) (`iverilog`, `vvp`).

```bash
make test-stack
```

Expected final line: `ALL TESTS PASSED`

## Branching

- Never commit directly to `main`
- Member C work lives on `feature/member-c-hardware-stack`
