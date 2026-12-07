`timescale 1ns / 1ps

// Spectrum viewer (Felipe's spectrum_display, reworked to share the terminal's
// 640x480 timing so it can be overlaid as a window):
//   - runs on the 100 MHz clock with a 25 MHz pixel enable (ce)
//   - full = 1: full-screen (SW15).  full = 0: window in the bottom 3/4 (graph cmd)
//   - CRT-safe margins: 32 px left, 48 px right, 24 px bottom; top 24 or 124
//   - 32 bins (matches Tim FFT-V1 NUM_BANDS=32), 16 px wide
//   - live=0: original LFSR fake data (sim / no FFT IP)
//   - live=1: heights from spectrum_frame_buf (Tim's fft_audio_top)
//   - log_view=1: quarter-octave bars from log_bands, log labels
//     (31 63 125 250 500 1k 2k 4k 8k); each of the 32 bars gets its own solid
//     rainbow color from color_gen (purple at 31 Hz -> red at 8 kHz).
//     Linear view keeps red bars.
//   - 4-bit color outputs (Nexys A7 VGA is 4 bits per channel)
module spectrum_view (
    input  wire       clk,
    input  wire       ce,
    input  wire [9:0] x0,
    input  wire [9:0] y0,
    input  wire       active,
    input  wire       full,
    input  wire       live,
    input  wire       log_view,
    input  wire [191:0] live_heights,  // 32 * 6 bits
    output reg  [3:0] R = 4'h0,
    output reg  [3:0] G = 4'h0,
    output reg  [3:0] B = 4'h0
);
    localparam width = 640, height = 480;
    localparam HL = 32, HR = 48, VB = 24;
    localparam TOP_FULL = 24, TOP_WIN = 124;
    localparam axis_y = 420;
    localparam axis_x = HL + 20;
    localparam binnumber = 32, binwidth = 16;

    wire [9:0] top = full ? TOP_FULL : TOP_WIN;
    wire [9:0] x = x0 - axis_x;
    wire [9:0] y = y0;

    wire in_safe = (x0 >= HL) && (x0 < width - HR) && (y0 >= top) && (y0 < height - VB);
    wire border  = in_safe && ((x0 < HL + 5) || (x0 >= width - HR - 5) ||
                               (y0 < top + 5) || (y0 >= height - VB - 5));
    wire x_axis  = in_safe && (y == axis_y);

    // ---- fake data path: only runs when live=0 (sim / no FFT IP) ----
    reg  [24:0] clk_cnt = 25'd0;
    wire        tick = !live && ce && (clk_cnt == 25'd2_999_999);
    always @(posedge clk)
        if (live)
            clk_cnt <= 25'd0;
        else if (ce)
            clk_cnt <= (clk_cnt == 25'd2_999_999) ? 25'd0 : clk_cnt + 1'b1;

    wire [191:0] heights_data;
    sv_fake_data u_fake (.clk(clk), .ce(ce && !live), .tick(tick), .heights(heights_data));

    reg [191:0] heights = 192'd0;
    always @(posedge clk) begin
        if (live)
            heights <= live_heights;
        else if (ce && x0 == 10'd0 && y0 == height)
            heights <= heights_data;
    end

    // ---- bars ----
    wire [binnumber-1:0] bin;
    genvar i;
    generate
        for (i = 0; i < binnumber; i = i + 1) begin : bar
            wire [8:0] h9 = {3'b000, heights[i*6 +: 6]};
            wire [8:0] hs = full ? (h9 << 2) + h9 : (h9 << 2);
            wire in_x = (x >= i * binwidth + 5) && (x <= (i + 1) * binwidth);
            wire in_y = (y >= axis_y - {1'b0, hs}) && (y <= axis_y);
            assign bin[i] = in_x & in_y;
        end
    endgenerate

    // ---- per-bar colors (log view) ----
    // One color_gen per bar with a CONSTANT position (bar i of 32), so each
    // bar is one solid color and synthesis folds it to constants (no
    // per-pixel arithmetic). px/py = 0 disables the dither -> solid fill.
    // BITS = 4 gives 76 rainbow steps, so all 32 bars are distinct colors.
    wire [11:0] bar_rgb [0:binnumber-1];
    wire [11:0] bar_mask [0:binnumber-1];
    genvar c;
    generate
        for (c = 0; c < binnumber; c = c + 1) begin : bar_color
            wire [3:0] cr, cg, cb;
            color_gen #(.BITS(4), .WIDTH(binnumber)) u_cg (
                .pos(c[9:0]), .px(10'd0), .py(10'd0), .r(cr), .g(cg), .b(cb));
            assign bar_rgb[c]  = {cr, cg, cb};
            assign bar_mask[c] = bin[c] ? bar_rgb[c] : 12'h000;   // bars never overlap
        end
    endgenerate
    reg [11:0] log_rgb;
    integer m;
    always @(*) begin
        log_rgb = 12'h000;
        for (m = 0; m < binnumber; m = m + 1) log_rgb = log_rgb | bar_mask[m];
    end

    // ---- moving dot + output ----
    wire on_label_lin, on_label_log;
    wire on_label = log_view ? on_label_log : on_label_lin;
    reg [5:0] k = 6'd0;
    always @(posedge clk) if (ce) begin
        if (tick) k <= (k < binnumber) ? k + 6'd1 : 6'd0;
        if (!(active && in_safe)) begin
            R <= 4'h0; G <= 4'h0; B <= 4'h0;
        end else if (border || on_label) begin                 // blue frame + labels
            R <= 4'h0; G <= 4'h5; B <= 4'hA;
        end else if ((|bin) && log_view) begin                 // log: per-bar rainbow
            {R, G, B} <= log_rgb;
        end else if ((|bin) || x_axis || (x == 40 + k && y == 40)) begin  // lin bars, axis, dot
            R <= 4'hA; G <= 4'h0; B <= 4'h0;
        end else begin
            R <= 4'h0; G <= 4'h0; B <= 4'h0;
        end
    end

    // Labels 0..7k roughly match Tim's 0..8 kHz span (32 * 250 Hz)
    sv_axis_labels #(.NLAB(8), .LAB_DX(4*binwidth), .AXIS_Y(axis_y),
                     .AXIS_X(binwidth), .LAB_Y(axis_y + 10))
        u_labels (.x(x), .y(y), .on_label(on_label_lin));

    // Log view: one label per octave = 4 bars, starting at the first bar
    sv_axis_labels_log #(.NLAB(9), .LAB_DX(4*binwidth), .AXIS_Y(axis_y),
                         .AXIS_X(0), .LAB_Y(axis_y + 10))
        u_labels_log (.x(x), .y(y), .on_label(on_label_log));
endmodule

// fake data input (same LFSR/pool as the original, clock-enabled; 32 bins)
module sv_fake_data (
    input  wire         clk,
    input  wire         ce,
    input  wire         tick,
    output reg  [191:0] heights = 192'd0
);
    reg [15:0]  lfsr = 16'hACE1;
    reg [2:0]   sub  = 3'd0;
    reg [191:0] pool = 192'd0;
    always @(posedge clk) if (ce) begin
        lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
        sub  <= sub + 1'b1;
        if (sub == 3'd0) pool <= {pool[185:0], lfsr[5:0]};
        if (tick) heights <= pool;
    end
endmodule

//font module
module sv_font_rom (
    input  wire [3:0] code,     // 0-9 = digits, 10 = 'k'
    input  wire [2:0] row,      // 0..6, top to bottom
    output reg  [4:0] bits      // the 5 dots of that row
);
    reg [34:0] g;
    always @(*) begin
        case (code)
            4'd0:  g = 35'b01110_10001_10011_10101_11001_10001_01110;
            4'd1:  g = 35'b00100_01100_00100_00100_00100_00100_01110;
            4'd2:  g = 35'b01110_10001_00001_00010_00100_01000_11111;
            4'd3:  g = 35'b11110_00001_00001_01110_00001_00001_11110;
            4'd4:  g = 35'b00010_00110_01010_10010_11111_00010_00010;
            4'd5:  g = 35'b11111_10000_11110_00001_00001_10001_01110;
            4'd6:  g = 35'b00110_01000_10000_11110_10001_10001_01110;
            4'd7:  g = 35'b11111_00001_00010_00100_01000_01000_01000;
            4'd8:  g = 35'b01110_10001_10001_01110_10001_10001_01110;
            4'd9:  g = 35'b01110_10001_10001_01111_00001_00010_01100;
            4'd10: g = 35'b10000_10000_10010_10100_11000_10100_10010;   // 'k'
            4'd11: g = 35'd0;
            default: g = 35'd0;
        endcase
        bits = g[34 - row*5 -: 5];
    end
endmodule

//labeling axis module
module sv_axis_labels #(
    parameter NLAB   = 12,
    parameter LAB_DX = 80,
    parameter AXIS_Y = 420,
    parameter LAB_Y  = 428,
    parameter AXIS_X = 10,
    parameter CHAR_N = 3,
    parameter SCALE =2
) (
    input  wire [9:0] x, y,
    output wire       on_label
);
    wire [NLAB-1:0] lab, tickm;
    wire       in_row = (y >= LAB_Y) && (y < LAB_Y + 7*SCALE);
    wire [2:0] lrow   = (y - LAB_Y) / SCALE;

    localparam W = (SCALE*5+1);
    genvar n;
    generate
        for (n = 0; n < NLAB; n = n + 1) begin : l
            localparam X0 = n * LAB_DX + AXIS_X;
            wire [9:0] dx   = x - X0;
            wire       in_n = (x >= X0 ) && (x < X0 + ((n == 0) ? W : W*CHAR_N));
            wire [9:0] cpos = dx % W;
            wire [2:0] col  = cpos / SCALE;
            reg [3:0] code = 4'd0;
            always @(*)
              if (n <10) code = (dx >= W*(CHAR_N-1)) ? 4'd11 : (dx >= W*(CHAR_N-2) && dx<W*(CHAR_N-1)) ? (4'd10) : n ;
              else code = (dx >= W*(CHAR_N-1)) ? 4'd10 : ( dx >= W*(CHAR_N-2) && dx<W*(CHAR_N-1)) ? (n%10) : n/10;
            wire [4:0] rbits;

            sv_font_rom f (.code(code), .row(lrow), .bits(rbits));

            assign lab[n]   = in_row && in_n && (col < 5) && rbits[4 - col];
            assign tickm[n] = (x == X0 ) && (y > AXIS_Y ) && (y <= AXIS_Y + 4);
        end
    endgenerate

    assign on_label = (|lab) || (|tickm);
endmodule
