#!/usr/bin/env python3
"""Check workload drivers in RTL simulation. This computes no power estimate."""
import argparse,json,subprocess
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]

def call(cmd,log):
    with log.open('w') as f:p=subprocess.run(cmd,cwd=ROOT,stdout=f,stderr=subprocess.STDOUT)
    if p.returncode:print(log.read_text()[-8000:]);raise SystemExit(p.returncode)

def main():
    ap=argparse.ArgumentParser();ap.add_argument('--verilator',default='verilator')
    ap.add_argument('--target',choices=['mult','mac'],default='mult');args=ap.parse_args()
    top='tb_power_mac' if args.target=='mac' else 'tb_power'
    prefix='power_mac_' if args.target=='mac' else 'power_';results=[]
    for seg in (0,1):
        for mode in (0,1):
            out=ROOT/'build'/f'{args.target}_power_seg{seg}_mode{mode}';out.mkdir(parents=True,exist_ok=True)
            cmd=[args.verilator,'--binary','--timing','--assert','-Wall',
                 '-Wno-PINCONNECTEMPTY','-Wno-UNUSEDPARAM','-Wno-UNUSEDSIGNAL',
                 '-CFLAGS','-std=c++20','-MAKEFLAGS','CFG_CXXFLAGS_PCH_I=-include',
                 '--top-module',top,f'-GSEGMENTED={seg}',f'-GNUMERIC_RNE={mode}',
                 '-j','2','--Mdir',str(out),'-f','rtl/files.f',f'tb/{top}.sv']
            print(f'{args.target} workload driver seg={seg} mode={mode}',flush=True);call(cmd,out/'compile.log')
            for workload in ('uniform','near_one','low_precision','idle_rich'):
                cmd=[str(out/f'V{top}'),f'+VECTORS=vectors/{prefix}{workload}.txt']
                log=out/f'{workload}.log';call(cmd,log)
                results.append({'segmented':seg,'numeric_rne':mode,'workload':workload,'output':log.read_text()})
    (ROOT/'reports'/f'{args.target}_power_tb_results.json').write_text(json.dumps({'passed':True,'runs':results},indent=2)+'\n')
    print(f'PASS {args.target}: 16 runs x 10000 cycles; no power estimate')
if __name__=='__main__':main()
