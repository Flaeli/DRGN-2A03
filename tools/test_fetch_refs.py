# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 Flaeli (Dragon Silicon)
"""Exercise reference publishing with real Git and a local upstream."""
from contextlib import ExitStack
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import fetch_refs


class FetchRefsTest(unittest.TestCase):
    def setUp(self):
        contexts = ExitStack()
        self.addCleanup(contexts.close)
        root = Path(contexts.enter_context(tempfile.TemporaryDirectory())).resolve()
        self.source = root / 'upstream'
        self.source.mkdir()
        self.git(self.source, 'init', '-q')
        (self.source / 'fixture').mkdir()
        (self.source / 'fixture' / 'pin.txt').write_text('pinned data\n')
        self.git(self.source, 'add', 'fixture')
        self.git(self.source, '-c', 'user.name=Fixture', '-c', 'user.email=test@example.invalid',
                 '-c', 'commit.gpgsign=false', 'commit', '-qm', 'fixture')
        self.pin = self.git(self.source, 'rev-parse', 'HEAD')
        self.vendor = root / 'vendor'
        self.target = self.vendor / 'test'
        contexts.enter_context(patch.object(fetch_refs, 'VENDOR', self.vendor))
        contexts.enter_context(patch.object(fetch_refs, 'REFS', {'test': ('fixture/repo', self.pin, ['fixture'])}))
        contexts.enter_context(patch.dict(os.environ, {
            'GIT_CONFIG_COUNT': '2',
            'GIT_CONFIG_KEY_0': f'url.{self.source.as_uri()}.insteadOf',
            'GIT_CONFIG_VALUE_0': 'https://github.com/fixture/repo',
            'GIT_CONFIG_KEY_1': 'protocol.file.allow',
            'GIT_CONFIG_VALUE_1': 'always',
        }))

    @staticmethod
    def git(path, *args):
        return subprocess.check_output(['git', '-C', path, *args], text=True).strip()

    def test_failed_checkout_then_retry(self):
        run = subprocess.run

        def fail_checkout(cmd, **kwargs):
            if cmd[:2] == ['git', '-C'] and cmd[3] == 'checkout':
                raise subprocess.CalledProcessError(1, cmd)
            return run(cmd, **kwargs)

        with patch.object(fetch_refs.subprocess, 'run', side_effect=fail_checkout):
            with self.assertRaises(subprocess.CalledProcessError):
                fetch_refs.fetch('test')
        self.assertEqual(list(self.vendor.iterdir()), [])
        self.assertEqual(fetch_refs.fetch('test'), self.target)
        self.assertEqual(self.git(self.target, 'rev-parse', 'HEAD'), self.pin)
        self.assertEqual((self.target / 'fixture' / 'pin.txt').read_text(), 'pinned data\n')
        self.assertEqual(fetch_refs.fetch('test'), self.target)

    def test_existing_dirty_checkout_is_not_replaced(self):
        fetch_refs.fetch('test')
        edit = self.target / 'fixture' / 'pin.txt'
        edit.write_text('local changes\n')
        with self.assertRaisesRegex(SystemExit, 'leaving it untouched'):
            fetch_refs.fetch('test')
        self.assertEqual(edit.read_text(), 'local changes\n')
        self.assertEqual(self.git(self.target, 'rev-parse', 'HEAD'), self.pin)

    def test_existing_incomplete_checkout_has_actionable_error(self):
        self.target.mkdir(parents=True)
        self.git(self.target, 'init', '-q')
        with self.assertRaisesRegex(SystemExit, 'leaving it untouched'):
            fetch_refs.fetch('test')
        self.assertTrue((self.target / '.git').is_dir())

    def test_path_appearing_during_checkout_is_not_replaced(self):
        run = subprocess.run

        def create_target(cmd, **kwargs):
            result = run(cmd, **kwargs)
            if cmd[:2] == ['git', '-C'] and cmd[3] == 'checkout':
                self.target.mkdir()
                (self.target / 'keep').write_text('local data\n')
            return result

        with patch.object(fetch_refs.subprocess, 'run', side_effect=create_target):
            with self.assertRaisesRegex(SystemExit, 'leaving it untouched'):
                fetch_refs.fetch('test')
        self.assertEqual(list(self.vendor.iterdir()), [self.target])
        self.assertEqual((self.target / 'keep').read_text(), 'local data\n')

    def test_empty_path_created_at_publish_is_not_replaced(self):
        publish = fetch_refs.publish

        def occupy_just_before_publish(stage, path):
            self.assertEqual(path, self.target)
            path.mkdir()
            return publish(stage, path)

        with patch.object(fetch_refs, 'publish', side_effect=occupy_just_before_publish) as probe:
            with self.assertRaisesRegex(SystemExit, 'leaving it untouched'):
                fetch_refs.fetch('test')
        probe.assert_called_once()
        self.assertEqual(list(self.target.iterdir()), [])
        self.assertEqual(list(self.vendor.iterdir()), [self.target])


if __name__ == '__main__':
    unittest.main()