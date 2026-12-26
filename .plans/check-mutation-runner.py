"""The mutation runner judged on a toy suite: each verdict, and each way to fail."""

import contextlib
import io
from pathlib import Path
import sys
import tempfile
import unittest

from mutation_runner import Check, Mutant, Suite, judge, main, read_output, read_record, selected

MODEL = 'def double(n):\n    return n * 2\n\n\ndef unused(n):\n    return n + 1\n'
TESTS = ('import unittest\nfrom toy import double\n\n\nclass T(unittest.TestCase):\n'
         '    def test_double(self):\n        self.assertEqual(double(3), 6)\n\n'
         '    def test_zero(self):\n        self.assertEqual(double(0), 0)\n\n\n'
         "if __name__ == '__main__':\n    unittest.main()\n")
SCRIPT = 'from toy import double\nassert double(2) == 4\n'

WRONG = Mutant('wrong', 'toy.py', 'n * 2', 'n * 3 + 1', ('double', 'zero'))
TRIPLE = Mutant('triple', 'toy.py', 'n * 2', 'n * 3', ('double',))
SLOW = Mutant('slow', 'toy.py', 'return n * 2', '__import__("time").sleep(3)\n    return n * 2')
UNSEEN = Mutant('unseen', 'toy.py', 'n + 1', 'n + 2')
BROKEN = Mutant('broken', 'toy.py', 'return n * 2', 'return n *')
CRASH = Mutant('crash', 'toy.py', 'n * 2', 'n * missing')
ONLY_SCRIPT = Mutant('only-script', 'toy.py', 'n * 2', '6 if n == 3 else 0')

# A whole run's report on the toy suite, byte for byte: a quick record leaves it as it was.
WHOLE_REPORT = """# Toy

Toy.

2 mutants: 1 killed, 1 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `check_toy.py` 2 tests.

## Survivors

| Mutant | File | Left to |
|---|---|---|
| `unseen` | `toy.py` | slice 0z |

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `wrong` | `toy.py` | killed | check_toy.py: `double`, `zero` |
"""

# What a quick record says of its run, when one mutant met its recorded tests alone and two the whole suite.
QUICK_PARAGRAPH = """
3 mutants: 2 killed, 1 survived.

A quick run wrote this record, each mutant in its own scratch copy.
1 met only the tests the previous record names for them, and one of
those failed: their rows say "(its recorded tests, run alone)" and name
only those that failed. The other 2 met the whole suite and stopped
at the first check that failed; there, a check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.
A quick record does not show that every test is failed by some mutant;
a whole run does.

Baseline: `check_toy.py` 2 tests.
"""


# What Emacs 30's batch ERT prints: a progress line per test, then a summary.
ERT_OUTPUT = """Running 3 tests (2026-11-30 00:00:00+0000, selector `t')
   passed  1/3  techo-x-one (0.000100 sec)
Test techo-x-two backtrace:
  signal(ert-test-failed (((should (equal 1 2)) :form (equal 1 2) :value nil)))
Test techo-x-two condition:
    (ert-test-failed
     ((should (equal 1 2)) :form (equal 1 2) :value nil))
   FAILED  2/3  techo-x-two (0.000200 sec) at check.el:9
Test techo-x-three condition:
    (void-function missing)
   FAILED  3/3  techo-x-three (0.000200 sec) at check.el:12

Ran 3 tests, 1 results as expected, 2 unexpected (2026-11-30 00:00:00+0000, 0.1 sec)

2 unexpected results:
   FAILED  techo-x-two
   FAILED  techo-x-three

"""


class OutputTests(unittest.TestCase):
    def test_ert_names_each_failing_test_once(self):
        result = read_output('ert', 'techo-x-', 1, ERT_OUTPUT)
        self.assertEqual((result.verdict, result.ran, result.failed, result.how),
                         ('fail', 3, ('two', 'three'), 'assertion'))

    def test_ert_error_only_is_marked(self):
        only_error = ERT_OUTPUT.replace('(ert-test-failed\n', '(wrong-type-argument\n')
        self.assertEqual(read_output('ert', 'techo-x-', 1, only_error).how, 'error')

    def test_ert_info_lines_hide_no_condition(self):
        # `ert-info` prints its text before the condition, over as many lines as it has.
        for info in ('    Info: one\n', '    Info: two\n          lines\n', '    Info: one\n    Info: more\n',
                     '    Info: a\n          \n          b\n'):
            told = ERT_OUTPUT.replace('condition:\n', 'condition:\n' + info)
            self.assertEqual(read_output('ert', 'techo-x-', 1, told).how, 'assertion')
            told = told.replace('(ert-test-failed\n', '(wrong-type-argument\n')
            self.assertEqual(read_output('ert', 'techo-x-', 1, told).how, 'error')


