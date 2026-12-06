`timescale 1ns / 1ps
`default_nettype none

// Log-frequency x-axis labels for spectrum_view (the "log" view).
// Same drawing as sv_axis_labels (2x-scaled 5x7 digits from sv_font_rom, a
// 4-pixel tick under the axis at each label), but the text comes from a table
// instead of the label number:
//     31  63  125  250  500  1k  2k  4k  8k
// With log_bands' 32 quarter-octave bars, each octave is 4 bars wide, so the
// octave edges are evenly spaced: label n sits at x = n*LAB_DX + AXIS_X
// (LAB_DX = 4 bar widths), the left edge of bar 4n.
module sv_axis_labels_log #(
    parameter NLAB   = 9,
    parameter LAB_DX = 64,      // pixels per octave (4 bars)
    parameter AXIS_Y = 420,
    parameter LAB_Y  = 430,
    parameter AXIS_X = 0,
    parameter SCALE  = 2
) (
    input  wire [9:0] x, y,
    output wire       on_label
);
    // 3 characters per label, 4 bits each: 0-9 digit, A = 'k', B = blank.
    // Label 0 is in the lowest 12 bits.
    localparam [9*12-1:0] TXT = {
        12'h8AB, 12'h4AB, 12'h2AB, 12'h1AB,   // "8k ", "4k ", "2k ", "1k "
        12'h500, 12'h250, 12'h125,            // "500", "250", "125"
        12'h63B, 12'h31B                      // "63 ", "31 "
    };
    localparam CHAR_N = 3;
    localparam W = SCALE*5 + 1;               // character pitch in pixels

    wire [NLAB-1:0] lab, tickm;
    wire       in_row = (y >= LAB_Y) && (y < LAB_Y + 7*SCALE);
    wire [2:0] lrow   = (y - LAB_Y) / SCALE;

    genvar n;
    generate
        for (n = 0; n < NLAB; n = n + 1) begin : l
            localparam X0 = n * LAB_DX + AXIS_X;
            localparam [11:0] T = TXT[n*12 +: 12];
            wire [9:0] dx   = x - X0;
            wire       in_n = (x >= X0) && (x < X0 + W*CHAR_N);
            wire [1:0] c    = dx / W;                 // which character
            wire [2:0] col  = (dx % W) / SCALE;       // column inside it
            wire [3:0] code = (c == 2'd0) ? T[11:8] : (c == 2'd1) ? T[7:4] : T[3:0];
            wire [4:0] rbits;

            sv_font_rom f (.code(code), .row(lrow), .bits(rbits));

            assign lab[n]   = in_row && in_n && (col < 5) && rbits[4 - col];
            assign tickm[n] = (x == X0) && (y > AXIS_Y) && (y <= AXIS_Y + 4);
        end
    endgenerate

    assign on_label = (|lab) || (|tickm);
endmodule

`default_nettype wire
