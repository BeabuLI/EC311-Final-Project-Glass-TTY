`timescale 1ns / 1ps
`default_nettype none

// Groups Tim's 256 FFT-bin powers (fft_audio_top with NUM_BANDS = 256,
// 31.25 Hz per bin) into 32 display bars, linear or log frequency.
//   log_mode = 0: bar b = bins 8b..8b+7 (250 Hz bars, same as Tim's 32 bands)
//   log_mode = 1: 32 quarter-octave bars, 31.25 Hz .. 8 kHz, 4 per octave.
//                 Octave edges at bars 0,4,8,..,32 = 31,63,125,250,500,1k,2k,4k,8k.
//                 Below ~250 Hz a quarter-octave is narrower than one bin, so
//                 bars 0-11 use single bins and some repeat (see table).
// Powers are SUMMED over each bar's bins (total energy per bar), in linear
// units, before power_to_db. Max 40 bins x 53-bit bin power < 2^59: no overflow.
//
// Same stream interface on both sides (index, original/filtered power,
// valid/ready, last), so spectrum_frame_buf / power_to_db are unchanged.
//   1. COLLECT: accept 256 bins into two RAMs (in_ready = 1).
//   2. on the last bin: latch log_mode for the whole frame, then for each bar
//      add up its bins from RAM (SUM) and send it (EMIT), bar 0..31.
//   in_ready is 0 during SUM/EMIT; Tim's stream waits (about 400 clocks per
//   frame in total, vs 3.2 million between frames).
module log_bands #(
    parameter integer NBARS = 32
) (
    input  wire        clk,
    input  wire        rst,            // active high (top rst or Tim data_reset)
    input  wire        log_mode,       // 1 = log bars ("log"), 0 = linear ("lin")
    // in: 256 bins from fft_audio_top
    input  wire [7:0]  in_index,
    input  wire [63:0] in_original,
    input  wire [63:0] in_filtered,
    input  wire        in_valid,
    output wire        in_ready,
    input  wire        in_last,
    // out: NBARS bars to spectrum_frame_buf
    output reg  [7:0]  out_index    = 8'd0,
    output reg  [63:0] out_original = 64'd0,
    output reg  [63:0] out_filtered = 64'd0,
    output reg         out_valid    = 1'b0,
    input  wire        out_ready,
    output reg         out_last     = 1'b0
);
    // first and last bin of bar b: {first, last}
    function [15:0] bar_range(input mode, input [4:0] b);
        reg [15:0] r;
        begin
            if (!mode) r = {b, 3'd0, b, 3'd7};            // 8b .. 8b+7
            else case (b)
            // bins ceil(2^(b/4)) .. ceil(2^((b+1)/4))-1; if empty, the nearest bin
            5'd0 : r = {8'd1  , 8'd1  };  5'd1 : r = {8'd1  , 8'd1  };  5'd2 : r = {8'd2  , 8'd2  };  5'd3 : r = {8'd2  , 8'd2  };
            5'd4 : r = {8'd2  , 8'd2  };  5'd5 : r = {8'd3  , 8'd3  };  5'd6 : r = {8'd3  , 8'd3  };  5'd7 : r = {8'd4  , 8'd4  };
            5'd8 : r = {8'd4  , 8'd4  };  5'd9 : r = {8'd5  , 8'd5  };  5'd10: r = {8'd6  , 8'd6  };  5'd11: r = {8'd7  , 8'd7  };
            5'd12: r = {8'd8  , 8'd9  };  5'd13: r = {8'd10 , 8'd11 };  5'd14: r = {8'd12 , 8'd13 };  5'd15: r = {8'd14 , 8'd15 };
            5'd16: r = {8'd16 , 8'd19 };  5'd17: r = {8'd20 , 8'd22 };  5'd18: r = {8'd23 , 8'd26 };  5'd19: r = {8'd27 , 8'd31 };
            5'd20: r = {8'd32 , 8'd38 };  5'd21: r = {8'd39 , 8'd45 };  5'd22: r = {8'd46 , 8'd53 };  5'd23: r = {8'd54 , 8'd63 };
            5'd24: r = {8'd64 , 8'd76 };  5'd25: r = {8'd77 , 8'd90 };  5'd26: r = {8'd91 , 8'd107};  5'd27: r = {8'd108, 8'd127};
            5'd28: r = {8'd128, 8'd152};  5'd29: r = {8'd153, 8'd181};  5'd30: r = {8'd182, 8'd215};  5'd31: r = {8'd216, 8'd255};
            default: r = 16'd0;
            endcase
            bar_range = r;
        end
    endfunction

    // ---- bin storage: written while collecting, read while summing ----
    reg [63:0] orig_ram [0:255];
    reg [63:0] filt_ram [0:255];
    reg [7:0]  rd_bin = 8'd0;
    reg [63:0] orig_q = 64'd0, filt_q = 64'd0;

    localparam COLLECT = 2'd0, SUM = 2'd1, EMIT = 2'd2;
    reg [1:0] state = COLLECT;

    assign in_ready = (state == COLLECT) && !rst;

    always @(posedge clk)
        if (in_valid && in_ready) begin
            orig_ram[in_index] <= in_original;
            filt_ram[in_index] <= in_filtered;
        end

    always @(posedge clk) begin
        orig_q <= orig_ram[rd_bin];
        filt_q <= filt_ram[rd_bin];
    end

    // ---- summing ----
    reg        mode = 1'b0;            // log_mode, held for the whole frame
    reg [4:0]  bar = 5'd0;
    reg [7:0]  bin = 8'd0, bin_last = 8'd0;
    reg        issuing = 1'b0;         // still requesting bins of this bar
    reg        rv1 = 1'b0, rl1 = 1'b0; // rd_bin holds a bin (and is it the last)
    reg        rv2 = 1'b0, rl2 = 1'b0; // orig_q/filt_q hold that bin
    reg [63:0] acc_o = 64'd0, acc_f = 64'd0;

    wire [15:0] first_range = bar_range(log_mode, 5'd0);
    wire [15:0] next_range  = bar_range(mode, bar + 5'd1);

    always @(posedge clk) begin
        if (rst) begin
            state <= COLLECT; out_valid <= 1'b0; out_last <= 1'b0;
            issuing <= 1'b0; rv1 <= 1'b0; rl1 <= 1'b0; rv2 <= 1'b0; rl2 <= 1'b0;
        end else case (state)
            COLLECT: if (in_valid && in_last) begin
                mode <= log_mode;
                bar  <= 5'd0;
                bin  <= first_range[15:8];
                bin_last <= first_range[7:0];
                issuing <= 1'b1;
                acc_o <= 64'd0; acc_f <= 64'd0;
                rv1 <= 1'b0; rl1 <= 1'b0; rv2 <= 1'b0; rl2 <= 1'b0;
                state <= SUM;
            end

            SUM: begin
                // request one bin per clock
                rv1 <= issuing;
                rl1 <= issuing && (bin == bin_last);
                if (issuing) begin
                    rd_bin <= bin;
                    if (bin == bin_last) issuing <= 1'b0;
                    else                 bin <= bin + 8'd1;
                end
                // its data arrives two clocks later
                rv2 <= rv1; rl2 <= rl1;
                if (rv2) begin
                    acc_o <= acc_o + orig_q;
                    acc_f <= acc_f + filt_q;
                end
                if (rv2 && rl2) begin
                    out_index    <= {3'd0, bar};
                    out_original <= acc_o + orig_q;
                    out_filtered <= acc_f + filt_q;
                    out_last     <= (bar == NBARS - 1);
                    out_valid    <= 1'b1;
                    state        <= EMIT;
                end
            end

            EMIT: if (out_ready) begin
                out_valid <= 1'b0;
                if (out_last) begin
                    out_last <= 1'b0;
                    state <= COLLECT;
                end else begin
                    bar <= bar + 5'd1;
                    bin <= next_range[15:8];
                    bin_last <= next_range[7:0];
                    issuing <= 1'b1;
                    acc_o <= 64'd0; acc_f <= 64'd0;
                    state <= SUM;
                end
            end

            default: state <= COLLECT;
        endcase
    end
endmodule

`default_nettype wire
