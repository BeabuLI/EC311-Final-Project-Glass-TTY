# Run in batch mode. Select sim, bitstream, or all using -tclargs.
set root [file normalize [file join [file dirname [info script]] .. ..]]
set project_file [file join $root vivado fft_audio.xpr]
set action [lindex $argv 0]
if {$action eq ""} {set action all}
if {$action ni {sim bitstream all}} {error "Expected sim, bitstream, or all."}

open_project $project_file
set synth_started 0
if {$action in {bitstream all}} {
    if {[get_property PROGRESS [get_runs synth_1]] ne "100%" || [get_property NEEDS_REFRESH [get_runs synth_1]]} {
        reset_run synth_1
        launch_runs synth_1 -jobs 4
        set synth_started 1
    }
}

if {$action in {sim all}} {
    set_property top tb_spectrum [get_filesets sim_1]
    set retest_256 [expr {[lindex $argv 1] eq "retest256"}]
    set_property generic [list RETEST_256=$retest_256] [get_filesets sim_1]
    launch_simulation
    run all
    # XSim includes overridden top-level generics in the scope name.
    set passed [get_value -quiet -radix unsigned /tb_spectrum/passed]
    if {$passed eq ""} {
        set passed [get_value -radix unsigned "/tb_spectrum(RETEST_256=$retest_256)/passed"]
    }
    if {$passed ne "1"} {
        error "The XSim testbench did not reach its pass condition."
    }
    close_sim
    set_property generic {RETEST_256=0} [get_filesets sim_1]
    puts "CHECK PASSED: XSim paired spectrum powers, configurable bands, microphone capture and flow control"
}

if {$action in {bitstream all}} {
    if {$synth_started} {wait_on_run synth_1}
    if {[get_property STATUS [get_runs synth_1]] ne "synth_design Complete!"} {
        error "Synthesis failed. Check the synth_1 log."
    }
    if {[get_property STATUS [get_runs impl_1]] ne "write_bitstream Complete!" || [get_property NEEDS_REFRESH [get_runs impl_1]]} {
        reset_run impl_1
        launch_runs impl_1 -to_step write_bitstream -jobs 4
        wait_on_run impl_1
    }
    if {[get_property STATUS [get_runs impl_1]] ne "write_bitstream Complete!"} {
        error "Bitstream generation failed. Check the impl_1 log."
    }
    open_run impl_1
    set reports [file join $root vivado reports]
    file mkdir $reports
    report_timing_summary -file [file join $reports timing.rpt]
    set skew_report [report_bus_skew -return_string -warn_on_violation]
    set skew_file [open [file join $reports bus_skew.rpt] w]
    puts $skew_file $skew_report
    close $skew_file
    if {[regexp {VIOLATED} $skew_report]} {error "A debug-core bus-skew constraint failed."}
    report_utilization -file [file join $reports utilization.rpt]
    report_drc -file [file join $reports drc.rpt]
    report_io -file [file join $reports io.rpt]
    write_debug_probes -force [file join $root vivado fft_audio.runs impl_1 debug_nets.ltx]
    if {[llength [get_cells -quiet -hier -filter {REF_NAME =~ fft_inverse*}]]} {
        error "An inverse FFT remains in the implemented design."
    }
    set setup [get_property SLACK [get_timing_paths -delay_type max -max_paths 1]]
    set hold [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]
    puts "Post-route setup slack $setup ns, hold slack $hold ns"
    if {$setup < 0 || $hold < 0} {error "The routed design does not meet the 100 MHz timing constraint."}
}
close_project
