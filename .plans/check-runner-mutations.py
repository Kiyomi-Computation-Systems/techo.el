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
               "    for check in suite.checks:\n        result = run_check(check, directory)\n        if result.verdict == 'invalid'",
               "    for check in suite.checks[:1]:\n        result = run_check(check, directory)\n        if result.verdict == 'invalid'"),
        Mutant('site-count-unchecked', FILE, "        if sites != 1:", "        if False:"),
        Mutant('error-kill-unmarked', FILE, "'assertion' if asserted else 'error'", "'assertion'"),
        Mutant('mutant-not-applied', FILE, ".replace(mutant.old, mutant.new, 1))",
               ".replace(mutant.old, mutant.old, 1))"),
        Mutant('unknown-survivor-allowed', FILE, "        if name not in names:", "        if False:"),
        Mutant('script-error-counts-as-kill', FILE, "        if 'AssertionError' in output:", "        if True:"),
    ),
)

if __name__ == '__main__':
    main(SUITE)
