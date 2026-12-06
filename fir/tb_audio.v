`timescale 1ns / 1ps
`default_nettype none

// audio_fir: bit-exact check against a direct-form model, plus tone tests
// (500 Hz / 5 kHz through lp and hp). Run from audio_output/ (fir_*.mem paths).
module tb_audio;
    reg clk = 0;
    always #5 clk = ~clk;

    reg rst = 1, highpass = 0, in_valid = 0;
    reg signed [15:0] in_sample = 0;
    wire signed [15:0] out_sample;
    wire out_valid;

    audio_fir dut (.clk(clk), .rst(rst), .highpass(highpass),
                   .in_valid(in_valid), .in_sample(in_sample),
                   .out_sample(out_sample), .out_valid(out_valid));

    reg signed [17:0] h_lp [0:127], h_hp [0:127];
    initial begin $readmemh("fir_lp.mem", h_lp); $readmemh("fir_hp.mem", h_hp); end

    // reference model
    reg signed [15:0] hist [0:126];
    integer i, errors = 0, nsamp = 0;
    reg signed [63:0] ref_acc, ref_sh;
    reg signed [15:0] expected;

    task automatic push(input signed [15:0] x);
        begin
            for (i = 126; i > 0; i = i - 1) hist[i] = hist[i-1];
            hist[0] = x;
            ref_acc = 0;
            for (i = 0; i < 127; i = i + 1)
                ref_acc = ref_acc + hist[i] * (highpass ? h_hp[i] : h_lp[i]);
            ref_sh = (ref_acc + 64'sd65536) >>> 17;
            expected = (ref_sh > 32767) ? 16'sh7fff : (ref_sh < -32768) ? 16'sh8000 : ref_sh[15:0];

            @(negedge clk); in_sample = x; in_valid = 1;
            @(negedge clk); in_valid = 0;
            while (!out_valid) @(negedge clk);
            if (out_sample !== expected) begin
                errors = errors + 1;
                if (errors < 10) $display("MISMATCH n=%0d got %0d want %0d", nsamp, out_sample, expected);
            end
            nsamp = nsamp + 1;
            repeat (20) @(negedge clk);   // gap (hardware: ~6250 clocks)
        end
    endtask

    // peak |y| over the last 200 of 400 samples of a sine
    integer peak, n;
    task automatic tone(input real f, input hp, output integer pk);
        begin
            highpass = hp;
            pk = 0;
            for (n = 0; n < 400; n = n + 1) begin
                push($rtoi(16000.0 * $sin(2.0 * 3.14159265358979 * f * n / 16000.0)));
                if (n >= 200 && (out_sample > pk || -out_sample > pk))
                    pk = (out_sample < 0) ? -out_sample : out_sample;
            end
        end
    endtask

    integer lp_lo, lp_hi, hp_lo, hp_hi, seed = 7;
    initial begin
        for (i = 0; i < 127; i = i + 1) hist[i] = 0;
        repeat (5) @(negedge clk); rst = 0;

        // impulse, then random full-scale samples on both banks (saturation too)
        highpass = 0; push(16'sd32767);
        for (n = 0; n < 130; n = n + 1) push(0);
        for (n = 0; n < 300; n = n + 1) begin highpass = n[6]; push($random(seed)); end

        tone(500.0, 0, lp_lo); tone(5000.0, 0, lp_hi);
        tone(500.0, 1, hp_lo); tone(5000.0, 1, hp_hi);
        $display("peaks (input 16000): lp 500Hz=%0d 5kHz=%0d | hp 500Hz=%0d 5kHz=%0d",
                 lp_lo, lp_hi, hp_lo, hp_hi);

        if (errors == 0 && lp_lo > 15500 && lp_hi < 50 && hp_lo < 50 && hp_hi > 15500)
            $display("PASS audio: %0d samples bit-exact, lp/hp tones OK", nsamp);
        else
            $display("FAIL audio: %0d mismatches", errors);
        $finish;
    end
endmodule

`default_nettype wire
