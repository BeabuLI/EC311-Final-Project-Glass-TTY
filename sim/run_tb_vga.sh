#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RTL="$ROOT/rtl"
SIM="$ROOT/sim"
iverilog -g2012 -o "$SIM/tb_vga.vvp" \
  "$RTL/uart_rx.v" "$RTL/ps2_keyboard.v" "$RTL/vga_terminal.v" "$RTL/font_rom.v" \
  "$RTL/spectrum_view.v" "$RTL/sv_axis_labels_log.v" "$RTL/color_gen.v" "$RTL/log_bands.v" "$RTL/splash_rom.v" "$RTL/boot_chime.v" "$RTL/power_to_db.v" "$RTL/spectrum_frame_buf.v" \
  "$RTL/pdm_capture.sv" "$ROOT/fir/audio_fir.v" "$ROOT/fir/audio_out.v" \
  "$RTL/nexys_a7_vga_top.v" "$SIM/tb_vga.v"
# $readmemh paths are relative to the run directory: stage the ROM files together.
RUN="$(mktemp -d)"
ln -s "$RTL"/*.hex "$ROOT"/fir/fir_*.mem "$ROOT"/coefficients/*.mem "$RUN"/
cd "$RUN"
vvp -n "$SIM/tb_vga.vvp"
rm -rf "$RUN"
