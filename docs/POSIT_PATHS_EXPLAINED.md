# Understanding the Posit MAC, one path at a time

This guide starts from the basics. It describes the current project and why the
new revision needs review and measurement. A more advanced pipeline is not evidence
that a particular clock frequency has been achieved.

## 1. What are we trying to compute?

A multiplier computes a product: A times B. A multiply-accumulate unit, or MAC,
adds that product to a running total:

`new_total = old_total + A*B`.

For a dot product, repeat this for pairs of inputs. With pairs (1,2) and (3,4):

- First product is 2, so the running total becomes 2.
- Second product is 12, so the running total becomes 14.

A single arithmetic lane can do this sequentially. More lanes can process more
independent streams in parallel, but they are a later architectural choice.

Our running total lives in a **quire**. A quire is a wide signed fixed-point
accumulator designed to preserve exact products of the chosen posit format.
It has finite capacity; exact does not mean it can never overflow.

## 2. A number and its stored bits are different things

The mathematical value 1 is stored as posit bits `0x4000` in our format. Those bits
are not the ordinary binary integer 1. They encode a sign, a variable-length
regime, up to two exponent bits, and remaining fraction bits.

Our format is Posit<16,2>: 16 total bits and exponent-size parameter 2. Decoding
translates those bits into pieces useful for arithmetic: sign, a scale, a
12-bit significand, and special-value flags.

An internal significand includes a leading 1 that does not need to be stored in
the external fraction field. That is why at most 11 stored fraction bits become
a 12-bit multiplication operand.

NaR means "Not a Real" and has encoding `0x8000`. Zero has encoding `0x0000`.
These have special handling; treating their fields like ordinary finite numbers
would give incorrect arithmetic.

## 3. What is a hardware path?

A **register** stores bits at a clock edge. Combinational logic between registers
computes the next set of bits. The data must settle soon enough before the next
capturing edge, and remain stable briefly afterward.

A timing path identifies a startpoint, an endpoint and the logic/wires between
them. It is a physical delay measurement, not a function call in a program.

At 100 MHz, rising edges are 10 ns apart. A computation that takes around 40 ns
cannot be placed between two registers expected to communicate on consecutive
10 ns edges. The old routed converter path was approximately that long.

There are two separate timing requirements:

- **Setup:** new data arrives early enough before capture.
- **Hold:** old data remains stable long enough just after capture.

Positive slack is remaining margin; negative slack is a violation. Clock skew,
uncertainty and register requirements mean a raw data delay just below 10 ns can
still fail a 10 ns setup constraint. That happened to the reference feedback path.

Successful routing means the tool connected the nets. It does not mean either
timing requirement was satisfied.

## 4. The product-generation path

This path turns an incoming pair of posit encodings into a signed integer term
that can be added to the quire.

### Decode

Find each operand's sign, scale and significand. Negative posit decoding needs
magnitude conversion, not merely removing the sign bit.

The reference decoder uses loops and integer arithmetic. V2 uses a balanced
search tree for regime detection and smaller, explicitly sized operations. The
new decoder has been checked against all 65,536 possible input encodings locally.

### Multiply

Multiply two 12-bit significands to obtain an exact 24-bit product. One version
uses a conventional multiplication. The segmented version splits each operand
into high and low 6-bit pieces, calculates four smaller products, then recombines
them with the correct shifts and additions.

Segmentation does not change the external posit format or intentionally discard
precision. It changes how the same product is built in hardware. Whether that
helps area, speed or power has to be measured on the target device and workload.

### Scale and align

Two products with different scales belong in different positions of the running
total. Alignment moves the exact product to the correct position on the quire
grid. It is similar to lining up decimal points before adding on paper.

Our quire's lowest bit has weight 2^-112. The integer stored in the quire must be
multiplied by 2^-112 to obtain its mathematical value. For example, mathematical
1 is represented by the raw quire integer 2^112, not raw integer 1.

### Apply the sign

The aligned magnitude becomes a signed term. Subtraction reverses the product
sign. V2 registers this signed term before feeding the accumulator, so sign
formation and accumulation no longer share one large input-to-quire path.

## 5. The quire feedback path

This path starts at the quire register and ends at the same state register on
the next edge. It computes:

`quire_next = quire_current + signed_term`.

It also handles NaR, overflow and control priorities. The most-negative raw bit
pattern is reserved for NaR, so entering that pattern is not an ordinary finite
answer.

This path is different from the product pipeline. Consecutive additions depend
on the previously updated total. Adding a register in the middle of that feedback
adder changes when the updated total becomes available. A later product could
otherwise use an old total, producing the wrong dot product.

V2 leaves a one-cycle feedback update. It prepares the signed term beforehand and
uses an equivalent overflow test on a 257-bit sum. More elaborate feedback designs
would require a separate dependency/representation analysis.

The reference routed feedback was close to the 100 MHz constraint, while the
other two main paths were much longer. That measurement guided the first changes.

## 6. The converter path: why it gets attention first

