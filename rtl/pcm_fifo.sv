`timescale 1ns/1ps

module pcm_fifo (
    input  wire        clk,
    input  wire        rst,
    input  wire        push,
    input  wire [15:0] data_in,
    input  wire        pop,
    output wire [15:0] data_out,
    output wire        empty,
    output wire        full,

    output reg  [9:0]  count
);
    (* ram_style = "distributed" *) reg [15:0] samples [0:511];

    reg [8:0] write_pointer, read_pointer;
    wire write_sample = push && !full && !rst;
    wire read_sample = pop && !empty && !rst;

    assign empty = count == 0;
    assign full = count == 10'd512;
    assign data_out = samples[read_pointer];

    always @(posedge clk) begin
        if (write_sample) samples[write_pointer] <= data_in;
        
        if (rst) begin
            write_pointer <= 0;
            read_pointer <= 0;
            count <= 0;
        end else begin
            if (write_sample) write_pointer <= write_pointer + 1'b1;
            if (read_sample) read_pointer <= read_pointer + 1'b1;
            case ({write_sample, read_sample})
                2'b10: count <= count + 1'b1;
                2'b01: count <= count - 1'b1;
                default: ;
            endcase
        end
    end
endmodule
