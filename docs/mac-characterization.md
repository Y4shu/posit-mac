# Full-MAC characterization on Kintex-7

Target: `xc7k70tfbv676-1`. Initial constraint: **10.000 ns / 100 MHz**.
This is a requested operating point, not a measured result.

## Install the update

1. Extract `posit-mac-kintex-update.zip` into a temporary folder.
2. Copy the contents of its `posit-mac` folder into the existing project folder:
   `C:/Users/Yashasvi/Desktop/VS Code/POSIT/posit-mac`.
3. Merge the `rtl`, `tb`, `scripts`, `tests`, `vectors`, `vivado`, and `docs`
   folders. The only existing source file replaced is `rtl/files.f`; it adds
   `rtl/posit_mac_registered.sv` to the existing ordered list. If the local
   file list has additional entries, keep them and append that new line instead.

The arithmetic modules, original Vivado scripts and existing reports are unchanged.
The supplied vectors were generated with the existing exact Python model.

## Run the wrapper regression first

Paste this into Vivado's **Tcl Console**:

```tcl
source {C:/Users/Yashasvi/Desktop/VS Code/POSIT/posit-mac/vivado/mac_registered_sim.tcl}
```

Expected final messages:

```text
PASS registered MAC: 851 cycles, baseline/segmented, both rounding modes
PASS accumulator: positive/negative overflow and sticky flags
MAC REGISTERED TESTS PASSED
```

The script creates a fresh simulation project under `build/mac_registered_sim/`.
It copies the reference vectors into the simulation working folder and runs XSim
until the testbench finishes. A timeout, `$fatal`, or missing pass marker is a
failure. Stop and keep the console output if this happens.

After the pass marker, close the simulation:

```tcl
close_sim
```

Kintex-7 device support must be installed in Vivado. If project creation reports
that the part is unavailable, check the installed device families.

## Synthesize the complete baseline MAC

```tcl
set mac_part xc7k70tfbv676-1
set mac_period 10.000
set mac_mode 1
set mac_seg 0
source {C:/Users/Yashasvi/Desktop/VS Code/POSIT/posit-mac/vivado/mac_characterize.tcl}
```

Wait for `MAC SYNTH COMPLETE:` followed by the report folder.

## Synthesize the complete segmented MAC

```tcl
set mac_seg 1
source {C:/Users/Yashasvi/Desktop/VS Code/POSIT/posit-mac/vivado/mac_characterize.tcl}
```

The other settings remain unchanged. Wait for `MAC SYNTH COMPLETE:` again.

Each run opens an in-memory project, explicitly selects the requested part,
reads the timing XDC **before synthesis**, and writes a reusable checkpoint.
Rerunning a configuration replaces only its generated checkpoint/reports.
There is no on-disk `.xpr` creation step in this synthesis flow.

Completion means synthesis finished. Negative setup or hold slack is recorded
and must be reviewed; a completion message does not mean timing passed.

### Paths containing spaces

The source and constraint readers receive explicit Tcl lists, preserving paths
such as `VS Code`. If an earlier copy stops with `File '.../VS' does not exist`,
replace `vivado/mac_characterize.tcl` with the corrected copy and rerun synthesis.
The simulation does not need to be repeated if its pass marker was printed.

For `source`, use braces around the path without adding embedded quote characters:

```tcl
source {C:/Users/Yashasvi/Desktop/VS Code/POSIT/posit-mac/vivado/mac_characterize.tcl}
```

### Recover reports after synthesis

If synthesis saved `synth.dcp` and an older script then stopped with
`invalid command name "redirect"`, replace `vivado/mac_characterize_common.tcl`
with the corrected copy. It writes the check directly with `check_timing -file`.
The supplied `mac_report_synth.tcl` restores the matching checkpoint and regenerates
reports without synthesis or routing:

```tcl
set mac_part xc7k70tfbv676-1
set mac_period 10.000
set mac_mode 1
set mac_seg 0
source {C:/Users/Yashasvi/Desktop/VS Code/POSIT/posit-mac/vivado/mac_report_synth.tcl}
```

Use `mac_seg=1` to recover reports for an existing segmented checkpoint.
The original synthesis and route scripts also use the corrected shared helper.

## Return the synthesis reports

Zip the whole folder:

```text
posit-mac/reports/mac_characterize/
```

It contains distinct configuration folders:

```text
xc7k70tfbv676-1_baseline_rne1_10p000000ns/synth/
xc7k70tfbv676-1_segmented_rne1_10p000000ns/synth/
```

Keep all files. The main files are:

