"""Specs for model_output.py: a kept output is reused only while it is true."""

from pathlib import Path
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

    def test_a_changed_source_runs_the_model_again(self):
        model_output.run('toy.py', self.here, echo=False)
        (self.here / 'helper.py').write_text('X = 1\n')
        self.assertIsNone(model_output.reuse('toy.py', self.here))
        self.assertEqual(model_output.output('toy.py', self.here), '2 states\n')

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
            "from pathlib import Path\nPath(__file__).with_name('late.py').write_text('Y = 2\\n')\nprint('3 states')\n")
        self.assertEqual(model_output.run('slow.py', self.here, echo=False), '3 states\n')
        self.assertIsNone(model_output.reuse('slow.py', self.here))

    def test_a_kept_output_edited_by_hand_is_still_tied_to_its_sources(self):
        model_output.run('toy.py', self.here, echo=False)
        (self.here / '.model-output' / 'toy.py.hash').write_text('0' * 64)
        self.assertIsNone(model_output.reuse('toy.py', self.here))


if __name__ == '__main__':
    unittest.main()
