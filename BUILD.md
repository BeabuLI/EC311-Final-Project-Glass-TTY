# Build and program Glass TTY

**Navigation:** [Prerequisites](#prerequisites) · [Create the project](#create-the-project) ·
[Build the bitstream](#build-the-bitstream) · [Program the board](#program-the-board) ·
[Regenerate data](#regenerate-data-files)

See the [README](../README.md) for operation, [specs.md](specs.md) for technical
details, and [verification.md](docs/verification.md) for all simulation commands.
**Unless noted otherwise, run commands from `final_project/`.**

## Prerequisites

- AMD Vivado 2026.1 with Artix-7 device support; the target is Nexys A7-100T,
  `xc7a100tcsg324-1`.
- A board and USB programming connection for hardware programming; simulation
  does not require a connected board.
- Python 3 only for data generation or coefficient tests. The standard library
  is sufficient except that splash-image regeneration requires Pillow.
- Bash and Icarus Verilog (`iverilog`/`vvp`) only for the shell-based tests.
  The Windows PowerShell/XSim runner uses the Vivado installation instead.

Production `.mem` and `.hex` files are already supplied, so Python is not needed
just to create and build the Vivado project.

## Create the project

```powershell
vivado -mode batch -source scripts/create_project.tcl
```

Or, in Vivado's Tcl console, use the script's absolute path:

```tcl
source {<repo>/final_project/scripts/create_project.tcl}
```

The script resolves input paths relative to itself. It creates
`vivado_project/glass_tty.xpr` (replacing an existing generated project), adds all
production `.v`/`.sv` sources and required memories, loads the integrated XDC,
and generates the configured FFT IP. It sets `nexys_a7_main_top` as the hardware
top and `tb_spectrum` as the default simulation top.

The testbenches and fixtures are added only to Simulation Sources; they are not
synthesized. The standalone playground is excluded from the main project.

To reopen an existing project without recreating it:

```tcl
open_project {<repo>/final_project/vivado_project/glass_tty.xpr}
```

All tools default to `vivado_project/`. An optional `GLASS_TTY_BUILD_DIR`
environment variable can select a short absolute build path; use forward slashes
and set the same value for creation and verification. Leave it unset for the
normal layout. Do not change the supplied FFT IP settings independently of the RTL.

## Build the bitstream

In the GUI, select **Generate Bitstream**. Or, with the project open:

```tcl
launch_runs synth_1 -jobs 4
wait_on_run synth_1
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
```

For the scripted build with timing/DRC reports:

```powershell
vivado -mode batch -source scripts/verification/verify_project.tcl -tclargs bitstream
```

Default output:

```text
vivado_project/glass_tty.runs/impl_1/nexys_a7_main_top.bit
```

The scripted runner writes reports under `vivado_project/reports/`. Building a
bitstream does not program the board. Simulation success alone does not establish
implementation timing closure.

## Program the board

Connect the board's **PROG** USB port and turn the board on. In Vivado, choose
**Open Hardware Manager → Open Target → Auto Connect → Program Device** and select
the generated bitstream.

Equivalent Tcl, for one connected target device:

```tcl
open_hw_manager
connect_hw_server
open_hw_target
set dev [lindex [get_hw_devices] 0]
set_property PROGRAM.FILE {<repo>/final_project/vivado_project/glass_tty.runs/impl_1/nexys_a7_main_top.bit} $dev
program_hw_devices $dev
```

After the eight-second splash/chime, type `graph` and press Enter.
See the [operating instructions](../README.md#using-it) for all commands, switches,
LEDs, and keyboard/serial connections.

## Regenerate data files

Only regenerate files when changing their inputs or filter configuration.

```powershell
# Default 2 kHz low/high-pass and 250 Hz bass banks -> src/mem/
python scripts/filter_generation/generate_filters.py
# Custom responses (JSON formats are documented in specs.md):
# python scripts/filter_generation/generate_filters.py --bank0 response0.json --bank1 response1.json --bank2 response2.json

# Independent FFT stimulus, expected powers/components and tolerances -> sim/fft/vectors/
python scripts/filter_generation/generate_spectrum_vectors.py

# Time-domain FIR taps from the production banks -> src/mem/fir_lp.mem, fir_hp.mem, fir_bass.mem
python scripts/make_fir.py

# A 640x480 image -> packed splash ROM; requires Pillow
python scripts/make_splash.py in.png src/mem/splash.hex
```

The spectrum coefficient generator writes all three banks and filter metadata to
`src/mem/` by default. The reference-vector generator reads those banks and changes
only `sim/fft/vectors/`; it suppresses DC in expected powers, not in the raw FFT
component references. Preserve the supplied font data in `src/mem/font8x8.hex`.

For splash generation, the content box is x=72–567 and y=132–371. Install Pillow
with `python -m pip install Pillow` if needed.

See [filter formats and audio-path limits](specs.md#filter-responses) before using
arbitrary complex or long responses. The playback FIR is not a general replacement
for the FFT-domain filter. After changing production memories, regenerate the
relevant references, run [verification](docs/verification.md), and rebuild the
bitstream. Rerun project creation when adding source or memory files.
