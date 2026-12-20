# Makefile -- Member D test targets + Develop test targets
IVERILOG ?= $(shell command -v iverilog 2>/dev/null || echo tools/iverilog/bin/iverilog)
VVP      ?= $(shell command -v vvp 2>/dev/null || echo tools/iverilog/bin/vvp)
IVFLAGS  := -Wall -g2012 -Irtl
TB_DIR   := tb
RTL_DIR  := rtl
BUILD    := build

.PHONY: all test test-control-fsm test-pc-imem test-stack test-alu test-ifid wave clean help

all: test

help:
	@echo "Targets:"
	@echo "  make test             - run all testbenches and system programs"
	@echo "  make test-control-fsm - run the control FSM test"
	@echo "  make test-pc-imem     - run the PC and instruction memory test"
	@echo "  make test-stack       - run the hardware stack test"
	@echo "  make test-alu         - run the ALU test"
	@echo "  make test-ifid        - run the IF/ID test"
	@echo "  make wave T=<tb>      - run a testbench and open GTKWave"
	@echo "  make clean            - remove build artifacts"

$(BUILD):
	mkdir -p $(BUILD)

# Preserve Member D's complete test runner.
test: test-control-fsm test-pc-imem test-stack test-alu test-ifid

test-control-fsm: | $(BUILD)
	$(IVERILOG) $(IVFLAGS) -o $(BUILD)/tb_control_fsm.vvp \
		$(TB_DIR)/tb_control_fsm.v $(RTL_DIR)/control_unit.v $(RTL_DIR)/id_ex_register.v
	$(VVP) $(BUILD)/tb_control_fsm.vvp

test-pc-imem: | $(BUILD)
	$(IVERILOG) $(IVFLAGS) -o $(BUILD)/tb_pc_imem.vvp \
		$(TB_DIR)/tb_pc_imem.v $(RTL_DIR)/pc_unit.v $(RTL_DIR)/instruction_memory.v
	$(VVP) $(BUILD)/tb_pc_imem.vvp

test-stack: | $(BUILD)
	$(IVERILOG) $(IVFLAGS) -o $(BUILD)/tb_stack.vvp \
		$(TB_DIR)/tb_stack.v $(RTL_DIR)/hardware_stack.v \
		$(RTL_DIR)/ex_wb_register.v $(RTL_DIR)/wb_stage.v
	$(VVP) $(BUILD)/tb_stack.vvp

test-alu: | $(BUILD)
	$(IVERILOG) $(IVFLAGS) -o $(BUILD)/tb_alu.vvp $(RTL_DIR)/alu.v $(RTL_DIR)/branch_unit.v $(TB_DIR)/tb_alu.v
	$(VVP) $(BUILD)/tb_alu.vvp

test-ifid: | $(BUILD)
	$(IVERILOG) $(IVFLAGS) -o $(BUILD)/tb_ifid.vvp $(RTL_DIR)/if_id_register.v $(TB_DIR)/tb_ifid.v
	$(VVP) $(BUILD)/tb_ifid.vvp

wave: | $(BUILD)
	@test -n "$(T)" || (echo "usage: make wave T=<tb_name> [P=<program>]"; exit 1)
	$(IVERILOG) $(IVFLAGS) -o $(BUILD)/$(T).vvp $(TB_DIR)/$(T).v $(RTL_DIR)/*.v
	$(VVP) $(BUILD)/$(T).vvp
	gtkwave $(BUILD)/$(T).vcd

clean:
	rm -rf $(BUILD) *.vcd
