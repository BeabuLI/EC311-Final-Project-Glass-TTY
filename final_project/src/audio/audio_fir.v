`timescale 1ns / 1ps
`default_nettype none

// 127-tap FIR for the 16 kHz microphone audio, one multiplier reused per tap.
// Taps come from Tim's filter banks (audio_output/make_fir.py): fir_lp.mem = bank0
// (low-pass, 2 kHz), fir_hp.mem = bank1 (high-pass), fir_bass.mem = lowpass_250hz
// (low-pass, 250 Hz). Q1.17, 18-bit signed.
// One sample takes NTAPS + 4 clocks (131 at 100 MHz = 1.3 us); samples
// arrive every 6250 clocks. A sample that arrives while busy is dropped.
// y[n] = sum_{i=0}^{NTAPS-1} h[i] * x[n-i], rounded and saturated to 16 bits.
// Group delay 63 samples (3.9 ms).
module audio_fir #(
    parameter integer NTAPS = 127,             // <= 128
    parameter LP_FILE = "fir_lp.mem",
    parameter HP_FILE = "fir_hp.mem",
    parameter BASS_FILE = "fir_bass.mem"
) (
    input  wire               clk,
    input  wire               rst,
    input  wire               highpass,        // bank for the next sample
    input  wire               bass,            // 1 = 250 Hz low-pass (overrides highpass)
    input  wire               in_valid,
    input  wire signed [15:0] in_sample,
    output reg  signed [15:0] out_sample = 16'sd0,
    output reg                out_valid  = 1'b0
);
    reg signed [15:0] xbuf [0:127];            // last 128 input samples
    reg signed [17:0] h_lp [0:127];
    reg signed [17:0] h_hp [0:127];
    reg signed [17:0] h_bass [0:127];
    integer k;
    initial begin
        for (k = 0; k < 128; k = k + 1) xbuf[k] = 16'sd0;
        $readmemh(LP_FILE, h_lp);
        $readmemh(HP_FILE, h_hp);
        $readmemh(BASS_FILE, h_bass);
    end

    reg       busy = 1'b0;
    reg [1:0] bank = 2'd0;                     // 0 = lp, 1 = hp, 2 = bass
    reg [6:0] wp = 7'd0, base = 7'd0, tap = 7'd0;

    // stage A: read x[n-tap] and h[tap]; stage B: multiply; stage C: accumulate
    reg               run_a = 1'b0, last_a = 1'b0, run_b = 1'b0, last_b = 1'b0, done_c = 1'b0;
    reg signed [15:0] x_a = 16'sd0;
    reg signed [17:0] h_a = 18'sd0;
    reg signed [33:0] prod_b = 34'sd0;
    reg signed [47:0] acc = 48'sd0;

    wire start = in_valid && !busy;

    always @(posedge clk)
        if (start) xbuf[wp] <= in_sample;

    // rounded Q1.17 -> integer, saturated to 16 bits
    wire signed [47:0] acc_r  = acc + 48'sd65536;
    wire signed [30:0] acc_sh = acc_r[47:17];
    wire signed [15:0] acc_sat = (acc_sh > 31'sd32767)  ? 16'sh7fff :
                                 (acc_sh < -31'sd32768) ? 16'sh8000 : acc_sh[15:0];

    always @(posedge clk) begin
        if (rst) begin
            busy <= 1'b0; wp <= 7'd0; tap <= 7'd0;
            run_a <= 1'b0; last_a <= 1'b0; run_b <= 1'b0; last_b <= 1'b0; done_c <= 1'b0;
            acc <= 48'sd0; out_valid <= 1'b0; out_sample <= 16'sd0;
        end else begin
            out_valid <= 1'b0;

            if (start) begin
                busy <= 1'b1;
                bank <= bass ? 2'd2 : {1'b0, highpass};
                base <= wp;
                wp   <= wp + 7'd1;
                tap  <= 7'd0;
                acc  <= 48'sd0;
            end

            // stage A (runs while issuing taps; xbuf[base] was written last clock)
            run_a  <= busy && !done_c && (tap < NTAPS);
            last_a <= busy && !done_c && (tap == NTAPS - 1);
            x_a    <= xbuf[base - tap];
            h_a    <= (bank == 2'd2) ? h_bass[tap] : bank[0] ? h_hp[tap] : h_lp[tap];
            if (busy && tap < NTAPS) tap <= tap + 7'd1;

            // stage B
            run_b  <= run_a;
            last_b <= run_a && last_a;
            prod_b <= x_a * h_a;

            // stage C
            if (run_b) acc <= acc + {{14{prod_b[33]}}, prod_b};
            done_c <= last_b;

            // result
            if (done_c) begin
                out_sample <= acc_sat;
                out_valid  <= 1'b1;
                busy       <= 1'b0;
            end
        end
    end
endmodule

`default_nettype wire
