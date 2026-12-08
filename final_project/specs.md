# Glass TTY: specs (Nexys A7-100T)

Part **`xc7a100tcsg324-1`**. Top **`nexys_a7_main_top`**. Constraints **`constraints/nexys_a7_main.xdc`**.
What is in the design and how to use it. To build, program and test it, see [`BUILD.md`](BUILD.md).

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
| `fft_audio_top.sv` | `fft_audio_top` | Microphone front end to FFT band powers |
| `pdm_capture.sv` | `pdm_capture` | PDM microphone capture and CIC decimation |
| `pcm_fifo.sv` | `pcm_fifo` | Sample FIFO in front of the FFT |
| `fft_spectrum.sv` | `fft_spectrum` | 512-sample frames through `fft_forward` to power per bin |
| `frequency_bin_filter.sv` | `frequency_bin_filter` | Low-pass / high-pass / bass response per bin (`filter_bank0/1.mem`, `lowpass_250hz.mem`) |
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

## Using it

**Boot:** splash image and a short chime for 8 s, then the terminal. Keys typed during the splash are ignored.

**Typing:** USB keyboard in the USB HOST port, or a serial terminal at 115200 8N1 on the PROG USB port.
32×20 characters; insert, backspace and arrow keys work.

**Commands** (alone on a line, any case, then Enter):

| Command | Does |
|---|---|
| `clear` | wipe the screen |
| `graph` | spectrum window in the bottom 3/4 (Ctrl+F closes it) |
| `full` / `win` | full-screen spectrum / back to the window |
| `lp` / `hp` | 2 kHz low-pass / high-pass filter (graph and audio) |
| `bass` | 250 Hz low-pass filter (graph and audio); `lp` or `hp` turns it off |
| `raw` / `filt` | unfiltered / filtered (graph and audio) |
| `log` / `lin` | quarter-octave bars, 31 Hz–8 kHz / linear 250 Hz bars, 0–8 kHz |
| `sound` / `mute` | microphone playback on the audio jack on / off |
| `xaviersobased` | prints `yuuuh` (easter egg) |

Defaults: low-pass, filtered, windowed graph, linear view, sound off.
In both views the bars are a rainbow from left to right, the border and labels blue, and the x-axis red.

**Switches: dB floor** (the power shown as bar height 0; the highest switch that is on wins):

| Switch | Floor | |
|---|---|---|
| none | 120 | most sensitive |
| SW11 | 140 | |
| SW12 | 160 | |
| SW13 | 180 | |
| SW14 | 200 | |
| SW15 | 220 | least sensitive |

Each step is about 7.5 dB. Pick the lowest floor at which a quiet room shows bars near zero.
SW0 is connected but unused (the `lp`/`hp`/`bass` commands replaced it).

**LEDs:** LED0–4 cursor column, LED5 blinks about once a second while FFT frames arrive (solid on = FFT error: FIFO overrun or frame error; CPU_RESET clears it), LED6 high-pass (off while `bass` is on),
LED7 filtered, LED8 sound on, LED9–10 cursor row, LED11 log view, LED12 keyboard byte,
LED13 UART byte, LED14 graph window, LED15 full screen.

**Reset:** CPU_RESET or BTNC (the splash doesn't replay).

**CRT position:** `H_SHIFT` in `src/top/nexys_a7_main_top.v` moves the whole picture right (default 16 px, max about 28).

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
