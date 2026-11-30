`timescale 1ns / 1ps
`default_nettype none

// Boot splash image ROM (splash.hex, made by tools/make_splash.py from a 640x480 PNG).
// Only the content box (SX,SY,SW,SH) is stored: 3 bits/pixel,
// bit2 = hue (0 blue, 1 gray), bits1:0 = brightness 0..3. Infers block RAM.
module splash_rom #(
    parameter SX = 72, SY = 132, SW = 496, SH = 240   // SW must be 496 (=512-16)
) (
    input  wire       clk,
    input  wire [9:0] hc,
    input  wire [9:0] vc,
    output wire [3:0] r,
    output wire [3:0] g,
    output wire [3:0] b
);
    wire [9:0]  rx  = hc - SX;
    wire [9:0]  ry  = vc - SY;
    wire        in_box = (hc >= SX) && (hc < SX + SW) && (vc >= SY) && (vc < SY + SH);
    wire [16:0] addr = {ry[7:0], 9'b0} - {ry[7:0], 4'b0} + rx;    // ry*496 + rx

    reg [2:0] rom [0:SW*SH-1];
    initial $readmemh("splash.hex", rom);

    reg [2:0] q   = 3'd0;
    reg       inb = 1'b0;
    always @(posedge clk) begin
        q   <= rom[addr];
        inb <= in_box;
    end

    reg [11:0] c;
    always @(*) begin
        case (q)                       // blue (109,133,251) / gray (170,170,170) in 4-bit
            3'd1: c = 12'h235;  3'd2: c = 12'h45A;  3'd3: c = 12'h68F;
            3'd5: c = 12'h333;  3'd6: c = 12'h777;  3'd7: c = 12'hAAA;
            default: c = 12'h000;
        endcase
    end
    assign {r, g, b} = inb ? c : 12'h000;
endmodule

`default_nettype wire
