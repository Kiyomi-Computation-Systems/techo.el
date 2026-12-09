# Slice M1a's store: mutation evidence

Mutants of the store, [techo-store.el](../techo-store.el), and of the shell's rules on it in
[techo-sync.el](../techo-sync.el), each run against the store's ERT suite,
[techo-store-test.el](../test/techo-store-test.el): the store's own rules, and the shell on it
against a fake server, the round trip killed at every commit among them. Each mutant names
the spec written to kill it ([store.md](store.md)). The end-to-end kill sweep and its breakages
are [one-note.md](one-note.md)'s.

38 mutants: 38 killed, 0 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `store-ert` 24 tests.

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
| `schema-not-checked` | `techo-store.el` | killed | store-ert: `a-store-of-another-schema-is-refused-by-name` |
| `sent-before-the-commit` | `techo-sync.el` | killed | store-ert: `an-event-that-does-not-commit-frees-the-wire`, `each-event-is-one-transaction-and-sends-after-it`, `the-round-trip-survives-a-kill-at-every-commit` |
| `an-answer-not-one-event` | `techo-sync.el` | killed | store-ert: `each-event-is-one-transaction-and-sends-after-it`, `the-round-trip-survives-a-kill-at-every-commit` |
| `holds-after-the-sync` | `techo-sync.el` | killed | store-ert: `a-restore-commits-the-sync-and-every-hold-together` |
| `in-flight-kept-across-a-restart` | `techo-sync.el` | killed | store-ert: `a-probe-stalled-offline-stays-stalled-in-a-later-session`, `the-round-trip-survives-a-kill-at-every-commit` |
| `cursor-replaced-at-login` | `techo-sync.el` | killed | store-ert: `a-later-session-keeps-the-store`, `a-save-cut-before-its-commit-is-named-at-restart`, `a-waiting-note-waits-in-a-later-session-till-its-facts-change` and 1 more |
| `cursor-before-the-items` | `techo-sync.el` | killed | store-ert: `the-round-trip-survives-a-kill-at-every-commit` |
| `key-kept-in-the-store` | `techo-sync.el` | killed | store-ert: `the-round-trip-survives-a-kill-at-every-commit` |
| `out-not-restored-on-rollback` | `techo-sync.el` | killed | store-ert: `an-event-that-does-not-commit-frees-the-wire` |
| `stall-not-shown-at-sign-in` | `techo-sync.el` | killed | store-ert: `a-stalled-sync-is-shown-at-each-sign-in` |
| `cut-save-not-named` | `techo-sync.el` | killed | store-ert: `a-save-cut-before-its-commit-is-named-at-restart` |
| `retry-at-kept-at-restart` | `techo-sync.el` | killed | store-ert: `a-restart-ends-every-backoff` |
| `sync-retry-at-kept-at-restart` | `techo-sync.el` | killed | store-ert: `a-restart-ends-every-backoff` |
| `resume-not-one-event` | `techo-sync.el` | killed | store-ert: `each-event-is-one-transaction-and-sends-after-it` |
| `forget-not-one-event` | `techo-sync.el` | killed | store-ert: `each-event-is-one-transaction-and-sends-after-it` |
| `waiting-not-shown` | `techo-sync.el` | killed | store-ert: `a-waiting-note-waits-in-a-later-session-till-its-facts-change` |
| `waiting-tried-at-each-sign-in` | `techo-sync.el` | killed | store-ert: `a-waiting-note-waits-in-a-later-session-till-its-facts-change` |
| `waiting-stops-instead` | `techo-sync.el` | killed | store-ert: `a-waiting-note-waits-in-a-later-session-till-its-facts-change` |
| `tables-made-by-a-batch` | `techo-store.el` | killed | store-ert: `only-the-stores-helpers-touch-sqlite` |
| `extra-table-accepted` | `techo-store.el` | killed | store-ert: `a-store-of-another-schema-is-refused-by-name` |
| `wal-set-before-the-schema` | `techo-store.el` | killed | store-ert: `a-store-of-another-schema-is-refused-by-name` |
| `sqlite-tables-judged` | `techo-store.el` | killed | store-ert: `a-store-of-another-schema-is-refused-by-name` |
| `loops-kept` | `techo-store.el` | killed | store-ert: `every-value-a-record-holds-comes-back-as-it-was` |
