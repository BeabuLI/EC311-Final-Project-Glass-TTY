# Run sim, bitstream, or all from the integrated final_project root.
source [file join [file dirname [info script]] simulation_setup.tcl]
set action [lindex $argv 0]
if {$action eq ""} {set action sim}
if {$action ni {sim bitstream all}} {error "Expected sim, bitstream, or all"}
require_sim_project
set status [catch {
    if {$action in {sim all}} {
        set generic {}
        if {[lindex $argv 1] eq "retest256"} {set generic {RETEST_256=1}}
        run_checked_simulation tb_spectrum passed $generic
    }
    if {$action in {bitstream all}} {
        if {[get_property PROGRESS [get_runs synth_1]] ne "100%" || [get_property NEEDS_REFRESH [get_runs synth_1]]} {
            reset_run synth_1
            launch_runs synth_1 -jobs 4
            wait_on_run synth_1
        }
        if {[get_property STATUS [get_runs synth_1]] ne "synth_design Complete!"} {error "Synthesis failed"}
        if {[get_property STATUS [get_runs impl_1]] ne "write_bitstream Complete!" || [get_property NEEDS_REFRESH [get_runs impl_1]]} {
            reset_run impl_1
            launch_runs impl_1 -to_step write_bitstream -jobs 4
            wait_on_run impl_1
        }
        if {[get_property STATUS [get_runs impl_1]] ne "write_bitstream Complete!"} {error "Bitstream build failed"}
        open_run impl_1
        file mkdir [file join $project_dir reports]
        report_timing_summary -file [file join $project_dir reports timing.rpt]
        report_drc -file [file join $project_dir reports drc.rpt]
        set setup [get_property SLACK [get_timing_paths -delay_type max -max_paths 1]]
        set hold [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]
        if {$setup < 0 || $hold < 0} {error "Timing failed: setup=$setup hold=$hold"}
        puts "CHECK PASSED: integrated bitstream; setup=$setup hold=$hold"
    }
} result options]
catch {close_project}
if {$status} {return -options $options $result}