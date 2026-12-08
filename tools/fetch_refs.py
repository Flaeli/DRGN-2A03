# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 Flaeli (Dragon Silicon)
"""Fetch pinned test data, never modifying an existing checkout."""
import argparse
from pathlib import Path
import subprocess

VENDOR = Path(__file__).resolve().parents[1] / 'build/vendor'
REFS = {

    'nes-test-roms': ('christopherpow/nes-test-roms', '95d8f621ae55cee0d09b91519a8989ae0e64753b', ['apu_test', 'apu_reset']),
    '65x02': ('SingleStepTests/65x02', '2f6980a2d95757486c7bee24355c360e40e2a224', ['nes6502']),
}


def fetch(name):
    repo, pin, sparse = REFS[name]
    url = f'https://github.com/{repo}'
    path = VENDOR / name
    git = ['git', '-C', str(path)]
    if not path.exists():
        path.mkdir(parents=True)
        for cmd in [['init', '-q'], ['remote', 'add', 'origin', url],
                    ['config', 'remote.origin.promisor', 'true'],
                    ['config', 'remote.origin.partialclonefilter', 'blob:none'],
                    ['sparse-checkout', 'init', '--cone'], ['sparse-checkout', 'set', *sparse],
                    ['fetch', '--depth=1', '--filter=blob:none', 'origin', pin], ['checkout', '--detach', pin]]:
            subprocess.run(git + cmd, check=True)
    def query(*args):
        return subprocess.check_output(git + list(args), text=True).strip()
    if (query('rev-parse', '--show-toplevel') != path.resolve().as_posix()
            or query('rev-parse', 'HEAD') != pin or query('config', 'remote.origin.url') != url
            or query('status', '--porcelain', '--untracked-files=all')):
        raise SystemExit(f'{path}: expected clean pinned checkout; leaving it untouched')
    print(name, pin, flush=True)
    return path


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('names', nargs='*', metavar='REFERENCE')
    for name in parser.parse_args().names or REFS:
        if name not in REFS:
            parser.error(f'unknown reference: {name}')
        fetch(name)
