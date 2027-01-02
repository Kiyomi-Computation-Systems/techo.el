# Slice M1a's store: mutation evidence

Mutants of the store, [techo-store.el](../techo-store.el), and of the shell's rules on it in
[techo-sync.el](../techo-sync.el), each run against the store's ERT suite,
[techo-store-test.el](../test/techo-store-test.el): the store's own rules, and the shell on it
against a fake server, the round trip killed at every commit among them. Each mutant names
the spec written to kill it ([store.md](store.md)). The end-to-end kill sweep and its breakages
are [one-note.md](one-note.md)'s.

80 mutants: 80 killed, 0 survived.

A quick run wrote this record, each mutant in its own scratch copy.
79 met only the tests the previous record names for them, and one of
those failed: their rows say "(its recorded tests, run alone)" and name
only those that failed. The other 1 met the whole suite and stopped
at the first check that failed; there, a check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.
A quick record does not show that every test is failed by some mutant;
a whole run does.

Baseline: `store-ert` 65 tests.

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `floor-checked-after-the-open` | `techo-store.el` | killed | store-ert: `the-floors-come-before-the-database-opens` (its recorded tests, run alone) |
| `floor-versions-as-text` | `techo-store.el` | killed | store-ert: `the-floors-come-before-the-database-opens` (its recorded tests, run alone) |
| `synchronous-normal` | `techo-store.el` | killed | store-ert: `a-file-store-is-wal-synced-in-full-and-waits-100-ms` (its recorded tests, run alone) |
| `setting-not-read-back` | `techo-store.el` | killed | store-ert: `a-setting-that-does-not-take-is-an-error` (its recorded tests, run alone) |
| `nested-transaction-allowed` | `techo-store.el` | killed | store-ert: `a-nested-transaction-signals-and-runs-nothing` (its recorded tests, run alone) |
| `begin-unchecked` | `techo-store.el` | killed | store-ert: `a-failed-begin-runs-nothing` (its recorded tests, run alone) |
| `commit-unchecked` | `techo-store.el` | killed | store-ert: `a-failed-commit-signals-and-rolls-back`, `an-event-that-does-not-commit-frees-the-wire` (its recorded tests, run alone) |
| `write-path-takes-a-read` | `techo-store.el` | killed | store-ert: `the-write-path-takes-only-writes` (its recorded tests, run alone) |
| `rows-read-as-a-list` | `techo-store.el` | killed | store-ert: `a-read-that-fails-partway-signals` (its recorded tests, run alone) |
| `rows-binds-a-value` | `techo-store.el` | killed | store-ert: `a-read-binds-no-value` (its recorded tests, run alone) |
| `record-read-binds-its-id` | `techo-store.el` | killed | store-ert: `a-read-is-right-across-a-collection`, `only-the-stores-helpers-touch-sqlite` (its recorded tests, run alone) |
| `literal-in-another-coding` | `techo-store.el` | killed | store-ert: `a-read-binds-no-value` (its recorded tests, run alone) |
| `sqlite-outside-the-helpers` | `techo-store.el` | killed | store-ert: `only-the-stores-helpers-touch-sqlite` (its recorded tests, run alone) |
| `floats-printed-as-the-caller-prints` | `techo-store.el` | killed | store-ert: `every-value-a-record-holds-comes-back-as-it-was` (its recorded tests, run alone) |
| `fresh-sync-shared` | `techo-store.el` | killed | store-ert: `records-fields-and-the-sync-record` (its recorded tests, run alone) |
| `unheld-sync-not-due` | `techo-store.el` | killed | store-ert: `a-sync-record-with-no-mark-has-a-sync-due` (its recorded tests, run alone) |
| `unheld-sync-due-in-its-own-round` | `techo-store.el` | killed | store-ert: `a-sync-record-with-no-mark-has-a-sync-due` (its recorded tests, run alone) |
| `schema-not-checked` | `techo-store.el` | killed | store-ert: `a-store-of-another-schema-is-refused-by-name` (its recorded tests, run alone) |
| `sent-before-the-commit` | `techo-sync.el` | killed | store-ert: `an-event-that-does-not-commit-frees-the-wire`, `each-event-is-one-transaction-and-sends-after-it`, `the-round-trip-survives-a-kill-at-every-commit` (its recorded tests, run alone) |
| `an-answer-not-one-event` | `techo-sync.el` | killed | store-ert: `each-event-is-one-transaction-and-sends-after-it`, `the-round-trip-survives-a-kill-at-every-commit` (its recorded tests, run alone) |
| `holds-after-the-sync` | `techo-sync.el` | killed | store-ert: `a-restore-commits-the-sync-and-every-hold-together` (its recorded tests, run alone) |
| `in-flight-kept-across-a-restart` | `techo-sync.el` | killed | store-ert: `a-create-stalled-offline-stays-stalled-in-a-later-session`, `the-round-trip-survives-a-kill-at-every-commit` (its recorded tests, run alone) |
| `cursor-replaced-at-login` | `techo-sync.el` | killed | store-ert: `a-later-session-keeps-the-store`, `a-save-cut-before-its-commit-is-named-at-restart`, `a-waiting-note-waits-in-a-later-session-till-a-step-ends-it` (its recorded tests, run alone) |
| `cursor-before-the-items` | `techo-sync.el` | killed | store-ert: `the-round-trip-survives-a-kill-at-every-commit` (its recorded tests, run alone) |
| `key-kept-in-the-store` | `techo-sync.el` | killed | store-ert: `a-busy-store-never-fails-a-save`, `a-create-stalled-offline-stays-stalled-in-a-later-session`, `a-later-session-keeps-the-store` (its recorded tests, run alone) |
| `out-not-restored-on-rollback` | `techo-sync.el` | killed | store-ert: `an-event-that-does-not-commit-frees-the-wire` (its recorded tests, run alone) |
| `stall-not-shown-at-sign-in` | `techo-sync.el` | killed | store-ert: `a-stalled-sync-is-shown-at-each-sign-in` (its recorded tests, run alone) |
| `cut-save-not-named` | `techo-sync.el` | killed | store-ert: `a-save-cut-before-its-commit-is-named-at-restart` (its recorded tests, run alone) |
| `retry-at-kept-at-restart` | `techo-sync.el` | killed | store-ert: `a-restart-ends-every-backoff` (its recorded tests, run alone) |
| `sync-retry-at-kept-at-restart` | `techo-sync.el` | killed | store-ert: `a-restart-ends-every-backoff` (its recorded tests, run alone) |
| `resume-not-one-event` | `techo-sync.el` | killed | store-ert: `each-event-is-one-transaction-and-sends-after-it` (its recorded tests, run alone) |
| `forget-not-one-event` | `techo-sync.el` | killed | store-ert: `each-event-is-one-transaction-and-sends-after-it` (its recorded tests, run alone) |
| `waiting-not-shown` | `techo-sync.el` | killed | store-ert: `a-waiting-note-waits-in-a-later-session-till-a-step-ends-it` (its recorded tests, run alone) |
| `waiting-tried-at-each-sign-in` | `techo-sync.el` | killed | store-ert: `a-waiting-note-waits-in-a-later-session-till-a-step-ends-it` (its recorded tests, run alone) |
| `waiting-stops-instead` | `techo-sync.el` | killed | store-ert: `a-waiting-note-waits-in-a-later-session-till-a-step-ends-it` (its recorded tests, run alone) |
| `tables-made-by-a-batch` | `techo-store.el` | killed | store-ert: `only-the-stores-helpers-touch-sqlite` (its recorded tests, run alone) |
| `extra-table-accepted` | `techo-store.el` | killed | store-ert: `a-store-of-another-schema-is-refused-by-name` (its recorded tests, run alone) |
| `wal-set-before-the-schema` | `techo-store.el` | killed | store-ert: `a-store-of-another-schema-is-refused-by-name` (its recorded tests, run alone) |
| `sqlite-tables-judged` | `techo-store.el` | killed | store-ert: `a-store-of-another-schema-is-refused-by-name` (its recorded tests, run alone) |
| `loops-kept` | `techo-store.el` | killed | store-ert: `every-value-a-record-holds-comes-back-as-it-was` (its recorded tests, run alone) |
| `lock-waits-when-busy` | `techo-store.el` | killed | store-ert: `the-scope-lock-has-one-owner-till-sigkill` (its recorded tests, run alone) |
| `lock-not-exclusive` | `techo-store.el` | killed | store-ert: `a-lock-file-replaced-while-it-is-taken-is-not-owned`, `a-second-acquire-in-the-owner-is-refused`, `a-stray-open-of-the-lock-file-is-refused` (its recorded tests, run alone) |
| `lock-busy-is-an-error` | `techo-store.el` | killed | store-ert: `a-lock-file-replaced-while-it-is-taken-is-not-owned`, `a-second-acquire-in-the-owner-is-refused`, `a-stray-open-of-the-lock-file-is-refused` (its recorded tests, run alone) |
| `lock-any-error-refused` | `techo-store.el` | killed | store-ert: `a-lock-file-that-is-no-database-is-an-error` (its recorded tests, run alone) |
| `lock-directory-public` | `techo-store.el` | killed | store-ert: `a-second-acquire-in-the-owner-is-refused` (its recorded tests, run alone) |
| `guarded-acquire-signals` | `techo-store.el` | killed | store-ert: `a-second-acquire-in-the-owner-is-refused` (its recorded tests, run alone) |
| `guard-not-added` | `techo-store.el` | killed | store-ert: `a-stray-open-of-the-lock-file-is-refused` (its recorded tests, run alone) |
| `guard-is-a-file-error` | `techo-store.el` | killed | store-ert: `a-stray-open-of-the-lock-file-is-refused` (its recorded tests, run alone) |
| `guard-left-after-release` | `techo-store.el` | killed | store-ert: `a-create-stalled-offline-stays-stalled-in-a-later-session`, `a-later-session-keeps-the-store`, `a-lock-lost-just-before-a-workers-write-writes-no-file` and 11 more |
| `lock-identity-unchecked` | `techo-store.el` | killed | store-ert: `a-lock-lost-just-before-a-workers-write-writes-no-file`, `a-lock-lost-while-an-answer-is-taken-writes-no-stop`, `a-lost-lock-stops-an-enrol-before-it-writes` (its recorded tests, run alone) |
| `token-read-from-cache` | `techo-store.el` | killed | store-ert: `a-lock-file-overwritten-in-place-is-noticed`, `a-stray-close-of-the-lock-file-is-noticed` (its recorded tests, run alone) |
| `token-not-checked` | `techo-store.el` | killed | store-ert: `a-lock-file-overwritten-in-place-is-noticed`, `a-stray-close-of-the-lock-file-is-noticed` (its recorded tests, run alone) |
| `store-lock-held-on-error` | `techo-store.el` | killed | store-ert: `a-lock-file-overwritten-in-place-is-noticed` (its recorded tests, run alone) |
| `lock-identity-after-unchecked` | `techo-store.el` | killed | store-ert: `a-lock-file-replaced-while-it-is-taken-is-not-owned` (its recorded tests, run alone) |
| `not-owner-opens-without-the-lock` | `techo-sync.el` | killed | store-ert: `another-emacs-holding-the-scope-opens-nothing-here` (its recorded tests, run alone) |
| `lock-not-checked-before-an-event` | `techo-sync.el` | killed | store-ert: `a-lock-lost-while-an-answer-is-taken-writes-no-stop`, `a-lost-lock-stops-an-enrol-before-it-writes`, `a-lost-lock-writes-nothing` (its recorded tests, run alone) |
| `lost-lock-keeps-the-store-open` | `techo-sync.el` | killed | store-ert: `a-lock-lost-just-before-a-workers-write-writes-no-file`, `a-lock-lost-while-an-answer-is-taken-writes-no-stop`, `a-lost-lock-stops-an-enrol-before-it-writes` (its recorded tests, run alone) |
| `lost-lock-not-told` | `techo-sync.el` | killed | store-ert: `a-lock-lost-while-an-answer-is-taken-writes-no-stop`, `a-lost-lock-stops-an-enrol-before-it-writes`, `a-lost-lock-stops-the-feed-before-it-writes` (its recorded tests, run alone) |
| `save-hook-lets-errors-out` | `techo-sync.el` | killed | store-ert: `a-busy-store-never-fails-a-save`, `a-lost-lock-writes-nothing`, `an-event-that-does-not-commit-frees-the-wire` (its recorded tests, run alone) |
| `quit-escapes-the-save-hook` | `techo-sync.el` | killed | store-ert: `a-busy-store-never-fails-a-save` (its recorded tests, run alone) |
| `save-not-pending` | `techo-sync.el` | killed | store-ert: `a-busy-store-never-fails-a-save`, `an-event-that-does-not-commit-frees-the-wire`, `the-pending-retry-stops-once-the-store-is-closed` (its recorded tests, run alone) |
| `retry-drops-a-failure` | `techo-sync.el` | killed | store-ert: `a-busy-store-never-fails-a-save` (its recorded tests, run alone) |
| `no-retry-timer` | `techo-sync.el` | killed | store-ert: `a-busy-store-never-fails-a-save` (its recorded tests, run alone) |
| `quit-flag-kept` | `techo-sync.el` | killed | store-ert: `a-busy-store-never-fails-a-save` (its recorded tests, run alone) |
| `enrol-writes-outside-an-event` | `techo-sync.el` | killed | store-ert: `a-lost-lock-stops-an-enrol-before-it-writes` (its recorded tests, run alone) |
| `feed-answer-unchecked` | `techo-sync.el` | killed | store-ert: `a-lost-lock-stops-the-feed-before-it-writes` (its recorded tests, run alone) |
| `feed-takes-a-lost-lock-as-a-stop` | `techo-sync.el` | killed | store-ert: `a-lost-lock-stops-the-feed-before-it-writes` (its recorded tests, run alone) |
| `worker-write-unchecked` | `techo-sync.el` | killed | store-ert: `a-lock-lost-just-before-a-workers-write-writes-no-file` (its recorded tests, run alone) |
| `answer-stop-outside-an-event` | `techo-sync.el` | killed | store-ert: `a-lock-lost-while-an-answer-is-taken-writes-no-stop` (its recorded tests, run alone) |
| `retry-goes-on-after-the-close` | `techo-sync.el` | killed | store-ert: `the-pending-retry-stops-once-the-store-is-closed` (its recorded tests, run alone) |
| `upgrade-loses-a-record` | `techo-store.el` | killed | store-ert: `a-kill-before-the-upgrade-s-commit-leaves-schema-1`, `a-schema-1-store-is-upgraded-with-its-records-intact` (its recorded tests, run alone) |
| `upgrade-owes-no-replay` | `techo-store.el` | killed | store-ert: `a-kill-before-the-upgrade-s-commit-leaves-schema-1`, `a-schema-1-store-is-upgraded-with-its-records-intact` (its recorded tests, run alone) |
| `old-item-undoes-a-newer-one` | `techo-store.el` | killed | store-ert: `an-edge-is-kept-by-the-newest-item-that-set-it` (its recorded tests, run alone) |
| `old-item-links-a-purged-node` | `techo-store.el` | killed | store-ert: `a-purged-node-keeps-no-edge-and-no-head` (its recorded tests, run alone) |
| `old-item-outlives-a-newer-read` | `techo-store.el` | killed | store-ert: `a-read-of-links-outranks-every-older-item-of-its-source` (its recorded tests, run alone) |
| `upgraded-record-at-rest` | `techo-store.el` | killed | store-ert: `an-upgraded-record-is-not-at-rest-and-its-file-not-known` (its recorded tests, run alone) |
| `put-at-rest-unless-told` | `techo-store.el` | killed | store-ert: `a-record-is-at-rest-only-when-its-last-put-said-so` (its recorded tests, run alone) |
| `put-keeps-the-old-rest` | `techo-store.el` | killed | store-ert: `a-record-is-at-rest-only-when-its-last-put-said-so`, `an-upgraded-record-is-not-at-rest-and-its-file-not-known` (its recorded tests, run alone) |
| `left-out-node-owed` | `techo-store.el` | killed | store-ert: `a-node-left-out-on-purpose-is-never-owed` (its recorded tests, run alone) |
| `file-not-known-not-found` | `techo-store.el` | killed | store-ert: `an-upgraded-record-is-not-at-rest-and-its-file-not-known`, `records-are-found-by-file` (its recorded tests, run alone) |
