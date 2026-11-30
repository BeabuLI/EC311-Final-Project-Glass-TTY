#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
RTL="$ROOT/rtl"
SIM="$ROOT/sim"

iverilog -g2012 -o "$SIM/tb_tty.vvp" \
  -I "$RTL" \
  "$RTL/uart_rx.v" \
  "$RTL/ntsc_timing.v" \
  "$RTL/terminal.v" \
  "$RTL/font_rom.v" \
  "$RTL/text_pixel.v" \
  "$RTL/composite_dac.v" \
  "$RTL/tty_top.v" \
  "$SIM/tb_tty.v"

# font path: font_rom $readmemh is relative to cwd when sim starts
cd "$RTL"
vvp "$SIM/tb_tty.vvp"
