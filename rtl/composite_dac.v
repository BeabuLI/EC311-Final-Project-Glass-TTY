`timescale 1ns / 1ps
`default_nettype none

// Map sync/blank/pixel → levels for an external DAC (or resistor ladder).
// Levels assume 8-bit DAC into ~1 Vpp composite (0 = sync tip, ~76 = blank/black, 255 = white).
module composite_dac (
    input  wire       hsync,
    input  wire       vsync,
    input  wire       hblank,
    input  wire       vblank,
    input  wire       pixel_on,
    output reg  [7:0] dac_code,     // to external DAC data bus
    // optional 3-pin resistor pseudo-DAC (Lushay/agg23): 270 / 330 / 470 ohm
    output reg        r270,
    output reg        r330,
    output reg        r470
);
    localparam [7:0] L_SYNC  = 8'd0;
    localparam [7:0] L_BLANK = 8'd76;   // ~0.3 V if full scale = 1.0 V
    localparam [7:0] L_BLACK = 8'd76;
    localparam [7:0] L_WHITE = 8'd255;

    always @(*) begin
        if (hsync || vsync) begin
            dac_code = L_SYNC;
            r270 = 0; r330 = 0; r470 = 0;
        end else if (hblank || vblank) begin
            dac_code = L_BLANK;
            r270 = 0; r330 = 0; r470 = 1;
        end else if (pixel_on) begin
            dac_code = L_WHITE;
            r270 = 1; r330 = 1; r470 = 0; // ~1.0 V
        end else begin
            dac_code = L_BLACK;
            r270 = 0; r330 = 0; r470 = 1;
        end
    end
endmodule

`default_nettype wire
