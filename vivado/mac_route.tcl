# Route the matching synthesis checkpoint; no resynthesis.
set mac_root [file dirname [file dirname [file normalize [info script]]]]
source [file join $mac_root vivado mac_characterize_common.tcl]
mac_configure
set checkpoint [file join $mac_build synth.dcp]
if {![file isfile $checkpoint]} {
    error "Missing checkpoint: $checkpoint. Run mac_characterize.tcl with the same settings first."
}
if {[llength [get_projects -quiet]]} {close_project}
open_checkpoint $checkpoint
if {[get_property PART [current_project]] ne $mac_part} {error "Checkpoint part mismatch"}
if {abs([get_property PERIOD [get_clocks clk]] - $mac_period) > 0.000001} {
    error "Checkpoint clock period mismatch"
}
opt_design
place_design
phys_opt_design
route_design
write_checkpoint -force [file join $mac_build route.dcp]
mac_emit_reports route
set dir [file join $mac_reports route]
report_route_status -file [file join $dir route_status.rpt]
report_drc -file [file join $dir drc.rpt]
puts "Route reports: $dir"
