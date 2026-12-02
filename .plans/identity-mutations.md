# Identity machine, shell and owner-lock mutation evidence

Mutants of the identity machine, [identity-machine.el](identity-machine.el), its shell,
[identity-shell.el](identity-shell.el), and the owner-lock probe,
[probe-owner-lock.el](probe-owner-lock.el), each run against the ERT suite in
[check-identity.el](check-identity.el) and then the probe. The ERT suite also holds
[identity.md](identity.md)'s supervisor tables to the machine. Rows whose names begin
with B, P or D are the read-only review's blind set of 2026-12-02, adapted where this
round rewrote the code.

119 mutants: 118 killed, 1 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `check-identity.el` 55 tests; `probe-owner-lock.el` passes.

## Survivors

| Mutant | File | Left to |
|---|---|---|
| `bind-takes-file-lock` | `identity-shell.el` | equivalent: the marker is made by a link, which takes no Emacs file lock, and the temporary file it links is named afresh by each call, so no other lock can meet it. Binding create-lockfiles keeps a passing `.#` link out of a synced tree; nothing in a batch Emacs can observe that link. |

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `verify-any-account` | `identity-machine.el` | killed | check-identity.el: `dispatch-needs-owner-and-account`, `doc-table-matches`, `keys-are-saved-for-the-scope-only` and 1 more |
| `relogin-any-account` | `identity-machine.el` | killed | check-identity.el: `dispatch-needs-owner-and-account`, `doc-table-matches`, `keys-are-saved-for-the-scope-only` and 2 more |
| `rotation-probe-any-account` | `identity-machine.el` | killed | check-identity.el: `dispatch-needs-owner-and-account`, `doc-table-matches`, `keys-are-saved-for-the-scope-only` |
| `relogin-other-account-key-kept` | `identity-machine.el` | killed | check-identity.el: `abandoned-keys-are-revoked-or-told`, `doc-table-matches`, `other-account-is-refused` |
| `key-for-another-host-sent` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `new-address-keeps-the-scope`, `requests-go-to-the-key-host` |
| `off-keeps-the-host` | `identity-machine.el` | killed | check-identity.el: `disable-from-every-phase`, `doc-phase-table-matches`, `doc-table-matches` and 3 more |
| `stale-login-any-host` | `identity-machine.el` | killed | check-identity.el: `doc-phase-table-matches`, `doc-table-matches`, `every-login-answer-is-settled` and 1 more |
| `disable-revokes-fresh-key` | `identity-machine.el` | killed | check-identity.el: `disable-from-every-phase`, `doc-table-matches`, `requests-go-to-the-key-host` |
| `login-ignores-the-wait` | `identity-machine.el` | killed | check-identity.el: `a-wait-survives-a-restart`, `doc-table-matches`, `login-only-on-command` |
| `rate-limit-sets-no-wait` | `identity-machine.el` | killed | check-identity.el: `a-wait-survives-a-restart`, `login-only-on-command` |
| `rate-limit-not-recorded` | `identity-machine.el` | killed | check-identity.el: `a-wait-survives-a-restart`, `doc-table-matches` |
| `enable-forgets-the-wait` | `identity-machine.el` | killed | check-identity.el: `a-wait-survives-a-restart`, `doc-table-matches`, `login-only-on-command` |
| `key-cap-waits` | `identity-machine.el` | killed | check-identity.el: `key-cap` |
| `wrong-password-waits` | `identity-machine.el` | killed | check-identity.el: `password-reset` |
| `B1-login-ok-overwrites` | `identity-machine.el` | killed | check-identity.el: `abandoned-keys-are-revoked-or-told`, `doc-table-matches`, `every-login-answer-is-settled` |
| `login-ok-any-token` | `identity-machine.el` | killed | check-identity.el: `every-login-answer-is-settled` |
| `login-refused-any-token` | `identity-machine.el` | killed | check-identity.el: `every-login-answer-is-settled` |
| `B4-revoke-failed-silent` | `identity-machine.el` | killed | check-identity.el: `abandoned-keys-are-revoked-or-told`, `doc-table-matches`, `pending-holds-only-this-accounts-keys` |
| `foreign-key-left-pending` | `identity-machine.el` | killed | check-identity.el: `abandoned-keys-are-revoked-or-told`, `doc-table-matches`, `pending-holds-only-this-accounts-keys` |
| `lock-refused-key-not-revoked` | `identity-machine.el` | killed | check-identity.el: `abandoned-keys-are-revoked-or-told`, `doc-table-matches`, `first-login-meets-an-owner` |
| `unsaved-key-kept` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `unsaved-login-key-is-revoked` |
| `save-before-record` | `identity-machine.el` | killed | check-identity.el: `first-login-binds-the-tree`, `keys-are-saved-for-the-scope-only` |
| `bind-refused-key-dropped` | `identity-machine.el` | killed | check-identity.el: `abandoned-keys-are-revoked-or-told`, `bind-refused-starts-again`, `doc-table-matches` |
| `own-key-unverified` | `identity-machine.el` | killed | check-identity.el: `pending-holds-only-this-accounts-keys` |
| `401-stays-signed-in` | `identity-machine.el` | killed | check-identity.el: `a-refused-key-is-never-sent-again`, `doc-table-matches`, `password-reset` |
| `401-dispatch-not-stopped` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `leaving-signed-in-stops-dispatch` |
| `B5-dead-key-not-forgotten` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `dropped-keys-are-forgotten` |
| `dead-key-stays-stored` | `identity-machine.el` | killed | check-identity.el: `a-refused-key-is-never-sent-again`, `doc-table-matches`, `other-account-is-refused` |
| `dead-key-not-pending` | `identity-machine.el` | killed | check-identity.el: `a-refused-key-is-never-sent-again`, `doc-table-matches`, `password-reset` and 2 more |
| `offline-start-dispatches` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `offline-start` |
| `account-lost-no-timer` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `no-wait-without-a-request`, `offline-start` and 1 more |
| `B2-key-found-asks-nothing` | `identity-machine.el` | killed | check-identity.el: `doc-phase-table-matches`, `doc-table-matches`, `no-wait-without-a-request` and 1 more |
| `B3-login-ok-asks-nothing` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `no-wait-without-a-request`, `waiting-ends-by-answers-alone` |
| `store-opened-reads-no-key` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `no-wait-without-a-request`, `not-owner-retries-quietly` and 1 more |
| `logout-dispatch-not-stopped` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `leaving-signed-in-stops-dispatch`, `logout` |
| `dispatch-before-new-session` | `identity-machine.el` | killed | check-identity.el: `dispatch-needs-owner-and-account`, `doc-table-matches`, `exploration-closes` |
| `sign-in-without-revoking-pending` | `identity-machine.el` | killed | check-identity.el: `doc-phase-table-matches`, `doc-table-matches`, `new-address-keeps-the-scope` |
| `B7-sign-in-keeps-rotation-record` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `rotation-answered`, `rotation-record-is-cleared` |
| `B6-rotate-unrecorded` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `rotation-record-is-cleared` |
| `login-while-signed-in` | `identity-machine.el` | killed | check-identity.el: `doc-phase-table-matches`, `doc-table-matches`, `dropped-keys-are-forgotten` and 3 more |
| `lock-refused-signs-out` | `identity-machine.el` | killed | check-identity.el: `dispatch-needs-owner-and-account`, `doc-phase-table-matches`, `doc-table-matches` and 5 more |
| `tree-conflict-keeps-the-lock` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `tree-conflict-and-adopt` |
| `back-ignores-the-lock` | `identity-machine.el` | killed | check-identity.el: `doc-phase-table-matches`, `doc-table-matches`, `key-cap` and 4 more |
| `persist-after-release` | `identity-machine.el` | killed | check-identity.el: `persistent-effects-need-the-lock` |
| `lost-lock-still-persists` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `lock-lost-stops-everything` |
| `disable-keeps-the-lock` | `identity-machine.el` | killed | check-identity.el: `disable-from-every-phase`, `doc-table-matches`, `lock-lost-stops-everything` |
| `disable-no-new-session` | `identity-machine.el` | killed | check-identity.el: `disable-from-every-phase`, `doc-table-matches`, `lock-lost-stops-everything` |
| `lock-lost-ignored` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `lock-lost-stops-everything` |
| `timer-start-reads-the-key` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `not-owner-retries-quietly` |
| `tick-starts-loudly` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `not-owner-retries-quietly` |
| `adopt-forgotten` | `identity-machine.el` | killed | check-identity.el: `tree-conflict-and-adopt` |
| `repair-keeps-the-marker` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `marker-invalid-and-repair` |
| `failure-is-a-dead-end` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `every-pair-handled-or-ignored`, `exploration-closes` and 2 more |
| `enable-does-nothing` | `identity-machine.el` | killed | check-identity.el: `a-refused-key-is-never-sent-again`, `a-wait-survives-a-restart`, `bind-refused-starts-again` and 21 more |
| `ignored-twice` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `every-pair-handled-or-ignored`, `ignored-events-change-nothing` |
| `ignored-event-tells` | `identity-machine.el` | killed | check-identity.el: `ignored-events-change-nothing`, `rotation-reply-lost` |
| `unknown-event-ignored` | `identity-machine.el` | killed | check-identity.el: `unknown-event-signals` |
| `step-mutates-its-state` | `identity-machine.el` | killed | check-identity.el: `doc-phase-table-matches`, `doc-table-matches`, `every-state-has-a-way-out` and 7 more |
| `retry-names-no-lock` | `identity-machine.el` | killed | check-identity.el: `doc-table-matches`, `effects-are-named`, `not-owner-retries-quietly` |
| `tell-unnamed` | `identity-machine.el` | killed | check-identity.el: `effects-are-named` |
| `account-id-any-length` | `identity-shell.el` | killed | check-identity.el: `account-id-form` |
| `marker-without-newline` | `identity-shell.el` | killed | check-identity.el: `marker-binds-once`, `marker-is-read-strictly` |
| `P5-bind-overwrites` | `identity-shell.el` | killed | check-identity.el: `marker-binds-once` |
| `bind-trusts-account` | `identity-shell.el` | killed | check-identity.el: `marker-binds-once` |
| `inside-by-name` | `identity-shell.el` | killed | check-identity.el: `data-dir-placement`, `tree-overlap` |
| `data-dir-around-tree-ok` | `identity-shell.el` | killed | check-identity.el: `data-dir-placement` |
| `sync-marker-ignored` | `identity-shell.el` | killed | check-identity.el: `data-dir-placement` |
| `overlap-one-way` | `identity-shell.el` | killed | check-identity.el: `tree-overlap` |
| `floor-29` | `identity-shell.el` | killed | check-identity.el: `version-floor` |
| `no-sqlite-ok` | `identity-shell.el` | killed | check-identity.el: `version-floor` |
| `500-is-refused` | `identity-shell.el` | killed | check-identity.el: `login-outcomes` |
| `debug-left-on` | `identity-shell.el` | killed | check-identity.el: `key-never-logged` |
| `cache-left-on` | `identity-shell.el` | killed | check-identity.el: `key-never-logged` |
| `read-ignores-user` | `identity-shell.el` | killed | check-identity.el: `key-by-id` |
| `save-without-read-back` | `identity-shell.el` | killed | check-identity.el: `key-read-back` |
| `drop-claims-deleted` | `identity-shell.el` | killed | check-identity.el: `key-drop-is-truthful` |
| `gpg-counted-plaintext` | `identity-shell.el` | killed | check-identity.el: `plaintext-target` |
| `lock-normal-mode` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `lock-busy-waits` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `store-busy-zero` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `store-busy-long` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `pragma-not-read-back` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `busy-is-any-error` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `busy-is-locked-error-only` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `busy-message-unread` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `rows-via-execute` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `rows-via-select` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `scope-dir-not-private` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `P1-no-owner-token` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `token-not-read-back` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `token-read-from-cache` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `held-by-existence` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `no-identity-recheck` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `guard-not-installed` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `guard-lets-insert` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `guard-is-a-file-error` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `guard-left-after-release` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `tree-lock-commits` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `take-keeps-scope-on-tree-refusal` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `store-rollback-journal` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `P4-store-sync-normal` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `store-tree-ignored` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `P2-hook-catches-errors-only` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `hook-marks-pending-after` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `hook-ignores-the-lock` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `hook-ignores-ownership` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `hook-forgets-success` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `P3-retry-drops-failures` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `retry-keeps-everything` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `freed-without-kill` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `reader-does-not-read` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `wal-holder-normal-locking` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `bind-wrapper-skips-tree-lock` | `probe-owner-lock.el` | killed | probe-owner-lock.el: `(assertion)` |
| `D1-doc-401-keeps-sending` | `identity.md` | killed | check-identity.el: `doc-table-matches` |
| `D2-doc-verifying-sends-everything` | `identity.md` | killed | check-identity.el: `doc-phase-table-matches` |
| `doc-401-next-wrong` | `identity.md` | killed | check-identity.el: `doc-table-matches` |
| `doc-ignored-event-missing` | `identity.md` | killed | check-identity.el: `doc-table-matches` |
| `doc-lock-column-wrong` | `identity.md` | killed | check-identity.el: `doc-phase-table-matches` |
