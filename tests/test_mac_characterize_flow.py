"""Check Tcl control flow with Vivado command doubles, without running synthesis."""
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MOCK = r'''
set mock_events {}
set mock_project {}
set mock_period 0
set mock_clock_source {}
set mock_empty_cells 0
proc get_parts {args} {
    if {[lindex $args end] eq "xc7k70tfbv676-1"} {return xc7k70tfbv676-1}
    return {}
}
proc get_projects {args} {return $::mock_project}
proc close_project {} {set ::mock_project {}}
proc create_project {args} {
    set p [lsearch -exact $args -part]
    set ::mock_part [lindex $args [expr {$p+1}]]
    set ::mock_project mock_project
}
proc read_verilog {args} {
    set files [lindex $args end]
    if {[llength $files] != 1} {error "Expected one RTL filename in a Tcl list"}
    if {![file isfile [lindex $files 0]]} {error "Missing source"}
}
proc read_xdc {files} {
    if {[llength $files] != 1} {error "Expected one XDC filename in a Tcl list"}
    set path [lindex $files 0]
    set f [open $path r]; set xdc [read $f]; close $f
    if {![regexp {create_clock -name clk -period ([0-9.]+)} $xdc -> p]} {error "No clock"}
    if {![string match {*set_input_delay -clock clk -min 0.000*} $xdc]} {error "Missing input hold constraint"}
    if {![string match {*set_output_delay -clock clk -min 0.000*} $xdc]} {error "Missing output hold constraint"}
    set ::mock_period $p
    lappend ::mock_events read_xdc
}
proc synth_design {args} {
    if {$::mock_period == 0} {error "Synthesis started before constraints"}
    if {[lsearch -exact $args SEGMENTED=$::mac_seg] < 0} {error "Wrong segmented setting"}
    if {[lsearch -exact $args NUMERIC_RNE=$::mac_mode] < 0} {error "Wrong rounding setting"}
    lappend ::mock_events synth_design
}
proc get_clocks {args} {return clk}
proc get_sites {args} {return BUFGCTRL_X0Y0}
proc get_ports {args} {return [lindex $args end]}
proc set_property {name value object} {
    if {$name ne "HD.CLK_SRC" || $value ne "BUFGCTRL_X0Y0"} {error "Unexpected property"}
    set ::mock_clock_source $value
}
proc current_project {} {return mock_project}
proc get_property {name object} {
    switch -- $name {
        PART {return $::mock_part}
        PERIOD {return $::mock_period}
        SLACK {return [expr {$object eq "setup" ? -3.5 : -0.2}]}
        default {error "Unexpected property $name"}
    }
}
proc get_cells {args} {
    if {$::mock_empty_cells} {return {}}
    return mock_register
}
proc get_timing_paths {args} {
    if {[lsearch -exact $args max] >= 0} {return setup}
    return hold
}
proc mock_report {args} {
    set i [lsearch -exact $args -file]
    if {$i < 0} {error "Report needs a file"}
    set f [open [lindex $args [expr {$i+1}]] w]; puts $f "Mock report"; close $f
}
foreach name {report_utilization report_timing_summary report_clocks report_timing report_route_status report_drc check_timing} {
    proc $name {args} {mock_report {*}$args}
}
proc version {args} {return mock_vivado}
proc write_checkpoint {flag path} {
    if {$flag ne "-force"} {error "Bad checkpoint command"}
    set f [open $path w]
    puts $f [list $::mock_part $::mock_period $::mock_clock_source]
    close $f
}
proc open_checkpoint {path} {
    set f [open $path r]; set fields [read $f]; close $f
    lassign $fields ::mock_part ::mock_period ::mock_clock_source
    set ::mock_project mock_project
    if {$::mock_clock_source ne "BUFGCTRL_X0Y0"} {error "Clock source not checkpointed"}
}
foreach name {opt_design place_design phys_opt_design route_design} {
    proc $name {} {lappend ::mock_events [lindex [info level 0] 0]}
}
'''


@unittest.skipUnless(shutil.which('tclsh'), 'tclsh is required')
class MacFlowTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='posit flow with spaces ')
        self.root = Path(self.temp.name)
        for folder in ('rtl', 'vivado'):
            shutil.copytree(ROOT / folder, self.root / folder)

    def tearDown(self):
        self.temp.cleanup()

    def run_tcl(self, commands):
        text = MOCK + '\n'
        text += 'set flow_root {' + str(self.root) + '}\n'
        text += 'if {[catch {\n' + commands + '\n} message options]} {puts stderr $message; exit 1}\n'
        result = subprocess.run(['tclsh'], input=text, text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        return result.stdout

    def test_both_architectures_and_checkpoint_routing(self):
        self.run_tcl(r'''
foreach seg {0 1} {
    set mac_seg $seg
    set mac_mode 1
    set mac_period 10.000
    source [file join $flow_root vivado mac_characterize.tcl]
    source [file join $flow_root vivado mac_route.tcl]
    set f [open [file join $mac_reports route settings.txt] r]
    set settings [read $f]; close $f
    if {![string match {*Worst setup slack ns: -3.5*} $settings]} {error "Violation was lost"}
    if {![file isfile [file join $mac_reports route quire_feedback_hold.rpt]]} {error "No feedback report"}
}
''')
        self.assertEqual(len(list(self.root.glob('build/mac_characterize/*/route.dcp'))), 2)

    def test_missing_checkpoint_and_invalid_options(self):
        self.run_tcl(r'''
if {![catch {source [file join $flow_root vivado mac_route.tcl]} msg]} {error "Missing checkpoint accepted"}
if {![string match {Missing checkpoint:*} $msg]} {error $msg}
set mac_seg 2
if {![catch {source [file join $flow_root vivado mac_characterize.tcl]} msg]} {error "Invalid SEG accepted"}
set mac_seg 0
set mac_part invalid_part
if {![catch {source [file join $flow_root vivado mac_characterize.tcl]} msg]} {error "Invalid part accepted"}
''')

    def test_empty_path_selection_is_explicit(self):
        self.run_tcl(r'''
set mock_empty_cells 1
source [file join $flow_root vivado mac_characterize.tcl]
if {![file isfile [file join $mac_reports synth quire_feedback_unavailable.txt]]} {error "Missing unavailable marker"}
''')

    def test_unquoted_file_lists_are_rejected(self):
        self.run_tcl(r'''
set raw_path [file join $flow_root rtl posit_pkg.sv]
if {![catch {read_verilog -sv $raw_path} msg]} {error "Unsafe RTL path accepted"}
if {![string match {Expected one RTL filename*} $msg]} {error $msg}
set raw_xdc [file join $flow_root constraints with_spaces.xdc]
if {![catch {read_xdc $raw_xdc} msg]} {error "Unsafe XDC path accepted"}
if {![string match {Expected one XDC filename*} $msg]} {error $msg}
''')

    def test_recover_reports_without_resynthesizing(self):
        self.run_tcl(r'''
set mac_seg 0
set mac_mode 1
set mac_period 10.000
source [file join $flow_root vivado mac_characterize.tcl]
close_project
set mock_events {}
source [file join $flow_root vivado mac_report_synth.tcl]
if {[lsearch -exact $mock_events synth_design] >= 0} {error "Recovery reran synthesis"}
if {![file isfile [file join $mac_reports synth check_timing.rpt]]} {error "No check_timing report"}
if {![file isfile [file join $mac_reports synth quire_feedback_setup.rpt]]} {error "No feedback report"}
if {[llength [info commands redirect]] != 0} {error "Unexpected redirect shim"}
''')


if __name__ == '__main__':
    unittest.main(verbosity=2)
