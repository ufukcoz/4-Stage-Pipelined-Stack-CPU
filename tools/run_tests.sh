#!/bin/sh
# run_tests.sh -- Member D. Runs every unit testbench and every system program,
# prints one line per test and a final "N/N PASS" summary. Exit code 1 on failure.
#
#   unit tests  : tb/tb_*.v except tb_system.v   (pass = "ALL PASS" / "ALL TESTS PASSED")
#   system tests: prog/*.hex with a matching prog/*.exp, run on tb/tb_system.v
mkdir -p build
total=0; passed=0; failed_list=""

report() {   # $1 = name, $2 = log file
    total=$((total + 1))
    if grep -q -e "ALL PASS" -e "ALL TESTS PASSED" "$2" && ! grep -q "FAIL" "$2"; then
        passed=$((passed + 1)); echo "PASS  $1"
    else
        failed_list="$failed_list $1"; echo "FAIL  $1   (log: $2)"
    fi
}

for f in tb/tb_*.v; do
    name=$(basename "$f" .v)
    [ "$name" = "tb_system" ] && continue
    if iverilog -Wall -g2012 -I rtl -s "$name" -o "build/$name" rtl/*.v "$f" > "build/$name.log" 2>&1; then
        timeout 60 vvp "build/$name" >> "build/$name.log" 2>&1
    fi
    report "$name" "build/$name.log"
done

if ls prog/*.hex > /dev/null 2>&1 && [ -f tb/tb_system.v ]; then
    if iverilog -Wall -g2012 -I rtl -s tb_system -o build/tb_system rtl/*.v tb/tb_system.v > build/sys_compile.log 2>&1; then
        for h in prog/*.hex; do
            p=$(basename "$h" .hex)
            [ -f "prog/$p.exp" ] || continue
            timeout 60 vvp build/tb_system +HEX="$h" +EXP="prog/$p.exp" > "build/sys_$p.log" 2>&1
            report "system:$p" "build/sys_$p.log"
        done
    else
        total=$((total + 1)); failed_list="$failed_list system:compile"
        echo "FAIL  system:compile   (log: build/sys_compile.log)"
    fi
fi

echo "-----------------------------------------"
if [ "$passed" -eq "$total" ]; then
    echo "$passed/$total PASS"; exit 0
else
    echo "$passed/$total PASS   failed:$failed_list"; exit 1
fi
