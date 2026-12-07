# Run in Vivado 2026.1 in batch mode or source from the Tcl Console.
set project_root [file normalize [file join [file dirname [info script]] ..]]
set project_dir [file join $project_root vivado]
set project_file [file join $project_dir fft_audio.xpr]
set part xc7a100tcsg324-1
set num_bands [lindex $argv 0]
if {$num_bands eq ""} {set num_bands 32}
if {$num_bands ni {8 16 32 64 128 256}} {error "Band count must be 8, 16, 32, 64, 128 or 256."}

if {[file exists $project_file]} {
    open_project $project_file
    if {[get_property PART [current_project]] ne $part} {
        error "The existing FFT audio project targets a different FPGA part."
    }
} else {
    create_project fft_audio $project_dir -part $part
}

# Remove the former reconstruction path and its simulation inputs from the
# project. Generated IP directories may remain on disk but are not active.
foreach pattern {*fft_round_trip.sv *fft_overlap_save.sv *tb_fft_audio.sv */fft_inverse.xci} {
    set obsolete [get_files -quiet $pattern]
    if {[llength $obsolete]} {remove_files $obsolete}
}
foreach memory [get_files -quiet */tb/vectors/*.mem] {
    if {![string match spec_* [file tail $memory]]} {remove_files $memory}
}
# Testbenches are optional. Drop stale test references when a source-only
# checkout reopens a project whose optional tb folder has been removed.
foreach test_file [get_files -quiet */tb/*] {
    if {![file exists $test_file]} {remove_files [list $test_file]}
}
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]
foreach source [lsort [glob [file join $project_root rtl *.sv]]] {
    if {[llength [get_files -quiet [list $source]]] == 0} {add_files -norecurse [list $source]}
}
# Audio playback path (mic -> FIR -> AUD_PWM). Synthesizable sources only;
# tb_*.v benches go to sim_1 below.
foreach source [lsort [glob -nocomplain [file join $project_root fir *.v]]] {
    if {[string match tb_* [file tail $source]]} {continue}
    if {[llength [get_files -quiet [list $source]]] == 0} {add_files -norecurse [list $source]}
}
foreach memory [concat [glob [file join $project_root coefficients *.mem]] \
                       [glob -nocomplain [file join $project_root fir fir_*.mem]] \
                       [glob -nocomplain [file join $project_root tb vectors spec_*.mem]]] {
    if {[llength [get_files -quiet [list $memory]]] == 0} {add_files -norecurse [list $memory]}
    set_property file_type {Memory Initialization Files} [get_files [list $memory]]
    if {[string match */tb/vectors/* $memory]} {set_property used_in_synthesis false [get_files [list $memory]]}
}
# Replace the earlier compact XDC when reopening an existing project.
set old_xdc [file join $project_root constraints nexys_a7_audio.xdc]
set old_constraints [get_files -quiet [list $old_xdc]]
if {[llength $old_constraints]} {remove_files $old_constraints}
set xdc [file join $project_root constraints Nexys-4-DDR-Master.xdc]
if {[llength [get_files -quiet [list $xdc]]] == 0} {add_files -norecurse -fileset constrs_1 [list $xdc]}
foreach bench [concat [glob -nocomplain [file join $project_root tb tb_*.sv]] \
                      [glob -nocomplain [file join $project_root fir tb_*.v]] \
                      [glob -nocomplain [file join $project_root tb waveforms *.sv]] \
                      [glob -nocomplain [file join $project_root tb waveforms *.mem]]] {
    if {[llength [get_files -quiet [list $bench]]] == 0} {add_files -norecurse -fileset sim_1 [list $bench]}
    set_property used_in_synthesis false [get_files [list $bench]]
    if {[file extension $bench] eq ".mem"} {
        set_property file_type {Memory Initialization Files} [get_files [list $bench]]
    }
}

foreach {module width} {fft_forward 16} {
    if {[llength [get_ips -quiet $module]] == 0} {
        create_ip -name xfft -vendor xilinx.com -library ip -version 9.1 -module_name $module
    }
    set core [get_ips $module]
    set_property -dict [list \
        CONFIG.channels {1} \
        CONFIG.transform_length {512} \
        CONFIG.target_clock_frequency {100} \
        CONFIG.implementation_options {radix_2_lite_burst_io} \
        CONFIG.run_time_configurable_transform_length {false} \
        CONFIG.data_format {fixed_point} \
        CONFIG.input_width $width \
        CONFIG.phase_factor_width {24} \
        CONFIG.scaling_options {unscaled} \
        CONFIG.rounding_modes {convergent_rounding} \
        CONFIG.aresetn {true} \
        CONFIG.output_ordering {natural_order} \
        CONFIG.throttle_scheme {nonrealtime}] $core
    generate_target all $core
}

if {[llength [get_ips -quiet spectrum_ila]] == 0} {
    create_ip -name ila -vendor xilinx.com -library ip -module_name spectrum_ila
}
set_property -dict [list CONFIG.C_NUM_OF_PROBES {1} CONFIG.C_PROBE0_WIDTH {180} \
    CONFIG.C_DATA_DEPTH {1024} CONFIG.C_INPUT_PIPE_STAGES {2}] [get_ips spectrum_ila]
generate_target all [get_ips spectrum_ila]
set_property top fft_spectrum_board [get_filesets sources_1]
set_property generic [list NUM_BANDS=$num_bands] [get_filesets sources_1]
if {[file exists [file join $project_root tb tb_spectrum.sv]]} {
    set_property top tb_spectrum [get_filesets sim_1]
    set_property generic {RETEST_256=0} [get_filesets sim_1]
    set simulation_status {full regression available}
} else {
    # Hardware builds do not require simulation stimulus. Select an existing
    # module instead of leaving sim_1 pointed at an absent testbench.
    set_property top fft_spectrum_board [get_filesets sim_1]
    set_property generic [list NUM_BANDS=$num_bands] [get_filesets sim_1]
    set simulation_status {no full regression; hardware build available}
}
set_property xsim.simulate.runtime {0ns} [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
close_project
puts "Project ready at $project_file with $num_bands linear bands and FIR audio playback ($simulation_status)"
