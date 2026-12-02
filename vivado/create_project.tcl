# Create the Nexys A7 tty_test Vivado project.
#   cd <repo>/tty_test/vivado
#   source create_project.tcl
#
# Default part = A7-100T. For A7-50T, set part_name below to xc7a50tcsg324-1.

set proj_name "tty_test_nexys_a7"
set part_name "xc7a100tcsg324-1"
set proj_dir  [file normalize [file join [pwd] $proj_name]]
set rtl_dir   [file normalize [file join [pwd] ".." "rtl"]]
set xdc_file  [file normalize [file join [pwd] "nexys_a7_tty.xdc"]]

create_project $proj_name $proj_dir -part $part_name -force
catch {set_property board_part digilentinc.com:nexys-a7-100t:part0:1.1 [current_project]}

add_files -norecurse [list \
  [file join $rtl_dir nexys_a7_top.v] \
  [file join $rtl_dir tty_top.v] \
  [file join $rtl_dir uart_rx.v] \
  [file join $rtl_dir ntsc_timing.v] \
  [file join $rtl_dir terminal.v] \
  [file join $rtl_dir font_rom.v] \
  [file join $rtl_dir text_pixel.v] \
  [file join $rtl_dir composite_dac.v] \
  [file join $rtl_dir font8x8.hex] \
]

set_property file_type {Memory Initialization Files} [get_files font8x8.hex]
add_files -fileset constrs_1 -norecurse $xdc_file

set_property top nexys_a7_top [current_fileset]
update_compile_order -fileset sources_1

puts "Project ready: $proj_dir (part $part_name)"
puts "Top: nexys_a7_top"
puts "Next: Synthesis → Implementation → Bitstream → Hardware Manager"
