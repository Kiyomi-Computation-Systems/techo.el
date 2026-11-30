"""One mutation runner for every suite under .plans. Python 3.10+.

Each mutant is one text replacement in a scratch copy, run against the
whole suite, not against a test chosen to catch it. A mutant is:

  killed    a check fails with the same number of tests run as the baseline
  survived  every check passes
  invalid   a check does not load or run (syntax, import, a different test
            count): that is no evidence, and the run stops

A suite lists the survivors it expects, each with the slice that will kill
it. The run fails on a survivor that is not listed, and on a listed one
that is now killed, so the list cannot go stale either way.
"""

import argparse
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parent


@dataclass(frozen=True)
class Mutant:
    name: str
    file: str
    old: str
    new: str
    # Tests the author predicts will fail, without their prefix. Checked
    # when given; a mutant written blind gives none.
    tests: tuple = ()


@dataclass(frozen=True)
class Check:
    """One command of a suite. KIND says how to read its output:
    `ert` and `unittest` name their failing tests; `script` is a model
    that passes or dies on an assertion."""
    name: str
    kind: str
    argv: tuple          # '{dir}' is the scratch directory
    prefix: str = ''     # stripped from test names
    timeout: int = 120


@dataclass(frozen=True)
class Suite:
    title: str
    intro: str
    files: tuple
    checks: tuple        # fastest first: a mutant stops at its first kill
    mutants: tuple
    expected_survivors: dict = field(default_factory=dict)
    root: Path = ROOT


@dataclass(frozen=True)
class Result:
    verdict: str         # pass, fail, invalid
    ran: int | None = None
    failed: tuple = ()   # test names, without prefix
    how: str = ''        # assertion, error, timeout
    output: str = ''


def run_check(check, directory):
    argv = [part.replace('{dir}', str(directory)) for part in check.argv]
    try:
        done = subprocess.run(argv, cwd=directory, capture_output=True, text=True,
                              timeout=check.timeout, stdin=subprocess.DEVNULL,
                              env=dict(os.environ, PYTHONDONTWRITEBYTECODE='1'))
    except subprocess.TimeoutExpired:
        return Result('fail', how='timeout', failed=('(timeout)',))
    output = done.stdout + done.stderr
    if check.kind == 'script':
        if done.returncode == 0:
            return Result('pass', output=output)
        if 'AssertionError' in output:
            return Result('fail', how='assertion', failed=('(assertion)',), output=output)
        return Result('invalid', output=output)
    ran = re.search(r'^Ran (\d+) tests?', output, re.M)
    if not ran:
        return Result('invalid', output=output)
    count = int(ran.group(1))
    if check.kind == 'ert':
        names = re.findall(r'^\s+FAILED\s+(\S+)', output, re.M)
        conditions = dict(re.findall(r'^Test (\S+) condition:\n\s+\((\S+)', output, re.M))
        asserted = any(conditions.get(name) == 'ert-test-failed' for name in names)
    else:
        found = re.findall(r'^(FAIL|ERROR): (\w+)', output, re.M)
        names = list(dict.fromkeys(name for _, name in found))
        asserted = any(kind == 'FAIL' for kind, _ in found)
    names = tuple(name.removeprefix(check.prefix) for name in names)
    if done.returncode == 0:
        return Result('pass', count, output=output)
    if not names:
        return Result('invalid', count, output=output)
    return Result('fail', count, names, 'assertion' if asserted else 'error', output)


def copy_suite(suite, directory):
    for name in suite.files:
        shutil.copy2(suite.root / name, directory / name)


def judge(suite, mutant, baseline, scratch):
    """Return (verdict, check name, Result) for MUTANT in its own copy."""
    directory = Path(scratch) / mutant.name
    directory.mkdir()
    copy_suite(suite, directory)
    target = directory / mutant.file
    target.write_text(target.read_text().replace(mutant.old, mutant.new, 1))
    for check in suite.checks:
        result = run_check(check, directory)
        if result.verdict == 'invalid' or (result.ran is not None and result.ran != baseline[check.name]):
            return 'invalid', check.name, result
        if result.verdict == 'fail':
            return 'killed', check.name, result
    return 'survived', '', Result('pass')


