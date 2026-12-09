# Shared by the run_tb_*.sh scripts: paths and the board-top file list.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/src"
SIM="$ROOT/sim"
# Board top with LIVE_SPECTRUM=0: Tim's FFT (src/fft) needs the Xilinx xfft IP,
# which exists only in Vivado, so only pdm_capture (used by audio_out) is included.
TOP_FILES=(
  "$SRC"/top/*.v
  "$SRC"/terminal/*.v
  "$SRC"/spectrum/*.v
  "$SRC"/audio/*.v
  "$SRC"/fft/pdm_capture.sv
)
# $readmemh looks in the run folder: run from a temp folder with links to src/mem.
make_run_dir() {
  RUN="$(mktemp -d)"
  ln -s "$SRC"/mem/* "$RUN"/
}