The quire can retain far more information than a 16-bit output posit. Eventually
we need to turn its exact accumulated value back into one 16-bit posit.

The converter must:

1. Determine sign and positive magnitude.
2. Find the highest nonzero bit to determine the value's scale.
3. Normalize the useful bits and construct a posit regime/exponent/fraction.
4. Decide which representable output value to choose when the exact answer falls
   between two possible posits.
5. Restore sign and handle zero, NaR and range limits.

These are real logic operations, including bit searches, shifts, additions and
comparisons. The reference did them in one combinational journey from quire to
output register. Its routed data delay was about 39-40 ns, the longest main path.

The output register was already present. Adding another register after the whole
computation would not split that computation. Registers need to go **between**
its expensive steps so each stage has a smaller job.

### Rounding means choosing a nearby representable number

Imagine a much simpler format that can represent 1.0 and 1.5, but not 1.3.
Numerical nearest rounding chooses 1.5 for 1.3, because it is closer. The midpoint
is 1.25; exactly at that midpoint a tie rule decides the result.

Our posit values have variable spacing, rather than a fixed spacing of 0.5. The
converter therefore needs the correct neighboring values and the correct midpoint.
The project uses ties to an even output encoding in numerical RNE mode.

The optional Posit 2022 rounding mode uses a distinct threshold rule at certain
field boundaries. We test it separately. Switching to that mode just because it
has a simpler circuit would change the agreed numerical behavior.

### What the smaller comparison preserves

V2 uses a mathematical property of this particular posit format: all its finite
values lie on a grid with step 2^-56. Neighboring output candidates and their
midpoints can therefore be represented more compactly than an arbitrary 256-bit
quire value.

The converter keeps the information needed to distinguish below-midpoint,
exact-midpoint and above-midpoint cases. It does not make the quire itself less
precise. Boundary and tie tests are important because a smaller circuit is only
an improvement if it produces the same required answers.

## 7. What pipelining changes

Pipelining divides one long computation into smaller registered steps. Think of
an assembly line: several items can be in different stations simultaneously.

Two quantities must be kept separate:

- **Latency:** how many cycles until one request produces its output.
- **Initiation interval (II):** how many cycles between consecutive new requests.

V2 has a planned and locally verified response latency of 14 cycles and II=1 at
the RTL interface. That means a request at edge N produces a valid result at edge
N+14, while later requests may have entered at N+1, N+2, and so on.

This is not a measured 100 MHz throughput claim. The implementation must still meet
the chosen clock period. The clock period multiplied by latency gives elapsed
response time once that physical clock is established.

The output belongs to its associated request's running-total snapshot. Under
continuous inputs, the live quire may already contain later products by the time
that older snapshot emerges from the converter.

## 8. Why flags and valid markers matter

The data alone is not enough. Each item needs its sign, exception information and
a marker saying whether it represents a real request.

If product data takes several stages but subtraction information takes fewer,
the circuit might subtract the wrong product. If the output-valid marker arrives
too early, a controller could accept an old or unfinished result.

V2 moves the relevant metadata with its data and checks them together against a
cycle-by-cycle reference. The `out_valid` output identifies response cycles. A valid
NaR response is still a response; valid does not mean the number is finite.

`clear` starts a new accumulated stream. It must also discard older requests still
inside the pipeline and older result markers on their way out. Otherwise a previous
dot product could contaminate the new one or return a stale result afterward.

That is why tests place reset/clear at every pipeline position, including just
before a response would have appeared.

## 9. What each verification step can tell us

| Step | What it checks | What it does not establish |
| --- | --- | --- |
| Python reference | Exact numerical specification | FPGA timing or RTL implementation correctness by itself |
| RTL simulation | Logic values and clock-by-clock behavior | Actual routed hardware delays |
| XSim run | Behavior in the local Vivado simulator, including four-state semantics | Routed timing closure |
| Synthesis | Mapping RTL into FPGA primitives and estimated timing/resources | Final placement/wiring delays |
| Placement/routing | A physical implementation for the selected FPGA | Correctness of guessed board timing assumptions |
| Timing analysis | Setup/hold margins under the supplied constraints | A real interface that was constrained incorrectly |
| Board/application test | Actual integration and computation in the chosen setup | Broad performance/power claims without appropriate measurements |

The existing v1 reference was simulated and routed on the target part, but failed
timing at 100 MHz. V2 has passed local functional checks and awaits the independent
review and the first local Vivado run.

## 10. How we will work through the next changes

For each proposed path change, the main discussion will cover:

1. What number/data enters and leaves that path.
2. Why the current circuit takes time or resources.
3. What the proposed code changes physically alter.
4. What stays numerically exact and what interface timing changes.
5. Which tests could catch the likely mistakes.
6. What the actual Vivado reports show afterward.

The independent review should first decide whether v2 is ready to run or needs a
specific correction. Then we will run the selected revision, compare measured
results with the preserved reference, and choose the next change from evidence.
