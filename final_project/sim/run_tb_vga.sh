#!/usr/bin/env bash
# VGA timing + terminal text (board top, LIVE_SPECTRUM=0) -> expect "PASS vga: ..."
set -euo pipefail
source "$(dirname "$0")/common.sh"
OUT="$(mktemp -d)/tb.vvp"
iverilog -g2012 -s tb_vga -o "$OUT" "${TOP_FILES[@]}" "$SIM/tb_vga.v"
make_run_dir; cd "$RUN"
vvp -n "$OUT"
rm -rf "$RUN" "$(dirname "$OUT")"
