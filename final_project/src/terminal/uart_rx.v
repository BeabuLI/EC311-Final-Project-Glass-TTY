`timescale 1ns / 1ps
`default_nettype none

// USB-UART breakout / board USB-UART → ASCII bytes.
// Technique: oversample start bit at mid-bit, then sample each bit (Lushay uart.v style).
module uart_rx #(
    parameter CLK_HZ  = 100_000_000,
    parameter BAUD    = 115200
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       rx,          // idle high
    output reg  [7:0] data,
    output reg        valid        // 1-cycle pulse when data is ready
);
    localparam integer DIV = CLK_HZ / BAUD;
    localparam integer HALF = DIV / 2;

    localparam S_IDLE  = 3'd0;
    localparam S_START = 3'd1;
    localparam S_DATA  = 3'd2;
    localparam S_STOP  = 3'd3;

    reg [2:0]  state;
    reg [15:0] div_cnt;
    reg [2:0]  bit_idx;
    reg [7:0]  shift;

    always @(posedge clk) begin
        if (rst) begin
            state   <= S_IDLE;
            div_cnt <= 0;
            bit_idx <= 0;
            shift   <= 0;
            data    <= 0;
            valid   <= 1'b0;
        end else begin
            valid <= 1'b0;
            case (state)
                S_IDLE: begin
                    if (rx == 1'b0) begin
                        state   <= S_START;
                        div_cnt <= 0;
                    end
                end
                S_START: begin
                    if (div_cnt == HALF[15:0]) begin
                        // mid-start: confirm still low
                        if (rx == 1'b0) begin
                            state   <= S_DATA;
                            div_cnt <= 0;
                            bit_idx <= 0;
                        end else begin
                            state <= S_IDLE;
                        end
                    end else begin
                        div_cnt <= div_cnt + 1'b1;
                    end
                end
                S_DATA: begin
                    if (div_cnt == DIV[15:0] - 1) begin
                        div_cnt <= 0;
                        shift   <= {rx, shift[7:1]};
                        if (bit_idx == 3'd7) begin
                            state <= S_STOP;
                        end else begin
                            bit_idx <= bit_idx + 1'b1;
                        end
                    end else begin
                        div_cnt <= div_cnt + 1'b1;
                    end
                end
                S_STOP: begin
                    if (div_cnt == DIV[15:0] - 1) begin
                        state <= S_IDLE;
                        div_cnt <= 0;
                        data  <= shift;
                        valid <= 1'b1;
                    end else begin
                        div_cnt <= div_cnt + 1'b1;
                    end
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule

`default_nettype wire
