# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 Flaeli (Dragon Silicon)
"""Qualify the optional output stage: apu_resample48 and apu_output_filter."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/sim/output'
OUTPUT = sorted((ROOT / 'rtl/output').glob('*.sv'))


def check(*cmd, cwd=ROOT):
    subprocess.run([str(c) for c in cmd], cwd=cwd, check=True)


def main():
    BUILD.mkdir(exist_ok=True, parents=True)
    for top in ('apu_resample48', 'apu_output_filter'):
        check('verilator', '--lint-only', '--top-module', top, *OUTPUT)
    exe = BUILD / 'resample48.vvp'
    check('iverilog', '-g2012', '-s', 'apu_resample48_tb', '-o', exe,
          ROOT / 'rtl/2a03/apu_mixer.sv', ROOT / 'rtl/output/apu_resample48.sv',
          ROOT / 'sim/apu_resample48_tb.sv')
    check('vvp', '-n', exe)
    exe = BUILD / 'filter_modes.vvp'
    check('iverilog', '-g2012', '-s', 'apu_output_modes_tb', '-o', exe,
          ROOT / 'rtl/output/apu_output_filter.sv', ROOT / 'sim/apu_output_modes_tb.sv')
    check('vvp', '-n', exe)
    check(sys.executable, ROOT / 'tools/check_output_filter.py', 'generate', BUILD)
    exe = BUILD / 'filter.vvp'
    check('iverilog', '-g2012', '-s', 'apu_output_filter_tb', '-o', exe,
          ROOT / 'rtl/output/apu_output_filter.sv', ROOT / 'sim/apu_output_filter_tb.sv')
    check('vvp', '-n', exe, cwd=BUILD)
    check(sys.executable, ROOT / 'tools/check_output_filter.py', 'check', BUILD)
    print('PASS output stage: lint, port timing, resampler count/alignment, filter valid/mode changes and responses')


if __name__ == '__main__':
    main()
