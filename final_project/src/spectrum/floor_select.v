// ============================================================================
// floor_select
//   Picks the dB floor for power_to_db from 5 switches.
//   One switch = one floor value. If several are on, the highest switch wins.
//   Steps of 20 log2q units = 2.5 doublings of power = ~7.5 dB each.
//
//   The result is registered: this syncs the switches to the clock and keeps
//   the floor out of power_to_db's timing path.
//
//   Wiring:  playground (spectrum_top): .sw(ui_in[7:3])
//            Nexys A7 board top:        .sw(SW[15:11])  (+ pins in the .xdc)
// ============================================================================
module floor_select (
    input  wire       clk,
    input  wire [4:0] sw,          // sw[4] = highest switch (e.g. SW15)
    output reg  [8:0] floor_out    // log2q value shown as height 0
);
    // priority chain: the first switch that is on (from the top) wins
    wire [8:0] floor_sel = sw[4] ? 9'd220 :
                           sw[3] ? 9'd200 :
                           sw[2] ? 9'd180 :
                           sw[1] ? 9'd160 :
                           sw[0] ? 9'd140 :
                                   9'd120;   // all off

    initial floor_out = 9'd120;
    always @(posedge clk)
        floor_out <= floor_sel;
endmodule
