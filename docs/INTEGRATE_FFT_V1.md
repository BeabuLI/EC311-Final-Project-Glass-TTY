# integrate/fft-v1 — what was preserved from Tim

Branch: `integrate/fft-v1` (from `main`). Goal: wire Tim’s FFT-V1 into the TTY/graph UI **without rewriting his pipeline**.

## Tim’s code — kept identical to `origin/FFT-V1`

| Path | Role |
|------|------|
| `rtl/fft_audio_top.sv` | Mic frontend + spectrum stream API |
| `rtl/fft_spectrum.sv` | FFT + filter + band powers |
| `rtl/frequency_bin_filter.sv` | H[k] multiply |
| `rtl/pcm_fifo.sv` | Capture FIFO |
| `rtl/pdm_capture.sv` | PDM → PCM |
| `rtl/fft_spectrum_board.sv` | His standalone ILA board top (not used as Vivado top here) |
| `coefficients/filter_bank0.mem` | LPF bank |
| `coefficients/filter_bank1.mem` | HPF bank |
| `scripts/create_project.tcl` | His FFT-only Vivado recipe (still runnable) |
| `READMEFFT.md` | His README |
| `optional/**` | His docs / filter gen / verify scripts |
| `constraints/Nexys-4-DDR-Master.xdc` | His board XDC (reference; main build uses `vivado/nexys_a7_main.xdc`) |

Verify anytime:

```bash
git diff --quiet origin/FFT-V1 -- rtl/fft_audio_top.sv rtl/fft_spectrum.sv \
  rtl/frequency_bin_filter.sv rtl/pcm_fifo.sv rtl/pdm_capture.sv \
  rtl/fft_spectrum_board.sv coefficients READMEFFT.md scripts/create_project.tcl
```

## Changes to Tim's files (fft-v1 + audio update)

- `rtl/fft_spectrum.sv`: FFT bin k=0 (DC / mic offset) is zeroed before the band sums, so band 0 no longer saturates with the low-pass bank. One-line change in the power stage.
- `rtl/fft_spectrum_board.sv`, `scripts/create_project.tcl`, `constraints/Nexys-4-DDR-Master.xdc`: standalone build now includes the FIR playback (`fir/`).

## New / changed on *our* side only

| Path | Change |
|------|--------|
| `rtl/spectrum_frame_buf.v` | **New** consumer of his `band_*` handshake → 6-bit heights |
| `rtl/power_to_db.v` | From `origin/ly`: log/dB scale (replaces crude MSB height) |
| `frequency_display/*` | Ly’s reference VGA+fake_power+power_to_db tree |
| `rtl/spectrum_view.v` | Accept `live` + `live_heights`; 32 bins to match `NUM_BANDS` |
| `rtl/nexys_a7_vga_top.v` | Instantiate his `fft_audio_top` + frame buf |
| `rtl/nexys_a7_main_top.v` | Mic / SW0 ports |
| `vivado/nexys_a7_main.xdc` | Mic + SW0 pins |
| `vivado/create_project_main.tcl` | Add his RTL/coeffs + `fir/` audio playback + recreate `fft_forward` IP with **his** settings |
| `rtl/nexys_a7_vga_top.v` | `H_SHIFT` CRT position fix; `fir/audio_out` on AUD_PWM after the boot chime |
| `rtl/vga_terminal.v` | `sound` / `mute`, `log` / `lin` commands |
| `rtl/log_bands.v` | **New**: Tim's 256 bins (`NUM_BANDS=256`) -> 32 linear or quarter-octave bars, same stream API in and out |
| `rtl/sv_axis_labels_log.v` | **New**: log-axis labels (uses `sv_font_rom`; `font_rom` is the 8x8 terminal font in this build) |
| `rtl/spectrum_view.v` | `log_view` input: log labels + per-bar rainbow colors; 4-bit color out |
| `rtl/color_gen.v` | Ly's rainbow generator, used once per bar with a constant position (solid, undithered) |
| `fir/audio_out.v` | `GAIN_SHIFT` = 5 (x32) |

## What we did *not* do

- Did not edit Tim’s FFT/PDM/FIFO/filter sources  
- Did not make `fft_spectrum_board` the product top  
- Did not replace his `scripts/create_project.tcl`  
- Display scaling (64-bit power → bar height) lives only in `spectrum_frame_buf`

## How to build

```tcl
cd vivado
source create_project_main.tcl
```

Tim-only audio bring-up (unchanged):

```tcl
# from repo root, as he documented
vivado -mode batch -source scripts/create_project.tcl
```

## Suggested PR path

1. Push `integrate/fft-v1`  
2. Tim reviews (his modules untouched; check wiring + height scale)  
3. PR → `main`  
4. Keep `FFT-V1` as his standalone validation branch until main is happy  
