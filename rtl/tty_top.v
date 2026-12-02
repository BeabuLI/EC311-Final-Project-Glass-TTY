`timescale 1ns / 1ps
`default_nettype none

// End-to-end TTY test:
//   USB-UART RX  →  terminal text RAM  →  font  →  NTSC timing  →  DAC codes
//
// Keyboard path for this test = USB-UART bridge (FTDI / board USB-UART).
// True USB HID host is out of scope for the test.
module tty_top #(
    parameter CLK_HZ = 27_000_000,
    parameter BAUD   = 115200,
    // NTSC line timing — defaults are ~27 MHz (Lushay). Basys3 wrapper overrides for 100 MHz.
    parameter CYCLES_PER_LINE    = 1718,
    parameter CYCLES_HSYNC       = 128,
    parameter CYCLES_BACK_PORCH  = 120,
    parameter CYCLES_FRONT_PORCH = 41,
    // Shrink fine pixel counter so ~320 text pixels fill the active line.
    parameter PIXEL_SHIFT        = 2
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       uart_rx,
    output wire [7:0] dac_code,
    output wire       dac_r270,
    output wire       dac_r330,
    output wire       dac_r470,
    output wire [5:0] cursor_col,
    output wire [4:0] cursor_row,
    output wire       active_video
);
    wire [7:0] rx_data;
    wire       rx_valid;

    uart_rx #(
        .CLK_HZ(CLK_HZ),
        .BAUD  (BAUD)
    ) u_uart (
        .clk  (clk),
        .rst  (rst),
        .rx   (uart_rx),
        .data (rx_data),
        .valid(rx_valid)
    );

    wire [9:0]  x, y;
    wire        hsync, vsync, hblank, vblank, active;
    wire [11:0] line_cycle;

    ntsc_timing #(
        .CYCLES_PER_LINE   (CYCLES_PER_LINE),
        .CYCLES_HSYNC      (CYCLES_HSYNC),
        .CYCLES_BACK_PORCH (CYCLES_BACK_PORCH),
        .CYCLES_FRONT_PORCH(CYCLES_FRONT_PORCH)
    ) u_ntsc (
        .clk       (clk),
        .rst       (rst),
        .x         (x),
        .y         (y),
        .hsync     (hsync),
        .vsync     (vsync),
        .hblank    (hblank),
        .vblank    (vblank),
        .active    (active),
        .line_cycle(line_cycle)
    );

    assign active_video = active;

    wire [5:0] col;
    wire [4:0] row;
    wire [7:0] ch;
    wire       pixel_on;

    wire [9:0] screen_x = x >> PIXEL_SHIFT;

    terminal u_term (
        .clk       (clk),
        .rst       (rst),
        .rx_data   (rx_data),
        .rx_valid  (rx_valid),
        .rd_col    (col),
        .rd_row    (row),
        .rd_char   (ch),
        .cursor_col(cursor_col),
        .cursor_row(cursor_row)
    );

    text_pixel u_pix (
        .clk     (clk),
        .x       (screen_x),
        .y       (y),
        .active  (active),
        .char_q  (ch),
        .col     (col),
        .row     (row),
        .pixel_on(pixel_on)
    );

    composite_dac u_dac (
        .hsync   (hsync),
        .vsync   (vsync),
        .hblank  (hblank),
        .vblank  (vblank),
        .pixel_on(pixel_on),
        .dac_code(dac_code),
        .r270    (dac_r270),
        .r330    (dac_r330),
        .r470    (dac_r470)
    );
endmodule

`default_nettype wire
