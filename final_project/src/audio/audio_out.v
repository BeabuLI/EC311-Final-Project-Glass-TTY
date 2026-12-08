`timescale 1ns / 1ps                 // simulation time unit 1 ns, precision 1 ps (simulation only)
`default_nettype none                // make undeclared signal names an ERROR instead of silently
                                     // creating 1-bit wires (catches typos like the dac_sample bug)

// ============================================================================
// audio_out
//   Microphone -> FIR filter -> audio jack (AUD_PWM), running alongside Tim's
//   fft_audio_top.
//
//   Why a second microphone capture?
//   fft_audio_top does not export its 16 kHz PCM samples, and Tim's files are
//   kept unchanged. So this module runs its OWN pdm_capture on the same
//   MIC_DATA pin. Its reset synchronizer is an exact copy of fft_audio_top's,
//   so with the same reset_n and the same parameters, both captures run
//   cycle-for-cycle in step. This copy's mic_clk output is left unconnected:
//   Tim's copy drives the physical MIC_CLK pin, and this one just samples
//   MIC_DATA at the same moments.
//
//   Controls:
//     highpass  0 = use the low-pass coefficients (lp), 1 = high-pass (hp)
//     bass      1 = use the 250 Hz low-pass coefficients (bass), overriding highpass
//     filtered  0 = play the raw mic audio,  1 = play the FIR output
//     enable    1 = sound on (may come straight from a switch: it is
//               synchronized inside this module)
//
//   Output: a first-order sigma-delta modulator running at 100 MHz. The
//   board's analog low-pass filter averages the fast bit stream back into an
//   audio voltage. GAIN_SHIFT boosts the quiet microphone signal
//   (x2 per step, with saturation so loud sounds clip instead of wrapping).
// ============================================================================
module audio_out #(
    parameter integer GAIN_SHIFT         = 2,    // output gain = 2^GAIN_SHIFT (2 -> x4)
    parameter integer MIC_WARMUP_SAMPLES = 320,  // samples ignored after reset while the mic settles
    parameter integer MIC_HALF_PERIOD    = 25,   // mic clock half-period in system clocks:
                                                 //   100 MHz / (2 x 25) = 2 MHz mic clock
    parameter integer MIC_CAPTURE_LEAD   = 5,    // timing offset (in clocks) for when MIC_DATA is
                                                 //   sampled relative to the mic clock edge;
                                                 //   must match fft_audio_top's value
    parameter LP_FILE = "fir_lp.mem",            // low-pass FIR coefficients (one hex value per line)
    parameter HP_FILE = "fir_hp.mem",            // high-pass FIR coefficients
    parameter BASS_FILE = "fir_bass.mem"         // 250 Hz low-pass FIR coefficients
) (
    input  wire clk,                 // 100 MHz system clock (Nexys A7)
    input  wire reset_n,             // reset, active LOW (e.g. the CPU_RESETN button)
    input  wire mic_data,            // PDM bit stream from the onboard microphone (MIC_DATA pin)
    input  wire enable,              // sound on/off switch (asynchronous)
    input  wire highpass,            // choose filter: 0 = low-pass, 1 = high-pass
    input  wire bass,                // 1 = 250 Hz low-pass instead (overrides highpass)
    input  wire filtered,            // choose source: 0 = raw audio, 1 = FIR output
    output reg  aud_pwm = 1'b0,      // 1-bit audio output to the AUD_PWM pin
    output wire active               // 1 when sound is enabled (can drive an LED)
);

    // ------------------------------------------------------------------------
    // Reset synchronizer (identical to the one in fft_audio_top)
    //   - Reset turns ON immediately when reset_n goes low (asynchronous assert)
    //   - Reset turns OFF only on clock edges, 3 clocks after reset_n goes high
    //     (synchronous release), so every flip-flop leaves reset in the same cycle.
    // ------------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) reg [2:0] reset_sync = 3'b111;   // starts "in reset"; ASYNC_REG tells
                                                              // Vivado these are synchronizer flops
                                                              // (keep them close, don't optimize away)
    always @(posedge clk or negedge reset_n) begin            // react to the clock OR to reset_n falling
        if (!reset_n) reset_sync <= 3'b111;                   // reset pressed: force all 1s at once
        else reset_sync <= {reset_sync[1:0], 1'b0};           // released: shift a 0 in each clock
    end
    wire rst = reset_sync[2];                                 // internal reset, active HIGH:
                                                              // stays 1 for 3 clocks after release, turn to 0 when reset_sync msb is 0
  

    // ------------------------------------------------------------------------
    // Enable synchronizer: a switch can change at any moment, unrelated to the
    // clock. Passing it through two flip-flops prevents metastability (an
    // undefined in-between value) from reaching the rest of the logic.
    // ------------------------------------------------------------------------
    (* ASYNC_REG = "TRUE" *) reg [1:0] en_sync = 2'b00;      // two-stage synchronizer, starts off
    always @(posedge clk) en_sync <= {en_sync[0], enable};    // shift the switch value through
    assign active = en_sync[1];                               // the clean, synchronized enable

    // ------------------------------------------------------------------------
    // Microphone capture: PDM bits -> 16-bit PCM samples at about 16 kHz
    //   (Tim's pdm_capture module: generates the mic clock, filters and
    //   decimates the bit stream into PCM)
    // ------------------------------------------------------------------------
    wire               pcm_valid;    // 1-clock pulse when a new PCM sample is ready
    wire signed [15:0] pcm;          // the PCM sample (signed, -32768..32767)
    pdm_capture #(.WARMUP_SAMPLES(MIC_WARMUP_SAMPLES),        // same settings as Tim's copy,
                  .MIC_HALF_PERIOD(MIC_HALF_PERIOD),          // so both captures stay in step
                  .CAPTURE_LEAD(MIC_CAPTURE_LEAD)) u_mic (
        .clk(clk), .rst(rst),
        .mic_data(mic_data),         // shared MIC_DATA input
        .mic_clk(),                  // left open: Tim's copy drives the MIC_CLK pin
        .sample_tick(),              // not needed here
        .pcm_sample(pcm),            // -> new PCM sample
        .pcm_valid(pcm_valid)        // -> its valid pulse
    );

    // ---------------------------- --------------------------------------------
    // FIR filter: low-pass, high-pass or bass, coefficients from the .mem files
    // ------------------------------------------------------------------------
    wire               fir_valid;    // 1-clock pulse when a filtered sample is ready
    wire signed [15:0] fir_sample;   // the filtered sample
    audio_fir #(.LP_FILE(LP_FILE), .HP_FILE(HP_FILE), .BASS_FILE(BASS_FILE)) u_fir (
        .clk(clk), .rst(rst),
        .highpass(highpass),         // which coefficient bank to use
        .bass(bass),                 // 250 Hz low-pass overrides highpass
        .in_valid(pcm_valid),        // filter runs once per new mic sample
        .in_sample(pcm),
        .out_sample(fir_sample),
        .out_valid(fir_valid)
    );

    // ------------------------------------------------------------------------
    // Sample-and-hold: the output stage runs on EVERY 100 MHz clock, but new
    // samples only arrive ~16,000 times per second. Hold the newest sample
    // (raw or filtered, chosen by `filtered`) until the next one arrives.
    // ------------------------------------------------------------------------
    reg signed [15:0] hold = 16'sd0;                          // the sample currently being played
    always @(posedge clk) begin
        if (rst) hold <= 16'sd0;                              // silence during reset
        else if (filtered ? fir_valid : pcm_valid)            // a new sample from the chosen source?
            hold <= filtered ? fir_sample : pcm;              // store it
    end

    // ------------------------------------------------------------------------
    // Gain with saturation: multiply by 2^GAIN_SHIFT, then clip to 16 bits.
    // Without clipping, a too-loud value would wrap around (e.g. a large
    // positive value becoming negative), which sounds like harsh crackling.
    // ------------------------------------------------------------------------
    wire signed [31:0] boosted = $signed(hold) <<< GAIN_SHIFT;  // widen to 32 bits, then shift left
    wire signed [15:0] level = (boosted > 32'sd32767)  ? 16'sh7fff :   // too high -> max value
                               (boosted < -32'sd32768) ? 16'sh8000 :   // too low  -> min value
                                                         boosted[15:0]; // in range -> keep

    // ------------------------------------------------------------------------
    // First-order sigma-delta modulator: turns the 16-bit level into a fast
    // stream of 1-bit pulses whose DENSITY of 1s matches the level:
    //   density of 1s = (level + 32768) / 65536
    //   (-32768 -> almost always 0, 0 -> half 1s, +32767 -> almost always 1)
    // ------------------------------------------------------------------------
    wire [15:0] u = {~level[15], level[14:0]};    // signed -> unsigned ("offset binary"):
                                                  // flipping the sign bit maps -32768..32767
                                                  // to 0..65535, so 0 (silence) becomes 32768
    reg  [15:0] sd_acc = 16'd0;                   // the running accumulator
    always @(posedge clk) begin
        if (rst || !active) begin                 // in reset, or sound switched off:
            sd_acc  <= 16'd0;                     //   clear the accumulator
            aud_pwm <= 1'b0;                      //   output stays low (silent)
        end else begin
            {aud_pwm, sd_acc} <= {1'b0, sd_acc} + {1'b0, u};   // add the level each clock (17-bit sum):
                                                                // the CARRY OUT becomes the output bit,
                                                                // the lower 16 bits are kept for next time.
                                                                // Bigger level -> carries more often
                                                                // -> more 1s in the bit stream.
        end
    end
endmodule

`default_nettype wire                // restore the default for any files compiled after this one
