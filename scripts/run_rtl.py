#!/usr/bin/env python3
"""Build and run self-checking SystemVerilog regression with Verilator."""
import argparse,json,subprocess,time
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]

def run(cmd,log):
    with log.open('w') as f:p=subprocess.run(cmd,cwd=ROOT,stdout=f,stderr=subprocess.STDOUT)
    if p.returncode:
        print(log.read_text()[-16000:]);raise SystemExit(p.returncode)

def main():
    ap=argparse.ArgumentParser();ap.add_argument('--verilator',default='verilator');args=ap.parse_args()
    build=ROOT/'build';build.mkdir(exist_ok=True);start=time.time();outputs=[];commands=[]
    for top in ('tb_segmented','tb_all'):
        cmd=[args.verilator,'--binary','--timing','--assert','-Wall',
             '-Wno-PINCONNECTEMPTY','-Wno-UNUSEDPARAM','-Wno-UNUSEDSIGNAL',
             '-CFLAGS','-std=c++20','-MAKEFLAGS','CFG_CXXFLAGS_PCH_I=-include',
             '--top-module',top,'-j','2','--Mdir',str(build/top),
             '-f','rtl/files.f',f'tb/{top}.sv']
        commands.append(cmd);print(f'Compiling {top}...',flush=True)
        run(cmd,build/f'{top}_compile.log');print(f'Running {top}...',flush=True)
        run([str(build/top/f'V{top}')],build/f'{top}_simulation.log')
        output=(build/f'{top}_simulation.log').read_text();outputs.append(output);print(output,flush=True)
    result={'commands':commands,'elapsed_seconds':round(time.time()-start,2),
            'passed':True,'output':'\n'.join(outputs)}
    (ROOT/'reports'/'rtl_results.json').write_text(json.dumps(result,indent=2)+'\n')
if __name__=='__main__':main()
