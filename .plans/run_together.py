"""Run checks side by side. Python 3.10+.

  python3 -B run_together.py [--jobs N] 'SCRIPT [ARG ...]' ...

Each argument is one check: a script beside this file and its arguments.
A check's output is printed whole when it ends, under a line naming it and
its seconds, so two checks' lines never mix. Every check runs to its end;
the exit status is 1 when any failed, and the last lines name which.
"""

import argparse
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import shlex
import subprocess
import sys
import time

HERE = Path(__file__).resolve().parent


def jobs_default():
    """TECHO_JOBS, or two cores in three, at most 12 and at least 1."""
    if os.environ.get('TECHO_JOBS'):
        return max(1, int(os.environ['TECHO_JOBS']))
    return max(1, min(12, (os.cpu_count() or 1) * 2 // 3))


def run_one(check, here):
    script, *rest = shlex.split(check)
    start = time.monotonic()
    done = subprocess.run([sys.executable, '-B', str(here / script), *rest], stdin=subprocess.DEVNULL,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                          errors='replace')
    return check, done.returncode, time.monotonic() - start, done.stdout


def run(checks, jobs, here=None, out=None):
    """Run CHECKS, at most JOBS at once; return the ones that failed."""
    here, out = here or HERE, out or sys.stdout
    failed = []
    with ThreadPoolExecutor(jobs) as pool:
        for check, status, seconds, text in pool.map(lambda c: run_one(c, here), checks):
            verdict = 'ok' if status == 0 else f'FAILED, exit {status}'
            out.write(f'== {check}: {verdict}, {seconds:.0f} s\n{text}')
            if text and not text.endswith('\n'):
                out.write('\n')
            out.flush()
            if status != 0:
                failed.append(check)
    return failed


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--jobs', type=int, default=jobs_default())
    parser.add_argument('checks', nargs='+')
    args = parser.parse_args(argv)
    failed = run(args.checks, max(1, args.jobs))
    for check in failed:
        print(f'run_together: {check} failed', file=sys.stderr)
    return 1 if failed else 0


if __name__ == '__main__':
    raise SystemExit(main())
