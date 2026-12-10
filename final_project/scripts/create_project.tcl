# Glass TTY: Vivado project for the Nexys A7-100T
#   Terminal + live microphone spectrum (Tim's FFT) + FIR audio out.
#
#   Vivado Tcl console (from any folder):
#     source <path>/final_project/scripts/create_project.tcl
#   or batch:
#     vivado -mode batch -source scripts/create_project.tcl
#
#   Creates  final_project/vivado_project/glass_tty.xpr
#   Sources: every .v/.sv under src/ (one folder per block), memory files in
#            src/mem/, constraints in constraints/. playground/ and sim/ are
#            not synthesized (sim/ is registered for simulation only).

set root      [file normalize [file join [file dirname [info script]] ..]]
set proj_name "glass_tty"
set proj_dir  [file join $root vivado_project]
if {[info exists ::env(GLASS_TTY_BUILD_DIR)]} {set proj_dir [file normalize $::env(GLASS_TTY_BUILD_DIR)]}
set part_name "xc7a100tcsg324-1"

create_project $proj_name $proj_dir -part $part_name -force
catch {set_property board_part digilentinc.com:nexys-a7-100t:part0:1.1 [current_project]}
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]

# ---- design sources: src/<block>/*.v, *.sv ----
set sources [concat [glob [file join $root src * *.v]] [glob [file join $root src * *.sv]]]
add_files -norecurse $sources

# ---- memory files for $readmemh (found by file name once added) ----
set mems [concat [glob [file join $root src mem *.hex]] [glob [file join $root src mem *.mem]]]
add_files -norecurse $mems
set_property file_type {Memory Initialization Files} [get_files $mems]

# ---- constraints ----
add_files -fileset constrs_1 -norecurse [file join $root constraints nexys_a7_main.xdc]

# ---- Tim's FFT IP: Xilinx xfft, 512 points (do not change these settings) ----
if {[llength [get_ips -quiet fft_forward]] == 0} {
    create_ip -name xfft -vendor xilinx.com -library ip -version 9.1 -module_name fft_forward
}
set core [get_ips fft_forward]
set_property -dict [list \
    CONFIG.channels {1} \
    CONFIG.transform_length {512} \
    CONFIG.target_clock_frequency {100} \
    CONFIG.implementation_options {radix_2_lite_burst_io} \
    CONFIG.run_time_configurable_transform_length {false} \
    CONFIG.data_format {fixed_point} \
    CONFIG.input_width {16} \
    CONFIG.phase_factor_width {24} \
    CONFIG.scaling_options {unscaled} \
    CONFIG.rounding_modes {convergent_rounding} \
    CONFIG.aresetn {true} \
    CONFIG.output_ordering {natural_order} \
    CONFIG.throttle_scheme {nonrealtime}] $core
generate_target all $core

set_property top nexys_a7_main_top [get_filesets sources_1]
set_property top_auto_set false [get_filesets sources_1]
update_compile_order -fileset sources_1

# Simulation-only benches and memory fixtures; never synthesize these files.
set benches [concat [glob -nocomplain [file join $root sim *.v]] \
                    [glob -nocomplain [file join $root sim fft *.sv]] \
                    [glob -nocomplain [file join $root sim fft waveforms *.sv]]]
set fixtures [concat [glob -nocomplain [file join $root sim fft vectors spec_*.mem]] \
                     [glob -nocomplain [file join $root sim fft waveforms *.mem]]]
foreach file [concat $benches $fixtures] {
    add_files -fileset sim_1 -norecurse $file
    set_property used_in_synthesis false [get_files $file]
}
set_property file_type {Memory Initialization Files} [get_files $fixtures]
set_property top tb_spectrum [get_filesets sim_1]
set_property top_auto_set false [get_filesets sim_1]
set_property xsim.simulate.runtime {0ns} [get_filesets sim_1]
update_compile_order -fileset sim_1
puts "Project ready: $proj_dir/$proj_name.xpr  (top: nexys_a7_main_top)"
puts "Commands: graph/full/win/lp/hp/raw/filt/log/lin/sound/mute. SW15..SW11 = dB floor."
