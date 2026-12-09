`timescale 1ns / 1ps
`default_nettype none

// Nexys A7 VGA terminal: USB keyboard (PS/2 via onboard PIC24) and/or USB-UART
//   -> 32x20 text -> 640x480@60 VGA.
// Boot: splash image for SPLASH_FRAMES (8 s) after the FPGA is configured.
// Graph: "graph" opens the spectrum in the bottom 3/4 (Ctrl+F closes);
//        "full" / "win" toggle full-screen spectrum (replaces SW15).
// Filter: "lp" / "hp" select Tim bank0/bank1 (replaces SW0);
//         "raw" / "filt" show original vs filtered band powers.
// Floor:  SW15..SW11 set the spectrum's dB floor (floor_select).
// Audio: Tim's FFT-V2 fft_audio_top (2 kHz lp/hp + 250 Hz bass) -> spectrum_frame_buf -> spectrum_view.
// Layout (physical pixels): glyph 8x8 font drawn 2x = 16x16, cell 18x20
// (2 px between letters, 4 px between lines). Text block 576x400 centered
// with 32 px side / 40 px top+bottom margins so CRT overscan doesn't eat it.
module nexys_a7_vga_top #(
    parameter SPLASH_FRAMES = 480,                 // 8 s at 60 Hz
    parameter LIVE_SPECTRUM = 1,                   // 1 = Tim FFT, 0 = fake LFSR only
    // CRT position fix: moves ALL content (text, graph, splash) right by this
    // many pixels without touching VGA sync timing. Raise it if the left edge
    // is still clipped, lower it if the right edge starts clipping (max ~28).
    parameter H_SHIFT       = 16
) (
    input  wire        CLK100MHZ,   // E3
    input  wire        CPU_RESETN,  // C12 active low
    input  wire        BTNC,        // N17
    input  wire        UART_TXD_IN, // C4  PC -> FPGA
    input  wire        PS2_CLK,     // F4  USB HOST keyboard (via PIC24)
    input  wire        PS2_DATA,    // B2
    input  wire        SW0,         // J15 kept for XDC; unused (use "lp"/"hp")
    input  wire        SW11,        // T13 dB floor 140
    input  wire        SW12,        // H6  dB floor 160
    input  wire        SW13,        // U12 dB floor 180
    input  wire        SW14,        // U11 dB floor 200
    input  wire        SW15,        // V10 dB floor 220 (highest switch on wins; all off = 120)
    input  wire        MIC_DATA,    // H5 onboard PDM mic
    output wire        MIC_CLK,     // J5
    output wire        MIC_LRSEL,   // F5
    output wire        AUD_PWM,     // A11 mono audio (boot chime, then mic playback)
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

    // SW0 kept for XDC pin compatibility; commands replace it.
    wire _unused_sw = SW0;  // intentionally unused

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
            if (hc_n == X0 + H_SHIFT) begin sx <= 0; cx <= 0; end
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

    // Content x coordinate: hc shifted right by H_SHIFT. For hc < H_SHIFT it
    // wraps to ~1000+, which every region test below treats as "outside".
    wire [9:0] hx = hc - H_SHIFT;

    wire in_text = (hx >= X0) && (hx < X0 + NC*CW) && (vc >= Y0) && (vc < Y0 + NR*CH);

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
    splash_rom u_splash (.clk(clk), .hc(hx), .vc(vc), .r(sp_r), .g(sp_g), .b(sp_b));

    // Boot chime on the audio jack, played once while the splash is up.
    wire chime_pwm, chime_sd;
    boot_chime u_chime (
        .clk(clk), .rst(rst), .start(splash),
        .aud_pwm(chime_pwm), .aud_sd(chime_sd)
    );

    wire [7:0] term_data  = kb_valid ? kb_data : rx_data;
    wire       term_valid = (kb_valid | rx_valid) & ~splash;   // ignore keys during splash

    reg uart_seen = 1'b0;
    always @(posedge clk) if (rx_valid) uart_seen <= ~uart_seen;

    // ---- text RAM + cursor + spectrum/filter command regs ----
    wire [4:0] cursor_col, cursor_row;
    wire [7:0] ch;
    wire       graph_on, filter_hp, filter_bass, show_filt, full_graph, sound_on, log_view;
    vga_terminal #(.ROWS(NR)) u_term (
        .clk(clk), .rst(rst),
        .rx_data(term_data), .rx_valid(term_valid),
        .rd_col(cx), .rd_row(cy), .rd_char(ch),
        .cursor_col(cursor_col), .cursor_row(cursor_row),
        .graph_on(graph_on),
        .filter_hp(filter_hp), .filter_bass(filter_bass),
        .show_filt(show_filt), .full_graph(full_graph),
        .sound_on(sound_on), .log_view(log_view)
    );

    // ---- mic playback: src/audio/audio_out.v (own PDM capture in lock-step with
    //      Tim's, same reset) -> 127-tap FIR -> sigma-delta on AUD_PWM ----
    //   "sound"/"mute" turn it on/off; "lp"/"hp"/"bass" pick the FIR bank and
    //   "raw"/"filt" pick unfiltered vs filtered audio, same as the graph.
    wire mic_pwm, mic_active;
    audio_out #(.GAIN_SHIFT(2)) u_audio (     // x32 output gain
        .clk(clk), .reset_n(~rst), .mic_data(MIC_DATA),
        .enable(sound_on & ~splash), .highpass(filter_hp), .bass(filter_bass),
        .filtered(show_filt),
        .aud_pwm(mic_pwm), .active(mic_active)
    );
    // Chime owns the jack while the splash is up, mic playback after.
    // Driven push-pull: the mic path is a 100 MHz sigma-delta stream, and an
    // open-drain output (release to the board pull-up for 1) is far too slow
    // to rise at that rate, so the audio averaged to near silence.
    assign AUD_PWM = splash ? chime_pwm : mic_pwm;
    assign AUD_SD  = splash ? chime_sd : mic_active;

    // ---- Tim FFT (256 single-bin bands) -> log_bands (32 bars, linear or
    //      quarter-octave) -> frame buf -> spectrum_view ----
    wire [7:0]  band_index;
    wire [8:0]  band_count;
    wire [63:0] original_power, filtered_power;
    wire        band_valid, band_ready, frame_last, data_reset, data_error;
    wire [1:0]  frame_filter;           // 0 = lp, 1 = hp, 2 = bass
    wire [31:0] frame_id;
    wire [191:0] live_heights;
    wire         spec_error;
    wire         frame_pulse;

    generate if (LIVE_SPECTRUM) begin : live_fft
        fft_audio_top #(
            .NUM_BANDS(256),                // one band per FFT bin (31.25 Hz)
            .BANK0_FILE("filter_bank0.mem"),
            .BANK1_FILE("filter_bank1.mem"),
            .BANK2_FILE("lowpass_250hz.mem")    // "bass": Tim's 250 Hz low-pass
        ) u_fft (
            .clk(clk),
            .reset_n(~rst),
            .mic_data(MIC_DATA),
            .sw_highpass(filter_hp),
            .sw_lowpass250(filter_bass),    // overrides sw_highpass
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

        // 256 bins -> 32 bars. "lin": 8 bins per bar (same as Tim's 32 bands);
        // "log": 4 bars per octave, 31 Hz .. 8 kHz.
        wire [7:0]  bar_index;
        wire [63:0] bar_original, bar_filtered;
        wire        bar_valid, bar_ready, bar_last;
        log_bands #(.NBARS(32)) u_bands (
            .clk(clk), .rst(rst | data_reset), .log_mode(log_view),
            .in_index(band_index), .in_original(original_power), .in_filtered(filtered_power),
            .in_valid(band_valid), .in_ready(band_ready), .in_last(frame_last),
            .out_index(bar_index), .out_original(bar_original), .out_filtered(bar_filtered),
            .out_valid(bar_valid), .out_ready(bar_ready), .out_last(bar_last)
        );

        // dB floor from SW15..SW11 (src/spectrum/floor_select.v)
        wire [8:0] floor_sel;
        floor_select u_floor (
            .clk(clk), .sw({SW15, SW14, SW13, SW12, SW11}), .floor_out(floor_sel)
        );

        spectrum_frame_buf #(.NUM_BANDS(32)) u_buf (
            .clk(clk),
            .rst(rst),
            .use_filtered(show_filt),
            .floor_in(floor_sel),
            .band_index(bar_index),
            .original_power(bar_original),
            .filtered_power(bar_filtered),
            .band_valid(bar_valid),
            .band_ready(bar_ready),
            .frame_last(bar_last),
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
        assign frame_filter = 2'd0;
        assign data_error = 1'b0;
    end endgenerate

    wire [3:0] gR, gG, gB;
    spectrum_view u_spec (
        .clk(clk), .ce(pix_ce), .x0(hx), .y0(vc), .active(active), .full(full_graph),
        .live(LIVE_SPECTRUM[0]), .log_view(log_view), .live_heights(live_heights),
        .R(gR), .G(gG), .B(gB)
    );
    wire spec_px = (full_graph | graph_on) && (|{gR, gG, gB});

    // ---- glyph raster: 16x16 glyph in the top-left of each 18x20 cell ----
    wire [7:0] font_row;
    tty_font_rom u_font (.ascii(ch), .row(sy[3:1]), .pixels(font_row));

    wire in_glyph = in_text && (sx < 5'd16) && (sy < 5'd16);
    wire pixel_on = in_glyph && font_row[3'd7 - sx[3:1]];

    // blinking underline cursor in the line gap under the cell (~1 Hz)
    reg [5:0] frames = 0;
    always @(posedge clk) if (pix_ce && hc == 0 && vc == 0) frames <= frames + 6'd1;
    wire cursor_on = in_text && (cx == cursor_col) && (cy == cursor_row)
                  && (sx < 5'd16) && (sy == 5'd17 || sy == 5'd18) && frames[5];

    wire text_px = active && !full_graph && (pixel_on || cursor_on);

    assign VGA_R = splash ? sp_r : spec_px ? gR : text_px ? 4'hF : 4'h0;
    assign VGA_G = splash ? sp_g : spec_px ? gG : text_px ? 4'hF : 4'h0;
    assign VGA_B = splash ? sp_b : spec_px ? gB : text_px ? 4'hF : 4'h0;

    assign LED[4:0]   = cursor_col;
    // frame_pulse is 1 clock (10 ns) per frame: too short to see. frame_id[4]
    // flips every 16 frames (~0.5 s), so LED5 blinks ~1 Hz while frames arrive,
    // and stays solid on if Tim's data_error (FIFO overrun / frame error) is set.
    assign LED[5]     = frame_id[4] | spec_error;
    assign LED[6]     = filter_hp & ~filter_bass; // 1 = hp bank ("hp"); off for "bass"
    assign LED[7]     = show_filt;                // 1 = filtered_power ("filt")
    assign LED[8]     = mic_active;               // 1 = mic playback on ("sound")
    assign LED[10:9]  = cursor_row[1:0];
    assign LED[11]    = log_view;                 // 1 = log frequency bars ("log")
    assign LED[12]    = kb_seen;
    assign LED[13]    = uart_seen;
    assign LED[14]    = graph_on;
    assign LED[15]    = full_graph;
endmodule

`default_nettype wire
