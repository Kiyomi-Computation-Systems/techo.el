"""Specs for check-records.py's coverage rule: each way its table can go wrong fails."""

import importlib.util
from pathlib import Path
import unittest

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('check_records', HERE / 'check-records.py')
records = importlib.util.module_from_spec(spec)
spec.loader.exec_module(records)

PLAN = """## Where each kind and command lands

| Kind | Slice |
|---|---|
| Note | 0k; merge in M2 |

| Command or action | Slice |
|---|---|
| `toy-trash`, `toy-purge` | M3e |
| `toy-tags` | M4a |
| `toy-ids` | M4b |
| `toy-status` | M4c |
| `toy-scan` | M5a |

## M3, the queue

### Exit coverage

| Row | Part | Calls | Phase |
|---|---|---|---|
| Note | made | `save-buffer` | `techo-e2e-make` |
| `toy-trash`, `toy-purge` | `toy-trash` | `toy-trash` | `techo-e2e-away` |
| `toy-trash`, `toy-purge` | `toy-purge` | `toy-purge` | `techo-e2e-purge` |
| `toy-tags` |  | `toy-tags` | `techo-e2e-tags` |
| `toy-ids` |  | `toy-ids` | `techo-e2e-tags` |
| `toy-status` |  | `toy-status` | `techo-e2e-tags` |
| `toy-status` | its marks |  | ERT: `toy-test-marks`, `toy-test-faces` |

## M4
"""

E2E = """(defun techo-e2e-save ()
  (save-buffer))

(defun techo-e2e-make ()
  "Makes a Note; (toy-purge) is only named here."
  ;; (toy-purge) is only named here too.
  (insert ?\\" ?\\;) (techo-e2e-save))

(defun techo-e2e-away ()
  (mapc #'toy-trash files))

(defun techo-e2e-purge ()
  (toy-purge file))

(defun techo-e2e-tags ()
  (toy-tags "a")
  (toy-ids)
  (toy-status))

(defun techo-e2e-kills-away ()
  (toy-trash file))

(defun techo-e2e-run ()
  (techo-e2e-make)
  (techo-e2e-away)
  (techo-e2e-purge)
  (techo-e2e-tags))
"""


SPECS = {'toy-test-marks', 'toy-test-faces'}


class CoverageTests(unittest.TestCase):
    def failures(self, plan=PLAN, e2e=E2E):
        records.failures.clear()
        self.addCleanup(records.failures.clear)
        records.rule_coverage(plan, e2e, SPECS)
        return list(records.failures)

    def assert_one(self, words, old, new, e2e=E2E):
        self.assertIn(old, PLAN)
        got = self.failures(PLAN.replace(old, new), e2e)
        self.assertEqual(len(got), 1, got)
        self.assertIn(words, got[0])

    def test_a_true_table_passes(self):
        self.assertEqual(self.failures(), [])

    def test_an_open_line_fails(self):
        self.assert_one('is open: no phase drives it', '| `toy-purge` | `techo-e2e-purge` |', '| `toy-purge` | **open** |')

    def test_a_phase_that_does_not_exist_fails(self):
        self.assert_one('techo-e2e-mke is no function', '`techo-e2e-make`', '`techo-e2e-mke`')

    def test_a_phase_the_round_trip_never_reaches_fails(self):
        self.assert_one('not reached from techo-e2e-run', '`techo-e2e-away`', '`techo-e2e-kills-away`')

    def test_a_line_naming_no_phase_fails(self):
        self.assert_one('names no phase', '| `techo-e2e-make` |', '| the first |')

    def test_a_row_with_no_line_fails(self):
        self.assert_one('"Note" has no line', '| Note | made | `save-buffer` | `techo-e2e-make` |\n', '')

    def test_a_command_of_a_row_with_no_line_fails(self):
        self.assert_one('no line for `toy-purge`',
                        '| `toy-trash`, `toy-purge` | `toy-purge` | `toy-purge` | `techo-e2e-purge` |\n', '')

    def test_a_line_for_no_row_fails(self):
        self.assert_one('"Notes" is no row', '| Note | made |', '| Note | made | `save-buffer` | '
                        '`techo-e2e-make` |\n| Notes | made |')

    def test_a_row_of_a_later_milestone_needs_no_line(self):
        self.assertFalse([f for f in self.failures() if 'toy-scan' in f])
        self.assert_one('"`toy-scan`" has no line', '| M5a |', '| M3e |')

    def test_a_row_of_m4a_with_no_line_fails(self):
        # M4a's rows joined the table at its own exit (T10).
        self.assert_one('"`toy-tags`" has no line', '| `toy-tags` |  | `toy-tags` | `techo-e2e-tags` |\n', '')

    def test_a_row_of_m4b_or_m4c_with_no_line_fails(self):
        # They joined at M4c's exit; a line by ERT alone is no phase.
        for name in 'toy-ids', 'toy-status':
            self.assert_one(f'"`{name}`" has no line', f'| `{name}` |  | `{name}` | `techo-e2e-tags` |\n', '')

    def test_a_line_for_a_row_of_m5_is_rejected(self):
        # It joins at its own exit.
        self.assert_one('"`toy-scan`" is no row placed', '| `toy-tags` |  |',
                        '| `toy-scan` |  | `toy-tags` | `techo-e2e-tags` |\n| `toy-tags` |  |')

    def test_a_line_by_ert_naming_no_spec_fails(self):
        self.assert_one('toy-test-fces is no ert-deftest', '`toy-test-faces`', '`toy-test-fces`')

    def test_a_line_by_ert_names_its_specs_in_ticks(self):
        self.assert_one('names no phase', 'ERT: `toy-test-marks`, `toy-test-faces`', 'ERT: the marks')

    def test_a_command_held_by_ert_alone_fails(self):
        self.assert_one('no line for `toy-purge`', '| `toy-purge` | `techo-e2e-purge` |',
                        '| `toy-purge` | ERT: `toy-test-marks` |')

    def test_a_command_its_phase_never_calls_fails(self):
        # In techo-e2e-make's docstring and comment only.
        self.assert_one('techo-e2e-make never calls toy-purge', '| `save-buffer` |', '| `toy-purge` |')

    def test_a_line_naming_no_call_fails(self):
        self.assert_one('names no call', '| `save-buffer` |', '| |')

    def test_a_missing_table_fails(self):
        self.assert_one('no "### Exit coverage" table', '### Exit coverage', '### Coverage')


if __name__ == '__main__':
    unittest.main()
