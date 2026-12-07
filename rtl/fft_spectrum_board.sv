`timescale 1ns/1ps

// Pin-level validation wrapper. Replace the ILA consumer with the VGA team's
// module, or instantiate fft_audio_top directly in their top-level design.
module fft_spectrum_board #(
    parameter integer NUM_BANDS = 32
) (
    input wire clk, reset_n, mic_data, sw_highpass,
    input wire sw_audio_en,     // SW1: speaker on/off
    input wire sw_audio_filt,   // SW2: 0 = raw mic audio, 1 = FIR output (SW0 picks LP/HP)
    output wire mic_clk, mic_lrsel,
    output wire aud_pwm, aud_sd,
    output wire led_frame, led_error,
    output wire led_audio       // LD2: lit while the speaker output is enabled
);
    wire [7:0] band_index;
    wire [8:0] band_count;
    wire [63:0] original_power, filtered_power;
    wire band_valid, frame_last, frame_filter, data_reset;
    wire [31:0] frame_id;

    fft_audio_top #(.NUM_BANDS(NUM_BANDS)) capture (
        .clk(clk), .reset_n(reset_n), .mic_data(mic_data), .sw_highpass(sw_highpass),
        .mic_clk(mic_clk), .mic_lrsel(mic_lrsel),
        .band_index(band_index), .band_count(band_count),
        .original_power(original_power), .filtered_power(filtered_power),
        .band_valid(band_valid), .band_ready(1'b1), .frame_last(frame_last),
        .frame_id(frame_id), .frame_filter(frame_filter),
        .data_reset(data_reset), .data_error(led_error)
    );

    // Audio playback: second PDM capture on the shared MIC_DATA pin -> FIR
    // (fir/audio_out.v, fir/audio_fir.v) -> sigma-delta bit stream.
    wire pwm_bit, audio_active;
    audio_out playback (
        .clk(clk), .reset_n(reset_n), .mic_data(mic_data),
        .enable(sw_audio_en), .highpass(sw_highpass), .filtered(sw_audio_filt),
        .aud_pwm(pwm_bit), .active(audio_active)
    );
    // Push-pull: the 100 MHz sigma-delta stream is too fast for an open-drain
    // output relying on the board pull-up.
    assign aud_pwm = pwm_bit;
    assign aud_sd = audio_active;   // amplifier shutdown is active low
    assign led_audio = audio_active;
    assign led_frame = !data_reset && frame_id[4];
    // probe0[179:0] = valid, last, selected filter, frame id, count, index,
    //  original power, filtered power.

    spectrum_ila observer (
        .clk(clk),
        .probe0({band_valid, frame_last, frame_filter, frame_id, band_count,
                 band_index, original_power, filtered_power})
    );
endmodule
