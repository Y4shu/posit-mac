# Reopen the saved checkpoint and regenerate synthesis reports.
set mac_root [file dirname [file dirname [file normalize [info script]]]]
source [file join $mac_root vivado mac_characterize_common.tcl]
mac_configure
set checkpoint [file join $mac_build synth.dcp]
if {![file isfile $checkpoint]} {
    error "Missing checkpoint: $checkpoint. Check mac_seg, mac_mode, mac_part and mac_period."
}
if {[llength [get_projects -quiet]]} {close_project}
open_checkpoint $checkpoint
if {[get_property PART [current_project]] ne $mac_part} {error "Checkpoint part mismatch"}
if {[llength [get_clocks -quiet clk]] != 1} {error "Checkpoint clock clk is missing"}
if {abs([get_property PERIOD [get_clocks clk]] - $mac_period) > 0.000001} {
    error "Checkpoint clock period mismatch"
}
mac_emit_reports synth
