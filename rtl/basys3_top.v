`timescale 1ns / 1ps
`default_nettype none

// Board wrapper for Digilent Basys 3 (Artix-7 xc7a35tcpg236-1), 100 MHz.
// Top-level ports must match basys3_tty.xdc.
module basys3_top (
    input  wire       clk,          // W5  100 MHz
    input  wire       btnC,         // U18 center button = reset (held = reset)
    input  wire       uart_rx,      // B18 USB-UART from PC
    output wire [7:0] dac_code,     // JA[7:0] → parallel DAC data (optional)
    output wire       dac_r270,     // JB[0]   → 270Ω (resistor DAC)
    output wire       dac_r330,     // JB[1]   → 330Ω
    output wire       dac_r470,     // JB[2]   → 470Ω → RCA center
    output wire [15:0] led          // debug
);
    // Basys3 button is high when pressed.
    wire rst = btnC;

    wire [5:0] cursor_col;
    wire [4:0] cursor_row;
    wire       active_video;

    // 100 MHz NTSC progressive timing (~63.55 µs/line).
    tty_top #(
        .CLK_HZ             (100_000_000),
        .BAUD               (115200),
        .CYCLES_PER_LINE    (6356),
        .CYCLES_HSYNC       (470),
        .CYCLES_BACK_PORCH  (444),
        .CYCLES_FRONT_PORCH (150),
        .PIXEL_SHIFT        (4)     // ~5292/16 ≈ 330 visible text pixels
    ) u_tty (
        .clk         (clk),
        .rst         (rst),
        .uart_rx     (uart_rx),
        .dac_code    (dac_code),
        .dac_r270    (dac_r270),
        .dac_r330    (dac_r330),
        .dac_r470    (dac_r470),
        .cursor_col  (cursor_col),
        .cursor_row  (cursor_row),
        .active_video(active_video)
    );

    assign led[5:0]  = cursor_col;
    assign led[10:6] = cursor_row;
    assign led[11]   = active_video;
    assign led[15:12]= 4'b0;
endmodule

`default_nettype wire
