# Slice M5 A1's Techo directory: mutation evidence

Mutants of the Techo directory's rules, [techo-tree.el](../techo-tree.el), and of the lock
they take from [techo-store.el](../techo-store.el), each run against their own ERT suite,
[techo-tree-test.el](../test/techo-tree-test.el). Only what guards a person's text has a mutant:
the marker, the lock, and the network refusal ([identity.md](identity.md)).

20 mutants: 20 killed, 0 survived.

A quick run wrote this record, each mutant in its own scratch copy.
20 met only the tests the previous record names for them, and one of
those failed: their rows say "(its recorded tests, run alone)" and name
only those that failed. The other 0 met the whole suite and stopped
at the first check that failed; there, a check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.
A quick record does not show that every test is failed by some mutant;
a whole run does.

Baseline: `tree-ert` 36 tests.

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `accounts-that-differ-open` | `techo-tree.el` | killed | tree-ert: `the-two-accounts-agree-or-nothing-opens` (its recorded tests, run alone) |
| `tree-account-not-named-to-a-login` | `techo-tree.el` | killed | tree-ert: `the-two-accounts-agree-or-nothing-opens` (its recorded tests, run alone) |
| `bound-to-another-account` | `techo-tree.el` | killed | tree-ert: `a-tree-is-bound-once`, `of-two-binders-one-wins` (its recorded tests, run alone) |
| `marker-replaced` | `techo-tree.el` | killed | tree-ert: `a-marker-that-names-none-is-not-written-over`, `a-tree-is-bound-once`, `of-two-binders-one-wins` (its recorded tests, run alone) |
| `marker-looked-for-then-renamed` | `techo-tree.el` | killed | tree-ert: `of-two-binders-one-wins` (its recorded tests, run alone) |
| `marker-not-found-by-file-exists-p` | `techo-tree.el` | killed | tree-ert: `a-marker-is-read-strictly`, `a-marker-that-cannot-be-read-is-not-absent` (its recorded tests, run alone) |
| `unreadable-marker-is-none` | `techo-tree.el` | killed | tree-ert: `a-marker-that-cannot-be-read-is-not-absent` (its recorded tests, run alone) |
| `torn-marker-is-none` | `techo-tree.el` | killed | tree-ert: `a-marker-is-read-strictly`, `a-marker-that-names-none-is-not-written-over` (its recorded tests, run alone) |
| `marker-with-more-text-is-read` | `techo-tree.el` | killed | tree-ert: `a-marker-is-read-strictly` (its recorded tests, run alone) |
| `tree-not-there-is-unmarked` | `techo-tree.el` | killed | tree-ert: `a-tree-that-is-not-there-is-not-unmarked` (its recorded tests, run alone) |
| `tree-not-there-is-bound` | `techo-tree.el` | killed | tree-ert: `a-tree-that-is-not-there-is-not-unmarked` (its recorded tests, run alone) |
| `invalid-marker-judged-absent` | `techo-tree.el` | killed | tree-ert: `an-account-that-cannot-be-told-opens-nothing` (its recorded tests, run alone) |
| `invalid-account-judged-absent` | `techo-tree.el` | killed | tree-ert: `an-account-that-cannot-be-told-opens-nothing` (its recorded tests, run alone) |
| `second-holder-let-in` | `techo-tree.el` | killed | tree-ert: `a-second-take-here-is-refused-and-frees-nothing`, `a-tree-has-one-emacs-till-sigkill`, `getting-ready-to-take-the-lock-holds-nothing` (its recorded tests, run alone) |
| `lock-not-guarded-as-configured` | `techo-tree.el` | killed | tree-ert: `the-lock-file-is-guarded-by-its-name-as-configured` (its recorded tests, run alone) |
| `replaced-lock-file-not-noticed` | `techo-tree.el` | killed | tree-ert: `a-replaced-lock-file-is-noticed` (its recorded tests, run alone) |
| `closed-lock-held` | `techo-store.el` | killed | tree-ert: `a-lock-let-go-is-not-held` (its recorded tests, run alone) |
| `lock-let-go-by-the-rollback` | `techo-store.el` | killed | tree-ert: `a-second-take-here-is-refused-and-frees-nothing`, `a-tree-has-one-emacs-till-sigkill`, `getting-ready-to-take-the-lock-holds-nothing` (its recorded tests, run alone) |
| `network-data-directory-asked-about` | `techo-tree.el` | killed | tree-ert: `a-network-file-system-by-place` (its recorded tests, run alone) |
| `network-type-not-known` | `techo-tree.el` | killed | tree-ert: `a-network-file-system-by-place` (its recorded tests, run alone) |
