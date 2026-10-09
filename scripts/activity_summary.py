#!/usr/bin/env python3
"""Operand-derived enable ratios, NOT switching or power measurements."""
import json,sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from model.posit import decode
ROOT=Path(__file__).resolve().parents[1]

def main():
    summary={}
    for path in sorted((ROOT/'vectors').glob('power_*.txt')):
        if path.stem.startswith('power_mac_'):continue
        enabled=[0]*4;cycles=0
        for line in path.read_text().splitlines():
            a,b,*_=line.split();da,db=decode(int(a,16)),decode(int(b,16))
            active=not(da.is_zero or db.is_zero or da.is_nar or db.is_nar)
            al,ah=da.significand&63,da.significand>>6
            bl,bh=db.significand&63,db.significand>>6
            for j,(x,y) in enumerate(((al,bl),(al,bh),(ah,bl),(ah,bh))):
                enabled[j]+=int(active and x!=0 and y!=0)
            cycles+=1
        summary[path.stem]={'cycles':cycles,'enabled_cycles_LL_LH_HL_HH':enabled,
                            'enable_fraction_LL_LH_HL_HH':[v/cycles for v in enabled]}
    result={'warning':'Enable ratios are not measured switching activity or power.','workloads':summary}
    (ROOT/'reports'/'enable_ratios.json').write_text(json.dumps(result,indent=2)+'\n');print('Saved enable ratios')
if __name__=='__main__':main()
