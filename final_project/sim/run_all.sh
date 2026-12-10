#!/usr/bin/env bash
# Runs every self-checking testbench and prints the PASS/FAIL lines.
set -uo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
for t in vga kbd log_bands fir_simple; do
  "$DIR/run_tb_$t.sh" 2>&1 | grep -E "PASS|FAIL|ERROR|rror|^Test " || echo "FAIL $t: no result"
done
