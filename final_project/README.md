# Glass TTY: terminal + live audio spectrum on the Nexys A7

EC311 final project. A VGA text terminal (USB keyboard or serial) on the Nexys A7-100T
that can open a live spectrum of the onboard microphone, filter it (low-pass / high-pass / 250 Hz bass),
show it on a linear or log frequency axis, and play the microphone sound, filtered or raw,
on the audio jack.

## Documents

- **[`BUILD.md`](BUILD.md):** build the project in Vivado, program the board, run the simulation tests, regenerate data files.
- **[`specs.md`](specs.md):** every file in the build, terminal commands, switches, LEDs and pins.

## Signal flow

```
Keyboard / UART -> vga_terminal (text + commands) -------------------------------+
                                                                                 |
Mic (PDM) -> fft_audio_top (CIC -> 512-pt FFT -> lp/hp/bass filter -> powers)    |
          -> log_bands (256 bins -> 32 bars, lin or log)                         +-> VGA
          -> spectrum_frame_buf -> power_to_db (dB; floor_select from SW15..SW11) |
          -> spectrum_view (bars, axis_labels / sv_axis_labels_log, color_gen) --+
Mic (PDM) -> audio_out (pdm_capture -> audio_fir, 127 taps -> sigma-delta) -> audio jack
```

## Folders

```
src/            every file in the FPGA build, one folder per block:
                top/, terminal/, fft/, spectrum/, audio/, mem/  (files listed in specs.md)
constraints/    pin constraints
sim/            testbenches and run scripts
scripts/        create_project.tcl and the data-file generators
playground/     VGA Playground versions of the spectrum display (not in the build)
docs/           FFT notes, expected screen images
BUILD.md        how to build, program and test
specs.md        what is in the design and how to use it
```

## Who wrote what

| Block | Files | Author |
|---|---|---|
| FFT pipeline and filter responses | `src/fft/`, `src/mem/filter_bank*.mem`, `scripts/filter_generation/`, `docs/READMEFFT.md`, `docs/spectrum_interface.md` | Tim |
| Spectrum display modules | `src/spectrum/`: `log_bands`, `power_to_db`, `floor_select`, `axis_labels`, `sv_axis_labels_log`, `font_rom`, `color_gen`; `playground/` | Ly |
| Audio output | `src/audio/`, `src/mem/fir_*.mem`, `scripts/make_fir.py`, `sim/tb_fir_simple.v` | Ly |
| Terminal, video and integration | `src/top/`, `src/terminal/`, `spectrum_view`, `spectrum_frame_buf`, `constraints/`, `scripts/make_splash.py` | Galileo (graph drawing based on Felipe's spectrum display and Ly's `spectrum_top`) |

## VGA Playground

`playground/log_spectrum_playground.v` runs on its own (all modules in one file, log/linear demo).
`playground/spectrum_top.v` needs tabs for `fake_power.v` and, from `src/spectrum/`,
`power_to_db.v`, `floor_select.v`, `axis_labels.v`, `font_rom.v`, `color_gen.v`.
