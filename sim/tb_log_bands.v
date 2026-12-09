`timescale 1ns / 1ps
`default_nettype none

// log_bands: feed 256-bin frames (random powers, random gaps), check every
// output bar against a direct sum over its bin range, in both modes, with
// random back-pressure on out_ready. Also checks that changing log_mode while
// a frame streams in does not mix modes: the mode at the last bin applies to
// all 32 bars of that frame.
module tb_log_bands;
    reg clk = 0;
    always #5 clk = ~clk;

    reg         rst = 1, log_mode = 0;
    reg  [7:0]  in_index = 0;
    reg  [63:0] in_original = 0, in_filtered = 0;
    reg         in_valid = 0, in_last = 0, out_ready = 1;
    wire        in_ready, out_valid, out_last;
    wire [7:0]  out_index;
    wire [63:0] out_original, out_filtered;

    log_bands dut (
        .clk(clk), .rst(rst), .log_mode(log_mode),
        .in_index(in_index), .in_original(in_original), .in_filtered(in_filtered),
        .in_valid(in_valid), .in_ready(in_ready), .in_last(in_last),
        .out_index(out_index), .out_original(out_original), .out_filtered(out_filtered),
        .out_valid(out_valid), .out_ready(out_ready), .out_last(out_last)
    );

    // reference copy of the bar table (independent of the RTL function)
    integer lo_tab [0:31], hi_tab [0:31];
    initial begin
        lo_tab[ 0]=  1; hi_tab[ 0]=  1;  lo_tab[ 1]=  1; hi_tab[ 1]=  1;
        lo_tab[ 2]=  2; hi_tab[ 2]=  2;  lo_tab[ 3]=  2; hi_tab[ 3]=  2;
        lo_tab[ 4]=  2; hi_tab[ 4]=  2;  lo_tab[ 5]=  3; hi_tab[ 5]=  3;
        lo_tab[ 6]=  3; hi_tab[ 6]=  3;  lo_tab[ 7]=  4; hi_tab[ 7]=  4;
        lo_tab[ 8]=  4; hi_tab[ 8]=  4;  lo_tab[ 9]=  5; hi_tab[ 9]=  5;
        lo_tab[10]=  6; hi_tab[10]=  6;  lo_tab[11]=  7; hi_tab[11]=  7;
        lo_tab[12]=  8; hi_tab[12]=  9;  lo_tab[13]= 10; hi_tab[13]= 11;
        lo_tab[14]= 12; hi_tab[14]= 13;  lo_tab[15]= 14; hi_tab[15]= 15;
        lo_tab[16]= 16; hi_tab[16]= 19;  lo_tab[17]= 20; hi_tab[17]= 22;
        lo_tab[18]= 23; hi_tab[18]= 26;  lo_tab[19]= 27; hi_tab[19]= 31;
        lo_tab[20]= 32; hi_tab[20]= 38;  lo_tab[21]= 39; hi_tab[21]= 45;
        lo_tab[22]= 46; hi_tab[22]= 53;  lo_tab[23]= 54; hi_tab[23]= 63;
        lo_tab[24]= 64; hi_tab[24]= 76;  lo_tab[25]= 77; hi_tab[25]= 90;
        lo_tab[26]= 91; hi_tab[26]=107;  lo_tab[27]=108; hi_tab[27]=127;
        lo_tab[28]=128; hi_tab[28]=152;  lo_tab[29]=153; hi_tab[29]=181;
        lo_tab[30]=182; hi_tab[30]=215;  lo_tab[31]=216; hi_tab[31]=255;
    end

    reg [63:0] po [0:255], pf [0:255];
    reg        frame_mode;
    integer    errors = 0, bars_seen = 0, frames = 0, seed = 11, k, b;
    reg [63:0] exp_o, exp_f;

    // random back-pressure on the output
    always @(negedge clk) out_ready <= ($random(seed) & 3) != 0;

    // checker: every accepted output bar against the reference sum
    integer expect_bar = 0, kc;          // kc: checker's own loop variable
    event   frame_done;                  // checker saw the last bar accepted
    always @(posedge clk) if (!rst && out_valid && out_ready) begin
        exp_o = 0; exp_f = 0;
        for (kc = 0; kc < 256; kc = kc + 1)
            if (frame_mode ? (kc >= lo_tab[out_index] && kc <= hi_tab[out_index])
                           : (kc / 8 == out_index)) begin
                exp_o = exp_o + po[kc]; exp_f = exp_f + pf[kc];
            end
        if (out_index != expect_bar || out_original !== exp_o || out_filtered !== exp_f
            || out_last !== (out_index == 31)) begin
            errors = errors + 1;
            if (errors < 10)
                $display("MISMATCH frame %0d mode %0d bar %0d (expected bar %0d): got %0d/%0d want %0d/%0d",
                         frames, frame_mode, out_index, expect_bar, out_original, out_filtered, exp_o, exp_f);
        end
        bars_seen  = bars_seen + 1;
        expect_bar = out_last ? 0 : expect_bar + 1;
        if (out_last) -> frame_done;
    end

    task automatic send_frame(input mode, input flip_mid);
        begin
            for (k = 0; k < 256; k = k + 1) begin
                po[k] = {$random(seed)} & 64'h001F_FFFF_FFFF_FFFF;  // up to 53 bits like Tim's bins
                pf[k] = {$random(seed), $random(seed)} & 64'h001F_FFFF_FFFF_FFFF;
            end
            log_mode = mode;
            frame_mode = flip_mid ? !mode : mode;
            for (k = 0; k < 256; k = k + 1) begin
                while (($random(seed) & 7) == 0) @(negedge clk);   // random gaps
                if (flip_mid && k == 128) log_mode = !mode;          // whole frame uses the new mode
                @(negedge clk);
                in_index = k; in_original = po[k]; in_filtered = pf[k];
                in_valid = 1; in_last = (k == 255);
                @(posedge clk); while (!in_ready) @(posedge clk);
            end
            @(negedge clk); in_valid = 0; in_last = 0;
            // wait until all 32 bars are out
            @(frame_done);                   // last bar accepted and checked
            @(negedge clk);                  // then it is safe to overwrite po/pf
            frames = frames + 1;
        end
    endtask

    initial begin
        repeat (4) @(negedge clk); rst = 0;
        send_frame(0, 0);  send_frame(1, 0);
        send_frame(1, 1);  send_frame(0, 1);
        repeat (3) begin send_frame(0, 0); send_frame(1, 0); end
        repeat (20) @(negedge clk);
        if (errors == 0 && bars_seen == 32 * frames)
            $display("PASS log_bands: %0d frames, %0d bars, lin + log sums exact", frames, bars_seen);
        else
            $display("FAIL log_bands: %0d errors, %0d bars for %0d frames", errors, bars_seen, frames);
        $finish;
    end
endmodule

`default_nettype wire
