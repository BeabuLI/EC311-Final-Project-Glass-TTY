# Continuous microphone input, 16 kHz PCM, largest supported band count.
set root [file normalize [file join [file dirname [info script]] .. ..]]
open_project [file join $root vivado fft_audio.xpr]
set bench [file join $root tb tb_realtime.sv]
if {![llength [get_files -quiet [list $bench]]]} {add_files -norecurse -fileset sim_1 [list $bench]}
set_property used_in_synthesis false [get_files [list $bench]]
set_property top tb_realtime [get_filesets sim_1]
set_property generic {} [get_filesets sim_1]
set_property xsim.simulate.runtime {0ns} [get_filesets sim_1]
set status [catch {
    update_compile_order -fileset sim_1
    launch_simulation
    run all
    if {[get_value -radix unsigned /tb_realtime/passed] ne "1"} {
        error "Sustained real-time processing check did not pass."
    }
} result options]
catch {close_sim}
set_property top tb_spectrum [get_filesets sim_1]
set_property generic {RETEST_256=0} [get_filesets sim_1]
close_project
if {$status} {return -options $options $result}
puts "CHECK PASSED: sustained live processing deadlines and bounded FIFO occupancy"
