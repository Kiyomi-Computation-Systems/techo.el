"""Specifications for run_together.py. Python 3.10+."""

import io
from pathlib import Path
import tempfile
import time

import run_together


def scripts(directory, **bodies):
    for name, body in bodies.items():
        (Path(directory) / (name + '.py')).write_text(body)


def spec_a_failure_fails_and_the_rest_still_run():
    with tempfile.TemporaryDirectory() as d:
        scripts(d, good='print("fine")', bad='import sys; print("broke"); sys.exit(3)',
                late='print("late ran")')
        out = io.StringIO()
        failed = run_together.run(['good.py', 'bad.py', 'late.py'], 1, here=Path(d), out=out)
        assert failed == ['bad.py'], failed
        assert 'late ran' in out.getvalue() and 'FAILED, exit 3' in out.getvalue(), out.getvalue()


def spec_all_passing_fails_nothing():
    with tempfile.TemporaryDirectory() as d:
        scripts(d, a='print(1)', b='print(2)')
        assert run_together.run(['a.py', 'b.py'], 2, here=Path(d), out=io.StringIO()) == []


def spec_output_is_whole_and_in_the_order_given():
    with tempfile.TemporaryDirectory() as d:
        scripts(d, slow='import time\nprint("s1", flush=True)\ntime.sleep(0.5)\nprint("s2")',
                fast='print("f1")\nprint("f2")')
        out = io.StringIO()
        run_together.run(['slow.py', 'fast.py'], 2, here=Path(d), out=out)
        lines = [l for l in out.getvalue().splitlines() if not l.startswith('==')]
        assert lines == ['s1', 's2', 'f1', 'f2'], lines


def spec_checks_run_at_once_up_to_the_job_count():
    with tempfile.TemporaryDirectory() as d:
        scripts(d, nap='import time; time.sleep(1)')
        start = time.monotonic()
        run_together.run(['nap.py'] * 3, 3, here=Path(d), out=io.StringIO())
        together = time.monotonic() - start
        assert together < 2.5, together
        start = time.monotonic()
        run_together.run(['nap.py'] * 2, 1, here=Path(d), out=io.StringIO())
        assert time.monotonic() - start >= 2, 'one job ran two checks at once'


def spec_arguments_and_stderr_reach_the_check():
    with tempfile.TemporaryDirectory() as d:
        scripts(d, echo='import sys; print(sys.argv[1:]); print("err", file=sys.stderr)')
        out = io.StringIO()
        run_together.run(['echo.py one "two words"'], 1, here=Path(d), out=out)
        assert "['one', 'two words']" in out.getvalue() and 'err' in out.getvalue(), out.getvalue()


def spec_main_exits_one_on_a_failure():
    with tempfile.TemporaryDirectory() as d:
        scripts(d, bad='raise SystemExit(1)')
        run_together.HERE, kept = Path(d), run_together.HERE
        try:
            scripts(d, good='pass')
            assert run_together.main(['--jobs', '1', 'good.py', 'bad.py']) == 1
            assert run_together.main(['--jobs', '1', 'good.py']) == 0
        finally:
            run_together.HERE = kept


if __name__ == '__main__':
    specs = [v for k, v in sorted(globals().items()) if k.startswith('spec_')]
    for spec in specs:
        spec()
    print(f'check-run-together: {len(specs)} specifications pass.')
