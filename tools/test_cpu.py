# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 Flaeli (Dragon Silicon)
"""Verilate Dragon CPU and check every pinned instruction vector."""
from cpu_vectors import ROOT, CACHE, compile_all
import subprocess

if __name__=='__main__':
    compile_all()
    folder=ROOT/'build/sim/cpu-vectors'; folder.mkdir(parents=True,exist_ok=True)
    subprocess.run(['verilator','--cc','--exe','--build','-j','4','-DCPU_VECTOR_TEST','--top-module','cpu6502',
        ROOT/'rtl/2a03/cpu6502.sv',ROOT/'sim/cpu_vectors.cpp'],cwd=folder,check=True)
    raise SystemExit(subprocess.run([folder/'obj_dir/Vcpu6502',CACHE]).returncode)
