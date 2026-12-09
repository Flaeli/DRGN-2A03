# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 Flaeli (Dragon Silicon)
"""Qualify the standalone Dragon 2A03; no board, SID, or Quartus required."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
RTL = sorted((ROOT / 'rtl/2a03').glob('*.sv'))
BUILD = ROOT / 'build/sim/package'


def check(*cmd):
    subprocess.run(cmd, cwd=ROOT, check=True)


def main():
    BUILD.mkdir(exist_ok=True, parents=True)
    check(sys.executable, ROOT / 'tools/test_fetch_refs.py')
    check('verilator', '--lint-only', '--top-module', 'rp2a03', *RTL)
    benches = [('apu_unit_tb', ()), ('apu_dma_tb', ()), ('rp2a03_io_tb', ()),
               ('rp2a03_dmc_reset_tb', ()),
               ('rp2a03_oe_tb', ('-Prp2a03_oe_tb.SPARSE=1',)),
               ('rp2a03_oe_tb', ('-Prp2a03_oe_tb.SPARSE=1', '-Prp2a03_oe_tb.REGISTER_RESPONSE=0')),
               ('rp2a03_oe_tb', ('-Prp2a03_oe_tb.SPARSE=0',))]
    for name, params in benches:
        exe = BUILD / (name + '.vvp')
        check('iverilog', '-g2012', '-s', name, *params, '-o', exe, *RTL, ROOT / f'sim/{name}.sv')
        check('vvp', exe)
    for entry in [('apu_tables.py', '--check'), ('test_cpu.py',),
                  ('apu_roms.py', '--cpu'), ('apu_roms.py',),
                  ('apu_roms.py', '--dma'), ('apu_roms.py', '--joy')]:
        check(sys.executable, ROOT / 'tools' / entry[0], *entry[1:])
    check(sys.executable, ROOT / 'tools/test_output.py')
    print('PASS Dragon 2A03: reference fetch, lint, seven directed runs, tables, CPU vectors, CPU/APU/DMA/controller ROMs, output stage')


if __name__ == '__main__':
    main()
