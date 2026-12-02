`timescale 1ns / 1ps
`default_nettype none

// Thin consumer for Tim's fft_audio_top band stream (FFT-V1 interface unchanged).
// Assembles one complete frame, scales 64-bit powers to 6-bit bar heights.
// band_ready is held high so the mic FIFO is not stalled (see spectrum_interface.md).
module spectrum_frame_buf #(
    parameter integer NUM_BANDS = 32,
    parameter USE_FILTERED = 1  // 1 = filtered_power, 0 = original_power
) (
    input  wire        clk,
    input  wire        rst,             // active-high (VGA top rst)
    // Tim's fft_audio_top stream
    input  wire [7:0]  band_index,
    input  wire [63:0] original_power,
    input  wire [63:0] filtered_power,
    input  wire        band_valid,
    output wire        band_ready,
    input  wire        frame_last,
    input  wire        data_reset,
    input  wire        data_error,
    // display
    output reg  [NUM_BANDS*6-1:0] heights = {(NUM_BANDS*6){1'b0}},
    output reg         frame_pulse = 1'b0,
    output wire        error_sticky
);
    assign band_ready   = 1'b1;
    assign error_sticky = data_error;

    reg [NUM_BANDS*6-1:0] scratch = {(NUM_BANDS*6){1'b0}};

    function automatic [5:0] power_to_height(input [63:0] p);
        integer i;
        begin
            power_to_height = 6'd0;
            for (i = 0; i < 64; i = i + 1)
                if (p[i]) power_to_height = i[5:0];
        end
    endfunction

    wire [63:0] power_sel = USE_FILTERED ? filtered_power : original_power;
    wire [5:0]  h_now     = power_to_height(power_sel);
    wire        accept    = band_valid && band_ready;
    wire        kill      = rst || data_reset;

    reg [NUM_BANDS*6-1:0] scratch_next;
    always @(*) begin
        scratch_next = scratch;
        if (accept && (band_index < NUM_BANDS))
            scratch_next[band_index*6 +: 6] = h_now;
    end

    always @(posedge clk) begin
        frame_pulse <= 1'b0;
        if (kill) begin
            scratch <= {(NUM_BANDS*6){1'b0}};
            if (rst) heights <= {(NUM_BANDS*6){1'b0}};
        end else if (accept) begin
            scratch <= scratch_next;
            if (frame_last) begin
                heights     <= scratch_next;
                frame_pulse <= 1'b1;
            end
        end
    end
endmodule

`default_nettype wire
