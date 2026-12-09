`timescale 1ns/1ps
// Wiring/reset smoke test of the actual integrated board top, with live FFT enabled.
module nexys_a7_main_top_tb;
    reg CLK100MHZ = 0, CPU_RESETN = 0, BTNC = 0, MIC_DATA = 0;
    wire MIC_CLK, MIC_LRSEL, AUD_PWM, AUD_SD, VGA_HS, VGA_VS;
    wire [3:0] VGA_R, VGA_G, VGA_B;
    wire [15:0] LED;
    reg [2:0] phase = 0;
    reg done = 0;
    integer mic_edges = 0;
    time previous_edge = 0;
    wire data_reset = dut.u_text.data_reset;
    wire data_error = dut.u_text.spec_error;
    wire mic_active = dut.u_text.mic_active;
    always #5 CLK100MHZ = ~CLK100MHZ;
    nexys_a7_main_top dut (
        .CLK100MHZ(CLK100MHZ), .CPU_RESETN(CPU_RESETN), .BTNC(BTNC),
        .UART_TXD_IN(1'b1), .PS2_CLK(1'b1), .PS2_DATA(1'b1),
        .SW0(1'b0), .SW11(1'b0), .SW12(1'b0), .SW13(1'b0), .SW14(1'b0), .SW15(1'b0),
        .MIC_DATA(MIC_DATA), .MIC_CLK(MIC_CLK), .MIC_LRSEL(MIC_LRSEL),
        .AUD_PWM(AUD_PWM), .AUD_SD(AUD_SD), .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B),
        .VGA_HS(VGA_HS), .VGA_VS(VGA_VS), .LED(LED)
    );
    always @(negedge MIC_CLK) #70 MIC_DATA = ~MIC_DATA;
    always @(posedge MIC_CLK) if (CPU_RESETN && !BTNC && !data_reset) begin
        if (previous_edge != 0 && $time - previous_edge != 500)
            $fatal(1, "Integrated microphone clock is not 2 MHz");
        previous_edge = $time;
        mic_edges = mic_edges + 1;
    end
    initial begin
        // Bypass boot splash/chime to inspect the default muted audio path.
        #1 dut.u_text.splash = 1'b0;
        #99 CPU_RESETN = 1; phase = 1;
        #3000;
        if (data_reset !== 0 || MIC_LRSEL !== 0 || mic_active !== 0 || AUD_SD !== 0)
            $fatal(1, "Integrated reset, microphone channel or default mute failed");
        BTNC = 1; phase = 2; previous_edge = 0;
        #100;
        if (data_reset !== 1) $fatal(1, "BTNC failed to reset capture");
        BTNC = 0; phase = 3;
        #3000;
        if (data_reset !== 0 || data_error !== 0 || mic_edges < 8 || LED[8] !== 0)
            $fatal(1, "Integrated capture failed to resume after reset");
        done = 1;
        $display("PASS nexys_a7_main_top_tb: integrated mic clock, channel, reset and muted playback");
        $finish;
    end
    initial begin #20000; $fatal(1, "Integrated board smoke test timed out"); end
endmodule