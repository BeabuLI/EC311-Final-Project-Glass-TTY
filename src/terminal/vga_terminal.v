`timescale 1ns / 1ps
`default_nettype none

// 32-column text terminal for the VGA build.
//   - Typing INSERTS at the cursor: the rest of the line shifts right
//     (a character pushed past column 31 is dropped).
//   - Backspace deletes left of the cursor and pulls the rest of the line left.
//     At column 0 it moves up to the end of the text on the previous line.
//   - Enter: new line, after checking the line for a command (alone on the line,
//     any case):  "xaviersobased" -> prints "yuuuh" below
//                 "clear"         -> wipes the screen, cursor home
//                 "graph"         -> opens the graph window, text limited to
//                                    GRAPH_ROWS lines (screen cleared)
//                 "lp" / "hp"     -> low-pass / high-pass FFT filter bank
//                 "bass"          -> 250 Hz low-pass bank (lp or hp turns it off)
//                 "raw" / "filt"  -> show original vs filtered band powers
//                 "full" / "win"  -> full-screen spectrum vs windowed graph
//                 "log" / "lin"   -> quarter-octave (log) vs linear frequency bars
//                 "sound"/"mute"  -> mic playback on the audio jack on/off
//                                    (lp/hp/bass and raw/filt also pick the audio filter)
//   - Ctrl+F (0x06) closes the graph window.
//   - Arrows: 0x11 up, 0x12 down, 0x13 left, 0x14 right (ps2_keyboard),
//     or ANSI ESC [ A/B/C/D (PuTTY).
// RAM address = {row, col}. LUTRAM with two read ports (display + edit scan).
module vga_terminal #(
    parameter ROWS       = 20,
    parameter GRAPH_ROWS = 4
) (
    input  wire       clk,
    input  wire       rst,
    input  wire [7:0] rx_data,
    input  wire       rx_valid,
    input  wire [4:0] rd_col,
    input  wire [4:0] rd_row,
    output wire [7:0] rd_char,
    output reg  [4:0] cursor_col = 5'd0,
    output reg  [4:0] cursor_row = 5'd0,
    output reg        graph_on   = 1'b0,
    output reg        filter_hp  = 1'b0,  // 0=LP bank0, 1=HP bank1
    output reg        filter_bass = 1'b0, // 1=250 Hz LP bank2 (overrides filter_hp)
    output reg        show_filt  = 1'b1,  // 1=filtered_power, 0=original
    output reg        full_graph = 1'b0,  // 1=full-screen spectrum
    output reg        sound_on   = 1'b0,  // 1=mic playback on the audio jack
    output reg        log_view   = 1'b0   // 1=log frequency bars, 0=linear
);
    localparam COLS = 32;

    (* ram_style = "distributed" *) reg [7:0] mem [0:1023];
    integer i;
    initial for (i = 0; i < 1024; i = i + 1) mem[i] = 8'h20;

    // single write port (registered)
    reg       we = 1'b0;
    reg [9:0] wa = 10'd0;
    reg [7:0] wd = 8'h20;
    always @(posedge clk) if (we) mem[wa] <= wd;

    assign rd_char = mem[{rd_row, rd_col}];

    localparam S_CLEAR = 3'd0, S_RUN = 3'd1, S_CHECK = 3'd2, S_REPLY = 3'd3,
               S_INS   = 3'd4, S_DEL = 3'd5, S_BSUP  = 3'd6;
    reg [2:0] st = S_CLEAR;

    // edit-scan read port
    reg  [4:0] srow = 5'd0, ci = 5'd0;
    wire [4:0] ri   = (st == S_INS) ? ci - 5'd1 : (st == S_DEL) ? ci + 5'd1 : ci;
    wire [7:0] scan = mem[{srow, ri}];

    function [7:0] lc(input [7:0] c);
        lc = (c >= "A" && c <= "Z") ? c + 8'd32 : c;
    endfunction
    function [7:0] cmd_x(input [4:0] k);      // "xaviersobased"
        case (k)
            5'd0: cmd_x = "x";  5'd1: cmd_x = "a";  5'd2:  cmd_x = "v";
            5'd3: cmd_x = "i";  5'd4: cmd_x = "e";  5'd5:  cmd_x = "r";
            5'd6: cmd_x = "s";  5'd7: cmd_x = "o";  5'd8:  cmd_x = "b";
            5'd9: cmd_x = "a";  5'd10: cmd_x = "s"; 5'd11: cmd_x = "e";
            5'd12: cmd_x = "d";
            default: cmd_x = " ";
        endcase
    endfunction
    function [7:0] cmd_c(input [4:0] k);      // "clear"
        case (k)
            5'd0: cmd_c = "c"; 5'd1: cmd_c = "l"; 5'd2: cmd_c = "e";
            5'd3: cmd_c = "a"; 5'd4: cmd_c = "r";
            default: cmd_c = " ";
        endcase
    endfunction
    function [7:0] cmd_g(input [4:0] k);      // "graph"
        case (k)
            5'd0: cmd_g = "g"; 5'd1: cmd_g = "r"; 5'd2: cmd_g = "a";
            5'd3: cmd_g = "p"; 5'd4: cmd_g = "h";
            default: cmd_g = " ";
        endcase
    endfunction
    function [7:0] cmd_lp(input [4:0] k);     // "lp"
        case (k)
            5'd0: cmd_lp = "l"; 5'd1: cmd_lp = "p";
            default: cmd_lp = " ";
        endcase
    endfunction
    function [7:0] cmd_hp(input [4:0] k);     // "hp"
        case (k)
            5'd0: cmd_hp = "h"; 5'd1: cmd_hp = "p";
            default: cmd_hp = " ";
        endcase
    endfunction
    function [7:0] cmd_bass(input [4:0] k);   // "bass"
        case (k)
            5'd0: cmd_bass = "b"; 5'd1: cmd_bass = "a";
            5'd2: cmd_bass = "s"; 5'd3: cmd_bass = "s";
            default: cmd_bass = " ";
        endcase
    endfunction
    function [7:0] cmd_raw(input [4:0] k);    // "raw"
        case (k)
            5'd0: cmd_raw = "r"; 5'd1: cmd_raw = "a"; 5'd2: cmd_raw = "w";
            default: cmd_raw = " ";
        endcase
    endfunction
    function [7:0] cmd_filt(input [4:0] k);   // "filt"
        case (k)
            5'd0: cmd_filt = "f"; 5'd1: cmd_filt = "i";
            5'd2: cmd_filt = "l"; 5'd3: cmd_filt = "t";
            default: cmd_filt = " ";
        endcase
    endfunction
    function [7:0] cmd_full(input [4:0] k);   // "full"
        case (k)
            5'd0: cmd_full = "f"; 5'd1: cmd_full = "u";
            5'd2: cmd_full = "l"; 5'd3: cmd_full = "l";
            default: cmd_full = " ";
        endcase
    endfunction
    function [7:0] cmd_snd(input [4:0] k);    // "sound"
        case (k)
            5'd0: cmd_snd = "s"; 5'd1: cmd_snd = "o"; 5'd2: cmd_snd = "u";
            5'd3: cmd_snd = "n"; 5'd4: cmd_snd = "d";
            default: cmd_snd = " ";
        endcase
    endfunction
    function [7:0] cmd_mute(input [4:0] k);   // "mute"
        case (k)
            5'd0: cmd_mute = "m"; 5'd1: cmd_mute = "u";
            5'd2: cmd_mute = "t"; 5'd3: cmd_mute = "e";
            default: cmd_mute = " ";
        endcase
    endfunction
    function [7:0] cmd_log(input [4:0] k);    // "log"
        case (k)
            5'd0: cmd_log = "l"; 5'd1: cmd_log = "o"; 5'd2: cmd_log = "g";
            default: cmd_log = " ";
        endcase
    endfunction
    function [7:0] cmd_lin(input [4:0] k);    // "lin"
        case (k)
            5'd0: cmd_lin = "l"; 5'd1: cmd_lin = "i"; 5'd2: cmd_lin = "n";
            default: cmd_lin = " ";
        endcase
    endfunction
    function [7:0] cmd_win(input [4:0] k);    // "win"
        case (k)
            5'd0: cmd_win = "w"; 5'd1: cmd_win = "i"; 5'd2: cmd_win = "n";
            default: cmd_win = " ";
        endcase
    endfunction
    function [7:0] reply_char(input [4:0] k); // "yuuuh"
        case (k)
            5'd0: reply_char = "y"; 5'd1: reply_char = "u"; 5'd2: reply_char = "u";
            5'd3: reply_char = "u"; 5'd4: reply_char = "h";
            default: reply_char = " ";
        endcase
    endfunction

    wire [4:0] rows_lim = graph_on ? GRAPH_ROWS : ROWS;
    wire [4:0] row_last = rows_lim - 5'd1;
    wire [4:0] row_next = (cursor_row >= row_last) ? 5'd0 : cursor_row + 5'd1;

    reg [9:0] ca  = 10'd0;                 // clear address
    reg       mx  = 1'b0, mc = 1'b0, mg = 1'b0;
    reg       mlp = 1'b0, mhp = 1'b0, mraw = 1'b0, mfilt = 1'b0;
    reg       mfull = 1'b0, mwin = 1'b0, msnd = 1'b0, mmute = 1'b0;
    reg       mlog = 1'b0, mlin = 1'b0, mbass = 1'b0;
    reg [1:0] esc = 2'd0;                  // 0 idle, 1 got ESC, 2 got ESC[
    reg [7:0] pend = 8'h20;                // char being inserted

    wire [7:0] sl = lc(scan);
    wire last_x    = mx    && sl == cmd_x(ci);
    wire last_c    = mc    && sl == cmd_c(ci);
    wire last_g    = mg    && sl == cmd_g(ci);
    wire last_lp   = mlp   && sl == cmd_lp(ci);
    wire last_hp   = mhp   && sl == cmd_hp(ci);
    wire last_raw  = mraw  && sl == cmd_raw(ci);
    wire last_filt = mfilt && sl == cmd_filt(ci);
    wire last_full = mfull && sl == cmd_full(ci);
    wire last_win  = mwin  && sl == cmd_win(ci);
    wire last_snd  = msnd  && sl == cmd_snd(ci);
    wire last_mute = mmute && sl == cmd_mute(ci);
    wire last_log  = mlog  && sl == cmd_log(ci);
    wire last_lin  = mlin  && sl == cmd_lin(ci);
    wire last_bass = mbass && sl == cmd_bass(ci);

    always @(posedge clk) begin
        we <= 1'b0;
        if (rst) begin
            st <= S_CLEAR; ca <= 0; esc <= 0;
            cursor_col <= 0; cursor_row <= 0; graph_on <= 1'b0;
            filter_hp <= 1'b0; filter_bass <= 1'b0; show_filt <= 1'b1; full_graph <= 1'b0;
            sound_on <= 1'b0; log_view <= 1'b0;
        end else case (st)
            S_CLEAR: begin
                we <= 1'b1; wa <= ca; wd <= 8'h20;
                ca <= ca + 10'd1;
                if (&ca) st <= S_RUN;
            end

            S_RUN: if (rx_valid) begin
                if (esc == 2'd1) begin
                    esc <= (rx_data == "[") ? 2'd2 : 2'd0;
                end else if (esc == 2'd2) begin
                    esc <= 2'd0;
                    case (rx_data)
                        "A": if (cursor_row != 0)        cursor_row <= cursor_row - 5'd1;
                        "B": if (cursor_row <  row_last) cursor_row <= cursor_row + 5'd1;
                        "D": if (cursor_col != 0)        cursor_col <= cursor_col - 5'd1;
                        "C": if (cursor_col != COLS - 1) cursor_col <= cursor_col + 5'd1;
                        default: ;
                    endcase
                end else case (rx_data)
                    8'h1B: esc <= 2'd1;
                    8'h11: if (cursor_row != 0)        cursor_row <= cursor_row - 5'd1;
                    8'h12: if (cursor_row <  row_last) cursor_row <= cursor_row + 5'd1;
                    8'h13: if (cursor_col != 0)        cursor_col <= cursor_col - 5'd1;
                    8'h14: if (cursor_col != COLS - 1) cursor_col <= cursor_col + 5'd1;
                    8'h06: graph_on <= 1'b0;                       // Ctrl+F
                    8'h0D, 8'h0A: begin
                        st <= S_CHECK; srow <= cursor_row; ci <= 0;
                        mx <= 1'b1; mc <= 1'b1; mg <= 1'b1;
                        mlp <= 1'b1; mhp <= 1'b1; mraw <= 1'b1; mfilt <= 1'b1;
                        mfull <= 1'b1; mwin <= 1'b1; msnd <= 1'b1; mmute <= 1'b1;
                        mlog <= 1'b1; mlin <= 1'b1; mbass <= 1'b1;
                    end
                    8'h08, 8'h7F: begin
                        if (cursor_col != 0) begin                 // delete + pull left
                            st <= S_DEL; srow <= cursor_row; ci <= cursor_col - 5'd1;
                            cursor_col <= cursor_col - 5'd1;
                        end else if (cursor_row != 0) begin        // go up to end of text
                            st <= S_BSUP; srow <= cursor_row - 5'd1; ci <= COLS - 1;
                            cursor_row <= cursor_row - 5'd1;
                        end
                    end
                    default: if (rx_data >= 8'h20 && rx_data <= 8'h7E) begin
                        st <= S_INS; srow <= cursor_row; ci <= COLS - 1; pend <= rx_data;
                    end
                endcase
            end

            // shift [col..30] right by one (from the end), then drop the char in
            S_INS: begin
                we <= 1'b1; wa <= {srow, ci};
                if (ci == cursor_col) begin
                    wd <= pend;
                    if (cursor_col == COLS - 1) begin
                        cursor_col <= 0; cursor_row <= row_next;
                    end else begin
                        cursor_col <= cursor_col + 5'd1;
                    end
                    st <= S_RUN;
                end else begin
                    wd <= scan;                 // mem[ci-1]
                    ci <= ci - 5'd1;
                end
            end

            // pull [col+1..31] left by one, blank the last column
            S_DEL: begin
                we <= 1'b1; wa <= {srow, ci};
                if (ci == COLS - 1) begin
                    wd <= 8'h20;
                    st <= S_RUN;
                end else begin
                    wd <= scan;                 // mem[ci+1]
                    ci <= ci + 5'd1;
                end
            end

            // find the end of the text on the line above
            S_BSUP: begin
                if (scan != 8'h20) begin
                    cursor_col <= (ci == COLS - 1) ? ci : ci + 5'd1;
                    st <= S_RUN;
                end else if (ci == 0) begin
                    cursor_col <= 0;
                    st <= S_RUN;
                end else begin
                    ci <= ci - 5'd1;
                end
            end

            // Enter: compare the whole row against each command + trailing spaces
            S_CHECK: begin
                if (sl != cmd_x(ci))    mx    <= 1'b0;
                if (sl != cmd_c(ci))    mc    <= 1'b0;
                if (sl != cmd_g(ci))    mg    <= 1'b0;
                if (sl != cmd_lp(ci))   mlp   <= 1'b0;
                if (sl != cmd_hp(ci))   mhp   <= 1'b0;
                if (sl != cmd_raw(ci))  mraw  <= 1'b0;
                if (sl != cmd_filt(ci)) mfilt <= 1'b0;
                if (sl != cmd_full(ci)) mfull <= 1'b0;
                if (sl != cmd_win(ci))  mwin  <= 1'b0;
                if (sl != cmd_snd(ci))  msnd  <= 1'b0;
                if (sl != cmd_mute(ci)) mmute <= 1'b0;
                if (sl != cmd_log(ci))  mlog  <= 1'b0;
                if (sl != cmd_lin(ci))  mlin  <= 1'b0;
                if (sl != cmd_bass(ci)) mbass <= 1'b0;
                ci <= ci + 5'd1;
                if (ci == COLS - 1) begin
                    ci <= 0;
                    if (last_lp)   begin filter_hp <= 1'b0; filter_bass <= 1'b0; end
                    if (last_hp)   begin filter_hp <= 1'b1; filter_bass <= 1'b0; end
                    if (last_bass) filter_bass <= 1'b1;
                    if (last_raw)  show_filt  <= 1'b0;
                    if (last_filt) show_filt  <= 1'b1;
                    if (last_full) full_graph <= 1'b1;
                    if (last_win)  full_graph <= 1'b0;
                    if (last_snd)  sound_on   <= 1'b1;
                    if (last_mute) sound_on   <= 1'b0;
                    if (last_log)  log_view   <= 1'b1;
                    if (last_lin)  log_view   <= 1'b0;
                    if (last_c || last_g) begin
                        if (last_g) graph_on <= 1'b1;
                        cursor_col <= 0; cursor_row <= 0;
                        ca <= 0; st <= S_CLEAR;
                    end else begin
                        cursor_col <= 0;
                        cursor_row <= row_next;
                        st <= last_x ? S_REPLY : S_RUN;
                    end
                end
            end

            // write "yuuuh" + spaces across the new row, then new line again
            S_REPLY: begin
                we <= 1'b1; wa <= {cursor_row, ci}; wd <= reply_char(ci);
                ci <= ci + 5'd1;
                if (ci == COLS - 1) begin
                    cursor_col <= 0;
                    cursor_row <= row_next;
                    st <= S_RUN;
                end
            end

            default: st <= S_RUN;
        endcase
    end
endmodule

`default_nettype wire
