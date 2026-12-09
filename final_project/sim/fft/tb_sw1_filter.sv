`timescale 1ns/1ps

// Real PDM/PCM sample rates, with a 4 MHz system clock for faster simulation.
// Frame modes: LP2k, LP250 with SW0 up, LP250 with SW0 down, HP2k.
module tb_sw1_filter;
    reg clk=0, reset_n=0, mic_data=0, sw_highpass=0, sw_lowpass250=0;
    wire mic_clk, mic_lrsel, band_valid, frame_last, data_reset, data_error;
    wire [1:0] frame_filter;
    wire [7:0] band_index;
    wire [8:0] band_count;
    wire [31:0] frame_id;
    wire [63:0] original_power, filtered_power;
    integer cycle=0, pdm_index=0, accumulator=0, density;
    integer accepted_samples=0, completed_frames=0, next_band=0, stalls=0;
    wire band_ready = cycle%19 >= 5;
    reg passed=0, was_stalled=0;
    wire [179:0] packet={band_index,band_count,frame_id,frame_filter,
                         frame_last,original_power,filtered_power};
    reg [179:0] held;
    reg [63:0] low_power [0:3];
    reg [63:0] high_power [0:3];
    reg [63:0] difference;
    reg [1:0] expected_mode;
    always #125 clk=~clk;
    always @(negedge clk) cycle=cycle+1;
    fft_audio_top #(.MIC_WARMUP_SAMPLES(4), .MIC_HALF_PERIOD(1),
                    .MIC_CAPTURE_LEAD(0)) dut (.*);

    // Two bin-centered tones, 125 Hz and 1 kHz. Keep PDM density in range.
    always @(negedge mic_clk) if(reset_n) begin
        density=128+$rtoi(32.0*$sin(6.283185307179586*pdm_index/16000.0))
                   +$rtoi(32.0*$sin(6.283185307179586*pdm_index/2000.0));
        accumulator=accumulator+density;
        pdm_index=(pdm_index+1)%16000;
        if(accumulator>=256) begin
            accumulator=accumulator-256;
            #70 mic_data=1;
        end else begin
            #70 mic_data=0;
        end
    end
    always @(posedge clk) if(reset_n && !data_reset) begin
        if(data_error) $fatal(1,"SW1 test capture/FFT fault");
        if(!dut.fifo_empty && dut.pcm_ready) begin
            accepted_samples=accepted_samples+1;
            // Change halfway through each frame: the current mode must hold.
            case(accepted_samples)
                256: begin sw_highpass<=1; sw_lowpass250<=1; end
                768: sw_highpass<=0;
                1280: begin sw_highpass<=1; sw_lowpass250<=0; end
                1792: begin sw_highpass<=0; sw_lowpass250<=1; end
            endcase
        end
        if(was_stalled && (!band_valid || packet!==held))
            $fatal(1,"SW1 data/metadata changed under backpressure");
        was_stalled=band_valid && !band_ready;
        if(was_stalled) begin held=packet; stalls=stalls+1; end
        if(band_valid && band_ready) begin
            expected_mode=completed_frames==0 ? 2'd0 : completed_frames==3 ? 2'd1 : 2'd2;
            if($isunknown(packet) || frame_filter!==expected_mode || frame_id!=completed_frames ||
               band_index!=next_band || band_count!=32 || frame_last!=(next_band==31))
                $fatal(1,"SW1 priority/frame latch mismatch: frame=%0d mode=%0d expected=%0d",frame_id,frame_filter,expected_mode);
            if(band_index==0 || band_index==4) begin
                if(original_power<64'd1000000000) $fatal(1,"Missing input tone");
                if(band_index==0) low_power[completed_frames]=filtered_power;
                else high_power[completed_frames]=filtered_power;
                if(expected_mode==0 && filtered_power*100<original_power*98)
                    $fatal(1,"Original 2 kHz LP passband changed");
                if(expected_mode==2 && band_index==0 &&
                   (filtered_power*100<original_power*70 || filtered_power*100>original_power*102))
                    $fatal(1,"250 Hz LP rejected the 125 Hz tone");
                if((expected_mode==1 || (expected_mode==2 && band_index==4)) &&
                   filtered_power*1000>original_power*10)
                    $fatal(1,"Selected filter failed to reject its stopband tone");
            end
            next_band=next_band+1;
            if(frame_last) begin completed_frames=completed_frames+1; next_band=0; end
        end
    end
    initial begin
        #2000 reset_n=1;
        wait(completed_frames==4);
        #1;
        difference=low_power[1]>low_power[2] ? low_power[1]-low_power[2] : low_power[2]-low_power[1];
        if(difference*100>low_power[1]*2 || stalls==0)
            $fatal(1,"SW0 changed the SW1 override result, or no stalls were covered");
        passed=1;
        $display("PASS tb_sw1_filter: all four switch combinations; SW1 priority with SW0 up/down; frame-latched mode; 125 Hz pass/1 kHz rejection; %0d stalled cycles",stalls);
        $finish;
    end
    initial begin #140000000; $fatal(1,"SW1 regression timed out"); end
endmodule
