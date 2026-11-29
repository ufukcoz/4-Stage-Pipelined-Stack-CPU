# Makefile -- Member D (test targets)
#   make test                          run all unit + system tests, print N/N PASS
#   make wave T=tb_alu                 run one unit testbench and open GTKWave
#   make wave T=tb_system P=sample_5_3 run one system program and open GTKWave
#   make clean
IVERILOG = iverilog -Wall -g2012 -I rtl
RTL      = $(wildcard rtl/*.v)

.PHONY: test wave clean

test:
	@sh tools/run_tests.sh

wave:
	@test -n "$(T)" || (echo "usage: make wave T=<tb_name> [P=<program>]"; exit 1)
	@mkdir -p build
	$(IVERILOG) -s $(T) -o build/$(T) $(RTL) tb/$(T).v
ifeq ($(T),tb_system)
	vvp build/$(T) +HEX=prog/$(P).hex +EXP=prog/$(P).exp
else
	vvp build/$(T)
endif
	gtkwave $(T).vcd &

clean:
	rm -rf build *.vcd
