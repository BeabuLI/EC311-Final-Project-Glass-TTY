`timescale 1ns / 1ps
`default_nettype none

// Nexys A7 main top (Vivado top for create_project_main.tcl).
//   Boot: 25 s splash.  Then the terminal (USB keyboard or PuTTY @115200).
//   "graph" opens the spectrum in the bottom 3/4, Ctrl+F closes it.
//   SW15 up: spectrum full-screen.
module nexys_a7_main_top (
    input  wire        CLK100MHZ,   // E3
    input  wire        CPU_RESETN,  // C12 active low
    input  wire        BTNC,        // N17
    input  wire        UART_TXD_IN, // C4  PC -> FPGA
    input  wire        PS2_CLK,     // F4  USB HOST keyboard (via PIC24)
    input  wire        PS2_DATA,    // B2
    input  wire        SW15,        // V10 full-screen graph
    output wire [3:0]  VGA_R,
    output wire [3:0]  VGA_G,
    output wire [3:0]  VGA_B,
    output wire        VGA_HS,
    output wire        VGA_VS,
    output wire [15:0] LED
);
    nexys_a7_vga_top u_text (
        .CLK100MHZ(CLK100MHZ), .CPU_RESETN(CPU_RESETN), .BTNC(BTNC),
        .UART_TXD_IN(UART_TXD_IN), .PS2_CLK(PS2_CLK), .PS2_DATA(PS2_DATA), .SW15(SW15),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B), .VGA_HS(VGA_HS), .VGA_VS(VGA_VS),
        .LED(LED)
    );
endmodule

`default_nettype wire
