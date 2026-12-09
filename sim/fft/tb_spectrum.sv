`timescale 1ns/1ps

module tb_spectrum #(parameter integer RETEST_256=0);
    reg clk = 0;
    wire [5:0] bands_done;
    wire custom_done, microphone_done, timing_done, overflow_done;
    reg passed = 0;
    genvar g;
    generate for (g=0; g<6; g=g+1) begin : configurations
        if (!RETEST_256 || g==5) begin : active
            wire gated_clk = clk && !bands_done[g];
            check_spectrum #(.NUM_BANDS(8 << g)) check (.clk(gated_clk), .done(bands_done[g]));
        end else begin : skipped
            assign bands_done[g]=1'b1;
        end
    end endgenerate
    generate if (!RETEST_256) begin : custom
        wire custom_clk = clk && !custom_done;
        check_spectrum #(.CUSTOM(1), .BANK0_FILE("spec_custom_bank0.mem"), .BANK1_FILE("spec_custom_bank1.mem"))
            custom_check (.clk(custom_clk), .done(custom_done));
    end else begin
        assign custom_done=1'b1;
    end endgenerate
    check_capture_clock timing_check (.clk(clk), .done(timing_done));
    check_microphone_spectrum microphone_check (.done(microphone_done));
    wire overflow_clk = clk && !overflow_done;
    check_overflow overflow_check (.clk(overflow_clk), .done(overflow_done));
    initial begin
        do begin #5 clk=1; #5 clk=0; end
        while (!(&bands_done) || !custom_done || !timing_done || !overflow_done);
    end
    initial begin
        wait ((&bands_done) && custom_done && microphone_done && timing_done && overflow_done);
        passed=1;
        if(RETEST_256)
            $display("PASS tb_spectrum: focused 256-band/component regression, microphone, switch, timing and overflow/reset");
        else
            $display("PASS tb_spectrum: all band counts, paired power, custom responses, microphone, switch, stalls and overflow/reset");
        $finish;
    end
    initial begin #100_000_000; $fatal(1,"Spectrum tests timed out"); end
endmodule

module check_spectrum #(
    parameter integer NUM_BANDS=32,
    parameter integer CUSTOM=0,
    parameter BANK0_FILE="filter_bank0.mem",
    parameter BANK1_FILE="filter_bank1.mem"
) (input wire clk, output reg done=0);
    localparam integer LENGTH=8*NUM_BANDS;
    reg rst=1, pcm_valid=0;
    reg [1:0] filter_select=0;
    reg signed [15:0] pcm=0;
    wire pcm_ready, valid, last, error;
    wire [1:0] selected;
    wire [7:0] index;
    wire [8:0] count;
    wire [31:0] frame;
    wire [63:0] raw_power, filtered_power;
    integer cycle=0, received=0, stalls=0;
    wire ready = !rst && cycle % 71 >= 35;
    reg signed [15:0] stimulus [0:4095];
    reg [63:0] expected_raw [0:LENGTH-1], expected_filtered [0:LENGTH-1];
    reg [63:0] tolerance_raw [0:LENGTH-1], tolerance_filtered [0:LENGTH-1];
    reg [63:0] difference;
    reg signed [31:0] expected_re [0:4095], expected_im [0:4095];
    integer fft_received=0, component_error, max_component_error=0;
    wire [179:0] packet={index,count,raw_power,filtered_power,last,frame,selected};
    reg [179:0] held;
    reg was_stalled=0;
    always @(negedge clk) cycle <= cycle+1;
    fft_spectrum #(.NUM_BANDS(NUM_BANDS), .BANK0_FILE(BANK0_FILE), .BANK1_FILE(BANK1_FILE)) dut (
        .clk(clk), .rst(rst), .filter_select(filter_select), .pcm_in(pcm),
        .pcm_in_valid(pcm_valid), .pcm_in_ready(pcm_ready),
        .band_index(index), .band_count(count), .original_power(raw_power), .filtered_power(filtered_power),
        .band_valid(valid), .band_ready(ready), .frame_last(last), .frame_id(frame), .frame_filter(selected), .frame_error(error)
    );
    initial begin
        $readmemh("spec_input.mem",stimulus);
        if(NUM_BANDS==256) begin
            $readmemh("spec_fft_re.mem",expected_re);
            $readmemh("spec_fft_im.mem",expected_im);
        end
        if (CUSTOM) begin
            $readmemh("spec_custom_raw_32.mem",expected_raw);
            $readmemh("spec_custom_filtered_32.mem",expected_filtered);
            $readmemh("spec_custom_raw_tol_32.mem",tolerance_raw);
            $readmemh("spec_custom_filtered_tol_32.mem",tolerance_filtered);
        end else begin
            $readmemh($sformatf("spec_raw_%0d.mem",NUM_BANDS),expected_raw);
            $readmemh($sformatf("spec_filtered_%0d.mem",NUM_BANDS),expected_filtered);
            $readmemh($sformatf("spec_raw_tol_%0d.mem",NUM_BANDS),tolerance_raw);
            $readmemh($sformatf("spec_filtered_tol_%0d.mem",NUM_BANDS),tolerance_filtered);
        end
        repeat(8) @(negedge clk);
        rst=0;
        for(integer i=0;i<4096;i=i+1) begin
            @(negedge clk);
            pcm_valid=0;
            if(i%17==0) @(negedge clk);
            pcm=stimulus[i];
            filter_select=((i/512)%2) ^ (i%512>64);
            pcm_valid=1;
            do @(posedge clk); while(!pcm_ready);
        end
        @(negedge clk); pcm_valid=0;
        wait(received==LENGTH);
        repeat(20) @(negedge clk);
        if(stalls==0 || error) $fatal(1,"Missing stall coverage or frame error");
        $display("PASS %0d bands custom=%0d: %0d paired powers match independent DFT; DC/Nyquist, LP/HP, metadata, stalls",NUM_BANDS,CUSTOM,LENGTH);
        if(NUM_BANDS==256) begin
            if(fft_received!=4096) $fatal(1,"Missing FFT component coverage");
            $display("PASS 4096 individual complex FFT values; maximum component error %0d counts (bound 15 against rounded reference)",max_component_error);
        end
        done=1;
    end
    always @(posedge clk) begin
        if(!rst) begin
            if(error) $fatal(1,"FFT frame error");
            if(NUM_BANDS==256 && dut.fft_valid && dut.fft_ready) begin
                component_error=int'($signed(dut.fft_data[25:0]))-expected_re[fft_received];
                if(component_error<0) component_error=-component_error;
                if(component_error>max_component_error) max_component_error=component_error;
                if(component_error>15) $fatal(1,"FFT real component error %0d at %0d",component_error,fft_received);
                component_error=int'($signed(dut.fft_data[57:32]))-expected_im[fft_received];
                if(component_error<0) component_error=-component_error;
                if(component_error>max_component_error) max_component_error=component_error;
                if(component_error>15) $fatal(1,"FFT imaginary component error %0d at %0d",component_error,fft_received);
                fft_received=fft_received+1;
            end
            if(was_stalled && (!valid || packet!==held)) $fatal(1,"Data/metadata changed while stalled");
            was_stalled=valid && !ready;
            if(was_stalled) begin held=packet; stalls=stalls+1; end
            if(valid && ready) begin
                if(received>=LENGTH) $fatal(1,"Extra band output");
                if($isunknown(packet)) $fatal(1,"Unknown band data");
                if(index!=received%NUM_BANDS || count!=NUM_BANDS || frame!=received/NUM_BANDS ||
                   selected!=((received/NUM_BANDS)%2) || last!=(received%NUM_BANDS==NUM_BANDS-1))
                    $fatal(1,"Band/frame metadata mismatch at %0d",received);
                difference=raw_power>expected_raw[received] ? raw_power-expected_raw[received] : expected_raw[received]-raw_power;
                if(difference>tolerance_raw[received])
                    $fatal(1,"Original power mismatch B=%0d sample=%0d got=%0d expected=%0d bound=%0d",NUM_BANDS,received,raw_power,expected_raw[received],tolerance_raw[received]);
                difference=filtered_power>expected_filtered[received] ? filtered_power-expected_filtered[received] : expected_filtered[received]-filtered_power;
                if(difference>tolerance_filtered[received])
                    $fatal(1,"Filtered power mismatch B=%0d custom=%0d sample=%0d got=%0d expected=%0d bound=%0d",NUM_BANDS,CUSTOM,received,filtered_power,expected_filtered[received],tolerance_filtered[received]);
                if(!CUSTOM && (frame==2 || frame==3)) begin
                    if(index==NUM_BANDS/8 && raw_power<64'd1000000000) $fatal(1,"Missing 1 kHz peak");
                    if(index==3*NUM_BANDS/8 && raw_power<64'd1000000000) $fatal(1,"Missing 3 kHz peak");
                    if((frame==2 && index==NUM_BANDS/8) || (frame==3 && index==3*NUM_BANDS/8))
                        if(filtered_power*100 < raw_power*98) $fatal(1,"Passband attenuated unexpectedly");
                    if((frame==3 && index==NUM_BANDS/8) || (frame==2 && index==3*NUM_BANDS/8))
                        if(filtered_power*100 > raw_power) $fatal(1,"Stopband not attenuated");
                end
                received=received+1;
            end
        end
    end
endmodule

module check_capture_clock (input wire clk, output reg done = 0);
    reg rst = 1;
    reg mic_data = 1;
    wire mic_clk, valid;
    wire signed [15:0] pcm;
    time previous_rise, previous_pcm;
    integer pcm_count = 0;

    pdm_capture #(.WARMUP_SAMPLES(4)) dut (
        .clk(clk), .rst(rst), .mic_data(mic_data), .mic_clk(mic_clk),
        .sample_tick(), .pcm_sample(pcm), .pcm_valid(valid)
    );
    initial begin
        repeat (8) @(negedge clk);
        rst = 0;
        wait (done);
        @(negedge clk);
        rst = 1;
    end
    always @(negedge mic_clk) mic_data <= #70 1'b1;
    always @(posedge mic_clk) begin
        mic_data <= #10 1'bz;
        if (!rst && !done) begin
            if (previous_rise != 0 && $time - previous_rise != 500) $fatal(1, "Incorrect 2 MHz microphone clock");
            previous_rise = $time;
        end
    end
    always @(posedge clk) begin
        if (valid && !done) begin
            if (pcm_count > 0 && $time - previous_pcm != 62500) $fatal(1, "Incorrect default 16 kHz cadence");
            previous_pcm = $time;
            if (pcm !== 16'sd30517) $fatal(1, "Incorrect full-scale CIC gain: %0d", pcm);
            pcm_count = pcm_count + 1;
            if (pcm_count == 8) begin
                $display("PASS 100 MHz microphone divider and CIC sample cadence/full-scale gain");
                done = 1;
            end
        end
    end
endmodule


module check_microphone_spectrum(output reg done=0);
    localparam real TWO_PI=6.283185307179586;
    reg clk=0;
    always #125 if(!done) clk=~clk;
    reg reset_n=0, mic_data=0, sw_highpass=0;
    wire mic_clk, mic_lrsel, valid, last, data_reset, error;
    wire [1:0] selected;
    wire [7:0] index;
    wire [8:0] count;
    wire [31:0] frame;
    wire [63:0] raw_power, filtered_power;
    integer pdm_index=0, accumulator=0, captured=0, frames=0;
    integer peak_index=0;
    reg [63:0] peak_power=0;
    reg next_bit;
    fft_audio_top #(.MIC_WARMUP_SAMPLES(4), .MIC_HALF_PERIOD(1), .MIC_CAPTURE_LEAD(0)) dut (
        .clk(clk), .reset_n(reset_n), .mic_data(mic_data), .sw_highpass(sw_highpass), .sw_lowpass250(1'b0),
        .mic_clk(mic_clk), .mic_lrsel(mic_lrsel), .band_index(index), .band_count(count),
        .original_power(raw_power), .filtered_power(filtered_power), .band_valid(valid), .band_ready(1'b1),
        .frame_last(last), .frame_id(frame), .frame_filter(selected), .data_reset(data_reset), .data_error(error)
    );
    always @(negedge mic_clk) if(reset_n) begin
        accumulator=accumulator+128+$rtoi(64*$sin(TWO_PI*pdm_index/2000));
        next_bit=accumulator>=256;
        if(next_bit) accumulator=accumulator-256;
        pdm_index=(pdm_index+1)%2000;
        mic_data<=#70 next_bit;
    end
    always @(posedge mic_clk) mic_data<=#10 1'bz;
    initial begin
        repeat(8) @(negedge clk); reset_n=1;
        wait(frames==2);
        @(negedge clk); reset_n=0;
        repeat(6) @(negedge clk);
        if(valid || !data_reset || error) $fatal(1,"Microphone reset did not clear stream");
        $display("PASS modeled PDM microphone: paired 32-band spectra, 1 kHz peak, physical SW0 synchronization and LP/HP selection");
        done=1;
    end
    always @(posedge clk) if(reset_n && !data_reset) begin
        if(error) $fatal(1,"Microphone stream fault");
        if(dut.mic_valid) begin
            captured=captured+1;
            if(captured==256) sw_highpass<=1;
        end
        if(valid) begin
            if(frame!=frames || count!=32 || selected!=(frames%2)) $fatal(1,"Microphone frame/switch metadata mismatch");
            if(raw_power>peak_power) begin peak_power=raw_power; peak_index=index; end
            if(index==4) begin
                if(raw_power<64'd1000000000) $fatal(1,"Microphone tone peak too small");
                if(!selected && filtered_power*100<raw_power*98) $fatal(1,"Microphone low-pass rejected 1 kHz");
                if(selected && filtered_power*100>raw_power) $fatal(1,"Microphone high-pass passed 1 kHz");
            end
            if(last) begin
                if(index!=31 || peak_index!=4) $fatal(1,"Microphone peak/band mapping wrong");
                frames=frames+1; peak_power=0; peak_index=0;
            end
        end
    end
endmodule

module check_overflow(input wire clk, output reg done=0);
    reg reset_n=0;
    wire data_reset, error, valid;
    fft_audio_top #(.MIC_WARMUP_SAMPLES(4), .MIC_HALF_PERIOD(1), .MIC_CAPTURE_LEAD(0)) dut (
        .clk(clk), .reset_n(reset_n), .mic_data(1'b1), .sw_highpass(1'b0), .sw_lowpass250(1'b0),
        .mic_clk(), .mic_lrsel(), .band_index(), .band_count(), .original_power(), .filtered_power(),
        .band_valid(valid), .band_ready(1'b0), .frame_last(), .frame_id(), .frame_filter(),
        .data_reset(data_reset), .data_error(error)
    );
    initial begin
        repeat(8) @(negedge clk); reset_n=1;
        wait(error);
        repeat(3) @(negedge clk);
        if(!data_reset || valid) $fatal(1,"Overrun did not stop invalid spectra");
        reset_n=0;
        repeat(8) @(negedge clk);
        if(error || valid) $fatal(1,"Reset did not clear overflow");
        reset_n=1;
        repeat(8) @(negedge clk);
        if(data_reset || error) $fatal(1,"Capture did not recover after reset");
        $display("PASS sustained consumer backpressure causes explicit capture-overrun fault; CPU RESET recovers");
        done=1;
    end
endmodule
