`timescale 1ns / 1ps
`default_nettype none

// Simple TTY: printable ASCII, CR/LF, BS. 40x25 text RAM.
// Apple-1 VT idea (cursor + char store), behavioural instead of shift registers.
module terminal #(
    parameter COLS = 40,
    parameter ROWS = 25
) (
    input  wire       clk,
    input  wire       rst,
    input  wire [7:0] rx_data,
    input  wire       rx_valid,
    input  wire [5:0] rd_col,
    input  wire [4:0] rd_row,
    output wire [7:0] rd_char,
    output reg  [5:0] cursor_col,
    output reg  [4:0] cursor_row
);
    localparam DEPTH = COLS * ROWS;

    reg [7:0] mem [0:DEPTH-1];
    integer i;

    wire [10:0] wr_addr = cursor_row * COLS + cursor_col;
    wire [10:0] rd_addr = rd_row * COLS + rd_col;
    wire [10:0] bs_addr = cursor_row * COLS + (cursor_col - 6'd1);

    assign rd_char = mem[rd_addr];

    initial begin
        for (i = 0; i < DEPTH; i = i + 1)
            mem[i] = 8'h20;
    end

    always @(posedge clk) begin
        if (rst) begin
            cursor_col <= 0;
            cursor_row <= 0;
            for (i = 0; i < DEPTH; i = i + 1)
                mem[i] <= 8'h20;
        end else if (rx_valid) begin
            case (rx_data)
                8'h0D, 8'h0A: begin
                    cursor_col <= 0;
                    cursor_row <= (cursor_row == ROWS - 1) ? 5'd0 : (cursor_row + 5'd1);
                end
                8'h08, 8'h7F: begin
                    if (cursor_col != 0) begin
                        mem[bs_addr] <= 8'h20;
                        cursor_col   <= cursor_col - 6'd1;
                    end
                end
                default: begin
                    if (rx_data >= 8'h20 && rx_data <= 8'h7E) begin
                        mem[wr_addr] <= rx_data;
                        if (cursor_col == COLS - 1) begin
                            cursor_col <= 0;
                            cursor_row <= (cursor_row == ROWS - 1) ? 5'd0 : (cursor_row + 5'd1);
                        end else begin
                            cursor_col <= cursor_col + 6'd1;
                        end
                    end
                end
            endcase
        end
    end
endmodule

`default_nettype wire
