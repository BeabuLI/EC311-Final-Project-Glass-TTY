`timescale 1ns / 1ps
`default_nettype none

// Map active NTSC (x,y) → glyph pixel. 40x25 cells of 8x8 in a 320x200 window.
module text_pixel #(
    parameter COLS = 40,
    parameter ROWS = 25,
    parameter CHAR_W = 8,
    parameter CHAR_H = 8,
    parameter X_OFFSET = 0,   // within active video
    parameter Y_OFFSET = 20   // center 200 lines in 240
) (
    input  wire        clk,
    input  wire [9:0]  x,
    input  wire [9:0]  y,          // scanline
    input  wire        active,
    input  wire [7:0]  char_q,
    output wire [5:0]  col,
    output wire [4:0]  row,
    output wire        pixel_on
);
    wire [9:0] y_vis = (y >= Y_OFFSET) ? (y - Y_OFFSET) : 10'd0;
    wire in_text = active
                && (x < COLS * CHAR_W)
                && (y >= Y_OFFSET)
                && (y < Y_OFFSET + ROWS * CHAR_H);

    assign col = x[9:3];          // /8
    assign row = y_vis[9:3];

    wire [2:0] glyph_x = x[2:0];
    wire [2:0] glyph_y = y_vis[2:0];

    wire [7:0] font_row;
    font_rom u_font (
        .ascii (char_q),
        .row   (glyph_y),
        .pixels(font_row)
    );

    // 1-cycle align: char_q is registered from terminal; font is combo.
    assign pixel_on = in_text && font_row[7 - glyph_x];
endmodule

`default_nettype wire
