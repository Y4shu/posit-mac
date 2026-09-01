"""Exact posit<16,2> golden model. All arithmetic uses integers and Fraction.

rne: numerical round-to-nearest/even, including zero.
posit2022: appended-bit threshold with nonzero minpos clamp (standard 4.1).
"""
from dataclasses import dataclass
from fractions import Fraction
from bisect import bisect_left
from functools import lru_cache

N, ES, MASK, NAR = 16, 2, 0xFFFF, 0x8000
Q_FRAC, Q_BITS = 112, 256
Q_MAX = (1 << 255) - 1


def pow2(e):
    return Fraction(1 << e) if e >= 0 else Fraction(1, 1 << -e)


@dataclass(frozen=True)
class Decoded:
    bits: int
    sign: bool
    is_zero: bool
    is_nar: bool
    regime_k: int = 0
    exponent: int = 0
    fraction_width: int = 0
    fraction_bits: int = 0
    scale: int = 0
    significand: int = 0  # Unsigned Q1.11: hidden one at bit 11.

    @property
    def value(self):
        if self.is_nar:
            return None
        return (-1 if self.sign else 1) * self.significand * pow2(self.scale - 11)


def decode(bits):
    if not isinstance(bits, int) or not 0 <= bits <= MASK:
        raise ValueError('encoding must be an unsigned 16-bit integer')
    sign = bool(bits & NAR)
    if bits in (0, NAR):
        return Decoded(bits, sign, bits == 0, bits == NAR)
    mag = (-bits) & MASK if sign else bits
    i, run = 14, 0
    regime_bit = (mag >> i) & 1
    while i >= 0 and ((mag >> i) & 1) == regime_bit:
        run += 1
        i -= 1
    k = run - 1 if regime_bit else -run
    if i >= 0:
        i -= 1
    e = 0
    for _ in range(ES):
        e <<= 1
        if i >= 0:
            e |= (mag >> i) & 1
            i -= 1
    f = i + 1
    frac = mag & ((1 << f) - 1)
    m = ((1 << f) | frac) << (11 - f)
    return Decoded(bits, sign, False, False, k, e, f, frac, 4*k+e, m)


def direct_value(bits, n=16):
    """Independent direct signed-field formula: no magnitude conversion."""
    if not 0 <= bits < (1 << n):
        raise ValueError('out-of-range encoding')
    s = bits >> (n - 1)
    if bits & ((1 << (n-1))-1) == 0:
        return None if s else Fraction(0)
    tail = f'{bits:0{n}b}'[1:]
    r0 = tail[0]
    run = len(tail) - len(tail.lstrip(r0))
    k = run - 1 if r0 == '1' else -run
    rest = tail[run + (run < len(tail)):]
    e = int((rest[:2] + '00')[:2], 2)
    frac = rest[2:]
    f = Fraction(int(frac, 2), 1 << len(frac)) if frac else Fraction(0)
    return (1 - 3*s + f) * pow2((1 - 2*s) * (4*k + e + s))


@lru_cache(maxsize=1)
def positive_table():
    return tuple(direct_value(u) for u in range(0x8000))


def encode(value, mode='rne'):
    """Search adjacent exact values; deliberately differs from RTL packing."""
    if mode not in ('rne', 'posit2022'):
        raise ValueError('unknown rounding mode')
    if value is None:
        return NAR
    if isinstance(value, float):
        raise TypeError('use an int or Fraction, not a float')
    value = Fraction(value)
    negative, x = value < 0, abs(value)
    table = positive_table()
    hi = bisect_left(table, x)
    if hi >= len(table):
        mag = 0x7FFF
    elif table[hi] == x:
        mag = hi
    elif hi == 1 and mode == 'posit2022':
        mag = 1
    else:
        lo = hi - 1
        threshold = ((table[lo] + table[hi]) / 2 if mode == 'rne'
                     else direct_value((lo << 1) | 1, n=17))
        mag = lo if x < threshold or (x == threshold and not lo & 1) else hi
    return (-mag) & MASK if negative else mag


def multiply(a, b, mode='rne'):
    x, y = decode(a).value, decode(b).value
    return NAR if x is None or y is None else encode(x*y, mode)


def add(a, b, mode='rne'):
    x, y = decode(a).value, decode(b).value
    return NAR if x is None or y is None else encode(x+y, mode)


def product_units(a, b):
    """Exact product in 2^-112 quire units; None means NaR."""
    x, y = decode(a).value, decode(b).value
    if x is None or y is None:
        return None
    units = x*y*(1 << Q_FRAC)
    assert units.denominator == 1
    return units.numerator


@dataclass
class Quire:
    """Symmetric finite range. Overflow/NaR sticky until clear; never wrap."""
    units: int = 0
    nar: bool = False
    overflow: bool = False

    def clear(self):
        self.units, self.nar, self.overflow = 0, False, False

    def step(self, a=0, b=0, *, valid=True, clear=False, reset=False, subtract=False):
        if reset or clear:
            self.clear()
            return
        if not valid or self.nar:
            return
        p = product_units(a, b)
        if p is None:
            self.nar = True
            return
        new = self.units + (-p if subtract else p)
        if abs(new) > Q_MAX:
            self.nar = self.overflow = True
        else:
            self.units = new

    @property
    def raw(self):
        return 1 << 255 if self.nar else self.units & ((1 << 256)-1)

    def to_posit(self, mode='rne'):
        return encode(None if self.nar else self.units * pow2(-Q_FRAC), mode)


def dot(pairs, mode='rne'):
    q = Quire()
    for a, b in pairs:
        q.step(a, b)
    return q.to_posit(mode)
