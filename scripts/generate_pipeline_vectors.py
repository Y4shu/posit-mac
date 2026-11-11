#!/usr/bin/env python3
"""Reference vectors for the additive pipelined revision."""
import collections
import json
import random
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from model.posit import Quire, Q_MAX


def generate():
    out = ROOT / 'vectors' / 'pipeline'
    out.mkdir(parents=True, exist_ok=True)
    for name in ('decode.txt', 'encode.txt'):
        source = ROOT / 'vectors' / name
        if not source.is_file():
            raise SystemExit('Generate the original model vectors first: python scripts/generate_vectors.py')
        shutil.copyfile(source, out / name)
    commands = []
    for line in (ROOT / 'vectors' / 'mac_registered_vectors.txt').read_text().splitlines():
        commands.append(tuple(int(x, 16) for x in line.split()[:6]))
    # Exercise clear/reset at every position across the full response latency.
    for reset in (False, True):
        for delay in range(1, 15):
            commands.append((1, 0, 0, 0, 0, 0))
            commands.append((0, 0, 1, 0, 0x4800, 0x4800))
            commands.extend([(0, 0, 0, 0, 0, 0)] * (delay - 1))
            commands.append((int(reset), int(not reset), 1, 0, 0x8000, 0x4000))
            commands.append((0, 0, 1, 0, 0x4000, 0x4000))
            commands.extend([(0, 0, 0, 0, 0, 0)] * 17)
    rng = random.Random(0x50495045)
    commands.append((1, 0, 0, 0, 0, 0))
    for _ in range(512):
        commands.append((0, 0, 1, rng.randrange(2),
                         rng.randrange(0x3000, 0x5000), rng.randrange(0x3000, 0x5000)))
    commands.extend([(0, 0, 0, 0, 0, 0)] * 25)
    q = Quire()
    requests = collections.deque([None] * 5)
    responses = {}
    held_2022 = held_rne = held_nar = held_overflow = 0
    lines = []
    for cycle, (reset, clear, valid, subtract, a, b) in enumerate(commands):
        out_valid = 0
        if reset or clear:
            q.clear()
            requests = collections.deque([None] * 5)
            responses.clear()
            held_2022 = held_rne = held_nar = held_overflow = 0
        else:
            request = requests.popleft()
            requests.append((valid, subtract, a, b))
            if request is not None:
                pv, ps, pa, pb = request
                q.step(pa, pb, valid=bool(pv), subtract=bool(ps))
                if pv:
                    responses[cycle + 9] = (q.to_posit('posit2022'), q.to_posit('rne'),
                                            int(q.nar), int(q.overflow))
            if cycle in responses:
                held_2022, held_rne, held_nar, held_overflow = responses.pop(cycle)
                out_valid = 1
        fields = (reset, clear, valid, subtract, a, b, q.raw,
                  held_2022, held_rne, held_nar, held_overflow, out_valid)
        lines.append(' '.join(f'{x:x}' for x in fields))
    (out / 'mac.txt').write_text('\n'.join(lines) + '\n')

    # Signed-term accumulator boundaries, independent of the product pipeline.
    terms = [(1, 0, 0, 0, 0)]
    for sign in (1, -1):
        terms.extend([(1, 0, 0, 0, 0), (0, 0, 1, 0, sign * Q_MAX),
                      (0, 0, 1, 0, sign), (0, 0, 1, 0, -sign),
                      (0, 1, 1, 1, 0), (0, 0, 1, 0, sign * Q_MAX),
                      (0, 0, 1, 0, sign * Q_MAX)])
    for i in range(2000):
        bits = rng.getrandbits(256)
        term = bits - (1 << 256) if bits >> 255 else bits
        terms.append((int(i % 113 == 0), int(i % 17 == 0),
                      int(i % 7 != 0), int(i % 31 == 0), term))
    q = Quire()
    lines = []
    for reset, clear, valid, term_nar, term in terms:
        if reset or clear:
            q.clear()
        elif valid and not q.nar:
            if term_nar:
                q.nar = True
            else:
                total = q.units + term
                if abs(total) > Q_MAX:
                    q.nar = q.overflow = True
                else:
                    q.units = total
        fields = (reset, clear, valid, term_nar, term & ((1 << 256)-1),
                  q.raw, int(q.nar), int(q.overflow))
        lines.append(' '.join(f'{x:x}' for x in fields))
    (out / 'terms.txt').write_text('\n'.join(lines) + '\n')
    counts = {name: sum(1 for _ in (out / name).open())
              for name in ('decode.txt', 'encode.txt', 'mac.txt', 'terms.txt')}
    (out / 'counts.json').write_text(json.dumps(counts, indent=2) + '\n')
    print(counts)
    return counts


if __name__ == '__main__':
    generate()
