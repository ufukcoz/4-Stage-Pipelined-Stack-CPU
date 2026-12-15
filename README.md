# 4-Stage Pipelined Stack-Based Processor

University project: a 16-bit stack-based CPU with an IF–ID–EX–WB pipeline and
an FSM control unit, implemented in Verilog HDL.

## Repository layout

| Path | Contents |
| --- | --- |
| `rtl/` | CPU RTL, shared definitions, pipeline and stack modules |
| `tb/` | Self-checking testbenches |
| `prog/` | Program hex files for simulation |
| `docs/` | ISA, test plan, and project-member report drafts |
| `tools/` | Optional local tools |

## Hardware stack

The Member C stack work includes:

| File | Description |
| --- | --- |
| `rtl/hardware_stack.v` | 16×16 stack with SP, TOS/NOS, write-through, and boundary flags |
| `rtl/ex_wb_register.v` | EX/WB pipeline register |
| `rtl/wb_stage.v` | Writeback glue; bubbles do not modify the stack |
| `tb/tb_stack.v` | Self-checking stack and writeback tests |
| `docs/member_c_sections_6_7.md` | Report sections 6–7 draft |

## Build and tests

Install Icarus Verilog (`iverilog` and `vvp`) and GNU Make. The Makefile falls
back to `tools/iverilog/bin/` if the simulator is installed locally there.

```sh
make test
```

Run an individual test suite with `make test-control-fsm`, `make test-pc-imem`,
or `make test-stack`.

## Branching

Develop project work on feature branches and merge completed changes through
the repository's normal review process.
