# Glass TTY — Demo Instructions (≤ 10 minutes)

Two required parts:
1. **Code overview** — what code we have, how it works, how it's organized, who contributed.
2. **Live demo** — every feature we want graded.

Time budget: **Part 1 ≈ 4½ min, Part 2 ≈ 5 min, 30 s slack.**
Fill in every `[name]` before recording.

---

## Before recording (checklist)

- [ ] **Build the current design in Vivado** (`vivado/create_project_main.tcl`) and program the board.
      The log view (`log_bands`, log labels, `log`/`lin`) and the FIR audio have only been tested in
      simulation and the VGA Playground so far — **try every command on the board once before recording.**
- [ ] **Re-check timing** after the build: Report Timing Summary → WNS ≥ 0, WHS ≥ 0, 0 failing endpoints.
- [ ] Monitor (VGA), USB keyboard, headphones (or speaker) connected. Optional: PuTTY on the PC at 115200 8N1.
- [ ] **SW0 down** (speaker off) until the audio section. Test volume first; use headphones to avoid feedback howl.
- [ ] Block diagram open in a browser tab (slide deck "System overview").
- [ ] Editor / terminal fonts large; unrelated windows closed.
- [ ] Backup material ready in case a feature fails live:
      - VGA Playground with `frequency_display/log_spectrum_playground.v` (log view, all modules in one file)
      - Terminal output of `./audio_output/run_tb_audio.sh` and `./sim/run_tb_log_bands.sh` (PASS lines)
- [ ] Rehearse once with a timer. If long: shorten text editing and the `raw`/`filt` step first.

---

## Part 1 — Code overview (0:00 – 4:30)

Show the block diagram while talking.

### 0:00 – 0:30 · What it is — *[name]*
> "Glass TTY is a VGA text terminal on the Nexys A7. It also shows a live spectrum of the onboard
> microphone, and can play the microphone through a digital filter to the audio jack. Everything runs
> on the 100 MHz clock with 640×480 VGA output."

### 0:30 – 1:30 · How the code is organized — *[name]*
- `rtl/` — the board design.
  `nexys_a7_main_top` (pins) → **`nexys_a7_vga_top`** (the real top: VGA timing, all wiring, pixel mux).
- `audio_output/` — FIR audio path. `frequency_display/` — display modules and playground demos.
- `sim/`, `audio_output/run_tb_audio.sh` — testbenches. `vivado/` — build script and pin constraints.
- Two paths share one screen — **text** and **audio spectrum** — and meet at a pixel mux:
  splash first, then graph, then text.

### 1:30 – 2:15 · Text path — *[name]*
- `ps2_keyboard` (USB keyboard via the board's PIC) and `uart_rx` (PC, 115200 baud) → one ASCII byte + valid pulse.
- `vga_terminal` — 32×20 character grid; insert, backspace, arrows; checks each line for a command on Enter.
- `font_rom` — 8×8 glyphs, drawn at 2× size.
- Commands are plain wires to the other modules:
  `graph`, Ctrl+F, `full`/`win`, `lp`/`hp`, `raw`/`filt`, `log`/`lin`, `clear`.

### 2:15 – 3:00 · FFT path — *Tim*
- `pdm_capture` — 1-bit PDM microphone at 2 MHz → CIC filter → 16-bit samples at 16 kHz.
- `pcm_fifo` → Xilinx 512-point FFT IP.
- `frequency_bin_filter` — multiplies each frequency bin by a low-pass or high-pass response (2 kHz).
- `fft_spectrum` — bin powers (original **and** filtered), a new spectrum ~31 times per second.

### 3:00 – 3:45 · Display path — *Ly, Felipe*
- `log_bands` — 256 FFT bins → 32 bars: **linear** (250 Hz each) or **log** (quarter-octaves, 31 Hz – 8 kHz).
  Adds powers **before** converting to dB.
- `power_to_db` — log₂ of each power → 6-bit bar height. Heights are taken **once per frame**, so bars never tear.
- `spectrum_view` + `sv_axis_labels` / `sv_axis_labels_log` — bars, axis, labels 0–7k or 31 … 8k.

### 3:45 – 4:30 · Audio out + verification — *Ly*
- `audio_out` — a second microphone capture in lock-step with Tim's → **127-tap FIR** whose weights are
  computed from Tim's own filter banks (`make_fir.py`), so you *hear* the same filter the graph *shows*
  → sigma-delta modulator → audio jack. **SW0** turns it on.
- **Verification:**
  - FIR matches a reference model bit-for-bit; low-pass/high-pass tone tests pass.
  - `log_bands` sums exact in both modes.
  - VGA top-level testbench passes.
  - Vivado timing: all slacks positive (setup +0.145 ns, hold +0.039 ns).

---

## Part 2 — Live demo (4:30 – 9:30)

Camera on the **monitor and the board** (LEDs visible).

| Time | Do | Say / point out |
|------|----|-----------------|
| 4:30 | **Reprogram the FPGA or power-cycle** (CPU RESET does not replay the splash) | Boot splash image + boot chime |
| 5:00 | Type on the USB keyboard; backspace; arrows; insert in the middle of a line | Live text editing (also works from PuTTY over UART) |
| 5:30 | `graph` | Spectrum in the bottom ¾; text keeps 4 lines. **Speak, whistle, clap** → bars react |
| 6:00 | `full` | Full-screen graph. **Whistle a rising tone** → the peak moves right |
| 6:30 | `log` (**LED11** on) | Labels change to 31 … 8k. **Talk** → voice harmonics spread out. **Whistle low → high** → peak slides evenly |
| 7:15 | `lin` (LED11 off) | Back to linear, for comparison |
| 7:30 | `lp`, then `hp` (**LED6**) | Low-pass: high tones disappear from the bars. High-pass: low tones disappear |
| 8:00 | `raw`, then `filt` (**LED7**) | Unfiltered vs filtered power |
| 8:20 | **SW0 up** (**LED8**), headphones on; switch `lp` / `hp` / `raw` | Hear the filter: muffled (lp), thin/hissy (hp), unfiltered (raw) |
| 9:00 | `win` or Ctrl+F, then `clear` | Back to the windowed graph / plain terminal |
| 9:15 | Wrap up | Recap the features and who did what |

### If something fails live
- Log view not working → show the VGA Playground log demo during Part 1 instead, and skip `log`/`lin` in Part 2.
- No audio → show the `PASS audio` testbench output and the FIR tone numbers; skip the SW0 step.
- Don't debug on camera — move to the next step.

---

## Quick reference

**Commands** (type alone on a line, then Enter; any case):

| Command | Effect | LED |
|---------|--------|-----|
| `graph` / Ctrl+F | Open / close the spectrum window | LED14 |
| `full` / `win` | Full-screen / windowed graph | LED15 |
| `log` / `lin` | Log (31 Hz – 8 kHz) / linear (0 – 8 kHz) frequency axis | LED11 |
| `lp` / `hp` | Low-pass / high-pass filter (graph and speaker) | LED6 |
| `raw` / `filt` | Original / filtered power (graph and speaker) | LED7 |
| `clear` | Clear the screen | — |

**Switches:** SW0 up = speaker on (LED8). CPU RESET = reset (splash does not replay).

**Contributions** (fill in):
| Part | Who |
|------|-----|
| Terminal (keyboard, UART, text, commands) | [name] |
| Top-level integration, splash, boot chime | [name] |
| Microphone capture + FFT + filter banks | Tim |
| Original spectrum display | Felipe |
| Display (power_to_db, labels, log view), FIR audio out | Ly |
