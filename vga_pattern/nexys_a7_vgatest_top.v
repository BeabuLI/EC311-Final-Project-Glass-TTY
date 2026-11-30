`timescale 1ns / 1ps
`default_nettype none

// Nexys A7 wrapper for Tiny Tapeout tt_um_vga_example (Uri Shaked, Apache-2.0).
// Known-good 640x480@60 moving color pattern for testing the VGA output chain.
// project.v / hvsync_generator.v are used unchanged.
module nexys_a7_vgatest_top (
    input  wire       CLK100MHZ,   // E3
    input  wire       CPU_RESETN,  // C12 active low
    input  wire       BTNC,        // N17
    output wire [3:0] VGA_R,
    output wire [3:0] VGA_G,
    output wire [3:0] VGA_B,
    output wire       VGA_HS,
    output wire       VGA_VS
);
    // 100 MHz / 4 = 25 MHz pixel clock (spec 25.175; monitors/converters accept 25).
    reg [1:0] div = 2'b00;
    always @(posedge CLK100MHZ) div <= div + 2'b01;
    wire clk25 = div[1];

    wire rst_n = CPU_RESETN & ~BTNC;
    wire [7:0] uo;

    tt_um_vga_example u_tt (
        .ui_in(8'h00), .uo_out(uo),
        .uio_in(8'h00), .uio_out(), .uio_oe(),
        .ena(1'b1), .clk(clk25), .rst_n(rst_n)
    );

    // TinyVGA order: uo = {hsync, B0, G0, R0, vsync, B1, G1, R1}
    assign VGA_R  = {uo[0], uo[4], uo[0], uo[4]};  // 2-bit color replicated to 4 bits
    assign VGA_G  = {uo[1], uo[5], uo[1], uo[5]};
    assign VGA_B  = {uo[2], uo[6], uo[2], uo[6]};
    assign VGA_HS = uo[7];
    assign VGA_VS = uo[3];
endmodule

`default_nettype wire
