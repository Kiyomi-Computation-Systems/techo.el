"""One mutation runner for every suite under .plans. Python 3.10+.

Each mutant is one text replacement in a scratch copy, run against the
whole suite, not against a test chosen to catch it. A mutant is:

  killed    a check fails with the same number of tests run as the baseline
  survived  every check passes
  invalid   a check does not load or run (syntax, import, a timeout, a
            different test count): that is no evidence, and the run stops

A kill by an error alone, with no assertion failing, fails the run unless
the suite lists the mutant in `error_kills`: an error is often the test
harness, not the behaviour. A full run also fails when a named test is
failed by no mutant: nothing has shown that test can fail.

A suite lists the survivors it expects, each with the slice that will kill
it. The run fails on a survivor that is not listed, and on a listed one
that is now killed, so the list cannot go stale either way.

`--quick RECORD` is the short run, for a slice: each mutant first meets
only the tests RECORD, a report an earlier run wrote, names as failing
for it. One of those failing an assertion is a kill (an error is too, for
a mutant in `error_kills`). Anything else (the tests pass, only error, do
not load, are gone, or the record does not name the mutant, as for a new
one) sends the mutant to the whole suite as above, so a quick run never
calls a mutant survived, or killed, on less than a whole run would. It
does not ask that every test be failed by some mutant: it does not learn
every test a mutant fails.

With `--report`, a quick run writes a quick record, which may replace
RECORD itself: RECORD is read whole first. A mutant its recorded tests
killed gets a row naming those of them that failed now, marked "(its
recorded tests, run alone)", which the next quick run reads as any other
row; a mutant that met the whole suite gets a whole run's row. Its
paragraph counts which met which, and says that only a whole run shows
every test failed by some mutant. With `--only`, no run writes a report.
"""

import argparse
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field, replace
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parent
# Ends the row, and the printed line, of a mutant its recorded tests killed in a quick run.
RUN_ALONE = ' (its recorded tests, run alone)'


@dataclass(frozen=True)
class Mutant:
    name: str
    file: str
    old: str
    new: str
    # Tests the author predicts will fail, without their prefix. Checked
    # when given; a mutant written blind gives none.
    tests: tuple = ()
    # The checks it runs against, by name, when not the whole suite: to show
    # that one check alone kills it. Empty is the whole suite.
    checks: tuple = ()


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
    error_kills: frozenset = frozenset()
    # At most this many mutants at once, when not 0: for a suite whose
    # checks each take gigabytes.
    max_jobs: int = 0


@dataclass(frozen=True)
class Result:
    verdict: str         # pass, fail, invalid
    ran: int | None = None
    failed: tuple = ()   # test names, without prefix
    how: str = ''        # assertion, error
    output: str = ''
    passed: tuple = ()   # test names, when the check names them


def run_check(check, directory, verbose=False):
    """Run CHECK in DIRECTORY. VERBOSE makes unittest name the tests that pass."""
    argv = [part.replace('{dir}', str(directory)) for part in check.argv]
    if verbose and check.kind == 'unittest':
        argv.append('-v')
    try:
        done = subprocess.run(argv, cwd=directory, capture_output=True, text=True,
                              errors='replace', timeout=check.timeout, stdin=subprocess.DEVNULL,
                              env=dict(os.environ, PYTHONDONTWRITEBYTECODE='1'))
    except subprocess.TimeoutExpired:
        return Result('invalid', output=f'timed out after {check.timeout} seconds')
    return read_output(check.kind, check.prefix, done.returncode, done.stdout + done.stderr)


