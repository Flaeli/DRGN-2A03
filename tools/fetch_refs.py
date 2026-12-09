# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 Flaeli (Dragon Silicon)
"""Fetch pinned test data, never modifying an existing checkout."""
import argparse
import ctypes
import errno
import os
from os.path import lexists
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

VENDOR = Path(__file__).resolve().parents[1] / 'build/vendor'
REFS = {

    'nes-test-roms': ('christopherpow/nes-test-roms', '95d8f621ae55cee0d09b91519a8989ae0e64753b', ['apu_test', 'apu_reset']),
    '65x02': ('SingleStepTests/65x02', '2f6980a2d95757486c7bee24355c360e40e2a224', ['nes6502']),
}


def validate(path, pin, url):
    git = ['git', '--no-optional-locks', '-C', str(path)]

    def query(*args):
        return subprocess.check_output(git + list(args), text=True, stderr=subprocess.PIPE).strip()

    try:
        valid = (Path(query('rev-parse', '--show-toplevel')).resolve() == path.resolve()
                 and query('rev-parse', 'HEAD') == pin and query('config', 'remote.origin.url') == url
                 and not query('status', '--porcelain', '--untracked-files=all'))
    except subprocess.CalledProcessError:
        valid = False
    if not valid:
        raise SystemExit(f'{path}: expected clean pinned checkout; leaving it untouched. '
                         'Inspect it and move it aside before retrying.')


def publish(stage, path):
    """Atomically publish a directory without overwriting even an empty path."""
    if os.name == 'nt':
        os.rename(stage, path)  # Windows rename already rejects existing destinations.
        return
    libc = ctypes.CDLL(None, use_errno=True)
    if sys.platform.startswith('linux') and hasattr(libc, 'renameat2'):
        rename = libc.renameat2
        rename.argtypes = (ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint)
        at_fdcwd, rename_noreplace = -100, 1
        rc = rename(at_fdcwd, os.fsencode(stage), at_fdcwd, os.fsencode(path), rename_noreplace)
    elif sys.platform == 'darwin' and hasattr(libc, 'renamex_np'):
        rename = libc.renamex_np
        rename.argtypes = (ctypes.c_char_p, ctypes.c_char_p, ctypes.c_uint)
        rename_excl = 0x4
        rc = rename(os.fsencode(stage), os.fsencode(path), rename_excl)
    else:
        raise OSError(errno.ENOTSUP, 'atomic no-replace directory rename is not supported', path)
    if rc != 0:
        err = ctypes.get_errno()
        raise OSError(err, os.strerror(err), path)


def fetch(name):
    repo, pin, sparse = REFS[name]
    url = f'https://github.com/{repo}'
    path = VENDOR / name
    if not lexists(path):
        VENDOR.mkdir(parents=True, exist_ok=True)
        # Stage on the same filesystem. A killed fetch cannot leave a partial
        # checkout at the canonical name, and the next run ignores staging dirs.
        with TemporaryDirectory(prefix=f'.{name}-', dir=VENDOR) as tmp:
            stage = Path(tmp) / 'checkout'
            stage.mkdir()
            git = ['git', '-C', str(stage)]
            for cmd in [['init', '-q'], ['remote', 'add', 'origin', url],
                        ['config', 'remote.origin.promisor', 'true'],
                        ['config', 'remote.origin.partialclonefilter', 'blob:none'],
                        ['sparse-checkout', 'init', '--cone'], ['sparse-checkout', 'set', *sparse],
                        ['fetch', '--depth=1', '--filter=blob:none', 'origin', pin], ['checkout', '--detach', pin]]:
                subprocess.run(git + cmd, check=True)
            validate(stage, pin, url)
            try:
                publish(stage, path)
            except FileExistsError:
                pass  # Validate the path published by the other writer below.
    validate(path, pin, url)
    print(name, pin, flush=True)
    return path


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('names', nargs='*', metavar='REFERENCE')
    for name in parser.parse_args().names or REFS:
        if name not in REFS:
            parser.error(f'unknown reference: {name}')
        fetch(name)
