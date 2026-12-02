# Build the VGA test-pattern project (Tiny Tapeout tt_um_vga_example on Nexys A7).
#   Vivado Tcl console:
#     cd C:/path/to/tty_test/vga_pattern
#     source create_project_vgatest.tcl
#   Then: Generate Bitstream -> Hardware Manager -> Program Device.
# For A7-50T, set part_name to xc7a50tcsg324-1.

set proj_name "vga_test_nexys_a7"
set part_name "xc7a100tcsg324-1"
set here      [file normalize [pwd]]
set proj_dir  [file join $here $proj_name]

create_project $proj_name $proj_dir -part $part_name -force
add_files -norecurse [list \
  [file join $here nexys_a7_vgatest_top.v] \
  [file join $here project.v] \
  [file join $here hvsync_generator.v] \
]
add_files -fileset constrs_1 -norecurse [file join $here nexys_a7_vgatest.xdc]
set_property top nexys_a7_vgatest_top [current_fileset]
update_compile_order -fileset sources_1

# Uncomment to build + write the bitstream in one go:
# launch_runs impl_1 -to_step write_bitstream -jobs 4
# wait_on_run impl_1
# puts "Bitstream: $proj_dir/$proj_name.runs/impl_1/nexys_a7_vgatest_top.bit"

puts "Project ready: $proj_dir/$proj_name.xpr  (top: nexys_a7_vgatest_top)"
