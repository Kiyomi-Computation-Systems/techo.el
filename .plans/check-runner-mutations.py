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
        Mutant('prediction-ignored', FILE, "            if missing:", "            if False:"),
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
    ),
)

if __name__ == '__main__':
    main(SUITE)
