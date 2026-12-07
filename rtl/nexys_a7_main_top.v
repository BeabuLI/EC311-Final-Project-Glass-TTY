`timescale 1ns / 1ps
`default_nettype none

// Nexys A7 main top (Vivado top for create_project_main.tcl).
//   Boot: 8 s splash.  Then the terminal (USB keyboard or PuTTY @115200).
//   "graph" opens the spectrum in the bottom 3/4, Ctrl+F closes it.
//   "full"/"win": full-screen spectrum vs window (SW15 unused).
//   "lp"/"hp": Tim filter bank; "raw"/"filt": original vs filtered_power.
//   "sound"/"mute": mic playback on the audio jack (FIR follows lp/hp, raw/filt).
//   H_SHIFT moves the whole picture right for CRT overscan.
//   Mic: onboard PDM. LIVE_SPECTRUM=0 skips Tim FFT (fake LFSR) for sim.
module nexys_a7_main_top #(
    parameter LIVE_SPECTRUM = 1,
    parameter H_SHIFT       = 16    // CRT fix: shift picture right (pixels)
) (
    input  wire        CLK100MHZ,   // E3
    input  wire        CPU_RESETN,  // C12 active low
    input  wire        BTNC,        // N17
    input  wire        UART_TXD_IN, // C4  PC -> FPGA
    input  wire        PS2_CLK,     // F4  USB HOST keyboard (via PIC24)
    input  wire        PS2_DATA,    // B2
    input  wire        SW0,         // J15 Tim filter bank (high-pass when up)
    input  wire        SW15,        // V10 full-screen graph
    input  wire        MIC_DATA,    // H5
    output wire        MIC_CLK,     // J5
    output wire        MIC_LRSEL,   // F5
    output wire        AUD_PWM,     // A11 mono audio jack (boot chime)
    output wire        AUD_SD,      // D12 audio amp enable
    output wire [3:0]  VGA_R,
    output wire [3:0]  VGA_G,
    output wire [3:0]  VGA_B,
    output wire        VGA_HS,
    output wire        VGA_VS,
    output wire [15:0] LED
);
    nexys_a7_vga_top #(.LIVE_SPECTRUM(LIVE_SPECTRUM), .H_SHIFT(H_SHIFT)) u_text (
        .CLK100MHZ(CLK100MHZ), .CPU_RESETN(CPU_RESETN), .BTNC(BTNC),
        .UART_TXD_IN(UART_TXD_IN), .PS2_CLK(PS2_CLK), .PS2_DATA(PS2_DATA),
        .SW0(SW0), .SW15(SW15),
        .MIC_DATA(MIC_DATA), .MIC_CLK(MIC_CLK), .MIC_LRSEL(MIC_LRSEL),
        .AUD_PWM(AUD_PWM), .AUD_SD(AUD_SD),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B), .VGA_HS(VGA_HS), .VGA_VS(VGA_VS),
        .LED(LED)
    );
endmodule

`default_nettype wire
