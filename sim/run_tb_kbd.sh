#!/usr/bin/env bash
# Terminal editing + every command (nexys_a7_main_top) -> expect "PASS kbd: ..."
set -euo pipefail
source "$(dirname "$0")/common.sh"
OUT="$(mktemp -d)/tb.vvp"
iverilog -g2012 -s tb_kbd -o "$OUT" "${TOP_FILES[@]}" "$SIM/tb_kbd.v"
make_run_dir; cd "$RUN"
vvp -n "$OUT"
rm -rf "$RUN" "$(dirname "$OUT")"
