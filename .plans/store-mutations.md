# Slice M1a's store: mutation evidence

Mutants of the store, [techo-store.el](../techo-store.el), and of the shell's rules on it in
[techo-sync.el](../techo-sync.el), each run against the store's ERT suite,
[techo-store-test.el](../test/techo-store-test.el): the store's own rules, and the shell on it
against a fake server, the round trip killed at every commit among them. Each mutant names
the spec written to kill it ([store.md](store.md)). The end-to-end kill sweep and its breakages
are [one-note.md](one-note.md)'s.

70 mutants: 70 killed, 0 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `store-ert` 41 tests.

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `floor-checked-after-the-open` | `techo-store.el` | killed | store-ert: `the-floors-come-before-the-database-opens` |
| `floor-versions-as-text` | `techo-store.el` | killed | store-ert: `the-floors-come-before-the-database-opens` |
| `synchronous-normal` | `techo-store.el` | killed | store-ert: `a-file-store-is-wal-synced-in-full-and-waits-100-ms` |
| `setting-not-read-back` | `techo-store.el` | killed | store-ert: `a-setting-that-does-not-take-is-an-error` |
| `nested-transaction-allowed` | `techo-store.el` | killed | store-ert: `a-nested-transaction-signals-and-runs-nothing` |
| `begin-unchecked` | `techo-store.el` | killed | store-ert: `a-failed-begin-runs-nothing` |
| `commit-unchecked` | `techo-store.el` | killed | store-ert: `a-failed-commit-signals-and-rolls-back`, `an-event-that-does-not-commit-frees-the-wire` |
| `write-path-takes-a-read` | `techo-store.el` | killed | store-ert: `the-write-path-takes-only-writes` |
| `rows-read-as-a-list` | `techo-store.el` | killed | store-ert: `a-read-that-fails-partway-signals` |
| `rows-binds-a-value` | `techo-store.el` | killed | store-ert: `a-read-binds-no-value` |
| `record-read-binds-its-id` | `techo-store.el` | killed | store-ert: `a-read-is-right-across-a-collection`, `only-the-stores-helpers-touch-sqlite` |
| `literal-in-another-coding` | `techo-store.el` | killed | store-ert: `a-read-binds-no-value` |
| `sqlite-outside-the-helpers` | `techo-store.el` | killed | store-ert: `only-the-stores-helpers-touch-sqlite` |
| `floats-printed-as-the-caller-prints` | `techo-store.el` | killed | store-ert: `every-value-a-record-holds-comes-back-as-it-was` |
| `fresh-sync-shared` | `techo-store.el` | killed | store-ert: `records-fields-and-the-sync-record` |
| `unheld-sync-not-due` | `techo-store.el` | killed | store-ert: `a-sync-record-with-no-mark-has-a-sync-due` |
| `unheld-sync-due-in-its-own-round` | `techo-store.el` | killed | store-ert: `a-sync-record-with-no-mark-has-a-sync-due` |
| `schema-not-checked` | `techo-store.el` | killed | store-ert: `a-store-of-another-schema-is-refused-by-name` |
| `sent-before-the-commit` | `techo-sync.el` | killed | store-ert: `an-event-that-does-not-commit-frees-the-wire`, `each-event-is-one-transaction-and-sends-after-it`, `the-round-trip-survives-a-kill-at-every-commit` |
| `an-answer-not-one-event` | `techo-sync.el` | killed | store-ert: `each-event-is-one-transaction-and-sends-after-it`, `the-round-trip-survives-a-kill-at-every-commit` |
| `holds-after-the-sync` | `techo-sync.el` | killed | store-ert: `a-restore-commits-the-sync-and-every-hold-together` |
| `in-flight-kept-across-a-restart` | `techo-sync.el` | killed | store-ert: `a-create-stalled-offline-stays-stalled-in-a-later-session`, `the-round-trip-survives-a-kill-at-every-commit` |
| `cursor-replaced-at-login` | `techo-sync.el` | killed | store-ert: `a-later-session-keeps-the-store`, `a-save-cut-before-its-commit-is-named-at-restart`, `a-waiting-note-waits-in-a-later-session-till-a-step-ends-it` and 2 more |
| `cursor-before-the-items` | `techo-sync.el` | killed | store-ert: `the-round-trip-survives-a-kill-at-every-commit` |
| `key-kept-in-the-store` | `techo-sync.el` | killed | store-ert: `a-busy-store-never-fails-a-save`, `a-create-stalled-offline-stays-stalled-in-a-later-session`, `a-later-session-keeps-the-store` and 15 more |
| `out-not-restored-on-rollback` | `techo-sync.el` | killed | store-ert: `an-event-that-does-not-commit-frees-the-wire` |
| `stall-not-shown-at-sign-in` | `techo-sync.el` | killed | store-ert: `a-stalled-sync-is-shown-at-each-sign-in` |
| `cut-save-not-named` | `techo-sync.el` | killed | store-ert: `a-save-cut-before-its-commit-is-named-at-restart` |
| `retry-at-kept-at-restart` | `techo-sync.el` | killed | store-ert: `a-restart-ends-every-backoff` |
| `sync-retry-at-kept-at-restart` | `techo-sync.el` | killed | store-ert: `a-restart-ends-every-backoff` |
| `resume-not-one-event` | `techo-sync.el` | killed | store-ert: `each-event-is-one-transaction-and-sends-after-it` |
| `forget-not-one-event` | `techo-sync.el` | killed | store-ert: `each-event-is-one-transaction-and-sends-after-it` |
| `waiting-not-shown` | `techo-sync.el` | killed | store-ert: `a-waiting-note-waits-in-a-later-session-till-a-step-ends-it` |
| `waiting-tried-at-each-sign-in` | `techo-sync.el` | killed | store-ert: `a-waiting-note-waits-in-a-later-session-till-a-step-ends-it` |
| `waiting-stops-instead` | `techo-sync.el` | killed | store-ert: `a-waiting-note-waits-in-a-later-session-till-a-step-ends-it` |
| `tables-made-by-a-batch` | `techo-store.el` | killed | store-ert: `only-the-stores-helpers-touch-sqlite` |
| `extra-table-accepted` | `techo-store.el` | killed | store-ert: `a-store-of-another-schema-is-refused-by-name` |
| `wal-set-before-the-schema` | `techo-store.el` | killed | store-ert: `a-store-of-another-schema-is-refused-by-name` |
| `sqlite-tables-judged` | `techo-store.el` | killed | store-ert: `a-store-of-another-schema-is-refused-by-name` |
| `loops-kept` | `techo-store.el` | killed | store-ert: `every-value-a-record-holds-comes-back-as-it-was` |
| `lock-waits-when-busy` | `techo-store.el` | killed | store-ert: `the-scope-lock-has-one-owner-till-sigkill` |
| `lock-not-exclusive` | `techo-store.el` | killed | store-ert: `a-lock-file-replaced-while-it-is-taken-is-not-owned`, `a-second-acquire-in-the-owner-is-refused`, `a-stray-open-of-the-lock-file-is-refused` and 2 more |
| `lock-busy-is-an-error` | `techo-store.el` | killed | store-ert: `a-lock-file-replaced-while-it-is-taken-is-not-owned`, `a-second-acquire-in-the-owner-is-refused`, `a-stray-open-of-the-lock-file-is-refused` and 2 more |
| `lock-any-error-refused` | `techo-store.el` | killed | store-ert: `a-lock-file-that-is-no-database-is-an-error` |
| `lock-directory-public` | `techo-store.el` | killed | store-ert: `a-second-acquire-in-the-owner-is-refused` |
| `guarded-acquire-signals` | `techo-store.el` | killed | store-ert: `a-second-acquire-in-the-owner-is-refused` |
| `guard-not-added` | `techo-store.el` | killed | store-ert: `a-stray-open-of-the-lock-file-is-refused` |
| `guard-is-a-file-error` | `techo-store.el` | killed | store-ert: `a-stray-open-of-the-lock-file-is-refused` |
| `guard-left-after-release` | `techo-store.el` | killed | store-ert: `a-create-stalled-offline-stays-stalled-in-a-later-session`, `a-later-session-keeps-the-store`, `a-restart-ends-every-backoff` and 9 more |
| `lock-identity-unchecked` | `techo-store.el` | killed | store-ert: `a-lock-lost-just-before-a-workers-write-writes-no-file`, `a-lock-lost-while-an-answer-is-taken-writes-no-stop`, `a-lost-lock-stops-an-enrol-before-it-writes` and 4 more |
| `token-read-from-cache` | `techo-store.el` | killed | store-ert: `a-lock-file-overwritten-in-place-is-noticed`, `a-stray-close-of-the-lock-file-is-noticed` |
| `token-not-checked` | `techo-store.el` | killed | store-ert: `a-lock-file-overwritten-in-place-is-noticed`, `a-stray-close-of-the-lock-file-is-noticed` |
| `store-lock-held-on-error` | `techo-store.el` | killed | store-ert: `a-lock-file-overwritten-in-place-is-noticed` |
| `lock-identity-after-unchecked` | `techo-store.el` | killed | store-ert: `a-lock-file-replaced-while-it-is-taken-is-not-owned` |
| `not-owner-opens-without-the-lock` | `techo-sync.el` | killed | store-ert: `another-emacs-holding-the-scope-opens-nothing-here` |
| `lock-not-checked-before-an-event` | `techo-sync.el` | killed | store-ert: `a-lock-lost-while-an-answer-is-taken-writes-no-stop`, `a-lost-lock-stops-an-enrol-before-it-writes`, `a-lost-lock-writes-nothing` and 1 more |
| `lost-lock-keeps-the-store-open` | `techo-sync.el` | killed | store-ert: `a-lock-lost-just-before-a-workers-write-writes-no-file`, `a-lock-lost-while-an-answer-is-taken-writes-no-stop`, `a-lost-lock-stops-an-enrol-before-it-writes` and 3 more |
| `lost-lock-not-told` | `techo-sync.el` | killed | store-ert: `a-lock-lost-while-an-answer-is-taken-writes-no-stop`, `a-lost-lock-stops-an-enrol-before-it-writes`, `a-lost-lock-stops-the-feed-before-it-writes` and 2 more |
| `save-hook-lets-errors-out` | `techo-sync.el` | killed | store-ert: `a-busy-store-never-fails-a-save`, `a-lost-lock-writes-nothing`, `an-event-that-does-not-commit-frees-the-wire` and 1 more |
| `quit-escapes-the-save-hook` | `techo-sync.el` | killed | store-ert: `a-busy-store-never-fails-a-save` |
| `save-not-pending` | `techo-sync.el` | killed | store-ert: `a-busy-store-never-fails-a-save`, `an-event-that-does-not-commit-frees-the-wire`, `the-pending-retry-stops-once-the-store-is-closed` |
| `retry-drops-a-failure` | `techo-sync.el` | killed | store-ert: `a-busy-store-never-fails-a-save` |
| `no-retry-timer` | `techo-sync.el` | killed | store-ert: `a-busy-store-never-fails-a-save` |
| `quit-flag-kept` | `techo-sync.el` | killed | store-ert: `a-busy-store-never-fails-a-save` |
| `enrol-writes-outside-an-event` | `techo-sync.el` | killed | store-ert: `a-lost-lock-stops-an-enrol-before-it-writes` |
| `feed-answer-unchecked` | `techo-sync.el` | killed | store-ert: `a-lost-lock-stops-the-feed-before-it-writes` |
| `feed-takes-a-lost-lock-as-a-stop` | `techo-sync.el` | killed | store-ert: `a-lost-lock-stops-the-feed-before-it-writes` |
| `worker-write-unchecked` | `techo-sync.el` | killed | store-ert: `a-lock-lost-just-before-a-workers-write-writes-no-file` |
| `answer-stop-outside-an-event` | `techo-sync.el` | killed | store-ert: `a-lock-lost-while-an-answer-is-taken-writes-no-stop` |
| `retry-goes-on-after-the-close` | `techo-sync.el` | killed | store-ert: `the-pending-retry-stops-once-the-store-is-closed` |
