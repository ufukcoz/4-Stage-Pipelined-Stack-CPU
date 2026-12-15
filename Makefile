IVERILOG ?= $(shell command -v iverilog 2>/dev/null || echo tools/iverilog/bin/iverilog)
VVP      ?= $(shell command -v vvp 2>/dev/null || echo tools/iverilog/bin/vvp)
IVFLAGS  := -Wall -g2005 -Irtl
TB_DIR   := tb
RTL_DIR  := rtl
BUILD    := build

.PHONY: all test test-control-fsm test-pc-imem test-stack clean wave help

all: test

help:
	@echo "Targets:"
	@echo "  make test             - run all unit tests"
	@echo "  make test-control-fsm - run the control FSM test"
	@echo "  make test-pc-imem     - run the PC and instruction memory test"
	@echo "  make test-stack       - run the hardware stack test"
	@echo "  make clean            - remove build artifacts"

$(BUILD):
	mkdir -p $(BUILD)

test: test-control-fsm test-pc-imem test-stack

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

wave: | $(BUILD)
	$(IVERILOG) $(IVFLAGS) -o $(BUILD)/$(T).vvp \
		$(TB_DIR)/$(T).v $(RTL_DIR)/pc_unit.v $(RTL_DIR)/instruction_memory.v
	$(VVP) $(BUILD)/$(T).vvp
	gtkwave $(BUILD)/$(T).vcd

clean:
	rm -rf $(BUILD)
