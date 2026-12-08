# Shared setup for the GUI viewer and the separate batch checks.
set waveform_root [file normalize [file join [file dirname [info script]] .. ..]]
set waveform_modules {pcm_fifo pdm_capture frequency_bin_filter fft_forward fft_spectrum fft_audio_top fft_spectrum_board}
proc launch_module_waveform {module} {
    global waveform_root waveform_modules
    if {$module ni $waveform_modules} {error "Choose one of: $waveform_modules"}
    catch {close_sim}
    if {![llength [get_projects -quiet]]} {
        open_project [file join $waveform_root vivado fft_audio.xpr]
    }
    foreach source [concat [glob [file join $waveform_root tb waveforms *.sv]] \
                           [glob [file join $waveform_root tb waveforms *.mem]]] {
        if {![llength [get_files -quiet [list $source]]]} {
            add_files -norecurse -fileset sim_1 [list $source]
        }
        set_property used_in_synthesis false [get_files [list $source]]
        if {[file extension $source] eq ".mem"} {
            set_property file_type {Memory Initialization Files} [get_files [list $source]]
        }
    }
    set top ${module}_tb
    set_property top $top [get_filesets sim_1]
    set_property generic {} [get_filesets sim_1]
    set_property xsim.simulate.runtime {0ns} [get_filesets sim_1]
    update_compile_order -fileset sim_1
    launch_simulation
    # A dedicated configuration avoids depending on the GUI's saved wave layout.
    create_wave_config $top
    set signed_signals {input_sample pcm_in pcm_sample captured_pcm positive_level negative_level balanced_level input_real input_imag output_real output_imag original_real original_imag rotated_real rotated_imag fft_real fft_imag impulse_bin0 impulse_bin511 tone_bin32 tone_bin480}
    foreach object [get_objects /$top/*] {
        set signal [lindex [split $object /] end]
        set radix [expr {$signal in $signed_signals ? "dec" : "unsigned"}]
        if {$signal eq "read_history"} {set radix hex}
        add_wave -radix $radix $object
    }
    run all
    if {[get_value -radix unsigned /$top/done] ne "1"} {error "$top did not finish"}
    catch {wave zoom full}
    file mkdir [file join $waveform_root vivado waveforms]
    save_wave_config [file join $waveform_root vivado waveforms $top.wcfg]
    puts "WAVEFORM READY: $top (DONE is completion, numerical checks are in verify_module_waveforms.tcl)"
}
