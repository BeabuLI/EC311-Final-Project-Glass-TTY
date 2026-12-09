source [file join [file dirname [info script]] simulation_setup.tcl]
# Batch validation kept separate from the readable stimulus benches.
source [file join [file dirname [info script]] module_waveforms.tcl]
set selected [lindex $argv 0]
if {$selected eq "" || $selected eq "all"} {set selected $waveform_modules}
proc value {signal} {
    global scope
    return [get_value -radix dec $scope/$signal]
}
proc expect {condition message} {
    if {![uplevel 1 [list expr $condition]]} {error $message}
}
foreach module $selected {
    launch_module_waveform $module
    set scope /${module}_tb
    switch $module {
        pcm_fifo {
            expect {[value read_history] == 0x000a0014001e0028} "FIFO read ordering failed"
            expect {[value count] == 0 && [value empty] == 1} "FIFO reset failed"
        }
        pdm_capture {
            expect {[value positive_level] == 30517 && [value negative_level] == -30518} "PDM DC levels failed"
            expect {abs([value balanced_level]) <= 1} "Balanced PDM failed"
        }
        frequency_bin_filter {
            expect {[value output_count] == 4} "Filter beat count failed"
            expect {[value rotated_real] == -200 && [value rotated_imag] == 1000} "Complex rotation failed"
            expect {[value output_real] == 33554431 && [value output_imag] == 0} "Filter saturation failed"
        }
        fft_forward {
            expect {[value completed_frames] == 2} "FFT frame count failed"
            expect {[value impulse_bin0] == 1024 && [value impulse_bin511] == 1024} "Impulse FFT failed"
            expect {abs([value tone_bin32]-256000) < 512 && abs([value tone_bin480]-256000) < 512} "Cosine FFT failed"
        }
        fft_spectrum {
            expect {[value completed_frames] == 2 && [value frame_error] == 0} "Spectrum framing failed"
            expect {[value raw_1khz] > 1000000000 && [value raw_3khz] > 1000000000} "Missing input tones"
            expect {[value lp_1khz] > [value raw_1khz]*0.98 && [value hp_1khz] < [value raw_1khz]*0.01} "1 kHz band selection failed"
            expect {[value hp_3khz] > [value raw_3khz]*0.98 && [value lp_3khz] < [value raw_3khz]*0.01} "3 kHz band selection failed"
        }
        fft_audio_top {
            expect {[value completed_frames] == 2 && [value data_error] == 0} "Microphone spectrum failed"
            expect {[value raw_1khz] > 1000000000 && [value lp_1khz] > [value raw_1khz]*0.9 && [value hp_1khz] < [value raw_1khz]*0.01} "PDM tone filtering failed"
            expect {[value mic_lrsel] == 0 && [value data_reset] == 0} "Microphone reset/wiring failed"
        }
        nexys_a7_main_top {
            expect {[value AUD_SD] == 0 && [value MIC_LRSEL] == 0 && [value mic_active] == 0} "Integrated pin/mute check failed"
            expect {[value data_reset] == 0 && [value data_error] == 0 && [value mic_edges] >= 8} "Integrated reset/capture check failed"
        }
    }
    puts "CHECK PASSED: $module waveform example"
    close_sim
}
# Restore the full regression as the default simulation top.
set_property top tb_spectrum [get_filesets sim_1]
set_property generic {RETEST_256=0} [get_filesets sim_1]
update_compile_order -fileset sim_1
close_project
