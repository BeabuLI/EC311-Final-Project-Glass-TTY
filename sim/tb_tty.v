`timescale 1ns / 1ps
`default_nettype none

// Self-check: bit-bang UART "HI\r" into tty_top and verify text RAM + DAC activity.
module tb_tty;
    localparam CLK_HZ = 27_000_000;
    localparam BAUD   = 115200;
    localparam real CLK_NS = 1e9 / CLK_HZ;
    localparam integer BIT_CLKS = CLK_HZ / BAUD;

    reg clk = 0;
    reg rst = 1;
    reg uart_rx = 1;

    wire [7:0] dac_code;
    wire r270, r330, r470;
    wire [5:0] cursor_col;
    wire [4:0] cursor_row;
    wire active_video;

    tty_top #(
        .CLK_HZ(CLK_HZ),
        .BAUD  (BAUD)
    ) dut (
        .clk         (clk),
        .rst         (rst),
        .uart_rx     (uart_rx),
        .dac_code    (dac_code),
        .dac_r270    (r270),
        .dac_r330    (r330),
        .dac_r470    (r470),
        .cursor_col  (cursor_col),
        .cursor_row  (cursor_row),
        .active_video(active_video)
    );

    always #(CLK_NS / 2.0) clk = ~clk;

    task automatic send_byte(input [7:0] b);
        integer k;
        begin
            // start
            uart_rx = 0;
            repeat (BIT_CLKS) @(posedge clk);
            for (k = 0; k < 8; k = k + 1) begin
                uart_rx = b[k];
                repeat (BIT_CLKS) @(posedge clk);
            end
            // stop
            uart_rx = 1;
            repeat (BIT_CLKS) @(posedge clk);
        end
    endtask

    integer white_hits;
    integer errors;

    initial begin
        errors = 0;
        white_hits = 0;
        $dumpfile("tb_tty.vcd");
        $dumpvars(0, tb_tty);

        repeat (20) @(posedge clk);
        rst = 0;
        repeat (100) @(posedge clk);

        send_byte("H");
        send_byte("I");
        send_byte(8'h0D);

        // allow RX FSMs to settle
        repeat (BIT_CLKS * 4) @(posedge clk);

        if (dut.u_term.mem[0] !== "H") begin
            $display("FAIL mem[0]=%h expected 'H'", dut.u_term.mem[0]);
            errors = errors + 1;
        end
        if (dut.u_term.mem[1] !== "I") begin
            $display("FAIL mem[1]=%h expected 'I'", dut.u_term.mem[1]);
            errors = errors + 1;
        end
        if (cursor_row !== 5'd1 || cursor_col !== 6'd0) begin
            $display("FAIL cursor=(%0d,%0d) expected (0,1)", cursor_col, cursor_row);
            errors = errors + 1;
        end

        // wait through some active video; expect white pixels for glyphs
        repeat (50_000) begin
            @(posedge clk);
            if (active_video && dac_code == 8'd255)
                white_hits = white_hits + 1;
        end

        if (white_hits < 10) begin
            $display("FAIL expected white DAC samples during active video, got %0d", white_hits);
            errors = errors + 1;
        end

        if (errors == 0)
            $display("PASS tty_test: UART->text RAM->NTSC DAC path ok (white_hits=%0d)", white_hits);
        else
            $display("FAIL tty_test: %0d error(s)", errors);

        $finish;
    end
endmodule

`default_nettype wire
