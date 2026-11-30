# Posit16 multiplier and quire MAC

SystemVerilog arithmetic for **Posit<16,2>**, with an exact Python reference model,
a 256-bit quire accumulator, and conventional/segmented multiplication variants.

The project compares a reference implementation with an additive pipelined revision.
The current target is **Kintex-7 xc7k70tfbv676-1**. The initial design constraint is
100 MHz (10 ns); 150 MHz is an optimization goal, not an achieved result.

## Current status

| Revision | Functional checks | FPGA implementation status |
| --- | --- | --- |
| Reference registered MAC | Local RTL regression and Vivado 2024.1 XSim passed | Synthesized and fully routed on Kintex-7; fails timing at 100 MHz |
| Pipelined v2 | Local Verilator regression and independent elaboration passed | Awaiting independent review and the first Vivado XSim/synthesis/routing run |

No board execution or workload-based FPGA power reduction has been established.
The current pipeline code is included for review; its achieved clock frequency
and resource use remain unmeasured.

## Arithmetic contract

- Posit<16,2>: 16-bit encoding, es=2, useed=16.
- Up to 11 fraction bits; internal significand is 12-bit Q1.11.
- Exact 12x12 -> 24-bit multiplication before accumulation.
- Signed 256-bit quire with unit weight 2^-112.
- Zero: 0x0000. NaR: 0x8000. minpos: 2^-56. maxpos: 2^56.
- Exact accumulation within the quire's finite capacity. Overflow and NaR poison
  state until reset/clear; the reserved negative extreme is not a finite value.
- `NUMERIC_RNE=1`: numerical nearest/even including zero, the primary configuration.
- `NUMERIC_RNE=0`: separately tested Posit 2022 serialized rounding with nonzero
  underflow clamp. These rounding contracts differ at some field boundaries.

See [the mathematical specification](docs/specification.md) for precise behavior.
This implements an arithmetic subset rather than the standard's full mathematical
library.

## Implementations

| Module | Purpose |
| --- | --- |
| `posit_multiplier` | Combinational posit multiplication |
| `posit_mac` | Exact product accumulation and combinational quire readout |
| `posit_mac_registered` | Reference full-MAC characterization wrapper |
| `posit_mac_pipelined` | Additive product/converter pipeline, under review |

`SEGMENTED=0` selects direct 12x12 significand multiplication. `SEGMENTED=1` uses
four exact 6x6 partial products with operand isolation. Mapping remains automatic;
zero DSP usage is not a requirement or proof of lower power.

| Interface | Request at N: quire update | Registered result |
| --- | --- | --- |
| Reference registered MAC | N+1 | N+2 |
| Pipelined v2 | N+5 | N+14 |

Both interfaces support consecutive requests at the RTL level. Sustained hardware
throughput requires timing closure. Use `out_valid` to identify responses. V2 reset
and clear synchronously flush pending requests/responses and zero state. V2 output
values and flags hold during invalid output cycles.

## Measured reference results

Vivado 2024.1, xc7k70tfbv676-1, 10 ns constraint, numerical RNE:

| Routed metric | Baseline | Segmented |
| --- | ---: | ---: |
| LUTs | 8,856 | 9,126 |
| Flip-flops | 328 | 326 |
| DSPs | 1 | 0 |
| Worst setup slack, ns | -30.362 | -29.502 |
| Worst hold slack, ns | -1.350 | -1.408 |
| Routing errors | 0 | 0 |

Both are fully routed but fail timing. The converter is the longest main path,
with approximately 39-40 ns routed data delay. Quire feedback is near the 10 ns
constraint but narrowly fails routed setup. Worst hold paths are external inputs
under the standalone interface assumptions.

Original synthesis/routing reports are retained under
[reports/reference-v1](reports/reference-v1/README.md). Historical local verification
records elsewhere in `reports/` retain their original scope; they are not v2 timing
measurements.

## Tests and first runs

Python reference tests need only Python's standard library:

```sh
python -m unittest discover -s tests -v
```

Generated reference vectors are included so XSim does not require regeneration
for the initial run. The full generation sequence is:

```sh
python scripts/generate_vectors.py
python scripts/generate_mac_registered_vectors.py
python scripts/generate_pipeline_vectors.py
```

For v2 functional checks with an installed Verilator:

```sh
python scripts/test_mac_pipeline.py
```

The supplied v2 records cover all 65,536 decoder inputs, 206,653 encoder cases in
both rounding modes, 2,159 cycles in four MAC configurations, 2,015 signed-term
accumulator cases, and reset/clear/flag alignment checks. Local validation used
Verilator 5.54.0 and pyslang 12.2.0. Original optional development-tool pins predate
those v2 runs; do not interpret them as additional tested versions.

For the pending Vivado run, first complete the independent review, then follow
[the v2 runbook](docs/mac-pipeline-v2.md). From Vivado's Tcl Console, change to the
actual repository root before using relative commands:

```tcl
cd {C:/path/to/posit-mac}
source vivado/mac_pipeline_sim.tcl
```

Expected marker: `MAC PIPELINE V2 TESTS PASSED`.

After simulation passes:

```tcl
close_sim
set pipe_part xc7k70tfbv676-1
set pipe_period 10.000
set pipe_mode 1
set pipe_seg 0
source vivado/mac_pipeline_synth.tcl
```

Then set `pipe_seg` to 1 and rerun that synthesis script. New results go under
`reports/mac_pipeline_v2/`; reference implementation results stay separate.
See the runbook for routing and checkpoint-only report recovery.

## Repository layout

| Folder | Contents |
| --- | --- |
| `rtl/` | Reference and v2 arithmetic modules and ordered file lists |
| `model/` | Exact Python numerical reference |
| `tb/` | Self-checking RTL testbenches and workload drivers |
| `tests/` | Python numerical and Tcl-flow checks |
| `scripts/` | Vector generation, simulation and analysis runners |
| `vivado/` | Reference and v2 XSim, synthesis, report and routing flows |
| `vectors/` | Reproducible reference inputs and expected outputs |
| `reports/` | Scoped validation evidence and measured reference reports |
| `docs/` | Specification, architecture, verification and runbooks |

Build products, simulator caches, journals, waveform databases and checkpoints
are excluded from version control. Text reports and reference vectors are kept.
No bitstream or board-specific pinout is supplied.
