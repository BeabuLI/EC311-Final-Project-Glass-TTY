# Glass TTY technical reference

FPGA: **xc7a100tcsg324-1** (Nexys A7-100T). Hardware top: **nexys_a7_main_top**.
Constraints: [nexys_a7_main.xdc](constraints/nexys_a7_main.xdc).
For board operation see the [project README](../README.md#using-it); for setup see
[BUILD.md](BUILD.md); for tests see [verification.md](docs/verification.md).

**Navigation:** [Modules](#files-in-the-build) · [FFT pipeline](#fft-pipeline) ·
[Stream interface](#spectrum-stream-interface) · [Filters](#filter-responses) ·
[Pins](#pins) · [Playground](#vga-playground)

## Files in the build

`scripts/create_project.tcl` adds every file below (see [`BUILD.md`](BUILD.md)).

| File | Module | Does |
|---|---|---|
| **`src/top/`** | | |
| `nexys_a7_main_top.v` | `nexys_a7_main_top` | Vivado top: board pins only; sets `LIVE_SPECTRUM` and `H_SHIFT` |
| `nexys_a7_vga_top.v` | `nexys_a7_vga_top` | Wires everything: 640×480 VGA timing, splash, terminal, spectrum, audio, LEDs |
| **`src/terminal/`** | | |
| `vga_terminal.v` | `vga_terminal` | 32×20 text terminal: editing, cursor, commands |
| `ps2_keyboard.v` | `ps2_keyboard` | USB keyboard (PS/2 from the onboard PIC24) to ASCII; Shift, Ctrl, arrows |
| `uart_rx.v` | `uart_rx` | Serial input at 115200 baud |
| `tty_font_rom.v` | `tty_font_rom` | 8×8 terminal font (`font8x8.hex`); renamed from `font_rom` so it doesn't clash with `src/spectrum/font_rom.v` |
| `splash_rom.v` | `splash_rom` | Boot splash image (`splash.hex`) |
| `boot_chime.v` | `boot_chime` | Plays a C5-E5-G5-C6 chime once during the splash |
| **`src/fft/`** (Tim) | | |
| `fft_audio_top.v` | `fft_audio_top` | Microphone front end to FFT band powers |
| `pdm_capture.sv` | `pdm_capture` | PDM microphone capture and CIC decimation |
| `pcm_fifo.v` | `pcm_fifo` | Sample FIFO in front of the FFT |
| `fft_spectrum.sv` | `fft_spectrum` | 512-sample frames through `fft_forward` to power per bin |
| `frequency_bin_filter.v` | `frequency_bin_filter` | Low-pass / high-pass / bass response per bin (`filter_bank0/1.mem`, `lowpass_250hz.mem`) |
| **`src/spectrum/`** | | |
| `spectrum_frame_buf.v` | `spectrum_frame_buf` | Stores one frame of bars from `fft_audio_top`, scaled by `power_to_db` |
| `log_bands.v` | `log_bands` | 256 FFT bins to 32 bars, linear or log frequency |
| `power_to_db.v` | `power_to_db` | Power to 6-bit bar height on a dB scale |
| `floor_select.v` | `floor_select` | dB floor from SW15–SW11 |
| `spectrum_view.v` | `spectrum_view` | Draws the graph: bars, border, axis and labels, as a window or full screen |
| `axis_labels.v` | `axis_labels` | Linear x-axis labels, 0 to 8k |
| `sv_axis_labels_log.v` | `sv_axis_labels_log` | Log x-axis labels, 31 to 8k |
| `font_rom.v` | `font_rom` | 5×7 digits for the axis labels |
| `color_gen.v` | `color_gen` | Dithered rainbow bar colours |
| **`src/audio/`** | | |
| `audio_out.v` | `audio_out` | Microphone to audio jack: capture, FIR, sigma-delta output |
| `audio_fir.v` | `audio_fir` | 127-tap FIR, low-pass, high-pass or bass (`fir_lp/hp/bass.mem`) |
| **`src/mem/`** | | |
| `font8x8.hex` | | Terminal font |
| `splash.hex` | | Splash image (made by `scripts/make_splash.py`) |
| `filter_bank0.mem`, `filter_bank1.mem` | | Tim's 2 kHz low-pass / high-pass FFT filter responses |
| `lowpass_250hz.mem` | | Tim's 250 Hz low-pass FFT filter response (`bass`) |
| `fir_lp.mem`, `fir_hp.mem`, `fir_bass.mem` | | Audio FIR taps (made by `scripts/make_fir.py` from the filter banks) |
| **`constraints/`** | | |
| `nexys_a7_main.xdc` | | Pins and clock |
| **IP** (made by the script) | | |
| `fft_forward` | | Xilinx FFT 9.1, 512 points, 16-bit input, unscaled, natural order, 100 MHz; don't change its settings |

## FFT pipeline

The microphone frontend converts a 2 MHz one-bit PDM stream into signed 16-bit
PCM at 16 kHz using CIC filtering/decimation. A 512-entry FIFO buffers samples
while the FFT processes non-overlapping 512-sample frames. The unscaled FFT
produces signed 26-bit real and imaginary components packed into 64 bits.
The complex filter produces filtered bins and time-aligned original bins;
magnitude-squared calculation produces paired unsigned powers.

The integrated board requests **256 bands**, which the display groups into
**32 bars**. The reusable FFT core defaults to 32 bands. Spectrum analysis does
not reconstruct audio; playback uses a separate capture/FIR/sigma-delta path.
The audio output gain setting is x4 (GAIN_SHIFT=2), with 16-bit saturation.

## Spectrum stream interface

### Producer modules

[fft_audio_top.v](src/fft/fft_audio_top.v) accepts a 100 MHz clock, active-low
reset, one-bit microphone data, two filter-selection controls, and `band_ready`.
It generates the microphone clock/channel-select and produces the stream below.

[fft_spectrum.sv](src/fft/fft_spectrum.sv) is the PCM-only core. Its input is
signed 16-bit PCM with valid/ready handshaking and a two-bit filter selection.
Its reset is synchronous and active high. Both modules use the same clock for
all data and handshake signals. A consumer in another clock domain needs a
proper clock-domain crossing, not direct sampling of the multi-bit buses.

### Stream signals

| Signal | Direction at producer | Width | Meaning |
| --- | --- | --- | --- |
| `band_index` | Output | 8 | Band number, zero through NUM_BANDS-1 |
| `band_count` | Output | 9 | Configured band count, including 256 |
| `original_power` | Output | 64 | Unsigned sum of original squared FFT magnitudes |
| `filtered_power` | Output | 64 | Corresponding unsigned power after complex filtering |
| `band_valid` | Output | 1 | Current band and metadata are available |
| `band_ready` | Input | 1 | Consumer can accept the current band |
| `frame_last` | Output | 1 | Last band, meaningful with valid |
| `frame_id` | Output | 32 | Frame counter, incremented after the last accepted band |
| `frame_filter` | Output | 2 | 0: 2 kHz LP; 1: 2 kHz HP; 2: 250 Hz LP |
| `data_reset` | Frontend output | 1 | Reset/fault indication; discard partial frames |
| `data_error` | Frontend output | 1 | Sticky overflow or FFT framing fault |
| `frame_error` | PCM-core output | 1 | Sticky FFT framing fault |

A band transfers only on a rising clock edge with **band_valid AND band_ready**.
While valid is high and ready is low, the producer holds its data and metadata.
Ignore data while valid is low. Collect original and filtered powers from the
same accepted transfer. Publish a complete display frame at its accepted last
band rather than mixing samples from adjacent frames.

The frontend synchronizes `sw_highpass` and `sw_lowpass250`; the latter overrides
high-pass selection. The core latches the selected filter at the first accepted
PCM sample of each frame. The integrated top drives these inputs from terminal
commands rather than physical SW0/SW1.

### Frequency and frame layout

Each non-overlapping FFT frame contains 512 samples at 16 kHz: 32 ms of audio,
with 31.25 Hz bin spacing. `NUM_BANDS` supports 8, 16, 32, 64, 128, and 256.
Groups span 256/NUM_BANDS FFT indices. DC (index 0) is forced to zero; only
indices 1 through 255 contribute, excluding Nyquist and negative frequencies.
The outputs are unnormalized squared magnitudes, not PCM or calibrated dB SPL.

The integrated top uses 256 bands, then [log_bands.v](src/spectrum/log_bands.v)
reduces them to 32 bars for the display. The reusable core default is 32 bands.
The display's dB/floor mapping is downstream of this stream.

### Dependencies and flow control

The frontend requires [pdm_capture.sv](src/fft/pdm_capture.sv),
[pcm_fifo.v](src/fft/pcm_fifo.v), the PCM core,
[frequency_bin_filter.v](src/fft/frequency_bin_filter.v), configured FFT IP,
and all three coefficient banks in [src/mem/](src/mem/).
Use [create_project.tcl](scripts/create_project.tcl) to recreate the integrated
project and its FFT IP with the checked-in settings. No inverse FFT is used.

The microphone cannot be paused. Its 512-entry FIFO absorbs processing delays,
but sufficiently long consumer stalls can fill it. Overflow or framing errors
stop the frontend and require reset. The configured FFT uses non-realtime
AXI throttling; this is an interface setting, not a statement that live audio
cannot be processed.

## Filter responses

Production complex-response banks live in [src/mem/](src/mem/):
`filter_bank0.mem` (2 kHz LP), `filter_bank1.mem` (2 kHz HP), and
`lowpass_250hz.mem` (250 Hz LP). The integrated terminal selects them with
`lp`, `hp`, and `bass`; bass overrides the high-pass control inside the frontend.

Each file contains 512 nine-digit hexadecimal words. Bits [17:0] are signed
real Q2.16, and bits [35:18] are signed imaginary Q2.16. A component must fit
[-2, 2); 1.0 is 65536. The data are loaded when building the FPGA design.

The [generator](scripts/filter_generation/generate_filters.py) accepts
`--bank0`, `--bank1`, and `--bank2` JSON inputs, with optional `sample_rate_hz`
(which must be 16000). An impulse response can contain real or complex taps:

```json
{"sample_rate_hz":16000,"impulse_response":[0.25,0.5,0.25]}
```

A frequency response can also contain real numbers or `[real, imaginary]` pairs:

```json
{"sample_rate_hz":16000,"frequency_response":[1,[0,-0.5],0,[0,0.5]]}
```

Supply 1–512 impulse taps or 2–512 uniformly spaced full-spectrum samples.
Entry k of an M-sample response corresponds to k*16000/M Hz, including the
negative-frequency half. Shorter responses are transformed offline to impulse
samples and evaluated on the 512-bin grid. General complex responses are valid
for spectrum-power analysis; no inverse FFT or audio reconstruction is added to
the FPGA by the generator's offline transforms.

Generation commands and output locations are in
[BUILD.md](BUILD.md#regenerate-data-files). Coefficient changes require regenerated
reference vectors, simulation, and a new FPGA build.

Audio playback is a separate 127-tap real FIR path. `scripts/make_fir.py` is
intended for the supplied real filter banks; do not assume every arbitrary
complex or long response accepted by the spectrum path can be reproduced by
that audio path. Regenerating the time-domain FIR taps and verifying playback
are separate from verifying FFT powers.

## Pins

| Port | Pin | | Port | Pin |
|---|---|---|---|---|
| `CLK100MHZ` | E3 | | `MIC_CLK` / `MIC_DATA` / `MIC_LRSEL` | J5 / H5 / F5 |
| `CPU_RESETN` | C12 | | `AUD_PWM` / `AUD_SD` | A11 / D12 |
| `BTNC` | N17 | | `SW0` (unused) | J15 |
| `UART_TXD_IN` | C4 | | `SW11`–`SW15` | T13, H6, U12, U11, V10 |
| `PS2_CLK` / `PS2_DATA` | F4 / B2 | | `VGA_HS` / `VGA_VS` | B11 / B12 |
| `VGA_R[0..3]` | A3, B4, C5, A4 | | `VGA_G[0..3]` | C6, A5, B6, A6 |
| `VGA_B[0..3]` | B7, C7, D7, D8 | | | |
| `LED[0..7]` | H17, K15, J13, N14, R18, V17, U17, U16 | | `LED[8..15]` | V16, T15, U14, T16, V15, V14, V12, V11 |

## VGA Playground

`playground/log_spectrum_playground.v` runs on its own (all modules in one file, log/linear demo).
`playground/spectrum_top.v` needs tabs for `fake_power.v` and, from `src/spectrum/`,
`power_to_db.v`, `floor_select.v`, `axis_labels.v`, `font_rom.v`, `color_gen.v`.
