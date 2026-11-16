# Stack Processor - Makefile
# Member C added the stack unit-test target. Member A owns the full test suite.

# Prefer a system install; fall back to the local tools/ copy if present.
IVERILOG ?= $(shell command -v iverilog 2>/dev/null || echo tools/iverilog/bin/iverilog)
VVP      ?= $(shell command -v vvp 2>/dev/null || echo tools/iverilog/bin/vvp)
WAVES    ?= 0

RTL_DIR  := rtl
TB_DIR   := tb
BUILD    := build

IVFLAGS  := -Wall -I$(RTL_DIR)

.PHONY: all test test-stack clean wave help

all: test-stack

help:
	@echo "Targets:"
	@echo "  make test-stack   - compile and run tb_stack (Member C)"
	@echo "  make test         - run all available unit tests"
	@echo "  make clean        - remove build artifacts"

$(BUILD):
	mkdir -p $(BUILD)

# ---- Member C: hardware stack + EX/WB + WB ---------------------------------
$(BUILD)/tb_stack.vvp: $(TB_DIR)/tb_stack.v \
                       $(RTL_DIR)/hardware_stack.v \
                       $(RTL_DIR)/ex_wb_register.v \
                       $(RTL_DIR)/wb_stage.v \
                       $(RTL_DIR)/defs.vh | $(BUILD)
	$(IVERILOG) $(IVFLAGS) -o $@ \
		$(TB_DIR)/tb_stack.v \
		$(RTL_DIR)/hardware_stack.v \
		$(RTL_DIR)/ex_wb_register.v \
		$(RTL_DIR)/wb_stage.v

test-stack: $(BUILD)/tb_stack.vvp
	$(VVP) $(BUILD)/tb_stack.vvp

# Placeholder for the full suite (Members A/B/D will add their targets)
test: test-stack

clean:
	rm -rf $(BUILD)
