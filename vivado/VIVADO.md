# Vivado setup — Nexys A7

Part: **`xc7a100tcsg324-1`** (A7-100T) or **`xc7a50tcsg324-1`** (A7-50T)

**Integrated TTY + graph + Tim FFT (this branch): use `create_project_main.tcl`.**  
Top must be **`nexys_a7_main_top`** (not `nexys_a7_top`). Constraints: `nexys_a7_main.xdc`.

Composite-only / VGA-only tops are documented below for older flows.

## 1. Create project

### Tcl

```tcl
cd /ABS/PATH/TO/repo/tty_test/vivado
# optional for 50T:
#   (edit create_project.tcl part_name to xc7a50tcsg324-1)
source create_project.tcl
```

### GUI

1. New RTL project → part **xc7a100tcsg324-1** (or 50T)  
2. Add all `tty_test/rtl/*.v` **except** `basys3_top.v`, plus `font8x8.hex`  
3. Add constraint `nexys_a7_tty.xdc`  
4. Set top = **`nexys_a7_top`**  
5. `font8x8.hex` → Type = **Memory Initialization Files**

## 2. Build & program

Synthesis → Implementation → Generate Bitstream →  
USB to **PROG** port → Hardware Manager → Program Device

## 3. Wire composite (resistor DAC)

| Signal | Pmod JB | Resistor |
|--------|---------|----------|
| `dac_r270` | JB1 (D14) | 270 Ω |
| `dac_r330` | JB2 (F16) | 330 Ω |
| `dac_r470` | JB3 (G16) | 470 Ω |

Join resistor far ends → **RCA center**; shield → **GND**.  
Parallel DAC (optional): `dac_code[7:0]` on **JA**.

## 4. Type from the PC

Nexys USB-UART is on the same USB as programming:

- Serial port @ **115200 8N1**  
- FPGA RX pin is Digilent’s **`UART_TXD_IN` (C4)** — already wired in the XDC  

Reset: **CPU_RESET** button or hold **BTNC**.

## Pin cheat sheet

| Port | Pin | Notes |
|------|-----|--------|
| `CLK100MHZ` | E3 | 100 MHz |
| `CPU_RESETN` | C12 | active low |
| `BTNC` | N17 | center |
| `UART_TXD_IN` | C4 | PC → FPGA |
| `dac_code[7:0]` | JA | optional DAC bus |
| `dac_r270/330/470` | JB1–3 | resistor DAC |
| `LED[15:0]` | LEDs | cursor debug |

## Alt: VGA output (VGA→HDMI adapter → HDMI2AV box → CRT)

640×480@60 instead of 240p NTSC. Same UART/terminal/font.

1. `cd tty_test/vivado && vivado -mode batch -source create_project_vga.tcl`
   → `tty_test_nexys_a7_vga/tty_test_nexys_a7_vga.xpr` (open it in Vivado)
2. Or by hand: add `rtl/nexys_a7_vga_top.v`, top = **`nexys_a7_vga_top`**, use `nexys_a7_vga.xdc` only
3. VGA → *powered* VGA-in/HDMI-out adapter → HDMI2AV (NTSC) → CRT yellow RCA

Sim: `./tty_test/sim/run_tb_vga.sh` → expect `PASS vga: ...`
If the box rejects 640×480, fall back to the JB resistor DAC top.

## Main build (create_project_main.tcl) — terminal + graph + boot splash

1. Vivado Tcl console: `cd <repo>/vivado` then `source create_project_main.tcl`
2. Generate Bitstream → Hardware Manager → Program Device

**Boot:** splash image (`rtl/splash.hex`) for 8 s after every programming / power-up,
plus a four-note ascending chime on the mono audio jack (`AUD_PWM`/`AUD_SD`, 3.5 mm).
CPU_RESET doesn't replay either. Keys typed during the splash are ignored.
Set `SPLASH_FRAMES` in `rtl/nexys_a7_vga_top.v` to change the duration (60 frames/s).
To change the image: 640×480 PNG → `python tools/make_splash.py in.png rtl/splash.hex`
(content must fit x 72–567, y 132–371).

**Typing** (USB keyboard in the USB HOST port, or PuTTY @ 115200):
- 32×20 characters. Typing in the middle of a line inserts (text shifts right).
- Backspace deletes and pulls the line left; at column 0 it goes up to the end of the line above.
- Arrow keys move the cursor.

**Commands** (alone on a line, starting at column 0, then Enter):
| Command | Does |
|---|---|
| `clear` | wipe screen, cursor home |
| `graph` | spectrum window in the bottom 3/4; text limited to 4 lines |
| Ctrl+F | close the graph window |
| `full` / `win` | full-screen spectrum / back to windowed graph |
| `lp` / `hp` | Tim filter bank0 (LP) / bank1 (HP) — replaces SW0 |
| `raw` / `filt` | show `original_power` / `filtered_power` bars |
| `log` / `lin` | quarter-octave bars (31 Hz–8 kHz, 4 bars per octave, each bar its own rainbow color from `color_gen`) / linear 250 Hz bars (red) |
| `sound` / `mute` | mic playback on the audio jack on/off (FIR bank follows `lp`/`hp`, raw vs filtered follows `raw`/`filt`) |
| `xaviersobased` | prints `yuuuh` below |

Defaults: LP bank, filtered powers, windowed graph. SW0/SW15 pins are unused.
LED6 = HP selected, LED8 = mic playback on, LED11 = log view, LED7 = showing filtered, LED14 = graph window, LED15 = full.
LED12 toggles per keyboard byte, LED13 per UART byte.

**CRT position:** if the left (or right) edge is clipped, change `H_SHIFT` in `rtl/nexys_a7_main_top.v`
(default 16 px right; keep it under ~28 or the right edge clips). It moves text, graph and splash together.

Sims: `sim/tb_kbd.v` (editing + commands), `sim/tb_main.v` (renders frames), `sim/run_tb_vga.sh`.
