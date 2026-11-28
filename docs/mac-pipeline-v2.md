# Pipelined Posit MAC, revision 2

Format: Posit<16,2>. Accumulator: 256-bit quire, LSB weight 2^-112.
Target part: `xc7k70tfbv676-1`. Initial clock constraint: **10.000 ns / 100 MHz**.
Achieved timing and resources require a new Vivado implementation run.

## Install

Extract `posit-mac-pipeline-v2.zip` elsewhere, then copy the contents of its
`posit-mac` folder into the existing project:

```text
C:/Users/Yashasvi/Desktop/VS Code/POSIT/posit-mac
```

All files in this update are additions. The original RTL, `rtl/files.f`, original
Vivado scripts and reference reports remain unchanged. The new flow reads
`rtl/pipeline_files.f` and selects `posit_mac_pipelined` as its top.
This update assumes the preceding registered-MAC update is already installed.

## 1. Run the XSim regression

Paste into Vivado's Tcl Console:

```tcl
source {C:/Users/Yashasvi/Desktop/VS Code/POSIT/posit-mac/vivado/mac_pipeline_sim.tcl}
```

The bundled vectors cover:

- All 65,536 posit input encodings, including sign and special-value fields.
- 206,653 quire-to-posit conversion cases in **both** rounding modes, including
  numerical and Posit 2022 midpoint boundaries, ties and adjacent quire units.
- 2,159 MAC cycles for each of four configurations: baseline/segmented multiplied
  by numerical RNE/Posit 2022. Checks include the entire exact quire state, result
  values, flags, sustained requests and bubbles.
- Reset and clear at all fourteen positions of the new response pipeline.
- 2,015 signed-term accumulator cases, including positive/negative overflow,
  the reserved NaR pattern, invalid cycles, sticky flags and reset/clear priority.
- Separate converter overflow-flag alignment and clear flushing checks.

Wait for the final marker:

```text
MAC PIPELINE V2 TESTS PASSED
```

The individual PASS messages can appear in different orders. A `$fatal`, timeout,
or missing final pass marker requires investigation. Keep the console output.
The simulation uses a fresh project under `build/mac_pipeline_sim/` and copies its
four vector files into the XSim working directory. Device support for Kintex-7
must be installed in Vivado.

After the pass marker:

```tcl
close_sim
```

## 2. Synthesize the baseline pipeline

```tcl
set pipe_part xc7k70tfbv676-1
set pipe_period 10.000
set pipe_mode 1
set pipe_seg 0
source {C:/Users/Yashasvi/Desktop/VS Code/POSIT/posit-mac/vivado/mac_pipeline_synth.tcl}
```

Wait for `MAC PIPELINE V2 SYNTH COMPLETE:`. All configuration variables for this
revision start with `pipe_`; the old `mac_` variables do not select this flow.

## 3. Synthesize the segmented pipeline

```tcl
set pipe_seg 1
source {C:/Users/Yashasvi/Desktop/VS Code/POSIT/posit-mac/vivado/mac_pipeline_synth.tcl}
```

Both runs use the same part, clock, interface and rounding configuration.
The baseline uses a direct 12x12 multiplication; segmentation uses the original
four 6x6 exact partial products. DSP mapping remains automatic in both cases.

## 4. Return the synthesis reports

Zip and return:

```text
posit-mac/reports/mac_pipeline_v2/
```

Each configuration has a `synth/` folder with:

| Report | Purpose |
| --- | --- |
| `settings.txt` | Actual part/clock, parameters, latency, global and internal slacks |
| `timing_summary.rpt` | Overall setup, hold and pulse-width timing |
| `check_timing.rpt` | Constraint coverage and timing consistency |
| `utilization.rpt` | Resources by hierarchy |
| `decode_*`, `multiply_*`, `align_*` | Registered product-generation stages |
| `signed_term_*`, `term_to_quire_*` | Signed-term generation and accumulation |
| `quire_feedback_*` | Actual quire feedback path |
| `quire_magnitude_*` | Sign/magnitude conversion after accumulation |
| `encoder_pipeline_*` | Register-to-register paths within the converter |
| `all_internal_*` | All internal register-to-register timing paths |

Each path family includes setup/hold reports and its selected object names.
If synthesis renames or absorbs all cells in a selection, an explicit unavailable
marker is generated. DSP cells are included in product-stage selections because
operand/product registers can be absorbed into a DSP primitive. The general
internal report covers paths regardless of individual stage naming.

The scripts retain external I/O timing checks. Internal slack is an additional
diagnostic, not a replacement for overall timing closure.

## Routing after synthesis review

The new scripts save checkpoints under `build/mac_pipeline_v2/`. Route a matching
checkpoint without repeating synthesis:

```tcl
set pipe_part xc7k70tfbv676-1
set pipe_period 10.000
set pipe_mode 1
set pipe_seg 0
source {C:/Users/Yashasvi/Desktop/VS Code/POSIT/posit-mac/vivado/mac_pipeline_route.tcl}
```

Then:

