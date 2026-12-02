# Build and verification

Commands below run from the project root. For a simple overview, see the [READMEFFT](../READMEFFT.md).

## Configure and build

For a source-only checkout, keep `rtl/`, `constraints/`, the two `coefficients/filter_bank*.mem` files, and `scripts/create_project.tcl`. The entire `tb/` folder is optional for hardware builds. The script recreates the project and FFT/ILA IP using Vivado 2026.1. Include `tb/` and its memory fixtures only when you want the supplied simulations.

Create a fresh hardware project with:

```powershell
vivado -mode batch -source scripts/create_project.tcl
```

Then open the generated project and choose **Generate Bitstream**. If you also include [verify_project.tcl](../scripts/verify_project.tcl), `vivado -mode batch -source scripts/verify_project.tcl -tclargs bitstream` builds/checks hardware without simulation. The `sim` and `all` actions require the testbench folder.

Open [vivado/fft_audio.xpr](../vivado/fft_audio.xpr). The implementation top is `fft_spectrum_board`; the simulation top is `tb_spectrum`. Run Behavioral Simulation, then Run All, to execute the tests. Generate Bitstream builds the board wrapper and its ILA. LD0 is a frame heartbeat; LD1 indicates an error. CPU RESET restarts the data path. No external data pins are assigned: the spectrum interface stays inside the FPGA.

To select 64 bands instead of 32, run this from the project folder with Vivado on PATH:

```powershell
vivado -mode batch -source scripts/create_project.tcl -tclargs 64
vivado -mode batch -source scripts/verify_project.tcl -tclargs all
```

Supported band counts are **8, 16, 32, 64, 128 and 256**. Omit `-tclargs 64` to configure the default 32. For integration in another top-level module, set `.NUM_BANDS(64)` on `fft_audio_top` or `fft_spectrum`; the port widths stay the same. Rebuilding the bitstream is required to change this parameter.

The current build outputs [fft_spectrum_board.bit](../vivado/fft_audio.runs/impl_1/fft_spectrum_board.bit) and [debug_nets.ltx](../vivado/fft_audio.runs/impl_1/debug_nets.ltx). Use these together in Hardware Manager to inspect internal data. Older audio-loopback build files may remain in generated directories; they are not the current design.

## Change the filter responses

The [coefficient generator](../scripts/generate_filters.py) accepts custom complex responses or impulse taps in JSON. Both ROM banks contain 512 natural-order complex coefficients, each component signed Q2.16. The former real-output symmetry and 257-tap limits have been removed because the FPGA no longer reconstructs time-domain audio. See the [guide](spectrum_interface.md) for file formats and numeric limits.

```powershell
python scripts/generate_filters.py --cutoff 2000
# Or: python scripts/generate_filters.py --bank0 response0.json --bank1 response1.json
python scripts/generate_spectrum_vectors.py
python scripts/test_filters.py
vivado -mode batch -source scripts/create_project.tcl -tclargs 32
vivado -mode batch -source scripts/verify_project.tcl -tclargs all
```

Python uses only the standard library. If Python is not on PATH, this machine also has it at `C:/Users/twrig/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe`.

## Verification

Processing runs continuously on live audio: 16 kHz PCM and one 512-sample spectrum every 32 ms (31.25 updates/s), with capture buffered during computation. The FFT's **Non-Realtime** throttle setting allows gaps between PCM transfers; it is required by the current input protocol. See [real-time operation and consumer timing](spectrum_interface.md#real-time-operation-and-the-fft-throttle-setting). Run `vivado -mode batch -source scripts/verify_realtime.tcl` for the sustained input/deadline check.

For individual modules, start with the [waveform testbench guide](../tb/waveforms/README.md). Seven short examples cover the FIFO, microphone capture, complex filter, FFT IP, band aggregation, complete frontend, and board wiring. The guide includes expected values and a script that opens each waveform in Vivado.

[scripts/generate_spectrum_vectors.py](../scripts/generate_spectrum_vectors.py) computes independent floating-point DFT references. [tb/tb_spectrum.sv](../tb/tb_spectrum.sv) tests all six supported band counts, paired original/filtered powers, both switch selections, a general complex response, DC, Nyquist rejection, silence, impulses, mixed tones, full-scale and off-bin signals, input gaps, output stalls, metadata, modeled microphone capture, and overrun/reset behavior. `PASS tb_spectrum` marks completion. The old generator entry point redirects to the spectrum generator.

Use `sim` or `bitstream` instead of `all` for a single verification step. Timing, utilization, I/O and DRC reports are in [vivado/reports/](../vivado/reports). Physical board operation must still be checked on hardware.

Validated on 2026-12-01 across the band-count matrix and focused regression: all six supported counts and the custom complex response passed, covering 4,288 paired band values against independent DFT references. The 256-band test also checked 4,096 complex FFT values, observing at most eight counts of component error. Microphone timing, SW0 selection, held output data, capture overrun and reset recovery passed; all five Python tests passed. The default 32-band board build met 100 MHz timing with +0.947 ns setup and +0.035 ns hold slack, passed its debug bus-skew constraints, and generated a bitstream with zero DRC errors. Remaining DRC warnings concern DSP pipelining and generated debug-hub LUT/unused-net checks. Physical hardware remains untested.
