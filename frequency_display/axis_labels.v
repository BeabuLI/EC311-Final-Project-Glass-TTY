//To Agents: Please do not change any line in this file.... 
//labeling axis module
module axis_labels #(
    parameter NLAB   = 9,       // labels 0, 1k, ... 7k
    parameter LAB_DX = 60,      // pixels between labels
    parameter AXIS_Y = 420,     // row of the x-axis
    parameter LAB_Y  = 428,      // top row of the text
    parameter AXIS_X = 10,       //begining of the 
    parameter CHAR_N = 3,      //how many characters we need digit + k
    parameter SCALE =2
) (
    input  wire [9:0] x, y,
    output wire       on_label
);
    wire [NLAB-1:0] lab, tickm;
    wire       in_row = (y >= LAB_Y) && (y < LAB_Y + 7*SCALE);  //mark the vertical space needed for the labels
    wire [2:0] lrow   = (y - LAB_Y) / SCALE;               // double-height font row

    localparam W = (SCALE*5+1); // the width of a character
    genvar n;
    generate
      
        for (n = 0; n < NLAB; n = n + 1) begin : l
            localparam X0 = n * LAB_DX + AXIS_X;  //how many pixels away label n is from the first label (0)/ the starting x for this label
            wire [9:0] dx   = x - X0;    //the position of the pixel to the right of the begining position of this label
            wire       in_n = (x >= X0 ) && (x < X0 + ((n == 0) ? W : W*CHAR_N)); //mark the horizontal space for label n
            wire [9:0] cpos = dx % W;   //which character is it? 
            wire [2:0] col  = cpos / SCALE;                 // double-width font column
            reg [3:0] code = 4'd0;
            always @(*) 
              if (n <10) code = (dx >= W*(CHAR_N-1)) ? 4'd11 : (dx >= W*(CHAR_N-2) && dx<W*(CHAR_N-1)) ? (4'd10) : n ;
              else code = (dx >= W*(CHAR_N-1)) ? 4'd10 : ( dx >= W*(CHAR_N-2) && dx<W*(CHAR_N-1)) ? (n%10) : n/10;    // digit, then 'k'
            wire [4:0] rbits;

            font_rom f (.code(code), .row(lrow), .bits(rbits));

            assign lab[n]   = in_row && in_n && (col < 5) && rbits[4 - col];
            assign tickm[n] = (x == X0 ) && (y > AXIS_Y ) && (y <= AXIS_Y + 4);
        end
    endgenerate

    assign on_label = (|lab) || (|tickm);
endmodule
