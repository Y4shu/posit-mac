# Verification method and reproduction

Use `make check` from the repository root. Python uses exact integers/Fraction.
The checks were rerun on the recreated delivery; consult the fresh reports rather
than treating the earlier conversation's counts as evidence for untested files.

1. Known encodings anchor sign, truncated exponent and extreme regime behavior.
2. Compare all 65536 encodings between magnitude decoding and the direct signed
   standard formula; check ordering, class counts, bounds and sign symmetry.
3. Round-trip every encoding in both modes. For each adjacent positive boundary,
   test below, tie and above, including negative symmetry.
4. Exhaustive arithmetic identities cover one, zero, NaR and cancellation.
5. Seeded product checks verify exact quire grid alignment and absence of lost
   bits. Fraction sums independently check 300 random 32-term dot products.
6. RTL decoder fields match Python for every encoding.
7. The isolated segmented test enumerates all 4096^2 raw significand pairs and
   enable equations. This exhausts that multiplier domain, not 2^32 posit pairs.
8. 87136 posit pairs test both architectures, both rounding modes and the entire
   exact aligned product. They include directed edges, every first operand with
   selected second operands and 20000 seeded random pairs.
9. 206653 encoder vectors exercise both signs of both sets of thresholds and their
   neighboring quire-grid points, plus 5000 random 256-bit magnitudes and extremes.
10. 5008 sequential MAC cycles compare full 256-bit state, flags and rounded
    outputs across four configurations. Clear, reset, invalid hold, subtraction,
    NaR poison and huge+one-huge fused cancellation are included.
11. Accumulator unit inputs near the finite limit test both overflow signs,
    the reserved NaR code, sticky flags and clear priority without billions of cycles.
12. Registered-shell scoreboards test reset, valid latency, invalid cycles and drain.
13. Four synthetic distributions drive multiplier and MAC power testbenches for
    10000 cycles each, both architectures and modes: 32 checked runs in total.

The toolchain used here is Python 3.12, GCC with C++20, a local Verilator wheel
5.48.0 and pyslang 12.0.0. The wheel's simulation footer identifies itself as 5.49;
retain the observed version discrepancy. It requires the runner's GCC
precompiled-header setting. A normal system Verilator installation is preferred.

Verilator compilation treats width/latch/loop warnings as errors. Only intentional
unused signals, constants and empty output connections are suppressed. The
independent pyslang frontend retains signedness/unused-connection diagnostics;
zero errors do not make it an independent numerical oracle.

Verilator is primarily two-state. These tests do not establish four-state X
propagation or routed setup/hold behavior. XSim and Vivado scripts remain unrun.
No external binary posit arithmetic library was cross-tested. The two decoder
formulas, independent encoder algorithms and regressions reduce shared-error risk
but do not constitute a formal proof of all arithmetic/sequential histories.

When debugging, preserve the seed and exact vector. Compare decoded fields, exact
product units, then the first state/output mismatch. Add a minimal directed case
for a confirmed bug. Do not modify expected values just to match RTL.

The standalone segment test drives active alongside each input pair; it avoids a
simulator optimization interaction seen with an initial drive outside delayed loops.
Keeping that test separate also avoids repeatedly evaluating unrelated wide MACs.

Evidence files record real test output and source/vector hashes. Generated C++,
local tool installations and object files are excluded from the downloads.
