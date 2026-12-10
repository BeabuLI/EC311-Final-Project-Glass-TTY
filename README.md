# TTY test — UART keyboard → text → NTSC → DAC

Minimal FPGA test for the CRT composite project.

# Video Link
https://youtu.be/rkn2PcF931s

## What this proves

1. Bytes from a **USB–UART** keyboard/PC path are received  
2. A **40×25** text buffer + cursor updates  
3. Glyphs are scanned with **progressive NTSC timing**  
4. Sync / blank / white levels are driven as **DAC codes** (and optional resistor pins)

```
[USB-UART] --rx--> uart_rx --> terminal (text RAM)
                                   |
                              font_rom (8x8)
                                   |
                            ntsc_timing (240p)
                                   |
                            composite_dac --> external DAC / RCA
```

## Technique sources

| Piece | Borrowed from |
|---|---|
| Progressive NTSC counters + resistor levels | [agg23/fpga-compositevideo](https://github.com/agg23/fpga-compositevideo), [Lushay composite](https://learn.lushaylabs.com/tang-nano-9k-composite-video/) |
| UART RX mid-bit sample FSM | [Lushay uart.v](https://github.com/lushaylabs/tangnano9k-series-examples/tree/master/uart) |
| Char cell → font → pixels | [Lushay screen_text](https://github.com/lushaylabs/tangnano9k-series-examples/tree/master/screen_text) + Apple‑1 VT *idea* (not gate-level clone) |

## Keyboard = USB-UART (not USB HID)

FPGA boards almost never speak USB keyboard HID without a host stack. For this test, plug:

- board USB-UART, or  
- FTDI / CP2102 breakout → FPGA `uart_rx`

Type in a serial terminal at **115200 8N1**. That *is* the keyboard path for the demo.

## DAC hookup

| Port | Use |
|---|---|
| `dac_code[7:0]` | Parallel value into your composite DAC (0=sync, ~76=blank/black, 255=white) |
| `dac_r270/330/470` | Optional Lushay-style resistor ladder if you are not using an IC DAC yet |

Wire DAC analog out → RCA center; GND → shield.

## Clock

Default RTL assumes **~27 MHz** (`CYCLES_PER_LINE=1718`). If your board clock is 100 MHz, either:

- PLL / divide down to ~27 MHz, or  
- retune `CYCLES_*` in `ntsc_timing` / `tty_top`

`CLK_HZ` / `BAUD` on `uart_rx` must match the real clock.

## Simulate

```bash
chmod +x tty_test/sim/run_tb.sh
./tty_test/sim/run_tb.sh
```

Expect: `PASS tty_test: UART->text RAM->NTSC DAC path ok ...`

## Files

```
tty_test/
  rtl/
    tty_top.v          top
    uart_rx.v          serial RX
    terminal.v         40x25 + cursor
    font_rom.v         $readmemh font8x8.hex
    font8x8.hex        ASCII 32-127 glyphs
    text_pixel.v       rasterize cells
    ntsc_timing.v      240p NTSC
    composite_dac.v    levels
  sim/
    tb_tty.v           self-check
    run_tb.sh
```

## Vivado / Nexys A7

Board files are under `vivado/`:

- Top: `rtl/nexys_a7_top.v`
- XDC: `vivado/nexys_a7_tty.xdc`
- Steps: `vivado/VIVADO.md`
- Or: `cd vivado && source create_project.tcl` in Vivado

## Out of scope (on purpose)

USB HID host, colorburst/green chroma, soft CPU, scrolling history.

## VGA variant

`rtl/nexys_a7_vga_top.v` + `vivado/nexys_a7_vga.xdc`: 640×480@60 VGA out for a
VGA→HDMI→composite converter chain. See `vivado/VIVADO.md`.
