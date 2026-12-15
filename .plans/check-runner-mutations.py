"""Mutants of the mutation runner itself, against its toy-suite tests."""

import sys

from mutation_runner import Check, Mutant, Suite, main

FILE = 'mutation_runner.py'
SUITE = Suite(
    title='Mutation runner mutation evidence',
    intro=('Mutants of [mutation_runner.py](mutation_runner.py) against\n'
           '[check-mutation-runner.py](check-mutation-runner.py), which judges it on a toy suite.'),
    files=(FILE, 'check-mutation-runner.py'),
    checks=(Check('check-mutation-runner.py', 'unittest',
                  (sys.executable, '-B', '{dir}/check-mutation-runner.py'), prefix='test_'),),
    mutants=(
        Mutant('survivor-not-a-problem', FILE,
               "            if not expected:\n                problems.append(f'{mutant.name}: survived the whole suite')",
               "            pass"),
        Mutant('stale-survivor-allowed', FILE, "            if expected:\n                problems.append(",
               "            if False:\n                problems.append("),
        Mutant('invalid-counts-as-kill', FILE, "    if not ran:\n        return Result('invalid', output=output)",
               "    if not ran:\n        return Result('fail', failed=('x',), how='error', output=output)"),
        Mutant('test-count-ignored', FILE, "result.ran != baseline[check.name]", "False"),
        Mutant('prediction-ignored', FILE, "            if missing and not quick:", "            if False:"),
        Mutant('first-check-only', FILE,
               "    for check in [c for c in suite.checks if not mutant.checks or c.name in mutant.checks]:\n"
               "        result = run_check(check, directory)",
               "    for check in [c for c in suite.checks if not mutant.checks or c.name in mutant.checks][:1]:\n"
               "        result = run_check(check, directory)"),
        Mutant('site-count-unchecked', FILE, "        if sites != 1:", "        if False:"),
        Mutant('error-kill-unmarked', FILE, "'assertion' if asserted else 'error'", "'assertion'"),
        Mutant('mutant-not-applied', FILE, ".replace(mutant.old, mutant.new, 1))",
               ".replace(mutant.old, mutant.old, 1))"),
        Mutant('unknown-survivor-allowed', FILE,
               "        if name not in names:\n            raise SystemExit(f'{name}: an expected survivor",
               "        if False:\n            raise SystemExit(f'{name}: an expected survivor"),
        Mutant('script-error-counts-as-kill', FILE, "        if 'AssertionError' in output:", "        if True:"),
        Mutant('ert-counter-read-as-name', FILE, r"(?:\d+/\d+\s+)?(\S+)', output, re.M)))",
               r"(\S+)', output, re.M)))"),
        Mutant('ert-names-repeated', FILE, "names = list(dict.fromkeys(re.findall(r'^\\s+FAILED",
               "names = list((re.findall(r'^\\s+FAILED"),
        Mutant('ert-error-unmarked', FILE, "conditions.get(name) == 'ert-test-failed'", "True"),
        # The 2026-11-30 review of slice 0b: guards its first tests did not hold.
        Mutant('baseline-failure-ignored', FILE, "            if result.verdict != 'pass':\n                raise SystemExit(f'Baseline",
               "            if False:\n                raise SystemExit(f'Baseline"),
        Mutant('timeout-passes', FILE, "return Result('invalid', output=f'timed out", "return Result('pass', output=f'timed out"),
        Mutant('timeout-kills', FILE, "return Result('invalid', output=f'timed out",
               "return Result('fail', failed=('(timeout)',), how='assertion', output=f'timed out"),
        Mutant('only-ignored', FILE, "if not args.only or m.name in args.only]", "if True]"),
        Mutant('unknown-only-allowed', FILE, "        if name not in names:\n            raise SystemExit(f'{name}: no such mutant')",
               "        if False:\n            raise SystemExit(f'{name}: no such mutant')"),
        Mutant('error-kill-allowed', FILE, "if result.how != 'assertion' and mutant.name not in suite.error_kills:", "if False:"),
        Mutant('listed-error-kill-refused', FILE, "if result.how != 'assertion' and mutant.name not in suite.error_kills:",
               "if result.how != 'assertion':"),
        Mutant('unwatched-test-allowed', FILE, "                if (check, test) not in killers:", "                if False:"),
        Mutant('report-survivor-table-inverted', FILE, "for m, v, note in rows if v == 'survived']\n            lines += ['']",
               "for m, v, note in rows if v != 'survived']\n            lines += ['']"),
        Mutant('report-summary-omitted', FILE, "lines = [f'# {suite.title}', '', suite.intro, '', summary, '',",
               "lines = [f'# {suite.title}', '', suite.intro, '', '', '',"),
        # Slice 0h: a mutant run against named checks alone.
        Mutant('named-checks-ignored', FILE, "if not mutant.checks or c.name in mutant.checks]:\n",
               "if True]:\n"),
        Mutant('unknown-check-allowed', FILE, "            if name not in [c.name for c in suite.checks]:",
               "            if False:"),
        Mutant('alone-not-recorded', FILE, "rows.append((mutant, 'killed' + how, f'{check}: {shown}{more}{alone}'))",
               "rows.append((mutant, 'killed' + how, f'{check}: {shown}{more}'))"),
        # Slice 0j: a suite spanning directories.
        Mutant('copy-flattens-directories', FILE, "        (directory / name).parent.mkdir(parents=True, exist_ok=True)\n", ""),
        Mutant('report-kills-omitted', FILE, "for m, v, note in rows if v != 'survived']\n        args.report", "for m, v, note in rows if False]\n        args.report"),
        # The quick run (2026-12-15): a mutant meets first the tests its record names.
        Mutant('quick-never-tried', FILE, "quick = recorded and quick_kill(", "quick = None and quick_kill("),
        Mutant('quick-kill-without-a-failure', FILE,
               "if result and result.verdict == 'fail' and set(result.failed) & set(tests):", "if result:"),
        Mutant('quick-kill-by-any-test', FILE,
               "result.verdict == 'fail' and set(result.failed) & set(tests):", "result.verdict == 'fail':"),
        Mutant('quick-kill-by-error-taken', FILE,
               "                if result.how == 'assertion' or mutant.name in suite.error_kills:", "                if True:"),
        Mutant('quick-listed-error-kill-refused', FILE,
               "                if result.how == 'assertion' or mutant.name in suite.error_kills:",
               "                if result.how == 'assertion':"),
        Mutant('quick-ignores-named-checks', FILE,
               "if check.name == name and (not mutant.checks or name in mutant.checks):", "if check.name == name:"),
        Mutant('quick-takes-another-mutants-record', FILE, "name, tests = recorded.get(mutant.name, ('', ()))",
               "name, tests = next(iter(recorded.values()), ('', ()))"),
        Mutant('quick-demands-every-test', FILE, "    if not args.only and not args.quick:", "    if not args.only:"),
        Mutant('quick-asks-a-prediction-it-did-not-run', FILE, "            if missing and not quick:", "            if missing:"),
        Mutant('quick-with-a-report-allowed', FILE, "    if args.quick and args.report:", "    if False:"),
        Mutant('record-keeps-one-test', FILE, "tests = tuple(re.findall(r'`([^`]+)`', row.group(3)))",
               "tests = tuple(re.findall(r'`([^`]+)`', row.group(3))[:1])"),
        Mutant('selector-takes-any-text', FILE,
               "if not names or not all(SELECTABLE.fullmatch(name) for name in names):", "if not names:"),
        Mutant('ert-selection-keeps-the-whole-run', FILE, "check.argv[:-2] + (\n            '--eval'",
               "check.argv + (\n            '--eval'"),
        Mutant('script-selected', FILE, "    if check.kind == 'unittest':\n        argv = check.argv + tuple(",
               "    if True:\n        argv = check.argv + tuple("),
    ),
)

if __name__ == '__main__':
    main(SUITE)
