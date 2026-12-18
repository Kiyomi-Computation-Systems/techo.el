# Slice 0k's shell: mutation evidence

Mutants of the shell's production Elisp, [techo-note.el](../techo-note.el),
[techo-http.el](../techo-http.el), [techo-sync.el](../techo-sync.el) and
[techo-store.el](../techo-store.el), each run against the shell's ERT suites:
[techo-note-test.el](../test/techo-note-test.el) (held to the Org contract's prototype),
[techo-http-test.el](../test/techo-http-test.el) (url.el against a loopback server
written in the spec),
[techo-sync-test.el](../test/techo-sync-test.el) (the shell through a fake transport),
[techo-sync-trace-test.el](../test/techo-sync-trace-test.el) (the sync's facts and values
held to every step of the models' named traces),
[techo-create-trace-test.el](../test/techo-create-trace-test.el) (the create's, likewise),
[techo-upload-trace-test.el](../test/techo-upload-trace-test.el) (the upload's, likewise) and
[techo-feed-trace-test.el](../test/techo-feed-trace-test.el) (the feed's pure functions held
to the incoming core's named specs for pages, heads and purges).
No Techo server: the end-to-end run and its deliberate breakages are
[one-note.md](one-note.md)'s.

1102 mutants: 1100 killed, 2 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `shell-ert` 692 tests.

## Survivors

| Mutant | File | Left to |
|---|---|---|
| `dead-stored-key-sent-again` | `techo-sync.el` | equivalent since M1b3b: a login reads a stored key only by the user the store names, and a key marked dead is never the one named, so the check on :dead can no longer be reached with a dead key; it stays as a backstop. |
| `store-ids-unsorted` | `techo-store.el` | equivalent here: the order only picks which of two Notes due at once goes first, and no rule of this slice orders Notes; M1's operation queue (operations.md) does, with specs of its own. Since M1a SQLite reads the IDs through the primary key's index, in order, with or without ORDER BY. |

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `note-at-dropped` | `techo-note.el` | killed | shell-ert: `note-test-agrees-with-the-prototype`, `note-test-injects-a-remote-value`, `note-test-injects-props-and-a-first-title` and 11 more |
| `note-title-not-trimmed` | `techo-note.el` | killed | shell-ert: `note-test-agrees-with-the-prototype`, `note-test-enrols-a-plain-file`, `note-test-holds-every-script` and 175 more |
| `note-techo-id-in-slice` | `techo-note.el` | killed | shell-ert: `note-test-names-each-slice-limit` |
| `note-title-twice-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-agrees-with-the-prototype`, `note-test-contract-refusals` |
| `note-tags-never-written` | `techo-note.el` | killed | shell-ert: `note-test-holds-every-script`, `note-test-injects-a-remote-value`, `note-test-injects-props-and-a-first-title` and 115 more |
| `note-new-title-last` | `techo-note.el` | killed | shell-ert: `note-test-injects-props-and-a-first-title` |
| `note-body-clock-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-inject-refuses-what-org-would-misread`, `sync-test-restore-text-refusals-are-said-plainly` |
| `note-enrol-no-content-type` | `techo-note.el` | killed | shell-ert: `note-test-enrols-a-plain-file`, `sync-test-an-undo-of-a-deleted-file-says-so`, `sync-test-restore-text-is-enrolments-drawer-and-the-servers-version` |
| `note-crlf-accepted` | `techo-note.el` | killed | shell-ert: `note-test-decodes-strict-utf-8`, `sync-test-a-resolve-refused-changes-nothing` |
| `note-coding-cookie-ignored` | `techo-note.el` | killed | shell-ert: `note-test-reads-a-file-and-refuses-a-cookie` |
| `note-decoded-as-latin-1` | `techo-note.el` | killed | shell-ert: `note-test-a-small-change-of-a-large-note-keeps-the-view`, `note-test-decodes-strict-utf-8`, `note-test-holds-every-script` and 4 more |
| `note-mode-not-kept` | `techo-note.el` | killed | shell-ert: `note-test-writes-exact-bytes-with-no-hook` |
| `note-changed-underneath-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-write-refuses-a-file-changed-since-the-read` |
| `note-no-directory-sync` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-sync-says-the-file-is-replaced`, `note-test-a-save-after-a-racing-write-is-questioned`, `note-test-a-sync-program-that-exits-non-zero-has-failed` and 29 more |
| `note-failed-sync-is-a-failed-write` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-sync-says-the-file-is-replaced`, `note-test-a-sync-program-that-exits-non-zero-has-failed`, `note-test-a-write-inside-a-write-is-refused` and 12 more |
| `note-buffers-by-name` | `techo-note.el` | killed | shell-ert: `note-test-finds-a-buffer-by-the-file-its-name-holds-now`, `note-test-finds-a-buffer-through-a-symlink`, `note-test-finds-a-buffer-under-a-quoted-name` and 14 more |
| `note-buffers-by-the-recorded-number` | `techo-note.el` | killed | shell-ert: `note-test-finds-a-buffer-by-the-file-its-name-holds-now`, `sync-test-the-buffer-of-a-moved-file-is-not-edited` |
| `note-sync-failure-ignored` | `techo-note.el` | killed | shell-ert: `note-test-a-sync-program-that-exits-non-zero-has-failed` |
| `note-inject-roundtrip-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-inject-refuses-what-org-would-misread` |
| `note-project-kind-accepted` | `techo-note.el` | killed | shell-ert: `note-test-agrees-with-the-prototype`, `note-test-names-each-slice-limit` |
| `note-head-counted-after-it-is-reversed` | `techo-note.el` | killed | shell-ert: `note-test-a-comment-head-of-two-lines-is-not-the-body` |
| `note-enrol-comments-reversed` | `techo-note.el` | killed | shell-ert: `note-test-enrols-a-plain-file` |
| `http-header-case-kept` | `techo-http.el` | killed | shell-ert: `http-test-reads-an-answer`, `http-test-reads-headers-as-url-el-leaves-them`, `http-test-reads-the-restore-mark` and 1 more |
| `http-crlf-only-headers` | `techo-http.el` | killed | shell-ert: `http-test-reads-headers-as-url-el-leaves-them`, `http-test-url-carries-the-mark-both-ways`, `http-test-url-sends-text-that-is-not-ascii` |
| `http-invalid-json-is-nil` | `techo-http.el` | killed | shell-ert: `http-test-refuses-what-is-no-answer` |
| `http-no-content-type` | `techo-http.el` | killed | shell-ert: `http-test-builds-a-request`, `http-test-sends-the-mark-the-caller-gives` |
| `url-first-header-dropped` | `techo-http.el` | killed | shell-ert: `http-test-url-sends-text-that-is-not-ascii` |
| `http-no-expect-header` | `techo-http.el` | killed | shell-ert: `http-test-writes-curl-a-config` |
| `http-vertical-tab-raw` | `techo-http.el` | killed | shell-ert: `http-test-writes-curl-a-config` |
| `http-request-changed` | `techo-http.el` | killed | shell-ert: `http-test-sends-through-the-chosen-transport`, `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-401-or-a-refusal-says-no-end` and 309 more |
| `http-interim-not-skipped` | `techo-http.el` | killed | shell-ert: `http-test-reads-an-answer` |
| `http-header-check-dropped` | `techo-http.el` | killed | shell-ert: `http-test-no-failure-carries-the-key`, `http-test-sendable-is-unibyte-or-refused` |
| `http-url-debug-ignored` | `techo-http.el` | killed | shell-ert: `http-test-url-refuses-while-url-debug-is-on` |
| `url-no-timeout` | `techo-http.el` | killed | shell-ert: `http-test-url-closes-a-request-with-no-answer` |
| `http-curl-reads-curlrc` | `techo-http.el` | killed | shell-ert: `http-test-curl-reads-no-curlrc` |
| `http-curl-stderr-kept` | `techo-http.el` | killed | shell-ert: `http-test-no-failure-carries-the-key` |
| `http-redact-skips-body` | `techo-http.el` | killed | shell-ert: `http-test-no-failure-carries-the-key` |
| `http-redact-bare-key-kept` | `techo-http.el` | killed | shell-ert: `http-test-no-failure-carries-the-key` |
| `sync-412-is-a-refusal` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-events`, `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-412-reads-the-head` and 66 more |
| `sync-refused-send-is-lost` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-transport-stops-without-the-key`, `sync-test-answers-become-events` |
| `sync-echo-always` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-states`, `sync-test-a-401-or-a-refusal-says-no-end` and 59 more |
| `sync-live-ignores-the-token` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-states`, `sync-test-facts-of-a-create-answer` and 4 more |
| `sync-resume-keeps-the-count` | `techo-sync.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-lookup-unanswered-is-asked-again-within-the-budget`, `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so` and 6 more |
| `sync-stall-keeps-its-first-reason` | `techo-sync.el` | killed | shell-ert: `sync-test-the-sync-on-keys-no-named-trace-reaches`, `sync-trace-test-values` |
| `sync-the-mark-due-on-is-old` | `techo-sync.el` | killed | shell-ert: `sync-test-a-probe-answered-while-a-sync-is-due-changes-nothing`, `sync-test-the-sync-on-keys-no-named-trace-reaches` |
| `resume-keeps-a-waiting-creates-count` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-a-resume-gives-a-waiting-create-a-new-budget`, `sync-test-the-head-reads-budget-spent-says-to-resume` |
| `sync-attempt-without-hash` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-a-note-the-restore-changed-with-no-edit-is-taken`, `sync-test-a-note-to-take-whose-write-is-held-is-read-again` and 5 more |
| `sync-base-from-any-answer` | `techo-sync.el` | killed | shell-ert: `create-trace-test-states`, `create-trace-test-values`, `sync-test-values-only-for-our-own-live-answer` |
| `holds-ignores-title` | `techo-sync.el` | killed | shell-ert: `create-trace-test-other-facts`, `create-trace-test-states`, `sync-test-a-refusal-waits-for-a-save-that-differs` and 5 more |
| `sync-pending-against-the-base` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-410-showing-a-new-mark-starts-again-once` and 313 more |
| `sync-v7-says-4` | `techo-sync.el` | killed | shell-ert: `sync-test-an-enrolment-whose-lock-is-lost-leaves-the-buffer`, `sync-test-enrol-refuses-a-local-trash-file`, `sync-test-enrolling-a-read-only-buffer-changes-nothing` and 2 more |
| `sync-cursor-bound-off-by-one` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-refusals`, `sync-test-checks-a-page` |
| `sync-held-strictly` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `sync-test-what-the-feed-does-with-an-item` |
| `pending-not-checked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-review-keeps-the-version-it-was-decided-on`, `sync-test-a-trash-read-after-the-note-changed-is-not-taken-so`, `sync-test-move-owed-none-while-the-note-holds-itself` and 2 more |
| `sync-in-flight-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-move-owed-none-while-the-note-holds-itself`, `sync-test-what-the-feed-does-with-an-item` |
| `sync-an-effect-unhandled` | `techo-sync.el` | killed | shell-ert: `sync-test-every-reachable-row-is-handled` |
| `sync-a-mark-fact-uncomputed` | `techo-sync.el` | killed | shell-ert: `sync-test-every-reachable-row-is-handled` |
| `sync-create-without-if-none-match` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-create-goes-again-with-the-new-mark`, `sync-test-a-save-creates`, `sync-test-two-new-notes-are-created` |
| `sync-echo-not-logged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-creates` |
| `sync-if-match-off-by-one` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore` and 45 more |
| `sync-put-without-body` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore` and 46 more |
| `sync-refusal-not-given-up` | `techo-sync.el` | killed | shell-ert: `create-trace-test-states`, `create-trace-test-values`, `sync-test-a-412-looks-up-the-id-given-up-before-it-merges` and 16 more |
| `sync-stop-changes-the-state` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-a-5xx-in-the-hold-reads-the-node-again` and 44 more |
| `sync-partial-save-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-is-taken-whole-or-not-at-all` |
| `sync-only-the-first-change` | `techo-sync.el` | killed | shell-ert: `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-later-save-replaces`, `sync-test-a-refusal-waits-for-a-save-that-differs` and 5 more |
| `sync-415-is-a-fault` | `techo-sync.el` | killed | shell-ert: `sync-test-an-unknown-answer-stops`, `sync-test-answers-become-events` |
| `sync-no-answer-is-a-fault` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-resent-waits-longer-each-time`, `sync-test-a-create-with-no-answer-stalls-at-the-budget`, `sync-test-a-held-write-the-backup-kept-stops-truthfully` and 5 more |
| `sync-no-backoff` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-resent-waits-longer-each-time`, `sync-test-a-lost-create-waits-for-its-own-wait-and-the-client-s` |
| `sync-budget-spent-late` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-holds-every-note-with-a-request-out`, `sync-test-a-resume-asked-meanwhile-is-kept`, `sync-test-a-resume-in-the-hold-reads-the-node-again` and 6 more |
| `sync-stall-reason-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-stalls-and-says-log-in`, `sync-test-a-resume-in-the-hold-reads-the-node-again`, `sync-test-an-echo-on-a-401-is-read-for-nothing` |
| `sync-tags-never-acknowledged` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-step-records`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore` and 13 more |
| `sync-props-change-sent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-props-change-stops-an-upload`, `sync-test-a-stopped-note-holds-only-itself`, `sync-test-a-stopped-note-in-review-is-resumed-then-resolved` and 2 more |
| `sync-save-clears-live` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-a-reorder-while-a-put-is-out`, `sync-test-a-reorder-while-held-looking` and 5 more |
| `sync-stopped-answer-dropped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resume-in-the-hold-reads-the-node-again`, `sync-test-a-stopped-412-reads-the-head-once-resumed`, `sync-test-a-stopped-note-takes-the-restore-and-sends-nothing` and 1 more |
| `sync-answer-keeps-in-flight` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-blocked-undo-changes-nothing` and 105 more |
| `sync-malformed-answer-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-handler-error-stops-the-note-to-resume` |
| `sync-resume-keeps-the-stop` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-create-answer-not-techos-is-a-fault` and 27 more |
| `sync-copy-replaces-the-record` | `techo-sync.el` | killed | shell-ert: `sync-test-a-conflict-is-settled-only-under-the-lock`, `sync-test-a-copy-of-a-note-blocks-both`, `sync-test-a-held-note-behind-is-told-at-the-poll-and-not-read` and 4 more |
| `sync-move-is-a-new-note` | `techo-sync.el` | killed | shell-ert: `sync-test-a-moved-note-keeps-its-record`, `sync-test-the-buffer-of-a-moved-file-is-not-edited` |
| `sync-never-reads-the-node` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-its-old-name-is-retired` and 48 more |
| `sync-race-not-redecided` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-during-the-node-read-holds-only-its-note` |
| `sync-agreed-is-the-server-value` | `techo-sync.el` | killed | shell-ert: `sync-test-a-remote-body-without-a-newline-sends-nothing`, `sync-test-a-write-recovered-under-an-old-mark-is-to-settle-again` |
| `sync-open-buffer-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-buffer-unlike-its-file-holds-its-note`, `sync-test-a-catch-up-read-a-down-server-fails-still-asks-the-page` and 24 more |
| `sync-disk-hash-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-changed-on-disk-holds-only-its-note`, `sync-test-a-write-cut-and-then-changed-is-dropped-at-open` |
| `sync-gone-file-unnamed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-file-of-a-note-in-merging-says-what-holds-it`, `sync-test-a-gone-file-holds-only-its-note`, `sync-test-a-write-cut-and-then-changed-is-dropped-at-open` |
| `sync-feed-error-swallowed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-start-again-cut-short-changes-nothing`, `sync-test-any-error-in-a-page-stops-the-feed-once` |
| `base-before-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-failed-sync-holds-only-its-note`, `sync-test-a-failed-write-holds-only-its-note` and 5 more |
| `sync-unsynced-write-told-as-failed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-failed-sync-holds-only-its-note`, `sync-test-a-failed-sync-still-refreshes-the-buffer` |
| `sync-poll-wipes-the-page` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-note-no-longer-behind-at-its-turn-is-not-read`, `sync-test-a-poll-during-a-page-is-kept` and 2 more |
| `sync-410-unnamed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-a-cursor-latest-just-gave-that-expires-stops-the-feed`, `sync-test-a-latest-with-no-cursor-ends-the-feeds-turn` and 18 more |
| `sync-caught-up-by-count` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-caught-up`, `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged`, `sync-test-checks-a-page` and 1 more |
| `sync-cursor-not-moved` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-blocked-write-holds-its-note-before-the-read` and 87 more |
| `sync-key-under-the-account` | `techo-sync.el` | killed | shell-ert: `sync-test-a-first-login-makes-the-scope`, `sync-test-a-key-a-login-replaces-is-revoked`, `sync-test-a-login-reads-no-key-the-store-does-not-name` and 7 more |
| `sync-forgets-every-cached-secret` | `techo-sync.el` | killed | shell-ert: `sync-test-logs-in-and-keeps-the-key-out-of-logs` |
| `sync-stored-key-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-key-a-login-replaces-is-revoked`, `sync-test-a-later-session-uses-the-stored-key`, `sync-test-a-login-reads-the-stores-own-key` and 8 more |
| `sync-refused-key-is-lost` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-key-is-left-for-revoking-till-it-signs-in`, `sync-test-a-refused-stored-key-logs-in-again` |
| `sync-wrong-password-lost` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope`, `sync-test-a-wrong-password-is-told` |
| `sync-enrol-without-hook` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-opened-after-the-deletion-is-to-be-killed`, `sync-test-a-buffer-opened-while-the-restore-is-read-holds-it`, `sync-test-a-deleted-file-of-a-note-in-merging-says-what-holds-it` and 47 more |
| `sync-forget-keeps-the-hook` | `techo-sync.el` | killed | shell-ert: `sync-test-enrolment-adds-a-drawer-and-a-save-sends` |
| `sync-enrol-refusal-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-enrolment-leaves-the-buffer` |
| `sync-hook-calls-truename` | `techo-sync.el` | killed | shell-ert: `sync-test-the-save-hook-is-cheap` |
| `sync-hook-looks-at-remote` | `techo-sync.el` | killed | shell-ert: `sync-test-the-save-hook-is-cheap` |
| `sync-logs-unbounded` | `techo-sync.el` | killed | shell-ert: `sync-test-the-logs-are-bounded` |
| `sync-log-follows-the-quoting-style` | `techo-sync.el` | killed | shell-ert: `sync-test-the-log-keeps-its-apostrophes-straight` |
| `sync-resume-not-autoloaded` | `techo-sync.el` | killed | shell-ert: `sync-test-settings-and-commands-are-declared` |
| `mark-read-in-any-case` | `techo-http.el` | killed | shell-ert: `http-test-reads-the-restore-mark` |
| `sync-landed-said-unanswered` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-write-the-backup-kept-stops-truthfully` |
| `sync-budget-spent-said-unanswered` | `techo-sync.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-create-refused-at-its-budget-stalls`, `sync-test-a-held-create-goes-again-with-the-new-mark` and 7 more |
| `sync-why-says-nil` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-archived-or-moved-is-a-hand-off-that-stops` |
| `sync-resume-replaces-a-held-stop` | `techo-sync.el` | killed | shell-ert: `sync-test-resuming-a-stalled-sync-keeps-a-held-notes-stop` |
| `sync-resume-clears-a-stop-it-cannot-carry-on` | `techo-sync.el` | killed | shell-ert: `sync-test-a-given-up-write-found-landed-stops-saying-so`, `sync-test-a-head-archived-or-moved-is-a-hand-off-that-stops`, `sync-test-a-held-write-the-backup-kept-stops-truthfully` |
| `review-asitwas-no-tags` | `techo-sync.el` | killed | shell-ert: `sync-test-the-node-as-it-was-is-everything-a-read-shows`, `sync-test-what-a-read-settles-after-starting-again` |
| `review-asitwas-rev-title-body` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-s-review-says-a-change-of-life`, `sync-test-the-node-as-it-was-is-everything-a-read-shows`, `sync-test-what-a-read-settles-after-starting-again` |
| `review-fanout-first-only` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-holds-every-note-with-a-request-out` |
| `review-asking-own-first` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-given-up-write-found-landed-stops-saying-so`, `sync-test-a-held-lookup-asks-the-given-up-ids-first` and 7 more |
| `review-restore-no-given-up-reset` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-asks-every-given-up-id-anew`, `upload-trace-test-step-records`, `upload-trace-test-values` |
| `review-create-unmarked-never` | `techo-sync.el` | killed | shell-ert: `create-trace-test-unmarked`, `sync-test-a-creates-restored-refusal-with-no-mark-brings-a-sync` |
| `sync-pending-in-every-state` | `techo-sync.el` | killed | shell-ert: `sync-test-a-handler-error-stops-the-note-to-resume`, `sync-test-a-resume-asked-meanwhile-is-kept`, `sync-test-an-answer-showing-a-mark-left-behind-is-dropped` and 4 more |
| `sync-stray-facts-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-fact-no-model-computes-for-the-event-stops`, `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change`, `sync-test-a-note-behind-a-waiting-note-is-sent` and 1 more |
| `sync-echo-read-on-a-401` | `techo-sync.el` | killed | shell-ert: `sync-test-an-echo-on-a-401-is-read-for-nothing` |
| `sync-syncing-on-a-save` | `techo-sync.el` | killed | shell-ert: `sync-test-nothing-is-sent-while-the-sync-is-due`, `sync-test-the-sync-stalls-after-four-reads-with-no-mark` |
| `mark-every-412-restored` | `techo-http.el` | killed | shell-ert: `create-trace-test-answer-events`, `http-test-knows-a-restored-refusal`, `sync-test-a-412-looks-up-the-id-given-up-before-it-merges` and 66 more |
| `mark-never-sent` | `techo-http.el` | killed | shell-ert: `http-test-sends-the-mark-the-caller-gives`, `http-test-url-carries-the-mark-both-ways`, `sync-test-a-412-looks-up-the-id-given-up-before-it-merges` and 53 more |
| `mark-put-without-base-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again` and 47 more |
| `mark-create-without-synced` | `techo-sync.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-held-create-goes-again-with-the-new-mark`, `sync-test-a-save-creates` and 5 more |
| `mark-restored-not-named` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-events`, `sync-test-a-base-read-before-the-sync-is-held-at-its-refusal`, `sync-test-a-creates-restored-refusal-with-no-mark-brings-a-sync` and 4 more |
| `mark-synced-from-the-answer` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restored-refusal-stripped-of-its-mark-brings-a-sync`, `sync-test-a-resume-asked-meanwhile-is-kept`, `sync-test-a-start-again-cut-before-latest-is-taken-up-at-sign-in` and 7 more |
| `mark-notes-send-while-stalled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-behind-a-stalled-sync-says-how-to-go-on`, `sync-test-the-sync-stalls-after-four-reads-with-no-mark` |
| `mark-syncing-answer-taken` | `techo-sync.el` | killed | shell-ert: `create-trace-test-set-aside`, `upload-trace-test-set-aside` |
| `mark-old-answer-taken` | `techo-sync.el` | killed | shell-ert: `create-trace-test-set-aside`, `sync-test-an-answer-showing-a-mark-left-behind-is-dropped`, `upload-trace-test-set-aside` |
| `mark-new-answer-taken` | `techo-sync.el` | killed | shell-ert: `create-trace-test-set-aside`, `sync-test-a-reorder-after-a-restore-learnt-at-rest`, `sync-test-a-restore-learnt-while-looking-holds-the-request` and 3 more |
| `mark-old-is-new` | `techo-sync.el` | killed | shell-ert: `sync-test-a-feed-page-waits-for-the-sync`, `sync-test-a-late-answer-in-the-hold-reads-the-node-again`, `sync-test-an-answer-showing-a-mark-left-behind-is-dropped` and 4 more |
| `mark-unmarked-restored-ignored` | `techo-sync.el` | killed | shell-ert: `create-trace-test-unmarked`, `sync-test-a-creates-restored-refusal-with-no-mark-brings-a-sync`, `sync-test-a-restored-refusal-stripped-of-its-mark-brings-a-sync` and 1 more |
| `mark-left-keeps-the-read` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again` and 54 more |
| `mark-old-round-decides` | `techo-sync.el` | killed | shell-ert: `sync-test-a-read-of-an-earlier-round-decides-nothing`, `sync-test-the-syncs-facts-come-from-the-record-and-the-answer`, `sync-trace-test-read-facts` |
| `mark-sync-budget-late` | `techo-sync.el` | killed | shell-ert: `sync-test-the-sync-stalls-after-four-reads-with-no-mark`, `sync-test-the-syncs-dispatch-facts-come-from-its-count`, `sync-trace-test-dispatch-facts` |
| `mark-sync-401-unseen` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-to-the-syncs-read-stalls-it`, `sync-test-a-login-resumes-a-sync-a-401-stalled`, `sync-test-the-syncs-facts-come-from-the-record-and-the-answer` and 1 more |
| `mark-restore-not-learned` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-a-502-or-429-to-a-head-read-is-a-fault` and 30 more |
| `mark-as-it-was-by-revision` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-hold-s-review-ends-at-another-restore`, `sync-test-a-hold-s-review-says-a-change-of-life` and 10 more |
| `mark-base-mark-unwritten` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-base-read-before-the-sync-is-held-at-its-refusal` and 11 more |
| `mark-hold-unset` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-412-review-ends-at-a-restore` and 33 more |
| `mark-base-never-stale` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-502-or-429-to-a-head-read-is-a-fault` and 68 more |
| `mark-given-up-kept-at-the-hold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-base-read-before-the-sync-is-held-at-its-refusal`, `sync-test-a-restore-asks-every-given-up-id-anew`, `sync-test-writes-carry-the-mark` and 2 more |
| `mark-stall-stage-unchanged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stalled-note-held-at-a-restore-resumes-with-its-read`, `upload-trace-test-step-records`, `upload-trace-test-values` |
| `mark-owed-sent-while-stopped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stopped-note-takes-the-restore-and-sends-nothing` |
| `mark-feed-takes-a-new-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-feed-page-waits-for-the-sync`, `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged` and 4 more |
| `mark-feed-takes-an-old-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-feed-page-waits-for-the-sync` |
| `mark-handoff-base-unmarked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-401-to-the-syncs-read-stalls-it`, `sync-test-a-412-looks-up-the-id-given-up-before-it-merges` and 177 more |
| `mark-dropped-answer-resent-at-once` | `techo-sync.el` | killed | shell-ert: `sync-test-backoffs-of-the-mark` |
| `mark-sync-read-again-at-once` | `techo-sync.el` | killed | shell-ert: `sync-test-backoffs-of-the-mark` |
| `mark-sync-resume-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-resuming-a-stalled-sync-keeps-a-held-notes-stop`, `sync-test-the-sync-stalls-after-four-reads-with-no-mark` |
| `hold-read-not-due-again` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-a-resume-in-the-hold-reads-the-node-again` |
| `hold-budget-said-unanswered` | `techo-sync.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-late-answer-in-the-hold-reads-the-node-again`, `sync-test-a-lookups-plain-404-is-a-fault` and 2 more |
| `hold-timeout-row-sends-nothing` | `techo-machine.el` | killed | shell-ert: `sync-test-a-late-answer-in-the-hold-reads-the-node-again`, `sync-test-a-timeout-in-the-hold-reads-the-node-again`, `upload-trace-test-step-records` |
| `hold-create-timeout-row-removed` | `techo-machine.el` | killed | shell-ert: `create-trace-test-states`, `sync-test-a-timeout-in-the-hold-reads-the-node-again` |
| `hold-fault-row-removed` | `techo-machine.el` | killed | shell-ert: `sync-test-a-502-or-429-to-a-head-read-is-a-fault`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-resume-in-the-hold-reads-the-node-again` and 1 more |
| `hold-save-row-ends-the-hold` | `techo-machine.el` | killed | shell-ert: `sync-test-a-save-in-the-hold-is-kept-and-sent-after-it`, `upload-trace-test-step-records` |
| `hold-second-restore-row-removed` | `techo-machine.el` | killed | shell-ert: `sync-test-a-restore-learnt-while-looking-holds-the-request`, `sync-test-a-second-restore-in-the-hold-holds-it-again`, `sync-test-a-stopped-note-takes-the-restore-and-sends-nothing` and 1 more |
| `pump-one-turn` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-behind-a-waiting-note-is-sent`, `sync-test-a-note-that-sends-nothing-leaves-the-wire-to-the-next` |
| `pump-page-waits-behind-a-turn` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-that-sends-nothing-leaves-the-wire-to-the-next`, `sync-test-a-wait-does-not-outlive-its-state` |
| `wait-every-no-row-stops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change`, `sync-test-a-note-behind-a-waiting-note-is-sent`, `sync-test-a-resume-gives-a-waiting-create-a-new-budget` and 5 more |
| `wait-on-an-answer-too` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-a-resume-gives-a-waiting-create-a-new-budget`, `sync-test-an-answer-with-no-row-still-stops` and 2 more |
| `wait-stray-fact-stops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change`, `sync-test-a-note-behind-a-waiting-note-is-sent`, `sync-test-a-send-with-no-row-waits-and-sends-nothing` |
| `wait-kept-after-its-step` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change`, `sync-test-a-step-taken-while-waiting-ends-the-wait`, `sync-test-a-wait-does-not-outlive-its-state` |
| `wait-ends-only-at-its-own-event` | `techo-sync.el` | killed | shell-ert: `sync-test-a-step-taken-while-waiting-ends-the-wait`, `sync-test-a-wait-does-not-outlive-its-state` |
| `wait-said-every-time` | `techo-sync.el` | killed | shell-ert: `sync-test-a-send-with-no-row-waits-and-sends-nothing` |
| `wait-never-said` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change`, `sync-test-a-send-with-no-row-waits-and-sends-nothing` |
| `wait-unmarked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change`, `sync-test-a-note-behind-a-waiting-note-is-sent`, `sync-test-a-resume-gives-a-waiting-create-a-new-budget` and 5 more |
| `wait-context-keeps-the-sync` | `techo-sync.el` | killed | shell-ert: `sync-test-a-waiting-note-is-judged-with-the-sync-record-of-now` |
| `wait-tried-on-the-same-facts` | `techo-sync.el` | killed | shell-ert: `sync-test-a-send-with-no-row-waits-and-sends-nothing` |
| `wait-never-tried-again` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change`, `sync-test-a-send-with-no-row-waits-and-sends-nothing`, `sync-test-a-waiting-note-is-judged-with-the-sync-record-of-now` |
| `wait-due-as-before` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change`, `sync-test-a-send-with-no-row-waits-and-sends-nothing`, `sync-test-a-wait-does-not-outlive-its-state` and 1 more |
| `wait-takes-no-turn-after-a-try` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change` |
| `wait-owe-sends-at-once` | `techo-sync.el` | killed | shell-ert: `sync-test-a-send-with-no-row-waits-and-sends-nothing` |
| `wait-owed-sent-by-the-pump` | `techo-sync.el` | killed | shell-ert: `sync-test-a-send-with-no-row-waits-and-sends-nothing` |
| `wait-kept-by-a-resume` | `techo-sync.el` | killed | shell-ert: `sync-test-a-send-with-no-row-waits-and-sends-nothing` |
| `create-refused-503-row-removed` | `techo-machine.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-create-refused-at-its-budget-stalls`, `sync-test-a-held-create-goes-again-with-the-new-mark` and 6 more |
| `create-lost-answer-row-removed` | `techo-machine.el` | killed | shell-ert: `create-trace-test-states`, `sync-test-a-create-answer-not-techos-is-a-fault`, `sync-test-a-create-resent-waits-longer-each-time` and 8 more |
| `plain-http-login-goes` | `techo-sync.el` | killed | shell-ert: `sync-test-plain-http-is-refused-off-loopback` |
| `loopback-by-prefix` | `techo-sync.el` | killed | shell-ert: `sync-test-plain-http-is-refused-off-loopback` |
| `plain-http-leave-covers-any-scheme` | `techo-sync.el` | killed | shell-ert: `sync-test-plain-http-is-refused-off-loopback` |
| `fresh-key-of-another-account-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-for-another-account-is-refused`, `sync-test-a-scope-whose-store-names-no-account-is-its-own` |
| `fresh-key-of-another-account-not-revoked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-for-another-account-is-refused`, `sync-test-a-scope-whose-store-names-no-account-is-its-own` |
| `stored-key-of-another-account-used` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stored-key-of-another-account-is-not-used` |
| `a-new-store-is-somebodys` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-dropped-only-under-the-lock`, `sync-test-a-block-is-kept-only-under-the-lock`, `sync-test-a-blocked-note-is-named-at-the-open` and 60 more |
| `unstored-key-not-revoked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope`, `sync-test-a-key-that-cannot-be-kept-is-revoked-or-named`, `sync-test-a-login-reads-no-key-the-store-does-not-name` and 1 more |
| `unowned-key-not-revoked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope`, `sync-test-a-key-that-cannot-be-kept-is-revoked-or-named` |
| `unrevoked-key-not-named` | `techo-sync.el` | killed | shell-ert: `sync-test-a-key-that-cannot-be-kept-is-revoked-or-named`, `sync-test-a-new-key-the-store-cannot-record-is-settled` |
| `revoke-with-the-session-key` | `techo-sync.el` | killed | shell-ert: `sync-test-a-key-that-cannot-be-kept-is-revoked-or-named`, `sync-test-a-login-for-another-account-is-refused`, `sync-test-a-new-key-the-store-cannot-record-is-settled` |
| `key-sent-to-a-new-address` | `techo-sync.el` | killed | shell-ert: `sync-test-a-changed-server-address-signs-out`, `sync-test-a-new-address-ends-the-wait` |
| `address-change-unnoticed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-changed-server-address-signs-out` |
| `sign-in-not-bound-to-its-address` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-block-is-dropped-only-under-the-lock`, `sync-test-a-block-is-kept-only-under-the-lock` and 52 more |
| `a-401-keeps-the-key` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-401-or-a-refusal-says-no-end` and 8 more |
| `refused-key-stays-in-the-store` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-rotation-with-no-answer-tries-the-old-secret` |
| `dead-key-not-left-for-revoking` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-rotation-with-no-answer-tries-the-old-secret`, `sync-test-logout-revokes-the-key-and-keeps-the-work` |
| `login-while-signed-in` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-while-signed-in-sends-nothing` |
| `owed-request-past-the-hold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-waits-for-the-wire-and-holds-it` |
| `command-sends-with-no-key` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-waits-for-the-wire-and-holds-it`, `sync-test-a-rotation-with-no-answer-tries-the-old-secret` |
| `busy-rotation-tries-the-old-secret` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-waits-for-the-wire-and-holds-it` |
| `login-reads-any-key` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-reads-the-stores-own-key` |
| `refused-stored-key-not-left` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-stored-key-logs-in-again` |
| `left-keys-not-revoked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-key-a-login-replaces-is-revoked`, `sync-test-a-login-reads-no-key-the-store-does-not-name` and 2 more |
| `unanswered-revoke-forgotten` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good` |
| `unknown-key-stays-left` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good` |
| `own-key-revoked-by-a-login` | `techo-sync.el` | killed | shell-ert: `sync-test-a-key-a-login-replaces-is-revoked` |
| `replaced-key-not-left` | `techo-sync.el` | killed | shell-ert: `sync-test-a-key-a-login-replaces-is-revoked` |
| `login-does-not-resume` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-login-resumes-a-sync-a-401-stalled` |
| `login-resumes-only-notes` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-resumes-a-sync-a-401-stalled` |
| `logout-keeps-the-key-in-memory` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-key-the-store-cannot-record-is-settled`, `sync-test-logout-revokes-the-key-and-keeps-the-work` |
| `logout-does-not-revoke` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-reads-no-key-the-store-does-not-name`, `sync-test-a-new-key-the-store-cannot-record-is-settled`, `sync-test-logout-revokes-the-key-and-keeps-the-work` |
| `unrevoked-logout-key-forgotten` | `techo-sync.el` | killed | shell-ert: `sync-test-logout-revokes-the-key-and-keeps-the-work` |
| `logout-leaves-the-key-in-the-store` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-reads-no-key-the-store-does-not-name`, `sync-test-a-new-key-the-store-cannot-record-is-settled`, `sync-test-logout-revokes-the-key-and-keeps-the-work` |
| `logout-says-the-entry-is-gone` | `techo-sync.el` | killed | shell-ert: `sync-test-logout-revokes-the-key-and-keeps-the-work` |
| `logout-always-says-an-entry-stays` | `techo-sync.el` | killed | shell-ert: `sync-test-logout-revokes-the-key-and-keeps-the-work` |
| `pump-not-held` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-waits-for-the-wire-and-holds-it`, `sync-test-a-probe-answered-while-a-sync-is-due-changes-nothing` |
| `keys-first-page-only` | `techo-sync.el` | killed | shell-ert: `sync-test-keys-are-listed-page-by-page` |
| `keys-page-not-advanced` | `techo-sync.el` | killed | shell-ert: `sync-test-keys-are-listed-page-by-page` |
| `own-key-revoked-by-its-id` | `techo-sync.el` | killed | shell-ert: `sync-test-another-key-is-revoked-by-its-id` |
| `revoke-takes-any-text` | `techo-sync.el` | killed | shell-ert: `sync-test-another-key-is-revoked-by-its-id` |
| `any-revoke-answer-believed` | `techo-sync.el` | killed | shell-ert: `sync-test-another-key-is-revoked-by-its-id` |
| `new-secret-not-held` | `techo-sync.el` | killed | shell-ert: `sync-test-a-rotated-key-is-stored-under-a-new-user`, `sync-test-logs-in-and-keeps-the-key-out-of-logs` |
| `new-secret-over-the-old-entry` | `techo-sync.el` | killed | shell-ert: `sync-test-a-rotated-key-is-stored-under-a-new-user` |
| `next-user-repeats` | `techo-sync.el` | killed | shell-ert: `sync-test-a-rotated-key-is-stored-under-a-new-user` |
| `rotated-user-not-recorded` | `techo-sync.el` | killed | shell-ert: `sync-test-a-rotated-key-is-stored-under-a-new-user` |
| `lost-rotation-not-tried` | `techo-sync.el` | killed | shell-ert: `sync-test-a-rotation-with-no-answer-tries-the-old-secret` |
| `refused-rotation-tries-the-old-secret` | `techo-sync.el` | killed | shell-ert: `sync-test-a-rotation-with-no-answer-tries-the-old-secret` |
| `login-wait-not-checked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-429s-wait-is-kept-across-a-restart`, `sync-test-a-wait-with-no-file-holds-for-the-session` |
| `login-wait-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-429s-wait-is-kept-across-a-restart`, `sync-test-a-wait-with-no-file-holds-for-the-session`, `sync-test-the-longest-wait-wins-and-other-servers-stay` |
| `login-wait-file-not-read` | `techo-sync.el` | killed | shell-ert: `sync-test-a-429s-wait-is-kept-across-a-restart`, `sync-test-the-longest-wait-wins-and-other-servers-stay` |
| `login-wait-file-not-written` | `techo-sync.el` | killed | shell-ert: `sync-test-a-429s-wait-is-kept-across-a-restart`, `sync-test-the-longest-wait-wins-and-other-servers-stay` |
| `login-wait-any-address` | `techo-sync.el` | killed | shell-ert: `sync-test-a-429s-wait-is-kept-across-a-restart`, `sync-test-the-longest-wait-wins-and-other-servers-stay` |
| `login-wait-passed-still-waits` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-that-has-passed-lets-the-login-go`, `sync-test-login-waits-are-read-strictly`, `sync-test-the-longest-wait-wins-and-other-servers-stay` |
| `login-wait-far-off-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-that-has-passed-lets-the-login-go`, `sync-test-login-waits-are-read-strictly` |
| `login-wait-loose-form` | `techo-sync.el` | killed | shell-ert: `sync-test-login-waits-are-read-strictly` |
| `login-wait-improper-list` | `techo-sync.el` | killed | shell-ert: `sync-test-login-waits-are-read-strictly` |
| `login-wait-not-in-memory` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-with-no-file-holds-for-the-session` |
| `login-wait-survives-reset` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-dropped-only-under-the-lock`, `sync-test-a-block-is-kept-only-under-the-lock`, `sync-test-a-blocked-note-is-named-at-the-open` and 65 more |
| `login-wait-drops-other-servers` | `techo-sync.el` | killed | shell-ert: `sync-test-the-longest-wait-wins-and-other-servers-stay` |
| `login-wait-shorter-wins` | `techo-sync.el` | killed | shell-ert: `sync-test-the-longest-wait-wins-and-other-servers-stay` |
| `data-dir-public` | `techo-sync.el` | killed | shell-ert: `sync-test-a-429s-wait-is-kept-across-a-restart` |
| `login-wait-refused-dir-used` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-with-no-file-holds-for-the-session` |
| `login-wait-write-error-escapes` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-with-no-file-holds-for-the-session` |
| `login-wait-unkept-not-said` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-with-no-file-holds-for-the-session` |
| `login-wait-not-told` | `techo-sync.el` | killed | shell-ert: `sync-test-a-429s-wait-is-kept-across-a-restart` |
| `login-wait-seconds-not-told` | `techo-sync.el` | killed | shell-ert: `sync-test-a-429s-wait-is-kept-across-a-restart` |
| `retry-after-zero-waits` | `techo-sync.el` | killed | shell-ert: `sync-test-down-after-caps-retry-after-and-ignores-a-date`, `sync-test-retry-after-is-a-whole-number-of-seconds` |
| `retry-after-not-capped` | `techo-sync.el` | killed | shell-ert: `sync-test-retry-after-is-a-whole-number-of-seconds` |
| `retry-after-any-text` | `techo-sync.el` | killed | shell-ert: `sync-test-down-after-caps-retry-after-and-ignores-a-date`, `sync-test-retry-after-is-a-whole-number-of-seconds` |
| `data-dir-remote-allowed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-data-directory-opens-nothing`, `sync-test-a-synced-or-remote-data-directory-is-refused` |
| `data-dir-marker-above-missed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-data-directory-opens-nothing`, `sync-test-a-synced-or-remote-data-directory-is-refused`, `sync-test-a-wait-with-no-file-holds-for-the-session` |
| `data-dir-dropbox-missed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-synced-or-remote-data-directory-is-refused` |
| `old-secret-401-still-signed-in` | `techo-sync.el` | killed | shell-ert: `sync-test-a-rotation-with-no-answer-tries-the-old-secret` |
| `old-secret-any-answer-works` | `techo-sync.el` | killed | shell-ert: `sync-test-a-rotation-with-no-answer-tries-the-old-secret` |
| `account-text-newline-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-the-account-file-is-read-strictly` |
| `account-text-any-id` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-data-directory-opens-nothing`, `sync-test-the-account-file-is-read-strictly` |
| `scope-path-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-the-account-file-is-read-strictly` |
| `account-unreadable-escapes` | `techo-sync.el` | killed | shell-ert: `sync-test-the-account-file-is-read-strictly` |
| `account-read-as-invalid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-blocked-note-is-named-at-the-open`, `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-its-old-name-is-retired` and 35 more |
| `bind-overwrites` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope`, `sync-test-the-account-is-bound-once` |
| `bind-temp-left` | `techo-sync.el` | killed | shell-ert: `sync-test-the-account-is-bound-once` |
| `bind-error-escapes` | `techo-sync.el` | killed | shell-ert: `sync-test-the-account-is-bound-once` |
| `bind-same-account-refused` | `techo-sync.el` | killed | shell-ert: `sync-test-the-account-is-bound-once` |
| `first-scope-not-bound` | `techo-sync.el` | killed | shell-ert: `sync-test-a-blocked-note-is-named-at-the-open`, `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-its-old-name-is-retired` and 33 more |
| `scope-directory-public` | `techo-store.el` | killed | shell-ert: `sync-test-a-first-login-makes-the-scope` |
| `first-login-reads-a-stored-key` | `techo-sync.el` | killed | shell-ert: `sync-test-a-first-login-makes-the-scope`, `sync-test-a-login-reads-no-key-the-store-does-not-name`, `sync-test-a-new-key-the-store-cannot-record-is-settled` |
| `first-scope-left-open` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope` |
| `first-scope-key-not-settled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope`, `sync-test-a-first-scope-that-does-not-open-says-why` |
| `unstored-first-scope-left-open` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope`, `sync-test-a-new-key-the-store-cannot-record-is-settled` |
| `first-scope-error-escapes` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope` |
| `no-scope-opens-in-memory` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-dropped-only-under-the-lock`, `sync-test-a-block-is-kept-only-under-the-lock`, `sync-test-a-blocked-note-is-named-at-the-open` and 49 more |
| `not-open-not-said` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-data-directory-opens-nothing`, `sync-test-a-wait-with-no-file-holds-for-the-session`, `sync-test-before-a-first-login-nothing-opens` |
| `enrol-changes-the-buffer-first` | `techo-sync.el` | killed | shell-ert: `sync-test-an-enrolment-whose-lock-is-lost-leaves-the-buffer` |
| `push-opens-nothing` | `techo-sync.el` | killed | shell-ert: `sync-test-before-a-first-login-nothing-opens` |
| `poll-opens-nothing` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-cut-move-at-two-different-files-deletes-neither` and 50 more |
| `data-dir-unchecked-at-open` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-data-directory-opens-nothing`, `sync-test-a-wait-with-no-file-holds-for-the-session` |
| `account-file-not-named` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-data-directory-opens-nothing` |
| `login-reads-a-key-the-store-does-not-name` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-reads-no-key-the-store-does-not-name`, `sync-test-a-new-key-the-store-cannot-record-is-settled` |
| `new-key-not-left-for-revoking` | `techo-sync.el` | killed | shell-ert: `sync-test-a-key-that-cannot-be-kept-is-revoked-or-named`, `sync-test-a-login-reads-no-key-the-store-does-not-name`, `sync-test-a-new-key-is-left-for-revoking-till-it-signs-in` and 1 more |
| `signed-in-key-left-for-revoking` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-key-is-left-for-revoking-till-it-signs-in` |
| `settled-key-left-for-revoking` | `techo-sync.el` | killed | shell-ert: `sync-test-a-key-that-cannot-be-kept-is-revoked-or-named`, `sync-test-a-login-reads-no-key-the-store-does-not-name` |
| `login-not-open-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-first-scope-that-does-not-open-says-why` |
| `login-lock-lost-told-twice` | `techo-sync.el` | killed | shell-ert: `sync-test-a-first-scope-that-does-not-open-says-why`, `sync-test-a-new-key-the-store-cannot-record-is-settled` |
| `scope-account-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-scope-whose-store-names-no-account-is-its-own` |
| `save-hook-without-a-store` | `techo-sync.el` | killed | shell-ert: `sync-test-the-save-hook-with-no-store-opens-none` |
| `quit-not-held-off` | `techo-sync.el` | killed | shell-ert: `sync-test-a-quit-asked-during-a-save-waits-till-it-is-taken` |
| `other-account-said-unsent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-scope-whose-store-names-no-account-is-its-own` |
| `record-failure-escapes` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-key-the-store-cannot-record-is-settled` |
| `lost-lock-at-record-taken-as-a-store-fault` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-key-the-store-cannot-record-is-settled` |
| `failed-key-not-dropped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-key-the-store-cannot-record-is-settled` |
| `unrevoked-failed-key-not-marked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-key-the-store-cannot-record-is-settled` |
| `settle-signals-on-a-store-that-cannot-record` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-key-the-store-cannot-record-is-settled` |
| `settle-reads-a-closed-store` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope`, `sync-test-a-new-key-the-store-cannot-record-is-settled` |
| `settle-removes-whatever-the-answer` | `techo-sync.el` | killed | shell-ert: `sync-test-a-key-that-cannot-be-kept-is-revoked-or-named` |
| `enrol-read-only-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-enrolling-a-read-only-buffer-changes-nothing` |
| `intent-not-committed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-failed-sync-holds-only-its-note`, `sync-test-a-failed-sync-still-refreshes-the-buffer` and 25 more |
| `intent-before-and-after-swapped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-failed-sync-still-refreshes-the-buffer`, `sync-test-a-failed-write-moves-no-base` and 19 more |
| `intent-without-its-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-held-note-behind-is-told-at-the-poll-and-not-read` and 10 more |
| `recovery-labels-the-base-with-the-mark-now` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged`, `sync-test-a-write-cut-before-its-acknowledgement-is-acknowledged-at-open`, `sync-test-a-write-recovered-under-an-old-mark-is-to-settle-again` and 2 more |
| `acknowledgement-keeps-the-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-failed-sync-still-refreshes-the-buffer`, `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged` and 16 more |
| `unsynced-write-agreed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-failed-sync-holds-only-its-note`, `sync-test-a-failed-sync-still-refreshes-the-buffer` and 15 more |
| `recovery-not-at-open` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-cut-move-at-two-different-files-deletes-neither` and 17 more |
| `recovery-not-at-poll` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-cut-move-at-two-different-files-deletes-neither` and 36 more |
| `recovery-retires-nothing` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-undo-retired-leaves-no-word-of-its-buffer`, `sync-test-a-write-cut-before-the-file-is-retired-at-open`, `sync-test-an-undo-cut-before-its-write-keeps-the-merge` |
| `recovery-acknowledges-nothing` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-failed-sync-still-refreshes-the-buffer`, `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged` and 18 more |
| `recovery-acknowledges-a-failed-sync` | `techo-sync.el` | killed | shell-ert: `sync-test-a-sync-that-fails-again-is-told-once-across-ticks`, `sync-test-a-write-cut-across-a-start-again-keeps-the-note-to-settle`, `sync-test-a-write-cut-before-its-acknowledgement-is-acknowledged-at-open` and 1 more |
| `recovery-syncs-the-directory-alone` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-write-cut-before-its-acknowledgement-is-acknowledged-at-open`, `sync-test-recovery-goes-where-a-link-leads` and 1 more |
| `recovery-syncs-beside-the-link` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-goes-where-a-link-leads` |
| `leftovers-beside-the-link` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-goes-where-a-link-leads` |
| `recovery-without-the-lock` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-writes-nothing-once-the-lock-is-lost` |
| `recovery-takes-a-lost-lock-as-a-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-recovery-decides-nothing-once-the-lock-is-lost`, `sync-test-recovery-writes-nothing-once-the-lock-is-lost` |
| `recovery-stops-at-a-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-a-write-not-decided-is-told-once-across-ticks`, `sync-test-an-error-deciding-a-move-says-the-move`, `sync-test-one-notes-recovery-failing-leaves-the-others` |
| `recovery-drops-silently` | `techo-sync.el` | killed | shell-ert: `sync-test-a-dropped-merge-intent-says-the-merge`, `sync-test-a-write-cut-and-then-changed-is-dropped-at-open`, `sync-test-recovery-drops-a-changed-or-gone-file-though-a-buffer-is-stale` |
| `recovery-keeps-a-changed-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-dropped-merge-intent-says-the-merge`, `sync-test-a-save-from-a-held-buffer-merges-on-the-old-base`, `sync-test-a-write-cut-and-then-changed-is-dropped-at-open` and 1 more |
| `restart-names-an-intended-file` | `techo-sync.el` | killed | shell-ert: `sync-test-a-write-cut-and-then-changed-is-dropped-at-open`, `sync-test-a-write-cut-before-its-acknowledgement-is-acknowledged-at-open`, `sync-test-restore-is-recovered-after-a-kill-and-a-change-keeps-the-file` and 2 more |
| `intent-told-as-a-change` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-read-after-the-note-changed-is-not-taken-so`, `sync-test-a-write-not-acknowledged-holds-only-its-note` |
| `leftovers-not-removed` | `techo-sync.el` | killed | shell-ert: `sync-test-leftover-temporary-files-are-removed-at-open`, `sync-test-leftovers-are-removed-beside-a-local-trash`, `sync-test-recovery-goes-where-a-link-leads` and 1 more |
| `leftovers-of-any-type` | `techo-sync.el` | killed | shell-ert: `sync-test-leftover-temporary-files-are-removed-at-open` |
| `leftovers-through-a-link` | `techo-sync.el` | killed | shell-ert: `sync-test-leftover-temporary-files-are-removed-at-open` |
| `leftovers-in-a-remote-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-leftover-temporary-files-are-removed-at-open` |
| `leftover-failure-escapes` | `techo-sync.el` | killed | shell-ert: `sync-test-leftover-temporary-files-are-removed-at-open` |
| `leftover-unreadable-directory-escapes` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-whose-names-or-directory-are-gone-keeps-its-intent`, `sync-test-a-later-session-finds-its-scope-offline`, `sync-test-leftover-temporary-files-are-removed-at-open` |
| `blocked-hard-link-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-blocked-names-each-cause-in-order`, `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-block-is-kept-till-its-cause-is-gone` and 4 more |
| `blocked-owner-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-blocked-names-each-cause-in-order`, `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-blocked-write-holds-its-note-before-the-read` |
| `blocked-read-only-file-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-blocked-names-each-cause-in-order`, `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-blocked-undo-changes-nothing` and 3 more |
| `blocked-read-only-directory-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-blocked-names-each-cause-in-order`, `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-blocked-write-holds-its-note-before-the-read` and 1 more |
| `blocked-owner-before-the-link` | `techo-note.el` | killed | shell-ert: `note-test-blocked-names-each-cause-in-order` |
| `blocked-judged-on-the-link` | `techo-note.el` | killed | shell-ert: `note-test-blocked-names-each-cause-in-order` |
| `auto-save-of-any-age` | `techo-note.el` | killed | shell-ert: `note-test-finds-a-newer-auto-save-file`, `sync-test-a-newer-auto-save-file-defers-the-write` |
| `auto-save-beside-the-file` | `techo-note.el` | killed | shell-ert: `note-test-finds-a-newer-auto-save-file` |
| `blocked-unchecked-before-the-read` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-dropped-only-under-the-lock`, `sync-test-a-block-is-kept-only-under-the-lock`, `sync-test-a-block-is-kept-till-its-cause-is-gone` and 5 more |
| `blocked-unchecked-before-the-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-newer-auto-save-file-defers-the-write` |
| `blocked-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-blocked-note-is-named-at-the-open` and 3 more |
| `blocked-written-every-time` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-buffer-that-will-not-take-the-change-holds-its-note`, `sync-test-a-failed-write-moves-no-base` and 1 more |
| `blocked-never-dropped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-dropped-only-under-the-lock`, `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-newer-auto-save-file-defers-the-write` |
| `blocked-kept-without-the-lock` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-dropped-only-under-the-lock`, `sync-test-a-block-is-kept-only-under-the-lock` |
| `blocked-dropped-without-the-lock` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-dropped-only-under-the-lock` |
| `acknowledgement-keeps-the-block` | `techo-sync.el` | killed | shell-ert: `sync-test-an-acknowledged-write-drops-a-block` |
| `blocked-not-named-at-the-open` | `techo-sync.el` | killed | shell-ert: `sync-test-a-blocked-note-is-named-at-the-open` |
| `blocked-words-without-the-reason` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-blocked-note-is-named-at-the-open` and 4 more |
| `auto-save-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-newer-auto-save-file-defers-the-write`, `sync-test-a-newer-auto-save-file-holds-only-its-note` |
| `auto-save-told-before-the-block` | `techo-sync.el` | killed | shell-ert: `sync-test-a-newer-auto-save-file-defers-the-write` |
| `auto-save-kept-as-a-block` | `techo-sync.el` | killed | shell-ert: `sync-test-a-newer-auto-save-file-defers-the-write`, `sync-test-a-newer-auto-save-file-holds-only-its-note` |
| `create-budget-spent-late` | `techo-sync.el` | killed | shell-ert: `create-trace-test-dispatch-facts`, `create-trace-test-states`, `sync-test-a-create-answer-not-techos-is-a-fault` and 10 more |
| `create-being-sent-never-spent` | `techo-sync.el` | killed | shell-ert: `create-trace-test-dispatch-facts`, `create-trace-test-states`, `sync-test-a-create-answer-not-techos-is-a-fault` and 7 more |
| `create-stall-said-as-a-spent-budget` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-answer-not-techos-is-a-fault`, `sync-test-a-create-with-no-answer-stalls-at-the-budget` |
| `create-stall-unanswered-after-answered-reads` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-refused-at-its-budget-stalls`, `sync-test-a-held-create-goes-again-with-the-new-mark`, `sync-test-a-save-in-the-hold-is-kept-and-sent-after-it` |
| `create-stall-count-off-by-one` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-answer-not-techos-is-a-fault`, `sync-test-a-create-with-no-answer-stalls-at-the-budget` |
| `create-backoff-uncounted` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-resent-waits-longer-each-time` |
| `sync-requests-log-unbounded` | `techo-sync.el` | killed | shell-ert: `sync-test-the-logs-are-bounded` |
| `trace-first-mark-not-new` | `techo-sync.el` | killed | shell-ert: `sync-test-the-syncs-facts-come-from-the-record-and-the-answer` |
| `trace-first-mark-by-the-marks-left` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-412-review-that-missed-a-restore-is-not-resolved` and 62 more |
| `trace-sync-budget-counts-rounds` | `techo-sync.el` | killed | shell-ert: `sync-test-the-sync-stalls-after-four-reads-with-no-mark`, `sync-test-the-syncs-dispatch-facts-come-from-its-count`, `sync-trace-test-dispatch-facts` |
| `trace-sync-round-not-counted` | `techo-sync.el` | killed | shell-ert: `sync-trace-test-values` |
| `trace-left-forgets-the-old-marks` | `techo-sync.el` | killed | shell-ert: `sync-test-a-second-restore-in-the-hold-holds-it-again`, `sync-test-the-syncs-facts-come-from-the-record-and-the-answer`, `sync-trace-test-values` |
| `trace-unanswered-stall-read-as-due` | `techo-sync.el` | killed | shell-ert: `sync-test-resuming-a-stalled-sync-keeps-a-held-notes-stop`, `sync-test-the-sync-stalls-after-four-reads-with-no-mark`, `sync-trace-test-states` |
| `trace-create-held-forgotten` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-dispatch-facts`, `create-trace-test-other-facts` and 8 more |
| `trace-create-refused-differs-never` | `techo-sync.el` | killed | shell-ert: `create-trace-test-other-facts`, `create-trace-test-states` |
| `trace-create-stage-fact-from-the-state` | `techo-sync.el` | killed | shell-ert: `create-trace-test-other-facts`, `create-trace-test-states`, `sync-test-a-5xx-in-the-hold-reads-the-node-again` and 8 more |
| `trace-create-budget-left-one-late` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-dispatch-facts`, `create-trace-test-other-facts` and 1 more |
| `trace-503-may-have-applied` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `sync-test-a-create-refused-at-its-budget-stalls`, `sync-test-a-wait-does-not-outlive-its-state` and 4 more |
| `trace-create-mark-none-without-a-restore` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-states`, `sync-test-a-401-ends-the-key-for-good` and 406 more |
| `trace-create-no-node-for-any-head` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-states`, `sync-test-a-held-write-the-backup-kept-stops-truthfully` |
| `trace-create-own-without-a-frozen-create` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-states` |
| `trace-create-other-open-always` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-states` |
| `trace-create-count-kept-at-a-quiet-step` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-412-review-ends-at-a-restore` and 12 more |
| `trace-create-ids-forgotten` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-effects-write-their-fields` and 2 more |
| `trace-create-frozen-from-the-context` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-401-leaves-the-poll-to-local-work` and 404 more |
| `trace-create-final-412-outcome-unnamed` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-412-reads-the-head` and 2 more |
| `trace-create-tag-ack-stored-as-raw` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore` and 12 more |
| `trace-create-stall-stage-always-creating` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-5xx-in-the-hold-reads-the-node-again` and 3 more |
| `trace-create-404-head-unwritten` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-5xx-in-the-hold-reads-the-node-again` and 4 more |
| `trace-create-purged-landing-head-none` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values` |
| `trace-create-refusal-code-is-the-status` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `upload-trace-test-step-records` and 1 more |
| `trace-create-replay-base-without-the-body` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `upload-trace-test-step-records` and 1 more |
| `trace-create-unmarked-for-a-marked-412` | `techo-sync.el` | killed | shell-ert: `create-trace-test-unmarked`, `upload-trace-test-unmarked` |
| `trace-create-decide-never-reached` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-dispatch-facts`, `create-trace-test-other-facts` and 1 more |
| `trace-create-set-aside-by-the-sync-alone` | `techo-sync.el` | killed | shell-ert: `create-trace-test-set-aside`, `sync-test-a-reorder-after-a-restore-learnt-at-rest`, `sync-test-a-restore-learnt-while-looking-holds-the-request` and 4 more |
| `trace-create-held-unknown-outcome-unnamed` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `upload-trace-test-step-records` and 1 more |
| `trace-create-node-without-its-state` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `feed-trace-test-actions` and 67 more |
| `trace-upload-held-forgotten` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-502-or-429-to-a-head-read-is-a-fault`, `sync-test-a-5xx-in-the-hold-reads-the-node-again` and 23 more |
| `trace-upload-refused-differs-on-the-old-save` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-given-up-requests-record-goes-with-its-id`, `sync-test-a-given-up-write-found-landed-stops-saying-so` and 13 more |
| `trace-upload-ack-kept-never` | `techo-sync.el` | killed | shell-ert: `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-reorder-after-a-restore-learnt-at-rest`, `sync-test-a-reorder-keeps-a-puts-acknowledgment` and 9 more |
| `trace-upload-recover-frozen-never` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-read-lost-is-read-again`, `sync-test-a-head-read-with-no-body-stops-saying-so`, `sync-test-a-held-write-the-backup-kept-stops-truthfully` and 13 more |
| `trace-upload-recover-settle-dropped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-is-asked-again-within-the-budget`, `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-a-resume-in-the-hold-reads-the-node-again` and 3 more |
| `trace-upload-recover-budget-ignored` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-dispatch-facts`, `upload-trace-test-states` |
| `trace-upload-resume-settles-on-the-old-count` | `techo-sync.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-lookup-unanswered-is-asked-again-within-the-budget`, `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so` and 5 more |
| `trace-upload-restore-budget-ignored` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-other-facts`, `upload-trace-test-states`, `upload-trace-test-step-records` |
| `trace-upload-live-in-any-state` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts`, `upload-trace-test-states` |
| `trace-upload-200-to-a-put-unnamed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-blocked-undo-changes-nothing` and 72 more |
| `trace-upload-unmarked-for-a-stale-base` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-unmarked` |
| `trace-upload-own-write-of-any-outcome` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts`, `upload-trace-test-states` |
| `trace-upload-acknowledged-by-the-frozen-request` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts` |
| `trace-upload-replay-version-at-any-revision` | `techo-sync.el` | killed | shell-ert: `sync-test-own-replay-past-its-revision-at-the-budget-is-spent`, `upload-trace-test-answer-facts`, `upload-trace-test-states` |
| `trace-upload-purged-never` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts`, `upload-trace-test-states` |
| `trace-upload-own-by-any-id` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts`, `upload-trace-test-dispatch-facts`, `upload-trace-test-other-facts` and 1 more |
| `trace-upload-no-news-strictly-below` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts`, `upload-trace-test-states` |
| `trace-upload-at-revision-always` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts`, `upload-trace-test-states` |
| `trace-upload-refusal-cleared-by-its-id-alone` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts` |
| `trace-upload-at-rest-refusal-stands-never` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts` |
| `trace-upload-holds-attempt-always` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-decide-keeps-a-refusal-that-stands`, `upload-trace-test-answer-facts` and 1 more |
| `trace-upload-settle-budget-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-s-last-fault-of-any-kind-says-not-looked-up`, `sync-test-a-lookup-stall-names-no-echo-of-the-put`, `sync-test-a-lookup-unanswered-is-asked-again-within-the-budget` and 4 more |
| `trace-upload-settle-unknown-is-landed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-lookup-asks-the-given-up-ids-first` |
| `trace-upload-settle-held-open-never` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-base-read-before-the-sync-is-held-at-its-refusal` and 20 more |
| `trace-upload-held-never-of-any-outcome` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-head-is-for-a-person`, `upload-trace-test-answer-facts`, `upload-trace-test-states` |
| `trace-upload-head-acknowledgment-unread` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts` |
| `trace-upload-fault-while-looking-unsettled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-lookup-s-last-fault-of-any-kind-says-not-looked-up`, `sync-test-a-lookup-stall-names-no-echo-of-the-put` and 5 more |
| `trace-upload-asked-held-with-an-id-to-ask` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts`, `upload-trace-test-step-records` |
| `trace-upload-lookup-budget-ignored` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts`, `upload-trace-test-states` |
| `trace-upload-not-so-far-id-kept` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-412-looks-up-the-id-given-up-before-it-merges` and 11 more |
| `trace-upload-freeze-if-match-unread` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-401-to-the-syncs-read-stalls-it` and 186 more |
| `trace-upload-freeze-mark-is-the-synced` | `techo-sync.el` | killed | shell-ert: `sync-test-effects-write-their-fields`, `upload-trace-test-step-records`, `upload-trace-test-values` |
| `trace-upload-freeze-forgets-the-node-as-it-was` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-base-read-before-the-sync-is-held-at-its-refusal` and 16 more |
| `trace-upload-generation-not-counted` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-step-records`, `upload-trace-test-values` |
| `trace-upload-title-saved-as-the-body` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-given-up-write-found-landed-stops-saying-so`, `sync-test-a-later-save-replaces` and 14 more |
| `trace-upload-rule-5-base-unread` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-base-read-before-the-sync-is-held-at-its-refusal` and 12 more |
| `trace-upload-found-at-revision-1` | `techo-sync.el` | killed | shell-ert: `sync-test-a-given-up-write-found-landed-stops-saying-so`, `sync-test-a-held-write-the-backup-kept-stops-truthfully`, `upload-trace-test-step-records` and 1 more |
| `trace-upload-given-up-without-its-if-match` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-step-records`, `upload-trace-test-values` |
| `trace-upload-found-keeps-the-given-up` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `upload-trace-test-step-records` and 1 more |
| `trace-upload-kept-forgets-the-earlier` | `techo-sync.el` | killed | shell-ert: `sync-test-a-given-up-requests-record-goes-with-its-id`, `upload-trace-test-step-records`, `upload-trace-test-values` |
| `trace-upload-refused-without-its-id` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-step-records`, `upload-trace-test-values` |
| `trace-upload-stall-stage-of-a-lookup` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-step-records`, `upload-trace-test-values` |
| `trace-upload-stall-stage-of-a-rule-1-read` | `techo-sync.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-late-answer-in-the-hold-reads-the-node-again`, `sync-test-a-second-restore-in-the-hold-holds-it-again` and 3 more |
| `trace-upload-hold-never-released` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-412-review-ends-at-a-restore` and 17 more |
| `trace-upload-attempt-never-cleared` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-whose-read-confirms-it-is-gone-no-more`, `sync-test-a-later-save-replaces`, `sync-test-a-note-as-it-was-is-confirmed-and-sends-the-new-mark` and 25 more |
| `trace-upload-head-never-cleared` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-restore-learnt-while-looking-holds-the-request` and 3 more |
| `trace-upload-landing-never-in-doubt` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-create-answer-not-techos-is-a-fault` and 10 more |
| `trace-upload-own-replay-past-r-outcome-unwritten` | `techo-sync.el` | killed | shell-ert: `create-trace-test-states`, `create-trace-test-step-records`, `create-trace-test-values` and 2 more |
| `trace-upload-replay-past-r-budget-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-own-replay-past-its-revision-at-the-budget-is-spent` |
| `trace-upload-stall-stage-after-a-412` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-stall-resumes-with-the-heads-read` |
| `kept-outlives-its-id` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-given-up-requests-record-goes-with-its-id`, `upload-trace-test-step-records` and 1 more |
| `reorder-drops-the-acknowledgment` | `techo-sync.el` | killed | shell-ert: `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-reorder-after-a-restore-learnt-at-rest`, `sync-test-a-reorder-keeps-a-puts-acknowledgment` and 9 more |
| `reorder-keeps-the-acknowledgment-without-ack-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-tag-save-keeps-the-acknowledgment-only-if-kept` |
| `reorder-while-a-put-is-out-row-drops-the-acknowledgment` | `techo-machine.el` | killed | shell-ert: `sync-test-a-reorder-while-a-put-is-out`, `upload-trace-test-step-records` |
| `reorder-while-held-reading-the-node-row-removed` | `techo-machine.el` | killed | shell-ert: `sync-test-a-reorder-while-held-reading-the-node`, `upload-trace-test-states` |
| `reorder-while-held-looking-row-drops-the-acknowledgment` | `techo-machine.el` | killed | shell-ert: `sync-test-a-reorder-while-held-looking`, `upload-trace-test-step-records` |
| `reorder-while-refused-row-leaves-refused` | `techo-machine.el` | killed | shell-ert: `sync-test-a-reorder-while-refused`, `upload-trace-test-states` |
| `reorder-at-rest-row-removed` | `techo-machine.el` | killed | shell-ert: `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-reorder-after-a-restore-learnt-at-rest`, `sync-test-a-reorder-keeps-a-puts-acknowledgment` and 3 more |
| `reorder-at-rest-row-drops-the-acknowledgment` | `techo-machine.el` | killed | shell-ert: `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-reorder-after-a-restore-learnt-at-rest`, `sync-test-a-reorder-keeps-a-puts-acknowledgment` and 3 more |
| `behind-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-block-is-kept-till-its-cause-is-gone` and 70 more |
| `behind-stops-the-feed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-block-is-kept-till-its-cause-is-gone` and 53 more |
| `behind-item-stops-the-feed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-local-edit-holds-only-its-note`, `sync-test-a-note-falls-behind-at-its-nodes-revision`, `sync-test-a-note-in-two-files-holds-only-itself` and 9 more |
| `behind-before-the-read-ends-the-page` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-blocked-write-holds-its-note-before-the-read` and 28 more |
| `behind-read-does-not-go-on` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-blocked-write-holds-only-its-note`, `sync-test-a-buffer-unlike-its-file-holds-its-note` and 51 more |
| `behind-revision-not-the-highest` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-behind-is-settled-by-its-base`, `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged`, `sync-test-a-stopped-note-to-settle-is-read-once-resumed` |
| `behind-failed-read-forgets-its-revision` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-node-read-holds-only-its-note` |
| `behind-kept-without-the-lock` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-is-kept-behind-or-gone-only-under-the-lock` |
| `behind-written-every-time` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-kept-till-its-cause-is-gone` |
| `behind-told-every-time` | `techo-sync.el` | killed | shell-ert: `sync-test-a-catch-up-that-fails-holds-only-its-note` |
| `behind-words-not-said` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-whose-names-or-directory-are-gone-keeps-its-intent`, `sync-test-a-deleted-file-of-a-note-in-merging-says-what-holds-it`, `sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it` and 25 more |
| `catch-up-never-judged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore` and 35 more |
| `catch-up-not-judged-first` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-catch-up-that-fails-holds-only-its-note` and 8 more |
| `catch-up-never-read` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-a-block-is-kept-till-its-cause-is-gone` and 69 more |
| `catch-up-reads-a-note-no-longer-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-no-longer-behind-at-its-turn-is-not-read`, `sync-test-a-poll-during-a-catch-up-read-reads-the-note-once` |
| `catch-up-dropped-by-a-kept-poll` | `techo-sync.el` | killed | shell-ert: `sync-test-a-poll-kept-during-a-page-catches-up-before-its-page` |
| `catch-up-read-without-its-generation` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-catch-up-that-fails-holds-only-its-note`, `sync-test-a-command-under-way-holds-a-note-open-in-a-buffer` and 11 more |
| `behind-never-settled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-catch-up-read-a-down-server-fails-still-asks-the-page`, `sync-test-a-catch-up-that-fails-holds-only-its-note` and 25 more |
| `behind-settled-only-past-the-revision` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-catch-up-that-fails-holds-only-its-note`, `sync-test-a-command-under-way-holds-a-note-open-in-a-buffer` and 22 more |
| `behind-not-settled-by-an-acknowledgement` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-catch-up-read-a-down-server-fails-still-asks-the-page`, `sync-test-a-catch-up-that-fails-holds-only-its-note` and 20 more |
| `behind-not-settled-by-a-step` | `techo-sync.el` | killed | shell-ert: `sync-test-a-notes-own-write-settles-behind-once-caught-up` |
| `behind-not-carried-at-the-hand-off` | `techo-sync.el` | killed | shell-ert: `sync-test-a-notes-own-write-settles-behind-once-caught-up` |
| `gone-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-file-changed-on-disk-stays-at-a-purge`, `sync-test-a-gone-note-is-not-undone-nor-taken` and 23 more |
| `gone-kept-without-the-lock` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-is-kept-behind-or-gone-only-under-the-lock` |
| `gone-still-tried` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-note-behind-is-settled-by-its-base` |
| `gone-given-its-items` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `feed-trace-test-differs-by-design`, `sync-test-a-gone-note-back-is-taken-as-no-longer-gone` and 3 more |
| `deleted-node-stops-the-feed` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-file-changed-on-disk-stays-at-a-purge` and 16 more |
| `read-404-not-gone` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-whose-node-shows-alive-comes-back`, `sync-test-a-note-in-the-trash-whose-settle-read-answers-404-stays-purged`, `sync-test-a-note-whose-read-answers-404-is-gone-and-settled` and 6 more |
| `link-not-passed-over` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-back-is-taken-as-no-longer-gone`, `sync-test-link-items-are-passed-over`, `sync-test-what-the-feed-does-with-an-item` |
| `unlink-not-passed-over` | `techo-sync.el` | killed | shell-ert: `sync-test-link-items-are-passed-over`, `sync-test-what-the-feed-does-with-an-item` |
| `feed-unknown-op-passed-over` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-an-op-the-guide-does-not-list-is-the-node-changed` and 1 more |
| `feed-unknown-op-held-back` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-an-op-the-guide-does-not-list-is-the-node-changed` and 1 more |
| `feed-held-by-the-item-revision` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `sync-test-what-the-feed-does-with-an-item` |
| `feed-null-node-judged-after-link` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions` |
| `feed-no-snapshot-not-read` | `techo-sync.el` | killed | shell-ert: `sync-test-a-node-that-shows-no-snapshot-is-read`, `sync-test-what-the-feed-does-with-an-item` |
| `feed-snapshot-unchecked` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-refusals`, `sync-test-an-item-whose-node-contradicts-itself-is-refused` |
| `feed-node-older-than-its-item-taken` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-refusals`, `sync-test-an-item-whose-node-contradicts-itself-is-refused` |
| `feed-empty-page-below-latest-taken` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-refusals`, `sync-test-an-empty-page-below-its-latest-is-refused` |
| `feed-empty-page-at-an-unknown-seq-refused` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-an-empty-page-below-its-latest-is-refused` |
| `feed-empty-page-takes-its-cursor` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-kept`, `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-page-gives-the-position-to-keep` and 1 more |
| `feed-kept-seq-not-the-last` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-kept`, `sync-test-a-blocked-write-holds-only-its-note`, `sync-test-a-buffer-unlike-its-file-holds-its-note` and 35 more |
| `feed-done-writes-the-pages-cursor` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-an-empty-page-leaves-the-stored-cursor` |
| `feed-item-without-a-node-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-an-item-with-no-node-object-is-refused` |
| `feed-gone-note-told-again` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `feed-trace-test-differs-by-design`, `sync-test-what-the-feed-does-with-an-item` |
| `gone-never-lifted` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `sync-test-a-gone-note-back-is-taken-as-no-longer-gone`, `sync-test-a-gone-note-whose-node-shows-alive-comes-back` and 3 more |
| `gone-lift-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-back-is-taken-as-no-longer-gone`, `sync-test-a-gone-note-whose-node-shows-alive-comes-back`, `sync-test-a-purged-note-shown-alive-comes-back-and-moves-back` |
| `gone-lifted-without-the-lock` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-is-kept-behind-or-gone-only-under-the-lock` |
| `tried-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-behind-is-settled-by-its-base`, `sync-test-a-poll-during-a-catch-up-read-reads-the-note-once`, `sync-test-a-value-org-cannot-hold-is-read-once-per-revision` and 1 more |
| `tried-ignored-by-the-judge` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore` and 50 more |
| `judge-error-stops-the-feed` | `techo-sync.el` | killed | shell-ert: `sync-test-an-error-judging-a-note-holds-only-that-note` |
| `unreadable-file-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-an-unreadable-file-holds-only-its-note` |
| `read-5xx-falls-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-catch-up-read-a-down-server-fails-still-asks-the-page`, `sync-test-a-catch-up-read-s-5xx-holds-the-page-till-the-probe`, `sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed` and 2 more |
| `read-401-falls-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed` |
| `read-429-falls-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed` |
| `read-without-an-answer-falls-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed`, `sync-test-a-note-whose-read-is-unanswered-is-read-at-the-next-poll`, `sync-test-restore-answers-that-write-nothing` |
| `read-pause-commits-the-cursor` | `techo-sync.el` | killed | shell-ert: `sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed`, `sync-test-one-page-failure-says-one-line` |
| `late-hold-unchecked-before-the-read` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-copied-after-it-was-judged-is-not-read` |
| `late-hold-keeps-a-settled-conflict` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-copied-after-it-was-judged-is-not-read` |
| `late-hold-unchecked-at-the-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-stopped-or-copied-during-its-read-is-not-written` |
| `forgotten-read-stops-the-feed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-forgotten-while-its-read-is-out-is-passed-over` |
| `judge-ignores-the-notes-hold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-note-behind-is-told-at-the-poll-and-not-read` |
| `judge-keeps-a-settled-conflict` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-whose-copy-is-gone-catches-up-at-the-poll` |
| `catch-up-writes-an-archived-note` | `techo-sync.el` | killed | shell-ert: `sync-test-a-poll-during-a-catch-up-read-reads-the-note-once`, `sync-test-an-archived-note-is-read-once-per-revision` |
| `catch-up-unanswered-pauses` | `techo-sync.el` | killed | shell-ert: `sync-test-a-catch-up-read-a-down-server-fails-still-asks-the-page`, `sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed`, `sync-test-a-note-whose-read-is-unanswered-is-read-at-the-next-poll` |
| `catch-up-unanswered-keeps-the-rest` | `techo-sync.el` | killed | shell-ert: `sync-test-a-catch-up-read-a-down-server-fails-still-asks-the-page`, `sync-test-a-catch-up-read-s-5xx-holds-the-page-till-the-probe` |
| `catch-up-401-not-a-pause` | `techo-sync.el` | killed | shell-ert: `sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed` |
| `conflict-settled-without-the-lock` | `techo-sync.el` | killed | shell-ert: `sync-test-a-conflict-is-settled-only-under-the-lock` |
| `catch-up-reads-a-note-a-read-just-tried` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore` and 48 more |
| `judge-swallows-not-open` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lock-lost-while-a-poll-judges-ends-the-session` |
| `back-taken-as-gone` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-back-is-taken-as-no-longer-gone`, `sync-test-a-purged-note-shown-alive-comes-back-and-moves-back` |
| `behind-at-the-items-revision` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-falls-behind-at-its-nodes-revision` |
| `start-again-410-stops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-a-cursor-latest-just-gave-that-expires-stops-the-feed`, `sync-test-a-latest-with-no-cursor-ends-the-feeds-turn` and 18 more |
| `start-again-cursor-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-a-cursor-latest-just-gave-that-expires-stops-the-feed` and 47 more |
| `start-again-behind-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-starting-again-marks-each-note-at-rest-to-settle` |
| `start-again-gone-unsettled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-purged-note-read-again-after-a-restore-comes-back`, `sync-test-starting-again-marks-each-note-at-rest-to-settle` |
| `start-again-attempt-settled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-late-answer-in-the-hold-reads-the-node-again` and 8 more |
| `restore-learned-no-start-again` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-gone-note-whose-read-confirms-it-is-gone-no-more` and 32 more |
| `latest-after-reads` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-whose-read-confirms-it-is-gone-no-more`, `sync-test-a-latest-with-no-cursor-ends-the-feeds-turn`, `sync-test-a-note-as-it-was-is-confirmed-and-sends-the-new-mark` and 26 more |
| `latest-unmarked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-s-review-ends-at-another-restore`, `sync-test-a-restore-shown-by-latest-starts-again-once-more`, `sync-test-a-wait-does-not-outlive-its-state` |
| `settle-revision-only` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-whose-take-is-held-reviews-an-edit-at-its-next-read`, `sync-test-keep-mine-after-a-later-restore-waits-for-its-read`, `sync-test-keep-mine-cut-after-its-commit-sends-at-the-next-session` and 2 more |
| `settle-confirm-keeps-old-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-gone-note-whose-read-confirms-it-is-gone-no-more` and 8 more |
| `settle-edit-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-note-to-settle-is-read-and-in-review`, `sync-test-a-review-keeps-the-version-it-was-decided-on`, `sync-test-what-a-read-settles-after-starting-again` |
| `settle-item-held` | `techo-sync.el` | killed | shell-ert: `sync-test-an-item-of-a-note-to-settle-is-read-again` |
| `review-dispatches` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-a-note-the-restore-changed-with-an-edit-is-in-review`, `sync-test-a-note-whose-take-is-held-reviews-an-edit-at-its-next-read` and 5 more |
| `review-resume-clears` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-a-held-write-names-its-buffer-in-every-command`, `sync-test-a-note-the-restore-changed-with-an-edit-is-in-review` and 2 more |
| `recovery-clears-settle` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged`, `sync-test-a-write-cut-across-a-start-again-keeps-the-note-to-settle`, `sync-test-a-write-cut-before-its-acknowledgement-is-acknowledged-at-open` and 2 more |
| `restart-loop-unguarded` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cursor-latest-just-gave-that-expires-stops-the-feed`, `sync-test-the-loop-guard-stays-till-a-page-is-applied`, `sync-test-the-wait-keeps-the-feed-s-loop-guard` |
| `settle-held-read-again` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-to-take-whose-write-is-held-is-read-again`, `sync-test-a-note-whose-take-is-held-reviews-an-edit-at-its-next-read` |
| `settle-apply-held-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-changed-since-takes-it-as-the-feed-would` |
| `settle-read-held-by-its-file` | `techo-sync.el` | killed | shell-ert: `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-note-changed-since-takes-it-as-the-feed-would`, `sync-test-a-note-the-restore-changed-with-an-edit-is-in-review` and 23 more |
| `settle-404-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-in-the-trash-whose-settle-read-answers-404-stays-purged`, `sync-test-a-note-whose-read-answers-404-is-gone-and-settled`, `sync-test-a-step-taken-while-waiting-ends-the-wait` |
| `settle-read-while-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged` |
| `recovery-old-mark-unsettled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-write-cut-before-its-acknowledgement-is-acknowledged-at-open`, `sync-test-a-write-recovered-under-an-old-mark-is-to-settle-again`, `sync-test-take-theirs-cut-ends-in-the-review-or-the-take` |
| `restart-guard-dropped-by-a-poll` | `techo-sync.el` | killed | shell-ert: `sync-test-the-loop-guard-stays-till-a-page-is-applied` |
| `restart-guard-dropped-at-its-stop` | `techo-sync.el` | killed | shell-ert: `sync-test-the-loop-guard-stays-till-a-page-is-applied` |
| `settle-dispatches` | `techo-sync.el` | killed | shell-ert: `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-note-to-settle-sends-its-edit-only-after-its-read`, `sync-test-a-note-whose-take-is-held-reviews-an-edit-at-its-next-read` and 4 more |
| `settle-read-once-only` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-whose-take-is-held-reviews-an-edit-at-its-next-read` |
| `settle-not-read-at-a-poll` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore` and 49 more |
| `settle-read-held-as-any` | `techo-sync.el` | killed | shell-ert: `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-note-to-settle-sends-its-edit-only-after-its-read`, `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged` and 7 more |
| `settled-keeps-gone` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-whose-read-confirms-it-is-gone-no-more`, `sync-test-a-purged-note-read-again-after-a-restore-comes-back` |
| `latest-no-cursor-still-wanted` | `techo-sync.el` | killed | shell-ert: `sync-test-a-latest-with-no-cursor-ends-the-feeds-turn`, `sync-test-one-page-failure-says-one-line` |
| `settle-unmarked-confirmed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-settle-read-showing-no-mark-is-told-once-across-ticks`, `sync-test-a-settle-read-showing-no-mark-settles-nothing`, `sync-test-what-a-read-settles-after-starting-again` |
| `review-not-held-on-the-feed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-the-restore-changed-with-an-edit-is-in-review`, `sync-test-move-owed-none-while-the-note-holds-itself`, `sync-test-the-purge-of-a-note-in-review-says-its-ways-out-no-longer-work` |
| `store-record-not-replaced` | `techo-store.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-401-or-a-refusal-says-no-end` and 434 more |
| `store-fresh-sync-shared` | `techo-store.el` | killed | shell-ert: `sync-test-the-store-keeps-one-sync-record`, `sync-test-the-syncs-facts-come-from-the-record-and-the-answer` |
| `answer-not-techos-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-413-without-the-echo-stops-the-note`, `sync-test-a-create-answer-not-techos-is-a-fault`, `sync-test-a-lookup-stall-names-no-echo-of-the-put` and 2 more |
| `answer-not-techos-401-a-fault` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-events`, `sync-test-a-401-stalls-and-says-log-in`, `sync-test-an-echo-on-a-401-is-read-for-nothing` and 2 more |
| `lookup-plain-404-taken-as-gone` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-s-last-fault-of-any-kind-says-not-looked-up`, `sync-test-a-lookup-unanswered-is-asked-again-within-the-budget`, `sync-test-a-lookups-plain-404-is-a-fault` and 1 more |
| `answer-not-techos-not-in-doubt` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-answer-not-techos-is-a-fault`, `sync-test-an-answer-not-techos-may-have-applied` |
| `answer-not-techos-read-in-doubt` | `techo-sync.el` | killed | shell-ert: `sync-test-an-answer-not-techos-may-have-applied` |
| `fresh-sync-not-due` | `techo-store.el` | killed | shell-ert: `sync-test-facts-of-a-dispatch`, `sync-test-the-syncs-facts-come-from-the-record-and-the-answer` |
| `create-dispatch-while-syncing` | `techo-sync.el` | killed | shell-ert: `sync-test-facts-of-a-dispatch`, `sync-test-mark-facts-of-a-note` |
| `given-up-unknown-taken-as-settled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-lookup-asks-the-given-up-ids-first`, `sync-test-unknown-request-drops-a-given-up-id` |
| `unknown-request-head-forgotten` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-hold-s-review-says-a-change-of-life` and 7 more |
| `unmarked-put-sent` | `techo-sync.el` | killed | shell-ert: `sync-test-no-put-goes-without-a-mark` |
| `unmarked-create-sent` | `techo-sync.el` | killed | shell-ert: `sync-test-no-create-goes-without-a-mark` |
| `unmarked-write-owed-anyway` | `techo-sync.el` | killed | shell-ert: `sync-test-no-create-goes-without-a-mark`, `sync-test-no-put-goes-without-a-mark` |
| `unechoed-413-a-fault` | `techo-sync.el` | killed | shell-ert: `sync-test-a-413-without-the-echo-stops-the-note`, `sync-test-answers-become-events` |
| `unechoed-413-stops-unnamed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-413-without-the-echo-stops-the-note` |
| `unechoed-not-counted` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-answer-not-techos-is-a-fault`, `sync-test-a-lookup-stall-names-no-echo-of-the-put` |
| `unechoed-counts-5xx` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-refused-at-its-budget-stalls`, `sync-test-a-held-create-goes-again-with-the-new-mark`, `sync-test-a-save-in-the-hold-is-kept-and-sent-after-it` and 1 more |
| `unechoed-count-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-answer-not-techos-is-a-fault` |
| `unechoed-said-as-no-answer` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-answer-not-techos-is-a-fault` |
| `buffer-none-judged` | `techo-sync.el` | killed | shell-ert: `sync-test-buffer-problem-busy`, `sync-test-buffer-problem-none-or-one-clean` |
| `buffer-modified-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-buffer-edited-before-its-change-holds-its-note`, `sync-test-a-catch-up-that-fails-holds-only-its-note` and 14 more |
| `buffer-renamed-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-buffer-problem-renamed` |
| `buffer-two-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-buffer-problem-two-buffers`, `sync-test-two-buffers-hold-their-note` |
| `buffer-read-only-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-read-only-buffer-holds-its-note`, `sync-test-buffer-problem-read-only` |
| `buffer-stale-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-unlike-its-file-holds-its-note`, `sync-test-buffer-problem-text-not-the-files` |
| `buffer-text-by-identity` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-edited-before-its-change-holds-its-note`, `sync-test-a-buffer-that-will-not-take-the-change-holds-its-note`, `sync-test-a-buffer-through-a-link-takes-the-remote-change` and 17 more |
| `buffer-unibyte-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-literal-buffer-holds-its-note`, `sync-test-buffer-problem-not-text` |
| `buffer-busy-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-under-way-holds-a-note-open-in-a-buffer`, `sync-test-a-command-under-way-holds-the-merge`, `sync-test-a-prefix-key-or-a-search-holds-a-note-open-in-a-buffer` and 3 more |
| `buffer-busy-command-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-under-way-holds-a-note-open-in-a-buffer`, `sync-test-a-command-under-way-holds-the-merge`, `sync-test-an-open-buffer-takes-the-undo` and 1 more |
| `refresh-skipped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-that-will-not-take-the-change-holds-its-note`, `sync-test-a-buffer-through-a-link-takes-the-remote-change`, `sync-test-a-buffer-under-a-quoted-name-takes-the-remote-change` and 6 more |
| `refresh-not-judged-again` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-edited-before-its-change-holds-its-note`, `sync-test-a-command-under-way-holds-a-note-open-in-a-buffer`, `sync-test-a-prefix-key-or-a-search-holds-a-note-open-in-a-buffer` and 1 more |
| `refresh-refusal-not-held` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-that-will-not-take-the-change-holds-its-note` |
| `refresh-accepted-before-the-write` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-write-past-the-limit-leaves-the-view`, `note-test-a-write-inside-a-write-is-refused`, `sync-test-a-failed-write-leaves-the-buffer-as-it-was` |
| `refresh-refusal-not-cancelled` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-write-past-the-limit-leaves-the-view`, `note-test-a-write-inside-a-write-is-refused`, `sync-test-a-buffer-that-will-not-take-the-change-holds-its-note` and 1 more |
| `refresh-equality-unchecked` | `techo-note.el` | killed | shell-ert: `sync-test-a-buffer-that-will-not-take-the-change-holds-its-note` |
| `refresh-skipped-on-failed-sync` | `techo-note.el` | killed | shell-ert: `sync-test-a-failed-sync-still-refreshes-the-buffer` |
| `refresh-by-erase-insert` | `techo-note.el` | killed | shell-ert: `note-test-a-change-kept-puts-no-position-back`, `note-test-a-failed-write-past-the-limit-leaves-the-view`, `note-test-a-refresh-past-its-time-limit-replaces-the-text` and 5 more |
| `refresh-from-the-first-difference` | `techo-note.el` | killed | shell-ert: `note-test-a-change-kept-puts-no-position-back`, `note-test-a-failed-write-past-the-limit-leaves-the-view`, `note-test-a-refresh-past-its-time-limit-replaces-the-text` and 2 more |
| `refresh-keeps-undo` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text`, `note-test-refresh-is-no-undo-step`, `sync-test-a-buffer-through-a-link-takes-the-remote-change` and 10 more |
| `refresh-modtime-unset` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text`, `note-test-refresh-marks-the-buffer-saved`, `sync-test-a-buffer-through-a-link-takes-the-remote-change` and 10 more |
| `refresh-modtime-from-a-stat` | `techo-note.el` | killed | shell-ert: `note-test-a-save-after-a-racing-write-is-questioned`, `note-test-refresh-marks-the-buffer-saved` |
| `refresh-number-unset` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text`, `note-test-refresh-marks-the-buffer-saved` |
| `refresh-coding-kept` | `techo-note.el` | killed | shell-ert: `note-test-refresh-marks-the-buffer-saved` |
| `refresh-saved-size-kept` | `techo-note.el` | killed | shell-ert: `note-test-refresh-marks-the-buffer-saved` |
| `refresh-left-modified` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text`, `note-test-a-save-after-a-racing-write-is-questioned`, `note-test-refresh-is-no-undo-step` and 13 more |
| `note-buffers-look-at-remote` | `techo-note.el` | killed | shell-ert: `note-test-never-looks-at-a-remote-buffer`, `sync-test-missing-judges-the-directory-cheaply`, `sync-test-missing-never-looks-in-a-remote-directory` |
| `note-buffers-quoted-name-missed` | `techo-note.el` | killed | shell-ert: `sync-test-a-quoted-buffer-of-a-gone-file-holds-the-undo` |
| `note-buffers-by-number-only` | `techo-note.el` | killed | shell-ert: `sync-test-a-buffer-opened-after-the-deletion-is-to-be-killed`, `sync-test-a-buffer-opened-while-the-restore-is-read-holds-it`, `sync-test-a-move-waits-for-a-buffer-on-the-target` and 2 more |
| `buffer-quoted-name-read-as-another` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-under-a-quoted-name-takes-the-remote-change` |
| `refresh-takes-a-lock-file` | `techo-note.el` | killed | shell-ert: `note-test-refresh-takes-no-lock-file` |
| `note-write-reentry-unguarded` | `techo-note.el` | killed | shell-ert: `note-test-a-write-inside-a-write-is-refused`, `note-test-move-inside-a-write-is-refused` |
| `refresh-saves-the-buffer` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text`, `note-test-a-write-inside-a-write-is-refused`, `note-test-refresh-runs-no-save-hook-and-no-timer` and 14 more |
| `recovery-buffers-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-undo-retired-leaves-no-word-of-its-buffer`, `sync-test-a-held-write-is-told-once-across-polls`, `sync-test-a-held-write-names-its-buffer-in-every-command` and 8 more |
| `recovery-first-buffer-only` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-write-is-told-once-across-polls`, `sync-test-recovery-checks-every-buffer-on-the-file` |
| `recovery-edited-buffer-acknowledged` | `techo-sync.el` | killed | shell-ert: `sync-test-an-edited-buffer-through-a-link-holds-every-step`, `sync-test-recovery-buffer-problem-unsaved-edits`, `sync-test-recovery-keeps-the-intent-while-a-buffer-is-edited` |
| `recovery-stale-buffer-acknowledged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-undo-retired-leaves-no-word-of-its-buffer`, `sync-test-a-held-write-is-told-once-across-polls`, `sync-test-a-held-write-names-its-buffer-in-every-command` and 6 more |
| `recovery-literal-buffer-told-to-revert` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-buffer-problem-a-buffer-to-close`, `sync-test-recovery-tells-to-close-a-literal-or-other-coded-buffer` |
| `recovery-other-coding-told-to-revert` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-buffer-problem-a-buffer-to-close`, `sync-test-recovery-tells-to-close-a-literal-or-other-coded-buffer` |
| `buffer-facts-coding-unread` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-tells-to-close-a-literal-or-other-coded-buffer` |
| `recovery-text-by-identity` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-still-refreshes-the-buffer`, `sync-test-a-held-write-is-told-once-across-polls`, `sync-test-recovery-buffer-problem-none-or-each-clean` and 4 more |
| `recovery-judged-as-the-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-undo-retired-leaves-no-word-of-its-buffer`, `sync-test-a-held-write-is-told-once-across-polls`, `sync-test-a-held-write-names-its-buffer-in-every-command` and 6 more |
| `recovery-holds-any-bytes` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-drops-a-changed-or-gone-file-though-a-buffer-is-stale` |
| `recovery-auto-save-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-keeps-the-intent-while-an-auto-save-file-is-newer` |
| `recovery-hold-words-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-two-different-files-deletes-neither`, `sync-test-a-cut-move-whose-names-or-directory-are-gone-keeps-its-intent`, `sync-test-a-file-put-at-the-old-name-during-the-move-is-kept` and 13 more |
| `behind-hides-the-hold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-whose-names-or-directory-are-gone-keeps-its-intent`, `sync-test-a-held-write-is-told-once-across-polls`, `sync-test-a-held-write-names-its-buffer-in-every-command` and 2 more |
| `undo-hides-the-hold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-write-names-its-buffer-in-every-command` |
| `resume-hides-the-hold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-write-names-its-buffer-in-every-command` |
| `judge-behind-judges-a-held-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-write-is-told-once-across-polls`, `sync-test-recovery-keeps-the-intent-while-an-auto-save-file-is-newer` |
| `recovery-takes-other-bytes` | `techo-sync.el` | killed | shell-ert: `sync-test-a-dropped-merge-intent-says-the-merge`, `sync-test-a-save-from-a-held-buffer-merges-on-the-old-base`, `sync-test-a-write-cut-and-then-changed-is-dropped-at-open` |
| `review-keeps-no-node` | `techo-sync.el` | killed | shell-ert: `sync-test-a-review-keeps-the-version-it-was-decided-on` |
| `review-keeps-no-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolved-note-starts-again-as-any-note`, `sync-test-a-review-keeps-the-version-it-was-decided-on`, `sync-test-a-stopped-note-in-review-is-resumed-then-resolved` and 8 more |
| `resolve-keeps-the-old-base` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolved-note-starts-again-as-any-note`, `sync-test-after-the-lookups-the-head-is-decided`, `sync-test-keep-mine-after-a-later-restore-waits-for-its-read` and 3 more |
| `resolve-keeps-the-old-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-resolved-note-starts-again-as-any-note`, `sync-test-a-save-in-a-hold-s-review-is-kept-for-the-resolve` and 3 more |
| `resolve-agrees-the-file` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-resolve-waits-for-an-undo-not-acknowledged`, `sync-test-a-resolved-note-starts-again-as-any-note` and 13 more |
| `resolve-agrees-the-old-base` | `techo-sync.el` | killed | shell-ert: `sync-test-keep-mine-with-nothing-to-send-reads-a-newer-revision`, `sync-test-resolved-rests-on-the-reviews-version` |
| `resolve-save-not-the-file` | `techo-sync.el` | killed | shell-ert: `sync-test-keep-mine-after-a-later-restore-waits-for-its-read`, `sync-test-keep-mine-cut-after-its-commit-sends-at-the-next-session`, `sync-test-keep-mine-sends-the-file-on-the-reviews-version` and 2 more |
| `resolve-leaves-the-review` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-resolve-waits-for-an-undo-not-acknowledged`, `sync-test-a-resolved-412-review-drops-its-request` and 20 more |
| `resolve-unsaved-edits-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolve-refused-changes-nothing`, `sync-test-what-a-resolve-refuses` |
| `resolve-request-out-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolve-refused-changes-nothing`, `sync-test-what-a-resolve-refuses` |
| `resolve-not-in-review` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-resolve-refused-changes-nothing`, `sync-test-what-a-resolve-refuses` |
| `resolve-outside-an-event` | `techo-sync.el` | killed | shell-ert: `sync-test-keep-mine-is-one-commit-with-its-dispatch` |
| `take-sends` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-save-in-a-hold-s-review-is-kept-for-the-resolve` and 8 more |
| `take-keeps-the-review` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-save-in-a-hold-s-review-is-kept-for-the-resolve`, `sync-test-a-stopped-note-in-review-is-resumed-then-resolved` and 5 more |
| `take-busy-by-its-own-command` | `techo-sync.el` | killed | shell-ert: `sync-test-take-theirs-writes-the-reviews-version` |
| `take-intent-marked-synced` | `techo-sync.el` | killed | shell-ert: `sync-test-take-theirs-after-a-later-restore-keeps-its-mark` |
| `take-held-by-its-edit` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-save-in-a-hold-s-review-is-kept-for-the-resolve`, `sync-test-a-stopped-note-in-review-is-resumed-then-resolved` and 7 more |
| `take-held-by-the-disk` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-blocked-undo-changes-nothing`, `sync-test-a-command-under-way-holds-the-merge` and 49 more |
| `confirmation-keeps-the-review` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolved-note-starts-again-as-any-note` |
| `resolve-drops-settle` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undone-review-meets-a-later-restore`, `sync-test-keep-mine-after-a-later-restore-waits-for-its-read`, `sync-test-resolved-rests-on-the-reviews-version` |
| `resolve-drops-a-newer-revision` | `techo-sync.el` | killed | shell-ert: `sync-test-keep-mine-with-nothing-to-send-reads-a-newer-revision`, `sync-test-resolved-rests-on-the-reviews-version` |
| `resolve-keeps-a-revision-it-holds` | `techo-sync.el` | killed | shell-ert: `sync-test-resolved-rests-on-the-reviews-version` |
| `resolve-keeps-a-wait` | `techo-sync.el` | killed | shell-ert: `sync-test-resolved-rests-on-the-reviews-version` |
| `review-ended-keeps-the-why` | `techo-sync.el` | killed | shell-ert: `sync-test-keep-mine-with-nothing-to-send-reads-a-newer-revision`, `sync-test-resolved-rests-on-the-reviews-version`, `sync-test-take-theirs-with-a-newer-revision-waiting-reads-it-next` |
| `resolve-techo-at-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stopped-note-in-review-is-resumed-then-resolved`, `sync-test-what-a-resolve-refuses` |
| `review-resume-keeps-the-stop` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-a-stopped-note-in-review-is-resumed-then-resolved` |
| `take-busy-under-any-command` | `techo-sync.el` | killed | shell-ert: `sync-test-take-theirs-inside-another-command-is-held` |
| `merge-cells-unbounded` | `techo-note.el` | killed | shell-ert: `note-test-merge-past-its-cells-is-too-large`, `sync-test-decide-what-both-sides-changed-is-reviewed` |
| `merge-cells-at-the-bound-refused` | `techo-note.el` | killed | shell-ert: `note-test-merge-past-its-cells-is-too-large` |
| `merge-cells-of-one-side` | `techo-note.el` | killed | shell-ert: `note-test-merge-past-its-cells-is-too-large` |
| `merge-conflicts-taken` | `techo-note.el` | killed | shell-ert: `note-test-merge-conflicting-lines`, `note-test-merge-ends-in-a-newline`, `note-test-merge-is-the-prototypes` and 10 more |
| `merge-remote-side-taken-from-local` | `techo-note.el` | killed | shell-ert: `note-test-merge-ends-in-a-newline`, `note-test-merge-is-the-prototypes`, `note-test-merge-takes-separate-lines` and 44 more |
| `merge-body-not-normalized` | `techo-note.el` | killed | shell-ert: `note-test-merge-ends-in-a-newline`, `note-test-merge-is-the-prototypes` |
| `decide-no-fault` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-not-past-an-id-given-up-decides-nothing`, `sync-test-decide-a-head-not-past-the-base-is-a-fault` |
| `decide-head-at-the-revision-is-past` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-not-past-an-id-given-up-decides-nothing`, `sync-test-a-head-not-past-the-revision-expected-is-read-again`, `sync-test-decide-a-head-not-past-the-base-is-a-fault` |
| `decide-state-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-archived-or-moved-is-a-hand-off-that-stops`, `sync-test-after-the-lookups-the-head-is-decided`, `sync-test-decide-a-change-of-life-is-handed-off` and 2 more |
| `decide-parent-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-archived-or-moved-is-a-hand-off-that-stops`, `sync-test-decide-a-change-of-life-is-handed-off`, `upload-trace-test-answer-facts` and 1 more |
| `decide-too-large-merged` | `techo-sync.el` | killed | shell-ert: `sync-test-decide-what-both-sides-changed-is-reviewed` |
| `decide-prose-conflict-merged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it` and 6 more |
| `decide-tags-on-both-sides-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-title-or-tags-changed-on-both-sides-go-to-review`, `sync-test-decide-what-both-sides-changed-is-reviewed`, `upload-trace-test-answer-facts` and 3 more |
| `decide-tags-acknowledgment-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-decide-separate-lines-merge` |
| `decide-title-on-both-sides-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-title-or-tags-changed-on-both-sides-go-to-review`, `sync-test-decide-what-both-sides-changed-is-reviewed`, `upload-trace-test-answer-facts` and 1 more |
| `decide-tags-after-the-title` | `techo-sync.el` | killed | shell-ert: `sync-test-decide-what-both-sides-changed-is-reviewed` |
| `decide-same-change-conflicts` | `techo-sync.el` | killed | shell-ert: `sync-test-decide-what-the-server-holds-already-is-kept`, `upload-trace-test-answer-facts`, `upload-trace-test-states` |
| `decide-never-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-the-merge-keeps-goes-on-top-of-the-head`, `sync-test-decide-keeps-a-refusal-that-stands`, `sync-test-decide-what-the-server-holds-already-is-kept` and 3 more |
| `head-not-past-decided` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-not-past-the-revision-expected-is-read-again`, `sync-test-a-head-read-with-no-revision-is-read-again` |
| `head-held-not-past-a-fault` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-base-read-before-the-sync-is-held-at-its-refusal` and 15 more |
| `head-read-not-sent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-412-reads-the-head`, `sync-test-a-412-review-ends-at-a-restore` and 62 more |
| `head-read-lost-not-due` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-read-with-no-body-stops-saying-so`, `sync-test-a-late-answer-in-the-hold-reads-the-node-again`, `sync-test-a-stopped-412-reads-the-head-once-resumed` and 1 more |
| `checking-stops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-read-with-no-body-stops-saying-so`, `sync-test-a-resume-in-the-hold-reads-the-node-again`, `sync-test-a-stopped-412-reads-the-head-once-resumed` and 2 more |
| `merging-stops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-blocked-undo-changes-nothing`, `sync-test-a-command-under-way-holds-the-merge` and 43 more |
| `review-stops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it`, `sync-test-a-hold-not-as-it-was-goes-to-review` and 5 more |
| `kept-refusal-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-decide-keeps-a-refusal-that-stands` |
| `apply-refusal-ignored` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-other-facts`, `upload-trace-test-states` |
| `apply-refused-request-not-merged` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-step-records`, `upload-trace-test-values` |
| `kept-agrees-what-was-sent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-the-merge-keeps-goes-on-top-of-the-head` |
| `apply-agrees-the-merge` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-blocked-undo-changes-nothing`, `sync-test-a-command-under-way-holds-the-merge` and 39 more |
| `agreed-on-the-file-as-it-is` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-blocked-undo-changes-nothing`, `sync-test-a-command-under-way-holds-the-merge` and 40 more |
| `agreed-at-the-head-injected` | `techo-sync.el` | killed | shell-ert: `sync-test-after-the-lookups-the-head-is-decided`, `sync-test-the-same-change-on-both-sides-sends-nothing` |
| `apply-rests-on-the-old-base` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-file-that-cannot-take-the-merge-holds-it`, `sync-test-a-head-not-past-the-revision-expected-is-read-again` and 16 more |
| `merge-sent-with-the-refused-id` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-later-save-replaces` and 6 more |
| `review-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it`, `sync-test-a-hold-not-as-it-was-goes-to-review` and 9 more |
| `review-keeps-no-mark-after-a-412` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it`, `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-save-in-a-hold-s-review-is-kept-for-the-resolve` and 2 more |
| `review-reason-dropped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-a-merge-made-again-that-conflicts-goes-to-review`, `sync-test-a-merge-the-file-cannot-hold-goes-to-review` and 5 more |
| `review-result-is-the-event` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-the-same-lines-changed-go-to-review` |
| `review-untold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-merge-made-again-that-conflicts-goes-to-review`, `sync-test-the-same-lines-changed-go-to-review` |
| `review-ended-keeps-the-request` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolved-412-review-drops-its-request` |
| `apply-never-due` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-blocked-undo-changes-nothing`, `sync-test-a-command-under-way-holds-the-merge` and 43 more |
| `apply-from-the-last-save` | `techo-sync.el` | killed | shell-ert: `sync-test-a-dropped-merge-intent-says-the-merge`, `sync-test-a-merge-is-made-from-the-file-as-it-is` |
| `apply-write-unblocked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-that-cannot-take-the-merge-holds-it` |
| `apply-file-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-that-cannot-take-the-merge-holds-it` |
| `apply-busy-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-under-way-holds-the-merge` |
| `apply-conflict-written` | `techo-sync.el` | killed | shell-ert: `sync-test-a-merge-made-again-that-conflicts-goes-to-review` |
| `apply-unholdable-written` | `techo-sync.el` | killed | shell-ert: `sync-test-a-merge-the-file-cannot-hold-goes-to-review` |
| `apply-held-told-each-time` | `techo-sync.el` | killed | shell-ert: `sync-test-unsaved-edits-hold-the-merge-till-saved` |
| `apply-intent-not-committed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-dropped-merge-intent-says-the-merge`, `sync-test-a-held-write-names-its-buffer-in-every-command`, `sync-test-a-merge-is-taken-in-one-commit` and 3 more |
| `apply-taken-outside-an-event` | `techo-sync.el` | killed | shell-ert: `sync-test-a-merge-is-taken-in-one-commit` |
| `apply-undo-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-blocked-undo-changes-nothing`, `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-a-held-undo-retired-leaves-no-word-of-its-buffer` and 21 more |
| `apply-recovered-as-a-feed-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-merge-is-taken-in-one-commit` |
| `merging-save-waits-for-a-poll` | `techo-sync.el` | killed | shell-ert: `sync-test-unsaved-edits-hold-the-merge-till-saved` |
| `sync-412-reads-on` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-s-final-412-reads-nothing` |
| `review-kept-through-a-restore` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-hold-s-review-ends-at-another-restore` |
| `review-412-resolved-under-another-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-what-a-412-review-refuses` |
| `review-412-resolved-while-held` | `techo-sync.el` | killed | shell-ert: `sync-test-what-a-412-review-refuses` |
| `review-restored-refused-under-another-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-keep-mine-after-a-later-restore-waits-for-its-read`, `sync-test-take-theirs-after-a-later-restore-keeps-its-mark`, `sync-test-what-a-412-review-refuses` |
| `resolve-keeps-without-the-synced-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-that-missed-a-restore-is-not-resolved` |
| `resolve-takes-without-the-synced-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-that-missed-a-restore-is-not-resolved` |
| `merge-under-a-missed-restore` | `techo-sync.el` | killed | shell-ert: `sync-test-a-merge-that-missed-a-restore-stops` |
| `merge-keeps-the-saves-props` | `techo-sync.el` | killed | shell-ert: `sync-test-a-merge-brings-the-servers-techo-at`, `sync-test-an-undo-keeps-the-servers-techo-at`, `sync-test-decide-takes-the-heads-props` |
| `kept-ignores-the-props` | `techo-sync.el` | killed | shell-ert: `sync-test-a-merge-brings-the-servers-techo-at`, `sync-test-decide-takes-the-heads-props` |
| `merge-another-id-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-that-cannot-take-the-merge-holds-it` |
| `merge-content-type-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-that-cannot-take-the-merge-holds-it` |
| `head-revision-not-a-number-decided` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-read-with-no-revision-is-read-again` |
| `head-lacking-merged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-read-with-no-body-stops-saying-so` |
| `head-lacking-title-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-read-with-no-body-stops-saying-so` |
| `head-read-spent-words-of-the-table` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-the-head-reads-budget-spent-says-to-resume` |
| `merge-hold-shows-the-signal` | `techo-sync.el` | killed | shell-ert: `sync-test-a-merge-s-write-held-says-why-in-words` |
| `undo-no-merge-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-that-changes-the-body-drops-the-undo`, `sync-test-an-undo-refused-changes-nothing`, `sync-test-what-an-undo-refuses` |
| `undo-stopped-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-what-an-undo-refuses` |
| `undo-review-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-what-an-undo-refuses` |
| `undo-settle-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-what-an-undo-refuses` |
| `undo-request-out-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-refused-changes-nothing`, `sync-test-what-an-undo-refuses` |
| `undo-unsaved-edits-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-quoted-buffer-of-a-gone-file-holds-the-undo`, `sync-test-an-edited-buffer-through-a-link-holds-every-step`, `sync-test-an-undo-refused-changes-nothing` and 1 more |
| `undo-changed-file-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-refused-changes-nothing`, `sync-test-what-an-undo-refuses` |
| `undo-writes-the-merge` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-undo-retired-leaves-no-word-of-its-buffer`, `sync-test-a-held-write-names-its-buffer-in-every-command`, `sync-test-a-resolve-waits-for-an-undo-not-acknowledged` and 9 more |
| `undo-not-reviewed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-a-held-write-names-its-buffer-in-every-command`, `sync-test-a-resolve-waits-for-an-undo-not-acknowledged` and 10 more |
| `undo-keeps-the-undo-record` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-after-the-merge-landed`, `sync-test-an-undo-before-the-merge-is-sent`, `sync-test-an-undo-cut-after-its-write-is-taken-at-the-poll` and 1 more |
| `undo-review-on-the-remote` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolve-waits-for-an-undo-not-acknowledged`, `sync-test-an-undo-after-the-merge-landed`, `sync-test-an-undo-after-two-merges-reaches-the-saved-text` and 3 more |
| `undo-busy-by-its-own-command` | `techo-sync.el` | killed | shell-ert: `sync-test-an-open-buffer-takes-the-undo` |
| `save-keeps-the-undo-record` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-that-changes-the-body-drops-the-undo` |
| `undo-recovery-keeps-the-review` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-undo-retired-leaves-no-word-of-its-buffer`, `sync-test-an-undo-cut-before-its-write-keeps-the-merge` |
| `undo-recovered-as-a-feed-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolve-waits-for-an-undo-not-acknowledged`, `sync-test-an-undo-cut-after-its-write-is-taken-at-the-poll`, `sync-test-recovery-keeps-the-intent-while-a-buffer-is-stale` |
| `undo-changed-recovery-keeps-the-undo` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-cut-before-its-write-keeps-the-merge` |
| `settled-lifts-an-undone-review` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undone-review-meets-a-later-restore` |
| `undone-review-refused-under-another-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undone-review-meets-a-later-restore` |
| `resolve-intent-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-write-names-its-buffer-in-every-command`, `sync-test-a-resolve-waits-for-an-undo-not-acknowledged` |
| `take-gone-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-is-not-undone-nor-taken` |
| `undo-gone-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-is-not-undone-nor-taken` |
| `save-drops-the-undo-on-the-body-only` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-that-changes-the-body-drops-the-undo` |
| `merge-undo-not-chained` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-after-two-merges-reaches-the-saved-text` |
| `undo-puts-back-the-old-props` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-keeps-the-servers-techo-at` |
| `undo-write-unblocked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-blocked-undo-changes-nothing` |
| `undo-hold-says-poll-again` | `techo-sync.el` | killed | shell-ert: `sync-test-a-blocked-undo-changes-nothing` |
| `undo-changed-review-keeps-its-words` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-cut-before-its-write-keeps-the-merge` |
| `lookup-not-sent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-create-s-final-412-reads-nothing`, `sync-test-a-given-up-write-found-landed-stops-saying-so` and 8 more |
| `looking-stops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-a-resume-in-the-hold-reads-the-node-again` |
| `lookup-lost-not-due` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so` |
| `lookup-never-decides` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-head-not-past-an-id-given-up-decides-nothing`, `sync-test-a-hold-not-as-it-was-goes-to-review` and 12 more |
| `held-request-merged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-hold-s-review-ends-at-another-restore`, `sync-test-a-hold-s-review-says-a-change-of-life` and 7 more |
| `expected-ignores-given-up` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-not-past-an-id-given-up-decides-nothing` |
| `head-not-past-decides-nothing` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-not-past-an-id-given-up-decides-nothing` |
| `shell-stops-ignored` | `techo-sync.el` | killed | shell-ert: `create-trace-test-states`, `sync-test-a-head-not-past-an-id-given-up-decides-nothing` |
| `held-review-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-hold-s-review-says-a-change-of-life`, `sync-test-a-node-not-as-it-was-is-not-sent-again` and 2 more |
| `held-review-outlives-a-restore` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-s-review-ends-at-another-restore` |
| `held-review-result-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review` |
| `lookup-text-unread` | `techo-sync.el` | killed | shell-ert: `sync-test-after-the-lookups-the-head-is-decided` |
| `lookup-unanswered-words-of-the-table` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so` |
| `lookup-stall-words-generic` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-s-last-fault-of-any-kind-says-not-looked-up`, `sync-test-a-lookup-stall-names-no-echo-of-the-put`, `sync-test-a-lookup-unanswered-is-asked-again-within-the-budget` and 1 more |
| `given-up-landing-said-as-own` | `techo-sync.el` | killed | shell-ert: `sync-test-a-given-up-write-found-landed-stops-saying-so` |
| `looking-restore-not-taken-as-checking` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-learnt-while-looking-holds-the-request` |
| `held-review-save-stops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-in-a-hold-s-review-is-kept-for-the-resolve` |
| `held-review-save-keeps-any-ack` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-in-a-hold-s-review-keeps-an-acknowledgment-it-holds` |
| `lookup-stall-left-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-lookups-past-the-budget-say-how-many-are-left` |
| `unechoed-said-at-a-read-stall` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-stall-names-no-echo-of-the-put` |
| `read-stop-resumed-on-the-spent-budget` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-the-head-reads-budget-spent-says-to-resume` |
| `decision-made-while-ids-pending` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-with-an-id-pending-merges-nothing` |
| `unanswered-for-a-held-lookup` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-lookup-fault-keeps-the-tables-words` |
| `life-change-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-s-review-says-a-change-of-life` |
| `backoff-429-not-a-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-a-502-or-429-to-a-head-read-is-a-fault`, `sync-test-a-page-s-5xx-pauses-the-feed`, `sync-test-failure-classes` |
| `backoff-502-not-a-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-a-502-or-429-to-a-head-read-is-a-fault`, `sync-test-a-page-s-5xx-pauses-the-feed`, `sync-test-failure-classes` |
| `backoff-4xx-a-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-a-cursor-latest-just-gave-that-expires-stops-the-feed`, `sync-test-a-latest-with-no-cursor-ends-the-feeds-turn` and 25 more |
| `backoff-past-5xx-a-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-failure-classes` |
| `backoff-silence-not-a-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-probe-doubles-the-wait`, `sync-test-a-lost-create-waits-for-its-own-wait-and-the-client-s`, `sync-test-failure-classes` and 2 more |
| `backoff-refusal-a-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-failure-classes` |
| `backoff-fails-not-counted` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait`, `sync-test-a-failed-probe-doubles-the-wait`, `sync-test-a-lost-create-waits-for-its-own-wait-and-the-client-s` and 4 more |
| `backoff-not-doubled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait`, `sync-test-a-failed-probe-doubles-the-wait`, `sync-test-a-lost-create-waits-for-its-own-wait-and-the-client-s` and 4 more |
| `backoff-doubling-overflows` | `techo-sync.el` | killed | shell-ert: `sync-test-down-after-doubles-to-its-most` |
| `backoff-jitter-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-down-after-doubles-to-its-most`, `sync-test-the-shell-draws-the-jitter` |
| `backoff-most-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-down-after-doubles-to-its-most`, `sync-test-the-wait-is-never-shorter-than-a-second` |
| `backoff-retry-after-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait`, `sync-test-a-failed-probe-doubles-the-wait`, `sync-test-a-poll-during-the-wait-probes-then-asks-the-page` and 5 more |
| `backoff-floor-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-server-s-wait-is-told-its-end`, `sync-test-a-command-during-the-wait`, `sync-test-a-poll-during-the-wait-probes-then-asks-the-page` and 6 more |
| `backoff-wait-holds-at-its-end` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-catch-up-read-s-5xx-holds-the-page-till-the-probe` and 22 more |
| `backoff-jitter-past-one` | `techo-sync.el` | killed | shell-ert: `sync-test-the-jitter-is-a-fraction` |
| `backoff-most-not-five-minutes` | `techo-sync.el` | killed | shell-ert: `sync-test-settings-and-commands-are-declared` |
| `backoff-gate-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-catch-up-read-s-5xx-holds-the-page-till-the-probe` and 26 more |
| `backoff-pump-ignores-the-wait` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-catch-up-read-s-5xx-holds-the-page-till-the-probe` and 25 more |
| `backoff-wait-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-catch-up-read-s-5xx-holds-the-page-till-the-probe` and 16 more |
| `backoff-probe-skipped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-catch-up-read-s-5xx-holds-the-page-till-the-probe` and 23 more |
| `backoff-owe-ignores-the-gate` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-command-during-the-server-s-wait-is-told-its-end` and 13 more |
| `backoff-probe-answer-unmarked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-probe-answered-while-a-sync-is-due-changes-nothing`, `sync-test-a-probe-showing-another-mark-brings-a-sync` |
| `backoff-probe-not-marked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-catch-up-read-s-5xx-holds-the-page-till-the-probe` and 21 more |
| `backoff-command-not-marked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-s-503-holds-nothing-back`, `sync-test-a-sign-in-during-the-wait-tries-the-server-now` |
| `backoff-command-gates` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-s-503-holds-nothing-back`, `sync-test-a-sign-in-during-the-wait-tries-the-server-now` |
| `backoff-most-nil-still-waits` | `techo-sync.el` | killed | shell-ert: `sync-test-a-502-or-429-to-a-head-read-is-a-fault`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-catch-up-read-a-down-server-fails-still-asks-the-page` and 33 more |
| `backoff-timer-not-armed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-catch-up-read-s-5xx-holds-the-page-till-the-probe` and 19 more |
| `backoff-wait-said-each-time` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-that-keeps-coming-back-is-said-once`, `sync-test-the-wait-is-said-once-and-its-end` |
| `backoff-asked-failure-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` |
| `backoff-reset-by-the-probe` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-wait-that-keeps-coming-back-is-said-once`, `sync-test-reads-but-not-writes-still-doubles` and 1 more |
| `backoff-probe-success-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-catch-up-read-s-5xx-holds-the-page-till-the-probe` and 17 more |
| `backoff-never-cleared` | `techo-sync.el` | killed | shell-ert: `sync-test-a-page-s-5xx-starts-the-wait-and-its-probe-asks-the-page-again`, `sync-test-a-wait-that-keeps-coming-back-is-said-once`, `sync-test-an-outage-costs-a-note-one-request` and 2 more |
| `backoff-end-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-page-s-5xx-starts-the-wait-and-its-probe-asks-the-page-again`, `sync-test-a-wait-that-keeps-coming-back-is-said-once`, `sync-test-the-wait-is-said-once-and-its-end` |
| `backoff-command-waits` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-server-s-wait-is-told-its-end`, `sync-test-a-command-during-the-wait`, `sync-test-a-lost-create-waits-for-its-own-wait-and-the-client-s` and 4 more |
| `backoff-command-probe-unmarked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` |
| `backoff-command-ignores-retry-after` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-server-s-wait-is-told-its-end`, `sync-test-a-command-during-the-wait`, `sync-test-a-poll-during-the-wait-probes-then-asks-the-page` and 4 more |
| `backoff-command-timer-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` |
| `backoff-command-not-asked-now` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-server-s-wait-is-told-its-end`, `sync-test-a-command-during-the-wait`, `sync-test-a-lost-create-waits-for-its-own-wait-and-the-client-s` and 3 more |
| `poll-not-asked-now` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-server-s-wait-is-told-its-end`, `sync-test-a-command-during-the-wait`, `sync-test-a-poll-during-the-wait-probes-then-asks-the-page` and 1 more |
| `push-not-asked-now` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-server-s-wait-is-told-its-end`, `sync-test-a-command-during-the-wait`, `sync-test-a-lost-create-waits-for-its-own-wait-and-the-client-s` and 1 more |
| `resume-not-asked-now` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` |
| `resolve-not-asked-now` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` |
| `backoff-old-timer-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` |
| `backoff-timer-left-at-the-end` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-ends-with-the-session` |
| `backoff-kept-at-close` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-401-stalls-and-says-log-in`, `sync-test-a-command-during-the-wait` and 155 more |
| `backoff-kept-at-logout` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-ends-with-the-session` |
| `backoff-down-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-behind-tells-the-feed-s-stop-and-the-wait`, `sync-test-restore-during-the-wait`, `sync-test-the-wait-is-said-once-and-its-end` and 1 more |
| `read-5xx-stops-the-note` | `techo-sync.el` | killed | shell-ert: `sync-test-a-502-or-429-to-a-head-read-is-a-fault` |
| `lookup-5xx-stops-the-note` | `techo-sync.el` | killed | shell-ert: `sync-test-a-502-or-429-to-a-head-read-is-a-fault` |
| `backoff-first-not-floored` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-is-never-shorter-than-a-second` |
| `backoff-most-not-floored` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-is-never-shorter-than-a-second` |
| `backoff-type-takes-zero` | `techo-sync.el` | killed | shell-ert: `sync-test-settings-and-commands-are-declared` |
| `backoff-most-type-takes-zero` | `techo-sync.el` | killed | shell-ert: `sync-test-settings-and-commands-are-declared` |
| `backoff-kept-at-a-new-address` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-address-ends-the-wait` |
| `sign-in-not-asked-now` | `techo-sync.el` | killed | shell-ert: `sync-test-a-sign-in-during-the-wait-tries-the-server-now` |
| `backoff-timer-armed-late` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-catch-up-read-s-5xx-holds-the-page-till-the-probe` and 18 more |
| `backoff-idle-wait-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-create-waits-for-its-own-wait-and-the-client-s` |
| `backoff-lifted-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end` |
| `backoff-lift-unmarked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-create-waits-for-its-own-wait-and-the-client-s` |
| `backoff-floor-words-name-the-end` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-server-s-wait-is-told-its-end` |
| `backoff-floor-not-jittered` | `techo-sync.el` | killed | shell-ert: `sync-test-down-after-takes-retry-after-as-a-floor` |
| `backoff-jittered-floor-uncapped` | `techo-sync.el` | killed | shell-ert: `sync-test-down-after-caps-retry-after-and-ignores-a-date` |
| `backoff-jitter-not-drawn` | `techo-sync.el` | killed | shell-ert: `sync-test-the-shell-draws-the-jitter` |
| `backoff-signed-out-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-signed-out-waits-for-a-login` |
| `backoff-down-signed-out-unasked` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-signed-out-waits-for-a-login` |
| `backoff-signed-out-answer-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-probe-answered-401-waits-for-a-login` |
| `backoff-refusal-ends-the-wait` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end` |
| `backoff-refused-probe-loops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end` |
| `backoff-refused-probe-not-rearmed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end` |
| `backoff-wait-length-lost` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end` |
| `page-5xx-stops-the-feed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-page-s-5xx-pauses-the-feed`, `sync-test-a-page-s-5xx-starts-the-wait-and-its-probe-asks-the-page-again`, `sync-test-a-pause-names-the-interval-the-timer-repeats-at` and 4 more |
| `poll-not-armed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-401-to-the-feed-s-start-says-to-log-in`, `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll` and 18 more |
| `poll-armed-at-zero` | `techo-sync.el` | killed | shell-ert: `sync-test-sign-in-arms-the-poll` |
| `poll-armed-once-only` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-401-to-the-feed-s-start-says-to-log-in`, `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll` and 18 more |
| `poll-first-tick-late` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-401-to-the-feed-s-start-says-to-log-in`, `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll` and 18 more |
| `poll-first-tick-not-a-second` | `techo-sync.el` | killed | shell-ert: `sync-test-the-poll-s-default-interval` |
| `poll-old-timer-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-interval-re-arms-the-poll`, `sync-test-a-pause-names-the-interval-the-timer-repeats-at`, `sync-test-a-pause-says-when-techo-polls-again` and 15 more |
| `poll-not-disarmed-at-close` | `techo-sync.el` | killed | shell-ert: `sync-test-a-page-s-5xx-pauses-the-feed`, `sync-test-a-pause-says-when-techo-polls-again`, `sync-test-close-and-logout-disarm-the-poll` |
| `poll-not-disarmed-at-logout` | `techo-sync.el` | killed | shell-ert: `sync-test-close-and-logout-disarm-the-poll` |
| `poll-disarmed-at-a-401` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-new-interval-re-arms-the-poll` |
| `poll-interval-change-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-401-to-the-feed-s-start-says-to-log-in`, `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll` and 17 more |
| `poll-armed-signed-out` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-interval-re-arms-the-poll` |
| `poll-not-re-armed-after-a-401` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-interval-re-arms-the-poll` |
| `poll-not-armed-at-sign-in` | `techo-sync.el` | killed | shell-ert: `sync-test-sign-in-arms-the-poll` |
| `poll-tick-asks-now` | `techo-sync.el` | killed | shell-ert: `sync-test-a-tick-during-the-wait-sends-nothing`, `sync-test-a-tick-is-no-command` |
| `poll-default-not-a-minute` | `techo-sync.el` | killed | shell-ert: `sync-test-the-poll-s-default-interval` |
| `poll-interval-type-takes-zero` | `techo-sync.el` | killed | shell-ert: `sync-test-the-poll-s-default-interval` |
| `poll-stop-said-every-tick` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-waits-for-an-open-buffer`, `sync-test-a-settle-read-showing-no-mark-is-told-once-across-ticks`, `sync-test-a-stopped-feed-is-said-once-across-ticks` and 3 more |
| `said-once-never-forgotten` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stopped-feed-is-said-once-across-ticks` |
| `said-once-kept-at-a-hand-poll` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stopped-feed-is-said-once-across-ticks` |
| `said-once-kept-at-sign-in` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stopped-feed-is-said-once-across-ticks` |
| `said-once-kept-at-close` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stopped-feed-is-said-once-across-ticks` |
| `pause-said-during-the-wait` | `techo-sync.el` | killed | shell-ert: `sync-test-a-pause-names-the-interval-the-timer-repeats-at`, `sync-test-one-page-failure-says-one-line` |
| `poll-wanted-page-lost-in-a-wait` | `techo-sync.el` | killed | shell-ert: `sync-test-a-page-s-5xx-starts-the-wait-and-its-probe-asks-the-page-again`, `sync-test-a-pause-names-the-interval-the-timer-repeats-at`, `sync-test-a-wait-that-keeps-coming-back-is-said-once` and 2 more |
| `paused-page-forgets-its-fresh-cursor` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-keeps-the-feed-s-loop-guard` |
| `catch-up-said-during-the-wait` | `techo-sync.el` | killed | shell-ert: `sync-test-a-catch-up-read-s-5xx-holds-the-page-till-the-probe` |
| `again-words-ignore-the-timer` | `techo-sync.el` | killed | shell-ert: `sync-test-a-pause-names-the-interval-the-timer-repeats-at`, `sync-test-a-pause-says-when-techo-polls-again`, `sync-test-an-error-in-a-tick-is-told-once` |
| `refresh-limit-ignored` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-write-past-the-limit-leaves-the-view`, `note-test-a-refresh-past-its-time-limit-replaces-the-text` |
| `refresh-limit-not-half-a-second` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text` |
| `refresh-view-reset-when-kept` | `techo-note.el` | killed | shell-ert: `note-test-a-change-kept-puts-no-position-back` |
| `refresh-point-not-kept` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-write-past-the-limit-leaves-the-view`, `note-test-a-refresh-past-its-time-limit-replaces-the-text` |
| `refresh-mark-not-kept` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text` |
| `refresh-window-point-not-kept` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text` |
| `refresh-window-start-not-kept` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text` |
| `poll-interval-not-floored` | `techo-sync.el` | killed | shell-ert: `sync-test-the-poll-is-never-faster-than-half-a-second` |
| `again-words-read-the-option` | `techo-sync.el` | killed | shell-ert: `sync-test-a-pause-names-the-interval-the-timer-repeats-at` |
| `again-words-promise-a-poll-signed-out` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-to-the-feed-s-start-says-to-log-in`, `sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed` |
| `tick-ignores-a-new-interval` | `techo-sync.el` | killed | shell-ert: `sync-test-an-interval-set-without-customize-is-taken-at-the-next-tick` |
| `tick-polls-a-changed-interval` | `techo-sync.el` | killed | shell-ert: `sync-test-an-interval-set-without-customize-is-taken-at-the-next-tick` |
| `tick-lets-an-error-out` | `techo-sync.el` | killed | shell-ert: `sync-test-an-error-in-a-tick-is-told-once` |
| `tick-error-said-every-time` | `techo-sync.el` | killed | shell-ert: `sync-test-an-error-in-a-tick-is-told-once` |
| `tick-resets-the-wait-s-count` | `techo-sync.el` | killed | shell-ert: `sync-test-a-tick-during-the-wait-sends-nothing`, `sync-test-one-page-failure-says-one-line` |
| `hand-poll-keeps-the-loop-guard` | `techo-sync.el` | killed | shell-ert: `sync-test-the-loop-guard-stays-till-a-page-is-applied` |
| `behind-omits-the-feed-stop` | `techo-sync.el` | killed | shell-ert: `sync-test-behind-tells-the-feed-s-stop-and-the-wait` |
| `behind-omits-the-wait` | `techo-sync.el` | killed | shell-ert: `sync-test-behind-tells-the-feed-s-stop-and-the-wait` |
| `wait-said-every-cycle` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-that-keeps-coming-back-is-said-once` |
| `wait-cause-kept-after-its-end` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-that-keeps-coming-back-is-said-once` |
| `undecided-write-said-every-tick` | `techo-sync.el` | killed | shell-ert: `sync-test-a-write-not-decided-is-told-once-across-ticks` |
| `sync-failed-again-said-every-tick` | `techo-sync.el` | killed | shell-ert: `sync-test-a-sync-that-fails-again-is-told-once-across-ticks` |
| `unmarked-settle-said-every-tick` | `techo-sync.el` | killed | shell-ert: `sync-test-a-settle-read-showing-no-mark-is-told-once-across-ticks` |
| `said-sweep-skipped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-settle-read-showing-no-mark-is-told-once-across-ticks`, `sync-test-a-sync-that-fails-again-is-told-once-across-ticks`, `sync-test-a-write-not-decided-is-told-once-across-ticks` |
| `busy-misses-a-pending-key` | `techo-sync.el` | killed | shell-ert: `sync-test-a-prefix-key-or-a-search-holds-a-note-open-in-a-buffer` |
| `busy-misses-a-search` | `techo-sync.el` | killed | shell-ert: `sync-test-a-prefix-key-or-a-search-holds-a-note-open-in-a-buffer` |
| `refresh-trimming-skipped` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text`, `note-test-a-small-change-of-a-large-note-keeps-the-view`, `note-test-read-only-text-the-change-misses-holds-nothing` |
| `refresh-suffix-overlaps-the-prefix` | `techo-note.el` | killed | shell-ert: `note-test-the-middle-of-two-texts` |
| `refresh-middle-starts-one-late` | `techo-note.el` | killed | shell-ert: `note-test-a-change-kept-puts-no-position-back`, `note-test-a-failed-write-past-the-limit-leaves-the-view`, `note-test-a-refresh-past-its-time-limit-replaces-the-text` and 25 more |
| `refresh-middle-ends-one-early` | `techo-note.el` | killed | shell-ert: `note-test-a-change-kept-puts-no-position-back`, `note-test-a-failed-write-past-the-limit-leaves-the-view`, `note-test-a-refresh-past-its-time-limit-replaces-the-text` and 24 more |
| `refresh-suffix-not-trimmed` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text`, `note-test-a-small-change-of-a-large-note-keeps-the-view`, `note-test-the-middle-of-two-texts` |
| `refresh-view-after-the-middle-not-moved` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text` |
| `refresh-view-lost-at-a-cancel` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-write-past-the-limit-leaves-the-view` |
| `trash-kept-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-cut-move-at-two-different-files-deletes-neither` and 47 more |
| `archive-taken-as-trash` | `techo-sync.el` | killed | shell-ert: `sync-test-a-poll-during-a-catch-up-read-reads-the-note-once`, `sync-test-an-archive-or-a-move-holds-only-its-note`, `sync-test-an-archived-note-is-read-once-per-revision` and 4 more |
| `write-target-refuses-trash` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-from-before-the-trash-moves-it-back` |
| `trashed-hold-not-kept-by-the-judge` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trashed-note-with-a-local-edit-stays-behind-saying-so` |
| `agenda-asks-a-remote-name` | `techo-sync.el` | killed | shell-ert: `sync-test-the-trashed-words-say-org-agenda-files-names-it` |
| `trash-with-an-edit-not-said` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trashed-note-with-a-local-edit-stays-behind-saying-so`, `sync-test-what-the-feed-does-with-an-item` |
| `move-owed-ignores-a-local-edit` | `techo-sync.el` | killed | shell-ert: `sync-test-a-purged-note-with-an-unsent-edit-stays`, `sync-test-move-owed-none-while-the-note-holds-itself`, `sync-test-the-purge-of-a-note-in-review-says-its-ways-out-no-longer-work` |
| `move-owed-ignores-settle` | `techo-sync.el` | killed | shell-ert: `sync-test-move-owed-none-while-to-settle` |
| `move-owed-never-untrash` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-cut-move-at-two-different-files-deletes-neither` and 20 more |
| `move-owed-ignores-an-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-two-different-files-deletes-neither`, `sync-test-move-owed-none-while-an-intent-stands` |
| `trash-name-ignores-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-taken-trash-name-takes-the-id`, `sync-test-a-trash-name-another-note-holds-is-not-taken-again`, `sync-test-trash-name-none-when-both-are-taken` and 1 more |
| `read-404-marked-purged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-purge-confirmed-after-a-read-404-moves-the-file`, `sync-test-a-read-404-moves-nothing`, `sync-test-restore-answers-that-write-nothing` and 3 more |
| `purged-not-marked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-file-changed-on-disk-stays-at-a-purge`, `sync-test-a-gone-note-is-not-undone-nor-taken` and 15 more |
| `gone-said-at-a-purge` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-purged-note-moves-to-its-local-trash` |
| `purged-kept-after-come-back` | `techo-sync.el` | killed | shell-ert: `sync-test-a-purged-note-shown-alive-comes-back-and-moves-back` |
| `purged-kept-after-settle` | `techo-sync.el` | killed | shell-ert: `sync-test-a-purged-note-read-again-after-a-restore-comes-back` |
| `purge-moves-nothing-at-once` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-file-changed-on-disk-stays-at-a-purge`, `sync-test-a-gone-note-is-not-undone-nor-taken` and 12 more |
| `purged-in-the-trash-not-said` | `techo-sync.el` | killed | shell-ert: `sync-test-a-purge-of-a-note-in-the-trash-moves-nothing`, `sync-test-a-trash-file-gone-from-disk-is-said-so` |
| `purged-held-not-said` | `techo-sync.el` | killed | shell-ert: `sync-test-a-purged-note-with-an-unsent-edit-stays`, `sync-test-the-purge-of-a-note-in-review-says-its-ways-out-no-longer-work` |
| `owed-moves-not-run-at-poll` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-cut-move-whose-names-or-directory-are-gone-keeps-its-intent`, `sync-test-a-deleted-node-marks-its-note-gone` and 10 more |
| `move-after-the-write-not-at-once` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-from-before-the-trash-moves-it-back` |
| `move-ignores-a-gone-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-move-problem-a-directory-gone` |
| `move-ignores-a-gone-file` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-file-gone-from-disk-is-said-so`, `sync-test-move-problem-the-file-gone` |
| `move-ignores-both-names-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-taken-trash-name-takes-the-id`, `sync-test-move-problem-both-trash-names-taken` |
| `move-ignores-buffers` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-move-waits-for-an-open-buffer`, `sync-test-a-save-of-a-note-trashed-while-open-says-it-is-in-the-trash` and 2 more |
| `move-ignores-the-target-buffer` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-waits-for-a-buffer-on-the-target` |
| `move-ignores-auto-save` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-waits-for-a-newer-auto-save`, `sync-test-move-problem-a-newer-auto-save` |
| `move-ignores-a-hard-link` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-waits-for-a-second-name-or-a-read-only-directory`, `sync-test-move-problem-a-second-name` |
| `move-ignores-a-read-only-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-waits-for-a-second-name-or-a-read-only-directory`, `sync-test-move-problem-a-read-only-directory` |
| `move-ignores-changed-bytes` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-changed-on-disk-stays-at-a-purge`, `sync-test-an-edited-trash-file-holds-its-untrash-saying-the-way-out`, `sync-test-move-problem-bytes-not-those-agreed` |
| `move-back-ignores-a-taken-name` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-back-onto-a-note-s-file-says-whose-it-is`, `sync-test-move-problem-a-taken-name-is-never-overwritten`, `sync-test-untrash-never-overwrites-a-file-on-its-name` |
| `edited-trash-words-not-said` | `techo-sync.el` | killed | shell-ert: `sync-test-an-edited-trash-file-holds-a-write-into-it-saying-the-way-out` |
| `move-inside-a-transaction` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-inside-a-transaction-is-refused` |
| `move-lock-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-the-move-is-lost-with-the-lock` |
| `move-before-its-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-cut-move-at-two-different-files-deletes-neither` and 11 more |
| `move-sync-failure-acknowledged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-intent-is-recovered-at-open-and-at-the-poll`, `sync-test-a-save-during-an-unacknowledged-move-back-is-told` |
| `failed-move-left-undecided` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-put-at-the-old-name-during-the-move-is-kept`, `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll`, `sync-test-missing-lists-a-move-the-file-system-refused-as-held` |
| `trash-file-enrolled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-purged-note-moves-to-its-local-trash`, `sync-test-a-trashed-note-moves-to-its-local-trash`, `sync-test-an-untrashed-note-moves-back` and 1 more |
| `untrash-not-enrolled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-cut-move-on-one-file-is-finished` and 7 more |
| `untrash-hook-not-added` | `techo-sync.el` | killed | shell-ert: `sync-test-an-untrashed-note-moves-back` |
| `move-ack-keeps-no-origin` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-cut-move-at-two-different-files-deletes-neither` and 37 more |
| `move-intent-recovered-as-a-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-two-different-files-deletes-neither`, `sync-test-a-cut-move-on-one-file-is-finished` and 5 more |
| `move-recovery-keeps-the-second-name` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-on-one-file-is-finished`, `sync-test-a-kill-inside-the-move-is-acknowledged-at-open` |
| `move-recovery-sync-skipped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-kill-inside-the-move-is-acknowledged-at-open`, `sync-test-a-move-intent-is-recovered-at-open-and-at-the-poll` |
| `move-recovery-lock-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-recovery-decides-nothing-once-the-lock-is-lost` |
| `move-intent-words-as-a-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-whose-names-or-directory-are-gone-keeps-its-intent`, `sync-test-a-file-put-at-the-old-name-during-the-move-is-kept`, `sync-test-a-move-intent-is-recovered-at-open-and-at-the-poll` |
| `name-is-the-trash-file` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-a-kill-inside-the-move-is-acknowledged-at-open` and 15 more |
| `behind-not-found-by-the-old-name` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-whose-names-or-directory-are-gone-keeps-its-intent`, `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-move-intent-is-recovered-at-open-and-at-the-poll` and 4 more |
| `agenda-never-said` | `techo-sync.el` | killed | shell-ert: `sync-test-the-trashed-words-say-org-agenda-files-names-it` |
| `agenda-said-though-skipped` | `techo-sync.el` | killed | shell-ert: `sync-test-the-trashed-words-say-org-agenda-files-names-it` |
| `leftovers-only-beside-enrolled` | `techo-sync.el` | killed | shell-ert: `sync-test-leftovers-are-removed-beside-a-local-trash` |
| `trash-taken-from-the-op` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-and-untrash-in-one-page-move-nothing` |
| `note-move-reentry-unguarded` | `techo-note.el` | killed | shell-ert: `note-test-move-inside-a-write-is-refused` |
| `move-clobbers` | `techo-note.el` | killed | shell-ert: `note-test-move-never-clobbers` |
| `move-no-directory-sync` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-sync-after-the-move-signals-moved`, `note-test-move-inside-a-write-is-refused`, `note-test-move-renames-and-syncs-the-directory` and 2 more |
| `move-leaves-the-old-name` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-sync-after-the-move-signals-moved`, `note-test-move-inside-a-write-is-refused`, `note-test-move-renames-and-syncs-the-directory` and 42 more |
| `move-owed-purged-not-away` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-file-changed-on-disk-stays-at-a-purge`, `sync-test-a-gone-note-is-not-undone-nor-taken` and 11 more |
| `trash-name-not-as-org-archive` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-cut-move-at-two-different-files-deletes-neither` and 48 more |
| `move-held-by-one-name` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-cut-move-at-two-different-files-deletes-neither` and 56 more |
| `move-problem-ignores-buffers` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-move-waits-for-a-buffer-on-the-target`, `sync-test-a-move-waits-for-an-open-buffer` and 4 more |
| `move-recovery-one-file-not-finished` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-on-one-file-is-finished`, `sync-test-a-kill-inside-the-move-is-acknowledged-at-open`, `sync-test-move-recovery-finishes-one-file` |
| `move-recovery-new-name-retired` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-kill-inside-the-move-is-acknowledged-at-open`, `sync-test-a-move-intent-is-recovered-at-open-and-at-the-poll` and 2 more |
| `move-recovery-old-name-acknowledged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-kill-after-the-move-intent-is-taken-up`, `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll` and 2 more |
| `move-recovery-two-files-retired` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-two-different-files-deletes-neither`, `sync-test-a-file-put-at-the-old-name-during-the-move-is-kept`, `sync-test-move-recovery-keeps-an-intent-with-two-files` |
| `move-recovery-nothing-there-retired` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-whose-names-or-directory-are-gone-keeps-its-intent`, `sync-test-move-recovery-keeps-an-intent-with-nothing-there` |
| `move-recovery-same-file-by-presence` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-two-different-files-deletes-neither`, `sync-test-a-file-put-at-the-old-name-during-the-move-is-kept` |
| `move-recovery-two-files-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-two-different-files-deletes-neither`, `sync-test-a-file-put-at-the-old-name-during-the-move-is-kept` |
| `move-recovery-absence-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-whose-names-or-directory-are-gone-keeps-its-intent` |
| `absence-words-ignore-the-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-whose-names-or-directory-are-gone-keeps-its-intent` |
| `moved-back-edit-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-save-during-an-unacknowledged-move-back-is-told` |
| `note-move-unlinks-another-file` | `techo-note.el` | killed | shell-ert: `note-test-move-never-unlinks-a-file-put-at-the-old-name`, `sync-test-a-file-put-at-the-old-name-during-the-move-is-kept` |
| `state-only-item-written` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-put-at-the-old-name-during-the-move-is-kept`, `sync-test-a-kill-after-the-page-is-read-reads-it-again`, `sync-test-a-move-back-onto-a-note-s-file-says-whose-it-is` and 22 more |
| `state-only-ignores-the-tags` | `techo-sync.el` | killed | shell-ert: `sync-test-a-tags-item-is-written-not-taken-as-state-alone` |
| `state-only-taken-over-an-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-item-waits-for-a-write-not-acknowledged` |
| `state-taken-without-the-lock` | `techo-sync.el` | killed | shell-ert: `sync-test-the-state-is-taken-only-under-the-lock` |
| `state-taken-keeps-the-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-after-an-archive-settles-the-note-behind`, `sync-test-a-trash-read-at-a-catch-up-writes-nothing` |
| `state-only-read-written` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-read-at-a-catch-up-writes-nothing` |
| `state-only-read-ignores-the-body` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-blocked-write-holds-only-its-note` and 75 more |
| `state-only-read-over-an-edit` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-read-after-the-note-changed-is-not-taken-so` |
| `state-only-read-over-an-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-read-after-the-note-changed-is-not-taken-so` |
| `trashed-refusal-said-as-any` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-of-a-note-trashed-while-open-says-it-is-in-the-trash` |
| `trashed-held-unsaid-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-of-a-note-trashed-while-open-says-it-is-in-the-trash` |
| `forget-misses-a-note-in-its-trash` | `techo-sync.el` | killed | shell-ert: `sync-test-forget-finds-a-note-in-its-trash-by-either-name` |
| `forget-says-a-stranger-was-synced` | `techo-sync.el` | killed | shell-ert: `sync-test-forget-finds-a-note-in-its-trash-by-either-name` |
| `resume-misses-a-note-in-its-trash` | `techo-sync.el` | killed | shell-ert: `sync-test-commands-find-a-note-in-its-trash-by-its-own-name` |
| `resolve-misses-a-note-in-its-trash` | `techo-sync.el` | killed | shell-ert: `sync-test-commands-find-a-note-in-its-trash-by-its-own-name` |
| `undo-misses-a-note-in-its-trash` | `techo-sync.el` | killed | shell-ert: `sync-test-commands-find-a-note-in-its-trash-by-its-own-name` |
| `purge-after-a-404-not-confirmed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-purge-confirmed-after-a-read-404-moves-the-file` |
| `trash-name-ignores-other-records` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-name-another-note-holds-is-not-taken-again` |
| `claimer-counts-its-own-record` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-cut-move-at-two-different-files-deletes-neither` and 16 more |
| `taken-kind-same-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-back-onto-a-note-s-file-says-whose-it-is` |
| `taken-kind-note-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-back-onto-a-note-s-file-says-whose-it-is` |
| `taken-kind-claimed-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-back-onto-a-note-s-file-says-whose-it-is` |
| `refused-move-tried-every-tick` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll` |
| `refused-move-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll`, `sync-test-missing-lists-a-move-the-file-system-refused-as-held` |
| `person-poll-not-retrying` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll` |
| `sign-in-not-retrying` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll` |
| `unmoved-unsaid-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll`, `sync-test-missing-lists-a-move-the-file-system-refused-as-held` |
| `kept-words-of-a-review-are-its-ways-out` | `techo-sync.el` | killed | shell-ert: `sync-test-the-purge-of-a-note-in-review-says-its-ways-out-no-longer-work` |
| `trash-file-gone-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-file-gone-from-disk-is-said-so` |
| `move-error-said-as-a-write` | `techo-sync.el` | killed | shell-ert: `sync-test-an-error-deciding-a-move-says-the-move` |
| `missing-not-listed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-file-of-a-note-in-merging-says-what-holds-it`, `sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it`, `sync-test-a-restore-recovered-at-the-open-refreshes-an-open-list` and 5 more |
| `missing-unavailable-as-deleted` | `techo-sync.el` | killed | shell-ert: `sync-test-an-empty-directory-holds-its-restore-but-the-prefix`, `sync-test-missing-entries-precedence`, `sync-test-missing-entries-unavailable` and 3 more |
| `missing-gone-not-listed` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-gone`, `sync-test-missing-entries-precedence`, `sync-test-restore-answers-that-write-nothing` and 2 more |
| `missing-held-not-listed` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-held`, `sync-test-missing-entries-precedence`, `sync-test-missing-lists-a-move-the-file-system-refused-as-held` and 1 more |
| `missing-purged-not-listed` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-precedence`, `sync-test-missing-entries-purged`, `sync-test-missing-says-what-behind-says-of-a-local-trash` |
| `missing-trashed-not-listed` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-precedence`, `sync-test-missing-entries-trashed`, `sync-test-missing-keys-visit-restore-and-list-again` and 1 more |
| `missing-held-above-unavailable` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-precedence` |
| `missing-purged-above-held` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-precedence`, `sync-test-missing-entries-purged` |
| `missing-trashed-above-purged` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-precedence`, `sync-test-missing-entries-purged`, `sync-test-missing-entries-trashed` and 1 more |
| `missing-gone-above-trashed` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-gone`, `sync-test-missing-entries-precedence` |
| `missing-deleted-above-gone` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-file-of-a-note-in-merging-says-what-holds-it`, `sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it`, `sync-test-missing-entries-deleted` and 6 more |
| `missing-lost-file-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-purged`, `sync-test-missing-entries-trashed` |
| `missing-purged-own-words` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-purged`, `sync-test-missing-says-what-behind-says-of-a-local-trash` |
| `missing-trashed-own-words` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-trashed`, `sync-test-missing-keys-visit-restore-and-list-again`, `sync-test-missing-says-what-behind-says-of-a-local-trash` |
| `missing-looks-in-a-remote-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-judges-the-directory-cheaply`, `sync-test-missing-never-looks-in-a-remote-directory`, `sync-test-ret-on-a-remote-row-asks-tramp-nothing` |
| `missing-unreadable-as-there` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-judges-the-directory-cheaply`, `sync-test-restore-refuses-an-unavailable-directory` |
| `missing-held-ignores-a-refused-move` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-lists-a-move-the-file-system-refused-as-held` |
| `missing-empty-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-keys-visit-restore-and-list-again`, `sync-test-missing-lists-a-deleted-file-and-sends-nothing` |
| `missing-not-listed-again` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-keys-visit-restore-and-list-again` |
| `missing-visit-of-a-deleted-file-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-keys-visit-restore-and-list-again` |
| `missing-restores-any-row` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-keys-visit-restore-and-list-again` |
| `deleted-words-name-no-command` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-file-holds-only-its-note`, `sync-test-restore-takes-a-newer-revision-waiting` |
| `enrol-takes-a-trash-file` | `techo-sync.el` | killed | shell-ert: `sync-test-enrol-refuses-a-local-trash-file` |
| `restore-ignores-a-file-there` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-never-replaces-a-file-made-meanwhile`, `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-a-file-that-is-there` |
| `restore-ignores-an-unavailable-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-an-empty-directory-holds-its-restore-but-the-prefix`, `sync-test-missing-never-looks-in-a-remote-directory`, `sync-test-restore-problem-each-cause` and 1 more |
| `restore-ignores-a-buffer` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-a-buffer-on-the-path` |
| `restore-ignores-a-read-only-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-a-read-only-directory` |
| `restore-of-a-purged-node` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-a-gone-or-purged-note` |
| `restore-of-a-gone-node` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-a-gone-or-purged-note` |
| `restore-of-a-note-in-its-trash` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-a-trashed-note` |
| `restore-of-a-trashed-base` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-a-trashed-note` |
| `restore-sent-signed-out` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-signed-out-or-a-file-not-synced` |
| `restore-over-a-stop` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds`, `sync-test-restore-refuses-an-unsent-save-a-request-out-or-a-stop` |
| `restore-over-two-files` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds` |
| `restore-over-a-review` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it`, `sync-test-restore-problem-what-the-record-holds` |
| `restore-over-an-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds` |
| `restore-of-a-create` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-deleted`, `sync-test-restore-problem-what-the-record-holds` |
| `restore-over-a-request-out` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds`, `sync-test-restore-refuses-an-unsent-save-a-request-out-or-a-stop` |
| `restore-with-an-unsent-save` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds` |
| `restore-over-a-given-up-request` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds` |
| `restore-over-a-request-not-settled` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds` |
| `restore-of-a-dangling-link-not-found` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-never-looks-in-a-remote-directory`, `sync-test-restore-refuses-a-file-that-is-there` |
| `restore-asked-twice` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-asked-twice-reads-once` |
| `restore-queued-words-hide-the-wait` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-during-the-wait` |
| `restore-not-sent-by-the-pump` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-opened-while-the-restore-is-read-holds-it`, `sync-test-a-restore-of-a-node-not-in-org-says-so`, `sync-test-a-restore-of-a-note-forgotten-meanwhile-sends-nothing` and 28 more |
| `restore-not-counted-busy` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-waiting-out-the-wait-is-busy` |
| `restore-of-a-forgotten-note-read` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-of-a-note-forgotten-meanwhile-sends-nothing` |
| `restore-takes-an-old-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-read-from-a-database-left-behind-writes-nothing` |
| `restore-takes-another-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-read-under-a-new-mark-brings-the-sync`, `sync-test-restore-answers-that-write-nothing` |
| `restore-401-as-no-answer` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-answers-that-write-nothing` |
| `restore-no-answer-as-a-refusal` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-answers-that-write-nothing` |
| `restore-404-not-gone` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-answers-that-write-nothing`, `sync-test-restore-is-recovered-after-a-kill-before-its-acknowledgement`, `sync-test-restore-is-recovered-after-a-kill-inside-its-write` |
| `restore-not-judged-again-at-the-answer` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-opened-while-the-restore-is-read-holds-it`, `sync-test-restore-never-replaces-a-file-made-meanwhile` |
| `restore-writes-a-trashed-node` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-node-problem-each-cause`, `sync-test-restore-refuses-a-trashed-note` |
| `restore-writes-an-archived-node` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-node-problem-each-cause`, `sync-test-restore-refuses-an-archived-node` |
| `restore-writes-a-tags-line-for-none` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-read-under-a-new-mark-brings-the-sync`, `sync-test-an-empty-directory-holds-its-restore-but-the-prefix`, `sync-test-restore-during-the-wait` and 8 more |
| `restore-lock-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-the-restore-is-lost-with-the-lock` |
| `restore-before-its-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-recovered-at-the-open-refreshes-an-open-list`, `sync-test-restore-held-by-an-edited-buffer-at-the-open`, `sync-test-restore-is-recovered-after-a-kill-after-its-intent` and 5 more |
| `restore-intent-as-a-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-recovered-at-the-open-refreshes-an-open-list`, `sync-test-restore-is-recovered-after-a-kill-after-its-intent`, `sync-test-restore-is-recovered-after-a-kill-and-a-change-keeps-the-file` and 4 more |
| `restore-overwrites-a-file` | `techo-note.el` | killed | shell-ert: `note-test-create-never-replaces`, `sync-test-restore-never-replaces-a-file-made-meanwhile` |
| `restore-sync-failure-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-whose-sync-failed-is-acknowledged-at-the-poll` |
| `restore-failure-left-undecided` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-never-replaces-a-file-made-meanwhile`, `sync-test-restore-that-fails-before-the-file-says-why` |
| `restore-failure-over-a-file-not-decided` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-never-replaces-a-file-made-meanwhile` |
| `restore-not-settled` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-of-a-note-to-settle-settles-it` |
| `restore-done-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-writes-the-servers-version-and-rests` |
| `restore-recovery-retires-silently` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-is-recovered-after-a-kill-after-its-intent` |
| `restore-recovery-drops-as-a-write` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-is-recovered-after-a-kill-and-a-change-keeps-the-file`, `sync-test-restore-never-replaces-a-file-made-meanwhile` |
| `restore-recovery-done-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-recovered-at-the-open-refreshes-an-open-list`, `sync-test-restore-is-recovered-after-a-kill-before-its-acknowledgement`, `sync-test-restore-is-recovered-after-a-kill-inside-its-write` and 1 more |
| `create-leaves-the-temporary-name` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-sync-after-the-create-signals-made`, `note-test-create-makes-the-file-and-syncs-the-directory`, `sync-test-restore-is-recovered-after-a-kill-inside-its-write` |
| `create-no-directory-sync` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-sync-after-the-create-signals-made`, `note-test-create-makes-the-file-and-syncs-the-directory`, `sync-test-restore-whose-sync-failed-is-acknowledged-at-the-poll` |
| `create-reentry-unguarded` | `techo-note.el` | killed | shell-ert: `note-test-create-inside-a-write-is-refused` |
| `create-mode-private` | `techo-note.el` | killed | shell-ert: `note-test-create-makes-the-file-and-syncs-the-directory` |
| `create-failed-sync-as-a-failed-write` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-sync-after-the-create-signals-made`, `sync-test-restore-whose-sync-failed-is-acknowledged-at-the-poll` |
| `missing-empty-as-there` | `techo-sync.el` | killed | shell-ert: `sync-test-an-empty-directory-holds-its-restore-but-the-prefix`, `sync-test-missing-judges-the-directory-cheaply` |
| `restore-anyway-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-an-empty-directory-holds-its-restore-but-the-prefix`, `sync-test-restore-problem-each-cause` |
| `restore-anyway-over-any-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause` |
| `restore-anyway-forgotten-at-the-answer` | `techo-sync.el` | killed | shell-ert: `sync-test-an-empty-directory-holds-its-restore-but-the-prefix` |
| `restore-anyway-not-looked-in` | `techo-sync.el` | killed | shell-ert: `sync-test-an-empty-directory-holds-its-restore-but-the-prefix` |
| `restore-command-drops-the-prefix` | `techo-sync.el` | killed | shell-ert: `sync-test-an-empty-directory-holds-its-restore-but-the-prefix` |
| `missing-restore-drops-the-prefix` | `techo-sync.el` | killed | shell-ert: `sync-test-an-empty-directory-holds-its-restore-but-the-prefix` |
| `gone-file-words-ignore-the-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-an-empty-directory-holds-its-restore-but-the-prefix` |
| `deleted-words-ignore-the-hold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-file-of-a-note-in-merging-says-what-holds-it`, `sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it` |
| `behind-misses-a-deleted-file` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-file-of-a-note-in-merging-says-what-holds-it`, `sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it` |
| `deleted-here-of-a-note-away` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-file-gone-from-disk-is-said-so` |
| `missing-deleted-ignores-the-hold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-file-of-a-note-in-merging-says-what-holds-it`, `sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it`, `sync-test-missing-entries-deleted` |
| `restore-over-a-merge-as-an-unsent-edit` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-file-of-a-note-in-merging-says-what-holds-it`, `sync-test-missing-entries-deleted`, `sync-test-restore-problem-what-the-record-holds` |
| `restore-over-a-refused-save-as-an-unsent-edit` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds`, `sync-test-restore-refuses-an-unsent-save-a-request-out-or-a-stop` |
| `resolve-deleted-as-unreadable` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it` |
| `undo-deleted-as-unreadable` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-of-a-deleted-file-says-so` |
| `restore-answer-skips-the-sync` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-read-under-a-new-mark-brings-the-sync` |
| `missing-visit-asks-a-remote-name` | `techo-sync.el` | killed | shell-ert: `sync-test-ret-on-a-remote-row-asks-tramp-nothing` |
| `restore-ignores-a-buffer-at-the-answer` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-opened-while-the-restore-is-read-holds-it` |
| `restore-ignores-a-buffer-not-the-note` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-opened-after-the-deletion-is-to-be-killed`, `sync-test-a-buffer-opened-while-the-restore-is-read-holds-it`, `sync-test-restore-problem-each-cause` |
| `restore-says-save-to-any-buffer` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-opened-after-the-deletion-is-to-be-killed`, `sync-test-a-buffer-opened-while-the-restore-is-read-holds-it` |
| `restore-dropped-when-sent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-whose-pump-event-rolled-back-is-sent-again`, `sync-test-restore-asked-twice-reads-once` |
| `enrol-refuses-a-name-a-trash-would-take` | `techo-sync.el` | killed | shell-ert: `sync-test-enrol-refuses-a-local-trash-file` |
| `restore-link-refusal-as-any-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-that-fails-before-the-file-says-why` |
| `create-link-refusal-as-a-file-error` | `techo-note.el` | killed | shell-ert: `sync-test-restore-that-fails-before-the-file-says-why` |
| `restore-writes-a-node-not-in-org` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-of-a-node-not-in-org-says-so`, `sync-test-restore-node-problem-each-cause` |
| `restore-of-a-base-not-in-org` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause` |
| `restore-says-the-refusal-rule` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-of-a-title-org-cannot-hold-says-so` |
| `unwritable-title-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-of-a-title-org-cannot-hold-says-so`, `sync-test-restore-text-refusals-are-said-plainly` |
| `unwritable-body-title-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-text-refusals-are-said-plainly` |
| `restores-dropped-unsaid-at-close` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-lost-with-the-session-or-a-logout-is-said` |
| `restores-dropped-unsaid-at-logout` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-lost-with-the-session-or-a-logout-is-said` |
| `restore-stalled-sync-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-behind-a-stalled-sync-says-how-to-go-on` |
| `missing-lost-words-ignore-the-record` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-gone`, `sync-test-missing-entries-purged`, `sync-test-missing-entries-trashed` |
| `restore-done-keeps-the-list` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-refreshes-an-open-missing-list`, `sync-test-missing-keys-visit-restore-and-list-again` |
| `recovery-done-keeps-the-list` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-recovered-at-the-open-refreshes-an-open-list` |
| `missing-header-says-only-why` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-lists-a-deleted-file-and-sends-nothing` |
