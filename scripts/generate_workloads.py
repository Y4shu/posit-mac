#!/usr/bin/env python3
"""Synthetic workloads for both multiplier and MAC. Not application traces."""
import sys,random,hashlib,json
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from model.posit import encode,multiply,pow2,Quire
ROOT=Path(__file__).resolve().parents[1]

def main():
    (ROOT/'vectors').mkdir(exist_ok=True);manifest={}
    for name,seed in [('uniform',1),('near_one',2),('low_precision',3),('idle_rich',4)]:
        rng=random.Random(seed);path=ROOT/'vectors'/f'power_{name}.txt'
        with path.open('w') as f:
            for i in range(10000):
                if name=='near_one':a,b=(rng.randrange(0x3800,0x5000) for _ in range(2))
                elif name=='low_precision':a,b=(encode(pow2(rng.randint(-56,56))) for _ in range(2))
                else:a,b=rng.randrange(65536),rng.randrange(65536)
                if name=='idle_rich' and i%4!=0:a=0
                valid=int(i%10!=0)
                f.write(f'{a:04x} {b:04x} {multiply(a,b):04x} {multiply(a,b,"posit2022"):04x} {valid:x}\n')
        q=Quire();mac_path=ROOT/'vectors'/f'power_mac_{name}.txt'
        with mac_path.open('w') as f:
            for i,line in enumerate(path.read_text().splitlines()):
                a,b,_,_,valid=(int(x,16) for x in line.split())
                clear=int(i%128==0);sub=int(i%7==0)
                q.step(a,b,valid=bool(valid),clear=bool(clear),subtract=bool(sub))
                f.write(f'{a:04x} {b:04x} {valid:x} {clear:x} {sub:x} {q.raw:064x} '
                        f'{int(q.nar):x} {int(q.overflow):x} {q.to_posit():04x} {q.to_posit("posit2022"):04x}\n')
        manifest[name]={'seed':seed,'cycles':10000,'sha256':hashlib.sha256(path.read_bytes()).hexdigest(),
                        'mac_sha256':hashlib.sha256(mac_path.read_bytes()).hexdigest()}
    (ROOT/'vectors'/'workloads.json').write_text(json.dumps(manifest,indent=2)+'\n')
    print('Generated four 10000-cycle workloads for multiplier and MAC')
if __name__=='__main__':main()
