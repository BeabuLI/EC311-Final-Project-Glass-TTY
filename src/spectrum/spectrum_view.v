`timescale 1ns / 1ps

// Spectrum viewer (Felipe's spectrum_display, reworked to share the terminal's
// 640x480 timing so it can be overlaid as a window):
//   - runs on the 100 MHz clock with a 25 MHz pixel enable (ce)
//   - full = 1: full-screen (SW15).  full = 0: window in the bottom 3/4 (graph cmd)
//   - CRT-safe margins: 32 px left, 104 px right, 24 px bottom; top 24 or 124
//   - graph compressed horizontally to 90%, anchored at its left edge
//   - 32 bins (matches Tim FFT-V1 NUM_BANDS=32), 16 logical px wide
//   - live=0: original LFSR fake data (sim / no FFT IP)
//   - live=1: heights from spectrum_frame_buf (Tim's fft_audio_top)
//   - log_view=1: quarter-octave bars from log_bands, log labels
//     (31 63 125 250 500 1k 2k 4k 8k); log_view=0: linear labels 0 .. 8k
//   - drawing follows Ly's spectrum_top.v (playground/): border + labels
//     blue, bars in color_gen's dithered rainbow across x (both views),
//     x-axis red, background black, no moving dot
//   - labels sit at the left edge of bar 4n, as in spectrum_top
//     (label AXIS_X = the bar's left gap)
//   - 4-bit color outputs (Nexys A7 VGA is 4 bits per channel)
//   - axis_labels, sv_axis_labels_log, font_rom, color_gen come from
//     Ly's modules, used unchanged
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
    localparam GRAPH_WIDTH = (width - HL - HR) * 9 / 10;
    localparam TOP_FULL = 24, TOP_WIN = 124;
    localparam axis_y = 420;
    localparam axis_x = HL + 12;          // so the "8k" label clears the right border
    localparam binnumber = 32, binwidth = 16;
    localparam bargap = 5;                // empty pixels at the left of each bar

    wire [9:0] top = full ? TOP_FULL : TOP_WIN;
    // Map the narrower physical graph back to its original drawing coordinates.
    // Bars, labels and colors all use this mapping; vertical geometry is unchanged.
    wire [13:0] draw_x = HL + (({4'b0, x0} - HL) * 10) / 9;
    wire [9:0] x = draw_x - axis_x;
    wire [9:0] y = y0;

    wire in_safe = (x0 >= HL) && (x0 < HL + GRAPH_WIDTH) && (y0 >= top) && (y0 < height - VB);
    wire border  = in_safe && ((draw_x < HL + 5) || (draw_x >= width - HR - 5) ||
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
    // Take new heights only between frames (x0 = 0, y0 = 480), never while
    // the screen is being drawn, so every frame shows one complete spectrum.
    always @(posedge clk)
        if (ce && x0 == 10'd0 && y0 == height)
            heights <= live ? live_heights : heights_data;

    // ---- bars ----
    wire [binnumber-1:0] bin;
    genvar i;
    generate
        for (i = 0; i < binnumber; i = i + 1) begin : bar
            wire [8:0] h9 = {3'b000, heights[i*6 +: 6]};
            wire [8:0] hs = full ? (h9 << 2) + h9 : (h9 << 2);
            wire in_x = (x >= i * binwidth + bargap) && (x <= (i + 1) * binwidth);
            wire in_y = (y >= axis_y - {1'b0, hs}) && (y <= axis_y);
            assign bin[i] = in_x & in_y;
        end
    endgenerate

    // ---- bar colors: rainbow across the bars, dithered (as in spectrum_top) ----
    wire [3:0] br, bg, bb;
    color_gen #(.BITS(4), .WIDTH(binnumber*binwidth)) u_color (
        .pos(x), .px(x0), .py(y0),
        .r(br), .g(bg), .b(bb));

    // ---- labels: linear 0 .. 8k (axis_labels) or log 31 .. 8k ----
    wire on_label_lin, on_label_log;
    wire on_label = log_view ? on_label_log : on_label_lin;

    // ---- output (same order and colors as spectrum_top) ----
    always @(posedge clk) if (ce) begin
        if (!(active && in_safe)) begin                        // outside the picture: black
            R <= 4'h0; G <= 4'h0; B <= 4'h0;
        end else if (border || on_label) begin                 // border and labels: blue
            R <= 4'h0; G <= 4'h5; B <= 4'hA;
        end else if (|bin) begin                               // bars: rainbow for this column
            R <= br;   G <= bg;   B <= bb;
        end else if (x_axis) begin                             // axis: red
            R <= 4'hA; G <= 4'h0; B <= 4'h0;
        end else begin                                         // background: black
            R <= 4'h0; G <= 4'h0; B <= 4'h0;
        end
    end

    // Linear: one label per kHz = 4 bars, 0 .. 8k (axis_labels default NLAB = 9)
    axis_labels #(.LAB_DX(4*binwidth), .AXIS_Y(axis_y), .AXIS_X(bargap),
                  .LAB_Y(axis_y + 10))
        u_labels (.x(x), .y(y), .on_label(on_label_lin));

    // Log: one label per octave = 4 bars, 31 .. 8k
    sv_axis_labels_log #(.NLAB(9), .LAB_DX(4*binwidth), .AXIS_Y(axis_y),
                         .AXIS_X(bargap), .LAB_Y(axis_y + 10))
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
