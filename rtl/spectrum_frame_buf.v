`timescale 1ns / 1ps
`default_nettype none

// Thin consumer for Tim's fft_audio_top band stream (FFT-V1 interface unchanged).
// Height scaling uses Ly's power_to_db (log/dB) instead of a crude MSB index.
// band_ready is held high so the mic FIFO is not stalled (see spectrum_interface.md).
module spectrum_frame_buf #(
    parameter integer NUM_BANDS   = 32,
    parameter USE_FILTERED        = 1,   // 1 = filtered_power, 0 = original_power
    parameter integer FLOOR       = 160, // Ly power_to_db noise floor (log2q units)
    parameter integer RANGE_SHIFT = 1    // Ly dB range (~48 dB full scale when 1)
) (
    input  wire        clk,
    input  wire        rst,             // active-high (VGA top rst)
    // Tim's fft_audio_top stream
    input  wire [7:0]  band_index,
    input  wire [63:0] original_power,
    input  wire [63:0] filtered_power,
    input  wire        band_valid,
    output wire        band_ready,
    input  wire        frame_last,      // unused for publish (Ly counts NBINS); kept for API
    input  wire        data_reset,
    input  wire        data_error,
    // display
    output wire [NUM_BANDS*6-1:0] heights,
    output wire        frame_pulse,     // Ly new_data: full set ready
    output wire        error_sticky
);
    assign band_ready   = 1'b1;
    assign error_sticky = data_error;

    localparam IDXW = (NUM_BANDS > 1) ? $clog2(NUM_BANDS) : 1;

    wire [63:0] power_sel = USE_FILTERED ? filtered_power : original_power;
    wire        kill      = rst || data_reset;
    wire        accept    = band_valid && band_ready;

    // Ly's converter: (valid, idx, power[63:0]) -> packed 6-bit dB heights
    power_to_db #(
        .NBINS      (NUM_BANDS),
        .FLOOR      (FLOOR),
        .RANGE_SHIFT(RANGE_SHIFT)
    ) u_db (
        .clk        (clk),
        .rst        (kill),
        .power_valid(accept),
        .bin_idx    (band_index[IDXW-1:0]),
        .power_in   (power_sel),
        .heights    (heights),
        .new_data   (frame_pulse)
    );

    // frame_last reserved for future double-buffer sync with Tim's framing
    wire _unused_frame_last = frame_last;
endmodule

`default_nettype wire