```tcl
set pipe_seg 1
source {C:/Users/Yashasvi/Desktop/VS Code/POSIT/posit-mac/vivado/mac_pipeline_route.tcl}
```

The resulting `route/` folders include route status and DRC reports. Return the
whole new report folder again. Completion messages record progress, and negative
slack remains a timing failure even when routing finishes.

If only report export fails after a checkpoint was written, use the same parameters
with `mac_pipeline_reports.tcl` to regenerate synthesis reports from that checkpoint.
Paths containing spaces are passed as Tcl file lists for RTL and XDC reads.
Report export uses the native `check_timing -file` option.

## Architecture and latency

| Edge relative to request N | Work registered at that edge |
| --- | --- |
| N | Raw operands, subtraction and request marker |
| N+1 | Fast decoded significands, scale and exception fields |
| N+2 | Exact 24-bit product and aligned metadata |
| N+3 | Product magnitude on the quire grid |
| N+4 | Signed 256-bit term |
| N+5 | Quire update, including NaR and overflow handling |
| N+6 | Magnitude/sign snapshot of that quire state |
| N+7 | Converter input and balanced leading-bit detection |
| N+8 | Normalized magnitude and scale |
| N+9 | Posit floor candidate and serialized rounding fields |
| N+10 | Lower/upper candidate decoding |
| N+11 | Candidate values on the minpos grid |
| N+12 | Midpoint threshold |
| N+13 | Rounded positive code selection |
| N+14 | Signed registered result, flags and `out_valid` |

There is no added register inside the quire feedback loop. It accepts the next
signed term every cycle when timing permits. The product and converter pipelines
also accept one request per cycle; no ready/backpressure interface is introduced.

`rst` and `clear` are synchronous active-high flush controls. At the asserted edge
they zero quire state and output state, discard all pending request/result markers,
and ignore the simultaneous input. A later dot product starts after deassertion.
Datapath registers that carry invalid values do not require reset; flushed valid
markers prevent those values from updating the quire or creating output responses.

Use `out_valid` for responses. Result and flags hold their previous values during
idle output cycles. Each valid response represents the state after its associated
request in sequence, even if later requests have already updated the live quire.
Sticky NaR/overflow still produces NaR snapshots until reset/clear.

## Changes inside the arithmetic path

`posit_decode_fast` uses a balanced regime detector, a 15-bit payload shift and
bounded-width scale/significand arithmetic. Its outputs are checked against the
existing exact decoder vectors for every input encoding.

`quire_accumulator_term` accepts the already signed, registered term. Its 257-bit
sum detects signed overflow and entry into the reserved negative extreme. This
implements the same symmetric finite quire range as the reference accumulator,
without separate wide comparisons against positive and negative range limits.

The converter replaces the original 320-bit stream construction with a 16-bit
regime/exponent/fraction window and sticky information. Its numerical mode still
selects between exact neighboring posit values, including zero as a candidate.

All positive posit<16,2> values are integer multiples of minpos=2^-56. If the two
candidate values on that minpos grid are A and B, their numerical midpoint on the
2^-112 quire grid is `(A+B)*2^55`. Therefore:

- Candidate values need 113 bits, and their sum needs 114 bits.
- Compare `magnitude[168:55]` with `A+B`.
- Nonzero lower 55 bits distinguish a value above an exact threshold from a tie.
- Nonzero bits above bit168 identify values beyond that comparison window.

This is an exact integer comparison; the lower quire bits remain represented by
sticky information for the midpoint comparison. The original even-code tie rule,
overflow saturation and signed result handling are preserved. Posit 2022 mode
uses its separate serialized rounding rule and nonzero underflow clamp.

## Measurement scope

The reference routed design used 8,856 LUTs/328 FFs/1 DSP for baseline and
9,126 LUTs/326 FFs/0 DSPs for segmented. Its worst setup slacks were -30.362 ns
and -29.502 ns respectively at 10 ns. Those are **revision 1 reference values**,
not results for this pipelined revision.

The v2 scripts keep the same standalone assumptions: input/output maximum delay
10% of period, minimum delay 0 ns, uncertainty 0.2 ns, and OOC clock source
`BUFGCTRL_X0Y0`. No false-path or multicycle exceptions hide pipeline paths.
The previously observed external input hold violations still require interface
and clock-model analysis. The real board interface is not characterized by these
synthetic I/O assumptions.

No achieved 100/150/200 MHz frequency or power reduction is claimed by the code
update. Functional simulation does not establish FPGA timing closure.

## Reproduce local checks

With Verilator installed:

```text
python scripts/test_mac_pipeline.py
```

The bundled v2 vectors are sufficient for XSim. The regeneration script copies the
existing exact decoder/encoder corpus into the v2 vector folder and builds the new
cycle-level MAC and signed-term accumulator vectors from the Python reference.

The new Tcl tests exercise both architectures, report-only recovery, routing,
file-list quoting, separate v2 output directories and internal timing reports with
strict Vivado command doubles. They do not run Vivado synthesis or routing:

```text
python -m unittest discover -s tests -p test_mac_pipeline_flow.py -v
```
