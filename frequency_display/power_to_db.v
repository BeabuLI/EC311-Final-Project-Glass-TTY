// ============================================================================
// power_to_db  (from origin/ly frequency_display/power_to_db.v)
//   Converts FFT bin powers (64-bit) to 6-bit bar heights on a dB (log) scale.
//   - One bin is accepted per clock when power_valid = 1 (any order).
//   - After NBINS bins have arrived, the complete set is published on
//     `heights` together with a 1-clock `new_data` pulse.
//   - Not pipelined: each conversion happens within one clock cycle.
//
//   Scale: log2q counts in 1/8 of a doubling of power (~0.38 dB per step).
//          RANGE_SHIFT = 0 -> ~0.38 dB per height step (~24 dB full range)
//          RANGE_SHIFT = 1 -> ~0.75 dB per height step (~48 dB full range)
//          RANGE_SHIFT = 2 -> ~1.5  dB per height step (~96 dB full range)
//
//   Note: IDXW promoted to a parameter (was localparam after ports) so tools
//   that bind ports earlier (iverilog) elaborate cleanly. Logic unchanged.
// ============================================================================
module power_to_db #(
    parameter NBINS       = 32,        // 8, 16, 32, 64 or 128
    parameter FLOOR       = 160,       // log2q value shown as height 0 (tune to the noise level)
    parameter RANGE_SHIFT = 1,         // see the scale notes above
    parameter IDXW        = (NBINS > 1) ? $clog2(NBINS) : 1
) (
    input  wire                 clk,
    input  wire                 rst,           // synchronous reset, active high
    input  wire                 power_valid,   // 1 when power_in holds a new bin
    input  wire [IDXW-1:0]      bin_idx,       // which bin (0 .. NBINS-1)
    input  wire [63:0]          power_in,      // the bin's power (re^2 + im^2)
    output reg  [NBINS*6-1:0]   heights,       // bar j = heights[j*6 +: 6]
    output reg                  new_data       // 1-clock pulse: a new full set is ready
);
    // ---- log2 of a 64-bit power, in units of 1/8 (result 0..511) ----
    function [8:0] log2q(input [63:0] p);
        integer b;
        reg [5:0] k;
        reg       found;
        begin
            k = 0; found = 0;
            for (b = 63; b >= 0; b = b - 1)              // find the highest 1 bit
                if (!found && p[b]) begin k = b; found = 1; end
            log2q = {k, 3'b000} +                        // whole part, times 8
                    ((k >= 3) ? ((p >> (k - 3)) & 64'd7)  // the 3 bits after it
                              : ((p << (3 - k)) & 64'd7));
        end
    endfunction

    // ---- convert the current bin to a 6-bit height ----
    wire [8:0] L      = log2q(power_in);
    wire [9:0] diff   = (L > FLOOR) ? (L - FLOOR) : 10'd0;
    wire [9:0] step   = diff >> RANGE_SHIFT;
    wire [5:0] height = (step > 10'd63) ? 6'd63 : step[5:0];

    // ---- collect bins; publish when a full set has arrived ----
    reg [NBINS*6-1:0] work;            // the set being filled in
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
