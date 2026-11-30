"""The mutation runner judged on a toy suite: each verdict, and each way to fail."""

import contextlib
import io
from pathlib import Path
import sys
import tempfile
import unittest

from mutation_runner import Check, Mutant, Suite, main

MODEL = 'def double(n):\n    return n * 2\n\n\ndef unused(n):\n    return n + 1\n'
TESTS = ('import unittest\nfrom toy import double\n\n\nclass T(unittest.TestCase):\n'
         '    def test_double(self):\n        self.assertEqual(double(3), 6)\n\n'
         '    def test_zero(self):\n        self.assertEqual(double(0), 0)\n\n\n'
         "if __name__ == '__main__':\n    unittest.main()\n")
SCRIPT = 'from toy import double\nassert double(2) == 4\n'

WRONG = Mutant('wrong', 'toy.py', 'n * 2', 'n * 3', ('double',))
UNSEEN = Mutant('unseen', 'toy.py', 'n + 1', 'n + 2')
BROKEN = Mutant('broken', 'toy.py', 'return n * 2', 'return n *')
CRASH = Mutant('crash', 'toy.py', 'n * 2', 'n * missing')
ONLY_SCRIPT = Mutant('only-script', 'toy.py', 'n * 2', '6 if n == 3 else 0')


class RunnerTests(unittest.TestCase):
    def run_suite(self, mutants, expected=None, checks=None):
        """Return (exit code, output) of the runner on the toy suite."""
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / 'toy.py').write_text(MODEL)
            (root / 'check_toy.py').write_text(TESTS)
            (root / 'explore.py').write_text(SCRIPT)
            suite = Suite('Toy', 'Toy.', ('toy.py', 'check_toy.py', 'explore.py'),
                          checks or (Check('check_toy.py', 'unittest',
                                           (sys.executable, '-B', '{dir}/check_toy.py'), prefix='test_'),),
                          tuple(mutants), expected or {}, root)
            out = io.StringIO()
            code = 0
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
                try:
                    main(suite, ['--jobs', '1'])
                except SystemExit as stop:
                    code = stop.code if isinstance(stop.code, int) else str(stop.code)
            return code, out.getvalue()

    def test_killed_mutant_passes_the_run(self):
        code, out = self.run_suite([WRONG])
        self.assertEqual(code, 0)
        self.assertIn('KILLED   wrong: check_toy.py: double', out)
        self.assertIn('1 mutants: 1 killed, 0 survived.', out)

    def test_unlisted_survivor_fails_the_run(self):
        code, out = self.run_suite([WRONG, UNSEEN])
        self.assertEqual(code, 1)
        self.assertIn('FAILED unseen: survived the whole suite', out)

    def test_listed_survivor_passes_and_is_reported(self):
        code, out = self.run_suite([WRONG, UNSEEN], {'unseen': 'slice 0z'})
        self.assertEqual(code, 0)
        self.assertIn('SURVIVED unseen: slice 0z', out)

    def test_listed_survivor_that_is_killed_fails_the_run(self):
        code, out = self.run_suite([WRONG], {'wrong': 'slice 0z'})
        self.assertEqual(code, 1)
        self.assertIn('listed as an expected survivor', out)

    def test_syntax_error_is_not_evidence(self):
        code, _ = self.run_suite([BROKEN])
        self.assertIsInstance(code, str)
        self.assertIn('broken: check_toy.py did not run as the baseline does', code)

    def test_changed_test_count_is_not_evidence(self):
        fewer = Mutant('fewer', 'check_toy.py',
                       '    def test_zero(self):\n        self.assertEqual(double(0), 0)\n', '')
        code, _ = self.run_suite([fewer])
        self.assertIsInstance(code, str)
        self.assertIn('fewer: check_toy.py did not run as the baseline does', code)

    def test_kill_by_error_is_marked(self):
        code, out = self.run_suite([CRASH])
        self.assertEqual(code, 0)
        self.assertIn('(error)', out)
        self.assertIn('killed only by an error or a timeout', out)

    def test_wrong_prediction_fails_the_run(self):
        code, out = self.run_suite([Mutant('wrong', 'toy.py', 'n * 2', 'n * 3', ('zero',))])
        self.assertEqual(code, 1)
        self.assertIn("predicted ['zero'] would fail", out)

    def test_later_check_kills_what_the_first_misses(self):
        checks = (Check('check_toy.py', 'unittest', (sys.executable, '-B', '{dir}/check_toy.py'), prefix='test_'),
                  Check('explore.py', 'script', (sys.executable, '-B', '{dir}/explore.py')))
        code, out = self.run_suite([ONLY_SCRIPT], checks=checks)
        self.assertEqual(code, 0)
        self.assertIn('KILLED   only-script: explore.py', out)

    def test_script_error_is_not_evidence(self):
        checks = (Check('explore.py', 'script', (sys.executable, '-B', '{dir}/explore.py')),)
        code, _ = self.run_suite([CRASH], checks=checks)
        self.assertIn('crash: explore.py did not run as the baseline does', str(code))

    def test_stale_site_stops_the_run(self):
        code, _ = self.run_suite([Mutant('gone', 'toy.py', 'n * 4', 'n')])
        self.assertIn('expected one mutation site in toy.py, found 0', str(code))

    def test_unknown_expected_survivor_stops_the_run(self):
        code, _ = self.run_suite([WRONG], {'nobody': 'slice 0z'})
        self.assertIn('an expected survivor that is not a mutant', str(code))


if __name__ == '__main__':
    unittest.main()
