`timescale 1ns / 1ps
`default_nettype none

// 8x8 font for ASCII 32..127. font8x8.hex: 96*8 bytes, row-major.
// Renamed from font_rom: src/spectrum/font_rom.v (axis-label digits)
// uses the module name font_rom.
module tty_font_rom (
    input  wire [7:0] ascii,
    input  wire [2:0] row,     // 0..7 within glyph
    output reg  [7:0] pixels   // bit7 = leftmost
);
    reg [7:0] rom [0:767];

    initial begin
        $readmemh("font8x8.hex", rom);
    end

    wire [7:0] idx = (ascii < 8'h20 || ascii > 8'h7F) ? 8'h20 : ascii;
    wire [9:0] addr = ((idx - 8'h20) << 3) + row;

    always @(*) begin
        pixels = rom[addr];
    end
endmodule

`default_nettype wire