def read_output(kind, prefix, returncode, output):
    """Judge one finished check from its exit code and what it printed."""
    if kind == 'script':
        if returncode == 0:
            return Result('pass', output=output)
        if 'AssertionError' in output:
            return Result('fail', how='assertion', failed=('(assertion)',), output=output)
        return Result('invalid', output=output)
    ran = re.search(r'^Ran (\d+) tests?', output, re.M)
    if not ran:
        return Result('invalid', output=output)
    count = int(ran.group(1))
    if kind == 'ert':
        # A progress line reads `FAILED  2/3  name`; the summary, `FAILED  name`.
        names = list(dict.fromkeys(re.findall(r'^\s+FAILED\s+(?:\d+/\d+\s+)?(\S+)', output, re.M)))
        conditions = dict(re.findall(r'^Test (\S+) condition:\n(?:\s+Info: .*\n(?:(?!\s+\()\s+.*\n)*)*\s+\((\S+)', output, re.M))
        asserted = any(conditions.get(name) == 'ert-test-failed' for name in names)
        passed = re.findall(r'^\s+passed\s+\d+/\d+\s+(\S+)', output, re.M)
    else:
        passed = re.findall(r'^(\w+) \(.*\) \.\.\. ok$', output, re.M)
        found = re.findall(r'^(FAIL|ERROR): (\w+)', output, re.M)
        names = list(dict.fromkeys(name for _, name in found))
        asserted = any(kind == 'FAIL' for kind, _ in found)
    names = tuple(name.removeprefix(prefix) for name in names)
    if returncode == 0:
        return Result('pass', count, passed=tuple(name.removeprefix(prefix) for name in passed), output=output)
    if not names:
        return Result('invalid', count, output=output)
    return Result('fail', count, names, 'assertion' if asserted else 'error', output)


SELECTABLE = re.compile(r'[\w+*/<>=.:-]+')
ERT_ALL = ('-f', 'ert-run-tests-batch-and-exit')


def selected(check, tests):
    """Return CHECK running only TESTS, names without their prefix; or None
    when this check cannot run a chosen few."""
    names = [check.prefix + test for test in tests]
    if not names or not all(SELECTABLE.fullmatch(name) for name in names):
        return None
    if check.kind == 'ert' and check.argv[-2:] == ERT_ALL:
        chosen = ' '.join(names)
        return Check(check.name, check.kind, check.argv[:-2] + (
            '--eval', f"(ert-run-tests-batch-and-exit '(member {chosen}))"), check.prefix, check.timeout)
    if check.kind == 'unittest':
        argv = check.argv + tuple(part for name in names for part in ('-k', name))
        return Check(check.name, check.kind, argv, check.prefix, check.timeout)
    return None


def read_record(path):
    """Return {mutant: (check, tests)} from the report a run wrote, whole
    or quick: for each killed mutant, the check that failed and the tests
    it names."""
    recorded = {}
    for line in Path(path).read_text().splitlines():
        row = re.fullmatch(r'\| `([^`]+)` \| `[^`]+` \| killed[^|]*\| ([^:|]+): (.*) \|', line)
        if row:
            tests = tuple(re.findall(r'`([^`]+)`', row.group(3)))
            if tests:
                recorded[row.group(1)] = (row.group(2), tests)
    return recorded


def quick_kill(suite, mutant, directory, recorded):
    """Return (check name, Result) when a test MUTANT's record names fails
    for it in DIRECTORY, run without the rest of its check; else None.
    The Result names only the recorded tests that failed."""
    name, tests = recorded.get(mutant.name, ('', ()))
    for check in suite.checks:
        if check.name == name and (not mutant.checks or name in mutant.checks):
            few = selected(check, tests)
            result = few and run_check(few, directory)
            if result and result.verdict == 'fail' and set(result.failed) & set(tests):
                # An error alone is weaker than the whole run may give: let it judge.
                if result.how == 'assertion' or mutant.name in suite.error_kills:
                    # `-k` takes a pattern, so it may run a test the record does not name.
                    return name, replace(result, failed=tuple(test for test in result.failed if test in tests))
    return None


