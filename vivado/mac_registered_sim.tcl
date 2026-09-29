# Run the self-checking wrapper regression in XSim.
set mt_root [file dirname [file dirname [file normalize [info script]]]]
set mt_vectors [file join $mt_root vectors mac_registered_vectors.txt]
if {![file isfile $mt_vectors]} {
    error "Missing vectors. Run python scripts/generate_mac_registered_vectors.py first."
}
set mt_dir [file join $mt_root build mac_registered_sim "[clock seconds]_[clock clicks]"]
if {[llength [get_projects -quiet]]} {close_project}
create_project mac_registered_sim $mt_dir -part xc7k70tfbv676-1
set mt_fh [open [file join $mt_root rtl files.f] r]
set mt_lines [split [read $mt_fh] "\n"]
close $mt_fh
foreach mt_line $mt_lines {
    set mt_line [string trim $mt_line]
    if {$mt_line eq "" || [string match {#*} $mt_line]} {continue}
    add_files -norecurse [list [file join $mt_root $mt_line]]
}
add_files -fileset sim_1 -norecurse [list [file join $mt_root tb tb_mac_registered.sv]]
set_property top tb_mac_registered [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
set mt_simdir [file join $mt_dir mac_registered_sim.sim sim_1 behav xsim]
file mkdir $mt_simdir
file copy -force $mt_vectors [file join $mt_simdir mac_registered_vectors.txt]
launch_simulation -simset sim_1 -mode behavioral