| File | Purpose |
| --- | --- |
| `settings.txt` | Actual part, clock, mode, mapping and worst slacks |
| `utilization.rpt` | Resource use by hierarchy |
| `timing_summary.rpt` | Overall setup, hold and unconstrained-path checks |
| `check_timing.rpt` | Missing or incomplete constraints |
| `input_to_quire_setup.rpt` / `_hold.rpt` | Registered operands/controls to quire |
| `quire_feedback_setup.rpt` / `_hold.rpt` | Quire feedback paths |
| `quire_to_result_setup.rpt` / `_hold.rpt` | Quire conversion to registered result |
| `*_objects.txt` | Actual cells selected for each path report |

If optimization removes/renames every register in a selection, the script writes
an explicit `*_unavailable.txt` marker. The overall timing summary is still
generated. Inspect the cell selection before interpreting that path category.

The three categories focus on the main arithmetic paths. The overall timing
summary also covers reset, clear, flags, request markers and external I/O paths.

## Routing after reviewing synthesis

Use the matching saved checkpoint. These commands do not rerun synthesis:

```tcl
set mac_part xc7k70tfbv676-1
set mac_period 10.000
set mac_mode 1
set mac_seg 0
source {C:/Users/Yashasvi/Desktop/VS Code/POSIT/posit-mac/vivado/mac_route.tcl}
```

Then:

```tcl
set mac_seg 1
source {C:/Users/Yashasvi/Desktop/VS Code/POSIT/posit-mac/vivado/mac_route.tcl}
```

The route script runs optimization, placement, physical optimization and routing.
It saves `route.dcp` and a `route/` report folder for each configuration, including
`route_status.rpt` and `drc.rpt`. Return the whole `reports/mac_characterize/`
folder again after routing. Timing failures require analysis even when routing
finishes. Synthesis reports remain in their separate `synth/` folders.

## Wrapper interface and cycle timing

`posit_mac_registered` instantiates the existing `posit_mac` unchanged.

| Edge | Normal operation |
| --- | --- |
| N | Capture A, B, subtraction and `valid` |
| N+1 | Apply the captured request to the quire |
| N+2 | Register the resulting posit value and flags; assert `out_valid` |

Every cycle can carry a request at the RTL interface. Sustaining that rate on
hardware depends on timing closure. There is no ready/backpressure signal.

`out_valid` marks the registered state snapshot corresponding to a request;
it does not guarantee a finite result. A sticky NaR/overflow state still produces
NaR responses until clear/reset.

`rst` and `clear` are synchronous, active high, and intentionally act directly on
the core and wrapper. They zero the quire, result and flags, discard the captured
request, and suppress pending result-valid markers at that edge. Inputs presented
while either control is asserted are discarded. Start a new dot product after
deasserting those controls.

`result`, `nar` and `overflow` are aligned registered outputs. `result` can also
refresh during idle cycles; use `out_valid` to identify request responses.
The raw quire remains inside the core and is checked hierarchically in simulation.

The wrapper adds timing boundaries. It does not pipeline the internal product
generation, quire adder, or converter. Those changes follow the measured paths.

## Constraints and comparison scope

- Both variants use Posit<16,2>, a 256-bit quire, and automatic DSP inference.
- `mac_mode=1` selects numerical RNE; `mac_mode=0` selects the separately tested
  Posit 2022 rounding configuration. Keep their reports separate.
- Generated OOC constraints use input/output maximum delays of 10% of the clock
  period, minimum delays of 0 ns, and clock uncertainty of 0.2 ns.
- `HD.CLK_SRC=BUFGCTRL_X0Y0` supplies the same assumed external clock-buffer
  location for both OOC implementations. The script checks that the site exists.
- These are standalone characterization assumptions, not board interface timing.
  There are no false-path or multicycle exceptions hiding the arithmetic paths.
- Board integration still needs the real clock, pinout, interface delays and
  a final implementation check. No bitstream is generated by these scripts.
- Power comparison needs matched workloads and switching activity in a later step.

## Local checks

The wrapper regression checks 851 cycles for each of four configurations against
the exact Python model, including full quire state, two rounding modes, back-to-back
requests, idle cycles, signed cancellation, underflow/overflow of the posit output,
NaR, subtraction, and reset/clear flushing. Accumulator overflow boundaries and
sticky overflow are tested separately through the accumulator's magnitude input;
this does not simulate billions of maximum posit products through the wrapper.

With Verilator installed:

```text
python scripts/test_mac_registered.py
```

Regenerate vectors after changing the software model:

```text
python scripts/generate_mac_registered_vectors.py
```

The new Tcl unit tests use Vivado command doubles to check constraint ordering,
checkpoint routing, Tcl file-list handling of paths containing spaces, invalid options and missing cell
selections. They do not validate synthesis, physical implementation or tool licensing.

```text
python -m unittest discover -s tests -v
```
