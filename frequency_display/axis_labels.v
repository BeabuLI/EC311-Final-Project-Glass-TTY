
module axis_labels #(
    parameter NLAB   = 8,       // labels 0, 1k, ... 7k
    parameter LAB_DX = 80,      // pixels between labels
    parameter AXIS_Y = 420,     // row of the x-axis
    parameter LAB_Y  = 428      // top row of the text
) (
    input  wire [9:0] x, y,
    output wire       on_label
);
    wire [NLAB-1:0] lab, tickm;
    wire       in_row = (y >= LAB_Y) && (y < LAB_Y + 14);
    wire [2:0] lrow   = (y - LAB_Y) >> 1;               // double-height font row

    genvar n;
    generate
        for (n = 0; n < NLAB; n = n + 1) begin : l
            localparam X0 = n * LAB_DX;

            wire [9:0] dx   = x - X0;
            wire       in_n = (x >= X0) && (x < X0 + ((n == 0) ? 11 : 22));
            wire [9:0] cpos = dx % 11;
            wire [2:0] col  = cpos >> 1;                 // double-width font column
            wire [3:0] code = (dx >= 11) ? 4'd10 : n;    // digit, then 'k'
            wire [4:0] rbits;

            font_rom f (.code(code), .row(lrow), .bits(rbits));

            assign lab[n]   = in_row && in_n && (col < 5) && rbits[4 - col];
            assign tickm[n] = (x == X0+20 ) && (y > AXIS_Y ) && (y <= AXIS_Y + 5);
        end
    endgenerate

    assign on_label = (|lab) || (|tickm);
endmodule
