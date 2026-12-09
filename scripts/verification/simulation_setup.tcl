# Shared paths for the integrated project; no separate FFT/ILA design is used.
set root [file normalize [file join [file dirname [info script]] .. ..]]
set project_dir [file join $root vivado_project]
if {[info exists ::env(GLASS_TTY_BUILD_DIR)]} {
    set project_dir [file normalize $::env(GLASS_TTY_BUILD_DIR)]
}
set project_file [file join $project_dir glass_tty.xpr]

proc require_sim_project {} {
    global project_file project_dir
    if {![file exists $project_file]} {
        error "Create the integrated project first: source scripts/create_project.tcl"
    }
    if {![llength [get_projects -quiet]]} {
        open_project $project_file
    } elseif {![string equal -nocase [file normalize [get_property DIRECTORY [current_project]]] $project_dir]} {
        error "A different project is open. Open $project_file before running these tests."
    }
}

proc run_checked_simulation {top marker {generics {}}} {
    require_sim_project
    set sim [get_filesets sim_1]
    set old_top [get_property top $sim]
    set old_generic [get_property generic $sim]
    set status [catch {
        set_property top $top $sim
        set_property generic $generics $sim
        set_property xsim.simulate.runtime {0ns} $sim
        update_compile_order -fileset sim_1
        launch_simulation
        run all
        set result [get_value -quiet -radix unsigned /$top/$marker]
        if {$result eq "" && [llength $generics]} {
            set result [get_value -quiet -radix unsigned "/${top}([join $generics ,])/$marker"]
        }
        if {$result ne "1"} {error "$top did not reach its pass marker"}
        puts "CHECK PASSED: $top"
    } result options]
    catch {close_sim}
    set_property top $old_top $sim
    set_property generic $old_generic $sim
    if {$status} {return -options $options $result}
}
