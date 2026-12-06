// ============================================================================
// VGA Playground demo of the "log" view: paste this file as project.v.
// The playground finds each module by file name, so also add these files
// from frequency_display/ as tabs with the same names:
//   log_bands.v  power_to_db.v  axis_labels.v  font_rom.v  sv_axis_labels_log.v
// (hvsync_generator is built into the playground.)
//
//   fake voice (pitch slowly changing, harmonics + hiss), 256 bins / frame
//     -> log_bands (32 bars: linear 8 bins each, or quarter-octaves)
//     -> power_to_db -> heights (taken once per frame) -> bars + axis labels
//
//   View switches between linear and log every SWITCH_FRAMES frames (15 =
//   0.25 s on a real monitor; the browser playground runs slower than 60 fps).
//   ui_in[0] = 1 holds the log view, ui_in[1] = 1 holds the linear view.
//   Linear labels: 0 1k .. 7k.  Log labels: 31 63 125 250 500 1k 2k 4k 8k.
//   Same bar layout as spectrum_view on the board (32 bars x 16 px).
// ============================================================================
module tt_um_vga_example (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,      // 25 MHz pixel clock
    input  wire       rst_n
);
    localparam axis_y = 420, axis_x = 52, binwidth = 16, binnumber = 32;

    wire       hsync, vsync, active;
    wire [9:0] x0, y0;
    hvsync_generator hvsync_gen (.clk(clk), .reset(~rst_n),
        .hsync(hsync), .vsync(vsync), .display_on(active), .hpos(x0), .vpos(y0));
    wire [9:0] x = x0 - axis_x;
    wire [9:0] y = y0;
    wire frame_start = (x0 == 10'd0) && (y0 == 10'd480);   // start of vertical blank

    // ---- view: auto-toggle every SWITCH_FRAMES frames, or hold with ui_in ----
    localparam [6:0] SWITCH_FRAMES = 7'd15;
    reg [6:0] fcount = 7'd0;
    reg       auto_log = 1'b0;
    always @(posedge clk) if (frame_start) begin
        fcount <= (fcount == SWITCH_FRAMES - 1) ? 7'd0 : fcount + 7'd1;
        if (fcount == SWITCH_FRAMES - 1) auto_log <= ~auto_log;
    end
    wire log_view = ui_in[0] ? 1'b1 : ui_in[1] ? 1'b0 : auto_log;

    // ---- fake 256-bin spectrum, sent once per frame ----
    reg  [15:0] lfsr = 16'hACE1;
    reg  [3:0]  pitch = 4'd5;          // fundamental bin (x 31.25 Hz)
    reg  [7:0]  pcount = 8'd0;
    reg         sending = 1'b0;
    reg  [8:0]  k = 9'd0;
    wire        in_ready;
    always @(posedge clk) begin
        lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
        if (frame_start) begin
            sending <= 1'b1; k <= 9'd0;
            pcount <= pcount + 8'd1;
            if (pcount == 8'd7) begin                  // new pitch every 8 frames
                pcount <= 8'd0;
                pitch  <= (pitch == 4'd9) ? 4'd4 : pitch + 4'd1;
            end
        end else if (sending && in_ready) begin
            k <= k + 9'd1;
            if (k == 9'd255) sending <= 1'b0;
        end
    end
    wire [7:0]  h      = k[7:0] / pitch;               // harmonic number
    wire        on_harm = (k[7:0] % pitch == 0) && (h != 0) && (h < 40);
    wire [63:0] hiss   = 64'd1 << 23 | {lfsr, 7'd0};
    wire [63:0] voice  = on_harm ? (64'd1 << 40) / ({56'd0, h} * {56'd0, h}) : 64'd0;
    wire [63:0] power  = hiss + voice;

    // ---- 256 bins -> 32 bars -> 6-bit dB heights ----
    wire [7:0]  b_index;
    wire [63:0] b_orig, b_filt;
    wire        b_valid, b_last;
    log_bands #(.NBARS(32)) u_bands (
        .clk(clk), .rst(~rst_n), .log_mode(log_view),
        .in_index(k[7:0]), .in_original(power), .in_filtered(power),
        .in_valid(sending), .in_ready(in_ready), .in_last(k == 9'd255),
        .out_index(b_index), .out_original(b_orig), .out_filtered(b_filt),
        .out_valid(b_valid), .out_ready(1'b1), .out_last(b_last));

    wire [191:0] heights_db;
    wire         new_data;
    power_to_db #(.NBINS(32), .FLOOR(184), .RANGE_SHIFT(1)) u_db (
        .clk(clk), .rst(~rst_n), .power_valid(b_valid), .bin_idx(b_index[4:0]),
        .power_in(b_orig), .heights(heights_db), .new_data(new_data));

    // do not update data between frames: take new heights only at frame start
    reg [191:0] heights = 192'd0;
    always @(posedge clk) if (frame_start) heights <= heights_db;

    // ---- drawing (same layout as spectrum_view, full screen) ----
    wire in_safe = (x0 >= 32) && (x0 < 592) && (y0 >= 24) && (y0 < 456);
    wire border  = in_safe && ((x0 < 37) || (x0 >= 587) || (y0 < 29) || (y0 >= 451));
    wire x_axis  = in_safe && (y == axis_y);

    wire [binnumber-1:0] bin;
    genvar i;
    generate
        for (i = 0; i < binnumber; i = i + 1) begin : bar
            wire [8:0] h9 = {3'b000, heights[i*6 +: 6]};
            wire [8:0] hs = (h9 << 2) + h9;
            assign bin[i] = (x >= i * binwidth + 5) && (x <= (i + 1) * binwidth) &&
                            (y >= axis_y - hs) && (y <= axis_y);
        end
    endgenerate

    wire on_label_lin, on_label_log;
    axis_labels #(.NLAB(8), .LAB_DX(4*binwidth), .AXIS_Y(axis_y),
                  .AXIS_X(binwidth), .LAB_Y(axis_y + 10))
        u_labels (.x(x), .y(y), .on_label(on_label_lin));
    sv_axis_labels_log #(.NLAB(9), .LAB_DX(4*binwidth), .AXIS_Y(axis_y),
                         .AXIS_X(0), .LAB_Y(axis_y + 10))
        u_labels_log (.x(x), .y(y), .on_label(on_label_log));
    wire on_label = log_view ? on_label_log : on_label_lin;

    // log view: bars yellow; linear: bars red
    wire [1:0] R = (active && in_safe && (((x_axis || (|bin)) && !border))) ? 2'b11 : 2'b00;
    wire [1:0] G = (active && in_safe && (border || on_label)) ? 2'b01 :
                   (active && in_safe && (|bin) && !border && log_view) ? 2'b10 : 2'b00;
    wire [1:0] B = (active && in_safe && (border || on_label)) ? 2'b10 : 2'b00;

    assign uo_out  = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};
    assign uio_out = 8'd0;
    assign uio_oe  = 8'd0;
    wire _unused = &{ena, uio_in, ui_in[7:2], b_filt, b_last, new_data, 1'b0};
endmodule
