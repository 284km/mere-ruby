#!/usr/bin/env python3
"""Fault-injection checks for the lifetime replay's acceptance rules."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
EXPECTED = 'true\n1000\nMark1074\n3\n[1]\n1001\n[1, :thrown]\n42\n'


class ReplayAcceptance(unittest.TestCase):
    def replay(self, before=EXPECTED, after=EXPECTED, alter_input=False, after_stderr=""):
        with tempfile.TemporaryDirectory(prefix='corpus1074-', dir='/tmp') as directory:
            directory = Path(directory)
            for name, text in [('before', before), ('after', after)]:
                root = directory / name
                (root / 'corpus').mkdir(parents=True)
                source = ROOT / 'corpus/1074_a_landed_return_value_is_not_kept.rb'
                data = source.read_text()
                if name == 'before':
                    # Reconstruct the frozen historical input; replay checks its SHA.
                    data = data.replace('# Count only after the loop: enumerating the payloads at every iteration\n# leaves its own temporary references for a conservative stack scan to find.\nlast = ObjectSpace.each_object(Mark1074).count\n', '')
                    data = data.replace('%i[r2 r1 r2 r3 r2].each', 'last = nil\n%i[r2 r1 r2 r3 r2].each')
                    data = data.replace('  x = [1].map(&:to_s)\n  GC.start\n', '  x = [1].map(&:to_s)\n  GC.start\n  last = ObjectSpace.each_object(Mark1074).count\n')
                (root / source.relative_to(ROOT)).write_text(data + ('\n' if alter_input else ''))
                (root / '.build_mode').write_text('O2\n')
                self.executable(root / 'mere-ruby', text, after_stderr if name == 'after' else '')
            reference = directory / 'reference'
            self.executable(reference, EXPECTED)
            output = directory / 'results'
            result = subprocess.run(
                [sys.executable, str(ROOT / 'tools/corpus1074_replay.py'),
                 '--before', str(directory / 'before'), '--after', str(directory / 'after'),
                 '--reference', str(reference), '--output', str(output),
                 '--before-runs', '1', '--after-runs', '1'],
                capture_output=True, text=True, timeout=30)
            summary = output / 'summary.json'
            return result.returncode, json.loads(summary.read_text()) if summary.exists() else None

    def executable(self, path, text, stderr=""):
        path.write_text('#!' + sys.executable + '\nimport sys\nsys.stdout.write(' + repr(text) + ')\nsys.stderr.write(' + repr(stderr) + ')\n')
        path.chmod(0o755)

    def test_historical_false_is_counted_and_candidate_must_pass(self):
        status, summary = self.replay(before=EXPECTED.replace('true\n', 'false\n', 1))
        self.assertEqual(status, 0)
        self.assertTrue(summary['accepted'])
        self.assertEqual([m['failures'] for m in summary['modes']], [1, 1, 1, 1, 0, 0, 0, 0])

    def test_a_candidate_retention_failure_is_red(self):
        status, summary = self.replay(after=EXPECTED.replace('true\n', 'false\n', 1))
        self.assertEqual(status, 1)
        self.assertFalse(summary['accepted'])

    def test_broken_value_semantics_on_the_baseline_are_not_waived(self):
        status, summary = self.replay(before='false\nwrong value\n')
        self.assertEqual(status, 1)
        self.assertEqual(sum(m['invalid'] for m in summary['modes']), 4)

    def test_stderr_diagnostics_are_not_waived(self):
        status, summary = self.replay(after_stderr="unexpected diagnostic\n")
        self.assertEqual(status, 1)
        self.assertFalse(summary["accepted"])

    def test_changed_corpus_input_is_refused(self):
        status, summary = self.replay(alter_input=True)
        self.assertEqual(status, 2)
        self.assertIsNone(summary)


if __name__ == '__main__':
    unittest.main()
