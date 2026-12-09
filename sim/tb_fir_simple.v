`timescale 1ns/1ps

module tb_fir_simple;

    // Clock: 100 MHz
    reg clk = 0;
    always #5 clk = ~clk;

    // Inputs to the FIR
    reg               rst       = 1;
    reg               highpass  = 0;   // 0 = low-pass, 1 = high-pass
    reg               in_valid  = 0;
    reg signed [15:0] in_sample = 0;

    // Outputs from the FIR
    wire signed [15:0] out_sample;
    wire               out_valid;

    audio_fir dut (
        .clk(clk), .rst(rst),
        .highpass(highpass), .bass(1'b0),
        .in_valid(in_valid), .in_sample(in_sample),
        .out_sample(out_sample), .out_valid(out_valid)
    );

    // Send one sample: a one-clock valid pulse, then wait for the FIR to finish
    task send(input signed [15:0] s);
        begin
            @(posedge clk);
            in_sample <= s;
            in_valid  <= 1;
            @(posedge clk);
            in_valid  <= 0;
            repeat (200) @(posedge clk);   // FIR needs 131 clocks
        end
    endtask

    integer i;

    initial begin
        repeat (5) @(posedge clk);
        rst <= 0;

        // Test 1: low-pass, constant 1000 → passes
        highpass = 0;
        for (i = 0; i < 200; i = i + 1)
            send(1000);
        $display("Test 1, low-pass, constant: %0d (expect about 1000)", out_sample);

        // Test 2: high-pass, constant 1000 → removed
        highpass = 1;
        for (i = 0; i < 200; i = i + 1)
            send(1000);
        $display("Test 2, high-pass, constant: %0d (expect about 0)", out_sample);

        // Test 3: low-pass, +1000/-1000 flipping every sample (8 kHz) → removed
        highpass = 0;
        for (i = 0; i < 200; i = i + 1)
            if (i % 2 == 1) send(1000);
            else            send(-1000);
        $display("Test 3, low-pass, 8 kHz: %0d (expect about 0)", out_sample);

        $finish;
    end

endmodule