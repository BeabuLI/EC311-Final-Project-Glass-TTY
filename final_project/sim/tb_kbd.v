`timescale 1ns / 1ps
// Terminal behaviour test (main top). Splash skipped.
module tb_kbd;
    reg clk = 0, rstn = 0, rx = 1, kclk = 1, kdat = 1;
    always #5 clk = ~clk;
    wire [3:0] r, g, b; wire hs, vs; wire [15:0] led; wire aud_pwm, aud_sd;
    // LIVE_SPECTRUM=0: terminal test only, no xfft IP needed for iverilog.
    nexys_a7_main_top #(.LIVE_SPECTRUM(0)) d (.CLK100MHZ(clk), .CPU_RESETN(rstn), .BTNC(1'b0),
        .UART_TXD_IN(rx), .PS2_CLK(kclk), .PS2_DATA(kdat), .SW0(1'b0), .SW15(1'b0),
        .AUD_PWM(aud_pwm), .AUD_SD(aud_sd),
        .VGA_R(r), .VGA_G(g), .VGA_B(b), .VGA_HS(hs), .VGA_VS(vs), .LED(led));

    task ps2(input [7:0] c); integer k; reg [10:0] f; begin
        f = {1'b1, ~^c, c, 1'b0};
        for (k = 0; k < 11; k = k + 1) begin
            kdat = f[k]; #20000; kclk = 0; #40000; kclk = 1; #20000;
        end
        #200000;
    end endtask
    task key(input [7:0] c); begin ps2(c); ps2(8'hF0); ps2(c); end endtask
    task uart(input [7:0] c); integer k; begin
        rx = 0; #8680; for (k = 0; k < 8; k = k + 1) begin rx = c[k]; #8680; end rx = 1; #8680;
        #2000;
    end endtask
    task uarts(input [8*16:1] s); integer k; begin
        for (k = 16; k >= 1; k = k - 1) if (s[8*k -: 8] != 0) uart(s[8*k -: 8]);
    end endtask
    task left;  begin uart(8'h1B); uart("["); uart("D"); end endtask
    task up;    begin uart(8'h1B); uart("["); uart("A"); end endtask
    task down;  begin uart(8'h1B); uart("["); uart("B"); end endtask

    function [8*8:1] rowtxt(input integer row); integer k; begin
        for (k = 0; k < 8; k = k + 1) rowtxt[8*(8-k) -: 8] = d.u_text.u_term.mem[row*32 + k];
    end endfunction

    integer errors = 0;
    task expect_row(input integer row, input [8*8:1] want); begin
        if (rowtxt(row) !== want) begin
            $display("FAIL row %0d = '%s' want '%s'", row, rowtxt(row), want); errors = errors + 1;
        end
    end endtask
    task expect_cur(input integer c, input integer rr); begin
        if (d.u_text.cursor_col !== c || d.u_text.cursor_row !== rr) begin
            $display("FAIL cursor=(%0d,%0d) want (%0d,%0d)", d.u_text.cursor_col, d.u_text.cursor_row, c, rr);
            errors = errors + 1;
        end
    end endtask
    task expect_graph(input v); begin
        if (d.u_text.graph_on !== v) begin $display("FAIL graph_on=%b want %b", d.u_text.graph_on, v); errors = errors + 1; end
    end endtask
    task expect_filter(input hp); begin
        if (d.u_text.filter_hp !== hp) begin $display("FAIL filter_hp=%b want %b", d.u_text.filter_hp, hp); errors = errors + 1; end
    end endtask
    task expect_src(input f); begin
        if (d.u_text.show_filt !== f) begin $display("FAIL show_filt=%b want %b", d.u_text.show_filt, f); errors = errors + 1; end
    end endtask
    task expect_full(input v); begin
        if (d.u_text.full_graph !== v) begin $display("FAIL full_graph=%b want %b", d.u_text.full_graph, v); errors = errors + 1; end
    end endtask

    initial begin
        d.u_text.splash = 1'b0;                              // skip boot splash
        #400 rstn = 1; #20000;

        // keyboard typing + Enter
        ps2(8'h12); key(8'h33); ps2(8'hF0); ps2(8'h12);      // 'H'
        key(8'h43); key(8'h5A);                              // 'i', Enter
        expect_row(0, "Hi      "); expect_cur(0, 1);

        // xaviersobased -> yuuuh
        uarts("xaviersobased"); uart(8'h0D);
        expect_row(1, "xavierso"); expect_row(2, "yuuuh   "); expect_cur(0, 3);

        // keyboard Up arrow
        ps2(8'hE0); ps2(8'h75); ps2(8'hE0); ps2(8'hF0); ps2(8'h75);
        expect_cur(0, 2);
        down; down; down;  expect_cur(0, 5);

        // insert in the middle: "helo" <- "l"  => "hello"
        uarts("helo"); left; uart("l");
        expect_row(5, "hello   "); expect_cur(4, 5);

        // backspace in the middle pulls text left: "he|llo" -> "hllo"
        left; left; uart(8'h08);
        expect_row(5, "hllo    "); expect_cur(1, 5);

        // backspace at column 0 goes up to the end of the previous line
        down; uarts(""); uart(8'h0D); expect_cur(0, 7);       // Enter on row 6 -> row 7
        up; up; expect_cur(0, 5);
        down; uart(8'h08); expect_cur(4, 5);                  // from (0,6) up to end of "hllo"

        // graph: opens window, clears screen, 4 text rows
        down; down; uart(8'h0D); uarts("graph"); uart(8'h0D);   // fresh line, col 0
        expect_graph(1'b1); expect_cur(0, 0); expect_row(5, "        ");
        uart(8'h0D); uart(8'h0D); uart(8'h0D); expect_cur(0, 3);
        uart(8'h0D); expect_cur(0, 0);                         // wraps inside 4 rows
        down; down; down; down; down; expect_cur(0, 3);        // clamps at row 3

        // Ctrl+F on the keyboard closes it
        ps2(8'h14); key(8'h2B); ps2(8'hF0); ps2(8'h14);
        expect_graph(1'b0);
        down; expect_cur(0, 4);                                // 20 rows again

        // clear
        uarts("abc"); uart(8'h0D); uarts("clear"); uart(8'h0D);
        expect_cur(0, 0); expect_row(4, "        ");

        // filter/display commands
        uarts("hp"); uart(8'h0D);   expect_filter(1'b1);
        uarts("lp"); uart(8'h0D);   expect_filter(1'b0);
        uarts("raw"); uart(8'h0D);  expect_src(1'b0);
        uarts("filt"); uart(8'h0D); expect_src(1'b1);
        uarts("full"); uart(8'h0D); expect_full(1'b1);
        uarts("win"); uart(8'h0D);  expect_full(1'b0);
        uarts("HP"); uart(8'h0D);   expect_filter(1'b1);   // case-insensitive

        // log / linear frequency view
        uarts("log"); uart(8'h0D);
        if (d.u_text.log_view !== 1'b1 || led[11] !== 1'b1) begin $display("FAIL log"); errors = errors + 1; end
        uarts("lin"); uart(8'h0D);
        if (d.u_text.log_view !== 1'b0) begin $display("FAIL lin"); errors = errors + 1; end

        // mic playback on the audio jack
        if (aud_sd !== 1'b0 || led[8] !== 1'b0) begin $display("FAIL audio on before 'sound'"); errors = errors + 1; end
        uarts("sound"); uart(8'h0D); #100;
        if (d.u_text.sound_on !== 1'b1 || aud_sd !== 1'b1 || led[8] !== 1'b1) begin
            $display("FAIL sound: sound_on=%b aud_sd=%b led8=%b", d.u_text.sound_on, aud_sd, led[8]); errors = errors + 1; end
        uarts("mute"); uart(8'h0D); #100;
        if (d.u_text.sound_on !== 1'b0 || aud_sd !== 1'b0) begin
            $display("FAIL mute: sound_on=%b aud_sd=%b", d.u_text.sound_on, aud_sd); errors = errors + 1; end

        if (errors == 0) $display("PASS kbd: insert, delete, backspace-up, xaviersobased, graph, Ctrl+F, clear, lp/hp/raw/filt/full/win/log/lin/sound/mute");
        $finish;
    end
endmodule
