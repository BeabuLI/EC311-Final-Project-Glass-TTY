`timescale 1ns / 1ps
`default_nettype none

// Board wrapper for Digilent Nexys A7 (100T or 50T), 100 MHz.
// Top-level ports must match vivado/nexys_a7_tty.xdc.
module nexys_a7_top (
    input  wire        CLK100MHZ,   // E3
    input  wire        CPU_RESETN,  // C12 active-low CPU reset
    input  wire        BTNC,        // N17 center button (also reset while held)
    input  wire        UART_TXD_IN, // C4  USB-UART → FPGA (this is our RX)
    output wire [7:0]  dac_code,    // JA → parallel DAC (optional)
    output wire        dac_r270,    // JB1 → 270Ω
    output wire        dac_r330,    // JB2 → 330Ω
    output wire        dac_r470,    // JB3 → 470Ω → RCA center
    output wire [15:0] LED
);
    // Either CPU reset (active low) or center button (active high) holds design in reset.
    wire rst = ~CPU_RESETN | BTNC;

    wire [5:0] cursor_col;
    wire [4:0] cursor_row;
    wire       active_video;

    tty_top #(
        .CLK_HZ             (100_000_000),
        .BAUD               (115200),
        .CYCLES_PER_LINE    (6356),
        .CYCLES_HSYNC       (470),
        .CYCLES_BACK_PORCH  (444),
        .CYCLES_FRONT_PORCH (150),
        .PIXEL_SHIFT        (4)
    ) u_tty (
        .clk         (CLK100MHZ),
        .rst         (rst),
        .uart_rx     (UART_TXD_IN),
        .dac_code    (dac_code),
        .dac_r270    (dac_r270),
        .dac_r330    (dac_r330),
        .dac_r470    (dac_r470),
        .cursor_col  (cursor_col),
        .cursor_row  (cursor_row),
        .active_video(active_video)
    );

    assign LED[5:0]   = cursor_col;
    assign LED[10:6]  = cursor_row;
    assign LED[11]    = active_video;
    assign LED[15:12] = 4'b0;
endmodule

`default_nettype wire
