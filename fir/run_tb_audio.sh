#!/usr/bin/env bash
# FIR check (bit-exact + lp/hp tones); also elaborates audio_out with Tim's pdm_capture.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
RTL="$HERE/../rtl"
OUT="${TMPDIR:-/tmp}/tb_audio.vvp"
iverilog -g2012 -o "$OUT" "$HERE/audio_fir.v" "$HERE/tb_audio.v"
iverilog -g2012 -o /dev/null -s audio_out "$RTL/pdm_capture.sv" "$HERE/audio_fir.v" "$HERE/audio_out.v"
cd "$HERE"
vvp -n "$OUT"
rm -f "$OUT"
