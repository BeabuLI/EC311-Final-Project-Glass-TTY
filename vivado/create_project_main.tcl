# Main project: SW15 selects UART terminal (0) or spectrum display (1), VGA out.
#   Vivado Tcl console:
#     cd C:/path/to/tty_test/vivado
#     source create_project_main.tcl
# For A7-50T, set part_name to xc7a50tcsg324-1.

set proj_name "tty_main_nexys_a7"
set part_name "xc7a100tcsg324-1"
set proj_dir  [file normalize [file join [pwd] $proj_name]]
set rtl_dir   [file normalize [file join [pwd] ".." "rtl"]]

create_project $proj_name $proj_dir -part $part_name -force
catch {set_property board_part digilentinc.com:nexys-a7-100t:part0:1.1 [current_project]}

add_files -norecurse [list \
  [file join $rtl_dir nexys_a7_main_top.v] \
  [file join $rtl_dir nexys_a7_vga_top.v] \
  [file join $rtl_dir uart_rx.v] \
  [file join $rtl_dir ps2_keyboard.v] \
  [file join $rtl_dir vga_terminal.v] \
  [file join $rtl_dir font_rom.v] \
  [file join $rtl_dir spectrum_view.v] \
  [file join $rtl_dir splash_rom.v] \
  [file join $rtl_dir splash.hex] \
  [file join $rtl_dir font8x8.hex] \
]
set_property file_type {Memory Initialization Files} [get_files {font8x8.hex splash.hex}]
add_files -fileset constrs_1 -norecurse [file normalize [file join [pwd] nexys_a7_main.xdc]]

set_property top nexys_a7_main_top [current_fileset]
update_compile_order -fileset sources_1

puts "Project ready: $proj_dir/$proj_name.xpr  (top: nexys_a7_main_top)"
puts "Boot splash 25 s, then terminal. graph / Ctrl+F, SW15 = full-screen graph"
