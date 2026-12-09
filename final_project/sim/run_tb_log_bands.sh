#!/usr/bin/env bash
# log_bands: 256 bins -> 32 linear / quarter-octave bars, checked against direct sums.
set -euo pipefail
source "$(dirname "$0")/common.sh"
OUT="$(mktemp -d)/tb.vvp"
iverilog -g2012 -o "$OUT" "$SRC/spectrum/log_bands.v" "$SIM/tb_log_bands.v"
vvp -n "$OUT"
rm -rf "$(dirname "$OUT")"