def copy_suite(suite, directory):
    for name in suite.files:
        (directory / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(suite.root / name, directory / name)


def judge(suite, mutant, baseline, scratch, recorded=None):
    """Return (verdict, check name, Result) for MUTANT in its own copy.
    RECORDED, when given, is tried first (`quick_kill`); its verdict is
    then `quick`."""
    directory = Path(scratch) / mutant.name
    directory.mkdir()
    try:
        copy_suite(suite, directory)
        target = directory / mutant.file
        target.write_text(target.read_text().replace(mutant.old, mutant.new, 1))
        quick = recorded and quick_kill(suite, mutant, directory, recorded)
        if quick:
            return 'quick', quick[0], quick[1]
        for check in [c for c in suite.checks if not mutant.checks or c.name in mutant.checks]:
            result = run_check(check, directory)
            if result.verdict == 'invalid' or (result.ran is not None and result.ran != baseline[check.name]):
                return 'invalid', check.name, result
            if result.verdict == 'fail':
                return 'killed', check.name, result
        return 'survived', '', Result('pass')
    finally:
        # Each copy goes once judged: kept till the run's end, a suite's copies, its
        # traces among them, filled the container's /tmp (slice M3a4).
        shutil.rmtree(directory, ignore_errors=True)


def jobs_default():
    """TECHO_JOBS, or two cores in three, at most 12 and at least 1."""
    if os.environ.get('TECHO_JOBS'):
        return max(1, int(os.environ['TECHO_JOBS']))
    return max(1, min(12, (os.cpu_count() or 1) * 2 // 3))


def main(suite, argv=None):
    parser = argparse.ArgumentParser(description=suite.title)
    parser.add_argument('--report', type=Path)
    parser.add_argument('--jobs', type=int, default=jobs_default())
    parser.add_argument('--only', action='append', help='run only this mutant; repeatable')
    parser.add_argument('--quick', type=Path, metavar='RECORD',
                        help=('try first the tests this report names for each mutant; with --report, '
                              'write a quick record, which may replace RECORD'))
    parser.add_argument('--sites', action='store_true',
                        help='check that each mutant has one site, and run nothing')
    parser.add_argument('--no-baseline', action='store_true',
                        help=('skip the unbroken run; only for checks that count no tests, and only '
                              'when the same checks have just passed on this tree'))
    args = parser.parse_args(argv)
    # Read whole before any run: the report this run writes may replace it.
    recorded = read_record(args.quick) if args.quick else None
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
        for name in mutant.checks:
            if name not in [c.name for c in suite.checks]:
                raise SystemExit(f'{mutant.name}: no check named {name}')
    for name in args.only or ():
        if name not in names:
            raise SystemExit(f'{name}: no such mutant')
    mutants = [m for m in suite.mutants if not args.only or m.name in args.only]
    if args.sites:
        print(f'{suite.title}: {len(suite.mutants)} mutants, one site each.')
        return

    with tempfile.TemporaryDirectory(prefix='techo-mutations-') as scratch:
        pristine = Path(scratch) / '.baseline'
        pristine.mkdir()
        copy_suite(suite, pristine)
        baseline, named = {}, {}
        if args.no_baseline:
            # A check that counts tests then answers a number, not None: invalid, and the run stops.
            print('No baseline: a kill here is evidence only if these checks just passed on this tree.')
            baseline = {check.name: None for check in suite.checks}
        for check in () if args.no_baseline else suite.checks:
            result = run_check(check, pristine, verbose=True)
            if result.verdict != 'pass':
                raise SystemExit(f'Baseline {check.name} did not pass:\n{result.output}')
            baseline[check.name] = result.ran
            if result.ran is not None:
                if len(result.passed) != result.ran:
                    raise SystemExit(f'Baseline {check.name}: ran {result.ran} tests but named {len(result.passed)}')
                named[check.name] = result.passed
        jobs = max(1, min(args.jobs, suite.max_jobs) if suite.max_jobs else args.jobs)
        with ThreadPoolExecutor(jobs) as pool:
            outcomes = list(pool.map(lambda m: judge(suite, m, baseline, scratch, recorded), mutants))

    rows, problems, killers = [], [], {}
    for mutant, (verdict, check, result) in zip(mutants, outcomes):
        expected = mutant.name in suite.expected_survivors
        if verdict == 'invalid':
            raise SystemExit(f'{mutant.name}: {check} did not run as the baseline does; '
                             f'that is not evidence:\n{result.output[-2000:]}')
        quick, verdict = verdict == 'quick', 'killed' if verdict == 'quick' else verdict
        if verdict == 'killed':
            for test in result.failed:
                killers.setdefault((check, test), []).append(mutant.name)
            missing = set(mutant.tests) - set(result.failed)
            if missing and not quick:
                problems.append(f'{mutant.name}: predicted {sorted(missing)} would fail; '
                                f'{check} failed {list(result.failed)}')
            if expected:
                problems.append(f'{mutant.name}: listed as an expected survivor, but {check} kills it')
            if result.how != 'assertion' and mutant.name not in suite.error_kills:
                problems.append(f'{mutant.name}: killed only by an error, not an assertion: '
                                f'{check}: {list(result.failed)}')
            shown = ', '.join(f'`{t}`' for t in result.failed[:3])
            more = f' and {len(result.failed) - 3} more' if len(result.failed) > 3 else ''
            how = '' if result.how == 'assertion' else f' ({result.how})'
            alone = f' (run against {", ".join(mutant.checks)} alone)' if mutant.checks else ''
            marked = RUN_ALONE if quick else ''
            rows.append((mutant, 'killed' + how, f'{check}: {shown}{more}{alone}{marked}'))
            print(f'KILLED   {mutant.name}: {check}: {", ".join(result.failed[:3])}{more}{how}{marked}', flush=True)
        else:
            if not expected:
                problems.append(f'{mutant.name}: survived the whole suite')
            reason = suite.expected_survivors.get(mutant.name, 'not expected')
            rows.append((mutant, 'survived', reason))
            print(f'SURVIVED {mutant.name}: {reason}', flush=True)

    if not args.only and not args.quick:
        for check, tests in named.items():
            for test in tests:
                if (check, test) not in killers:
                    problems.append(f'{check}: no mutant fails {test}')

    killed = sum(verdict.startswith('killed') for _, verdict, _ in rows)
    weak = sum(verdict.startswith('killed (') for _, verdict, _ in rows)
    survived = len(rows) - killed
    summary = (f'{len(rows)} mutants: {killed} killed, {survived} survived'
               + (f'; {weak} killed only by an error, not an assertion' if weak else '') + '.')
    by_record = sum(verdict == 'quick' for verdict, _, _ in outcomes)
    if args.report and not args.only:
        if args.quick:
            method = ['A quick run wrote this record, each mutant in its own scratch copy.',
                      f'{by_record} met only the tests the previous record names for them, and one of',
                      f'those failed: their rows say "{RUN_ALONE.strip()}" and name',
                      f'only those that failed. The other {len(rows) - by_record} met the whole suite and stopped',
                      'at the first check that failed; there, a check that did not load, or ran',
                      'a different number of tests from the baseline, would have stopped the run.',
                      'A quick record does not show that every test is failed by some mutant;',
                      'a whole run does.']
        else:
            method = ['Every mutant ran in its own scratch copy against the whole suite, and',
                      'stopped at the first check that failed. A check that did not load, or ran',
                      'a different number of tests from the baseline, would have stopped the run.']
        lines = [f'# {suite.title}', '', suite.intro, '', summary, '', *method,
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
    if args.quick:
        print(f'{by_record} met only the tests the record names for them; {len(rows) - by_record} met the whole suite.')
    if problems:
        for problem in problems:
            print(f'FAILED {problem}', file=sys.stderr)
        raise SystemExit(1)
