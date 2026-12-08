# Glass TTY: build spec

How to build, program and test the Glass TTY on the Nexys A7-100T. For what's in the design and how to use it (files, commands, switches, LEDs, pins), see [`specs.md`](specs.md).

## 1. Create the project

In the **Vivado Tcl console**, run:

```tcl
source <path>/final_project/scripts/create_project.tcl
```

Replace `<path>` with where the repo is on your computer. The script works from any folder, because it finds `final_project/` from its own location. It:

1. creates `final_project/vivado_project/glass_tty.xpr` (and replaces it if it already exists);
2. adds every `.v` and `.sv` file in the folders under `src/` automatically, so a new file in `src/<block>/` needs no change to the script;
3. adds the memory files in `src/mem/` (`*.hex`, `*.mem`) as Memory Initialization Files, so `$readmemh` finds them by file name;
4. adds the constraints file;
5. creates and generates Tim's FFT IP;
6. sets the top module.

The part, top module, constraints file and FFT IP settings are listed in [`specs.md`](specs.md).

When it finishes, it prints `Project ready: …/glass_tty.xpr (top: nexys_a7_main_top)`.

`playground/` and `sim/` are not part of the build.

**Batch mode** (no GUI), from the `final_project` folder:

```bash
vivado -mode batch -source scripts/create_project.tcl
```

## 2. Build the bitstream

**GUI:** Flow Navigator › **Generate Bitstream**. This runs synthesis and implementation first.

**Tcl console**, after step 1:

```tcl
launch_runs synth_1 -jobs 4
wait_on_run synth_1
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
```

The bitstream is written to:

```
final_project/vivado_project/glass_tty.runs/impl_1/nexys_a7_main_top.bit
```

To reopen the project later without recreating it:

```tcl
open_project <path>/final_project/vivado_project/glass_tty.xpr
```

## 3. Program the board

Connect the board's **PROG** USB port to your computer, then turn it on.

**GUI:** **Open Hardware Manager** › **Open Target** › **Auto Connect** › **Program Device**, and choose the `.bit` file above.

**Tcl console:**

```tcl
open_hw_manager
connect_hw_server
open_hw_target
set dev [lindex [get_hw_devices] 0]
set_property PROGRAM.FILE {<path>/final_project/vivado_project/glass_tty.runs/impl_1/nexys_a7_main_top.bit} $dev
program_hw_devices $dev
```

## 4. Use it

After programming, the splash and chime play for 8 s, then the terminal appears. Type `graph` and press Enter to open the spectrum. All commands, switches and LEDs are in [`specs.md`](specs.md).

## 5. Simulation tests (Icarus Verilog)

Run these from the `final_project` folder:

```bash
./sim/run_all.sh             # all of the self-checking tests below
./sim/run_tb_vga.sh          # VGA timing + terminal text       -> PASS vga
./sim/run_tb_kbd.sh          # editing + every terminal command -> PASS kbd
./sim/run_tb_log_bands.sh    # log_bands lin/log sums           -> PASS log_bands
./sim/run_tb_fir_simple.sh   # FIR lp/hp: constant + 8 kHz      -> Test 1..3 values
./sim/run_tb_main.sh         # renders screen frames to /tmp/f_*.ppm
python3 -m unittest scripts.filter_generation.test_filters   # Tim's filter checks
```

The simulations set `LIVE_SPECTRUM=0` and use fake bars, because the Xilinx FFT IP exists only in Vivado.

## 6. Regenerate data files (only when they change)

```bash
python3 scripts/filter_generation/generate_filters.py     # src/mem/filter_bank0/1.mem (2 kHz lp/hp), lowpass_250hz.mem (bass)
python3 scripts/make_fir.py                               # src/mem/fir_lp/hp/bass.mem from the banks
python3 scripts/make_splash.py in.png src/mem/splash.hex  # 640x480 PNG; content in x 72-567, y 132-371
```

`make_splash.py` needs Pillow (`pip install pillow`). The project uses the files in `src/mem/` where they are, without copying them, so after regenerating one, just build again (step 2). Run step 1 again only when you add a new file.