def main(suite, argv=None):
    parser = argparse.ArgumentParser(description=suite.title)
    parser.add_argument('--report', type=Path)
    parser.add_argument('--jobs', type=int, default=min(4, os.cpu_count() or 1))
    parser.add_argument('--only', action='append', help='run only this mutant; repeatable')
    args = parser.parse_args(argv)
    if not __debug__:
        raise SystemExit('Run without -O so model assertions are enabled.')

    names = [m.name for m in suite.mutants]
    if len(set(names)) != len(names):
        raise SystemExit('Two mutants share a name.')
    for name in suite.expected_survivors:
        if name not in names:
            raise SystemExit(f'{name}: an expected survivor that is not a mutant')
    for mutant in suite.mutants:
        sites = (suite.root / mutant.file).read_text().count(mutant.old)
        if sites != 1:
            raise SystemExit(f'{mutant.name}: expected one mutation site in {mutant.file}, found {sites}')
        if mutant.old == mutant.new:
            raise SystemExit(f'{mutant.name}: the replacement changes nothing')
    mutants = [m for m in suite.mutants if not args.only or m.name in args.only]

    with tempfile.TemporaryDirectory(prefix='techo-mutations-') as scratch:
        pristine = Path(scratch) / '.baseline'
        pristine.mkdir()
        copy_suite(suite, pristine)
        baseline = {}
        for check in suite.checks:
            result = run_check(check, pristine)
            if result.verdict != 'pass':
                raise SystemExit(f'Baseline {check.name} did not pass:\n{result.output}')
            baseline[check.name] = result.ran
        with ThreadPoolExecutor(args.jobs) as pool:
            outcomes = list(pool.map(lambda m: judge(suite, m, baseline, scratch), mutants))

    rows, problems, killers = [], [], {}
    for mutant, (verdict, check, result) in zip(mutants, outcomes):
        expected = mutant.name in suite.expected_survivors
        if verdict == 'invalid':
            raise SystemExit(f'{mutant.name}: {check} did not run as the baseline does; '
                             f'that is not evidence:\n{result.output[-2000:]}')
        if verdict == 'killed':
            for test in result.failed:
                killers.setdefault((check, test), []).append(mutant.name)
            missing = set(mutant.tests) - set(result.failed)
            if missing:
                problems.append(f'{mutant.name}: predicted {sorted(missing)} would fail; '
                                f'{check} failed {list(result.failed)}')
            if expected:
                problems.append(f'{mutant.name}: listed as an expected survivor, but {check} kills it')
            shown = ', '.join(f'`{t}`' for t in result.failed[:3])
            more = f' and {len(result.failed) - 3} more' if len(result.failed) > 3 else ''
            how = '' if result.how == 'assertion' else f' ({result.how})'
            rows.append((mutant, 'killed' + how, f'{check}: {shown}{more}'))
            print(f'KILLED   {mutant.name}: {check}: {", ".join(result.failed[:3])}{more}{how}', flush=True)
        else:
            if not expected:
                problems.append(f'{mutant.name}: survived the whole suite')
            reason = suite.expected_survivors.get(mutant.name, 'not expected')
            rows.append((mutant, 'survived', reason))
            print(f'SURVIVED {mutant.name}: {reason}', flush=True)

    killed = sum(verdict.startswith('killed') for _, verdict, _ in rows)
    weak = sum(verdict.startswith('killed (') for _, verdict, _ in rows)
    survived = len(rows) - killed
    summary = (f'{len(rows)} mutants: {killed} killed, {survived} survived'
               + (f'; {weak} killed only by an error or a timeout, not an assertion' if weak else '') + '.')
    if args.report and not args.only:
        lines = [f'# {suite.title}', '', suite.intro, '', summary, '',
                 'Every mutant ran in its own scratch copy against the whole suite, and',
                 'stopped at the first check that failed. A check that did not load, or ran',
                 'a different number of tests from the baseline, would have stopped the run.',
                 '', 'Baseline: ' + '; '.join(
                     f'`{c.name}` ' + (f'{baseline[c.name]} tests' if baseline[c.name] is not None else 'passes')
                     for c in suite.checks) + '.', '']
        if survived:
            lines += ['## Survivors', '', '| Mutant | File | Left to |', '|---|---|---|']
            lines += [f'| `{m.name}` | `{m.file}` | {note} |' for m, v, note in rows if v == 'survived']
            lines += ['']
        lines += ['## Killed', '', '| Mutant | File | Verdict | First failing check and tests |', '|---|---|---|---|']
        lines += [f'| `{m.name}` | `{m.file}` | {v} | {note} |' for m, v, note in rows if v != 'survived']
        args.report.write_text('\n'.join(lines) + '\n')
    print(summary)
    if problems:
        for problem in problems:
            print(f'FAILED {problem}', file=sys.stderr)
        raise SystemExit(1)
