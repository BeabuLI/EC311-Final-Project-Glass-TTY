`timescale 1ns/1ps

// Microphone and switch frontend for integration with the other team's module.
// All output transfers use clk. data_reset is synchronous to this clock.
module fft_audio_top #(
    parameter integer NUM_BANDS = 32,
    parameter integer MIC_WARMUP_SAMPLES = 320,
    parameter integer MIC_HALF_PERIOD = 25,
    parameter integer MIC_CAPTURE_LEAD = 5,
    parameter BANK0_FILE = "filter_bank0.mem",
    parameter BANK1_FILE = "filter_bank1.mem",
    parameter BANK2_FILE = "lowpass_250hz.mem"
) (
    input wire clk, reset_n, mic_data, sw_highpass, sw_lowpass250,
    output wire mic_clk, mic_lrsel,
    output wire [7:0] band_index,
    output wire [8:0] band_count,
    output wire [63:0] original_power, filtered_power,
    output wire band_valid,
    input wire band_ready,
    output wire frame_last,
    output wire [31:0] frame_id,
    output wire [1:0] frame_filter,
    output wire data_reset, data_error
);
    (* ASYNC_REG = "TRUE" *) reg [2:0] reset_sync = 3'b111;
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) reset_sync <= 3'b111;
        else reset_sync <= {reset_sync[1:0], 1'b0};
    end
    wire rst = reset_sync[2];
    (* ASYNC_REG = "TRUE" *) reg [1:0] filter_sync;
    (* ASYNC_REG = "TRUE" *) reg [1:0] lowpass250_sync;
    always @(posedge clk) begin
        if (rst) begin
            filter_sync <= 0;
            lowpass250_sync <= 0;
        end else begin
            filter_sync <= {filter_sync[0], sw_highpass};
            lowpass250_sync <= {lowpass250_sync[0], sw_lowpass250};
        end
    end
    // SW1 up overrides SW0. The core latches this mode at each frame start.
    wire [1:0] selected_filter = lowpass250_sync[1] ? 2'd2 : {1'b0, filter_sync[1]};

    wire mic_valid;
    wire signed [15:0] mic_pcm;
    assign mic_lrsel = 1'b0;
    pdm_capture #(.WARMUP_SAMPLES(MIC_WARMUP_SAMPLES),
                  .MIC_HALF_PERIOD(MIC_HALF_PERIOD), .CAPTURE_LEAD(MIC_CAPTURE_LEAD)) microphone (
        .clk(clk), .rst(rst), .mic_data(mic_data), .mic_clk(mic_clk),
        .sample_tick(), .pcm_sample(mic_pcm), .pcm_valid(mic_valid)
    );

    wire [15:0] fifo_pcm;
    wire fifo_empty, fifo_full, pcm_ready, frame_error;
    reg overflow_fault;
    // A microphone cannot be paused. Stop and flag an overrun instead of
    // silently joining samples across a gap. CPU RESET is required to recover.
    always @(posedge clk) begin
        if (rst) overflow_fault <= 0;
        else if ((mic_valid && fifo_full) || frame_error) overflow_fault <= 1;
    end
    assign data_error = overflow_fault || frame_error;
    assign data_reset = rst || overflow_fault;
    pcm_fifo capture_fifo (
        .clk(clk), .rst(data_reset), .push(mic_valid), .data_in(mic_pcm),
        .pop(!fifo_empty && pcm_ready), .data_out(fifo_pcm),
        .empty(fifo_empty), .full(fifo_full), .count()
    );
    fft_spectrum #(.NUM_BANDS(NUM_BANDS), .BANK0_FILE(BANK0_FILE), .BANK1_FILE(BANK1_FILE),
                   .BANK2_FILE(BANK2_FILE)) spectral_path (
        .clk(clk), .rst(data_reset), .filter_select(selected_filter),
        .pcm_in(fifo_pcm), .pcm_in_valid(!fifo_empty), .pcm_in_ready(pcm_ready),
        .band_index(band_index), .band_count(band_count),
        .original_power(original_power), .filtered_power(filtered_power),
        .band_valid(band_valid), .band_ready(band_ready), .frame_last(frame_last),
        .frame_id(frame_id), .frame_filter(frame_filter), .frame_error(frame_error)
    );
endmodule