class RunnerTests(unittest.TestCase):
    def run_suite(self, mutants, expected=None, checks=None, argv=(), model=MODEL, error_kills=(), tree=None,
                  keep='report.md'):
        """Return (exit code, output) of the runner on the toy suite.
        TREE, when given, maps each file's path to its text instead.
        The text of KEEP, when it is there after the run, ends the output."""
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            tree = tree or {'toy.py': model, 'check_toy.py': TESTS, 'explore.py': SCRIPT}
            for name, text in tree.items():
                (root / name).parent.mkdir(parents=True, exist_ok=True)
                (root / name).write_text(text)
            suite = Suite('Toy', 'Toy.', tuple(tree),
                          checks or (Check('check_toy.py', 'unittest',
                                           (sys.executable, '-B', '{dir}/check_toy.py'), prefix='test_'),),
                          tuple(mutants), expected or {}, root, frozenset(error_kills))
            out = io.StringIO()
            code = 0
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
                try:
                    main(suite, ['--jobs', '1', *[a.replace('{root}', temp) for a in argv]])
                    report = root / keep
                    if report.exists():
                        out.write(report.read_text())
                except SystemExit as stop:
                    code = stop.code if isinstance(stop.code, int) else str(stop.code)
            return code, out.getvalue()

    def test_a_mutants_copy_is_removed_once_judged(self):
        # Kept till the run's end, 1,210 copies of a suite with its traces filled the
        # container's /tmp (slice M3a4).
        with tempfile.TemporaryDirectory() as temp, tempfile.TemporaryDirectory() as scratch:
            root = Path(temp)
            for name, text in {'toy.py': MODEL, 'check_toy.py': TESTS}.items():
                (root / name).write_text(text)
            suite = Suite('Toy', 'Toy.', ('toy.py', 'check_toy.py'),
                          (Check('check_toy.py', 'unittest', (sys.executable, '-B', '{dir}/check_toy.py'),
                                 prefix='test_'),),
                          (WRONG, UNSEEN), {}, root, frozenset())
            judged = [(mutant.name, judge(suite, mutant, {'check_toy.py': 2}, scratch)[0],
                       sorted(p.name for p in Path(scratch).iterdir()))
                      for mutant in (WRONG, UNSEEN)]
            self.assertEqual(judged, [('wrong', 'killed', []), ('unseen', 'survived', [])])

    def test_killed_mutant_passes_the_run(self):
        code, out = self.run_suite([WRONG])
        self.assertEqual(code, 0)
        self.assertIn('KILLED   wrong: check_toy.py: double, zero', out)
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
        self.assertEqual(code, 1)
        self.assertIn('FAILED crash: killed only by an error, not an assertion', out)

    def test_listed_error_kill_passes_and_is_marked(self):
        code, out = self.run_suite([CRASH], error_kills=['crash'])
        self.assertEqual(code, 0)
        self.assertIn('(error)', out)

    def test_timeout_is_not_evidence(self):
        checks = (Check('check_toy.py', 'unittest', (sys.executable, '-B', '{dir}/check_toy.py'),
                        prefix='test_', timeout=1),)
        code, _ = self.run_suite([SLOW], checks=checks)
        self.assertIn('slow: check_toy.py did not run as the baseline does', str(code))

    def test_failing_baseline_stops_the_run(self):
        code, _ = self.run_suite([WRONG], model=MODEL.replace('n * 2', 'n * 2 + 1'))
        self.assertIn('Baseline check_toy.py did not pass', str(code))

    def test_unknown_only_name_stops_the_run(self):
        code, _ = self.run_suite([WRONG], argv=['--only', 'wrnog'])
        self.assertIn('wrnog: no such mutant', str(code))

    def test_only_runs_the_named_mutant(self):
        code, out = self.run_suite([WRONG, UNSEEN], argv=['--only', 'wrong'])
        self.assertEqual(code, 0)
        self.assertNotIn('unseen', out)

    def test_test_that_no_mutant_fails_fails_the_run(self):
        code, out = self.run_suite([TRIPLE])
        self.assertEqual(code, 1)
        self.assertIn('FAILED check_toy.py: no mutant fails zero', out)

    def test_report_lists_the_summary_survivors_and_kills(self):
        code, out = self.run_suite([WRONG, UNSEEN], {'unseen': 'slice 0z'}, argv=['--report', '{root}/report.md'])
        self.assertEqual(code, 0)
        out = out[out.index('# Toy'):]      # the report alone, not what was printed
        self.assertIn('\n2 mutants: 1 killed, 1 survived.\n', out)
        self.assertIn('| `unseen` | `toy.py` | slice 0z |', out)
        self.assertIn('| `wrong` | `toy.py` | killed | check_toy.py: `double`, `zero` |', out)

    def test_whole_run_report_keeps_its_wording(self):
        code, out = self.run_suite([WRONG, UNSEEN], {'unseen': 'slice 0z'}, argv=['--report', '{root}/report.md'])
        self.assertEqual(code, 0)
        self.assertEqual(out[out.index('# Toy'):], WHOLE_REPORT)

    def test_only_writes_no_report(self):
        code, out = self.run_suite([WRONG, UNSEEN], argv=['--only', 'wrong', '--report', '{root}/report.md'])
        self.assertEqual(code, 0)
        self.assertNotIn('# Toy', out)
        code, out = self.quick([WRONG, UNSEEN], [('wrong', 'check_toy.py: `zero`')],
                               argv=['--only', 'wrong', '--report', '{root}/report.md'])
        self.assertEqual(code, 0)
        self.assertNotIn('# Toy', out)

    def test_wrong_prediction_fails_the_run(self):
        code, out = self.run_suite([Mutant('wrong', 'toy.py', 'n * 2', 'n * 3', ('zero',)), Mutant('w2', 'toy.py', 'n * 2', 'n * 3 + 1')])
        self.assertEqual(code, 1)
        self.assertIn("predicted ['zero'] would fail", out)

    def test_later_check_kills_what_the_first_misses(self):
        checks = (Check('check_toy.py', 'unittest', (sys.executable, '-B', '{dir}/check_toy.py'), prefix='test_'),
                  Check('explore.py', 'script', (sys.executable, '-B', '{dir}/explore.py')))
        code, out = self.run_suite([WRONG, ONLY_SCRIPT], checks=checks)
        self.assertEqual(code, 0)
        self.assertIn('KILLED   only-script: explore.py', out)

    def test_a_mutant_runs_against_its_named_checks_alone(self):
        checks = (Check('check_toy.py', 'unittest', (sys.executable, '-B', '{dir}/check_toy.py'), prefix='test_'),
                  Check('explore.py', 'script', (sys.executable, '-B', '{dir}/explore.py')))
        alone = Mutant('alone', 'toy.py', 'n * 2', 'n * 3 + 1', checks=('explore.py',))
        code, out = self.run_suite([WRONG, alone], checks=checks, argv=['--report', '{root}/report.md'])
        self.assertEqual(code, 0)
        self.assertIn('KILLED   alone: explore.py', out)
        self.assertIn('| `alone` | `toy.py` | killed | explore.py: `(assertion)` (run against explore.py alone) |', out)

    def test_unknown_check_name_stops_the_run(self):
        code, _ = self.run_suite([Mutant('lost', 'toy.py', 'n * 2', 'n * 3', checks=('nowhere.py',))])
        self.assertIn('lost: no check named nowhere.py', str(code))

    def test_script_error_is_not_evidence(self):
        checks = (Check('explore.py', 'script', (sys.executable, '-B', '{dir}/explore.py')),)
        code, _ = self.run_suite([CRASH], checks=checks)
        self.assertIn('crash: explore.py did not run as the baseline does', str(code))

    def quick(self, mutants, record, argv=(), **keys):
        """Run the toy suite with --quick on record.md, a record of these ROWS, and ARGV."""
        rows = ''.join(f'| `{name}` | `toy.py` | killed | {note} |\n' for name, note in record)
        tree = {'toy.py': MODEL, 'check_toy.py': TESTS, 'explore.py': SCRIPT, 'record.md': '## Killed\n\n' + rows}
        return self.run_suite(mutants, tree=tree, argv=['--quick', '{root}/record.md', *argv], **keys)

    def quick_record(self):
        """Return (exit code, record) of a quick run that writes its record over the one it read.
        The record it read names `triple`'s tests as a whole run wrote them; `wrong` is not in it,
        so meets the whole suite, as does `unseen`, a listed survivor. The record is '' when the
        run wrote none."""
        code, out = self.quick([TRIPLE, WRONG, UNSEEN], [('triple', 'check_toy.py: `double`, `zero` and 4 more')],
                               expected={'unseen': 'slice 0z'}, argv=['--report', '{root}/record.md'],
                               keep='record.md')
        return code, out[out.index('# Toy'):] if '# Toy' in out else ''

    def test_quick_with_a_report_writes_a_record_over_the_one_it_read(self):
        code, record = self.quick_record()
        self.assertEqual(code, 0)
        self.assertTrue(record.startswith('# Toy\n\nToy.\n'), record)

    def test_quick_record_marks_a_row_its_recorded_tests_killed_and_names_only_those_that_failed(self):
        _, record = self.quick_record()
        self.assertIn('| `triple` | `toy.py` | killed | check_toy.py: `double` (its recorded tests, run alone) |\n',
                      record)

    def test_quick_record_gives_a_mutant_that_met_the_whole_suite_a_whole_runs_row(self):
        _, record = self.quick_record()
        self.assertIn('| `wrong` | `toy.py` | killed | check_toy.py: `double`, `zero` |\n', record)
        self.assertIn('| `unseen` | `toy.py` | slice 0z |\n', record)

    def test_quick_record_keeps_the_summary_line(self):
        _, record = self.quick_record()
        self.assertIn('\n\n3 mutants: 2 killed, 1 survived.\n\n', record)

    def test_quick_record_says_what_each_mutant_met(self):
        _, record = self.quick_record()
        self.assertIn(QUICK_PARAGRAPH, record)

    def test_quick_record_serves_the_next_quick_run(self):
        _, record = self.quick_record()
        tree = {'toy.py': MODEL, 'check_toy.py': TESTS, 'explore.py': SCRIPT, 'record.md': record}
        code, out = self.run_suite([TRIPLE, WRONG, UNSEEN], {'unseen': 'slice 0z'}, tree=tree,
                                   argv=['--quick', '{root}/record.md'])
        self.assertEqual(code, 0)
        self.assertIn('KILLED   triple: check_toy.py: double (its recorded tests, run alone)\n', out)
        self.assertIn('2 met only the tests the record names for them; 1 met the whole suite.', out)

    def test_quick_record_names_only_the_recorded_tests_that_failed(self):
        # `-k test_zer` runs test_zero too, which fails; the record named `zer`, not `zero`.
        code, out = self.quick([WRONG], [('wrong', 'check_toy.py: `double`, `zer`')],
                               argv=['--report', '{root}/record.md'], keep='record.md')
        self.assertEqual(code, 0)
        self.assertIn('| `wrong` | `toy.py` | killed | check_toy.py: `double` (its recorded tests, run alone) |\n',
                      out)

    def test_quick_kills_by_the_recorded_test_run_alone(self):
        code, out = self.quick([WRONG], [('wrong', 'check_toy.py: `zero`')])
        self.assertEqual(code, 0)
        self.assertIn('KILLED   wrong: check_toy.py: zero (its recorded tests, run alone)', out)
        self.assertIn('1 mutants: 1 killed, 0 survived.', out)
        self.assertIn('1 met only the tests the record names for them; 0 met the whole suite.', out)

    def test_quick_sends_a_mutant_its_record_no_longer_kills_to_the_whole_suite(self):
        code, out = self.quick([TRIPLE], [('triple', 'check_toy.py: `zero`')])
        self.assertEqual(code, 0)
        self.assertIn('KILLED   triple: check_toy.py: double\n', out)
        self.assertIn('0 met only the tests the record names for them; 1 met the whole suite.', out)

    def test_quick_sends_a_mutant_the_record_does_not_name_to_the_whole_suite(self):
        code, out = self.quick([WRONG, UNSEEN], [('other', 'check_toy.py: `zero`')])
        self.assertEqual(code, 1)
        self.assertIn('KILLED   wrong: check_toy.py: double, zero\n', out)
        self.assertIn('FAILED unseen: survived the whole suite', out)

    def test_quick_does_not_take_a_recorded_test_that_is_gone(self):
        code, out = self.quick([WRONG], [('wrong', 'check_toy.py: `renamed`')])
        self.assertEqual(code, 0)
        self.assertIn('0 met only the tests the record names for them; 1 met the whole suite.', out)

    def test_quick_kills_only_by_a_test_the_record_names(self):
        # `-k test_zer` runs test_zero, which fails; the record did not name it.
        code, out = self.quick([WRONG], [('wrong', 'check_toy.py: `zer`')])
        self.assertEqual(code, 0)
        self.assertIn('0 met only the tests the record names for them; 1 met the whole suite.', out)

    def test_quick_takes_the_recorded_check_only_when_the_mutant_runs_against_it(self):
        checks = (Check('check_toy.py', 'unittest', (sys.executable, '-B', '{dir}/check_toy.py'), prefix='test_'),
                  Check('explore.py', 'script', (sys.executable, '-B', '{dir}/explore.py')))
        alone = Mutant('alone', 'toy.py', 'n * 2', 'n * 3 + 1', checks=('explore.py',))
        code, out = self.quick([alone], [('alone', 'check_toy.py: `zero`')], checks=checks)
        self.assertEqual(code, 0)
        self.assertIn('KILLED   alone: explore.py: (assertion)\n', out)

    def test_quick_does_not_ask_that_every_test_be_failed(self):
        code, out = self.quick([TRIPLE], [('triple', 'check_toy.py: `double`')])
        self.assertEqual(code, 0)
        self.assertNotIn('no mutant fails', out)

    def test_quick_skips_a_prediction_it_did_not_run(self):
        code, out = self.quick([WRONG], [('wrong', 'check_toy.py: `zero`')])
        self.assertNotIn('predicted', out)

    def test_quick_still_marks_a_kill_by_error(self):
        code, out = self.quick([CRASH], [('crash', 'check_toy.py: `double`')])
        self.assertEqual(code, 1)
        self.assertIn('crash: killed only by an error, not an assertion', out)
        self.assertIn('0 met only the tests the record names for them; 1 met the whole suite.', out)

    def test_quick_takes_a_listed_kill_by_error(self):
        code, out = self.quick([CRASH], [('crash', 'check_toy.py: `double`')], error_kills=('crash',))
        self.assertEqual(code, 0)
        self.assertIn('1 met only the tests the record names for them; 0 met the whole suite.', out)

    def test_a_record_gives_each_killed_mutant_its_check_and_named_tests(self):
        with tempfile.TemporaryDirectory() as temp:
            record = Path(temp) / 'r.md'
            record.write_text('| `gone` | `a.el` | slice 0z |\n'
                              '| `one` | `a.el` | killed | shell-ert: `x-a`, `x-b`, `x-c` and 4 more |\n'
                              '| `two` | `a.el` | killed (error) | ert: `y` (run against ert alone) |\n'
                              '| `three` | `a.py` | killed | explore.py: `(assertion)` |\n')
            self.assertEqual(read_record(record), {'one': ('shell-ert', ('x-a', 'x-b', 'x-c')), 'two': ('ert', ('y',)),
                                                   'three': ('explore.py', ('(assertion)',))})

    def test_ert_runs_a_chosen_few_by_name(self):
        ert = Check('ert', 'ert', ('emacs', '--batch', '-l', 't.el', '-f', 'ert-run-tests-batch-and-exit'), prefix='techo-')
        self.assertEqual(selected(ert, ('a-b', 'c')).argv,
                         ('emacs', '--batch', '-l', 't.el', '--eval', "(ert-run-tests-batch-and-exit '(member techo-a-b techo-c))"))
        self.assertIsNone(selected(ert, ('a) (kill-emacs',)))
        self.assertIsNone(selected(ert, ()))
        self.assertIsNone(selected(Check('ert', 'ert', ('emacs', '--batch'), prefix='techo-'), ('a',)))
        self.assertIsNone(selected(Check('explore.py', 'script', ('python3', 'explore.py')), ('(assertion)',)))

    def test_stale_site_stops_the_run(self):
        code, _ = self.run_suite([Mutant('gone', 'toy.py', 'n * 4', 'n')])
        self.assertIn('expected one mutation site in toy.py, found 0', str(code))

    def test_unknown_expected_survivor_stops_the_run(self):
        code, _ = self.run_suite([WRONG], {'nobody': 'slice 0z'})
        self.assertIn('an expected survivor that is not a mutant', str(code))

    def test_files_in_subdirectories_keep_their_place(self):
        # A suite may span directories, as the machines' does (the package at the root, its tests
        # under test/): each scratch copy keeps every file where it was, and a mutant there applies.
        tree = {'lib/toy.py': MODEL, 'check_toy.py': "import sys\nsys.path.insert(0, 'lib')\n" + TESTS}
        deep = Mutant('deep', 'lib/toy.py', 'n * 2', 'n * 3 + 1', ('double', 'zero'))
        try:
            code, out = self.run_suite([deep], tree=tree)
        except FileNotFoundError as missing:
            self.fail(f'a file in a subdirectory was not copied: {missing}')
        self.assertEqual(code, 0)
        self.assertIn('KILLED   deep: check_toy.py: double, zero', out)


if __name__ == '__main__':
    unittest.main()
