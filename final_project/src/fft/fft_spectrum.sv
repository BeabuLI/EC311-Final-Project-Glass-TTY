`timescale 1ns/1ps

// Reusable PCM-to-spectrum core. No inverse FFT, audio reconstruction or graph.
// One non-overlapping 512-sample frame produces NUM_BANDS paired power values.
module fft_spectrum #(
    parameter integer NUM_BANDS = 32,
    parameter BANK0_FILE = "filter_bank0.mem",
    parameter BANK1_FILE = "filter_bank1.mem",
    parameter BANK2_FILE = "lowpass_250hz.mem"
) (
    input wire clk, rst,
    input wire [1:0] filter_select,   // 0 = 2 kHz LP, 1 = 2 kHz HP, 2 = 250 Hz LP
    input wire signed [15:0] pcm_in,
    input wire pcm_in_valid,

    output wire pcm_in_ready,
    output wire [7:0] band_index,
    output wire [8:0] band_count,
    output wire [63:0] original_power, filtered_power,
    output wire band_valid,

    input wire band_ready,

    output wire frame_last,
    output reg [31:0] frame_id,
    output reg [1:0] frame_filter,
    output reg frame_error
);
    localparam integer BINS_PER_BAND = 256 / NUM_BANDS;
    localparam [1:0] FEED = 0, PROCESS = 1, EMIT = 2;

    initial begin
        if (NUM_BANDS < 8 || NUM_BANDS > 256 || (NUM_BANDS & (NUM_BANDS-1)) != 0)
            $error("NUM_BANDS must be 8, 16, 32, 64, 128 or 256");
    end

    reg [1:0] state;
    reg configured;
    reg [8:0] input_index, spectrum_index;
    reg [7:0] emit_index;

    wire config_ready, fft_input_ready;
    wire [63:0] fft_data, filtered_data, original_data;
    wire fft_valid, fft_ready, fft_last, filtered_valid, filtered_last;
    wire unexpected_last, missing_last;

    assign pcm_in_ready = !rst && state == FEED && configured && fft_input_ready;
    assign band_index = emit_index;
    assign band_count = 9'(NUM_BANDS);
    assign band_valid = !rst && state == EMIT;
    assign frame_last = emit_index == NUM_BANDS-1;

    fft_forward forward_fft (
        .aclk(clk), .aresetn(~rst),
        .s_axis_config_tdata(8'h01), .s_axis_config_tvalid(!rst && !configured),
        .s_axis_config_tready(config_ready),
        .s_axis_data_tdata({16'b0, pcm_in}),
        .s_axis_data_tvalid(!rst && state == FEED && configured && pcm_in_valid),
        .s_axis_data_tready(fft_input_ready), .s_axis_data_tlast(&input_index),
        .m_axis_data_tdata(fft_data), .m_axis_data_tvalid(fft_valid),
        .m_axis_data_tready(fft_ready), .m_axis_data_tlast(fft_last),
        .event_tlast_unexpected(unexpected_last), .event_tlast_missing(missing_last)
    );

    frequency_bin_filter #(.BANK0_FILE(BANK0_FILE), .BANK1_FILE(BANK1_FILE),
                           .BANK2_FILE(BANK2_FILE)) response_filter (
        .clk(clk), .rst(rst), .filter_select(frame_filter),
        .bin_in(fft_data), .in_valid(fft_valid), .in_ready(fft_ready), .in_last(fft_last),
        .bin_out(filtered_data), .original_bin_out(original_data),
        .out_valid(filtered_valid), .out_ready(1'b1), .out_last(filtered_last)
    );

    // Stage 1: four signed component squares; stage 2: magnitude squared.
    wire signed [25:0] raw_re = original_data[25:0];
    wire signed [25:0] raw_im = original_data[57:32];
    wire signed [25:0] filt_re = filtered_data[25:0];
    wire signed [25:0] filt_im = filtered_data[57:32];

    reg [51:0] raw_rr, raw_ii, filt_rr, filt_ii;
    reg [52:0] raw_power_sample, filt_power_sample;
    reg square_valid, power_valid, square_last, power_last;
    reg [8:0] square_index, power_index;
    reg [63:0] raw_sum, filt_sum;

    wire [63:0] raw_total = raw_sum + {{11{1'b0}}, raw_power_sample};
    wire [63:0] filt_total = filt_sum + {{11{1'b0}}, filt_power_sample};
    wire group_last = (power_index & (BINS_PER_BAND-1)) == BINS_PER_BAND-1;
    wire [7:0] write_band = 8'(power_index / BINS_PER_BAND);

    (* ram_style = "distributed" *) reg [63:0] raw_bands [0:NUM_BANDS-1];
    (* ram_style = "distributed" *) reg [63:0] filt_bands [0:NUM_BANDS-1];

    assign original_power = raw_bands[emit_index];
    assign filtered_power = filt_bands[emit_index];

    always @(posedge clk) begin
        if (rst) begin
            state <= FEED;
            configured <= 0;
            input_index <= 0; spectrum_index <= 0; emit_index <= 0;
            frame_id <= 0; frame_filter <= 0; frame_error <= 0;
            square_valid <= 0; power_valid <= 0;
            square_last <= 0; power_last <= 0;
            square_index <= 0; power_index <= 0;
            raw_rr <= 0; raw_ii <= 0; filt_rr <= 0; filt_ii <= 0;
            raw_power_sample <= 0; filt_power_sample <= 0;
            raw_sum <= 0; filt_sum <= 0;
        end else begin
            if (config_ready) configured <= 1;
            if (unexpected_last || missing_last) frame_error <= 1;
            if (pcm_in_valid && pcm_in_ready) begin
                if (input_index == 0) frame_filter <= filter_select;
                input_index <= input_index + 1'b1;
                if (&input_index) state <= PROCESS;
            end

            square_valid <= filtered_valid;
            square_last <= filtered_last;

            if (filtered_valid) begin
                if (filtered_last != (&spectrum_index)) frame_error <= 1;
                square_index <= spectrum_index;
                spectrum_index <= spectrum_index + 1'b1;
                raw_rr <= raw_re * raw_re;
                raw_ii <= raw_im * raw_im;
                filt_rr <= filt_re * filt_re;
                filt_ii <= filt_im * filt_im;
            end

            power_valid <= square_valid;
            power_last <= square_last;
            power_index <= square_index;
            // Bin k=0 is DC: the microphone's offset, not sound. The low-pass
            // bank passes it, which saturated band 0, so its power is forced
            // to zero in both the original and filtered sums.
            raw_power_sample <= (square_index == 0) ? 53'd0 : {1'b0, raw_rr} + {1'b0, raw_ii};
            filt_power_sample <= (square_index == 0) ? 53'd0 : {1'b0, filt_rr} + {1'b0, filt_ii};

            // Only k=1..255 contribute (DC is zeroed above); Nyquist and the
            // negative-frequency half are excluded. No folding or normalization.
            if (power_valid && power_index < 256) begin
                raw_sum <= group_last ? 64'd0 : raw_total;
                filt_sum <= group_last ? 64'd0 : filt_total;
                if (group_last) begin
                    raw_bands[write_band] <= raw_total;
                    filt_bands[write_band] <= filt_total;
                end
            end

            // Publish only after the complete FFT frame has drained and all
            // sums are final, so a blocked consumer cannot see a mixed frame.
            if (power_valid && power_last) begin
                emit_index <= 0;
                state <= EMIT;
            end
            
            if (band_valid && band_ready) begin
                emit_index <= emit_index + 1'b1;
                if (frame_last) begin
                    emit_index <= 0;
                    frame_id <= frame_id + 1'b1;
                    state <= FEED;
                end
            end
        end
    end
endmodule
