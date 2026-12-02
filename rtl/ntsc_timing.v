`timescale 1ns / 1ps
`default_nettype none

// Progressive "240p" NTSC timing (agg23 / Lushay technique).
// Default numbers assume ~27 MHz. For other clocks, retune CYCLES_* params.
module ntsc_timing #(
    parameter CYCLES_PER_LINE   = 1718,
    parameter CYCLES_HSYNC      = 128,
    parameter CYCLES_BACK_PORCH = 120,
    parameter CYCLES_FRONT_PORCH= 41,
    parameter LINES_PER_FRAME   = 262,
    parameter VSYNC_LINES_END   = 3,    // lines 0..2 vsync
    parameter ACTIVE_LINE_START = 17,   // first active video line
    parameter ACTIVE_LINE_END   = 257   // exclusive; 240 lines
) (
    input  wire       clk,
    input  wire       rst,
    output reg  [9:0] x,            // 0 .. active_width-1 while active
    output wire [9:0] y,            // scanline 0 .. LINES-1 (wire: driven by assign)
    output wire       hsync,
    output wire       vsync,
    output wire       hblank,
    output wire       vblank,
    output wire       active,
    output wire [11:0] line_cycle   // position within current line
);
    localparam CYCLES_VIDEO = CYCLES_PER_LINE - CYCLES_HSYNC - CYCLES_BACK_PORCH - CYCLES_FRONT_PORCH;
    localparam START_VIDEO  = CYCLES_HSYNC + CYCLES_BACK_PORCH;
    localparam END_VIDEO    = START_VIDEO + CYCLES_VIDEO;

    reg [11:0] cyc;
    reg [9:0]  line;
    reg        in_vsync_region;
    reg        in_active_region;

    assign line_cycle = cyc;
    assign y = line;  // must be wire, not reg (Vivado: concurrent assign to non-net)

    wire first_half = (cyc < (CYCLES_PER_LINE / 2));

    // Long pulses on vsync lines (simplified progressive).
    assign vsync = in_vsync_region && (
        first_half ? (cyc < (CYCLES_PER_LINE / 2 - CYCLES_HSYNC))
                   : (cyc < (CYCLES_PER_LINE / 2 + (CYCLES_PER_LINE / 2 - CYCLES_HSYNC)))
    );

    assign hsync  = (cyc < CYCLES_HSYNC) && !in_vsync_region;
    assign vblank = !in_active_region;
    assign hblank = (cyc < START_VIDEO) || (cyc >= END_VIDEO);
    assign active = in_active_region && !hblank;

    always @(posedge clk) begin
        if (rst) begin
            cyc <= 0;
            line <= 0;
            x <= 0;
            in_vsync_region <= 1'b1;
            in_active_region <= 1'b0;
        end else begin
            if (cyc == CYCLES_PER_LINE - 1) begin
                cyc  <= 0;
                line <= (line == LINES_PER_FRAME - 1) ? 10'd0 : (line + 10'd1);

                if (line == VSYNC_LINES_END - 1) begin
                    in_vsync_region  <= 1'b0;
                    in_active_region <= 1'b0;
                end else if (line == ACTIVE_LINE_START - 1) begin
                    in_vsync_region  <= 1'b0;
                    in_active_region <= 1'b1;
                end else if (line == ACTIVE_LINE_END - 1) begin
                    in_vsync_region  <= 1'b0;
                    in_active_region <= 1'b0;
                end else if (line == LINES_PER_FRAME - 1) begin
                    in_vsync_region  <= 1'b1;
                    in_active_region <= 1'b0;
                end
            end else begin
                cyc <= cyc + 1'b1;
            end

            if (active)
                x <= cyc - START_VIDEO;
            else
                x <= 0;
        end
    end
endmodule

`default_nettype wire
