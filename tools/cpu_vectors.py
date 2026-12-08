# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 Flaeli (Dragon Silicon)
"""Compile pinned nes6502 cases once. Little endian, no host struct padding."""
import json
from pathlib import Path
import struct
from fetch_refs import fetch, REFS

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT/'build/cpu-vectors'/REFS['65x02'][1]
REG = struct.Struct('<H5B')  # pc, s, a, x, y, p
RAM = struct.Struct('<HB')
BUS = struct.Struct('<HBB')  # write=1
MAGIC = b'DSV1'

def compile_all():
    source = fetch('65x02')/'nes6502/v1'
    CACHE.mkdir(parents=True, exist_ok=True)
    for op in range(256):
        name = f'{op:02x}'
        dest = CACHE/(name+'.bin')
        if dest.exists(): continue
        cases = json.loads((source/(name+'.json')).read_bytes())
        if len(cases) != 10000: raise ValueError(name)
        buf = bytearray(MAGIC + struct.pack('<BI',op,len(cases)))
        for case in cases:
            for key in ('initial','final'):
                st = case[key]; buf.extend(REG.pack(*(st[k] for k in ('pc','s','a','x','y','p'))))
                buf.append(len(st['ram']))
                for row in st['ram']: buf.extend(RAM.pack(*row))
            buf.append(len(case['cycles']))
            for addr,data,kind in case['cycles']:
                buf.extend(BUS.pack(addr,data,{'read':0,'write':1}[kind]))
        tmp = dest.with_suffix('.part'); tmp.write_bytes(buf); tmp.replace(dest)
    print(f'256 x 10000: {CACHE}')

def read_cases(op):
    with (CACHE/f'{op:02x}.bin').open('rb') as f:
        assert f.read(9) == MAGIC + struct.pack('<BI',op,10000)
        for _ in range(10000):
            state=[]
            for _ in range(2):
                state.extend((REG.unpack(f.read(REG.size)),[RAM.unpack(f.read(RAM.size)) for _ in range(f.read(1)[0])]))
            yield (*state,[BUS.unpack(f.read(BUS.size)) for _ in range(f.read(1)[0])])

if __name__ == '__main__': compile_all()
