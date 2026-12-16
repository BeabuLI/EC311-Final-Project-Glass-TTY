# Glass TTY: terminal and live audio spectrum

A VGA text terminal accepts USB keyboard or serial input, displays the onboard microphone's spectrum, provides low-pass,
high-pass and bass filtering, and plays raw or filtered microphone audio.

# Team Members
Beabu Ibaakee, Felipe Chiara, Timothy Wright, Liyue Yan


# Video Link
https://youtu.be/rkn2PcF931s
# Google Drive Link
https://drive.google.com/file/d/1CfiHw7rnjZ-QxSFxPpMx4n5AhzJ3QNWp/view?usp=sharing

## Documentation

**Navigation:** [Quick start](#quick-start) · [Signal flow](#signal-flow) ·
[Using it](#using-it) · [Layout](#layout) · [Authors](#who-wrote-what)

- [Build and program](final_project/BUILD.md): prerequisites, Vivado setup, bitstream, board programming and generated data.
- [Technical reference](final_project/specs.md): modules, pins, FFT interfaces, frequency mapping and custom filter formats.
- [Testing and waveforms](final_project/docs/verification.md): commands, coverage, expected signals and results, and limitations.

## Quick start

With Vivado 2026.1 and Artix-7 device support installed, run from the repository root:

```powershell
cd final_project
vivado -mode batch -source scripts/create_project.tcl
```

Open the generated project, choose **Generate Bitstream**, and follow the
[programming instructions](final_project/BUILD.md#program-the-board).
The hardware top is **nexys_a7_main_top**. Required coefficient, FIR, font and splash
memories are included; generated Vivado projects and build products are not.

## Signal flow

**Terminal**

$$
\boxed{\text{Keyboard / UART}}
\longrightarrow \boxed{\text{Terminal}}
\longrightarrow \boxed{\text{VGA text}}
$$

**Spectrum** — follow the arrows across the top row, then back along the bottom row.

$$
\begin{array}{ccccccc}
\boxed{\text{PDM mic}} & \longrightarrow &
\boxed{\text{PCM capture}} & \longrightarrow &
\boxed{\text{FIFO}} & \longrightarrow &
\boxed{\text{512-point FFT}} \\
&&&&&& \downarrow \\
\boxed{\text{VGA graph}} & \longleftarrow &
\boxed{\substack{\text{32 bars}\\\text{dB + frame buffer}}} & \longleftarrow &
\boxed{\substack{\text{Original / filtered}\\\text{256-band powers}}} & \longleftarrow &
\boxed{\text{Complex filter}}
\end{array}
$$

**Audio playback**

$$
\boxed{\text{PDM mic}}
\longrightarrow \boxed{\text{Separate PCM capture}}
\longrightarrow \boxed{\substack{\text{FIR / raw}\\\text{selection}}}
$$

The FFT path produces frequency-band powers, not reconstructed audio. The
separate playback path supplies the audio jack; raw mode bypasses the FIR output.
Terminal commands control filtering and source selection for both paths.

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

**CRT position:** `H_SHIFT` in [nexys_a7_main_top.v](final_project/src/top/nexys_a7_main_top.v) moves the whole picture right (default 16 px, max about 28).

## Layout

```text
final_project/
  src/                     production HDL and required memory files
  constraints/             board pin and timing constraints
  sim/                     VGA, terminal, FIR and bar-grouping tests
    fft/                   FFT regressions, vectors and waveform examples
  scripts/                 project creation and data generators
    filter_generation/     coefficients and independent DFT references
    verification/          Vivado and Windows simulation runners
  docs/                    testing guide and reference screen images
  playground/              standalone VGA experiments (not in the main build)
```

## Who wrote what

- **FFT pipeline:** Tim
- **Spectrum display and audio:** Liyue
- **Terminal and text commands:** Felipe and Beabu
- **Integration:** Felipe (various AI agents were used in integration)

## AI Attribution

### What AI did
- FFT pipeline
  - Generated Python scripts for filter generation.
  - Generation of TCL and ps1 files
  - Generation of FFT README files (Human-read and verified)
- Display and Audio
  - Built the FIR audio filter (verified independently)
- Final integration
  - Restructured the folder layout, the Vivado Tcl script, the constraints and the sim scripts.
  - Connected display, audio, FFT, and the terminal
  - Wrote the preliminary README and the slide deck.
- Terminal and VGA
  - AI wrote most of the keyboard decoder, terminal editor, command parser, and VGA text renderer from the project specifications. It also wrote the splash ROM tools and terminal testbenches and adapted the spectrum display to share the terminal’s VGA timing.

### What AI helped with
- Display and Audio
  - Built the log/linear band grouping and the log-axis labels.
  - Developed the idea of using switch to set the floor for decibel calculation.
  - Debugging.
- FFT pipeline
  - Assist in optimal module pathway (Through conversation)
  - Assist in optimizing and modularizing testbenches
  - Microphone capture and buffer logic design
  - Debugged register, wire, and buffer logic between modules
  - Wrote overly verbose sections of code in modules (think regs, wires, inputs, outputs already instantiated in other modules)
- Terminal and VGA
  - AI suggested a known-good VGA test pattern to isolate video faults and activity LEDs to check whether keyboard and UART bytes reached the FPGA.

### What is done without AI
- Display and Audio
  - The original spectrum display modules (mostly done in VGA playground)
  - Some simple verification files.
  - The design architecture and rules are set without AI.
- FFT Pipeline
  - Ideation and math of using FFT and filters for signal processing (core signal math)
  - Ideation of testbench types
  - Ideation and math for microphone input sample type (think Nyquist theorem) 
  - Core filter logic
  - Use and configuration of AMD's FFT module
- Terminal and VGA
  - Checked the Motorola CRT pinout and sync with an Arduino, selected the VGA → HDMI → composite video chain, designed the TTY-DOS splash screen, and specified text editing and command behavior.

## Verification

- FFT Pipeline
  - Designed with multiple verification variables to verify output
  - Testbenches can be run in real time, allowing us to view raw and filtered data spectrum directly
- Display and Audio
  - For FIR: A testbench generated completely by human is used to test the module. Each line of the FIR module is also examined.
  - For display: basic structure tested using visual examination on VGA playground.
  - Different AI agents were used for crosschecking.
- Terminal and VGA
  - Checked text memory, cursor movement, commands, and VGA timing in simulation. Tested the video chain one stage at a time and verified the fixes for clipped text and the missing graph border on the CRT.

- Overall integration
  - We have manually tested all the use cases.
