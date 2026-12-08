`timescale 1ns/1ps

// Pin-level validation wrapper. Replace the ILA consumer with the VGA team's
// module, or instantiate fft_audio_top directly in their top-level design.
module fft_spectrum_board #(
    parameter integer NUM_BANDS = 32
) (
    input wire clk, reset_n, mic_data, sw_highpass, sw_lowpass250,
    output wire mic_clk, mic_lrsel,
    output wire aud_pwm, aud_sd,
    output wire led_frame, led_error
);
    wire [7:0] band_index;
    wire [8:0] band_count;
    wire [63:0] original_power, filtered_power;
    wire band_valid, frame_last, data_reset;
    wire [1:0] frame_filter;
    wire [31:0] frame_id;
    fft_audio_top #(.NUM_BANDS(NUM_BANDS)) capture (
        .clk(clk), .reset_n(reset_n), .mic_data(mic_data), .sw_highpass(sw_highpass),
        .sw_lowpass250(sw_lowpass250),
        .mic_clk(mic_clk), .mic_lrsel(mic_lrsel),
        .band_index(band_index), .band_count(band_count),
        .original_power(original_power), .filtered_power(filtered_power),
        .band_valid(band_valid), .band_ready(1'b1), .frame_last(frame_last),
        .frame_id(frame_id), .frame_filter(frame_filter),
        .data_reset(data_reset), .data_error(led_error)
    );
    // The physical amplifier is held disabled. No PWM generator is present.
    assign aud_pwm = 1'b0;
    assign aud_sd = 1'b0;
    assign led_frame = !data_reset && frame_id[4];
    // probe0[180:0] = valid, last, selected filter[1:0], frame id, count, index,
    //                    original power, filtered power.
    spectrum_ila observer (
        .clk(clk),
        .probe0({band_valid, frame_last, frame_filter, frame_id, band_count,
                 band_index, original_power, filtered_power})
    );
endmodule
