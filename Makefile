IVERILOG = iverilog
VVP = vvp
FLAGS = -Wall -g2005 -I rtl
TB_DIR = tb
OUT_DIR = build
TESTBENCHES := $(notdir $(basename $(wildcard $(TB_DIR)/tb_*.v)))

.PHONY: test wave clean

$(OUT_DIR):
	mkdir -p $(OUT_DIR)

test: $(OUT_DIR)
	@passed=0; total=0; set -e; \
	for tb in $(TESTBENCHES); do \
	  tbfile=$(TB_DIR)/$$tb.v; total=$$((total+1)); \
	  extras=""; case "$$tb" in tb_system*) extras="rtl/top_stack_cpu.v stubs/control_unit_stub.v rtl/pc_unit.v rtl/instruction_memory.v rtl/hardware_stack.v rtl/if_id_register.v rtl/alu.v rtl/branch_unit.v";; esac; \
	  if $(IVERILOG) $(FLAGS) -o $(OUT_DIR)/$$tb.out $$tbfile rtl/pc_unit.v rtl/instruction_memory.v $$extras; then \
	    if $(VVP) $(OUT_DIR)/$$tb.out | tee $(OUT_DIR)/$$tb.log | grep -q 'ALL PASS'; then echo "PASS $$tb"; passed=$$((passed+1)); else echo "FAIL $$tb"; fi; \
	  else echo "FAIL $$tb (compile)"; fi; \
	done; echo "$$passed/$$total PASS"; \
	if [ $$passed -ne $$total ]; then exit 1; fi

wave:
	$(IVERILOG) $(FLAGS) -o $(OUT_DIR)/$(T).out $(TB_DIR)/$(T).v rtl/pc_unit.v rtl/instruction_memory.v
	$(VVP) $(OUT_DIR)/$(T).out
	gtkwave $(OUT_DIR)/$(T).vcd

clean:
	rm -rf $(OUT_DIR)
