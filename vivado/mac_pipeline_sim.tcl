# Run the v2 pipeline regression in XSim.
set pv_root [file dirname [file dirname [file normalize [info script]]]]
set pv_vectors [file join $pv_root vectors pipeline]
foreach pv_name {decode.txt encode.txt mac.txt terms.txt} {
    if {![file isfile [file join $pv_vectors $pv_name]]} {
        error "Missing pipeline vector: $pv_name. Extract the complete v2 update."
    }
}
set pv_dir [file join $pv_root build mac_pipeline_sim "[clock seconds]_[pid]"]
if {[llength [get_projects -quiet]]} {close_project}
create_project mac_pipeline_sim $pv_dir -part xc7k70tfbv676-1
set pv_fh [open [file join $pv_root rtl pipeline_files.f] r]
set pv_lines [split [read $pv_fh] "\n"]
close $pv_fh
foreach pv_line $pv_lines {
    set pv_line [string trim $pv_line]
    if {$pv_line eq "" || [string match {#*} $pv_line]} {continue}
    add_files -norecurse [list [file join $pv_root $pv_line]]
}
add_files -fileset sim_1 -norecurse [list [file join $pv_root tb pipeline tb_mac_pipeline.sv]]
set_property top tb_mac_pipeline [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
set pv_simdir [file join $pv_dir mac_pipeline_sim.sim sim_1 behav xsim]
file mkdir $pv_simdir
foreach pv_name {decode.txt encode.txt mac.txt terms.txt} {
    file copy -force [file join $pv_vectors $pv_name] [file join $pv_simdir $pv_name]
}
launch_simulation -simset sim_1 -mode behavioral
