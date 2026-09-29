#!/usr/bin/env python3
"""Exact cycle-by-cycle reference vectors for the registered MAC wrapper."""
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from model.posit import Quire


def generate():
    rows = []

    def add(a=0, b=0, valid=0, subtract=0, clear=0, reset=0):
        rows.append((reset, clear, valid, subtract, a, b))

    add(reset=1)
    # Back-to-back products, subtraction and exact cancellation.
    add(0x4000, 0x4000, valid=1)
    add(0x4800, 0x4000, valid=1)
    add(0x4000, 0x4000, valid=1, subtract=1)
    add()
    add()
    add(clear=1)
    for a, b in [(0x7fff, 0x7fff), (0x4000, 0x4000), (0x8001, 0x7fff)]:
        add(a, b, valid=1)
    add()
    add()
    # Clear/reset cancel a captured request and a pending result marker.
    for control in ('clear', 'reset'):
        add(0x4800, 0x4800, valid=1)
        add(0x8000, 0x4000, valid=1, **{control: 1})
        add(0x4000, 0x4000, valid=1)
        add()
        add()
        add(0x4800, 0x4000, valid=1)
        add()
        add(**{control: 1})
        add()
        add()
    # Inactive NaR, sticky NaR, repeated clear and reset priority.
    add(0x8000, 0x4000)
    add(0x4000, 0x4000, valid=1)
    add(0x8000, 0, valid=1)
    add(0x4800, 0x4000, valid=1)
    add()
    add()
    add(clear=1)
    add(clear=1, valid=1, a=0x8000)
    add(reset=1, clear=1, valid=1, a=0x8000)
    # Nonzero underflow distinguishes the two rounding modes.
    add(1, 1, valid=1)
    add()
    add()
    add(clear=1)
    add(0x7fff, 0x7fff, valid=1)
    add()
    add()

    rng = random.Random(0x504D4143)
    edges = [0, 1, 2, 0x3800, 0x4000, 0x4800, 0x7ffe, 0x7fff,
             0x8000, 0x8001, 0xc000, 0xffff]
    for i in range(800):
        a = rng.choice(edges) if i % 3 == 0 else rng.randrange(65536)
        b = rng.choice(edges) if i % 3 == 0 else rng.randrange(65536)
        add(a, b, valid=int(rng.random() < 0.8), subtract=rng.randrange(2),
            clear=int(i % 37 == 0), reset=int(i % 113 == 0))
    add()
    add()
    add()

    q = Quire()
    pending = None
    committed = False
    output = []
    for reset, clear, valid, subtract, a, b in rows:
        if reset or clear:
            q.clear()
            pending = None
            committed = False
            result_2022 = result_rne = out_nar = out_overflow = out_valid = 0
        else:
            result_2022, result_rne = q.to_posit('posit2022'), q.to_posit('rne')
            out_nar, out_overflow, out_valid = int(q.nar), int(q.overflow), int(committed)
            committed = pending is not None and bool(pending[0])
            if pending is not None:
                pvalid, psub, pa, pb = pending
                q.step(pa, pb, valid=bool(pvalid), subtract=bool(psub))
            pending = (valid, subtract, a, b)
        fields = (reset, clear, valid, subtract, a, b, q.raw,
                  result_2022, result_rne, out_nar, out_overflow, out_valid)
        output.append(' '.join(f'{x:x}' for x in fields))
    path = ROOT / 'vectors' / 'mac_registered_vectors.txt'
    path.parent.mkdir(exist_ok=True)
    path.write_text('\n'.join(output) + '\n')
    print(f'Saved {len(output)} cycles: {path}')
    return len(output)


if __name__ == '__main__':
    generate()
