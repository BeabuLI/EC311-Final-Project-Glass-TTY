# GUI: vivado -mode gui -source optional/verification/show_module.tcl -tclargs pcm_fifo
# Existing GUI: set waveform_module pcm_fifo; source optional/verification/show_module.tcl
source [file join [file dirname [info script]] module_waveforms.tcl]
if {![info exists waveform_module]} {
    set waveform_module [lindex $argv 0]
    if {$waveform_module eq ""} {set waveform_module pcm_fifo}
}
launch_module_waveform $waveform_module
# Simulation stays open for inspection. The implementation top is unchanged.
