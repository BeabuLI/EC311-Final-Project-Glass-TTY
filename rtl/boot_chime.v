`timescale 1ns / 1ps
`default_nettype none

// Boot chime on the Nexys A7 mono audio jack (AUD_PWM / AUD_SD).
// Plays a short PC-style ascending square-wave arpeggio (C5-E5-G5-C6) once
// after configuration, while the boot splash is on screen.
// Square wave into AUD_PWM; the board's RC filter + amp turn it into a beep.
// No copyrighted sample: four synthesized tones.
module boot_chime (
    input  wire clk,        // 100 MHz
    input  wire rst,        // active high
    input  wire start,      // high while the splash is up (triggers once)
    output reg  aud_pwm = 1'b0,
    output wire aud_sd          // high = enable onboard audio amp
);
    assign aud_sd = 1'b1;

    localparam integer NNOTES = 5;   // 4 tones + trailing rest

    // half period in 100 MHz cycles (100e6 / (2*f))
    function [24:0] half_period(input [2:0] n);
        case (n)
            3'd0: half_period = 25'd95_556;   // C5   523 Hz
            3'd1: half_period = 25'd75_843;   // E5   659 Hz
            3'd2: half_period = 25'd63_776;   // G5   784 Hz
            3'd3: half_period = 25'd47_778;   // C6  1047 Hz
            default: half_period = 25'd0;     // silence
        endcase
    endfunction

    // note length in 100 MHz cycles
    function [24:0] note_len(input [2:0] n);
        case (n)
            3'd0: note_len = 25'd8_000_000;    // 80 ms
            3'd1: note_len = 25'd8_000_000;    // 80 ms
            3'd2: note_len = 25'd8_000_000;    // 80 ms
            3'd3: note_len = 25'd20_000_000;   // 200 ms final tone
            default: note_len = 25'd6_000_000; // 60 ms rest
        endcase
    endfunction

    localparam S_IDLE = 1'b0, S_PLAY = 1'b1;
    reg       st   = S_IDLE;
    reg       seen = 1'b0;      // start already consumed (play only once)
    reg [2:0] note = 3'd0;
    reg [24:0] tick = 25'd0;    // half-period phase
    reg [24:0] left = 25'd0;    // cycles left in this note

    always @(posedge clk) begin
        if (rst) begin
            st <= S_IDLE; seen <= 1'b0; aud_pwm <= 1'b0;
            note <= 3'd0; tick <= 25'd0; left <= 25'd0;
        end else case (st)
            S_IDLE: if (start && !seen) begin
                seen <= 1'b1;
                st <= S_PLAY;
                note <= 3'd0;
                tick <= 25'd0;
                left <= note_len(3'd0);
                aud_pwm <= 1'b1;
            end

            S_PLAY: if (left == 25'd0) begin
                if (note == NNOTES - 1) begin
                    st <= S_IDLE;
                    aud_pwm <= 1'b0;
                end else begin
                    note <= note + 3'd1;
                    left <= note_len(note + 3'd1);
                    tick <= 25'd0;
                    aud_pwm <= (half_period(note + 3'd1) != 25'd0);
                end
            end else begin
                left <= left - 25'd1;
                if (half_period(note) == 25'd0) begin
                    aud_pwm <= 1'b0;                       // rest
                end else if (tick + 25'd1 >= half_period(note)) begin
                    tick <= 25'd0;
                    aud_pwm <= ~aud_pwm;
                end else begin
                    tick <= tick + 25'd1;
                end
            end

            default: st <= S_IDLE;
        endcase
    end
endmodule

`default_nettype wire
