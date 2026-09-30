# Functional XSim entry point; run from repository root after make vectors.
set root [pwd]
create_project -in_memory -part xc7a35tcpg236-1
set fp [open rtl/files.f r]
set sources [split [string trim [read $fp]] "\n"]
close $fp
foreach src $sources {add_files $src}
add_files -fileset sim_1 tb/tb_all.sv
add_files -fileset sim_1 tb/tb_segmented.sv
set_property top tb_all [get_filesets sim_1]
file mkdir build/xsim
set fp [open build/xsim/run.tcl w]
puts $fp "cd {$root}"
puts $fp {run all}
puts $fp {quit}
close $fp
set_property xsim.simulate.custom_tcl [file normalize build/xsim/run.tcl] [get_filesets sim_1]
launch_simulation
close_sim
set_property top tb_segmented [get_filesets sim_1]
launch_simulation
