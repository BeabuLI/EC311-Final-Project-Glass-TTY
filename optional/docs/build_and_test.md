# Build and verification

Run commands from the repository root. See [READMEFFT](../../READMEFFT.md) for the module and signal overview and [spectrum interface](spectrum_interface.md) for integration details.

## Hardware files

The build requires all six SystemVerilog files in `rtl/`, [Nexys-4-DDR-Master.xdc](../../constraints/Nexys-4-DDR-Master.xdc), [create_project.tcl](../../scripts/create_project.tcl), and these coefficient files:

- [filter_bank0.mem](../../coefficients/filter_bank0.mem): 2 kHz low-pass.
- [filter_bank1.mem](../../coefficients/filter_bank1.mem): 2 kHz high-pass.
- [lowpass_250hz.mem](../../coefficients/lowpass_250hz.mem): 250 Hz low-pass.

SW1 up selects the 250 Hz low-pass regardless of SW0. With SW1 down, SW0 down selects the 2 kHz low-pass and SW0 up selects the 2 kHz high-pass. Selection is held for each audio frame. `frame_filter[1:0]` reports 0 for 2 kHz LP, 1 for 2 kHz HP and 2 for 250 Hz LP.

The `optional/` folder is not required for hardware builds. Testbenches, simulation vectors, generated IP, Vivado projects, bitstreams and probe files are not included in this source-only checkout.

## Create and build the project

With Vivado 2026.1 on PATH:

```powershell
vivado -mode batch -source scripts/create_project.tcl
```

Open the generated `vivado/fft_audio.xpr` and choose **Generate Bitstream**. The script recreates the configured FFT and 181-bit ILA IP for the Nexys4 DDR / Nexys A7-100T (`xc7a100tcsg324-1`). No testbench is required. The implementation top is `fft_spectrum_board`.

To select 64 bands instead of the default 32:

```powershell
vivado -mode batch -source scripts/create_project.tcl -tclargs 64
```

Supported values are 8, 16, 32, 64, 128 and 256. Changing the band count or coefficient files requires rebuilding the bitstream.

The existing optional hardware verification script can also build and check the project after creation:

```powershell
vivado -mode batch -source optional/verification/verify_project.tcl -tclargs bitstream
```

The standard flow produces `vivado/fft_audio.runs/impl_1/fft_spectrum_board.bit` and matching `debug_nets.ltx`. Load both in Hardware Manager. LD0 indicates completed frames; LD1 indicates an error. CPU RESET restarts processing. See the [ILA field mapping](spectrum_interface.md#board-validation-and-ila) for probes and trigger settings.

## Change filter responses

The [generator](../filterGeneration/generate_filters.py) uses only the Python standard library. Run it from the repository root:

```powershell
python optional/filterGeneration/generate_filters.py
# Custom JSON responses can replace any bank:
# python optional/filterGeneration/generate_filters.py --bank0 response0.json --bank1 response1.json --bank2 response2.json
python optional/filterGeneration/test_filters.py
```

Without overrides, it recreates the supplied 2 kHz LP/HP and 250 Hz LP banks. It writes all three `.mem` files and `filters.json` metadata into the root `coefficients/` folder. The existing [filters.json](../filterGeneration/filters.json) records the supplied responses. The interface guide explains [custom JSON formats](spectrum_interface.md#filter-files).

## Verification scope

The full development project passed Python coefficient tests, all six band-count configurations, a general complex response, microphone timing, stalls, overrun/reset recovery, SW1 priority and sustained real-time processing. The 2026-12-07 SW1 build met 100 MHz timing with +0.489 ns setup and +0.038 ns hold slack and zero DRC errors. These results describe the development build; a new build should be checked independently. Physical board testing remains separate.

Existing optional vector-generation and Vivado simulation scripts require the full development `tb/` folder and its memory fixtures, which are not included here. In particular, the `sim` and `all` actions of the verification script require those files; use `bitstream` for this hardware-only checkout. No simulation dependencies are needed to create or build the FPGA design.
