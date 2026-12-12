"""Specs for model_output.py: a kept output is reused only while it is true."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest

import model_output

TOY = "from pathlib import Path\np = Path(__file__).with_name('runs.txt')\nn = int(p.read_text()) + 1 if p.exists() else 1\np.write_text(str(n))\nprint(f'{n} states')\n"


class ModelOutputTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.here = Path(self.tmp.name)
        (self.here / 'toy.py').write_text(TOY)
        self.addCleanup(self.tmp.cleanup)

    def runs(self):
        return int((self.here / 'runs.txt').read_text())

    def test_a_kept_output_is_reused_without_running_the_model(self):
        first = model_output.run('toy.py', self.here, echo=False)
        self.assertEqual(model_output.output('toy.py', self.here), first)
        self.assertEqual(self.runs(), 1)

    def test_nothing_kept_runs_the_model(self):
        self.assertEqual(model_output.output('toy.py', self.here), '1 states\n')
        self.assertEqual(self.runs(), 1)

    def test_a_changed_source_the_model_names_runs_it_again(self):
        # By an import, by a file name, and at one remove.
        (self.here / 'helper.py').write_text('import deeper\nX = 1\n')
        (self.here / 'deeper.py').write_text('Y = 1\n')
        (self.here / 'check-other.py').write_text('Z = 1\n')
        (self.here / 'toy.py').write_text(TOY + 'import helper\nNAME = "check-other.py"\n')
        for runs, name in enumerate(('helper.py', 'deeper.py', 'check-other.py'), 2):
            model_output.run('toy.py', self.here, echo=False)
            with (self.here / name).open('a') as file:
                file.write('# edited\n')
            self.assertIsNone(model_output.reuse('toy.py', self.here), name)
            self.assertEqual(model_output.output('toy.py', self.here), f'{2 * runs - 2} states\n')

    def test_a_changed_source_the_model_does_not_name_keeps_the_output(self):
        (self.here / 'check-records.py').write_text('import toy\n')
        model_output.run('toy.py', self.here, echo=False)
        (self.here / 'check-records.py').write_text('import toy\nRULES = 2\n')
        (self.here / 'machine_traces.py').write_text('new = True\n')
        self.assertEqual(model_output.output('toy.py', self.here), '1 states\n')
        self.assertEqual(self.runs(), 1)

    def test_a_changed_list_of_mutants_keeps_the_output(self):
        model_output.run('toy.py', self.here, echo=False)
        for name in ('check-shell-mutations.py', 'check-e2e-breakages.py'):
            (self.here / name).write_text('MUTANTS = [1]\n')
        self.assertEqual(model_output.output('toy.py', self.here), '1 states\n')
        self.assertEqual(self.runs(), 1)

    def test_only_the_lists_are_left_out(self):
        for name in ('check-shell-mutations.py', 'check-e2e-breakages.py'):
            self.assertTrue(model_output.list_p(name), name)
        for name in ('mutation_runner.py', 'check-mutation-runner.py', 'tag_model.py',
                     'check-e2e-breakages-model.py', 'check-feed.py'):
            self.assertFalse(model_output.list_p(name), name)

    def test_no_model_reads_a_list(self):
        # A model that read a list would go stale unseen. The models are the
        # ones `make check-models` keeps, and the modules they load.
        makefile = (model_output.HERE.parent / 'Makefile').read_text()
        models = set(re.findall(r"'model_output\.py (\S+\.py)'", makefile))
        self.assertGreaterEqual(len(models), 7)
        sources = [model_output.HERE / name for name in models]
        sources += model_output.HERE.glob('*_model.py')
        for path in sources:
            text = path.read_text()
            for word in ('mutations', 'breakages', 'glob(', 'listdir', 'iterdir'):
                self.assertNotIn(word, text, f'{path.name} mentions {word}')

    def test_a_changed_model_runs_again(self):
        model_output.run('toy.py', self.here, echo=False)
        (self.here / 'toy.py').write_text(TOY + '# edited\n')
        self.assertEqual(model_output.output('toy.py', self.here), '2 states\n')

    def test_a_failing_model_keeps_nothing_and_raises(self):
        (self.here / 'bad.py').write_text("print('9 states')\nraise SystemExit(3)\n")
        with self.assertRaises(subprocess.CalledProcessError):
            model_output.run('bad.py', self.here, echo=False)
        self.assertIsNone(model_output.reuse('bad.py', self.here))

    def test_a_source_edited_during_the_run_is_not_reused(self):
        (self.here / 'slow.py').write_text(
            "from pathlib import Path\nimport late\n"
            "Path(__file__).with_name('late.py').write_text('Y = 2\\n')\nprint('3 states')\n")
        (self.here / 'late.py').write_text('Y = 1\n')
        self.assertEqual(model_output.run('slow.py', self.here, echo=False), '3 states\n')
        self.assertIsNone(model_output.reuse('slow.py', self.here))

    def test_a_kept_output_edited_by_hand_is_still_tied_to_its_sources(self):
        model_output.run('toy.py', self.here, echo=False)
        (self.here / '.model-output' / 'toy.py.hash').write_text('0' * 64)
        self.assertIsNone(model_output.reuse('toy.py', self.here))


if __name__ == '__main__':
    unittest.main()
