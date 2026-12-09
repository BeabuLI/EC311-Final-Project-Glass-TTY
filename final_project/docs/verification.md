# Testing and waveform guide

**Navigation:** [Setup](#setup) · [Windows runner](#windows-direct-xsim-runner) · [FFT checks](#fft-checks) · [Other tests](#terminal-display-fir-and-grouping-tests) · [Results and limits](#verification-status-and-limitations) · [Waveforms](#waveform-examples)

All benches target the current modules in [src/](../src/). Do not add a separate
reference RTL tree.
Run commands below from `final_project/` with Vivado 2026.1 on PATH.

## Setup

Follow [BUILD.md](../BUILD.md#create-the-project) to create the integrated project
and generate the real FFT IP. Simulation sources and memory fixtures are registered
automatically. Run all commands below from `final_project/`.
## Windows direct XSim runner

After creating the project, the tested PowerShell path runs all three regressions
and seven numerically checked examples against the current RTL and real FFT model:

```powershell
.\scripts\verification\run_tests.ps1
# One test only:
.\scripts\verification\run_tests.ps1 -Tests pcm_fifo_tb
# If Vivado is not on PATH, supply its bin directory via -VivadoBin.
```

It honors the same `GLASS_TTY_BUILD_DIR` override (or `-BuildDirectory`) and keeps
all compiler outputs, snapshots, and logs in the generated project's `direct_sim/`.
It requires an explicit pass marker and checks every tool exit code. This bypasses Vivado's generated batch launcher and can be used if project-based simulation launch fails. The Tcl routes below remain useful
for project-based execution and interactive waveform viewing.

## FFT checks

```powershell
# All six band counts, custom complex response, microphone, timing and overflow
vivado -mode batch -source scripts/verification/verify_project.tcl -tclargs sim
# Optional focused 256-band rerun
vivado -mode batch -source scripts/verification/verify_project.tcl -tclargs sim retest256
# Eight continuous microphone frames and deadline/FIFO checks
vivado -mode batch -source scripts/verification/verify_realtime.tcl
# Bass override, all filter-control combinations and output stalls
vivado -mode batch -source scripts/verification/verify_sw1.tcl
# All seven module examples, with numerical result checks
vivado -mode batch -source scripts/verification/verify_module_waveforms.tcl -tclargs all
# Open just one example interactively
vivado -mode gui -source scripts/verification/show_module.tcl -tclargs pcm_fifo
```

The SW1 test retains its original filename but drives the frontend's logical
`sw_highpass` / `sw_lowpass250` inputs. In the integrated board, terminal commands
`lp`, `hp`, and `bass` drive those controls; physical SW1 does not select bass.

| Test | Coverage |
| --- | --- |
| [tb_spectrum.sv](../sim/fft/tb_spectrum.sv) | 8/16/32/64/128/256 bands; independent DFT powers; every complex FFT component at 256 bands; DC suppression/Nyquist exclusion; custom complex response; frame metadata, stalls, capture timing and overflow/reset |
| [tb_realtime.sv](../sim/fft/tb_realtime.sv) | Eight uninterrupted modeled PDM frames; 16 kHz sample cadence; ordered band outputs; 32 ms frame cadence; 2 ms post-input deadline and bounded FIFO occupancy |
| [tb_sw1_filter.sv](../sim/fft/tb_sw1_filter.sv) | LP2k/HP2k/LP250 selection, bass priority, frame-latched mode and stalled-output stability |
| [Waveform examples](#waveform-examples) | FIFO, capture, complex filter, real FFT IP, spectrum core, complete microphone frontend and integrated board wiring/reset |

These simulations use the generated AMD FFT model, not a stub. Full-frontend
benches shorten warmup and use a 4 MHz stress clock with divider one to retain
2 MHz PDM and 16 kHz PCM. The capture test separately checks the actual 100 MHz
clock/divider timing. Hardware defaults are not changed.

A waveform bench reaching `done` is not itself evidence of numerical correctness:
use `verify_module_waveforms.tcl` for the associated checks. A regression passes
only if its `passed` flag is one; runners raise an error otherwise.

## Terminal, display, FIR and grouping tests

These runners require Bash and Icarus Verilog; WSL is a suitable Windows option.

```bash
./sim/run_all.sh             # VGA, terminal, bar-grouping and basic FIR tests
./sim/run_tb_vga.sh          # sync/line/frame timing and text pixels
./sim/run_tb_kbd.sh          # keyboard/UART editing and terminal commands
./sim/run_tb_log_bands.sh    # linear/log bin sums, stalls and mode changes
./sim/run_tb_fir_simple.sh   # prints actual/expected constant and 8 kHz responses
./sim/run_tb_main.sh         # renders screen captures to /tmp/f_*.ppm
```

The top-level terminal/display benches use `LIVE_SPECTRUM=0` and fake bars.
They do not replace the live-FFT tests above. The basic FIR bench prints values
for comparison rather than issuing a numerical pass/fail assertion.

## Coefficient tests and expected data

```powershell
python -m unittest scripts.filter_generation.test_filters
```

Regeneration commands are in [BUILD.md](../BUILD.md#regenerate-data-files).
The independent DFT keeps all 512 complex FFT components for comparison, but
excludes DC from expected powers, matching the production design. Its absolute
error bounds are retained. Regenerate references after coefficient changes.
## Verification status and limitations

All ten FFT simulations and the five Python coefficient tests passed using the
real FFT model and direct XSim execution. The sustained-input test completed eight
frames with a peak FIFO occupancy of 21/512 and maximum post-input latency of
1.35525 ms against a 2 ms limit. This does not establish implementation timing
closure or replace physical-board testing.

The existing screen PNGs predate the narrower graph. The screen-capture bench's
last capture still toggles SW15, although the `full` command controls full-screen
mode; that capture is not evidence of full-screen operation. The audio instance's
`x32` comment is stale: `GAIN_SHIFT(2)` actually gives x4 gain.

## Waveform examples

These small behavioral simulations are for seeing each stage work. Each bench has a `phase` marker, expected-value comments, a `done` signal, and `$finish`. The RTL modules and hardware parameters are unchanged. The original [full regression](../sim/fft/tb_spectrum.sv) is retained.

### Open an example in Vivado

Open [the project](../vivado_project/glass_tty.xpr). In Vivado's Tcl Console, from the project root, run:

```tcl
set waveform_module pcm_fifo
source scripts/verification/show_module.tcl
```

Run these commands from the `final_project/` folder. Change `waveform_module` to any module in the table below, then source the script again. It selects the testbench, compiles, adds its signals, runs to completion, and leaves the waveform open. Signed samples/components use signed decimal; powers and indices use unsigned decimal. Press **Zoom Fit** if needed. Saved wave layouts are in [vivado_project/waveforms/](../vivado_project/waveforms/).

Alternatively, from PowerShell with Vivado on PATH:

```powershell
vivado -mode gui -source scripts/verification/show_module.tcl -tclargs fft_spectrum
```

You can also select a bench under **Simulation Sources → Set as Top**, run **Behavioral Simulation**, add the bench signals to the wave, and enter `run all`. Clear the simulation `RETEST_256` generic in Simulation Settings when selecting an example manually. The helper script handles this automatically. A simulation opening at **0 ps** has not run yet.

| Module selection | Bench | Simulation length | What it shows |
|---|---|---|---|
| `pcm_fifo` | [pcm_fifo_tb.sv](../sim/fft/waveforms/pcm_fifo_tb.sv) | 280 ns | Three writes, ordered reads, simultaneous push/pop, empty read, reset with unread data |
| `pdm_capture` | [pdm_capture_tb.sv](../sim/fft/waveforms/pdm_capture_tb.sv) | 2.30018 ms | Balanced, all-one and all-zero PDM; CIC settling; PCM timing and reset |
| `frequency_bin_filter` | [frequency_bin_filter_tb.sv](../sim/fft/waveforms/frequency_bin_filter_tb.sv) | 240 ns | Unity/complex coefficients, frame-held bank selection, stalls and saturation |
| `fft_forward` | [fft_forward_tb.sv](../sim/fft/waveforms/fft_forward_tb.sv) | 113.640 us | Impulse and 1 kHz cosine through the actual generated FFT IP |
| `fft_spectrum` | [fft_spectrum_tb.sv](../sim/fft/waveforms/fft_spectrum_tb.sv) | 114.575 us | Two-tone PCM, 32 paired powers, low/high-pass selection and output stall |
| `fft_audio_top` | [fft_audio_top_tb.sv](../sim/fft/waveforms/fft_audio_top_tb.sv) | 65.496875 ms | Modeled PDM microphone through the complete frontend; switch changes mid-frame |
| `nexys_a7_main_top` | [nexys_a7_main_top_tb.sv](../sim/fft/waveforms/nexys_a7_main_top_tb.sv) | 6.2 us | Actual integrated top: 2 MHz microphone clock, reset, channel select and default muted playback |

These are simulated times. The microphone frontend example takes substantially longer to run than the individual arithmetic examples. Start with `pcm_fifo`, then `frequency_bin_filter`, `fft_forward`, `fft_spectrum`, `pdm_capture`, and `fft_audio_top`.

### What to look for

#### FIFO

Watch `push`, `pop`, `data_in`, `data_out`, `count`, `empty`, and `phase`. The accepted read sequence is **10, 20, 30, 40**. `read_history` preserves these four values, packed as hexadecimal `000a0014001e0028`. `count` stays at two during the simultaneous read/write. Ignore `data_out` while `empty=1`; the RAM is not erased by reset. The example does not fill all 512 entries; capture overflow is covered by the existing full regression.

#### Microphone capture

Watch `mic_clk`, `mic_data`, `sample_tick`, `pcm_valid`, `pcm_sample`, and `phase`. At the actual 100 MHz system clock, `mic_clk` has a **500 ns period** and `pcm_valid` pulses every **62.5 us**. Zoom to microseconds for individual PDM bits and milliseconds for the PCM envelope. Plot `pcm_sample` as an analog waveform if desired.

The phases are balanced PDM (0), all ones (1), all zeros (2), balanced again (3), then reset/restart (4). After the CIC settles, the stored levels are **+30517**, **-30518**, and approximately **0**. Transitions take several PCM samples to settle. Startup is shortened to four samples using an existing parameter; the microphone and PCM clock rates stay unchanged.

#### Complex filter

Watch `input_real`, `input_imag`, `output_real`, `output_imag`, the `original_*` sideband, valid/ready/last, and `phase`. Only accept a value when **valid and ready are both 1** on a rising clock edge.

The [unity fixture](../sim/fft/waveforms/demo_unity.mem) contains `H0=1`; the [rotation fixture](../sim/fft/waveforms/demo_rotate.mem) contains `H1=j`. These are simulation-only ROMs; the production low/high-pass coefficients are untouched. For this isolated arithmetic example, frames are shortened to two beats using `in_last`; the complete FFT still uses 512 bins per frame.

- Frame 0 outputs `1000+j200`, then `-1000-j200`. Changing the switch on its second input does not change its selected bank.
- Frame 1 outputs **-200+j1000**, since `j*(1000+j200)=-200+j1000`.
- The last input has imaginary value **-33554432**. Rotation would produce real **+33554432**, so the output saturates to **+33554431**.
- Phase 3 blocks the consumer for 80 ns. The pending filtered value, original value, and last flag hold until `out_ready` returns.

#### Forward FFT IP

Watch `input_sample`, input valid/ready/last, `bin_index`, `fft_real`, `fft_imag`, and output valid/ready/last. Phase 1 sends a 1024-count impulse at sample zero: every output bin is **1024+j0**. Phase 2 sends a 1000-count, 1 kHz cosine: peaks appear at **bin 32** and its negative-frequency partner **bin 480**, with real components approximately **256000** and small numerical error from integer samples and FFT arithmetic. The FFT is unscaled. Snapshot registers preserve both impulse endpoints and the two cosine peaks.

The input loop supplies the 512 required samples and respects ready/valid. It sends samples as fast as the IP accepts them; the sample values still represent a 16 kHz signal.

#### PCM to spectrum

Watch `pcm_in`, `pcm_in_valid`, `pcm_in_ready`, `band_index`, `original_power`, `filtered_power`, `band_valid`, `band_ready`, `frame_id`, `frame_filter`, and `frame_last`. There are **32 output transfers per frame**, indices 0–31; `frame_last` accompanies index 31. Data is meaningful with `band_valid=1`, and transfers only when `band_ready=1` too.

Both input frames contain **1 kHz + 3 kHz**, each at amplitude 4000. With the supplied default 2 kHz filter banks, the 1 kHz tone is in **band 4** and the 3 kHz tone in **band 12**. The unnormalized original power is approximately **1.05e12 per tone**. Frame 0 selects low-pass: band 4 remains strong and band 12 is suppressed. Frame 1 selects high-pass: the reverse happens. The `lp_*`, `hp_*`, and `raw_*` snapshot registers preserve these results. A 200 ns output stall shows that powers, index and metadata remain stable.

For deeper inspection, expand `dut` in Scopes: `fft_data`/`fft_valid`, `filtered_data`/`filtered_valid`, `power_index`, `raw_power_sample`, `filt_power_sample`, and `raw_sum`/`filt_sum` show the internal stages. The [integration guide](../specs.md#spectrum-stream-interface) describes power scaling and band boundaries. If you replace the production responses, the expected low/high-pass behavior here must be updated.

#### Complete microphone frontend

Watch `mic_data`, `mic_clk`, `captured_pcm`, `captured_valid`, `fifo_count`, both power buses, output metadata, `sw_highpass`, and `data_error`. This uses a first-order PDM model of a **1 kHz sine**. The accelerated simulation uses a 4 MHz system clock and the existing divider parameter of one, preserving 2 MHz PDM and 16 kHz PCM; hardware defaults remain 100 MHz and divider 25. The capture-only example separately exercises those hardware clock settings.

The switch rises at about **16 ms**, halfway through the first frame. Frame 0 remains low-pass; frame 1 becomes high-pass. At about 32 ms and 65 ms, zoom into the short bursts of band transfers. `lp_1khz` remains strong while `hp_1khz` is suppressed. The final reset clears the frame ID and restarts capture. `data_error` should remain zero.

#### Integrated board top

The smoke test instantiates the current integrated board top with live FFT enabled, bypassing the boot splash/chime only in simulation. It checks the 2 MHz microphone clock, low channel-select output, capture reset/release through BTNC, and muted playback by default. It finishes before a complete microphone frame; use the frontend example for spectrum data and the existing terminal bench for command parsing.

Use the Windows runner or the Tcl waveform-check command above for numerical verification; reaching `done` alone is not a pass.
