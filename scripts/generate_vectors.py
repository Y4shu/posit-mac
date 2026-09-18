#!/usr/bin/env python3
"""Reproducible golden vectors for the SystemVerilog regression."""
import sys,random,json
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from model.posit import decode,direct_value,encode,multiply,product_units,Quire,positive_table,pow2
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'vectors'

def main():
    OUT.mkdir(exist_ok=True);rng=random.Random(0x5017)
    with (OUT/'decode.txt').open('w') as f:
        for u in range(65536):
            d=decode(u)
            f.write(f'{u:04x} {int(d.sign):x} {int(d.is_zero):x} {int(d.is_nar):x} '
                    f'{d.scale&127:02x} {d.significand:03x} {d.regime_k&31:02x} '
                    f'{d.exponent:x} {d.fraction_width:x}\n')
    edge=[0,0x8000,1,2,3,4,7,8,0x7ff8,0x7ffc,0x7ffd,0x7ffe,0x7fff,
          0x3800,0x4000,0x4001,0x47ff,0x4800,0x4fff,0x5000,0x6000]
    edge=sorted(set(edge+[(-u)&65535 for u in edge]))
    pairs=[(a,b) for a in edge for b in edge]
    pairs+=[(a,[0x4000,0x4800,0x4001,0x7fff,1,0xc000][a%6]) for a in range(65536)]
    pairs+=[(rng.randrange(65536),rng.randrange(65536)) for _ in range(20000)]
    with (OUT/'multiply.txt').open('w') as f:
        for a,b in pairs:
            units=product_units(a,b);mag=0 if units is None else abs(units)
            f.write(f'{a:04x} {b:04x} {multiply(a,b):04x} {multiply(a,b,"posit2022"):04x} {mag:064x}\n')
    table=positive_table();values={0,1,(1<<255)-1,1<<255}
    for lo in range(0x7fff):
        for t in ((table[lo]+table[lo+1])/2,direct_value((lo<<1)|1,17)):
            units=t*(1<<112);assert units.denominator==1
            q=units.numerator;values.update((q-1,q,q+1))
    values.update(rng.getrandbits(256) for _ in range(5000))
    with (OUT/'encode.txt').open('w') as f:
        for mag in sorted(values):
            for sign in (0,1):
                x=mag*pow2(-112)*(-1 if sign else 1)
                f.write(f'{sign:x} 0 {mag:064x} {encode(x):04x} {encode(x,"posit2022"):04x}\n')
        f.write(f'0 1 {0:064x} 8000 8000\n')
    commands=[(1,0,0,0,0,0),(0,0,1,0,0x7fff,0x7fff),
              (0,0,1,0,0x4000,0x4000),(0,0,1,0,0x8001,0x7fff),
              (0,0,0,0,0x8000,0),(0,0,1,0,0x8000,0),
              (0,0,1,0,0x4000,0x4000),(0,1,1,0,0x8000,0)]
    for i in range(5000):
        commands.append((int(i%997==0),int(i%83==0),int(i%7!=0),rng.randrange(2),
                         rng.randrange(65536),rng.randrange(65536)))
    q=Quire()
    with (OUT/'mac.txt').open('w') as f:
        for rst,clear,valid,sub,a,b in commands:
            q.step(a,b,reset=rst,clear=clear,valid=valid,subtract=sub)
            f.write(f'{rst:x} {clear:x} {valid:x} {sub:x} {a:04x} {b:04x} {q.raw:064x} '
                    f'{int(q.nar):x} {int(q.overflow):x} {q.to_posit():04x} {q.to_posit("posit2022"):04x}\n')
    counts={'decoder':65536,'multiplier':len(pairs),'encoder':2*len(values)+1,'mac_cycles':len(commands)}
    (OUT/'counts.json').write_text(json.dumps(counts,indent=2)+'\n');print(counts)
if __name__=='__main__':main()
