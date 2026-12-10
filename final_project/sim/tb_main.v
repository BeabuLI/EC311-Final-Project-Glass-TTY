`timescale 1ns/1ps
// Renders frames to PPM: boot splash, terminal + graph window, SW15 full-screen graph.
// LIVE_SPECTRUM=0: no Tim FFT IP required in iverilog.
module tb;
  reg clk=0, rn=0, rx=1, sw=0; always #5 clk=~clk;
  wire [3:0] r,g,b; wire hs,vs; wire [15:0] led;
  wire mic_clk, mic_lrsel; wire aud_pwm, aud_sd;
  nexys_a7_main_top #(.LIVE_SPECTRUM(0)) d(
    .CLK100MHZ(clk),.CPU_RESETN(rn),.BTNC(1'b0),.UART_TXD_IN(rx),
    .PS2_CLK(1'b1),.PS2_DATA(1'b1),.SW0(1'b0),.SW15(sw),
    .MIC_DATA(1'b0),.MIC_CLK(mic_clk),.MIC_LRSEL(mic_lrsel),
    .AUD_PWM(aud_pwm),.AUD_SD(aud_sd),
    .VGA_R(r),.VGA_G(g),.VGA_B(b),.VGA_HS(hs),.VGA_VS(vs),.LED(led));
  task send(input [7:0] c); integer k; begin
    rx=0; repeat(868) @(posedge clk);
    for(k=0;k<8;k=k+1) begin rx=c[k]; repeat(868) @(posedge clk); end
    rx=1; repeat(1000) @(posedge clk); end endtask
  task sendstr(input [8*32:1] str); integer k; begin
    for (k=32;k>=1;k=k-1) if (str[8*k -: 8] != 0) send(str[8*k -: 8]); end endtask
  integer f,x,y;
  task grab(input [8*24:1] fn); begin
    wait(d.u_text.hc==799 && d.u_text.vc==524); @(posedge clk);
    f=$fopen(fn,"w"); $fwrite(f,"P3\n640 480\n15\n");
    for(y=0;y<480;y=y+1) for(x=0;x<640;x=x+1) begin
      wait(d.u_text.hc==x && d.u_text.vc==y); repeat(2) @(posedge clk);
      $fwrite(f,"%0d %0d %0d\n",r,g,b);
      wait(d.u_text.hc!=x); end
    $fclose(f); end endtask
  initial begin
    repeat(40) @(posedge clk); rn=1;
    grab("/tmp/f_splash.ppm");
    d.u_text.splash = 1'b0;
    repeat(2000) @(posedge clk);
    sendstr("graph"); send(8'h0D);
    sendstr("HELLO FPGA"); send(8'h0D);
    sendstr("xaviersobased"); send(8'h0D);
    sendstr("graph is open - ctrl+f closes");
    d.u_text.u_spec.clk_cnt = 25'd2_999_990;     // jump to next data tick (sim speed-up)
    @(negedge vs); @(negedge vs);
    d.u_text.frames = 6'd32;
    grab("/tmp/f_window.ppm");
    sw = 1;
    grab("/tmp/f_full.ppm");
    $finish;
  end
endmodule
