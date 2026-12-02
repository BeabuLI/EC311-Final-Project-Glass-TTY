`timescale 1ns / 1ps
`default_nettype none

// Nexys A7 VGA terminal: USB keyboard (PS/2 via onboard PIC24) and/or USB-UART
//   -> 32x20 text -> 640x480@60 VGA.
// Boot: splash image for SPLASH_FRAMES (8 s) after the FPGA is configured.
// Graph: "graph" opens the spectrum in the bottom 3/4 (Ctrl+F closes);
//        "full" / "win" toggle full-screen spectrum (replaces SW15).
// Filter: "lp" / "hp" select Tim bank0/bank1 (replaces SW0);
//         "raw" / "filt" show original vs filtered band powers.
// Audio: Tim's FFT-V1 fft_audio_top (unchanged) -> spectrum_frame_buf -> spectrum_view.
// Layout (physical pixels): glyph 8x8 font drawn 2x = 16x16, cell 18x20
// (2 px between letters, 4 px between lines). Text block 576x400 centered
// with 32 px side / 40 px top+bottom margins so CRT overscan doesn't eat it.
module nexys_a7_vga_top #(
    parameter SPLASH_FRAMES = 480,                 // 8 s at 60 Hz
    parameter LIVE_SPECTRUM = 1                    // 1 = Tim FFT, 0 = fake LFSR only
) (
    input  wire        CLK100MHZ,   // E3
    input  wire        CPU_RESETN,  // C12 active low
    input  wire        BTNC,        // N17
    input  wire        UART_TXD_IN, // C4  PC -> FPGA
    input  wire        PS2_CLK,     // F4  USB HOST keyboard (via PIC24)
    input  wire        PS2_DATA,    // B2
    input  wire        SW0,         // J15 kept for XDC; unused (use "lp"/"hp")
    input  wire        SW15,        // V10 kept for XDC; unused (use "full"/"win")
    input  wire        MIC_DATA,    // H5 onboard PDM mic
    output wire        MIC_CLK,     // J5
    output wire        MIC_LRSEL,   // F5
    output wire        AUD_PWM,     // A11 mono audio (boot chime)
    output wire        AUD_SD,      // D12 audio amp shutdown (1 = on)
    output wire [3:0]  VGA_R,
    output wire [3:0]  VGA_G,
    output wire [3:0]  VGA_B,
    output wire        VGA_HS,
    output wire        VGA_VS,
    output wire [15:0] LED
);
    localparam X0 = 32, Y0 = 40;          // text block origin
    localparam CW = 18, CH = 20;          // cell size
    localparam NC = 32, NR = 20;          // columns, rows

    // SW0/SW15 kept for XDC pin compatibility; commands replace them.
    wire _unused_sw = SW0 ^ SW15;

    wire clk = CLK100MHZ;
    wire rst = ~CPU_RESETN | BTNC;

    // 25 MHz pixel enable (100/4)
    reg [1:0] div = 0;
    always @(posedge clk) div <= div + 2'd1;
    wire pix_ce = (div == 2'd3);

    // 640x480@60: H 640+16+96+48=800, V 480+10+2+33=525, syncs active low
    reg [9:0] hc = 0, vc = 0;
    wire [9:0] hc_n = (hc == 10'd799) ? 10'd0 : hc + 10'd1;
    wire [9:0] vc_n = (vc == 10'd524) ? 10'd0 : vc + 10'd1;

    // cell counters track hc/vc (no divide-by-18/20 in hardware)
    reg [4:0] sx = 0, cx = 0, sy = 0, cy = 0;

    always @(posedge clk) begin
        if (rst) begin
            hc <= 0; vc <= 0;
        end else if (pix_ce) begin
            hc <= hc_n;
            if (hc_n == X0)          begin sx <= 0; cx <= 0; end
            else if (sx == CW - 1)   begin sx <= 0; cx <= cx + 5'd1; end
            else                           sx <= sx + 5'd1;

            if (hc == 10'd799) begin
                vc <= vc_n;
                if (vc_n == Y0)          begin sy <= 0; cy <= 0; end
                else if (sy == CH - 1)   begin sy <= 0; cy <= cy + 5'd1; end
                else                           sy <= sy + 5'd1;
            end
        end
    end

    wire active = (hc < 10'd640) && (vc < 10'd480);
    assign VGA_HS = ~((hc >= 10'd656) && (hc < 10'd752));
    assign VGA_VS = ~((vc >= 10'd490) && (vc < 10'd492));

    wire in_text = (hc >= X0) && (hc < X0 + NC*CW) && (vc >= Y0) && (vc < Y0 + NR*CH);

    // ---- inputs: UART (PuTTY) + USB keyboard ----
    wire [7:0] rx_data;
    wire       rx_valid;
    uart_rx #(.CLK_HZ(100_000_000), .BAUD(115200)) u_uart (
        .clk(clk), .rst(rst), .rx(UART_TXD_IN),
        .data(rx_data), .valid(rx_valid)
    );

    wire [7:0] kb_data;
    wire       kb_valid, kb_seen;
    ps2_keyboard u_kb (
        .clk(clk), .rst(rst), .ps2_clk(PS2_CLK), .ps2_data(PS2_DATA),
        .ascii(kb_data), .valid(kb_valid), .byte_seen(kb_seen)
    );

    // ---- boot splash: once per configuration (CPU_RESET doesn't replay it) ----
    reg        splash = 1'b1;
    reg [10:0] sfr    = 11'd0;
    always @(posedge clk)
        if (splash && pix_ce && hc == 0 && vc == 0) begin
            sfr <= sfr + 11'd1;
            if (sfr == SPLASH_FRAMES - 1) splash <= 1'b0;
        end

    wire [3:0] sp_r, sp_g, sp_b;
    splash_rom u_splash (.clk(clk), .hc(hc), .vc(vc), .r(sp_r), .g(sp_g), .b(sp_b));

    // Boot chime on the audio jack, played once while the splash is up.
    boot_chime u_chime (
        .clk(clk), .rst(rst), .start(splash),
        .aud_pwm(AUD_PWM), .aud_sd(AUD_SD)
    );

    wire [7:0] term_data  = kb_valid ? kb_data : rx_data;
    wire       term_valid = (kb_valid | rx_valid) & ~splash;   // ignore keys during splash

    reg uart_seen = 1'b0;
    always @(posedge clk) if (rx_valid) uart_seen <= ~uart_seen;

    // ---- text RAM + cursor + spectrum/filter command regs ----
    wire [4:0] cursor_col, cursor_row;
    wire [7:0] ch;
    wire       graph_on, filter_hp, show_filt, full_graph;
    vga_terminal #(.ROWS(NR)) u_term (
        .clk(clk), .rst(rst),
        .rx_data(term_data), .rx_valid(term_valid),
        .rd_col(cx), .rd_row(cy), .rd_char(ch),
        .cursor_col(cursor_col), .cursor_row(cursor_row),
        .graph_on(graph_on),
        .filter_hp(filter_hp), .show_filt(show_filt), .full_graph(full_graph)
    );

    // ---- Tim FFT-V1 (modules unmodified) -> frame buf -> spectrum_view ----
    wire [7:0]  band_index;
    wire [8:0]  band_count;
    wire [63:0] original_power, filtered_power;
    wire        band_valid, band_ready, frame_last, frame_filter, data_reset, data_error;
    wire [31:0] frame_id;
    wire [191:0] live_heights;
    wire         spec_error;
    wire         frame_pulse;

    generate if (LIVE_SPECTRUM) begin : live_fft
        fft_audio_top #(
            .NUM_BANDS(32),
            .BANK0_FILE("filter_bank0.mem"),
            .BANK1_FILE("filter_bank1.mem")
        ) u_fft (
            .clk(clk),
            .reset_n(~rst),
            .mic_data(MIC_DATA),
            .sw_highpass(filter_hp),
            .mic_clk(MIC_CLK),
            .mic_lrsel(MIC_LRSEL),
            .band_index(band_index),
            .band_count(band_count),
            .original_power(original_power),
            .filtered_power(filtered_power),
            .band_valid(band_valid),
            .band_ready(band_ready),
            .frame_last(frame_last),
            .frame_id(frame_id),
            .frame_filter(frame_filter),
            .data_reset(data_reset),
            .data_error(data_error)
        );

        spectrum_frame_buf #(.NUM_BANDS(32)) u_buf (
            .clk(clk),
            .rst(rst),
            .use_filtered(show_filt),
            .band_index(band_index),
            .original_power(original_power),
            .filtered_power(filtered_power),
            .band_valid(band_valid),
            .band_ready(band_ready),
            .frame_last(frame_last),
            .data_reset(data_reset),
            .data_error(data_error),
            .heights(live_heights),
            .frame_pulse(frame_pulse),
            .error_sticky(spec_error)
        );
    end else begin : fake_only
        assign MIC_CLK = 1'b0;
        assign MIC_LRSEL = 1'b0;
        assign live_heights = 192'd0;
        assign spec_error = 1'b0;
        assign frame_pulse = 1'b0;
        assign band_count = 9'd0;
        assign frame_id = 32'd0;
        assign frame_filter = 1'b0;
        assign data_error = 1'b0;
    end endgenerate

    wire [1:0] gR, gG, gB;
    spectrum_view u_spec (
        .clk(clk), .ce(pix_ce), .x0(hc), .y0(vc), .active(active), .full(full_graph),
        .live(LIVE_SPECTRUM[0]), .live_heights(live_heights),
        .R(gR), .G(gG), .B(gB)
    );
    wire spec_px = (full_graph | graph_on) && (|{gR, gG, gB});

    // ---- glyph raster: 16x16 glyph in the top-left of each 18x20 cell ----
    wire [7:0] font_row;
    font_rom u_font (.ascii(ch), .row(sy[3:1]), .pixels(font_row));

    wire in_glyph = in_text && (sx < 5'd16) && (sy < 5'd16);
    wire pixel_on = in_glyph && font_row[3'd7 - sx[3:1]];

    // blinking underline cursor in the line gap under the cell (~1 Hz)
    reg [5:0] frames = 0;
    always @(posedge clk) if (pix_ce && hc == 0 && vc == 0) frames <= frames + 6'd1;
    wire cursor_on = in_text && (cx == cursor_col) && (cy == cursor_row)
                  && (sx < 5'd16) && (sy == 5'd17 || sy == 5'd18) && frames[5];

    wire text_px = active && !full_graph && (pixel_on || cursor_on);

    assign VGA_R = splash ? sp_r : spec_px ? {gR, gR} : text_px ? 4'hF : 4'h0;
    assign VGA_G = splash ? sp_g : spec_px ? {gG, gG} : text_px ? 4'hF : 4'h0;
    assign VGA_B = splash ? sp_b : spec_px ? {gB, gB} : text_px ? 4'hF : 4'h0;

    assign LED[4:0]   = cursor_col;
    assign LED[5]     = frame_pulse | spec_error; // frame tick; sticky on if Tim data_error
    assign LED[6]     = filter_hp;                // 1 = hp bank ("hp")
    assign LED[7]     = show_filt;                // 1 = filtered_power ("filt")
    assign LED[8]     = _unused_sw;               // tie SW0/SW15 into design
    assign LED[10:9]  = cursor_row[1:0];
    assign LED[11]    = active;
    assign LED[12]    = kb_seen;
    assign LED[13]    = uart_seen;
    assign LED[14]    = graph_on;
    assign LED[15]    = full_graph;
endmodule

`default_nettype wire
