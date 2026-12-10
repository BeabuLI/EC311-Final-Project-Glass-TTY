source [file join [file dirname [info script]] simulation_setup.tcl]
set status [catch {run_checked_simulation tb_realtime passed} result options]
catch {close_project}
if {$status} {return -options $options $result}
