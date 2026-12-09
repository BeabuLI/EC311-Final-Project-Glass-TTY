`timescale 1ns/1ps
module pcm_fifo_tb;
    reg clk = 0, rst = 1, push = 0, pop = 0;
    reg [15:0] data_in = 0;
    wire [15:0] data_out;
    wire empty, full;
    wire [9:0] count;
    reg [3:0] phase = 0;
    reg [63:0] read_history = 0;
    reg done = 0;
    always #5 clk = ~clk; // 100 MHz
    pcm_fifo dut (.*);

    // Keep the four accepted reads visible after they have left the FIFO.
    always @(posedge clk)
        if (!rst && pop && !empty) read_history <= {read_history[47:0], data_out};

    initial begin
        #20 rst = 0; phase = 1;
        // Store 10, 20, 30. The head remains 10; count rises to 3.
        push = 1; data_in = 10;
        #10 data_in = 20;
        #10 data_in = 30;
        #10 push = 0;
        #20 phase = 2; pop = 1;
        #10 pop = 0; // Read 10; head=20, count=2.
        #20 phase = 3; push = 1; pop = 1; data_in = 40;
        #10 push = 0; pop = 0; // Read 20 and append 40; count stays 2.
        #20 phase = 4; pop = 1;
        #20 pop = 0; // Read 30 then 40; empty=1, count=0.
        #20 phase = 5; pop = 1;
        #20 pop = 0; // Popping an empty FIFO does nothing.
        #20 phase = 6; push = 1; data_in = 99;
        #10 push = 0;
        #20 rst = 1; // Reset discards the unread 99.
        #20 rst = 0;
        #20 done = 1;
        // read_history = 000a_0014_001e_0028 (hex). Ignore data_out when empty.
        $display("DONE pcm_fifo_tb: inspect phase, count and read_history");
        $finish;
    end
endmodule
