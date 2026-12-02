`timescale 1ns / 1ps
`default_nettype none

// PS/2 keyboard -> ASCII. On the Nexys A7, the onboard PIC24 turns a USB keyboard
// plugged into the USB HOST port into PS/2 on PS2_CLK (F4) / PS2_DATA (B2).
// Scan code set 2. Handles make/break (F0), Shift and Ctrl (Ctrl+letter -> control
// code, e.g. Ctrl+F = 0x06). Extended (E0) keys: arrows and right Ctrl only.
// Outputs: printable ASCII, 0x0D Enter, 0x08 Backspace,
//          arrows 0x11 up / 0x12 down / 0x13 left / 0x14 right, as a 1-cycle 'valid'.
module ps2_keyboard (
    input  wire       clk,
    input  wire       rst,
    input  wire       ps2_clk,
    input  wire       ps2_data,
    output reg  [7:0] ascii,
    output reg        valid,
    output reg        byte_seen    // toggles on every received PS/2 byte (debug LED)
);
    // ---- sync + falling edge of PS/2 clock ----
    reg [2:0] cs = 3'b111, ds = 3'b111;
    always @(posedge clk) begin
        cs <= {cs[1:0], ps2_clk};
        ds <= {ds[1:0], ps2_data};
    end
    wire fall = cs[2] & ~cs[1];

    // ---- 11-bit frame receiver (start, 8 data LSB first, parity, stop) ----
    reg [3:0]  n    = 0;
    reg [10:0] sh   = 0;
    reg [16:0] idle = 0;          // ~1.3 ms without a clock edge -> resync
    reg [7:0]  code = 0;
    reg        code_v = 0;
    always @(posedge clk) begin
        code_v <= 1'b0;
        if (rst) begin
            n <= 0; idle <= 0; byte_seen <= 1'b0;
        end else if (fall) begin
            idle <= 0;
            sh   <= {ds[1], sh[10:1]};
            if (n == 4'd10) begin
                n <= 0;
                if (sh[1] == 1'b0 && ds[1] == 1'b1) begin  // start=0, stop=1
                    code      <= sh[9:2];
                    code_v    <= 1'b1;
                    byte_seen <= ~byte_seen;
                end
            end else begin
                n <= n + 4'd1;
            end
        end else if (n != 0) begin
            idle <= idle + 17'd1;
            if (&idle) n <= 0;
        end
    end

    // ---- scan code set 2 -> ASCII ----
    reg brk = 0, ext = 0, shl = 0, shr = 0, ctrl = 0;
    wire shift = shl | shr;
    reg [7:0] a;
    always @(*) begin
        case (code)
            8'h1C: a = shift ? "A" : "a";   8'h32: a = shift ? "B" : "b";
            8'h21: a = shift ? "C" : "c";   8'h23: a = shift ? "D" : "d";
            8'h24: a = shift ? "E" : "e";   8'h2B: a = shift ? "F" : "f";
            8'h34: a = shift ? "G" : "g";   8'h33: a = shift ? "H" : "h";
            8'h43: a = shift ? "I" : "i";   8'h3B: a = shift ? "J" : "j";
            8'h42: a = shift ? "K" : "k";   8'h4B: a = shift ? "L" : "l";
            8'h3A: a = shift ? "M" : "m";   8'h31: a = shift ? "N" : "n";
            8'h44: a = shift ? "O" : "o";   8'h4D: a = shift ? "P" : "p";
            8'h15: a = shift ? "Q" : "q";   8'h2D: a = shift ? "R" : "r";
            8'h1B: a = shift ? "S" : "s";   8'h2C: a = shift ? "T" : "t";
            8'h3C: a = shift ? "U" : "u";   8'h2A: a = shift ? "V" : "v";
            8'h1D: a = shift ? "W" : "w";   8'h22: a = shift ? "X" : "x";
            8'h35: a = shift ? "Y" : "y";   8'h1A: a = shift ? "Z" : "z";
            8'h45: a = shift ? ")" : "0";   8'h16: a = shift ? "!" : "1";
            8'h1E: a = shift ? "@" : "2";   8'h26: a = shift ? "#" : "3";
            8'h25: a = shift ? "$" : "4";   8'h2E: a = shift ? "%" : "5";
            8'h36: a = shift ? "^" : "6";   8'h3D: a = shift ? "&" : "7";
            8'h3E: a = shift ? "*" : "8";   8'h46: a = shift ? "(" : "9";
            8'h0E: a = shift ? "~" : "`";   8'h4E: a = shift ? "_" : "-";
            8'h55: a = shift ? "+" : "=";   8'h54: a = shift ? "{" : "[";
            8'h5B: a = shift ? "}" : "]";   8'h5D: a = shift ? "|" : "\\";
            8'h4C: a = shift ? ":" : ";";   8'h52: a = shift ? "\"" : "'";
            8'h41: a = shift ? "<" : ",";   8'h49: a = shift ? ">" : ".";
            8'h4A: a = shift ? "?" : "/";
            8'h29: a = " ";
            8'h5A: a = 8'h0D;   // Enter
            8'h66: a = 8'h08;   // Backspace
            default: a = 8'h00;
        endcase
    end

    always @(posedge clk) begin
        valid <= 1'b0;
        if (rst) begin
            brk <= 0; ext <= 0; shl <= 0; shr <= 0; ctrl <= 0; ascii <= 0;
        end else if (code_v) begin
            if (code == 8'hF0)      brk <= 1'b1;
            else if (code == 8'hE0) ext <= 1'b1;
            else begin
                if (code == 8'h14)              ctrl <= ~brk;   // left or right Ctrl
                else if (!ext && code == 8'h12) shl <= ~brk;
                else if (!ext && code == 8'h59) shr <= ~brk;
                else if (!brk && ext) begin
                    case (code)
                        8'h75: begin ascii <= 8'h11; valid <= 1'b1; end  // up
                        8'h72: begin ascii <= 8'h12; valid <= 1'b1; end  // down
                        8'h6B: begin ascii <= 8'h13; valid <= 1'b1; end  // left
                        8'h74: begin ascii <= 8'h14; valid <= 1'b1; end  // right
                        default: ;
                    endcase
                end
                else if (!brk && !ext && a != 8'h00) begin
                    ascii <= (ctrl && ((a >= "a" && a <= "z") || (a >= "A" && a <= "Z")))
                             ? (a & 8'h1F) : a;
                    valid <= 1'b1;
                end
                brk <= 1'b0;
                ext <= 1'b0;
            end
        end
    end
endmodule

`default_nettype wire
