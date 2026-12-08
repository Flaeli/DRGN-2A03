# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 Flaeli (Dragon Silicon)
"""Exercise the pinned NROM suites with Dragon CPU + APU. No vendored edits."""
import argparse
from pathlib import Path
import re
import subprocess
from fetch_refs import fetch

ROOT = Path(__file__).resolve().parents[1]
CPU_DIRS='instr_test-v5 instr_misc instr_timing cpu_interrupts_v2 branch_timing_tests cpu_reset'.split()
DMA_DIRS=['sprdma_and_dmc_dma','dmc_dma_during_read4']

def load_nrom(path):
    data = path.read_bytes()
    if (len(data) < 16 or data[:4] != b'NES\x1a' or data[4] not in (1,2)
            or data[6] & 0xf4 or data[7] & 0xfc):
        raise ValueError('expected trainer-free iNES NROM')
    prg = data[16:16+16384*data[4]]
    if len(prg) != 16384*data[4]:
        raise ValueError('truncated PRG')
    return bytes(32768) + prg * (2 if data[4] == 1 else 1)

def pinned_images(repo, folder, dirs, cpu=False):
    git=['git','-C',repo]
    paths=subprocess.check_output(git+['ls-tree','-r','--name-only','HEAD','--',*dirs],text=True).splitlines()
    result=[]
    for path in paths:
        if not path.endswith('.nes'): continue
        if cpu and '/rom_singles/' not in path and path.split('/')[0] not in CPU_DIRS[-2:]: continue
        dest=folder/path; dest.parent.mkdir(parents=True,exist_ok=True)
        dest.write_bytes(subprocess.check_output(git+['show','HEAD:'+path]));result.append(dest)
    return result

# These two ROMs print a CRC for comparison with the measured hardware variants;
# they do NOT signal failure for a bad CRC. Other console ROMs check internally.
CONSOLE_CRC={'dma_2007_read':{'159A7A8F','5E3DF9C4'},
             'double_2007_read':{'85CFD627','F018C287','440EF923','E52F41A5'}}
# Characterization of the deterministic controller/DMC stimulus on this fixture.
JOY_COUNTS={'count_errors':r'Conflicts: 59/1000[-X]',
            'count_errors_fast':r'Errors: 14/1000'}

def console_pass(rom, text):
    rows={x.strip() for x in re.findall(r'^ROW (.*)$',text,re.M)}
    if 'CONSOLE EXIT' not in text or 'Failed' in rows: return False
    if rom.stem in JOY_COUNTS:
        # count_errors falls through to `test` once after printing the
        # denominator, appending one final - or X. This is in the ROM.
        return any(re.fullmatch(JOY_COUNTS[rom.stem],row) for row in rows)
    return bool(rows & CONSOLE_CRC.get(rom.stem,{'Passed'}))

def result_pass(text, legacy):
    results=re.findall(r'^RESULT (.*)$',text,re.M)
    if len(results)!=1: return False
    if legacy:
        return bool(re.fullmatch(r'code=1 cycles=\d+ text=PASSED \(legacy \$f8\)',results[0]))
    return results[0].startswith('code=0 ')

def main():
    p=argparse.ArgumentParser(description=__doc__);group=p.add_mutually_exclusive_group();group.add_argument('--cpu',action='store_true');group.add_argument('--dma',action='store_true');group.add_argument('--joy',action='store_true');p.add_argument('patterns',nargs='*');a=p.parse_args()
    repo=fetch('nes-test-roms');folder=ROOT/'build/sim'/('cpu-roms' if a.cpu else 'dma-roms' if a.dma else 'joy-roms' if a.joy else 'apu-roms');folder.mkdir(parents=True,exist_ok=True)
    top='apu_rom_tb'
    subprocess.run(['verilator','--binary','--timing','-j','4','-Wno-fatal','--top-module',top,
                    *sorted((ROOT/'rtl/2a03').glob('*.sv')),ROOT/'sim/apu_rom_tb.sv'],cwd=folder,check=True)
    tests=pinned_images(repo,folder,CPU_DIRS,True) if a.cpu else pinned_images(repo,folder,DMA_DIRS) if a.dma else pinned_images(repo,folder,['read_joy3']) if a.joy else sorted((repo/'apu_test/rom_singles').glob('*.nes'))+sorted((repo/'apu_reset').glob('*.nes'))
    if len(tests)!=(32 if a.cpu else 7 if a.dma else 4 if a.joy else 14): raise ValueError('incomplete suite')
    tests=[t for t in tests if not a.patterns or any(t.stem.startswith(s) for s in a.patterns)]
    if not tests: raise ValueError('no tests selected')
    failed=[]
    for rom in tests:
        if a.joy:
            # CNROM label, one immutable CHR bank and 32K fixed PRG. No mapper emulation.
            blob=rom.read_bytes(); assert blob[:8]==bytes.fromhex('4e45531a02013100') and len(blob)==16+32768+8192
            data=bytes(32768)+blob[16:16+32768]
        else: data=load_nrom(rom)
        image=folder/(rom.stem+'.hex');image.write_text(''.join(f'{v:02x}\n' for v in data))
        console=rom.parent.name=='dmc_dma_during_read4' or a.joy
        flags=['+buttons'] if rom.stem=='test_buttons' else []
        if console:
            # Find the test shell's actual self-loop, not a guessed timeout.
            prefix=bytes.fromhex('78 a9 00 8d 00 20 4c'); pc=data.index(prefix,0x8000)
            assert data.count(prefix)==1 and data[pc+7:pc+9]==pc.to_bytes(2,'little')
            flags.append(f'+park={pc:04x}')
        legacy=rom.parent.name=='branch_timing_tests'
        res=subprocess.run([folder/('obj_dir/V'+top),f'+image={image}',f'+cycles={150000000 if a.joy else 80000000 if a.cpu or a.dma else 12000000}',
                            *flags,*(['+console'] if legacy else [])],cwd=folder,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,errors="backslashreplace")
        print(rom.stem,res.stdout.strip(),flush=True)
        if res.returncode or not (console_pass(rom,res.stdout) if console else result_pass(res.stdout,legacy)): failed.append(rom.stem)
    print(f'{len(tests)-len(failed)}/{len(tests)} passed; failed: {failed}');return bool(failed)

if __name__=='__main__': raise SystemExit(main())
