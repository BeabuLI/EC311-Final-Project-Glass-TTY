# Main integrated project: TTY + graph + Tim FFT-V1 audio spectrum.
#   Vivado Tcl console:
#     cd <repo>/vivado
#     source create_project_main.tcl
# For A7-50T, set part_name to xc7a50tcsg324-1.
#
# Tim's standalone FFT bring-up remains:  ../scripts/create_project.tcl

set proj_name "tty_main_nexys_a7"
set part_name "xc7a100tcsg324-1"
set proj_dir  [file normalize [file join [pwd] $proj_name]]
set rtl_dir   [file normalize [file join [pwd] ".." "rtl"]]
set coeff_dir [file normalize [file join [pwd] ".." "coefficients"]]
set fir_dir   [file normalize [file join [pwd] ".." "fir"]]

create_project $proj_name $proj_dir -part $part_name -force
catch {set_property board_part digilentinc.com:nexys-a7-100t:part0:1.1 [current_project]}
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]

add_files -norecurse [list \
  [file join $rtl_dir nexys_a7_main_top.v] \
  [file join $rtl_dir nexys_a7_vga_top.v] \
  [file join $rtl_dir uart_rx.v] \
  [file join $rtl_dir ps2_keyboard.v] \
  [file join $rtl_dir vga_terminal.v] \
  [file join $rtl_dir font_rom.v] \
  [file join $rtl_dir spectrum_view.v] \
  [file join $rtl_dir spectrum_frame_buf.v] \
  [file join $rtl_dir log_bands.v] \
  [file join $rtl_dir sv_axis_labels_log.v] \
  [file join $rtl_dir color_gen.v] \
  [file join $rtl_dir power_to_db.v] \
  [file join $rtl_dir splash_rom.v] \
  [file join $rtl_dir boot_chime.v] \
  [file join $rtl_dir splash.hex] \
  [file join $rtl_dir font8x8.hex] \
  [file join $rtl_dir fft_audio_top.sv] \
  [file join $rtl_dir fft_spectrum.sv] \
  [file join $rtl_dir frequency_bin_filter.sv] \
  [file join $rtl_dir pcm_fifo.sv] \
  [file join $rtl_dir pdm_capture.sv] \
  [file join $coeff_dir filter_bank0.mem] \
  [file join $coeff_dir filter_bank1.mem] \
  [file join $fir_dir audio_out.v] \
  [file join $fir_dir audio_fir.v] \
  [file join $fir_dir fir_lp.mem] \
  [file join $fir_dir fir_hp.mem] \
]
# fft_spectrum_board.sv intentionally omitted (Tim's ILA-only top)

set_property file_type {Memory Initialization Files} [get_files {font8x8.hex splash.hex filter_bank0.mem filter_bank1.mem fir_lp.mem fir_hp.mem}]
add_files -fileset constrs_1 -norecurse [file normalize [file join [pwd] nexys_a7_main.xdc]]

# --- Tim's FFT IP recipe (from scripts/create_project.tcl), preserved settings ---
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

set_property top nexys_a7_main_top [current_fileset]
update_compile_order -fileset sources_1

puts "Project ready: $proj_dir/$proj_name.xpr  (top: nexys_a7_main_top)"
puts "TTY + graph + Tim fft_audio_top + FIR mic playback. Commands: lp/hp/raw/filt/full/win/log/lin/sound/mute."
