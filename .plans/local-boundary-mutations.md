# Local-boundary mutation evidence

Mutants of [local-boundary.el](local-boundary.el), the scan in
[probe-save-recovery.el](probe-save-recovery.el) and the promotion fixes in
[probe-task-promotion.el](probe-task-promotion.el), against the whole ERT suite in
[check-local-boundary.el](check-local-boundary.el). The parts of local-boundary.el only a
live incoming write shows are in [incoming-write-mutations.md](incoming-write-mutations.md).

117 mutants: 114 killed, 3 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `check-local-boundary.el` 50 tests.

## Survivors

| Mutant | File | Left to |
|---|---|---|
| `B08-element-cache-kept` | `local-boundary.el` | Equivalent: `erase-buffer' and `insert' run Org's after-change function, which drops every cached element the change touches, and the change is the whole text; the reads give the same answers with and without the reset (work/0i-fix/b08.el). The reset stays, as cheap insurance against Org's cache. |
| `receipt-hash-of-the-text` | `local-boundary.el` | Equivalent: Emacs hashes a multibyte string by its UTF-8 bytes, and the text written never holds a raw byte (it was decoded as strict UTF-8), so its hash is the hash of the bytes written. |
| `remote-buffer-looked-at` | `local-boundary.el` | Equivalent while `non-essential' is t: TRAMP then opens no connection for the truename and the remote buffer matches nothing. The skip is the second of the two guards the fix round asks for (`non-essential' around every file operation, and `file-remote-p'). |

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `nested-transaction-allowed` | `local-boundary.el` | killed | check-local-boundary.el: `nested-transaction-signals-and-rolls-back` |
| `begin-unchecked` | `local-boundary.el` | killed | check-local-boundary.el: `failed-begin-runs-nothing` |
| `commit-unchecked` | `local-boundary.el` | killed | check-local-boundary.el: `failed-commit-signals-and-rolls-back` |
| `no-rollback` | `local-boundary.el` | killed | check-local-boundary.el: `beat-commits-its-counter-before-its-file`, `exec-only-writes`, `failed-commit-signals-and-rolls-back` and 2 more |
| `depth-not-tracked` | `local-boundary.el` | killed | check-local-boundary.el: `nested-transaction-signals-and-rolls-back`, `no-file-write-inside-a-transaction`, `no-yield-inside-a-transaction` |
| `returns-the-commit` | `local-boundary.el` | killed | check-local-boundary.el: `beat-commits-its-counter-before-its-file`, `transaction-commits-and-returns` |
| `write-inside-a-transaction` | `local-boundary.el` | killed | check-local-boundary.el: `no-file-write-inside-a-transaction` |
| `yield-inside-a-transaction` | `local-boundary.el` | killed | check-local-boundary.el: `no-yield-inside-a-transaction` |
| `rows-through-a-list-select` | `local-boundary.el` | killed | check-local-boundary.el: `reads-report-a-broken-page` |
| `pragma-not-read-back` | `local-boundary.el` | killed | check-local-boundary.el: `stores-sync-fully-and-wait-briefly` |
| `store-synchronous-off` | `local-boundary.el` | killed | check-local-boundary.el: `stores-sync-fully-and-wait-briefly` |
| `store-busy-timeout-zero` | `local-boundary.el` | killed | check-local-boundary.el: `stores-sync-fully-and-wait-briefly` |
| `store-not-wal` | `local-boundary.el` | killed | check-local-boundary.el: `stores-sync-fully-and-wait-briefly` |
| `write-with-fsync-off` | `local-boundary.el` | killed | check-local-boundary.el: `closed-file-write-is-exact-synced-and-atomic` |
| `write-with-dos-line-ends` | `local-boundary.el` | killed | check-local-boundary.el: `a-worker-write-is-never-reentered`, `beat-commits-its-counter-before-its-file`, `closed-file-write-is-exact-synced-and-atomic` and 6 more |
| `copy-in-place-of-rename` | `local-boundary.el` | killed | check-local-boundary.el: `closed-file-write-is-exact-synced-and-atomic`, `write-refuses-a-file-changed-since-it-was-read`, `write-returns-what-it-wrote` |
| `directory-not-synced` | `local-boundary.el` | killed | check-local-boundary.el: `a-worker-write-is-never-reentered`, `closed-file-write-is-exact-synced-and-atomic`, `failed-write-restores-the-live-buffer` |
| `directory-synced-before-the-rename` | `local-boundary.el` | killed | check-local-boundary.el: `a-worker-write-is-never-reentered`, `closed-file-write-is-exact-synced-and-atomic`, `failed-write-restores-the-live-buffer` |
| `modes-not-kept` | `local-boundary.el` | killed | check-local-boundary.el: `closed-file-write-is-exact-synced-and-atomic`, `new-file-takes-the-default-modes` |
| `hard-link-split` | `local-boundary.el` | killed | check-local-boundary.el: `closed-file-write-refuses-a-hard-link` |
| `link-replaced-by-a-file` | `local-boundary.el` | killed | check-local-boundary.el: `closed-file-write-is-exact-synced-and-atomic`, `closed-file-write-refuses-a-hard-link` |
| `failed-sync-ignored` | `local-boundary.el` | killed | check-local-boundary.el: `a-failed-sync-is-an-error` |
| `write-reentered` | `local-boundary.el` | killed | check-local-boundary.el: `a-worker-write-is-never-reentered` |
| `failed-write-not-restored` | `local-boundary.el` | killed | check-local-boundary.el: `failed-write-restores-the-live-buffer` |
| `restored-over-a-replaced-file` | `local-boundary.el` | killed | check-local-boundary.el: `failed-write-restores-the-live-buffer` |
| `undo-kept-after-a-late-failure` | `local-boundary.el` | killed | check-local-boundary.el: `failed-write-restores-the-live-buffer` |
| `buffers-by-name-only` | `local-boundary.el` | killed | check-local-boundary.el: `buffers-are-found-under-any-name`, `buffers-unquote-names-and-skip-remote-ones` |
| `buffers-without-file-numbers` | `local-boundary.el` | killed | check-local-boundary.el: `buffers-are-found-under-any-name` |
| `same-file-by-truename-only` | `local-boundary.el` | killed | check-local-boundary.el: `buffers-are-found-under-any-name`, `promotion-refuses-one-file-under-two-names` |
| `identity-of-the-link` | `local-boundary.el` | killed | check-local-boundary.el: `detect-reads-status-then-hash` |
| `lock-file-not-named` | `local-boundary.el` | killed | check-local-boundary.el: `scan-skips-lock-backup-and-conflict-files` |
| `dot-files-read` | `local-boundary.el` | killed | check-local-boundary.el: `scan-skips-lock-backup-and-conflict-files` |
| `conflict-copies-read` | `local-boundary.el` | killed | check-local-boundary.el: `scan-blocks-an-id-in-two-files`, `scan-skips-lock-backup-and-conflict-files` |
| `dropbox-case-conflict-read` | `local-boundary.el` | killed | check-local-boundary.el: `scan-skips-lock-backup-and-conflict-files` |
| `dot-directories-entered` | `local-boundary.el` | killed | check-local-boundary.el: `scan-reads-each-file-once` |
| `one-file-listed-twice` | `local-boundary.el` | killed | check-local-boundary.el: `scan-reads-each-file-once` |
| `link-listed-before-the-file` | `local-boundary.el` | killed | check-local-boundary.el: `scan-reads-each-file-once` |
| `only-file-errors-isolated` | `local-boundary.el` | killed | check-local-boundary.el: `scan-keeps-an-error-with-its-file` |
| `conflict-markers-read` | `local-boundary.el` | killed | check-local-boundary.el: `scan-keeps-an-error-with-its-file` |
| `encoding-refusal-read` | `local-boundary.el` | killed | check-local-boundary.el: `scan-keeps-an-error-with-its-file` |
| `identity-conflict-ignored` | `local-boundary.el` | killed | check-local-boundary.el: `an-id-twice-in-one-file-is-a-conflict`, `scan-blocks-an-id-in-two-files` |
| `decode-misses-raw-bytes` | `local-boundary.el` | killed | check-local-boundary.el: `decode-agrees-with-the-contract`, `scan-keeps-an-error-with-its-file` |
| `decode-misses-crlf` | `local-boundary.el` | killed | check-local-boundary.el: `decode-agrees-with-the-contract` |
| `no-yield-between-chunks` | `local-boundary.el` | killed | check-local-boundary.el: `no-yield-inside-a-transaction`, `scan-2000-notes-in-chunks-with-no-mode-hook` |
| `hidden-buffer-runs-mode-hooks` | `local-boundary.el` | killed | check-local-boundary.el: `org-text-reads-each-file-own-keywords`, `scan-2000-notes-in-chunks-with-no-mode-hook` |
| `nested-read-runs-mode-hooks` | `local-boundary.el` | killed | check-local-boundary.el: `org-text-reads-each-file-own-keywords` |
| `nested-read-shares-the-buffer` | `local-boundary.el` | killed | check-local-boundary.el: `org-text-reads-each-file-own-keywords` |
| `org-options-never-read` | `local-boundary.el` | killed | check-local-boundary.el: `org-text-reads-each-file-own-keywords` |
| `org-options-never-dropped` | `local-boundary.el` | killed | check-local-boundary.el: `org-text-reads-each-file-own-keywords` |
| `scan-in-one-chunk` | `probe-save-recovery.el` | killed | check-local-boundary.el: `scan-2000-notes-in-chunks-with-no-mode-hook` |
| `scan-lists-by-pattern` | `probe-save-recovery.el` | killed | check-local-boundary.el: `scan-blocks-an-id-in-two-files`, `scan-reads-each-file-once`, `scan-survives-an-emacs-lock-file` |
| `conflicting-id-indexed` | `probe-save-recovery.el` | killed | check-local-boundary.el: `scan-blocks-an-id-in-two-files` |
| `status-without-ctime` | `local-boundary.el` | killed | check-local-boundary.el: `detect-reads-status-then-hash`, `unavailable-tree-marks-nothing-missing` |
| `every-file-hashed` | `local-boundary.el` | killed | check-local-boundary.el: `detect-reads-status-then-hash`, `own-write-is-not-an-external-change` |
| `touched-taken-for-changed` | `local-boundary.el` | killed | check-local-boundary.el: `detect-reads-status-then-hash`, `unavailable-tree-marks-nothing-missing` |
| `missing-not-reported` | `local-boundary.el` | killed | check-local-boundary.el: `detect-reads-status-then-hash`, `unavailable-tree-marks-nothing-missing` |
| `marker-not-checked` | `local-boundary.el` | killed | check-local-boundary.el: `unavailable-tree-marks-nothing-missing` |
| `empty-tree-taken-for-deletions` | `local-boundary.el` | killed | check-local-boundary.el: `unavailable-tree-marks-nothing-missing` |
| `own-write-not-recorded` | `local-boundary.el` | killed | check-local-boundary.el: `detect-reads-status-then-hash`, `own-write-is-not-an-external-change` |
| `rollback-taken-for-an-edit` | `local-boundary.el` | killed | check-local-boundary.el: `an-older-base-is-a-rollback`, `many-external-changes-are-held` |
| `rollback-judged-before-the-base` | `local-boundary.el` | killed | check-local-boundary.el: `an-older-base-is-a-rollback` |
| `rollback-uploaded` | `local-boundary.el` | killed | check-local-boundary.el: `many-external-changes-are-held` |
| `bulk-guard-off` | `local-boundary.el` | killed | check-local-boundary.el: `many-external-changes-are-held` |
| `bulk-guard-at-the-threshold` | `local-boundary.el` | killed | check-local-boundary.el: `many-external-changes-are-held` |
| `watch-reports-skipped-files` | `local-boundary.el` | killed | check-local-boundary.el: `notifications-name-the-changed-file` |
| `watch-top-directory-only` | `local-boundary.el` | killed | check-local-boundary.el: `notifications-name-the-changed-file` |
| `beat-clone-ignored` | `local-boundary.el` | killed | check-local-boundary.el: `own-heartbeat-ahead-is-watched-then-adopted` |
| `beat-stopped-kept` | `local-boundary.el` | killed | check-local-boundary.el: `two-running-clients-are-refused` |
| `beat-advance-ignored` | `local-boundary.el` | killed | check-local-boundary.el: `two-running-clients-are-refused` |
| `beat-never-stale` | `local-boundary.el` | killed | check-local-boundary.el: `two-running-clients-are-refused` |
| `beat-trusts-its-own-clock` | `local-boundary.el` | killed | check-local-boundary.el: `two-running-clients-are-refused` |
| `wait-wins-over-refuse` | `local-boundary.el` | killed | check-local-boundary.el: `two-running-clients-are-refused` |
| `beat-name-not-checked` | `local-boundary.el` | killed | check-local-boundary.el: `heartbeats-are-dot-files-the-scan-never-reads` |
| `same-file-by-name` | `probe-task-promotion.el` | killed | check-local-boundary.el: `promotion-refuses-one-file-under-two-names` |
| `dirty-capture-buffer-written` | `probe-task-promotion.el` | killed | check-local-boundary.el: `promotion-never-destroys-a-dirty-capture-buffer` |
| `stale-capture-buffer-written` | `probe-task-promotion.el` | killed | check-local-boundary.el: `promotion-reviews-a-stale-capture-buffer` |
| `promotion-ignores-the-live-buffer` | `probe-task-promotion.el` | killed | check-local-boundary.el: `promotion-never-destroys-a-dirty-capture-buffer` |
| `capture-target-not-recorded` | `probe-task-promotion.el` | killed | check-local-boundary.el: `promotion-follows-the-recorded-capture-target` |
| `subtree-dropped-at-the-final-commit` | `probe-task-promotion.el` | killed | check-local-boundary.el: `promotion-keeps-the-subtree-until-the-create-is-acknowledged` |
| `acknowledge-keeps-the-subtree` | `probe-task-promotion.el` | killed | check-local-boundary.el: `promotion-keeps-the-subtree-until-the-create-is-acknowledged` |
| `promotion-reads-by-list` | `probe-task-promotion.el` | killed | check-local-boundary.el: `prototypes-use-the-wrapper-the-cursor-and-truenames` |
| `B01-new-file-owner-only` | `local-boundary.el` | killed | check-local-boundary.el: `new-file-takes-the-default-modes` |
| `B02-hard-link-checked-on-the-link` | `local-boundary.el` | killed | check-local-boundary.el: `closed-file-write-refuses-a-hard-link` |
| `B03-temp-left-on-failure` | `local-boundary.el` | killed | check-local-boundary.el: `failed-write-leaves-no-temporary-file`, `write-refuses-a-file-changed-since-it-was-read` |
| `B04-bom-anywhere-refused` | `local-boundary.el` | killed | check-local-boundary.el: `decode-agrees-with-the-contract` |
| `B05-hash-prefix-is-auto-save` | `local-boundary.el` | killed | check-local-boundary.el: `scan-skips-lock-backup-and-conflict-files` |
| `B06-conflict-markers-any-order` | `local-boundary.el` | killed | check-local-boundary.el: `conflict-markers-only-in-git-order` |
| `B07-own-older-beat-refused` | `local-boundary.el` | killed | check-local-boundary.el: `two-running-clients-are-refused` |
| `B09-filetags-not-an-option` | `local-boundary.el` | killed | check-local-boundary.el: `org-text-reads-each-file-own-keywords` |
| `B10-id-twice-in-one-file-ok` | `local-boundary.el` | killed | check-local-boundary.el: `an-id-twice-in-one-file-is-a-conflict` |
| `B11-unreadable-tree-scanned` | `local-boundary.el` | killed | check-local-boundary.el: `unavailable-tree-marks-nothing-missing` |
| `B12-org-text-not-at-start` | `local-boundary.el` | killed | check-local-boundary.el: `org-text-reads-each-file-own-keywords` |
| `B13-beat-trailing-garbage` | `local-boundary.el` | killed | check-local-boundary.el: `heartbeats-are-dot-files-the-scan-never-reads` |
| `B17-memory-shared-with-caller` | `local-boundary.el` | killed | check-local-boundary.el: `peers-decide-keeps-its-hands-off-the-memory` |
| `coding-cookie-ignored` | `local-boundary.el` | killed | check-local-boundary.el: `read-text-refuses-a-coding-cookie` |
| `dos-line-ends-are-utf-8` | `local-boundary.el` | killed | check-local-boundary.el: `read-text-refuses-a-coding-cookie` |
| `cookie-by-name-only` | `local-boundary.el` | killed | check-local-boundary.el: `read-text-refuses-a-coding-cookie` |
| `status-after-the-read` | `local-boundary.el` | killed | check-local-boundary.el: `write-refuses-a-file-changed-since-it-was-read` |
| `version-ignores-the-inode` | `local-boundary.el` | killed | check-local-boundary.el: `write-refuses-a-file-changed-since-it-was-read` |
| `version-ignores-the-size` | `local-boundary.el` | killed | check-local-boundary.el: `write-refuses-a-file-changed-since-it-was-read` |
| `changed-underneath-written-anyway` | `local-boundary.el` | killed | check-local-boundary.el: `write-refuses-a-file-changed-since-it-was-read` |
| `receipt-from-the-disk-after-the-rename` | `local-boundary.el` | killed | check-local-boundary.el: `failed-write-restores-the-live-buffer`, `write-returns-what-it-wrote` |
| `exec-runs-a-read` | `local-boundary.el` | killed | check-local-boundary.el: `exec-only-writes` |
| `exec-returns-rows` | `local-boundary.el` | killed | check-local-boundary.el: `exec-only-writes` |
| `quoted-name-kept` | `local-boundary.el` | killed | check-local-boundary.el: `buffers-unquote-names-and-skip-remote-ones` |
| `remote-tree-asked` | `local-boundary.el` | killed | check-local-boundary.el: `unavailable-tree-marks-nothing-missing` |
| `conflict-copies-hidden` | `local-boundary.el` | killed | check-local-boundary.el: `scan-blocks-an-id-in-two-files` |
| `leftover-kept` | `local-boundary.el` | killed | check-local-boundary.el: `leftover-temporary-files-are-removed` |
| `leftover-in-use-removed` | `local-boundary.el` | killed | check-local-boundary.el: `leftover-temporary-files-are-removed` |
| `beat-file-before-counter` | `local-boundary.el` | killed | check-local-boundary.el: `beat-commits-its-counter-before-its-file` |
| `own-ahead-refused-at-once` | `local-boundary.el` | killed | check-local-boundary.el: `own-heartbeat-ahead-is-watched-then-adopted` |
| `own-ahead-never-adopted` | `local-boundary.el` | killed | check-local-boundary.el: `own-heartbeat-ahead-is-watched-then-adopted` |
| `conflict-copy-dropped` | `local-boundary.el` | killed | check-local-boundary.el: `heartbeats-are-dot-files-the-scan-never-reads` |
| `promotion-publishes-unsynced` | `probe-task-promotion.el` | killed | check-local-boundary.el: `promotion-syncs-before-it-commits` |
