// Check if the computation can be completed in one cycle in vivado, if not, use pipelining.
//============================================================================
// power_to_db
//   Converts FFT bin powers to 6-bit bar heights on a decibel (log) scale.
//   - One bin is accepted per clock when power_valid = 1 (any order).
//   - After NBINS bins have arrived, the complete set is published on
//     `heights` together with a 1-clock `new_data` pulse.
//   - Not pipelined: the conversion happens within one clock cycle.
//
//   Scale: each step of log2q is 1/8 of a doubling of power (~0.38 dB).
//          Each height step = 2^RANGE_SHIFT log2q steps
//          (RANGE_SHIFT = 1 -> ~0.75 dB per step, 64 steps ~ 48 dB range).
// ============================================================================
module power_to_db #(
    parameter NBINS       = 32,        // 8, 16, 32, 64 or 128
    parameter PWIDTH      = 64,        // width of the power input
    parameter FLOOR       = 160,       // log2q value shown as height 0 (tune to the noise level)
    parameter RANGE_SHIFT = 1          // 0: ~0.38 dB/step, 1: ~0.75 dB/step, 2: ~1.5 dB/step
) (
    input  wire                     clk,
    input  wire                     rst,           // synchronous, active high
    input  wire                     power_valid,   // 1 when power_in holds a new bin
    input  wire [IDXW-1:0]          bin_idx,       // which bin (0 .. NBINS-1)
    input  wire [PWIDTH-1:0]        power_in,
    output reg  [NBINS*6-1:0]       heights,       // bar j = heights[j*6 +: 6]
    output reg                      new_data       // 1-clock pulse: a new full set is ready
);
    localparam IDXW = (NBINS > 1) ? $clog2(NBINS) : 1;
    localparam KW   = $clog2(PWIDTH);              // bits to hold the highest-bit position
    localparam LW   = KW + 3;                      // log2q width (whole part + 3 fraction bits)

    // ---- log2 of the power, in units of 1/8 ----
    function [LW-1:0] log2q(input [PWIDTH-1:0] p);
        integer b;
        reg [KW-1:0] k;
        reg          found;
        begin
            k = 0; found = 0;
            for (b = PWIDTH - 1; b >= 0; b = b - 1)          // highest 1 bit
                if (!found && p[b]) begin k = b; found = 1; end
            log2q = {k, 3'b000} +
                    ((k >= 3) ? ((p >> (k - 3)) & 7)          // 3 bits after it
                              : ((p << (3 - k)) & 7));
        end
    endfunction

    // ---- convert the current bin to a 6-bit height ----
    wire [LW-1:0] L      = log2q(power_in);
    wire [LW:0]   diff   = (L > FLOOR) ? (L - FLOOR) : 0;
    wire [LW:0]   step   = diff >> RANGE_SHIFT;
    wire [5:0]    height = (step > 63) ? 6'd63 : step[5:0];

    // ---- collect bins; publish when a full set has arrived ----
    reg [NBINS*6-1:0] work;            // set being filled in
    reg [IDXW:0]      count;           // how many bins received so far

    reg [NBINS*6-1:0] work_next;       // work, with the current bin inserted
    always @(*) begin
        work_next = work;
        work_next[bin_idx*6 +: 6] = height;
    end

    always @(posedge clk) begin
        new_data <= 1'b0;
        if (rst) begin
            work    <= 0;
            heights <= 0;
            count   <= 0;
        end else if (power_valid) begin
            work <= work_next;
            if (count == NBINS - 1) begin          // this was the last bin of the set
                heights  <= work_next;             // publish all bins at once
                new_data <= 1'b1;
                count    <= 0;
            end else
                count <= count + 1'b1;
        end
    end
endmodule
