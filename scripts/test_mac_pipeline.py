#!/usr/bin/env python3
"""Compile and run the pipelined revision against exact model vectors."""
import argparse
import json
import subprocess
from pathlib import Path
from generate_pipeline_vectors import generate

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--verilator', default='verilator')
    args = parser.parse_args()
    counts = generate()
    build = ROOT / 'build' / 'tb_mac_pipeline'
    build.mkdir(parents=True, exist_ok=True)
    command = [args.verilator, '--binary', '--timing', '--assert', '-Wall',
               '-Wno-PINCONNECTEMPTY', '-Wno-UNUSEDPARAM', '-Wno-UNUSEDSIGNAL',
               '-CFLAGS', '-std=c++20', '-MAKEFLAGS', 'CFG_CXXFLAGS_PCH_I=-include',
               '--top-module', 'tb_mac_pipeline', '-j', '2', '--Mdir', str(build),
               '-f', 'rtl/pipeline_files.f', 'tb/pipeline/tb_mac_pipeline.sv']
    for cmd, name, cwd in [(command, 'compile.log', ROOT),
                            ([str(build / 'Vtb_mac_pipeline')], 'simulation.log', ROOT/'vectors/pipeline')]:
        print('Running:', cmd[0], flush=True)
        with (build / name).open('w') as log:
            result = subprocess.run(cmd, cwd=cwd, stdout=log, stderr=subprocess.STDOUT)
        if result.returncode:
            print((build / name).read_text()[-18000:])
            raise SystemExit(result.returncode)
    output = (build / 'simulation.log').read_text()
    print(output)
    if 'MAC PIPELINE V2 TESTS PASSED' not in output:
        raise SystemExit('Simulation ended without a pass marker')
    (ROOT/'reports/mac_pipeline_tests.json').write_text(json.dumps({
        'passed': True, 'counts': counts, 'mac_configurations': 4,
        'request_to_quire_cycles': 5, 'request_to_result_cycles': 14,
        'output': output, 'scope': 'Functional simulation; timing closure is unmeasured.'
    }, indent=2)+'\n')


if __name__ == '__main__':
    main()
