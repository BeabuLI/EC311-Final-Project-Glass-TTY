`timescale 1ns / 1ps
// Quick check: VGA line/frame period, sync widths, and 'H' shows up as white pixels.
module tb_vga;
    reg clk = 0, rstn = 0, rx = 1;
    wire [3:0] r, g, b;
    wire hs, vs;
    wire [15:0] led;
    wire aud_pwm, aud_sd;
    always #5 clk = ~clk;

    nexys_a7_vga_top #(.LIVE_SPECTRUM(0)) dut (
        .CLK100MHZ(clk), .CPU_RESETN(rstn), .BTNC(1'b0), .UART_TXD_IN(rx), .PS2_CLK(1'b1), .PS2_DATA(1'b1),
        .SW0(1'b0), .SW15(1'b0), .MIC_DATA(1'b0), .AUD_PWM(aud_pwm), .AUD_SD(aud_sd),
        .VGA_R(r), .VGA_G(g), .VGA_B(b), .VGA_HS(hs), .VGA_VS(vs), .LED(led)
    );

    localparam BIT = 868; // 100e6/115200
    task send(input [7:0] c); integer k; begin
        rx = 0; repeat (BIT) @(posedge clk);
        for (k = 0; k < 8; k = k + 1) begin rx = c[k]; repeat (BIT) @(posedge clk); end
        rx = 1; repeat (BIT) @(posedge clk);
    end endtask

    time t_hs1, t_hs2, t_vs1, t_vs2, t_hsw;
    integer white = 0, errors = 0;
    always @(posedge clk) if (g == 4'hF) white = white + 1;

    initial begin
        dut.splash = 1'b0;               // skip the 8 s boot splash in sim
        repeat (10) @(posedge clk); rstn = 1;
        repeat (1100) @(posedge clk);       // clear sweep
        send("H");
        @(negedge hs); t_hs1 = $time; @(posedge hs); t_hsw = $time - t_hs1;
        @(negedge hs); t_hs2 = $time;
        @(negedge vs); t_vs1 = $time; @(negedge vs); t_vs2 = $time;
        if (t_hs2 - t_hs1 != 32000) begin $display("FAIL line %0t", t_hs2 - t_hs1); errors = errors + 1; end
        if (t_hsw != 3840)          begin $display("FAIL hsync width %0t", t_hsw); errors = errors + 1; end
        if (t_vs2 - t_vs1 != 16800000) begin $display("FAIL frame %0t", t_vs2 - t_vs1); errors = errors + 1; end
        if (white < 10)             begin $display("FAIL white=%0d", white); errors = errors + 1; end
        if (errors == 0) $display("PASS vga: line=%0t ns hs=%0t ns frame=%0t ns white=%0d",
                                  t_hs2 - t_hs1, t_hsw, t_vs2 - t_vs1, white);
        $finish;
    end
endmodule
