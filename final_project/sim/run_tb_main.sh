#!/usr/bin/env bash
# Renders screen frames to PPM images (nexys_a7_main_top); tb_main.v writes them to /tmp/f_*.ppm
set -euo pipefail
source "$(dirname "$0")/common.sh"
OUT="$(mktemp -d)/tb.vvp"
iverilog -g2012 -s tb -o "$OUT" "${TOP_FILES[@]}" "$SIM/tb_main.v"
make_run_dir; cd "$RUN"
vvp -n "$OUT"
rm -rf "$RUN" "$(dirname "$OUT")"
