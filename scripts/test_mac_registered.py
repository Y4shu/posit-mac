#!/usr/bin/env python3
"""Run the registered-MAC regression with Verilator."""
import argparse
import json
import subprocess
from pathlib import Path
from generate_mac_registered_vectors import generate

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--verilator', default='verilator')
    args = parser.parse_args()
    cycles = generate()
    build = ROOT / 'build' / 'tb_mac_registered'
    build.mkdir(parents=True, exist_ok=True)
    command = [args.verilator, '--binary', '--timing', '--assert', '-Wall',
               '-Wno-PINCONNECTEMPTY', '-Wno-UNUSEDPARAM', '-Wno-UNUSEDSIGNAL',
               '-CFLAGS', '-std=c++20', '-MAKEFLAGS', 'CFG_CXXFLAGS_PCH_I=-include',
               '--top-module', 'tb_mac_registered', '-j', '2', '--Mdir', str(build),
               '-f', 'rtl/files.f', 'tb/tb_mac_registered.sv']
    commands = [command, [str(build / 'Vtb_mac_registered'),
                         '+VECTORS=' + str(ROOT / 'vectors' / 'mac_registered_vectors.txt')]]
    for cmd, name in zip(commands, ('compile.log', 'simulation.log')):
        print('Running:', cmd[0], flush=True)
        with (build / name).open('w') as log:
            result = subprocess.run(cmd, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT)
        if result.returncode:
            print((build / name).read_text()[-16000:])
            raise SystemExit(result.returncode)
    output = (build / 'simulation.log').read_text()
    if 'MAC REGISTERED TESTS PASSED' not in output:
        raise SystemExit('Simulation ended without the pass marker')
    print(output)
    reports = ROOT / 'reports'
    reports.mkdir(exist_ok=True)
    (reports / 'mac_registered_tests.json').write_text(json.dumps({
        'passed': True, 'cycles_per_configuration': cycles,
        'configurations': 4, 'commands': commands, 'output': output,
        'scope': 'Functional simulation; no FPGA timing measurement.'
    }, indent=2) + '\n')


if __name__ == '__main__':
    main()
