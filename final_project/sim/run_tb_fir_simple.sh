#!/usr/bin/env bash
# audio_fir: low-pass / high-pass on a constant and an 8 kHz tone (Ly's tb_fir_simple.v);
# also checks that audio_out elaborates with Tim's pdm_capture.
set -euo pipefail
source "$(dirname "$0")/common.sh"
OUT="$(mktemp -d)/tb.vvp"
iverilog -g2012 -o "$OUT" "$SRC/audio/audio_fir.v" "$SIM/tb_fir_simple.v"
iverilog -g2012 -o /dev/null -s audio_out "$SRC/fft/pdm_capture.sv" "$SRC/audio/audio_fir.v" "$SRC/audio/audio_out.v"
make_run_dir; cd "$RUN"
vvp -n "$OUT"
rm -rf "$RUN" "$(dirname "$OUT")"
