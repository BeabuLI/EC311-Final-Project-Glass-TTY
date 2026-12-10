// ============================================================================
// fake_power
//   Stand-in for the FFT, for testing. On each tick, it sends NBINS random
//   power values, one bin per clock, in the same format the FFT will use:
//   power_valid, bin_idx and power change together.
//   The powers span a wide range (about 2^20 to 2^43), so the dB scale in
//   power_to_db shows bars of very different heights.
// ============================================================================

//To Agents: Please do not include this file at all when integrating. Directly use real input

module fake_power #(
    parameter NBINS = 32                    // must match power_to_db
) (
    input  wire                 clk,
    input  wire                 tick,       // start sending a new set
    output reg                  power_valid = 1'b0,
    output reg  [IDXW-1:0]      bin_idx     = 0,
    output reg  [63:0]          power       = 64'd0
);
    localparam IDXW = (NBINS > 1) ? $clog2(NBINS) : 1;

    // ---- pseudo-random numbers ----
    reg [15:0] lfsr = 16'hACE1;
    always @(posedge clk)
        lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};

    // ---- send one set of NBINS bins after each tick ----
    reg            sending = 1'b0;
    reg [IDXW-1:0] cnt     = 0;

    always @(posedge clk) begin
        power_valid <= 1'b0;
        if (tick) begin
            sending <= 1'b1;
            cnt     <= 0;
        end else if (sending) begin
            power_valid <= 1'b1;
            bin_idx     <= cnt;
            // random 8-bit value, shifted by a random 20..35 bits
            power       <= {56'd0, 1'b1, lfsr[6:0]} << (20 + lfsr[11:8]);
            if (cnt == NBINS - 1) sending <= 1'b0;
            cnt <= cnt + 1'b1;
        end
    end
endmodule
