module power_to_db #(
    parameter NBINS       = 32,        // 8, 16, 32, 64 or 128
    parameter FLOOR       = 160,       // log2q value shown as height 0
    parameter RANGE_SHIFT = 1          // 0: ~24 dB, 1: ~48 dB, 2: ~96 dB full range
) (
    input  wire                 clk,
    input  wire                 rst,
    input  wire                 power_valid,
    input  wire [IDXW-1:0]      bin_idx,
    input  wire [63:0]          power_in,      // always 64 bits
    output reg  [NBINS*6-1:0]   heights,
    output reg                  new_data
);
    localparam IDXW = (NBINS > 1) ? $clog2(NBINS) : 1;

    // ---- log2 of a 64-bit power, in units of 1/8 (result 0..511) ----
    function [8:0] log2q(input [63:0] p);
        integer b;
        reg [5:0] k;
        reg       found;
        begin
            k = 0; found = 0;
            for (b = 63; b >= 0; b = b - 1)
                if (!found && p[b]) begin k = b; found = 1; end
            log2q = {k, 3'b000} +
                    ((k >= 3) ? ((p >> (k - 3)) & 64'd7)
                              : ((p << (3 - k)) & 64'd7));
        end
    endfunction

    // ---- convert the current bin to a 6-bit height ----
    wire [8:0] L      = log2q(power_in);
    wire [9:0] diff   = (L > FLOOR) ? (L - FLOOR) : 10'd0;
    wire [9:0] step   = diff >> RANGE_SHIFT;
    wire [5:0] height = (step > 10'd63) ? 6'd63 : step[5:0];

    // ---- collect bins; publish when a full set has arrived ----
    reg [NBINS*6-1:0] work;
    reg [IDXW:0]      count;

    reg [NBINS*6-1:0] work_next;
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
            if (count == NBINS - 1) begin
                heights  <= work_next;
                new_data <= 1'b1;
                count    <= 0;
            end else
                count <= count + 1'b1;
        end
    endend
endmodule
