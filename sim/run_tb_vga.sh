#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RTL="$ROOT/rtl"
SIM="$ROOT/sim"
iverilog -g2012 -o "$SIM/tb_vga.vvp" \
  "$RTL/uart_rx.v" "$RTL/ps2_keyboard.v" "$RTL/vga_terminal.v" "$RTL/font_rom.v" \
  "$RTL/spectrum_view.v" "$RTL/splash_rom.v" "$RTL/boot_chime.v" "$RTL/power_to_db.v" "$RTL/spectrum_frame_buf.v" \
  "$RTL/nexys_a7_vga_top.v" "$SIM/tb_vga.v"
cd "$RTL"
vvp -n "$SIM/tb_vga.vvp"
