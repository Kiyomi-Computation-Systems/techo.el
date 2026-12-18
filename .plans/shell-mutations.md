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

A quick run wrote this record, each mutant in its own scratch copy.
1097 met only the tests the previous record names for them, and one of
those failed: their rows say "(its recorded tests, run alone)" and name
only those that failed. The other 5 met the whole suite and stopped
at the first check that failed; there, a check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.
A quick record does not show that every test is failed by some mutant;
a whole run does.

Baseline: `shell-ert` 692 tests.

## Survivors

| Mutant | File | Left to |
|---|---|---|
| `dead-stored-key-sent-again` | `techo-sync.el` | equivalent since M1b3b: a login reads a stored key only by the user the store names, and a key marked dead is never the one named, so the check on :dead can no longer be reached with a dead key; it stays as a backstop. |
| `store-ids-unsorted` | `techo-store.el` | equivalent here: the order only picks which of two Notes due at once goes first, and no rule of this slice orders Notes; M1's operation queue (operations.md) does, with specs of its own. Since M1a SQLite reads the IDs through the primary key's index, in order, with or without ORDER BY. |

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `note-at-dropped` | `techo-note.el` | killed | shell-ert: `note-test-agrees-with-the-prototype`, `note-test-injects-a-remote-value`, `note-test-injects-props-and-a-first-title` (its recorded tests, run alone) |
| `note-title-not-trimmed` | `techo-note.el` | killed | shell-ert: `note-test-agrees-with-the-prototype`, `note-test-enrols-a-plain-file`, `note-test-holds-every-script` (its recorded tests, run alone) |
| `note-techo-id-in-slice` | `techo-note.el` | killed | shell-ert: `note-test-names-each-slice-limit` (its recorded tests, run alone) |
| `note-title-twice-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-agrees-with-the-prototype`, `note-test-contract-refusals` (its recorded tests, run alone) |
| `note-tags-never-written` | `techo-note.el` | killed | shell-ert: `note-test-holds-every-script`, `note-test-injects-a-remote-value`, `note-test-injects-props-and-a-first-title` (its recorded tests, run alone) |
| `note-new-title-last` | `techo-note.el` | killed | shell-ert: `note-test-injects-props-and-a-first-title` (its recorded tests, run alone) |
| `note-body-clock-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-inject-refuses-what-org-would-misread` (its recorded tests, run alone) |
| `note-enrol-no-content-type` | `techo-note.el` | killed | shell-ert: `note-test-enrols-a-plain-file` (its recorded tests, run alone) |
| `note-crlf-accepted` | `techo-note.el` | killed | shell-ert: `note-test-decodes-strict-utf-8`, `sync-test-a-resolve-refused-changes-nothing` (its recorded tests, run alone) |
| `note-coding-cookie-ignored` | `techo-note.el` | killed | shell-ert: `note-test-reads-a-file-and-refuses-a-cookie` (its recorded tests, run alone) |
| `note-decoded-as-latin-1` | `techo-note.el` | killed | shell-ert: `note-test-decodes-strict-utf-8`, `note-test-holds-every-script`, `note-test-reads-a-file-and-refuses-a-cookie` (its recorded tests, run alone) |
| `note-mode-not-kept` | `techo-note.el` | killed | shell-ert: `note-test-writes-exact-bytes-with-no-hook` (its recorded tests, run alone) |
| `note-changed-underneath-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-write-refuses-a-file-changed-since-the-read` (its recorded tests, run alone) |
| `note-no-directory-sync` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-sync-says-the-file-is-replaced`, `note-test-a-sync-program-that-exits-non-zero-has-failed`, `note-test-refresh-marks-the-buffer-saved` (its recorded tests, run alone) |
| `note-failed-sync-is-a-failed-write` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-sync-says-the-file-is-replaced`, `note-test-a-sync-program-that-exits-non-zero-has-failed`, `note-test-a-write-inside-a-write-is-refused` and 12 more |
| `note-buffers-by-name` | `techo-note.el` | killed | shell-ert: `note-test-finds-a-buffer-by-the-file-its-name-holds-now`, `note-test-finds-a-buffer-through-a-symlink`, `sync-test-a-resolve-refused-changes-nothing` (its recorded tests, run alone) |
| `note-buffers-by-the-recorded-number` | `techo-note.el` | killed | shell-ert: `note-test-finds-a-buffer-by-the-file-its-name-holds-now` (its recorded tests, run alone) |
| `note-sync-failure-ignored` | `techo-note.el` | killed | shell-ert: `note-test-a-sync-program-that-exits-non-zero-has-failed` (its recorded tests, run alone) |
| `note-inject-roundtrip-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-inject-refuses-what-org-would-misread` (its recorded tests, run alone) |
| `note-project-kind-accepted` | `techo-note.el` | killed | shell-ert: `note-test-agrees-with-the-prototype`, `note-test-names-each-slice-limit` (its recorded tests, run alone) |
| `note-head-counted-after-it-is-reversed` | `techo-note.el` | killed | shell-ert: `note-test-a-comment-head-of-two-lines-is-not-the-body` (its recorded tests, run alone) |
| `note-enrol-comments-reversed` | `techo-note.el` | killed | shell-ert: `note-test-enrols-a-plain-file` (its recorded tests, run alone) |
| `http-header-case-kept` | `techo-http.el` | killed | shell-ert: `http-test-reads-an-answer`, `http-test-reads-headers-as-url-el-leaves-them`, `http-test-reads-the-restore-mark` (its recorded tests, run alone) |
| `http-crlf-only-headers` | `techo-http.el` | killed | shell-ert: `http-test-reads-headers-as-url-el-leaves-them`, `http-test-url-carries-the-mark-both-ways`, `http-test-url-sends-text-that-is-not-ascii` (its recorded tests, run alone) |
| `http-invalid-json-is-nil` | `techo-http.el` | killed | shell-ert: `http-test-refuses-what-is-no-answer` (its recorded tests, run alone) |
| `http-no-content-type` | `techo-http.el` | killed | shell-ert: `http-test-builds-a-request`, `http-test-sends-the-mark-the-caller-gives` (its recorded tests, run alone) |
| `url-first-header-dropped` | `techo-http.el` | killed | shell-ert: `http-test-url-sends-text-that-is-not-ascii` (its recorded tests, run alone) |
| `http-no-expect-header` | `techo-http.el` | killed | shell-ert: `http-test-writes-curl-a-config` (its recorded tests, run alone) |
| `http-vertical-tab-raw` | `techo-http.el` | killed | shell-ert: `http-test-writes-curl-a-config` (its recorded tests, run alone) |
| `http-request-changed` | `techo-http.el` | killed | shell-ert: `http-test-sends-through-the-chosen-transport`, `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-410-showing-a-new-mark-starts-again-once` (its recorded tests, run alone) |
| `http-interim-not-skipped` | `techo-http.el` | killed | shell-ert: `http-test-reads-an-answer` (its recorded tests, run alone) |
| `http-header-check-dropped` | `techo-http.el` | killed | shell-ert: `http-test-no-failure-carries-the-key`, `http-test-sendable-is-unibyte-or-refused` (its recorded tests, run alone) |
| `http-url-debug-ignored` | `techo-http.el` | killed | shell-ert: `http-test-url-refuses-while-url-debug-is-on` (its recorded tests, run alone) |
| `url-no-timeout` | `techo-http.el` | killed | shell-ert: `http-test-url-closes-a-request-with-no-answer` (its recorded tests, run alone) |
| `http-curl-reads-curlrc` | `techo-http.el` | killed | shell-ert: `http-test-curl-reads-no-curlrc` (its recorded tests, run alone) |
| `http-curl-stderr-kept` | `techo-http.el` | killed | shell-ert: `http-test-no-failure-carries-the-key` (its recorded tests, run alone) |
| `http-redact-skips-body` | `techo-http.el` | killed | shell-ert: `http-test-no-failure-carries-the-key` (its recorded tests, run alone) |
| `http-redact-bare-key-kept` | `techo-http.el` | killed | shell-ert: `http-test-no-failure-carries-the-key` (its recorded tests, run alone) |
| `sync-412-is-a-refusal` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-events`, `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-412-reads-the-head` (its recorded tests, run alone) |
| `sync-refused-send-is-lost` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-transport-stops-without-the-key`, `sync-test-answers-become-events` (its recorded tests, run alone) |
| `sync-echo-always` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-states`, `sync-test-a-412-looks-up-the-id-given-up-before-it-merges` (its recorded tests, run alone) |
| `sync-live-ignores-the-token` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-states`, `sync-test-facts-of-a-create-answer` (its recorded tests, run alone) |
| `sync-resume-keeps-the-count` | `techo-sync.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-lookup-unanswered-is-asked-again-within-the-budget`, `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so` (its recorded tests, run alone) |
| `sync-stall-keeps-its-first-reason` | `techo-sync.el` | killed | shell-ert: `sync-test-the-sync-on-keys-no-named-trace-reaches`, `sync-trace-test-values` (its recorded tests, run alone) |
| `sync-the-mark-due-on-is-old` | `techo-sync.el` | killed | shell-ert: `sync-test-the-sync-on-keys-no-named-trace-reaches` (its recorded tests, run alone) |
| `resume-keeps-a-waiting-creates-count` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-a-resume-gives-a-waiting-create-a-new-budget`, `sync-test-the-head-reads-budget-spent-says-to-resume` (its recorded tests, run alone) |
| `sync-attempt-without-hash` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-the-restore-changed-with-no-edit-is-taken`, `sync-test-a-note-to-take-whose-write-is-held-is-read-again`, `sync-test-a-settle-take-goes-into-an-open-buffer` (its recorded tests, run alone) |
| `sync-base-from-any-answer` | `techo-sync.el` | killed | shell-ert: `create-trace-test-states`, `create-trace-test-values`, `sync-test-values-only-for-our-own-live-answer` (its recorded tests, run alone) |
| `holds-ignores-title` | `techo-sync.el` | killed | shell-ert: `create-trace-test-other-facts`, `create-trace-test-states`, `sync-test-a-refusal-waits-for-a-save-that-differs` (its recorded tests, run alone) |
| `sync-pending-against-the-base` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-410-starts-again-latest-the-reads-then-the-page` (its recorded tests, run alone) |
| `sync-v7-says-4` | `techo-sync.el` | killed | shell-ert: `sync-test-enrolling-a-read-only-buffer-changes-nothing`, `sync-test-enrolment-adds-a-drawer-and-a-save-sends` (its recorded tests, run alone) |
| `sync-cursor-bound-off-by-one` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-refusals`, `sync-test-checks-a-page` (its recorded tests, run alone) |
| `sync-held-strictly` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `sync-test-what-the-feed-does-with-an-item` (its recorded tests, run alone) |
| `pending-not-checked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-review-keeps-the-version-it-was-decided-on`, `sync-test-what-a-read-settles-after-starting-again`, `sync-test-what-the-feed-does-with-an-item` (its recorded tests, run alone) |
| `sync-in-flight-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-what-the-feed-does-with-an-item` (its recorded tests, run alone) |
| `sync-an-effect-unhandled` | `techo-sync.el` | killed | shell-ert: `sync-test-every-reachable-row-is-handled` (its recorded tests, run alone) |
| `sync-a-mark-fact-uncomputed` | `techo-sync.el` | killed | shell-ert: `sync-test-every-reachable-row-is-handled` (its recorded tests, run alone) |
| `sync-create-without-if-none-match` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-create-goes-again-with-the-new-mark`, `sync-test-a-save-creates`, `sync-test-two-new-notes-are-created` (its recorded tests, run alone) |
| `sync-echo-not-logged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-creates` (its recorded tests, run alone) |
| `sync-if-match-off-by-one` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore` (its recorded tests, run alone) |
| `sync-put-without-body` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore` (its recorded tests, run alone) |
| `sync-refusal-not-given-up` | `techo-sync.el` | killed | shell-ert: `create-trace-test-states`, `create-trace-test-values`, `sync-test-a-412-looks-up-the-id-given-up-before-it-merges` (its recorded tests, run alone) |
| `sync-stop-changes-the-state` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-a-5xx-in-the-hold-reads-the-node-again` (its recorded tests, run alone) |
| `sync-partial-save-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-is-taken-whole-or-not-at-all` (its recorded tests, run alone) |
| `sync-only-the-first-change` | `techo-sync.el` | killed | shell-ert: `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-later-save-replaces`, `sync-test-a-refusal-waits-for-a-save-that-differs` (its recorded tests, run alone) |
| `sync-415-is-a-fault` | `techo-sync.el` | killed | shell-ert: `sync-test-an-unknown-answer-stops`, `sync-test-answers-become-events` (its recorded tests, run alone) |
| `sync-no-answer-is-a-fault` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-resent-waits-longer-each-time`, `sync-test-a-create-with-no-answer-stalls-at-the-budget`, `sync-test-a-held-write-the-backup-kept-stops-truthfully` (its recorded tests, run alone) |
| `sync-no-backoff` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-resent-waits-longer-each-time` (its recorded tests, run alone) |
| `sync-budget-spent-late` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-holds-every-note-with-a-request-out`, `sync-test-a-resume-asked-meanwhile-is-kept`, `sync-test-a-resume-in-the-hold-reads-the-node-again` (its recorded tests, run alone) |
| `sync-stall-reason-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-stalls-and-says-log-in`, `sync-test-a-resume-in-the-hold-reads-the-node-again`, `sync-test-an-echo-on-a-401-is-read-for-nothing` (its recorded tests, run alone) |
| `sync-tags-never-acknowledged` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-step-records`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore` (its recorded tests, run alone) |
| `sync-props-change-sent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-props-change-stops-an-upload`, `sync-test-a-stopped-note-holds-only-itself`, `sync-test-a-stopped-note-in-review-is-resumed-then-resolved` (its recorded tests, run alone) |
| `sync-save-clears-live` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-a-reorder-while-a-put-is-out`, `sync-test-a-reorder-while-held-looking` (its recorded tests, run alone) |
| `sync-stopped-answer-dropped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resume-in-the-hold-reads-the-node-again`, `sync-test-a-stopped-412-reads-the-head-once-resumed`, `sync-test-a-stopped-note-takes-the-restore-and-sends-nothing` (its recorded tests, run alone) |
| `sync-answer-keeps-in-flight` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-blocked-undo-changes-nothing` (its recorded tests, run alone) |
| `sync-malformed-answer-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-handler-error-stops-the-note-to-resume` (its recorded tests, run alone) |
| `sync-resume-keeps-the-stop` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-create-answer-not-techos-is-a-fault` (its recorded tests, run alone) |
| `sync-copy-replaces-the-record` | `techo-sync.el` | killed | shell-ert: `sync-test-a-conflict-is-settled-only-under-the-lock`, `sync-test-a-copy-of-a-note-blocks-both`, `sync-test-a-held-note-behind-is-told-at-the-poll-and-not-read` (its recorded tests, run alone) |
| `sync-move-is-a-new-note` | `techo-sync.el` | killed | shell-ert: `sync-test-a-moved-note-keeps-its-record` (its recorded tests, run alone) |
| `sync-never-reads-the-node` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `sync-test-what-the-feed-does-with-an-item` (its recorded tests, run alone) |
| `sync-race-not-redecided` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-during-the-node-read-holds-only-its-note` (its recorded tests, run alone) |
| `sync-agreed-is-the-server-value` | `techo-sync.el` | killed | shell-ert: `sync-test-a-remote-body-without-a-newline-sends-nothing`, `sync-test-a-write-recovered-under-an-old-mark-is-to-settle-again` (its recorded tests, run alone) |
| `sync-open-buffer-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-unlike-its-file-holds-its-note`, `sync-test-a-catch-up-read-a-down-server-fails-still-asks-the-page`, `sync-test-a-catch-up-that-fails-holds-only-its-note` (its recorded tests, run alone) |
| `sync-disk-hash-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-changed-on-disk-holds-only-its-note`, `sync-test-a-write-cut-and-then-changed-is-dropped-at-open` (its recorded tests, run alone) |
| `sync-gone-file-unnamed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-file-holds-only-its-note`, `sync-test-a-write-cut-and-then-changed-is-dropped-at-open` (its recorded tests, run alone) |
| `sync-feed-error-swallowed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-start-again-cut-short-changes-nothing`, `sync-test-any-error-in-a-page-stops-the-feed-once` (its recorded tests, run alone) |
| `base-before-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-failed-sync-holds-only-its-note`, `sync-test-a-failed-write-holds-only-its-note` (its recorded tests, run alone) |
| `sync-unsynced-write-told-as-failed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-failed-sync-holds-only-its-note`, `sync-test-a-failed-sync-still-refreshes-the-buffer` (its recorded tests, run alone) |
| `sync-poll-wipes-the-page` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-no-longer-behind-at-its-turn-is-not-read`, `sync-test-a-poll-during-a-page-is-kept`, `sync-test-a-poll-kept-during-a-page-catches-up-before-its-page` (its recorded tests, run alone) |
| `sync-410-unnamed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-a-cursor-latest-just-gave-that-expires-stops-the-feed`, `sync-test-a-latest-with-no-cursor-ends-the-feeds-turn` (its recorded tests, run alone) |
| `sync-caught-up-by-count` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-caught-up`, `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged`, `sync-test-checks-a-page` (its recorded tests, run alone) |
| `sync-cursor-not-moved` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-blocked-write-holds-its-note-before-the-read` (its recorded tests, run alone) |
| `sync-key-under-the-account` | `techo-sync.el` | killed | shell-ert: `sync-test-a-first-login-makes-the-scope`, `sync-test-a-key-a-login-replaces-is-revoked`, `sync-test-a-login-reads-no-key-the-store-does-not-name` (its recorded tests, run alone) |
| `sync-forgets-every-cached-secret` | `techo-sync.el` | killed | shell-ert: `sync-test-logs-in-and-keeps-the-key-out-of-logs` (its recorded tests, run alone) |
| `sync-stored-key-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-key-a-login-replaces-is-revoked`, `sync-test-a-later-session-uses-the-stored-key`, `sync-test-a-login-reads-the-stores-own-key` and 8 more |
| `sync-refused-key-is-lost` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-key-is-left-for-revoking-till-it-signs-in`, `sync-test-a-refused-stored-key-logs-in-again` (its recorded tests, run alone) |
| `sync-wrong-password-lost` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope`, `sync-test-a-wrong-password-is-told` (its recorded tests, run alone) |
| `sync-enrol-without-hook` | `techo-sync.el` | killed | shell-ert: `sync-test-enrolment-adds-a-drawer-and-a-save-sends` (its recorded tests, run alone) |
| `sync-forget-keeps-the-hook` | `techo-sync.el` | killed | shell-ert: `sync-test-enrolment-adds-a-drawer-and-a-save-sends` (its recorded tests, run alone) |
| `sync-enrol-refusal-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-enrolment-leaves-the-buffer` (its recorded tests, run alone) |
| `sync-hook-calls-truename` | `techo-sync.el` | killed | shell-ert: `sync-test-the-save-hook-is-cheap` (its recorded tests, run alone) |
| `sync-hook-looks-at-remote` | `techo-sync.el` | killed | shell-ert: `sync-test-the-save-hook-is-cheap` (its recorded tests, run alone) |
| `sync-logs-unbounded` | `techo-sync.el` | killed | shell-ert: `sync-test-the-logs-are-bounded` (its recorded tests, run alone) |
| `sync-log-follows-the-quoting-style` | `techo-sync.el` | killed | shell-ert: `sync-test-the-log-keeps-its-apostrophes-straight` (its recorded tests, run alone) |
| `sync-resume-not-autoloaded` | `techo-sync.el` | killed | shell-ert: `sync-test-settings-and-commands-are-declared` (its recorded tests, run alone) |
| `mark-read-in-any-case` | `techo-http.el` | killed | shell-ert: `http-test-reads-the-restore-mark` (its recorded tests, run alone) |
| `sync-landed-said-unanswered` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-write-the-backup-kept-stops-truthfully` (its recorded tests, run alone) |
| `sync-budget-spent-said-unanswered` | `techo-sync.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-create-refused-at-its-budget-stalls`, `sync-test-a-held-create-goes-again-with-the-new-mark` (its recorded tests, run alone) |
| `sync-why-says-nil` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-archived-or-moved-is-a-hand-off-that-stops` (its recorded tests, run alone) |
| `sync-resume-replaces-a-held-stop` | `techo-sync.el` | killed | shell-ert: `sync-test-resuming-a-stalled-sync-keeps-a-held-notes-stop` (its recorded tests, run alone) |
| `sync-resume-clears-a-stop-it-cannot-carry-on` | `techo-sync.el` | killed | shell-ert: `sync-test-a-given-up-write-found-landed-stops-saying-so`, `sync-test-a-head-archived-or-moved-is-a-hand-off-that-stops`, `sync-test-a-held-write-the-backup-kept-stops-truthfully` (its recorded tests, run alone) |
| `review-asitwas-no-tags` | `techo-sync.el` | killed | shell-ert: `sync-test-the-node-as-it-was-is-everything-a-read-shows`, `sync-test-what-a-read-settles-after-starting-again` (its recorded tests, run alone) |
| `review-asitwas-rev-title-body` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-s-review-says-a-change-of-life`, `sync-test-the-node-as-it-was-is-everything-a-read-shows`, `sync-test-what-a-read-settles-after-starting-again` (its recorded tests, run alone) |
| `review-fanout-first-only` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-holds-every-note-with-a-request-out` (its recorded tests, run alone) |
| `review-asking-own-first` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-given-up-write-found-landed-stops-saying-so`, `sync-test-a-held-lookup-asks-the-given-up-ids-first` (its recorded tests, run alone) |
| `review-restore-no-given-up-reset` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-asks-every-given-up-id-anew`, `upload-trace-test-step-records`, `upload-trace-test-values` (its recorded tests, run alone) |
| `review-create-unmarked-never` | `techo-sync.el` | killed | shell-ert: `create-trace-test-unmarked`, `sync-test-a-creates-restored-refusal-with-no-mark-brings-a-sync` (its recorded tests, run alone) |
| `sync-pending-in-every-state` | `techo-sync.el` | killed | shell-ert: `sync-test-a-handler-error-stops-the-note-to-resume`, `sync-test-a-resume-asked-meanwhile-is-kept`, `sync-test-an-answer-showing-a-mark-left-behind-is-dropped` (its recorded tests, run alone) |
| `sync-stray-facts-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-fact-no-model-computes-for-the-event-stops`, `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change`, `sync-test-a-note-behind-a-waiting-note-is-sent` (its recorded tests, run alone) |
| `sync-echo-read-on-a-401` | `techo-sync.el` | killed | shell-ert: `sync-test-an-echo-on-a-401-is-read-for-nothing` (its recorded tests, run alone) |
| `sync-syncing-on-a-save` | `techo-sync.el` | killed | shell-ert: `sync-test-nothing-is-sent-while-the-sync-is-due`, `sync-test-the-sync-stalls-after-four-reads-with-no-mark` (its recorded tests, run alone) |
| `mark-every-412-restored` | `techo-http.el` | killed | shell-ert: `create-trace-test-answer-events`, `http-test-knows-a-restored-refusal`, `sync-test-a-412-looks-up-the-id-given-up-before-it-merges` (its recorded tests, run alone) |
| `mark-never-sent` | `techo-http.el` | killed | shell-ert: `http-test-sends-the-mark-the-caller-gives`, `http-test-url-carries-the-mark-both-ways`, `sync-test-a-412-looks-up-the-id-given-up-before-it-merges` (its recorded tests, run alone) |
| `mark-put-without-base-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again` (its recorded tests, run alone) |
| `mark-create-without-synced` | `techo-sync.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-held-create-goes-again-with-the-new-mark`, `sync-test-a-save-creates` (its recorded tests, run alone) |
| `mark-restored-not-named` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-events`, `sync-test-a-base-read-before-the-sync-is-held-at-its-refusal`, `sync-test-a-creates-restored-refusal-with-no-mark-brings-a-sync` (its recorded tests, run alone) |
| `mark-synced-from-the-answer` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restored-refusal-stripped-of-its-mark-brings-a-sync`, `sync-test-a-resume-asked-meanwhile-is-kept`, `sync-test-a-start-again-cut-before-latest-is-taken-up-at-sign-in` (its recorded tests, run alone) |
| `mark-notes-send-while-stalled` | `techo-sync.el` | killed | shell-ert: `sync-test-the-sync-stalls-after-four-reads-with-no-mark` (its recorded tests, run alone) |
| `mark-syncing-answer-taken` | `techo-sync.el` | killed | shell-ert: `create-trace-test-set-aside`, `upload-trace-test-set-aside` (its recorded tests, run alone) |
| `mark-old-answer-taken` | `techo-sync.el` | killed | shell-ert: `create-trace-test-set-aside`, `sync-test-an-answer-showing-a-mark-left-behind-is-dropped`, `upload-trace-test-set-aside` (its recorded tests, run alone) |
| `mark-new-answer-taken` | `techo-sync.el` | killed | shell-ert: `create-trace-test-set-aside`, `sync-test-a-reorder-after-a-restore-learnt-at-rest`, `sync-test-a-restore-learnt-while-looking-holds-the-request` (its recorded tests, run alone) |
| `mark-old-is-new` | `techo-sync.el` | killed | shell-ert: `sync-test-a-feed-page-waits-for-the-sync`, `sync-test-a-late-answer-in-the-hold-reads-the-node-again`, `sync-test-an-answer-showing-a-mark-left-behind-is-dropped` (its recorded tests, run alone) |
| `mark-unmarked-restored-ignored` | `techo-sync.el` | killed | shell-ert: `create-trace-test-unmarked`, `sync-test-a-creates-restored-refusal-with-no-mark-brings-a-sync`, `sync-test-a-restored-refusal-stripped-of-its-mark-brings-a-sync` (its recorded tests, run alone) |
| `mark-left-keeps-the-read` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again` (its recorded tests, run alone) |
| `mark-old-round-decides` | `techo-sync.el` | killed | shell-ert: `sync-test-a-read-of-an-earlier-round-decides-nothing`, `sync-test-the-syncs-facts-come-from-the-record-and-the-answer`, `sync-trace-test-read-facts` (its recorded tests, run alone) |
| `mark-sync-budget-late` | `techo-sync.el` | killed | shell-ert: `sync-test-the-sync-stalls-after-four-reads-with-no-mark`, `sync-test-the-syncs-dispatch-facts-come-from-its-count`, `sync-trace-test-dispatch-facts` (its recorded tests, run alone) |
| `mark-sync-401-unseen` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-to-the-syncs-read-stalls-it`, `sync-test-a-login-resumes-a-sync-a-401-stalled`, `sync-test-the-syncs-facts-come-from-the-record-and-the-answer` (its recorded tests, run alone) |
| `mark-restore-not-learned` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-a-5xx-in-the-hold-reads-the-node-again` (its recorded tests, run alone) |
| `mark-as-it-was-by-revision` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-hold-s-review-ends-at-another-restore`, `sync-test-a-hold-s-review-says-a-change-of-life` (its recorded tests, run alone) |
| `mark-base-mark-unwritten` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-base-read-before-the-sync-is-held-at-its-refusal` (its recorded tests, run alone) |
| `mark-hold-unset` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-412-review-ends-at-a-restore` (its recorded tests, run alone) |
| `mark-base-never-stale` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again` (its recorded tests, run alone) |
| `mark-given-up-kept-at-the-hold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-base-read-before-the-sync-is-held-at-its-refusal`, `sync-test-a-restore-asks-every-given-up-id-anew`, `sync-test-writes-carry-the-mark` (its recorded tests, run alone) |
| `mark-stall-stage-unchanged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stalled-note-held-at-a-restore-resumes-with-its-read`, `upload-trace-test-step-records`, `upload-trace-test-values` (its recorded tests, run alone) |
| `mark-owed-sent-while-stopped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stopped-note-takes-the-restore-and-sends-nothing` (its recorded tests, run alone) |
| `mark-feed-takes-a-new-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-feed-page-waits-for-the-sync`, `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged` (its recorded tests, run alone) |
| `mark-feed-takes-an-old-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-feed-page-waits-for-the-sync` (its recorded tests, run alone) |
| `mark-handoff-base-unmarked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-to-the-syncs-read-stalls-it`, `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-412-reads-the-head` (its recorded tests, run alone) |
| `mark-dropped-answer-resent-at-once` | `techo-sync.el` | killed | shell-ert: `sync-test-backoffs-of-the-mark` (its recorded tests, run alone) |
| `mark-sync-read-again-at-once` | `techo-sync.el` | killed | shell-ert: `sync-test-backoffs-of-the-mark` (its recorded tests, run alone) |
| `mark-sync-resume-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-resuming-a-stalled-sync-keeps-a-held-notes-stop`, `sync-test-the-sync-stalls-after-four-reads-with-no-mark` (its recorded tests, run alone) |
| `hold-read-not-due-again` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-a-resume-in-the-hold-reads-the-node-again` (its recorded tests, run alone) |
| `hold-budget-said-unanswered` | `techo-sync.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-late-answer-in-the-hold-reads-the-node-again`, `sync-test-a-lookups-plain-404-is-a-fault` (its recorded tests, run alone) |
| `hold-timeout-row-sends-nothing` | `techo-machine.el` | killed | shell-ert: `sync-test-a-late-answer-in-the-hold-reads-the-node-again`, `sync-test-a-timeout-in-the-hold-reads-the-node-again`, `upload-trace-test-step-records` (its recorded tests, run alone) |
| `hold-create-timeout-row-removed` | `techo-machine.el` | killed | shell-ert: `create-trace-test-states`, `sync-test-a-timeout-in-the-hold-reads-the-node-again` (its recorded tests, run alone) |
| `hold-fault-row-removed` | `techo-machine.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-resume-in-the-hold-reads-the-node-again`, `upload-trace-test-states` (its recorded tests, run alone) |
| `hold-save-row-ends-the-hold` | `techo-machine.el` | killed | shell-ert: `sync-test-a-save-in-the-hold-is-kept-and-sent-after-it`, `upload-trace-test-step-records` (its recorded tests, run alone) |
| `hold-second-restore-row-removed` | `techo-machine.el` | killed | shell-ert: `sync-test-a-restore-learnt-while-looking-holds-the-request`, `sync-test-a-second-restore-in-the-hold-holds-it-again`, `sync-test-a-stopped-note-takes-the-restore-and-sends-nothing` (its recorded tests, run alone) |
| `pump-one-turn` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-behind-a-waiting-note-is-sent`, `sync-test-a-note-that-sends-nothing-leaves-the-wire-to-the-next` (its recorded tests, run alone) |
| `pump-page-waits-behind-a-turn` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-that-sends-nothing-leaves-the-wire-to-the-next`, `sync-test-a-wait-does-not-outlive-its-state` (its recorded tests, run alone) |
| `wait-every-no-row-stops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change`, `sync-test-a-note-behind-a-waiting-note-is-sent`, `sync-test-a-resume-gives-a-waiting-create-a-new-budget` (its recorded tests, run alone) |
| `wait-on-an-answer-too` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-a-resume-gives-a-waiting-create-a-new-budget`, `sync-test-an-answer-with-no-row-still-stops` (its recorded tests, run alone) |
| `wait-stray-fact-stops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change`, `sync-test-a-note-behind-a-waiting-note-is-sent`, `sync-test-a-send-with-no-row-waits-and-sends-nothing` (its recorded tests, run alone) |
| `wait-kept-after-its-step` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change`, `sync-test-a-step-taken-while-waiting-ends-the-wait`, `sync-test-a-wait-does-not-outlive-its-state` (its recorded tests, run alone) |
| `wait-ends-only-at-its-own-event` | `techo-sync.el` | killed | shell-ert: `sync-test-a-step-taken-while-waiting-ends-the-wait`, `sync-test-a-wait-does-not-outlive-its-state` (its recorded tests, run alone) |
| `wait-said-every-time` | `techo-sync.el` | killed | shell-ert: `sync-test-a-send-with-no-row-waits-and-sends-nothing` (its recorded tests, run alone) |
| `wait-never-said` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change`, `sync-test-a-send-with-no-row-waits-and-sends-nothing` (its recorded tests, run alone) |
| `wait-unmarked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change`, `sync-test-a-note-behind-a-waiting-note-is-sent`, `sync-test-a-resume-gives-a-waiting-create-a-new-budget` (its recorded tests, run alone) |
| `wait-context-keeps-the-sync` | `techo-sync.el` | killed | shell-ert: `sync-test-a-waiting-note-is-judged-with-the-sync-record-of-now` (its recorded tests, run alone) |
| `wait-tried-on-the-same-facts` | `techo-sync.el` | killed | shell-ert: `sync-test-a-send-with-no-row-waits-and-sends-nothing` (its recorded tests, run alone) |
| `wait-never-tried-again` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change`, `sync-test-a-send-with-no-row-waits-and-sends-nothing`, `sync-test-a-waiting-note-is-judged-with-the-sync-record-of-now` (its recorded tests, run alone) |
| `wait-due-as-before` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change`, `sync-test-a-send-with-no-row-waits-and-sends-nothing`, `sync-test-a-wait-does-not-outlive-its-state` (its recorded tests, run alone) |
| `wait-takes-no-turn-after-a-try` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-answer-with-no-row-waits-for-its-facts-to-change` (its recorded tests, run alone) |
| `wait-owe-sends-at-once` | `techo-sync.el` | killed | shell-ert: `sync-test-a-send-with-no-row-waits-and-sends-nothing` (its recorded tests, run alone) |
| `wait-owed-sent-by-the-pump` | `techo-sync.el` | killed | shell-ert: `sync-test-a-send-with-no-row-waits-and-sends-nothing` (its recorded tests, run alone) |
| `wait-kept-by-a-resume` | `techo-sync.el` | killed | shell-ert: `sync-test-a-send-with-no-row-waits-and-sends-nothing` (its recorded tests, run alone) |
| `create-refused-503-row-removed` | `techo-machine.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-create-refused-at-its-budget-stalls`, `sync-test-a-held-create-goes-again-with-the-new-mark` (its recorded tests, run alone) |
| `create-lost-answer-row-removed` | `techo-machine.el` | killed | shell-ert: `create-trace-test-states`, `sync-test-a-create-answer-not-techos-is-a-fault`, `sync-test-a-create-resent-waits-longer-each-time` (its recorded tests, run alone) |
| `plain-http-login-goes` | `techo-sync.el` | killed | shell-ert: `sync-test-plain-http-is-refused-off-loopback` (its recorded tests, run alone) |
| `loopback-by-prefix` | `techo-sync.el` | killed | shell-ert: `sync-test-plain-http-is-refused-off-loopback` (its recorded tests, run alone) |
| `plain-http-leave-covers-any-scheme` | `techo-sync.el` | killed | shell-ert: `sync-test-plain-http-is-refused-off-loopback` (its recorded tests, run alone) |
| `fresh-key-of-another-account-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-for-another-account-is-refused`, `sync-test-a-scope-whose-store-names-no-account-is-its-own` (its recorded tests, run alone) |
| `fresh-key-of-another-account-not-revoked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-for-another-account-is-refused`, `sync-test-a-scope-whose-store-names-no-account-is-its-own` (its recorded tests, run alone) |
| `stored-key-of-another-account-used` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stored-key-of-another-account-is-not-used` (its recorded tests, run alone) |
| `a-new-store-is-somebodys` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-dropped-only-under-the-lock`, `sync-test-a-block-is-kept-only-under-the-lock`, `sync-test-a-blocked-note-is-named-at-the-open` (its recorded tests, run alone) |
| `unstored-key-not-revoked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope`, `sync-test-a-key-that-cannot-be-kept-is-revoked-or-named`, `sync-test-a-login-reads-no-key-the-store-does-not-name` (its recorded tests, run alone) |
| `unowned-key-not-revoked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope`, `sync-test-a-key-that-cannot-be-kept-is-revoked-or-named` (its recorded tests, run alone) |
| `unrevoked-key-not-named` | `techo-sync.el` | killed | shell-ert: `sync-test-a-key-that-cannot-be-kept-is-revoked-or-named`, `sync-test-a-new-key-the-store-cannot-record-is-settled` (its recorded tests, run alone) |
| `revoke-with-the-session-key` | `techo-sync.el` | killed | shell-ert: `sync-test-a-key-that-cannot-be-kept-is-revoked-or-named`, `sync-test-a-login-for-another-account-is-refused`, `sync-test-a-new-key-the-store-cannot-record-is-settled` (its recorded tests, run alone) |
| `key-sent-to-a-new-address` | `techo-sync.el` | killed | shell-ert: `sync-test-a-changed-server-address-signs-out` (its recorded tests, run alone) |
| `address-change-unnoticed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-changed-server-address-signs-out` (its recorded tests, run alone) |
| `sign-in-not-bound-to-its-address` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-block-is-dropped-only-under-the-lock`, `sync-test-a-block-is-kept-only-under-the-lock` (its recorded tests, run alone) |
| `a-401-keeps-the-key` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-command-waits-for-the-wire-and-holds-it`, `sync-test-a-login-resumes-a-sync-a-401-stalled` (its recorded tests, run alone) |
| `refused-key-stays-in-the-store` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-rotation-with-no-answer-tries-the-old-secret` (its recorded tests, run alone) |
| `dead-key-not-left-for-revoking` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-rotation-with-no-answer-tries-the-old-secret`, `sync-test-logout-revokes-the-key-and-keeps-the-work` (its recorded tests, run alone) |
| `login-while-signed-in` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-while-signed-in-sends-nothing` (its recorded tests, run alone) |
| `owed-request-past-the-hold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-waits-for-the-wire-and-holds-it` (its recorded tests, run alone) |
| `command-sends-with-no-key` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-waits-for-the-wire-and-holds-it`, `sync-test-a-rotation-with-no-answer-tries-the-old-secret` (its recorded tests, run alone) |
| `busy-rotation-tries-the-old-secret` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-waits-for-the-wire-and-holds-it` (its recorded tests, run alone) |
| `login-reads-any-key` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-reads-the-stores-own-key` (its recorded tests, run alone) |
| `refused-stored-key-not-left` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-stored-key-logs-in-again` (its recorded tests, run alone) |
| `left-keys-not-revoked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-key-a-login-replaces-is-revoked`, `sync-test-a-login-reads-no-key-the-store-does-not-name` (its recorded tests, run alone) |
| `unanswered-revoke-forgotten` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good` (its recorded tests, run alone) |
| `unknown-key-stays-left` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good` (its recorded tests, run alone) |
| `own-key-revoked-by-a-login` | `techo-sync.el` | killed | shell-ert: `sync-test-a-key-a-login-replaces-is-revoked` (its recorded tests, run alone) |
| `replaced-key-not-left` | `techo-sync.el` | killed | shell-ert: `sync-test-a-key-a-login-replaces-is-revoked` (its recorded tests, run alone) |
| `login-does-not-resume` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-login-resumes-a-sync-a-401-stalled` (its recorded tests, run alone) |
| `login-resumes-only-notes` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-resumes-a-sync-a-401-stalled` (its recorded tests, run alone) |
| `logout-keeps-the-key-in-memory` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-key-the-store-cannot-record-is-settled`, `sync-test-logout-revokes-the-key-and-keeps-the-work` (its recorded tests, run alone) |
| `logout-does-not-revoke` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-reads-no-key-the-store-does-not-name`, `sync-test-a-new-key-the-store-cannot-record-is-settled`, `sync-test-logout-revokes-the-key-and-keeps-the-work` (its recorded tests, run alone) |
| `unrevoked-logout-key-forgotten` | `techo-sync.el` | killed | shell-ert: `sync-test-logout-revokes-the-key-and-keeps-the-work` (its recorded tests, run alone) |
| `logout-leaves-the-key-in-the-store` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-reads-no-key-the-store-does-not-name`, `sync-test-a-new-key-the-store-cannot-record-is-settled`, `sync-test-logout-revokes-the-key-and-keeps-the-work` (its recorded tests, run alone) |
| `logout-says-the-entry-is-gone` | `techo-sync.el` | killed | shell-ert: `sync-test-logout-revokes-the-key-and-keeps-the-work` (its recorded tests, run alone) |
| `logout-always-says-an-entry-stays` | `techo-sync.el` | killed | shell-ert: `sync-test-logout-revokes-the-key-and-keeps-the-work` (its recorded tests, run alone) |
| `pump-not-held` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-waits-for-the-wire-and-holds-it` (its recorded tests, run alone) |
| `keys-first-page-only` | `techo-sync.el` | killed | shell-ert: `sync-test-keys-are-listed-page-by-page` (its recorded tests, run alone) |
| `keys-page-not-advanced` | `techo-sync.el` | killed | shell-ert: `sync-test-keys-are-listed-page-by-page` (its recorded tests, run alone) |
| `own-key-revoked-by-its-id` | `techo-sync.el` | killed | shell-ert: `sync-test-another-key-is-revoked-by-its-id` (its recorded tests, run alone) |
| `revoke-takes-any-text` | `techo-sync.el` | killed | shell-ert: `sync-test-another-key-is-revoked-by-its-id` (its recorded tests, run alone) |
| `any-revoke-answer-believed` | `techo-sync.el` | killed | shell-ert: `sync-test-another-key-is-revoked-by-its-id` (its recorded tests, run alone) |
| `new-secret-not-held` | `techo-sync.el` | killed | shell-ert: `sync-test-a-rotated-key-is-stored-under-a-new-user`, `sync-test-logs-in-and-keeps-the-key-out-of-logs` (its recorded tests, run alone) |
| `new-secret-over-the-old-entry` | `techo-sync.el` | killed | shell-ert: `sync-test-a-rotated-key-is-stored-under-a-new-user` (its recorded tests, run alone) |
| `next-user-repeats` | `techo-sync.el` | killed | shell-ert: `sync-test-a-rotated-key-is-stored-under-a-new-user` (its recorded tests, run alone) |
| `rotated-user-not-recorded` | `techo-sync.el` | killed | shell-ert: `sync-test-a-rotated-key-is-stored-under-a-new-user` (its recorded tests, run alone) |
| `lost-rotation-not-tried` | `techo-sync.el` | killed | shell-ert: `sync-test-a-rotation-with-no-answer-tries-the-old-secret` (its recorded tests, run alone) |
| `refused-rotation-tries-the-old-secret` | `techo-sync.el` | killed | shell-ert: `sync-test-a-rotation-with-no-answer-tries-the-old-secret` (its recorded tests, run alone) |
| `login-wait-not-checked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-429s-wait-is-kept-across-a-restart`, `sync-test-a-wait-with-no-file-holds-for-the-session` (its recorded tests, run alone) |
| `login-wait-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-429s-wait-is-kept-across-a-restart`, `sync-test-a-wait-with-no-file-holds-for-the-session`, `sync-test-the-longest-wait-wins-and-other-servers-stay` (its recorded tests, run alone) |
| `login-wait-file-not-read` | `techo-sync.el` | killed | shell-ert: `sync-test-a-429s-wait-is-kept-across-a-restart`, `sync-test-the-longest-wait-wins-and-other-servers-stay` (its recorded tests, run alone) |
| `login-wait-file-not-written` | `techo-sync.el` | killed | shell-ert: `sync-test-a-429s-wait-is-kept-across-a-restart`, `sync-test-the-longest-wait-wins-and-other-servers-stay` (its recorded tests, run alone) |
| `login-wait-any-address` | `techo-sync.el` | killed | shell-ert: `sync-test-a-429s-wait-is-kept-across-a-restart`, `sync-test-the-longest-wait-wins-and-other-servers-stay` (its recorded tests, run alone) |
| `login-wait-passed-still-waits` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-that-has-passed-lets-the-login-go`, `sync-test-login-waits-are-read-strictly`, `sync-test-the-longest-wait-wins-and-other-servers-stay` (its recorded tests, run alone) |
| `login-wait-far-off-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-that-has-passed-lets-the-login-go`, `sync-test-login-waits-are-read-strictly` (its recorded tests, run alone) |
| `login-wait-loose-form` | `techo-sync.el` | killed | shell-ert: `sync-test-login-waits-are-read-strictly` (its recorded tests, run alone) |
| `login-wait-improper-list` | `techo-sync.el` | killed | shell-ert: `sync-test-login-waits-are-read-strictly` (its recorded tests, run alone) |
| `login-wait-not-in-memory` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-with-no-file-holds-for-the-session` (its recorded tests, run alone) |
| `login-wait-survives-reset` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-dropped-only-under-the-lock`, `sync-test-a-block-is-kept-only-under-the-lock`, `sync-test-a-blocked-note-is-named-at-the-open` and 65 more |
| `login-wait-drops-other-servers` | `techo-sync.el` | killed | shell-ert: `sync-test-the-longest-wait-wins-and-other-servers-stay` (its recorded tests, run alone) |
| `login-wait-shorter-wins` | `techo-sync.el` | killed | shell-ert: `sync-test-the-longest-wait-wins-and-other-servers-stay` (its recorded tests, run alone) |
| `data-dir-public` | `techo-sync.el` | killed | shell-ert: `sync-test-a-429s-wait-is-kept-across-a-restart` (its recorded tests, run alone) |
| `login-wait-refused-dir-used` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-with-no-file-holds-for-the-session` (its recorded tests, run alone) |
| `login-wait-write-error-escapes` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-with-no-file-holds-for-the-session` (its recorded tests, run alone) |
| `login-wait-unkept-not-said` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-with-no-file-holds-for-the-session` (its recorded tests, run alone) |
| `login-wait-not-told` | `techo-sync.el` | killed | shell-ert: `sync-test-a-429s-wait-is-kept-across-a-restart` (its recorded tests, run alone) |
| `login-wait-seconds-not-told` | `techo-sync.el` | killed | shell-ert: `sync-test-a-429s-wait-is-kept-across-a-restart` (its recorded tests, run alone) |
| `retry-after-zero-waits` | `techo-sync.el` | killed | shell-ert: `sync-test-retry-after-is-a-whole-number-of-seconds` (its recorded tests, run alone) |
| `retry-after-not-capped` | `techo-sync.el` | killed | shell-ert: `sync-test-retry-after-is-a-whole-number-of-seconds` (its recorded tests, run alone) |
| `retry-after-any-text` | `techo-sync.el` | killed | shell-ert: `sync-test-retry-after-is-a-whole-number-of-seconds` (its recorded tests, run alone) |
| `data-dir-remote-allowed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-data-directory-opens-nothing`, `sync-test-a-synced-or-remote-data-directory-is-refused` (its recorded tests, run alone) |
| `data-dir-marker-above-missed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-data-directory-opens-nothing`, `sync-test-a-synced-or-remote-data-directory-is-refused`, `sync-test-a-wait-with-no-file-holds-for-the-session` (its recorded tests, run alone) |
| `data-dir-dropbox-missed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-synced-or-remote-data-directory-is-refused` (its recorded tests, run alone) |
| `old-secret-401-still-signed-in` | `techo-sync.el` | killed | shell-ert: `sync-test-a-rotation-with-no-answer-tries-the-old-secret` (its recorded tests, run alone) |
| `old-secret-any-answer-works` | `techo-sync.el` | killed | shell-ert: `sync-test-a-rotation-with-no-answer-tries-the-old-secret` (its recorded tests, run alone) |
| `account-text-newline-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-the-account-file-is-read-strictly` (its recorded tests, run alone) |
| `account-text-any-id` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-data-directory-opens-nothing`, `sync-test-the-account-file-is-read-strictly` (its recorded tests, run alone) |
| `scope-path-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-the-account-file-is-read-strictly` (its recorded tests, run alone) |
| `account-unreadable-escapes` | `techo-sync.el` | killed | shell-ert: `sync-test-the-account-file-is-read-strictly` (its recorded tests, run alone) |
| `account-read-as-invalid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-blocked-note-is-named-at-the-open`, `sync-test-a-failed-first-login-leaves-no-scope`, `sync-test-a-kill-before-the-pages-cursor-loses-no-note-behind` (its recorded tests, run alone) |
| `bind-overwrites` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope`, `sync-test-the-account-is-bound-once` (its recorded tests, run alone) |
| `bind-temp-left` | `techo-sync.el` | killed | shell-ert: `sync-test-the-account-is-bound-once` (its recorded tests, run alone) |
| `bind-error-escapes` | `techo-sync.el` | killed | shell-ert: `sync-test-the-account-is-bound-once` (its recorded tests, run alone) |
| `bind-same-account-refused` | `techo-sync.el` | killed | shell-ert: `sync-test-the-account-is-bound-once` (its recorded tests, run alone) |
| `first-scope-not-bound` | `techo-sync.el` | killed | shell-ert: `sync-test-a-blocked-note-is-named-at-the-open`, `sync-test-a-failed-first-login-leaves-no-scope`, `sync-test-a-first-login-makes-the-scope` (its recorded tests, run alone) |
| `scope-directory-public` | `techo-store.el` | killed | shell-ert: `sync-test-a-first-login-makes-the-scope` (its recorded tests, run alone) |
| `first-login-reads-a-stored-key` | `techo-sync.el` | killed | shell-ert: `sync-test-a-first-login-makes-the-scope`, `sync-test-a-login-reads-no-key-the-store-does-not-name`, `sync-test-a-new-key-the-store-cannot-record-is-settled` (its recorded tests, run alone) |
| `first-scope-left-open` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope` (its recorded tests, run alone) |
| `first-scope-key-not-settled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope`, `sync-test-a-first-scope-that-does-not-open-says-why` (its recorded tests, run alone) |
| `unstored-first-scope-left-open` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope`, `sync-test-a-new-key-the-store-cannot-record-is-settled` (its recorded tests, run alone) |
| `first-scope-error-escapes` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope` (its recorded tests, run alone) |
| `no-scope-opens-in-memory` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-dropped-only-under-the-lock`, `sync-test-a-block-is-kept-only-under-the-lock`, `sync-test-a-blocked-note-is-named-at-the-open` (its recorded tests, run alone) |
| `not-open-not-said` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-data-directory-opens-nothing`, `sync-test-a-wait-with-no-file-holds-for-the-session`, `sync-test-before-a-first-login-nothing-opens` (its recorded tests, run alone) |
| `enrol-changes-the-buffer-first` | `techo-sync.el` | killed | shell-ert: `sync-test-an-enrolment-whose-lock-is-lost-leaves-the-buffer` (its recorded tests, run alone) |
| `push-opens-nothing` | `techo-sync.el` | killed | shell-ert: `sync-test-before-a-first-login-nothing-opens` (its recorded tests, run alone) |
| `poll-opens-nothing` | `techo-sync.el` | killed | shell-ert: `sync-test-a-dropped-merge-intent-says-the-merge`, `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-failed-sync-still-refreshes-the-buffer` (its recorded tests, run alone) |
| `data-dir-unchecked-at-open` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-data-directory-opens-nothing`, `sync-test-a-wait-with-no-file-holds-for-the-session` (its recorded tests, run alone) |
| `account-file-not-named` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-data-directory-opens-nothing` (its recorded tests, run alone) |
| `login-reads-a-key-the-store-does-not-name` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-reads-no-key-the-store-does-not-name`, `sync-test-a-new-key-the-store-cannot-record-is-settled` (its recorded tests, run alone) |
| `new-key-not-left-for-revoking` | `techo-sync.el` | killed | shell-ert: `sync-test-a-key-that-cannot-be-kept-is-revoked-or-named`, `sync-test-a-login-reads-no-key-the-store-does-not-name`, `sync-test-a-new-key-is-left-for-revoking-till-it-signs-in` (its recorded tests, run alone) |
| `signed-in-key-left-for-revoking` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-key-is-left-for-revoking-till-it-signs-in`, `sync-test-logs-in-and-keeps-the-key-out-of-logs` (its recorded tests, run alone) |
| `settled-key-left-for-revoking` | `techo-sync.el` | killed | shell-ert: `sync-test-a-key-that-cannot-be-kept-is-revoked-or-named`, `sync-test-a-login-reads-no-key-the-store-does-not-name` (its recorded tests, run alone) |
| `login-not-open-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-first-scope-that-does-not-open-says-why` (its recorded tests, run alone) |
| `login-lock-lost-told-twice` | `techo-sync.el` | killed | shell-ert: `sync-test-a-first-scope-that-does-not-open-says-why`, `sync-test-a-new-key-the-store-cannot-record-is-settled` (its recorded tests, run alone) |
| `scope-account-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-scope-whose-store-names-no-account-is-its-own` (its recorded tests, run alone) |
| `save-hook-without-a-store` | `techo-sync.el` | killed | shell-ert: `sync-test-the-save-hook-with-no-store-opens-none` (its recorded tests, run alone) |
| `quit-not-held-off` | `techo-sync.el` | killed | shell-ert: `sync-test-a-quit-asked-during-a-save-waits-till-it-is-taken` (its recorded tests, run alone) |
| `other-account-said-unsent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-scope-whose-store-names-no-account-is-its-own` (its recorded tests, run alone) |
| `record-failure-escapes` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-key-the-store-cannot-record-is-settled` (its recorded tests, run alone) |
| `lost-lock-at-record-taken-as-a-store-fault` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-key-the-store-cannot-record-is-settled` (its recorded tests, run alone) |
| `failed-key-not-dropped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-key-the-store-cannot-record-is-settled` (its recorded tests, run alone) |
| `unrevoked-failed-key-not-marked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-key-the-store-cannot-record-is-settled` (its recorded tests, run alone) |
| `settle-signals-on-a-store-that-cannot-record` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-key-the-store-cannot-record-is-settled` (its recorded tests, run alone) |
| `settle-reads-a-closed-store` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-first-login-leaves-no-scope`, `sync-test-a-new-key-the-store-cannot-record-is-settled` (its recorded tests, run alone) |
| `settle-removes-whatever-the-answer` | `techo-sync.el` | killed | shell-ert: `sync-test-a-key-that-cannot-be-kept-is-revoked-or-named` (its recorded tests, run alone) |
| `enrol-read-only-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-enrolling-a-read-only-buffer-changes-nothing` (its recorded tests, run alone) |
| `intent-not-committed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-failed-sync-holds-only-its-note`, `sync-test-a-failed-sync-still-refreshes-the-buffer` (its recorded tests, run alone) |
| `intent-before-and-after-swapped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-failed-sync-still-refreshes-the-buffer`, `sync-test-a-failed-write-moves-no-base` (its recorded tests, run alone) |
| `intent-without-its-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-held-note-behind-is-told-at-the-poll-and-not-read`, `sync-test-a-note-copied-after-it-was-judged-is-not-read` (its recorded tests, run alone) |
| `recovery-labels-the-base-with-the-mark-now` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged`, `sync-test-a-write-cut-before-its-acknowledgement-is-acknowledged-at-open`, `sync-test-a-write-recovered-under-an-old-mark-is-to-settle-again` (its recorded tests, run alone) |
| `acknowledgement-keeps-the-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-failed-sync-still-refreshes-the-buffer`, `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged` (its recorded tests, run alone) |
| `unsynced-write-agreed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-failed-sync-holds-only-its-note`, `sync-test-a-failed-sync-still-refreshes-the-buffer` (its recorded tests, run alone) |
| `recovery-not-at-open` | `techo-sync.el` | killed | shell-ert: `sync-test-a-write-cut-across-a-start-again-keeps-the-note-to-settle`, `sync-test-a-write-cut-and-then-changed-is-dropped-at-open`, `sync-test-a-write-cut-before-its-acknowledgement-is-acknowledged-at-open` (its recorded tests, run alone) |
| `recovery-not-at-poll` | `techo-sync.el` | killed | shell-ert: `sync-test-a-dropped-merge-intent-says-the-merge`, `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-failed-sync-still-refreshes-the-buffer` (its recorded tests, run alone) |
| `recovery-retires-nothing` | `techo-sync.el` | killed | shell-ert: `sync-test-a-write-cut-before-the-file-is-retired-at-open`, `sync-test-an-undo-cut-before-its-write-keeps-the-merge` (its recorded tests, run alone) |
| `recovery-acknowledges-nothing` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-failed-sync-still-refreshes-the-buffer`, `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged` (its recorded tests, run alone) |
| `recovery-acknowledges-a-failed-sync` | `techo-sync.el` | killed | shell-ert: `sync-test-a-write-cut-across-a-start-again-keeps-the-note-to-settle`, `sync-test-a-write-cut-before-its-acknowledgement-is-acknowledged-at-open`, `sync-test-a-write-not-acknowledged-holds-only-its-note` (its recorded tests, run alone) |
| `recovery-syncs-the-directory-alone` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-not-agreed`, `sync-test-a-write-cut-before-its-acknowledgement-is-acknowledged-at-open`, `sync-test-recovery-goes-where-a-link-leads` (its recorded tests, run alone) |
| `recovery-syncs-beside-the-link` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-goes-where-a-link-leads` (its recorded tests, run alone) |
| `leftovers-beside-the-link` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-goes-where-a-link-leads` (its recorded tests, run alone) |
| `recovery-without-the-lock` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-writes-nothing-once-the-lock-is-lost` (its recorded tests, run alone) |
| `recovery-takes-a-lost-lock-as-a-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-writes-nothing-once-the-lock-is-lost` (its recorded tests, run alone) |
| `recovery-stops-at-a-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-one-notes-recovery-failing-leaves-the-others` (its recorded tests, run alone) |
| `recovery-drops-silently` | `techo-sync.el` | killed | shell-ert: `sync-test-a-dropped-merge-intent-says-the-merge`, `sync-test-a-write-cut-and-then-changed-is-dropped-at-open` (its recorded tests, run alone) |
| `recovery-keeps-a-changed-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-dropped-merge-intent-says-the-merge`, `sync-test-a-write-cut-and-then-changed-is-dropped-at-open` (its recorded tests, run alone) |
| `restart-names-an-intended-file` | `techo-sync.el` | killed | shell-ert: `sync-test-a-write-cut-and-then-changed-is-dropped-at-open`, `sync-test-a-write-cut-before-its-acknowledgement-is-acknowledged-at-open` (its recorded tests, run alone) |
| `intent-told-as-a-change` | `techo-sync.el` | killed | shell-ert: `sync-test-a-write-not-acknowledged-holds-only-its-note` (its recorded tests, run alone) |
| `leftovers-not-removed` | `techo-sync.el` | killed | shell-ert: `sync-test-leftover-temporary-files-are-removed-at-open`, `sync-test-recovery-goes-where-a-link-leads` (its recorded tests, run alone) |
| `leftovers-of-any-type` | `techo-sync.el` | killed | shell-ert: `sync-test-leftover-temporary-files-are-removed-at-open` (its recorded tests, run alone) |
| `leftovers-through-a-link` | `techo-sync.el` | killed | shell-ert: `sync-test-leftover-temporary-files-are-removed-at-open` (its recorded tests, run alone) |
| `leftovers-in-a-remote-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-leftover-temporary-files-are-removed-at-open` (its recorded tests, run alone) |
| `leftover-failure-escapes` | `techo-sync.el` | killed | shell-ert: `sync-test-leftover-temporary-files-are-removed-at-open` (its recorded tests, run alone) |
| `leftover-unreadable-directory-escapes` | `techo-sync.el` | killed | shell-ert: `sync-test-a-later-session-finds-its-scope-offline`, `sync-test-leftover-temporary-files-are-removed-at-open` (its recorded tests, run alone) |
| `blocked-hard-link-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-blocked-names-each-cause-in-order`, `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-block-is-kept-till-its-cause-is-gone` (its recorded tests, run alone) |
| `blocked-owner-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-blocked-names-each-cause-in-order`, `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-blocked-write-holds-its-note-before-the-read` (its recorded tests, run alone) |
| `blocked-read-only-file-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-blocked-names-each-cause-in-order`, `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-blocked-undo-changes-nothing` (its recorded tests, run alone) |
| `blocked-read-only-directory-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-blocked-names-each-cause-in-order`, `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-blocked-write-holds-its-note-before-the-read` (its recorded tests, run alone) |
| `blocked-owner-before-the-link` | `techo-note.el` | killed | shell-ert: `note-test-blocked-names-each-cause-in-order` (its recorded tests, run alone) |
| `blocked-judged-on-the-link` | `techo-note.el` | killed | shell-ert: `note-test-blocked-names-each-cause-in-order` (its recorded tests, run alone) |
| `auto-save-of-any-age` | `techo-note.el` | killed | shell-ert: `note-test-finds-a-newer-auto-save-file`, `sync-test-a-newer-auto-save-file-defers-the-write` (its recorded tests, run alone) |
| `auto-save-beside-the-file` | `techo-note.el` | killed | shell-ert: `note-test-finds-a-newer-auto-save-file` (its recorded tests, run alone) |
| `blocked-unchecked-before-the-read` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-dropped-only-under-the-lock`, `sync-test-a-block-is-kept-only-under-the-lock`, `sync-test-a-block-is-kept-till-its-cause-is-gone` (its recorded tests, run alone) |
| `blocked-unchecked-before-the-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-newer-auto-save-file-defers-the-write` (its recorded tests, run alone) |
| `blocked-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-blocked-note-is-named-at-the-open` (its recorded tests, run alone) |
| `blocked-written-every-time` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-buffer-that-will-not-take-the-change-holds-its-note`, `sync-test-a-failed-write-moves-no-base` (its recorded tests, run alone) |
| `blocked-never-dropped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-dropped-only-under-the-lock`, `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-newer-auto-save-file-defers-the-write` (its recorded tests, run alone) |
| `blocked-kept-without-the-lock` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-dropped-only-under-the-lock`, `sync-test-a-block-is-kept-only-under-the-lock` (its recorded tests, run alone) |
| `blocked-dropped-without-the-lock` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-dropped-only-under-the-lock` (its recorded tests, run alone) |
| `acknowledgement-keeps-the-block` | `techo-sync.el` | killed | shell-ert: `sync-test-an-acknowledged-write-drops-a-block` (its recorded tests, run alone) |
| `blocked-not-named-at-the-open` | `techo-sync.el` | killed | shell-ert: `sync-test-a-blocked-note-is-named-at-the-open` (its recorded tests, run alone) |
| `blocked-words-without-the-reason` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-blocked-note-is-named-at-the-open` (its recorded tests, run alone) |
| `auto-save-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-newer-auto-save-file-defers-the-write`, `sync-test-a-newer-auto-save-file-holds-only-its-note` (its recorded tests, run alone) |
| `auto-save-told-before-the-block` | `techo-sync.el` | killed | shell-ert: `sync-test-a-newer-auto-save-file-defers-the-write` (its recorded tests, run alone) |
| `auto-save-kept-as-a-block` | `techo-sync.el` | killed | shell-ert: `sync-test-a-newer-auto-save-file-defers-the-write`, `sync-test-a-newer-auto-save-file-holds-only-its-note` (its recorded tests, run alone) |
| `create-budget-spent-late` | `techo-sync.el` | killed | shell-ert: `create-trace-test-dispatch-facts`, `create-trace-test-states`, `sync-test-a-create-answer-not-techos-is-a-fault` (its recorded tests, run alone) |
| `create-being-sent-never-spent` | `techo-sync.el` | killed | shell-ert: `create-trace-test-dispatch-facts`, `create-trace-test-states`, `sync-test-a-create-answer-not-techos-is-a-fault` (its recorded tests, run alone) |
| `create-stall-said-as-a-spent-budget` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-answer-not-techos-is-a-fault`, `sync-test-a-create-with-no-answer-stalls-at-the-budget` (its recorded tests, run alone) |
| `create-stall-unanswered-after-answered-reads` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-refused-at-its-budget-stalls`, `sync-test-a-held-create-goes-again-with-the-new-mark`, `sync-test-a-save-in-the-hold-is-kept-and-sent-after-it` (its recorded tests, run alone) |
| `create-stall-count-off-by-one` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-answer-not-techos-is-a-fault`, `sync-test-a-create-with-no-answer-stalls-at-the-budget` (its recorded tests, run alone) |
| `create-backoff-uncounted` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-resent-waits-longer-each-time` (its recorded tests, run alone) |
| `sync-requests-log-unbounded` | `techo-sync.el` | killed | shell-ert: `sync-test-the-logs-are-bounded` (its recorded tests, run alone) |
| `trace-first-mark-not-new` | `techo-sync.el` | killed | shell-ert: `sync-test-the-syncs-facts-come-from-the-record-and-the-answer` (its recorded tests, run alone) |
| `trace-first-mark-by-the-marks-left` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-412-review-that-missed-a-restore-is-not-resolved` (its recorded tests, run alone) |
| `trace-sync-budget-counts-rounds` | `techo-sync.el` | killed | shell-ert: `sync-test-the-sync-stalls-after-four-reads-with-no-mark`, `sync-test-the-syncs-dispatch-facts-come-from-its-count`, `sync-trace-test-dispatch-facts` (its recorded tests, run alone) |
| `trace-sync-round-not-counted` | `techo-sync.el` | killed | shell-ert: `sync-trace-test-values` (its recorded tests, run alone) |
| `trace-left-forgets-the-old-marks` | `techo-sync.el` | killed | shell-ert: `sync-test-a-second-restore-in-the-hold-holds-it-again`, `sync-test-the-syncs-facts-come-from-the-record-and-the-answer`, `sync-trace-test-values` (its recorded tests, run alone) |
| `trace-unanswered-stall-read-as-due` | `techo-sync.el` | killed | shell-ert: `sync-test-resuming-a-stalled-sync-keeps-a-held-notes-stop`, `sync-test-the-sync-stalls-after-four-reads-with-no-mark`, `sync-trace-test-states` (its recorded tests, run alone) |
| `trace-create-held-forgotten` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-dispatch-facts`, `create-trace-test-other-facts` (its recorded tests, run alone) |
| `trace-create-refused-differs-never` | `techo-sync.el` | killed | shell-ert: `create-trace-test-other-facts`, `create-trace-test-states` (its recorded tests, run alone) |
| `trace-create-stage-fact-from-the-state` | `techo-sync.el` | killed | shell-ert: `create-trace-test-other-facts`, `create-trace-test-states`, `sync-test-a-5xx-in-the-hold-reads-the-node-again` (its recorded tests, run alone) |
| `trace-create-budget-left-one-late` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-dispatch-facts`, `create-trace-test-other-facts` (its recorded tests, run alone) |
| `trace-503-may-have-applied` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `sync-test-a-create-refused-at-its-budget-stalls`, `sync-test-a-wait-does-not-outlive-its-state` (its recorded tests, run alone) |
| `trace-create-mark-none-without-a-restore` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-states`, `sync-test-a-401-ends-the-key-for-good` (its recorded tests, run alone) |
| `trace-create-no-node-for-any-head` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-states`, `sync-test-a-held-write-the-backup-kept-stops-truthfully` (its recorded tests, run alone) |
| `trace-create-own-without-a-frozen-create` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-states` (its recorded tests, run alone) |
| `trace-create-other-open-always` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-states` (its recorded tests, run alone) |
| `trace-create-count-kept-at-a-quiet-step` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-412-review-ends-at-a-restore` (its recorded tests, run alone) |
| `trace-create-ids-forgotten` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-effects-write-their-fields` (its recorded tests, run alone) |
| `trace-create-frozen-from-the-context` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-401-to-the-syncs-read-stalls-it` (its recorded tests, run alone) |
| `trace-create-final-412-outcome-unnamed` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-412-reads-the-head` (its recorded tests, run alone) |
| `trace-create-tag-ack-stored-as-raw` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore` (its recorded tests, run alone) |
| `trace-create-stall-stage-always-creating` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-5xx-in-the-hold-reads-the-node-again` (its recorded tests, run alone) |
| `trace-create-404-head-unwritten` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-5xx-in-the-hold-reads-the-node-again` (its recorded tests, run alone) |
| `trace-create-purged-landing-head-none` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values` (its recorded tests, run alone) |
| `trace-create-refusal-code-is-the-status` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `upload-trace-test-step-records` (its recorded tests, run alone) |
| `trace-create-replay-base-without-the-body` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `upload-trace-test-step-records` (its recorded tests, run alone) |
| `trace-create-unmarked-for-a-marked-412` | `techo-sync.el` | killed | shell-ert: `create-trace-test-unmarked`, `upload-trace-test-unmarked` (its recorded tests, run alone) |
| `trace-create-decide-never-reached` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-facts`, `create-trace-test-dispatch-facts`, `create-trace-test-other-facts` (its recorded tests, run alone) |
| `trace-create-set-aside-by-the-sync-alone` | `techo-sync.el` | killed | shell-ert: `create-trace-test-set-aside`, `sync-test-a-reorder-after-a-restore-learnt-at-rest`, `sync-test-a-restore-learnt-while-looking-holds-the-request` (its recorded tests, run alone) |
| `trace-create-held-unknown-outcome-unnamed` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `upload-trace-test-step-records` (its recorded tests, run alone) |
| `trace-create-node-without-its-state` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `feed-trace-test-actions` (its recorded tests, run alone) |
| `trace-upload-held-forgotten` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-base-read-before-the-sync-is-held-at-its-refusal` (its recorded tests, run alone) |
| `trace-upload-refused-differs-on-the-old-save` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-given-up-requests-record-goes-with-its-id`, `sync-test-a-given-up-write-found-landed-stops-saying-so` (its recorded tests, run alone) |
| `trace-upload-ack-kept-never` | `techo-sync.el` | killed | shell-ert: `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-reorder-after-a-restore-learnt-at-rest`, `sync-test-a-reorder-keeps-a-puts-acknowledgment` (its recorded tests, run alone) |
| `trace-upload-recover-frozen-never` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-read-lost-is-read-again`, `sync-test-a-head-read-with-no-body-stops-saying-so`, `sync-test-a-held-write-the-backup-kept-stops-truthfully` (its recorded tests, run alone) |
| `trace-upload-recover-settle-dropped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-is-asked-again-within-the-budget`, `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-a-resume-in-the-hold-reads-the-node-again` (its recorded tests, run alone) |
| `trace-upload-recover-budget-ignored` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-dispatch-facts`, `upload-trace-test-states` (its recorded tests, run alone) |
| `trace-upload-resume-settles-on-the-old-count` | `techo-sync.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-lookup-unanswered-is-asked-again-within-the-budget`, `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so` (its recorded tests, run alone) |
| `trace-upload-restore-budget-ignored` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-other-facts`, `upload-trace-test-states`, `upload-trace-test-step-records` (its recorded tests, run alone) |
| `trace-upload-live-in-any-state` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts`, `upload-trace-test-states` (its recorded tests, run alone) |
| `trace-upload-200-to-a-put-unnamed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-blocked-undo-changes-nothing` (its recorded tests, run alone) |
| `trace-upload-unmarked-for-a-stale-base` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-unmarked` (its recorded tests, run alone) |
| `trace-upload-own-write-of-any-outcome` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts`, `upload-trace-test-states` (its recorded tests, run alone) |
| `trace-upload-acknowledged-by-the-frozen-request` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts` (its recorded tests, run alone) |
| `trace-upload-replay-version-at-any-revision` | `techo-sync.el` | killed | shell-ert: `sync-test-own-replay-past-its-revision-at-the-budget-is-spent`, `upload-trace-test-answer-facts`, `upload-trace-test-states` (its recorded tests, run alone) |
| `trace-upload-purged-never` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts`, `upload-trace-test-states` (its recorded tests, run alone) |
| `trace-upload-own-by-any-id` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts`, `upload-trace-test-dispatch-facts`, `upload-trace-test-other-facts` (its recorded tests, run alone) |
| `trace-upload-no-news-strictly-below` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts`, `upload-trace-test-states` (its recorded tests, run alone) |
| `trace-upload-at-revision-always` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts`, `upload-trace-test-states` (its recorded tests, run alone) |
| `trace-upload-refusal-cleared-by-its-id-alone` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts` (its recorded tests, run alone) |
| `trace-upload-at-rest-refusal-stands-never` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts` (its recorded tests, run alone) |
| `trace-upload-holds-attempt-always` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-decide-keeps-a-refusal-that-stands`, `upload-trace-test-answer-facts` (its recorded tests, run alone) |
| `trace-upload-settle-budget-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-s-last-fault-of-any-kind-says-not-looked-up`, `sync-test-a-lookup-stall-names-no-echo-of-the-put`, `sync-test-a-lookup-unanswered-is-asked-again-within-the-budget` (its recorded tests, run alone) |
| `trace-upload-settle-unknown-is-landed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-lookup-asks-the-given-up-ids-first` (its recorded tests, run alone) |
| `trace-upload-settle-held-open-never` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-base-read-before-the-sync-is-held-at-its-refusal` (its recorded tests, run alone) |
| `trace-upload-held-never-of-any-outcome` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-head-is-for-a-person`, `upload-trace-test-answer-facts`, `upload-trace-test-states` (its recorded tests, run alone) |
| `trace-upload-head-acknowledgment-unread` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts` (its recorded tests, run alone) |
| `trace-upload-fault-while-looking-unsettled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-lookup-s-last-fault-of-any-kind-says-not-looked-up`, `sync-test-a-lookup-stall-names-no-echo-of-the-put` (its recorded tests, run alone) |
| `trace-upload-asked-held-with-an-id-to-ask` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts`, `upload-trace-test-step-records` (its recorded tests, run alone) |
| `trace-upload-lookup-budget-ignored` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-answer-facts`, `upload-trace-test-states` (its recorded tests, run alone) |
| `trace-upload-not-so-far-id-kept` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-412-looks-up-the-id-given-up-before-it-merges` (its recorded tests, run alone) |
| `trace-upload-freeze-if-match-unread` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-to-the-syncs-read-stalls-it`, `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-412-reads-the-head` (its recorded tests, run alone) |
| `trace-upload-freeze-mark-is-the-synced` | `techo-sync.el` | killed | shell-ert: `sync-test-effects-write-their-fields`, `upload-trace-test-step-records`, `upload-trace-test-values` (its recorded tests, run alone) |
| `trace-upload-freeze-forgets-the-node-as-it-was` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-base-read-before-the-sync-is-held-at-its-refusal` (its recorded tests, run alone) |
| `trace-upload-generation-not-counted` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-step-records`, `upload-trace-test-values` (its recorded tests, run alone) |
| `trace-upload-title-saved-as-the-body` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-given-up-write-found-landed-stops-saying-so`, `sync-test-a-later-save-replaces` (its recorded tests, run alone) |
| `trace-upload-rule-5-base-unread` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-base-read-before-the-sync-is-held-at-its-refusal` (its recorded tests, run alone) |
| `trace-upload-found-at-revision-1` | `techo-sync.el` | killed | shell-ert: `sync-test-a-given-up-write-found-landed-stops-saying-so`, `sync-test-a-held-write-the-backup-kept-stops-truthfully`, `upload-trace-test-step-records` (its recorded tests, run alone) |
| `trace-upload-given-up-without-its-if-match` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-step-records`, `upload-trace-test-values` (its recorded tests, run alone) |
| `trace-upload-found-keeps-the-given-up` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `upload-trace-test-step-records` (its recorded tests, run alone) |
| `trace-upload-kept-forgets-the-earlier` | `techo-sync.el` | killed | shell-ert: `sync-test-a-given-up-requests-record-goes-with-its-id`, `upload-trace-test-step-records`, `upload-trace-test-values` (its recorded tests, run alone) |
| `trace-upload-refused-without-its-id` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-step-records`, `upload-trace-test-values` (its recorded tests, run alone) |
| `trace-upload-stall-stage-of-a-lookup` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-step-records`, `upload-trace-test-values` (its recorded tests, run alone) |
| `trace-upload-stall-stage-of-a-rule-1-read` | `techo-sync.el` | killed | shell-ert: `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-late-answer-in-the-hold-reads-the-node-again`, `sync-test-a-second-restore-in-the-hold-holds-it-again` (its recorded tests, run alone) |
| `trace-upload-hold-never-released` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-412-review-ends-at-a-restore` (its recorded tests, run alone) |
| `trace-upload-attempt-never-cleared` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-whose-read-confirms-it-is-gone-no-more`, `sync-test-a-later-save-replaces`, `sync-test-a-note-as-it-was-is-confirmed-and-sends-the-new-mark` (its recorded tests, run alone) |
| `trace-upload-head-never-cleared` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-restore-learnt-while-looking-holds-the-request` (its recorded tests, run alone) |
| `trace-upload-landing-never-in-doubt` | `techo-sync.el` | killed | shell-ert: `create-trace-test-step-records`, `create-trace-test-values`, `sync-test-a-create-answer-not-techos-is-a-fault` (its recorded tests, run alone) |
| `trace-upload-own-replay-past-r-outcome-unwritten` | `techo-sync.el` | killed | shell-ert: `create-trace-test-states`, `create-trace-test-step-records`, `create-trace-test-values` (its recorded tests, run alone) |
| `trace-upload-replay-past-r-budget-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-own-replay-past-its-revision-at-the-budget-is-spent` (its recorded tests, run alone) |
| `trace-upload-stall-stage-after-a-412` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-stall-resumes-with-the-heads-read` (its recorded tests, run alone) |
| `kept-outlives-its-id` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-given-up-requests-record-goes-with-its-id`, `upload-trace-test-step-records` (its recorded tests, run alone) |
| `reorder-drops-the-acknowledgment` | `techo-sync.el` | killed | shell-ert: `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-reorder-after-a-restore-learnt-at-rest`, `sync-test-a-reorder-keeps-a-puts-acknowledgment` (its recorded tests, run alone) |
| `reorder-keeps-the-acknowledgment-without-ack-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-tag-save-keeps-the-acknowledgment-only-if-kept` (its recorded tests, run alone) |
| `reorder-while-a-put-is-out-row-drops-the-acknowledgment` | `techo-machine.el` | killed | shell-ert: `sync-test-a-reorder-while-a-put-is-out`, `upload-trace-test-step-records` (its recorded tests, run alone) |
| `reorder-while-held-reading-the-node-row-removed` | `techo-machine.el` | killed | shell-ert: `sync-test-a-reorder-while-held-reading-the-node`, `upload-trace-test-states` (its recorded tests, run alone) |
| `reorder-while-held-looking-row-drops-the-acknowledgment` | `techo-machine.el` | killed | shell-ert: `sync-test-a-reorder-while-held-looking`, `upload-trace-test-step-records` (its recorded tests, run alone) |
| `reorder-while-refused-row-leaves-refused` | `techo-machine.el` | killed | shell-ert: `sync-test-a-reorder-while-refused`, `upload-trace-test-states` (its recorded tests, run alone) |
| `reorder-at-rest-row-removed` | `techo-machine.el` | killed | shell-ert: `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-reorder-after-a-restore-learnt-at-rest`, `sync-test-a-reorder-keeps-a-puts-acknowledgment` (its recorded tests, run alone) |
| `reorder-at-rest-row-drops-the-acknowledgment` | `techo-machine.el` | killed | shell-ert: `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-reorder-after-a-restore-learnt-at-rest`, `sync-test-a-reorder-keeps-a-puts-acknowledgment` (its recorded tests, run alone) |
| `behind-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-blocked-write-holds-its-note-before-the-read` (its recorded tests, run alone) |
| `behind-stops-the-feed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-blocked-write-holds-its-note-before-the-read` (its recorded tests, run alone) |
| `behind-item-stops-the-feed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-local-edit-holds-only-its-note`, `sync-test-a-note-falls-behind-at-its-nodes-revision`, `sync-test-a-note-in-two-files-holds-only-itself` (its recorded tests, run alone) |
| `behind-before-the-read-ends-the-page` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-blocked-write-holds-its-note-before-the-read`, `sync-test-a-blocked-write-holds-only-its-note` (its recorded tests, run alone) |
| `behind-read-does-not-go-on` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-blocked-write-holds-only-its-note`, `sync-test-a-buffer-unlike-its-file-holds-its-note` (its recorded tests, run alone) |
| `behind-revision-not-the-highest` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-behind-is-settled-by-its-base`, `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged`, `sync-test-a-stopped-note-to-settle-is-read-once-resumed` (its recorded tests, run alone) |
| `behind-failed-read-forgets-its-revision` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-node-read-holds-only-its-note` (its recorded tests, run alone) |
| `behind-kept-without-the-lock` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-is-kept-behind-or-gone-only-under-the-lock` (its recorded tests, run alone) |
| `behind-written-every-time` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-kept-till-its-cause-is-gone` (its recorded tests, run alone) |
| `behind-told-every-time` | `techo-sync.el` | killed | shell-ert: `sync-test-a-catch-up-that-fails-holds-only-its-note` (its recorded tests, run alone) |
| `behind-words-not-said` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-modified-buffer-holds-only-its-note`, `sync-test-a-note-the-restore-changed-with-an-edit-is-in-review` (its recorded tests, run alone) |
| `catch-up-never-judged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-catch-up-read-a-down-server-fails-still-asks-the-page` (its recorded tests, run alone) |
| `catch-up-not-judged-first` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-catch-up-that-fails-holds-only-its-note`, `sync-test-a-deleted-node-marks-its-note-gone` (its recorded tests, run alone) |
| `catch-up-never-read` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-a-block-is-kept-till-its-cause-is-gone` (its recorded tests, run alone) |
| `catch-up-reads-a-note-no-longer-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-no-longer-behind-at-its-turn-is-not-read`, `sync-test-a-poll-during-a-catch-up-read-reads-the-note-once` (its recorded tests, run alone) |
| `catch-up-dropped-by-a-kept-poll` | `techo-sync.el` | killed | shell-ert: `sync-test-a-poll-kept-during-a-page-catches-up-before-its-page` (its recorded tests, run alone) |
| `catch-up-read-without-its-generation` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-catch-up-that-fails-holds-only-its-note`, `sync-test-a-command-under-way-holds-a-note-open-in-a-buffer` (its recorded tests, run alone) |
| `behind-never-settled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-catch-up-read-a-down-server-fails-still-asks-the-page`, `sync-test-a-catch-up-that-fails-holds-only-its-note` (its recorded tests, run alone) |
| `behind-settled-only-past-the-revision` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-catch-up-that-fails-holds-only-its-note`, `sync-test-a-command-under-way-holds-a-note-open-in-a-buffer` (its recorded tests, run alone) |
| `behind-not-settled-by-an-acknowledgement` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-catch-up-read-a-down-server-fails-still-asks-the-page`, `sync-test-a-catch-up-that-fails-holds-only-its-note` (its recorded tests, run alone) |
| `behind-not-settled-by-a-step` | `techo-sync.el` | killed | shell-ert: `sync-test-a-notes-own-write-settles-behind-once-caught-up` (its recorded tests, run alone) |
| `behind-not-carried-at-the-hand-off` | `techo-sync.el` | killed | shell-ert: `sync-test-a-notes-own-write-settles-behind-once-caught-up` (its recorded tests, run alone) |
| `gone-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-a-gone-note-whose-node-shows-alive-comes-back` (its recorded tests, run alone) |
| `gone-kept-without-the-lock` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-is-kept-behind-or-gone-only-under-the-lock` (its recorded tests, run alone) |
| `gone-still-tried` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-note-behind-is-settled-by-its-base` (its recorded tests, run alone) |
| `gone-given-its-items` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `feed-trace-test-differs-by-design`, `sync-test-a-gone-note-back-is-taken-as-no-longer-gone` (its recorded tests, run alone) |
| `deleted-node-stops-the-feed` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-gone-note-is-not-undone-nor-taken` (its recorded tests, run alone) |
| `read-404-not-gone` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-whose-node-shows-alive-comes-back`, `sync-test-a-note-whose-read-answers-404-is-gone-and-settled`, `sync-test-a-read-answering-404-marks-its-note-gone` (its recorded tests, run alone) |
| `link-not-passed-over` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-back-is-taken-as-no-longer-gone`, `sync-test-link-items-are-passed-over`, `sync-test-what-the-feed-does-with-an-item` (its recorded tests, run alone) |
| `unlink-not-passed-over` | `techo-sync.el` | killed | shell-ert: `sync-test-link-items-are-passed-over`, `sync-test-what-the-feed-does-with-an-item` (its recorded tests, run alone) |
| `feed-unknown-op-passed-over` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-an-op-the-guide-does-not-list-is-the-node-changed` (its recorded tests, run alone) |
| `feed-unknown-op-held-back` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-an-op-the-guide-does-not-list-is-the-node-changed` (its recorded tests, run alone) |
| `feed-held-by-the-item-revision` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `sync-test-what-the-feed-does-with-an-item` (its recorded tests, run alone) |
| `feed-null-node-judged-after-link` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions` (its recorded tests, run alone) |
| `feed-no-snapshot-not-read` | `techo-sync.el` | killed | shell-ert: `sync-test-a-node-that-shows-no-snapshot-is-read`, `sync-test-what-the-feed-does-with-an-item` (its recorded tests, run alone) |
| `feed-snapshot-unchecked` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-refusals`, `sync-test-an-item-whose-node-contradicts-itself-is-refused` (its recorded tests, run alone) |
| `feed-node-older-than-its-item-taken` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-refusals`, `sync-test-an-item-whose-node-contradicts-itself-is-refused` (its recorded tests, run alone) |
| `feed-empty-page-below-latest-taken` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-refusals`, `sync-test-an-empty-page-below-its-latest-is-refused` (its recorded tests, run alone) |
| `feed-empty-page-at-an-unknown-seq-refused` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-an-empty-page-below-its-latest-is-refused` (its recorded tests, run alone) |
| `feed-empty-page-takes-its-cursor` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-kept`, `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-page-gives-the-position-to-keep` (its recorded tests, run alone) |
| `feed-kept-seq-not-the-last` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-kept`, `sync-test-a-blocked-write-holds-only-its-note`, `sync-test-a-buffer-unlike-its-file-holds-its-note` (its recorded tests, run alone) |
| `feed-done-writes-the-pages-cursor` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-an-empty-page-leaves-the-stored-cursor` (its recorded tests, run alone) |
| `feed-item-without-a-node-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-an-item-with-no-node-object-is-refused` (its recorded tests, run alone) |
| `feed-gone-note-told-again` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `feed-trace-test-differs-by-design`, `sync-test-what-the-feed-does-with-an-item` (its recorded tests, run alone) |
| `gone-never-lifted` | `techo-sync.el` | killed | shell-ert: `feed-trace-test-actions`, `sync-test-a-gone-note-back-is-taken-as-no-longer-gone`, `sync-test-a-gone-note-whose-node-shows-alive-comes-back` (its recorded tests, run alone) |
| `gone-lift-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-back-is-taken-as-no-longer-gone`, `sync-test-a-gone-note-whose-node-shows-alive-comes-back` (its recorded tests, run alone) |
| `gone-lifted-without-the-lock` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-is-kept-behind-or-gone-only-under-the-lock` (its recorded tests, run alone) |
| `tried-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-behind-is-settled-by-its-base`, `sync-test-a-poll-during-a-catch-up-read-reads-the-note-once`, `sync-test-a-value-org-cannot-hold-is-read-once-per-revision` (its recorded tests, run alone) |
| `tried-ignored-by-the-judge` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore` (its recorded tests, run alone) |
| `judge-error-stops-the-feed` | `techo-sync.el` | killed | shell-ert: `sync-test-an-error-judging-a-note-holds-only-that-note` (its recorded tests, run alone) |
| `unreadable-file-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-an-unreadable-file-holds-only-its-note` (its recorded tests, run alone) |
| `read-5xx-falls-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-catch-up-read-a-down-server-fails-still-asks-the-page`, `sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed` (its recorded tests, run alone) |
| `read-401-falls-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed` (its recorded tests, run alone) |
| `read-429-falls-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed` (its recorded tests, run alone) |
| `read-without-an-answer-falls-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed`, `sync-test-a-note-whose-read-is-unanswered-is-read-at-the-next-poll` (its recorded tests, run alone) |
| `read-pause-commits-the-cursor` | `techo-sync.el` | killed | shell-ert: `sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed` (its recorded tests, run alone) |
| `late-hold-unchecked-before-the-read` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-copied-after-it-was-judged-is-not-read` (its recorded tests, run alone) |
| `late-hold-keeps-a-settled-conflict` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-copied-after-it-was-judged-is-not-read` (its recorded tests, run alone) |
| `late-hold-unchecked-at-the-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-stopped-or-copied-during-its-read-is-not-written` (its recorded tests, run alone) |
| `forgotten-read-stops-the-feed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-forgotten-while-its-read-is-out-is-passed-over` (its recorded tests, run alone) |
| `judge-ignores-the-notes-hold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-note-behind-is-told-at-the-poll-and-not-read` (its recorded tests, run alone) |
| `judge-keeps-a-settled-conflict` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-whose-copy-is-gone-catches-up-at-the-poll` (its recorded tests, run alone) |
| `catch-up-writes-an-archived-note` | `techo-sync.el` | killed | shell-ert: `sync-test-a-poll-during-a-catch-up-read-reads-the-note-once`, `sync-test-an-archived-note-is-read-once-per-revision` (its recorded tests, run alone) |
| `catch-up-unanswered-pauses` | `techo-sync.el` | killed | shell-ert: `sync-test-a-catch-up-read-a-down-server-fails-still-asks-the-page`, `sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed`, `sync-test-a-note-whose-read-is-unanswered-is-read-at-the-next-poll` (its recorded tests, run alone) |
| `catch-up-unanswered-keeps-the-rest` | `techo-sync.el` | killed | shell-ert: `sync-test-a-catch-up-read-a-down-server-fails-still-asks-the-page` (its recorded tests, run alone) |
| `catch-up-401-not-a-pause` | `techo-sync.el` | killed | shell-ert: `sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed` (its recorded tests, run alone) |
| `conflict-settled-without-the-lock` | `techo-sync.el` | killed | shell-ert: `sync-test-a-conflict-is-settled-only-under-the-lock` (its recorded tests, run alone) |
| `catch-up-reads-a-note-a-read-just-tried` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore` (its recorded tests, run alone) |
| `judge-swallows-not-open` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lock-lost-while-a-poll-judges-ends-the-session` (its recorded tests, run alone) |
| `back-taken-as-gone` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-back-is-taken-as-no-longer-gone` (its recorded tests, run alone) |
| `behind-at-the-items-revision` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-falls-behind-at-its-nodes-revision` (its recorded tests, run alone) |
| `start-again-410-stops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-a-cursor-latest-just-gave-that-expires-stops-the-feed`, `sync-test-a-latest-with-no-cursor-ends-the-feeds-turn` (its recorded tests, run alone) |
| `start-again-cursor-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-a-cursor-latest-just-gave-that-expires-stops-the-feed` (its recorded tests, run alone) |
| `start-again-behind-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-starting-again-marks-each-note-at-rest-to-settle` (its recorded tests, run alone) |
| `start-again-gone-unsettled` | `techo-sync.el` | killed | shell-ert: `sync-test-starting-again-marks-each-note-at-rest-to-settle` (its recorded tests, run alone) |
| `start-again-attempt-settled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-late-answer-in-the-hold-reads-the-node-again` (its recorded tests, run alone) |
| `restore-learned-no-start-again` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-gone-note-whose-read-confirms-it-is-gone-no-more` (its recorded tests, run alone) |
| `latest-after-reads` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-whose-read-confirms-it-is-gone-no-more`, `sync-test-a-latest-with-no-cursor-ends-the-feeds-turn`, `sync-test-a-note-as-it-was-is-confirmed-and-sends-the-new-mark` (its recorded tests, run alone) |
| `latest-unmarked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-s-review-ends-at-another-restore`, `sync-test-a-restore-shown-by-latest-starts-again-once-more`, `sync-test-a-wait-does-not-outlive-its-state` (its recorded tests, run alone) |
| `settle-revision-only` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-whose-take-is-held-reviews-an-edit-at-its-next-read`, `sync-test-keep-mine-after-a-later-restore-waits-for-its-read`, `sync-test-keep-mine-cut-after-its-commit-sends-at-the-next-session` (its recorded tests, run alone) |
| `settle-confirm-keeps-old-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-gone-note-whose-read-confirms-it-is-gone-no-more` (its recorded tests, run alone) |
| `settle-edit-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-note-to-settle-is-read-and-in-review`, `sync-test-a-review-keeps-the-version-it-was-decided-on`, `sync-test-what-a-read-settles-after-starting-again` (its recorded tests, run alone) |
| `settle-item-held` | `techo-sync.el` | killed | shell-ert: `sync-test-an-item-of-a-note-to-settle-is-read-again` (its recorded tests, run alone) |
| `review-dispatches` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-a-note-the-restore-changed-with-an-edit-is-in-review`, `sync-test-a-note-whose-take-is-held-reviews-an-edit-at-its-next-read` (its recorded tests, run alone) |
| `review-resume-clears` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-a-note-the-restore-changed-with-an-edit-is-in-review`, `sync-test-a-stopped-note-in-review-is-resumed-then-resolved` (its recorded tests, run alone) |
| `recovery-clears-settle` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged`, `sync-test-a-write-cut-across-a-start-again-keeps-the-note-to-settle`, `sync-test-a-write-cut-before-its-acknowledgement-is-acknowledged-at-open` (its recorded tests, run alone) |
| `restart-loop-unguarded` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cursor-latest-just-gave-that-expires-stops-the-feed`, `sync-test-the-loop-guard-stays-till-a-page-is-applied` (its recorded tests, run alone) |
| `settle-held-read-again` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-to-take-whose-write-is-held-is-read-again`, `sync-test-a-note-whose-take-is-held-reviews-an-edit-at-its-next-read` (its recorded tests, run alone) |
| `settle-apply-held-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-changed-since-takes-it-as-the-feed-would` (its recorded tests, run alone) |
| `settle-read-held-by-its-file` | `techo-sync.el` | killed | shell-ert: `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-note-changed-since-takes-it-as-the-feed-would`, `sync-test-a-note-the-restore-changed-with-an-edit-is-in-review` (its recorded tests, run alone) |
| `settle-404-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-whose-read-answers-404-is-gone-and-settled`, `sync-test-a-step-taken-while-waiting-ends-the-wait` (its recorded tests, run alone) |
| `settle-read-while-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged` (its recorded tests, run alone) |
| `recovery-old-mark-unsettled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-write-cut-before-its-acknowledgement-is-acknowledged-at-open`, `sync-test-a-write-recovered-under-an-old-mark-is-to-settle-again`, `sync-test-take-theirs-cut-ends-in-the-review-or-the-take` (its recorded tests, run alone) |
| `restart-guard-dropped-by-a-poll` | `techo-sync.el` | killed | shell-ert: `sync-test-the-loop-guard-stays-till-a-page-is-applied` (its recorded tests, run alone) |
| `restart-guard-dropped-at-its-stop` | `techo-sync.el` | killed | shell-ert: `sync-test-the-loop-guard-stays-till-a-page-is-applied` (its recorded tests, run alone) |
| `settle-dispatches` | `techo-sync.el` | killed | shell-ert: `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-note-to-settle-sends-its-edit-only-after-its-read`, `sync-test-a-note-whose-take-is-held-reviews-an-edit-at-its-next-read` (its recorded tests, run alone) |
| `settle-read-once-only` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-whose-take-is-held-reviews-an-edit-at-its-next-read` (its recorded tests, run alone) |
| `settle-not-read-at-a-poll` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-showing-a-new-mark-starts-again-once`, `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore` (its recorded tests, run alone) |
| `settle-read-held-as-any` | `techo-sync.el` | killed | shell-ert: `sync-test-a-body-and-a-reorder-in-one-save-after-a-restore`, `sync-test-a-note-to-settle-sends-its-edit-only-after-its-read`, `sync-test-a-note-to-settle-waits-for-its-write-to-be-acknowledged` (its recorded tests, run alone) |
| `settled-keeps-gone` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-whose-read-confirms-it-is-gone-no-more` (its recorded tests, run alone) |
| `latest-no-cursor-still-wanted` | `techo-sync.el` | killed | shell-ert: `sync-test-a-latest-with-no-cursor-ends-the-feeds-turn` (its recorded tests, run alone) |
| `settle-unmarked-confirmed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-settle-read-showing-no-mark-settles-nothing`, `sync-test-what-a-read-settles-after-starting-again` (its recorded tests, run alone) |
| `review-not-held-on-the-feed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-note-the-restore-changed-with-an-edit-is-in-review` (its recorded tests, run alone) |
| `store-record-not-replaced` | `techo-store.el` | killed | shell-ert: `sync-test-a-401-ends-the-key-for-good`, `sync-test-a-401-stalls-and-says-log-in`, `sync-test-a-401-to-the-syncs-read-stalls-it` (its recorded tests, run alone) |
| `store-fresh-sync-shared` | `techo-store.el` | killed | shell-ert: `sync-test-the-store-keeps-one-sync-record`, `sync-test-the-syncs-facts-come-from-the-record-and-the-answer` (its recorded tests, run alone) |
| `answer-not-techos-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-413-without-the-echo-stops-the-note`, `sync-test-a-create-answer-not-techos-is-a-fault`, `sync-test-a-lookup-stall-names-no-echo-of-the-put` (its recorded tests, run alone) |
| `answer-not-techos-401-a-fault` | `techo-sync.el` | killed | shell-ert: `create-trace-test-answer-events`, `sync-test-a-401-stalls-and-says-log-in`, `sync-test-an-echo-on-a-401-is-read-for-nothing` (its recorded tests, run alone) |
| `lookup-plain-404-taken-as-gone` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-s-last-fault-of-any-kind-says-not-looked-up`, `sync-test-a-lookup-unanswered-is-asked-again-within-the-budget`, `sync-test-a-lookups-plain-404-is-a-fault` (its recorded tests, run alone) |
| `answer-not-techos-not-in-doubt` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-answer-not-techos-is-a-fault`, `sync-test-an-answer-not-techos-may-have-applied` (its recorded tests, run alone) |
| `answer-not-techos-read-in-doubt` | `techo-sync.el` | killed | shell-ert: `sync-test-an-answer-not-techos-may-have-applied` (its recorded tests, run alone) |
| `fresh-sync-not-due` | `techo-store.el` | killed | shell-ert: `sync-test-facts-of-a-dispatch`, `sync-test-the-syncs-facts-come-from-the-record-and-the-answer` (its recorded tests, run alone) |
| `create-dispatch-while-syncing` | `techo-sync.el` | killed | shell-ert: `sync-test-facts-of-a-dispatch`, `sync-test-mark-facts-of-a-note` (its recorded tests, run alone) |
| `given-up-unknown-taken-as-settled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-lookup-asks-the-given-up-ids-first`, `sync-test-unknown-request-drops-a-given-up-id` (its recorded tests, run alone) |
| `unknown-request-head-forgotten` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-hold-s-review-says-a-change-of-life` (its recorded tests, run alone) |
| `unmarked-put-sent` | `techo-sync.el` | killed | shell-ert: `sync-test-no-put-goes-without-a-mark` (its recorded tests, run alone) |
| `unmarked-create-sent` | `techo-sync.el` | killed | shell-ert: `sync-test-no-create-goes-without-a-mark` (its recorded tests, run alone) |
| `unmarked-write-owed-anyway` | `techo-sync.el` | killed | shell-ert: `sync-test-no-create-goes-without-a-mark`, `sync-test-no-put-goes-without-a-mark` (its recorded tests, run alone) |
| `unechoed-413-a-fault` | `techo-sync.el` | killed | shell-ert: `sync-test-a-413-without-the-echo-stops-the-note`, `sync-test-answers-become-events` (its recorded tests, run alone) |
| `unechoed-413-stops-unnamed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-413-without-the-echo-stops-the-note` (its recorded tests, run alone) |
| `unechoed-not-counted` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-answer-not-techos-is-a-fault`, `sync-test-a-lookup-stall-names-no-echo-of-the-put` (its recorded tests, run alone) |
| `unechoed-counts-5xx` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-refused-at-its-budget-stalls`, `sync-test-a-held-create-goes-again-with-the-new-mark`, `sync-test-a-save-in-the-hold-is-kept-and-sent-after-it` (its recorded tests, run alone) |
| `unechoed-count-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-answer-not-techos-is-a-fault` (its recorded tests, run alone) |
| `unechoed-said-as-no-answer` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-answer-not-techos-is-a-fault` (its recorded tests, run alone) |
| `buffer-none-judged` | `techo-sync.el` | killed | shell-ert: `sync-test-buffer-problem-busy`, `sync-test-buffer-problem-none-or-one-clean` (its recorded tests, run alone) |
| `buffer-modified-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-edited-before-its-change-holds-its-note`, `sync-test-a-catch-up-that-fails-holds-only-its-note`, `sync-test-a-held-note-behind-is-told-at-the-poll-and-not-read` (its recorded tests, run alone) |
| `buffer-renamed-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-buffer-problem-renamed` (its recorded tests, run alone) |
| `buffer-two-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-buffer-problem-two-buffers`, `sync-test-two-buffers-hold-their-note` (its recorded tests, run alone) |
| `buffer-read-only-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-read-only-buffer-holds-its-note`, `sync-test-buffer-problem-read-only` (its recorded tests, run alone) |
| `buffer-stale-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-unlike-its-file-holds-its-note`, `sync-test-buffer-problem-text-not-the-files` (its recorded tests, run alone) |
| `buffer-text-by-identity` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-edited-before-its-change-holds-its-note`, `sync-test-a-buffer-that-will-not-take-the-change-holds-its-note`, `sync-test-a-command-under-way-holds-a-note-open-in-a-buffer` (its recorded tests, run alone) |
| `buffer-unibyte-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-literal-buffer-holds-its-note`, `sync-test-buffer-problem-not-text` (its recorded tests, run alone) |
| `buffer-busy-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-under-way-holds-a-note-open-in-a-buffer`, `sync-test-a-command-under-way-holds-the-merge`, `sync-test-an-open-buffer-takes-the-undo` (its recorded tests, run alone) |
| `buffer-busy-command-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-under-way-holds-a-note-open-in-a-buffer`, `sync-test-a-command-under-way-holds-the-merge`, `sync-test-an-open-buffer-takes-the-undo` (its recorded tests, run alone) |
| `refresh-skipped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-that-will-not-take-the-change-holds-its-note`, `sync-test-a-command-under-way-holds-a-note-open-in-a-buffer`, `sync-test-a-failed-sync-still-refreshes-the-buffer` (its recorded tests, run alone) |
| `refresh-not-judged-again` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-edited-before-its-change-holds-its-note`, `sync-test-a-command-under-way-holds-a-note-open-in-a-buffer`, `sync-test-take-theirs-inside-another-command-is-held` (its recorded tests, run alone) |
| `refresh-refusal-not-held` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-that-will-not-take-the-change-holds-its-note` (its recorded tests, run alone) |
| `refresh-accepted-before-the-write` | `techo-note.el` | killed | shell-ert: `sync-test-a-failed-write-leaves-the-buffer-as-it-was` (its recorded tests, run alone) |
| `refresh-refusal-not-cancelled` | `techo-note.el` | killed | shell-ert: `sync-test-a-buffer-that-will-not-take-the-change-holds-its-note`, `sync-test-a-failed-write-leaves-the-buffer-as-it-was` (its recorded tests, run alone) |
| `refresh-equality-unchecked` | `techo-note.el` | killed | shell-ert: `sync-test-a-buffer-that-will-not-take-the-change-holds-its-note` (its recorded tests, run alone) |
| `refresh-skipped-on-failed-sync` | `techo-note.el` | killed | shell-ert: `sync-test-a-failed-sync-still-refreshes-the-buffer` (its recorded tests, run alone) |
| `refresh-by-erase-insert` | `techo-note.el` | killed | shell-ert: `note-test-refresh-keeps-point-and-narrowing`, `sync-test-an-open-unmodified-buffer-takes-the-remote-change` (its recorded tests, run alone) |
| `refresh-from-the-first-difference` | `techo-note.el` | killed | shell-ert: `note-test-refresh-keeps-the-mark-and-the-folds` (its recorded tests, run alone) |
| `refresh-keeps-undo` | `techo-note.el` | killed | shell-ert: `note-test-refresh-is-no-undo-step`, `sync-test-a-command-under-way-holds-a-note-open-in-a-buffer`, `sync-test-a-failed-sync-still-refreshes-the-buffer` (its recorded tests, run alone) |
| `refresh-modtime-unset` | `techo-note.el` | killed | shell-ert: `note-test-refresh-marks-the-buffer-saved`, `sync-test-a-command-under-way-holds-a-note-open-in-a-buffer`, `sync-test-a-failed-sync-still-refreshes-the-buffer` (its recorded tests, run alone) |
| `refresh-modtime-from-a-stat` | `techo-note.el` | killed | shell-ert: `note-test-refresh-marks-the-buffer-saved` (its recorded tests, run alone) |
| `refresh-number-unset` | `techo-note.el` | killed | shell-ert: `note-test-refresh-marks-the-buffer-saved` (its recorded tests, run alone) |
| `refresh-coding-kept` | `techo-note.el` | killed | shell-ert: `note-test-refresh-marks-the-buffer-saved` (its recorded tests, run alone) |
| `refresh-saved-size-kept` | `techo-note.el` | killed | shell-ert: `note-test-refresh-marks-the-buffer-saved` (its recorded tests, run alone) |
| `refresh-left-modified` | `techo-note.el` | killed | shell-ert: `note-test-refresh-marks-the-buffer-saved`, `sync-test-a-command-under-way-holds-a-note-open-in-a-buffer`, `sync-test-a-failed-sync-still-refreshes-the-buffer` (its recorded tests, run alone) |
| `note-buffers-look-at-remote` | `techo-note.el` | killed | shell-ert: `note-test-never-looks-at-a-remote-buffer` (its recorded tests, run alone) |
| `note-buffers-quoted-name-missed` | `techo-note.el` | killed | shell-ert: `sync-test-a-quoted-buffer-of-a-gone-file-holds-the-undo` (its recorded tests, run alone) |
| `note-buffers-by-number-only` | `techo-note.el` | killed | shell-ert: `sync-test-a-quoted-buffer-of-a-gone-file-holds-the-undo` (its recorded tests, run alone) |
| `buffer-quoted-name-read-as-another` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-under-a-quoted-name-takes-the-remote-change` (its recorded tests, run alone) |
| `refresh-takes-a-lock-file` | `techo-note.el` | killed | shell-ert: `note-test-refresh-takes-no-lock-file` (its recorded tests, run alone) |
| `note-write-reentry-unguarded` | `techo-note.el` | killed | shell-ert: `note-test-a-write-inside-a-write-is-refused` (its recorded tests, run alone) |
| `refresh-saves-the-buffer` | `techo-note.el` | killed | shell-ert: `note-test-a-write-inside-a-write-is-refused`, `note-test-refresh-runs-no-save-hook-and-no-timer`, `sync-test-a-buffer-through-a-link-takes-the-remote-change` (its recorded tests, run alone) |
| `recovery-buffers-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-an-edited-buffer-through-a-link-holds-every-step`, `sync-test-recovery-checks-every-buffer-on-the-file`, `sync-test-recovery-keeps-the-intent-while-a-buffer-is-edited` (its recorded tests, run alone) |
| `recovery-first-buffer-only` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-checks-every-buffer-on-the-file` (its recorded tests, run alone) |
| `recovery-edited-buffer-acknowledged` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-buffer-problem-unsaved-edits`, `sync-test-recovery-keeps-the-intent-while-a-buffer-is-edited` (its recorded tests, run alone) |
| `recovery-stale-buffer-acknowledged` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-buffer-problem-other-text`, `sync-test-recovery-checks-every-buffer-on-the-file`, `sync-test-recovery-keeps-the-intent-while-a-buffer-is-stale` (its recorded tests, run alone) |
| `recovery-literal-buffer-told-to-revert` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-buffer-problem-a-buffer-to-close`, `sync-test-recovery-tells-to-close-a-literal-or-other-coded-buffer` (its recorded tests, run alone) |
| `recovery-other-coding-told-to-revert` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-buffer-problem-a-buffer-to-close`, `sync-test-recovery-tells-to-close-a-literal-or-other-coded-buffer` (its recorded tests, run alone) |
| `buffer-facts-coding-unread` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-tells-to-close-a-literal-or-other-coded-buffer` (its recorded tests, run alone) |
| `recovery-text-by-identity` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-still-refreshes-the-buffer`, `sync-test-recovery-buffer-problem-none-or-each-clean`, `sync-test-recovery-checks-every-buffer-on-the-file` (its recorded tests, run alone) |
| `recovery-judged-as-the-write` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-checks-every-buffer-on-the-file` (its recorded tests, run alone) |
| `recovery-holds-any-bytes` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-drops-a-changed-or-gone-file-though-a-buffer-is-stale` (its recorded tests, run alone) |
| `recovery-auto-save-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-recovery-keeps-the-intent-while-an-auto-save-file-is-newer` (its recorded tests, run alone) |
| `recovery-hold-words-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-undo-retired-leaves-no-word-of-its-buffer`, `sync-test-a-held-write-is-told-once-across-polls`, `sync-test-a-held-write-names-its-buffer-in-every-command` (its recorded tests, run alone) |
| `behind-hides-the-hold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-write-is-told-once-across-polls`, `sync-test-a-held-write-names-its-buffer-in-every-command` (its recorded tests, run alone) |
| `undo-hides-the-hold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-write-names-its-buffer-in-every-command` (its recorded tests, run alone) |
| `resume-hides-the-hold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-write-names-its-buffer-in-every-command` (its recorded tests, run alone) |
| `judge-behind-judges-a-held-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-write-is-told-once-across-polls`, `sync-test-recovery-keeps-the-intent-while-an-auto-save-file-is-newer` (its recorded tests, run alone) |
| `recovery-takes-other-bytes` | `techo-sync.el` | killed | shell-ert: `sync-test-a-dropped-merge-intent-says-the-merge`, `sync-test-a-save-from-a-held-buffer-merges-on-the-old-base`, `sync-test-a-write-cut-and-then-changed-is-dropped-at-open` (its recorded tests, run alone) |
| `review-keeps-no-node` | `techo-sync.el` | killed | shell-ert: `sync-test-a-review-keeps-the-version-it-was-decided-on` (its recorded tests, run alone) |
| `review-keeps-no-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolved-note-starts-again-as-any-note`, `sync-test-a-review-keeps-the-version-it-was-decided-on`, `sync-test-a-stopped-note-in-review-is-resumed-then-resolved` (its recorded tests, run alone) |
| `resolve-keeps-the-old-base` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolved-note-starts-again-as-any-note`, `sync-test-after-the-lookups-the-head-is-decided`, `sync-test-keep-mine-after-a-later-restore-waits-for-its-read` (its recorded tests, run alone) |
| `resolve-keeps-the-old-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-resolved-note-starts-again-as-any-note`, `sync-test-a-save-in-a-hold-s-review-is-kept-for-the-resolve` (its recorded tests, run alone) |
| `resolve-agrees-the-file` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-resolve-waits-for-an-undo-not-acknowledged`, `sync-test-a-resolved-note-starts-again-as-any-note` (its recorded tests, run alone) |
| `resolve-agrees-the-old-base` | `techo-sync.el` | killed | shell-ert: `sync-test-keep-mine-with-nothing-to-send-reads-a-newer-revision`, `sync-test-resolved-rests-on-the-reviews-version` (its recorded tests, run alone) |
| `resolve-save-not-the-file` | `techo-sync.el` | killed | shell-ert: `sync-test-keep-mine-after-a-later-restore-waits-for-its-read`, `sync-test-keep-mine-cut-after-its-commit-sends-at-the-next-session`, `sync-test-keep-mine-sends-the-file-on-the-reviews-version` (its recorded tests, run alone) |
| `resolve-leaves-the-review` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-resolve-waits-for-an-undo-not-acknowledged`, `sync-test-a-resolved-412-review-drops-its-request` (its recorded tests, run alone) |
| `resolve-unsaved-edits-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolve-refused-changes-nothing`, `sync-test-what-a-resolve-refuses` (its recorded tests, run alone) |
| `resolve-request-out-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolve-refused-changes-nothing`, `sync-test-what-a-resolve-refuses` (its recorded tests, run alone) |
| `resolve-not-in-review` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-resolve-refused-changes-nothing`, `sync-test-what-a-resolve-refuses` (its recorded tests, run alone) |
| `resolve-outside-an-event` | `techo-sync.el` | killed | shell-ert: `sync-test-keep-mine-is-one-commit-with-its-dispatch` (its recorded tests, run alone) |
| `take-sends` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-save-in-a-hold-s-review-is-kept-for-the-resolve` (its recorded tests, run alone) |
| `take-keeps-the-review` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-save-in-a-hold-s-review-is-kept-for-the-resolve`, `sync-test-a-stopped-note-in-review-is-resumed-then-resolved` (its recorded tests, run alone) |
| `take-busy-by-its-own-command` | `techo-sync.el` | killed | shell-ert: `sync-test-take-theirs-writes-the-reviews-version` (its recorded tests, run alone) |
| `take-intent-marked-synced` | `techo-sync.el` | killed | shell-ert: `sync-test-take-theirs-after-a-later-restore-keeps-its-mark` (its recorded tests, run alone) |
| `take-held-by-its-edit` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-save-in-a-hold-s-review-is-kept-for-the-resolve`, `sync-test-a-stopped-note-in-review-is-resumed-then-resolved` (its recorded tests, run alone) |
| `take-held-by-the-disk` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-blocked-undo-changes-nothing`, `sync-test-a-command-under-way-holds-the-merge` (its recorded tests, run alone) |
| `confirmation-keeps-the-review` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolved-note-starts-again-as-any-note` (its recorded tests, run alone) |
| `resolve-drops-settle` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undone-review-meets-a-later-restore`, `sync-test-keep-mine-after-a-later-restore-waits-for-its-read`, `sync-test-resolved-rests-on-the-reviews-version` (its recorded tests, run alone) |
| `resolve-drops-a-newer-revision` | `techo-sync.el` | killed | shell-ert: `sync-test-keep-mine-with-nothing-to-send-reads-a-newer-revision`, `sync-test-resolved-rests-on-the-reviews-version` (its recorded tests, run alone) |
| `resolve-keeps-a-revision-it-holds` | `techo-sync.el` | killed | shell-ert: `sync-test-resolved-rests-on-the-reviews-version` (its recorded tests, run alone) |
| `resolve-keeps-a-wait` | `techo-sync.el` | killed | shell-ert: `sync-test-resolved-rests-on-the-reviews-version` (its recorded tests, run alone) |
| `review-ended-keeps-the-why` | `techo-sync.el` | killed | shell-ert: `sync-test-keep-mine-with-nothing-to-send-reads-a-newer-revision`, `sync-test-resolved-rests-on-the-reviews-version`, `sync-test-take-theirs-with-a-newer-revision-waiting-reads-it-next` (its recorded tests, run alone) |
| `resolve-techo-at-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stopped-note-in-review-is-resumed-then-resolved`, `sync-test-what-a-resolve-refuses` (its recorded tests, run alone) |
| `review-resume-keeps-the-stop` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-a-stopped-note-in-review-is-resumed-then-resolved` (its recorded tests, run alone) |
| `take-busy-under-any-command` | `techo-sync.el` | killed | shell-ert: `sync-test-take-theirs-inside-another-command-is-held` (its recorded tests, run alone) |
| `merge-cells-unbounded` | `techo-note.el` | killed | shell-ert: `note-test-merge-past-its-cells-is-too-large`, `sync-test-decide-what-both-sides-changed-is-reviewed` (its recorded tests, run alone) |
| `merge-cells-at-the-bound-refused` | `techo-note.el` | killed | shell-ert: `note-test-merge-past-its-cells-is-too-large` (its recorded tests, run alone) |
| `merge-cells-of-one-side` | `techo-note.el` | killed | shell-ert: `note-test-merge-past-its-cells-is-too-large` (its recorded tests, run alone) |
| `merge-conflicts-taken` | `techo-note.el` | killed | shell-ert: `note-test-merge-conflicting-lines`, `note-test-merge-ends-in-a-newline`, `note-test-merge-is-the-prototypes` (its recorded tests, run alone) |
| `merge-remote-side-taken-from-local` | `techo-note.el` | killed | shell-ert: `note-test-merge-ends-in-a-newline`, `note-test-merge-is-the-prototypes`, `note-test-merge-takes-separate-lines` (its recorded tests, run alone) |
| `merge-body-not-normalized` | `techo-note.el` | killed | shell-ert: `note-test-merge-ends-in-a-newline`, `note-test-merge-is-the-prototypes` (its recorded tests, run alone) |
| `decide-no-fault` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-not-past-an-id-given-up-decides-nothing`, `sync-test-decide-a-head-not-past-the-base-is-a-fault` (its recorded tests, run alone) |
| `decide-head-at-the-revision-is-past` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-not-past-an-id-given-up-decides-nothing`, `sync-test-a-head-not-past-the-revision-expected-is-read-again`, `sync-test-decide-a-head-not-past-the-base-is-a-fault` (its recorded tests, run alone) |
| `decide-state-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-archived-or-moved-is-a-hand-off-that-stops`, `sync-test-after-the-lookups-the-head-is-decided`, `sync-test-decide-a-change-of-life-is-handed-off` (its recorded tests, run alone) |
| `decide-parent-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-archived-or-moved-is-a-hand-off-that-stops`, `sync-test-decide-a-change-of-life-is-handed-off`, `upload-trace-test-answer-facts` (its recorded tests, run alone) |
| `decide-too-large-merged` | `techo-sync.el` | killed | shell-ert: `sync-test-decide-what-both-sides-changed-is-reviewed` (its recorded tests, run alone) |
| `decide-prose-conflict-merged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-a-merge-made-again-that-conflicts-goes-to-review` (its recorded tests, run alone) |
| `decide-tags-on-both-sides-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-title-or-tags-changed-on-both-sides-go-to-review`, `sync-test-decide-what-both-sides-changed-is-reviewed`, `upload-trace-test-answer-facts` (its recorded tests, run alone) |
| `decide-tags-acknowledgment-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-decide-separate-lines-merge` (its recorded tests, run alone) |
| `decide-title-on-both-sides-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-title-or-tags-changed-on-both-sides-go-to-review`, `sync-test-decide-what-both-sides-changed-is-reviewed`, `upload-trace-test-answer-facts` (its recorded tests, run alone) |
| `decide-tags-after-the-title` | `techo-sync.el` | killed | shell-ert: `sync-test-decide-what-both-sides-changed-is-reviewed` (its recorded tests, run alone) |
| `decide-same-change-conflicts` | `techo-sync.el` | killed | shell-ert: `sync-test-decide-what-the-server-holds-already-is-kept`, `upload-trace-test-answer-facts`, `upload-trace-test-states` (its recorded tests, run alone) |
| `decide-never-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-the-merge-keeps-goes-on-top-of-the-head`, `sync-test-decide-keeps-a-refusal-that-stands`, `sync-test-decide-what-the-server-holds-already-is-kept` (its recorded tests, run alone) |
| `head-not-past-decided` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-not-past-the-revision-expected-is-read-again`, `sync-test-a-head-read-with-no-revision-is-read-again` (its recorded tests, run alone) |
| `head-held-not-past-a-fault` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-5xx-in-the-hold-reads-the-node-again`, `sync-test-a-base-read-before-the-sync-is-held-at-its-refusal` (its recorded tests, run alone) |
| `head-read-not-sent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-412-reads-the-head`, `sync-test-a-412-review-ends-at-a-restore` (its recorded tests, run alone) |
| `head-read-lost-not-due` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-read-with-no-body-stops-saying-so`, `sync-test-a-late-answer-in-the-hold-reads-the-node-again`, `sync-test-a-stopped-412-reads-the-head-once-resumed` (its recorded tests, run alone) |
| `checking-stops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-read-with-no-body-stops-saying-so`, `sync-test-a-resume-in-the-hold-reads-the-node-again`, `sync-test-a-stopped-412-reads-the-head-once-resumed` (its recorded tests, run alone) |
| `merging-stops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-blocked-undo-changes-nothing`, `sync-test-a-command-under-way-holds-the-merge` (its recorded tests, run alone) |
| `review-stops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-hold-s-review-ends-at-another-restore` (its recorded tests, run alone) |
| `kept-refusal-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-decide-keeps-a-refusal-that-stands` (its recorded tests, run alone) |
| `apply-refusal-ignored` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-other-facts`, `upload-trace-test-states` (its recorded tests, run alone) |
| `apply-refused-request-not-merged` | `techo-sync.el` | killed | shell-ert: `upload-trace-test-step-records`, `upload-trace-test-values` (its recorded tests, run alone) |
| `kept-agrees-what-was-sent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-the-merge-keeps-goes-on-top-of-the-head` (its recorded tests, run alone) |
| `apply-agrees-the-merge` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-blocked-undo-changes-nothing`, `sync-test-a-command-under-way-holds-the-merge` (its recorded tests, run alone) |
| `agreed-on-the-file-as-it-is` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-blocked-undo-changes-nothing`, `sync-test-a-command-under-way-holds-the-merge` (its recorded tests, run alone) |
| `agreed-at-the-head-injected` | `techo-sync.el` | killed | shell-ert: `sync-test-after-the-lookups-the-head-is-decided`, `sync-test-the-same-change-on-both-sides-sends-nothing` (its recorded tests, run alone) |
| `apply-rests-on-the-old-base` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-file-that-cannot-take-the-merge-holds-it`, `sync-test-a-head-not-past-the-revision-expected-is-read-again` (its recorded tests, run alone) |
| `merge-sent-with-the-refused-id` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-later-save-replaces` (its recorded tests, run alone) |
| `review-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-hold-s-review-says-a-change-of-life` (its recorded tests, run alone) |
| `review-keeps-no-mark-after-a-412` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-save-in-a-hold-s-review-is-kept-for-the-resolve`, `sync-test-after-the-lookups-the-head-is-decided` (its recorded tests, run alone) |
| `review-reason-dropped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-a-merge-made-again-that-conflicts-goes-to-review`, `sync-test-a-merge-the-file-cannot-hold-goes-to-review` (its recorded tests, run alone) |
| `review-result-is-the-event` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-the-same-lines-changed-go-to-review` (its recorded tests, run alone) |
| `review-untold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-merge-made-again-that-conflicts-goes-to-review`, `sync-test-the-same-lines-changed-go-to-review` (its recorded tests, run alone) |
| `review-ended-keeps-the-request` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolved-412-review-drops-its-request` (its recorded tests, run alone) |
| `apply-never-due` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-blocked-undo-changes-nothing`, `sync-test-a-command-under-way-holds-the-merge` (its recorded tests, run alone) |
| `apply-from-the-last-save` | `techo-sync.el` | killed | shell-ert: `sync-test-a-dropped-merge-intent-says-the-merge`, `sync-test-a-merge-is-made-from-the-file-as-it-is` (its recorded tests, run alone) |
| `apply-write-unblocked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-that-cannot-take-the-merge-holds-it` (its recorded tests, run alone) |
| `apply-file-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-that-cannot-take-the-merge-holds-it` (its recorded tests, run alone) |
| `apply-busy-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-under-way-holds-the-merge` (its recorded tests, run alone) |
| `apply-conflict-written` | `techo-sync.el` | killed | shell-ert: `sync-test-a-merge-made-again-that-conflicts-goes-to-review` (its recorded tests, run alone) |
| `apply-unholdable-written` | `techo-sync.el` | killed | shell-ert: `sync-test-a-merge-the-file-cannot-hold-goes-to-review` (its recorded tests, run alone) |
| `apply-held-told-each-time` | `techo-sync.el` | killed | shell-ert: `sync-test-unsaved-edits-hold-the-merge-till-saved` (its recorded tests, run alone) |
| `apply-intent-not-committed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-dropped-merge-intent-says-the-merge`, `sync-test-a-merge-is-taken-in-one-commit`, `sync-test-a-merge-never-written-is-made-again` (its recorded tests, run alone) |
| `apply-taken-outside-an-event` | `techo-sync.el` | killed | shell-ert: `sync-test-a-merge-is-taken-in-one-commit` (its recorded tests, run alone) |
| `apply-undo-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-blocked-undo-changes-nothing`, `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-a-merge-is-taken-in-one-commit` (its recorded tests, run alone) |
| `apply-recovered-as-a-feed-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-merge-is-taken-in-one-commit` (its recorded tests, run alone) |
| `merging-save-waits-for-a-poll` | `techo-sync.el` | killed | shell-ert: `sync-test-unsaved-edits-hold-the-merge-till-saved` (its recorded tests, run alone) |
| `sync-412-reads-on` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-s-final-412-reads-nothing` (its recorded tests, run alone) |
| `review-kept-through-a-restore` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-ends-at-a-restore`, `sync-test-a-hold-s-review-ends-at-another-restore` (its recorded tests, run alone) |
| `review-412-resolved-under-another-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-that-missed-a-restore-is-not-resolved`, `sync-test-what-a-412-review-refuses` (its recorded tests, run alone) |
| `review-412-resolved-while-held` | `techo-sync.el` | killed | shell-ert: `sync-test-what-a-412-review-refuses` (its recorded tests, run alone) |
| `review-restored-refused-under-another-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-keep-mine-after-a-later-restore-waits-for-its-read`, `sync-test-take-theirs-after-a-later-restore-keeps-its-mark`, `sync-test-what-a-412-review-refuses` (its recorded tests, run alone) |
| `resolve-keeps-without-the-synced-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-that-missed-a-restore-is-not-resolved` (its recorded tests, run alone) |
| `resolve-takes-without-the-synced-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-review-that-missed-a-restore-is-not-resolved` (its recorded tests, run alone) |
| `merge-under-a-missed-restore` | `techo-sync.el` | killed | shell-ert: `sync-test-a-merge-that-missed-a-restore-stops` (its recorded tests, run alone) |
| `merge-keeps-the-saves-props` | `techo-sync.el` | killed | shell-ert: `sync-test-a-merge-brings-the-servers-techo-at`, `sync-test-an-undo-keeps-the-servers-techo-at`, `sync-test-decide-takes-the-heads-props` (its recorded tests, run alone) |
| `kept-ignores-the-props` | `techo-sync.el` | killed | shell-ert: `sync-test-a-merge-brings-the-servers-techo-at`, `sync-test-decide-takes-the-heads-props` (its recorded tests, run alone) |
| `merge-another-id-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-that-cannot-take-the-merge-holds-it` (its recorded tests, run alone) |
| `merge-content-type-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-that-cannot-take-the-merge-holds-it` (its recorded tests, run alone) |
| `head-revision-not-a-number-decided` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-read-with-no-revision-is-read-again` (its recorded tests, run alone) |
| `head-lacking-merged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-read-with-no-body-stops-saying-so` (its recorded tests, run alone) |
| `head-lacking-title-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-read-with-no-body-stops-saying-so` (its recorded tests, run alone) |
| `head-read-spent-words-of-the-table` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-the-head-reads-budget-spent-says-to-resume` (its recorded tests, run alone) |
| `merge-hold-shows-the-signal` | `techo-sync.el` | killed | shell-ert: `sync-test-a-merge-s-write-held-says-why-in-words` (its recorded tests, run alone) |
| `undo-no-merge-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-that-changes-the-body-drops-the-undo`, `sync-test-an-undo-refused-changes-nothing`, `sync-test-what-an-undo-refuses` (its recorded tests, run alone) |
| `undo-stopped-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-what-an-undo-refuses` (its recorded tests, run alone) |
| `undo-review-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-what-an-undo-refuses` (its recorded tests, run alone) |
| `undo-settle-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-what-an-undo-refuses` (its recorded tests, run alone) |
| `undo-request-out-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-refused-changes-nothing`, `sync-test-what-an-undo-refuses` (its recorded tests, run alone) |
| `undo-unsaved-edits-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-refused-changes-nothing`, `sync-test-what-an-undo-refuses` (its recorded tests, run alone) |
| `undo-changed-file-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-refused-changes-nothing`, `sync-test-what-an-undo-refuses` (its recorded tests, run alone) |
| `undo-writes-the-merge` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolve-waits-for-an-undo-not-acknowledged`, `sync-test-an-open-buffer-takes-the-undo`, `sync-test-an-undo-after-the-merge-landed` (its recorded tests, run alone) |
| `undo-not-reviewed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-a-resolve-waits-for-an-undo-not-acknowledged`, `sync-test-a-save-that-changes-the-body-drops-the-undo` (its recorded tests, run alone) |
| `undo-keeps-the-undo-record` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-after-the-merge-landed`, `sync-test-an-undo-before-the-merge-is-sent`, `sync-test-an-undo-cut-after-its-write-is-taken-at-the-poll` (its recorded tests, run alone) |
| `undo-review-on-the-remote` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolve-waits-for-an-undo-not-acknowledged`, `sync-test-an-undo-after-the-merge-landed`, `sync-test-an-undo-after-two-merges-reaches-the-saved-text` (its recorded tests, run alone) |
| `undo-busy-by-its-own-command` | `techo-sync.el` | killed | shell-ert: `sync-test-an-open-buffer-takes-the-undo` (its recorded tests, run alone) |
| `save-keeps-the-undo-record` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-that-changes-the-body-drops-the-undo` (its recorded tests, run alone) |
| `undo-recovery-keeps-the-review` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-cut-before-its-write-keeps-the-merge` (its recorded tests, run alone) |
| `undo-recovered-as-a-feed-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolve-waits-for-an-undo-not-acknowledged`, `sync-test-an-undo-cut-after-its-write-is-taken-at-the-poll` (its recorded tests, run alone) |
| `undo-changed-recovery-keeps-the-undo` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-cut-before-its-write-keeps-the-merge` (its recorded tests, run alone) |
| `settled-lifts-an-undone-review` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undone-review-meets-a-later-restore` (its recorded tests, run alone) |
| `undone-review-refused-under-another-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undone-review-meets-a-later-restore` (its recorded tests, run alone) |
| `resolve-intent-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-resolve-waits-for-an-undo-not-acknowledged` (its recorded tests, run alone) |
| `take-gone-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-is-not-undone-nor-taken` (its recorded tests, run alone) |
| `undo-gone-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-note-is-not-undone-nor-taken` (its recorded tests, run alone) |
| `save-drops-the-undo-on-the-body-only` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-that-changes-the-body-drops-the-undo` (its recorded tests, run alone) |
| `merge-undo-not-chained` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-after-two-merges-reaches-the-saved-text` (its recorded tests, run alone) |
| `undo-puts-back-the-old-props` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-keeps-the-servers-techo-at` (its recorded tests, run alone) |
| `undo-write-unblocked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-blocked-undo-changes-nothing` (its recorded tests, run alone) |
| `undo-hold-says-poll-again` | `techo-sync.el` | killed | shell-ert: `sync-test-a-blocked-undo-changes-nothing` (its recorded tests, run alone) |
| `undo-changed-review-keeps-its-words` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-cut-before-its-write-keeps-the-merge` (its recorded tests, run alone) |
| `lookup-not-sent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-create-s-final-412-reads-nothing`, `sync-test-a-given-up-write-found-landed-stops-saying-so` (its recorded tests, run alone) |
| `looking-stops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-a-resume-in-the-hold-reads-the-node-again` (its recorded tests, run alone) |
| `lookup-lost-not-due` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so` (its recorded tests, run alone) |
| `lookup-never-decides` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-looks-up-the-id-given-up-before-it-merges`, `sync-test-a-head-not-past-an-id-given-up-decides-nothing`, `sync-test-a-hold-not-as-it-was-goes-to-review` (its recorded tests, run alone) |
| `held-request-merged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-hold-s-review-ends-at-another-restore`, `sync-test-a-hold-s-review-says-a-change-of-life` (its recorded tests, run alone) |
| `expected-ignores-given-up` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-not-past-an-id-given-up-decides-nothing` (its recorded tests, run alone) |
| `head-not-past-decides-nothing` | `techo-sync.el` | killed | shell-ert: `sync-test-a-head-not-past-an-id-given-up-decides-nothing` (its recorded tests, run alone) |
| `shell-stops-ignored` | `techo-sync.el` | killed | shell-ert: `create-trace-test-states`, `sync-test-a-head-not-past-an-id-given-up-decides-nothing` (its recorded tests, run alone) |
| `held-review-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review`, `sync-test-a-hold-s-review-says-a-change-of-life`, `sync-test-a-node-not-as-it-was-is-not-sent-again` (its recorded tests, run alone) |
| `held-review-outlives-a-restore` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-s-review-ends-at-another-restore` (its recorded tests, run alone) |
| `held-review-result-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-not-as-it-was-goes-to-review` (its recorded tests, run alone) |
| `lookup-text-unread` | `techo-sync.el` | killed | shell-ert: `sync-test-after-the-lookups-the-head-is-decided` (its recorded tests, run alone) |
| `lookup-unanswered-words-of-the-table` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so` (its recorded tests, run alone) |
| `lookup-stall-words-generic` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-s-last-fault-of-any-kind-says-not-looked-up`, `sync-test-a-lookup-stall-names-no-echo-of-the-put`, `sync-test-a-lookup-unanswered-is-asked-again-within-the-budget` (its recorded tests, run alone) |
| `given-up-landing-said-as-own` | `techo-sync.el` | killed | shell-ert: `sync-test-a-given-up-write-found-landed-stops-saying-so` (its recorded tests, run alone) |
| `looking-restore-not-taken-as-checking` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-learnt-while-looking-holds-the-request` (its recorded tests, run alone) |
| `held-review-save-stops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-in-a-hold-s-review-is-kept-for-the-resolve` (its recorded tests, run alone) |
| `held-review-save-keeps-any-ack` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-in-a-hold-s-review-keeps-an-acknowledgment-it-holds` (its recorded tests, run alone) |
| `lookup-stall-left-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-lookups-past-the-budget-say-how-many-are-left` (its recorded tests, run alone) |
| `unechoed-said-at-a-read-stall` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-stall-names-no-echo-of-the-put` (its recorded tests, run alone) |
| `read-stop-resumed-on-the-spent-budget` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-unanswered-with-no-row-stops-saying-so`, `sync-test-the-head-reads-budget-spent-says-to-resume` (its recorded tests, run alone) |
| `decision-made-while-ids-pending` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lookup-with-an-id-pending-merges-nothing` (its recorded tests, run alone) |
| `unanswered-for-a-held-lookup` | `techo-sync.el` | killed | shell-ert: `sync-test-a-held-lookup-fault-keeps-the-tables-words` (its recorded tests, run alone) |
| `life-change-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-hold-s-review-says-a-change-of-life` (its recorded tests, run alone) |
| `backoff-429-not-a-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-a-502-or-429-to-a-head-read-is-a-fault`, `sync-test-a-page-s-5xx-pauses-the-feed`, `sync-test-failure-classes` (its recorded tests, run alone) |
| `backoff-502-not-a-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-a-502-or-429-to-a-head-read-is-a-fault`, `sync-test-a-page-s-5xx-pauses-the-feed`, `sync-test-failure-classes` (its recorded tests, run alone) |
| `backoff-4xx-a-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-starts-again-latest-the-reads-then-the-page`, `sync-test-a-cursor-latest-just-gave-that-expires-stops-the-feed`, `sync-test-a-latest-with-no-cursor-ends-the-feeds-turn` (its recorded tests, run alone) |
| `backoff-past-5xx-a-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-failure-classes` (its recorded tests, run alone) |
| `backoff-silence-not-a-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-probe-doubles-the-wait`, `sync-test-failure-classes`, `sync-test-the-wait-is-said-once-and-its-end` (its recorded tests, run alone) |
| `backoff-refusal-a-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-failure-classes` (its recorded tests, run alone) |
| `backoff-fails-not-counted` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait`, `sync-test-a-failed-probe-doubles-the-wait`, `sync-test-down-after-doubles-to-its-most` (its recorded tests, run alone) |
| `backoff-not-doubled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait`, `sync-test-a-failed-probe-doubles-the-wait`, `sync-test-down-after-doubles-to-its-most` (its recorded tests, run alone) |
| `backoff-doubling-overflows` | `techo-sync.el` | killed | shell-ert: `sync-test-down-after-doubles-to-its-most` (its recorded tests, run alone) |
| `backoff-jitter-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-down-after-doubles-to-its-most` (its recorded tests, run alone) |
| `backoff-most-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-down-after-doubles-to-its-most` (its recorded tests, run alone) |
| `backoff-retry-after-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait`, `sync-test-a-failed-probe-doubles-the-wait`, `sync-test-down-after-caps-retry-after-and-ignores-a-date` (its recorded tests, run alone) |
| `backoff-floor-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait`, `sync-test-down-after-caps-retry-after-and-ignores-a-date`, `sync-test-down-after-takes-retry-after-as-a-floor` (its recorded tests, run alone) |
| `backoff-wait-holds-at-its-end` | `techo-sync.el` | killed | shell-ert: `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-command-during-the-wait`, `sync-test-a-failed-probe-doubles-the-wait` (its recorded tests, run alone) |
| `backoff-jitter-past-one` | `techo-sync.el` | killed | shell-ert: `sync-test-the-jitter-is-a-fraction` (its recorded tests, run alone) |
| `backoff-most-not-five-minutes` | `techo-sync.el` | killed | shell-ert: `sync-test-settings-and-commands-are-declared` (its recorded tests, run alone) |
| `backoff-gate-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-command-during-the-wait`, `sync-test-a-failed-probe-doubles-the-wait` (its recorded tests, run alone) |
| `backoff-pump-ignores-the-wait` | `techo-sync.el` | killed | shell-ert: `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-command-during-the-wait`, `sync-test-a-failed-probe-doubles-the-wait` (its recorded tests, run alone) |
| `backoff-wait-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-command-during-the-wait`, `sync-test-a-failed-probe-doubles-the-wait` (its recorded tests, run alone) |
| `backoff-probe-skipped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-command-during-the-wait`, `sync-test-a-failed-probe-doubles-the-wait` (its recorded tests, run alone) |
| `backoff-owe-ignores-the-gate` | `techo-sync.el` | killed | shell-ert: `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-command-during-the-wait`, `sync-test-a-failed-probe-doubles-the-wait` (its recorded tests, run alone) |
| `backoff-probe-answer-unmarked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-probe-answered-while-a-sync-is-due-changes-nothing`, `sync-test-a-probe-showing-another-mark-brings-a-sync` (its recorded tests, run alone) |
| `backoff-probe-not-marked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-command-during-the-wait`, `sync-test-a-failed-probe-doubles-the-wait` (its recorded tests, run alone) |
| `backoff-command-not-marked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-s-503-holds-nothing-back` (its recorded tests, run alone) |
| `backoff-command-gates` | `techo-sync.el` | killed | shell-ert: `sync-test-a-login-s-503-holds-nothing-back` (its recorded tests, run alone) |
| `backoff-most-nil-still-waits` | `techo-sync.el` | killed | shell-ert: `sync-test-a-502-or-429-to-a-head-read-is-a-fault`, `sync-test-a-5xx-in-the-hold-reads-the-node-again` (its recorded tests, run alone) |
| `backoff-timer-not-armed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-command-during-the-wait`, `sync-test-a-failed-probe-doubles-the-wait` (its recorded tests, run alone) |
| `backoff-wait-said-each-time` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-is-said-once-and-its-end` (its recorded tests, run alone) |
| `backoff-asked-failure-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` (its recorded tests, run alone) |
| `backoff-reset-by-the-probe` | `techo-sync.el` | killed | shell-ert: `sync-test-reads-but-not-writes-still-doubles`, `sync-test-the-wait-is-said-once-and-its-end` (its recorded tests, run alone) |
| `backoff-probe-success-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-probe-answered-while-a-sync-is-due-changes-nothing`, `sync-test-a-probe-showing-another-mark-brings-a-sync` (its recorded tests, run alone) |
| `backoff-never-cleared` | `techo-sync.el` | killed | shell-ert: `sync-test-an-outage-costs-a-note-one-request`, `sync-test-reads-but-not-writes-still-doubles` (its recorded tests, run alone) |
| `backoff-end-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-is-said-once-and-its-end` (its recorded tests, run alone) |
| `backoff-command-waits` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` (its recorded tests, run alone) |
| `backoff-command-probe-unmarked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` (its recorded tests, run alone) |
| `backoff-command-ignores-retry-after` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` (its recorded tests, run alone) |
| `backoff-command-timer-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` (its recorded tests, run alone) |
| `backoff-command-not-asked-now` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` (its recorded tests, run alone) |
| `poll-not-asked-now` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` (its recorded tests, run alone) |
| `push-not-asked-now` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` (its recorded tests, run alone) |
| `resume-not-asked-now` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` (its recorded tests, run alone) |
| `resolve-not-asked-now` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` (its recorded tests, run alone) |
| `backoff-old-timer-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait` (its recorded tests, run alone) |
| `backoff-timer-left-at-the-end` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-ends-with-the-session` (its recorded tests, run alone) |
| `backoff-kept-at-close` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-wait`, `sync-test-a-command-under-way-holds-a-note-open-in-a-buffer` (its recorded tests, run alone) |
| `backoff-kept-at-logout` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-ends-with-the-session` (its recorded tests, run alone) |
| `backoff-down-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-is-said-once-and-its-end` (its recorded tests, run alone) |
| `read-5xx-stops-the-note` | `techo-sync.el` | killed | shell-ert: `sync-test-a-502-or-429-to-a-head-read-is-a-fault` (its recorded tests, run alone) |
| `lookup-5xx-stops-the-note` | `techo-sync.el` | killed | shell-ert: `sync-test-a-502-or-429-to-a-head-read-is-a-fault` (its recorded tests, run alone) |
| `backoff-first-not-floored` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-is-never-shorter-than-a-second` (its recorded tests, run alone) |
| `backoff-most-not-floored` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-is-never-shorter-than-a-second` (its recorded tests, run alone) |
| `backoff-type-takes-zero` | `techo-sync.el` | killed | shell-ert: `sync-test-settings-and-commands-are-declared` (its recorded tests, run alone) |
| `backoff-most-type-takes-zero` | `techo-sync.el` | killed | shell-ert: `sync-test-settings-and-commands-are-declared` (its recorded tests, run alone) |
| `backoff-kept-at-a-new-address` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-address-ends-the-wait` (its recorded tests, run alone) |
| `sign-in-not-asked-now` | `techo-sync.el` | killed | shell-ert: `sync-test-a-sign-in-during-the-wait-tries-the-server-now` (its recorded tests, run alone) |
| `backoff-timer-armed-late` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-503-holds-every-request-till-its-wait-ends`, `sync-test-a-catch-up-read-s-5xx-holds-the-page-till-the-probe` (its recorded tests, run alone) |
| `backoff-idle-wait-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-create-waits-for-its-own-wait-and-the-client-s` (its recorded tests, run alone) |
| `backoff-lifted-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end` (its recorded tests, run alone) |
| `backoff-lift-unmarked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-lost-create-waits-for-its-own-wait-and-the-client-s` (its recorded tests, run alone) |
| `backoff-floor-words-name-the-end` | `techo-sync.el` | killed | shell-ert: `sync-test-a-command-during-the-server-s-wait-is-told-its-end` (its recorded tests, run alone) |
| `backoff-floor-not-jittered` | `techo-sync.el` | killed | shell-ert: `sync-test-down-after-takes-retry-after-as-a-floor` (its recorded tests, run alone) |
| `backoff-jittered-floor-uncapped` | `techo-sync.el` | killed | shell-ert: `sync-test-down-after-caps-retry-after-and-ignores-a-date` (its recorded tests, run alone) |
| `backoff-jitter-not-drawn` | `techo-sync.el` | killed | shell-ert: `sync-test-the-shell-draws-the-jitter` (its recorded tests, run alone) |
| `backoff-signed-out-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-signed-out-waits-for-a-login` (its recorded tests, run alone) |
| `backoff-down-signed-out-unasked` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-signed-out-waits-for-a-login` (its recorded tests, run alone) |
| `backoff-signed-out-answer-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end`, `sync-test-a-probe-answered-401-waits-for-a-login` (its recorded tests, run alone) |
| `backoff-refusal-ends-the-wait` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end` (its recorded tests, run alone) |
| `backoff-refused-probe-loops` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end` (its recorded tests, run alone) |
| `backoff-refused-probe-not-rearmed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end` (its recorded tests, run alone) |
| `backoff-wait-length-lost` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-or-a-refusal-says-no-end` (its recorded tests, run alone) |
| `page-5xx-stops-the-feed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-page-s-5xx-pauses-the-feed` (its recorded tests, run alone) |
| `poll-not-armed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-new-interval-re-arms-the-poll`, `sync-test-a-pause-says-when-techo-polls-again` (its recorded tests, run alone) |
| `poll-armed-at-zero` | `techo-sync.el` | killed | shell-ert: `sync-test-sign-in-arms-the-poll` (its recorded tests, run alone) |
| `poll-armed-once-only` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-new-interval-re-arms-the-poll`, `sync-test-a-pause-says-when-techo-polls-again` (its recorded tests, run alone) |
| `poll-first-tick-late` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-new-interval-re-arms-the-poll`, `sync-test-a-pause-says-when-techo-polls-again` (its recorded tests, run alone) |
| `poll-first-tick-not-a-second` | `techo-sync.el` | killed | shell-ert: `sync-test-the-poll-s-default-interval` (its recorded tests, run alone) |
| `poll-old-timer-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-interval-re-arms-the-poll`, `sync-test-a-pause-says-when-techo-polls-again` (its recorded tests, run alone) |
| `poll-not-disarmed-at-close` | `techo-sync.el` | killed | shell-ert: `sync-test-a-pause-says-when-techo-polls-again` (its recorded tests, run alone) |
| `poll-not-disarmed-at-logout` | `techo-sync.el` | killed | shell-ert: `sync-test-close-and-logout-disarm-the-poll` (its recorded tests, run alone) |
| `poll-disarmed-at-a-401` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-new-interval-re-arms-the-poll` (its recorded tests, run alone) |
| `poll-interval-change-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-leaves-the-poll-to-local-work`, `sync-test-a-new-interval-re-arms-the-poll`, `sync-test-a-pause-says-when-techo-polls-again` (its recorded tests, run alone) |
| `poll-armed-signed-out` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-interval-re-arms-the-poll` (its recorded tests, run alone) |
| `poll-not-re-armed-after-a-401` | `techo-sync.el` | killed | shell-ert: `sync-test-a-new-interval-re-arms-the-poll` (its recorded tests, run alone) |
| `poll-not-armed-at-sign-in` | `techo-sync.el` | killed | shell-ert: `sync-test-sign-in-arms-the-poll` (its recorded tests, run alone) |
| `poll-tick-asks-now` | `techo-sync.el` | killed | shell-ert: `sync-test-a-tick-during-the-wait-sends-nothing`, `sync-test-a-tick-is-no-command` (its recorded tests, run alone) |
| `poll-default-not-a-minute` | `techo-sync.el` | killed | shell-ert: `sync-test-the-poll-s-default-interval` (its recorded tests, run alone) |
| `poll-interval-type-takes-zero` | `techo-sync.el` | killed | shell-ert: `sync-test-the-poll-s-default-interval` (its recorded tests, run alone) |
| `poll-stop-said-every-tick` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stopped-feed-is-said-once-across-ticks` (its recorded tests, run alone) |
| `said-once-never-forgotten` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stopped-feed-is-said-once-across-ticks` (its recorded tests, run alone) |
| `said-once-kept-at-a-hand-poll` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stopped-feed-is-said-once-across-ticks` (its recorded tests, run alone) |
| `said-once-kept-at-sign-in` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stopped-feed-is-said-once-across-ticks` (its recorded tests, run alone) |
| `said-once-kept-at-close` | `techo-sync.el` | killed | shell-ert: `sync-test-a-stopped-feed-is-said-once-across-ticks` (its recorded tests, run alone) |
| `pause-said-during-the-wait` | `techo-sync.el` | killed | shell-ert: `sync-test-one-page-failure-says-one-line` (its recorded tests, run alone) |
| `poll-wanted-page-lost-in-a-wait` | `techo-sync.el` | killed | shell-ert: `sync-test-a-page-s-5xx-starts-the-wait-and-its-probe-asks-the-page-again`, `sync-test-one-page-failure-says-one-line`, `sync-test-the-wait-keeps-the-feed-s-loop-guard` (its recorded tests, run alone) |
| `paused-page-forgets-its-fresh-cursor` | `techo-sync.el` | killed | shell-ert: `sync-test-the-wait-keeps-the-feed-s-loop-guard` (its recorded tests, run alone) |
| `catch-up-said-during-the-wait` | `techo-sync.el` | killed | shell-ert: `sync-test-a-catch-up-read-s-5xx-holds-the-page-till-the-probe` (its recorded tests, run alone) |
| `again-words-ignore-the-timer` | `techo-sync.el` | killed | shell-ert: `sync-test-a-pause-says-when-techo-polls-again` (its recorded tests, run alone) |
| `refresh-limit-ignored` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text` (its recorded tests, run alone) |
| `refresh-limit-not-half-a-second` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text` (its recorded tests, run alone) |
| `refresh-view-reset-when-kept` | `techo-note.el` | killed | shell-ert: `note-test-a-change-kept-puts-no-position-back` (its recorded tests, run alone) |
| `refresh-point-not-kept` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text` (its recorded tests, run alone) |
| `refresh-mark-not-kept` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text` (its recorded tests, run alone) |
| `refresh-window-point-not-kept` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text` (its recorded tests, run alone) |
| `refresh-window-start-not-kept` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text` (its recorded tests, run alone) |
| `poll-interval-not-floored` | `techo-sync.el` | killed | shell-ert: `sync-test-the-poll-is-never-faster-than-half-a-second` (its recorded tests, run alone) |
| `again-words-read-the-option` | `techo-sync.el` | killed | shell-ert: `sync-test-a-pause-names-the-interval-the-timer-repeats-at` (its recorded tests, run alone) |
| `again-words-promise-a-poll-signed-out` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-to-the-feed-s-start-says-to-log-in`, `sync-test-a-node-read-the-server-did-not-answer-pauses-the-feed` (its recorded tests, run alone) |
| `tick-ignores-a-new-interval` | `techo-sync.el` | killed | shell-ert: `sync-test-an-interval-set-without-customize-is-taken-at-the-next-tick` (its recorded tests, run alone) |
| `tick-polls-a-changed-interval` | `techo-sync.el` | killed | shell-ert: `sync-test-an-interval-set-without-customize-is-taken-at-the-next-tick` (its recorded tests, run alone) |
| `tick-lets-an-error-out` | `techo-sync.el` | killed | shell-ert: `sync-test-an-error-in-a-tick-is-told-once` (its recorded tests, run alone) |
| `tick-error-said-every-time` | `techo-sync.el` | killed | shell-ert: `sync-test-an-error-in-a-tick-is-told-once` (its recorded tests, run alone) |
| `tick-resets-the-wait-s-count` | `techo-sync.el` | killed | shell-ert: `sync-test-a-tick-during-the-wait-sends-nothing`, `sync-test-one-page-failure-says-one-line` (its recorded tests, run alone) |
| `hand-poll-keeps-the-loop-guard` | `techo-sync.el` | killed | shell-ert: `sync-test-the-loop-guard-stays-till-a-page-is-applied` (its recorded tests, run alone) |
| `behind-omits-the-feed-stop` | `techo-sync.el` | killed | shell-ert: `sync-test-behind-tells-the-feed-s-stop-and-the-wait` (its recorded tests, run alone) |
| `behind-omits-the-wait` | `techo-sync.el` | killed | shell-ert: `sync-test-behind-tells-the-feed-s-stop-and-the-wait` (its recorded tests, run alone) |
| `wait-said-every-cycle` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-that-keeps-coming-back-is-said-once` (its recorded tests, run alone) |
| `wait-cause-kept-after-its-end` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wait-that-keeps-coming-back-is-said-once` (its recorded tests, run alone) |
| `undecided-write-said-every-tick` | `techo-sync.el` | killed | shell-ert: `sync-test-a-write-not-decided-is-told-once-across-ticks` (its recorded tests, run alone) |
| `sync-failed-again-said-every-tick` | `techo-sync.el` | killed | shell-ert: `sync-test-a-sync-that-fails-again-is-told-once-across-ticks` (its recorded tests, run alone) |
| `unmarked-settle-said-every-tick` | `techo-sync.el` | killed | shell-ert: `sync-test-a-settle-read-showing-no-mark-is-told-once-across-ticks` (its recorded tests, run alone) |
| `said-sweep-skipped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-settle-read-showing-no-mark-is-told-once-across-ticks`, `sync-test-a-sync-that-fails-again-is-told-once-across-ticks`, `sync-test-a-write-not-decided-is-told-once-across-ticks` (its recorded tests, run alone) |
| `busy-misses-a-pending-key` | `techo-sync.el` | killed | shell-ert: `sync-test-a-prefix-key-or-a-search-holds-a-note-open-in-a-buffer` (its recorded tests, run alone) |
| `busy-misses-a-search` | `techo-sync.el` | killed | shell-ert: `sync-test-a-prefix-key-or-a-search-holds-a-note-open-in-a-buffer` (its recorded tests, run alone) |
| `refresh-trimming-skipped` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text`, `note-test-a-small-change-of-a-large-note-keeps-the-view`, `note-test-read-only-text-the-change-misses-holds-nothing` (its recorded tests, run alone) |
| `refresh-suffix-overlaps-the-prefix` | `techo-note.el` | killed | shell-ert: `note-test-the-middle-of-two-texts` (its recorded tests, run alone) |
| `refresh-middle-starts-one-late` | `techo-note.el` | killed | shell-ert: `note-test-a-change-kept-puts-no-position-back`, `note-test-a-failed-write-past-the-limit-leaves-the-view`, `note-test-a-refresh-past-its-time-limit-replaces-the-text` (its recorded tests, run alone) |
| `refresh-middle-ends-one-early` | `techo-note.el` | killed | shell-ert: `note-test-a-change-kept-puts-no-position-back`, `note-test-a-failed-write-past-the-limit-leaves-the-view`, `note-test-a-refresh-past-its-time-limit-replaces-the-text` (its recorded tests, run alone) |
| `refresh-suffix-not-trimmed` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text`, `note-test-a-small-change-of-a-large-note-keeps-the-view`, `note-test-the-middle-of-two-texts` (its recorded tests, run alone) |
| `refresh-view-after-the-middle-not-moved` | `techo-note.el` | killed | shell-ert: `note-test-a-refresh-past-its-time-limit-replaces-the-text` (its recorded tests, run alone) |
| `refresh-view-lost-at-a-cancel` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-write-past-the-limit-leaves-the-view` (its recorded tests, run alone) |
| `trash-kept-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-cut-move-at-two-different-files-deletes-neither` (its recorded tests, run alone) |
| `archive-taken-as-trash` | `techo-sync.el` | killed | shell-ert: `sync-test-a-poll-during-a-catch-up-read-reads-the-note-once`, `sync-test-an-archive-or-a-move-holds-only-its-note`, `sync-test-an-archived-note-is-read-once-per-revision` (its recorded tests, run alone) |
| `write-target-refuses-trash` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-from-before-the-trash-moves-it-back` (its recorded tests, run alone) |
| `trashed-hold-not-kept-by-the-judge` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trashed-note-with-a-local-edit-stays-behind-saying-so` (its recorded tests, run alone) |
| `agenda-asks-a-remote-name` | `techo-sync.el` | killed | shell-ert: `sync-test-the-trashed-words-say-org-agenda-files-names-it` (its recorded tests, run alone) |
| `trash-with-an-edit-not-said` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trashed-note-with-a-local-edit-stays-behind-saying-so`, `sync-test-what-the-feed-does-with-an-item` (its recorded tests, run alone) |
| `move-owed-ignores-a-local-edit` | `techo-sync.el` | killed | shell-ert: `sync-test-a-purged-note-with-an-unsent-edit-stays`, `sync-test-move-owed-none-while-the-note-holds-itself` (its recorded tests, run alone) |
| `move-owed-ignores-settle` | `techo-sync.el` | killed | shell-ert: `sync-test-move-owed-none-while-to-settle` (its recorded tests, run alone) |
| `move-owed-never-untrash` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-waits-for-a-buffer-on-the-target`, `sync-test-a-note-reached-through-a-link-moves-its-target`, `sync-test-a-purged-note-read-again-after-a-restore-comes-back` (its recorded tests, run alone) |
| `move-owed-ignores-an-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-move-owed-none-while-an-intent-stands` (its recorded tests, run alone) |
| `trash-name-ignores-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-taken-trash-name-takes-the-id`, `sync-test-trash-name-none-when-both-are-taken`, `sync-test-trash-name-takes-the-id-when-taken` (its recorded tests, run alone) |
| `read-404-marked-purged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-read-404-moves-nothing` (its recorded tests, run alone) |
| `purged-not-marked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-file-changed-on-disk-stays-at-a-purge`, `sync-test-a-gone-note-is-not-undone-nor-taken` (its recorded tests, run alone) |
| `gone-said-at-a-purge` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-purged-note-moves-to-its-local-trash` (its recorded tests, run alone) |
| `purged-kept-after-come-back` | `techo-sync.el` | killed | shell-ert: `sync-test-a-purged-note-shown-alive-comes-back-and-moves-back` (its recorded tests, run alone) |
| `purged-kept-after-settle` | `techo-sync.el` | killed | shell-ert: `sync-test-a-purged-note-read-again-after-a-restore-comes-back` (its recorded tests, run alone) |
| `purge-moves-nothing-at-once` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-file-changed-on-disk-stays-at-a-purge`, `sync-test-a-gone-note-is-not-undone-nor-taken` (its recorded tests, run alone) |
| `purged-in-the-trash-not-said` | `techo-sync.el` | killed | shell-ert: `sync-test-a-purge-of-a-note-in-the-trash-moves-nothing` (its recorded tests, run alone) |
| `purged-held-not-said` | `techo-sync.el` | killed | shell-ert: `sync-test-a-purged-note-with-an-unsent-edit-stays` (its recorded tests, run alone) |
| `owed-moves-not-run-at-poll` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-cut-move-whose-names-or-directory-are-gone-keeps-its-intent`, `sync-test-a-deleted-node-marks-its-note-gone` (its recorded tests, run alone) |
| `move-after-the-write-not-at-once` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-from-before-the-trash-moves-it-back` (its recorded tests, run alone) |
| `move-ignores-a-gone-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-move-problem-a-directory-gone` (its recorded tests, run alone) |
| `move-ignores-a-gone-file` | `techo-sync.el` | killed | shell-ert: `sync-test-move-problem-the-file-gone` (its recorded tests, run alone) |
| `move-ignores-both-names-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-taken-trash-name-takes-the-id`, `sync-test-move-problem-both-trash-names-taken` (its recorded tests, run alone) |
| `move-ignores-buffers` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-move-waits-for-an-open-buffer` (its recorded tests, run alone) |
| `move-ignores-the-target-buffer` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-waits-for-a-buffer-on-the-target` (its recorded tests, run alone) |
| `move-ignores-auto-save` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-waits-for-a-newer-auto-save`, `sync-test-move-problem-a-newer-auto-save` (its recorded tests, run alone) |
| `move-ignores-a-hard-link` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-waits-for-a-second-name-or-a-read-only-directory`, `sync-test-move-problem-a-second-name` (its recorded tests, run alone) |
| `move-ignores-a-read-only-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-waits-for-a-second-name-or-a-read-only-directory`, `sync-test-move-problem-a-read-only-directory` (its recorded tests, run alone) |
| `move-ignores-changed-bytes` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-changed-on-disk-stays-at-a-purge`, `sync-test-move-problem-bytes-not-those-agreed` (its recorded tests, run alone) |
| `move-back-ignores-a-taken-name` | `techo-sync.el` | killed | shell-ert: `sync-test-move-problem-a-taken-name-is-never-overwritten`, `sync-test-untrash-never-overwrites-a-file-on-its-name` (its recorded tests, run alone) |
| `edited-trash-words-not-said` | `techo-sync.el` | killed | shell-ert: `sync-test-an-edited-trash-file-holds-a-write-into-it-saying-the-way-out` (its recorded tests, run alone) |
| `move-inside-a-transaction` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-inside-a-transaction-is-refused` (its recorded tests, run alone) |
| `move-lock-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-the-move-is-lost-with-the-lock` (its recorded tests, run alone) |
| `move-before-its-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-kill-after-the-move-intent-is-taken-up`, `sync-test-a-kill-inside-the-move-is-acknowledged-at-open`, `sync-test-a-move-intent-is-recovered-at-open-and-at-the-poll` (its recorded tests, run alone) |
| `move-sync-failure-acknowledged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-intent-is-recovered-at-open-and-at-the-poll` (its recorded tests, run alone) |
| `failed-move-left-undecided` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-put-at-the-old-name-during-the-move-is-kept`, `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll` (its recorded tests, run alone) |
| `trash-file-enrolled` | `techo-sync.el` | killed | shell-ert: `sync-test-a-purged-note-moves-to-its-local-trash`, `sync-test-a-trashed-note-moves-to-its-local-trash`, `sync-test-an-untrashed-note-moves-back` (its recorded tests, run alone) |
| `untrash-not-enrolled` | `techo-sync.el` | killed | shell-ert: `sync-test-an-untrashed-note-moves-back` (its recorded tests, run alone) |
| `untrash-hook-not-added` | `techo-sync.el` | killed | shell-ert: `sync-test-an-untrashed-note-moves-back` (its recorded tests, run alone) |
| `move-ack-keeps-no-origin` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-a-kill-after-the-move-acknowledgement-reads-the-page-again` (its recorded tests, run alone) |
| `move-intent-recovered-as-a-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-kill-inside-the-move-is-acknowledged-at-open`, `sync-test-a-move-intent-is-recovered-at-open-and-at-the-poll` (its recorded tests, run alone) |
| `move-recovery-keeps-the-second-name` | `techo-sync.el` | killed | shell-ert: `sync-test-a-kill-inside-the-move-is-acknowledged-at-open` (its recorded tests, run alone) |
| `move-recovery-sync-skipped` | `techo-sync.el` | killed | shell-ert: `sync-test-a-kill-inside-the-move-is-acknowledged-at-open`, `sync-test-a-move-intent-is-recovered-at-open-and-at-the-poll` (its recorded tests, run alone) |
| `move-recovery-lock-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-recovery-decides-nothing-once-the-lock-is-lost` (its recorded tests, run alone) |
| `move-intent-words-as-a-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-intent-is-recovered-at-open-and-at-the-poll` (its recorded tests, run alone) |
| `name-is-the-trash-file` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-a-kill-inside-the-move-is-acknowledged-at-open` (its recorded tests, run alone) |
| `behind-not-found-by-the-old-name` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-the-words-keep-the-persons-file-name` (its recorded tests, run alone) |
| `agenda-never-said` | `techo-sync.el` | killed | shell-ert: `sync-test-the-trashed-words-say-org-agenda-files-names-it` (its recorded tests, run alone) |
| `agenda-said-though-skipped` | `techo-sync.el` | killed | shell-ert: `sync-test-the-trashed-words-say-org-agenda-files-names-it` (its recorded tests, run alone) |
| `leftovers-only-beside-enrolled` | `techo-sync.el` | killed | shell-ert: `sync-test-leftovers-are-removed-beside-a-local-trash` (its recorded tests, run alone) |
| `trash-taken-from-the-op` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-and-untrash-in-one-page-move-nothing` (its recorded tests, run alone) |
| `note-move-reentry-unguarded` | `techo-note.el` | killed | shell-ert: `note-test-move-inside-a-write-is-refused` (its recorded tests, run alone) |
| `move-clobbers` | `techo-note.el` | killed | shell-ert: `note-test-move-never-clobbers` (its recorded tests, run alone) |
| `move-no-directory-sync` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-sync-after-the-move-signals-moved`, `note-test-move-inside-a-write-is-refused`, `note-test-move-renames-and-syncs-the-directory` (its recorded tests, run alone) |
| `move-leaves-the-old-name` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-sync-after-the-move-signals-moved`, `note-test-move-inside-a-write-is-refused`, `note-test-move-renames-and-syncs-the-directory` (its recorded tests, run alone) |
| `move-owed-purged-not-away` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-file-changed-on-disk-stays-at-a-purge`, `sync-test-a-gone-note-is-not-undone-nor-taken` (its recorded tests, run alone) |
| `trash-name-not-as-org-archive` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-gone-note-is-not-undone-nor-taken`, `sync-test-a-kill-after-the-move-acknowledgement-reads-the-page-again` (its recorded tests, run alone) |
| `move-held-by-one-name` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-file-changed-on-disk-stays-at-a-purge`, `sync-test-a-gone-note-is-not-undone-nor-taken` (its recorded tests, run alone) |
| `move-problem-ignores-buffers` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-node-marks-its-note-gone`, `sync-test-a-move-waits-for-a-buffer-on-the-target`, `sync-test-a-move-waits-for-an-open-buffer` (its recorded tests, run alone) |
| `move-recovery-one-file-not-finished` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-on-one-file-is-finished`, `sync-test-a-kill-inside-the-move-is-acknowledged-at-open`, `sync-test-move-recovery-finishes-one-file` (its recorded tests, run alone) |
| `move-recovery-new-name-retired` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-kill-inside-the-move-is-acknowledged-at-open`, `sync-test-a-move-intent-is-recovered-at-open-and-at-the-poll` (its recorded tests, run alone) |
| `move-recovery-old-name-acknowledged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-kill-after-the-move-intent-is-taken-up`, `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll` (its recorded tests, run alone) |
| `move-recovery-two-files-retired` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-two-different-files-deletes-neither`, `sync-test-a-file-put-at-the-old-name-during-the-move-is-kept`, `sync-test-move-recovery-keeps-an-intent-with-two-files` (its recorded tests, run alone) |
| `move-recovery-nothing-there-retired` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-whose-names-or-directory-are-gone-keeps-its-intent`, `sync-test-move-recovery-keeps-an-intent-with-nothing-there` (its recorded tests, run alone) |
| `move-recovery-same-file-by-presence` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-two-different-files-deletes-neither`, `sync-test-a-file-put-at-the-old-name-during-the-move-is-kept` (its recorded tests, run alone) |
| `move-recovery-two-files-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-two-different-files-deletes-neither`, `sync-test-a-file-put-at-the-old-name-during-the-move-is-kept` (its recorded tests, run alone) |
| `move-recovery-absence-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-whose-names-or-directory-are-gone-keeps-its-intent` (its recorded tests, run alone) |
| `absence-words-ignore-the-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-whose-names-or-directory-are-gone-keeps-its-intent` (its recorded tests, run alone) |
| `moved-back-edit-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-save-during-an-unacknowledged-move-back-is-told` (its recorded tests, run alone) |
| `note-move-unlinks-another-file` | `techo-note.el` | killed | shell-ert: `note-test-move-never-unlinks-a-file-put-at-the-old-name`, `sync-test-a-file-put-at-the-old-name-during-the-move-is-kept` (its recorded tests, run alone) |
| `state-only-item-written` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-put-at-the-old-name-during-the-move-is-kept`, `sync-test-a-kill-after-the-page-is-read-reads-it-again`, `sync-test-a-move-back-onto-a-note-s-file-says-whose-it-is` (its recorded tests, run alone) |
| `state-only-ignores-the-tags` | `techo-sync.el` | killed | shell-ert: `sync-test-a-tags-item-is-written-not-taken-as-state-alone` (its recorded tests, run alone) |
| `state-only-taken-over-an-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-item-waits-for-a-write-not-acknowledged` (its recorded tests, run alone) |
| `state-taken-without-the-lock` | `techo-sync.el` | killed | shell-ert: `sync-test-the-state-is-taken-only-under-the-lock` (its recorded tests, run alone) |
| `state-taken-keeps-the-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-after-an-archive-settles-the-note-behind`, `sync-test-a-trash-read-at-a-catch-up-writes-nothing` (its recorded tests, run alone) |
| `state-only-read-written` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-read-at-a-catch-up-writes-nothing` (its recorded tests, run alone) |
| `state-only-read-ignores-the-body` | `techo-sync.el` | killed | shell-ert: `sync-test-a-block-found-at-the-write-stops-it-before-the-intent`, `sync-test-a-block-is-kept-till-its-cause-is-gone`, `sync-test-a-blocked-write-holds-only-its-note` (its recorded tests, run alone) |
| `state-only-read-over-an-edit` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-read-after-the-note-changed-is-not-taken-so` (its recorded tests, run alone) |
| `state-only-read-over-an-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-read-after-the-note-changed-is-not-taken-so` (its recorded tests, run alone) |
| `trashed-refusal-said-as-any` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-of-a-note-trashed-while-open-says-it-is-in-the-trash` (its recorded tests, run alone) |
| `trashed-held-unsaid-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-of-a-note-trashed-while-open-says-it-is-in-the-trash` (its recorded tests, run alone) |
| `forget-misses-a-note-in-its-trash` | `techo-sync.el` | killed | shell-ert: `sync-test-forget-finds-a-note-in-its-trash-by-either-name` (its recorded tests, run alone) |
| `forget-says-a-stranger-was-synced` | `techo-sync.el` | killed | shell-ert: `sync-test-forget-finds-a-note-in-its-trash-by-either-name` (its recorded tests, run alone) |
| `resume-misses-a-note-in-its-trash` | `techo-sync.el` | killed | shell-ert: `sync-test-commands-find-a-note-in-its-trash-by-its-own-name` (its recorded tests, run alone) |
| `resolve-misses-a-note-in-its-trash` | `techo-sync.el` | killed | shell-ert: `sync-test-commands-find-a-note-in-its-trash-by-its-own-name` (its recorded tests, run alone) |
| `undo-misses-a-note-in-its-trash` | `techo-sync.el` | killed | shell-ert: `sync-test-commands-find-a-note-in-its-trash-by-its-own-name` (its recorded tests, run alone) |
| `purge-after-a-404-not-confirmed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-purge-confirmed-after-a-read-404-moves-the-file` (its recorded tests, run alone) |
| `trash-name-ignores-other-records` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-name-another-note-holds-is-not-taken-again` (its recorded tests, run alone) |
| `claimer-counts-its-own-record` | `techo-sync.el` | killed | shell-ert: `sync-test-a-cut-move-at-its-new-name-is-acknowledged-whatever-its-bytes`, `sync-test-a-cut-move-at-its-old-name-is-retired`, `sync-test-a-cut-move-at-two-different-files-deletes-neither` (its recorded tests, run alone) |
| `taken-kind-same-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-back-onto-a-note-s-file-says-whose-it-is` (its recorded tests, run alone) |
| `taken-kind-note-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-back-onto-a-note-s-file-says-whose-it-is` (its recorded tests, run alone) |
| `taken-kind-claimed-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-back-onto-a-note-s-file-says-whose-it-is` (its recorded tests, run alone) |
| `refused-move-tried-every-tick` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll` (its recorded tests, run alone) |
| `refused-move-not-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll` (its recorded tests, run alone) |
| `person-poll-not-retrying` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll` (its recorded tests, run alone) |
| `sign-in-not-retrying` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll` (its recorded tests, run alone) |
| `unmoved-unsaid-behind` | `techo-sync.el` | killed | shell-ert: `sync-test-a-move-the-file-system-refuses-waits-for-a-person-s-poll` (its recorded tests, run alone) |
| `kept-words-of-a-review-are-its-ways-out` | `techo-sync.el` | killed | shell-ert: `sync-test-the-purge-of-a-note-in-review-says-its-ways-out-no-longer-work` (its recorded tests, run alone) |
| `trash-file-gone-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-file-gone-from-disk-is-said-so` (its recorded tests, run alone) |
| `move-error-said-as-a-write` | `techo-sync.el` | killed | shell-ert: `sync-test-an-error-deciding-a-move-says-the-move` (its recorded tests, run alone) |
| `missing-not-listed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-brings-a-deleted-file-back`, `sync-test-missing-entries-deleted`, `sync-test-missing-keys-visit-restore-and-list-again` (its recorded tests, run alone) |
| `missing-unavailable-as-deleted` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-precedence`, `sync-test-missing-entries-unavailable`, `sync-test-missing-judges-the-directory-cheaply` (its recorded tests, run alone) |
| `missing-gone-not-listed` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-gone`, `sync-test-missing-entries-precedence`, `sync-test-restore-answers-that-write-nothing` (its recorded tests, run alone) |
| `missing-held-not-listed` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-held`, `sync-test-missing-entries-precedence`, `sync-test-missing-lists-a-move-the-file-system-refused-as-held` (its recorded tests, run alone) |
| `missing-purged-not-listed` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-precedence`, `sync-test-missing-entries-purged`, `sync-test-missing-says-what-behind-says-of-a-local-trash` (its recorded tests, run alone) |
| `missing-trashed-not-listed` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-precedence`, `sync-test-missing-entries-trashed`, `sync-test-missing-keys-visit-restore-and-list-again` (its recorded tests, run alone) |
| `missing-held-above-unavailable` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-precedence` (its recorded tests, run alone) |
| `missing-purged-above-held` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-precedence`, `sync-test-missing-entries-purged` (its recorded tests, run alone) |
| `missing-trashed-above-purged` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-precedence`, `sync-test-missing-entries-purged`, `sync-test-missing-entries-trashed` (its recorded tests, run alone) |
| `missing-gone-above-trashed` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-gone`, `sync-test-missing-entries-precedence` (its recorded tests, run alone) |
| `missing-deleted-above-gone` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-deleted`, `sync-test-missing-entries-gone`, `sync-test-missing-entries-precedence` (its recorded tests, run alone) |
| `missing-lost-file-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-purged`, `sync-test-missing-entries-trashed` (its recorded tests, run alone) |
| `missing-purged-own-words` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-purged`, `sync-test-missing-says-what-behind-says-of-a-local-trash` (its recorded tests, run alone) |
| `missing-trashed-own-words` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-trashed`, `sync-test-missing-keys-visit-restore-and-list-again`, `sync-test-missing-says-what-behind-says-of-a-local-trash` (its recorded tests, run alone) |
| `missing-looks-in-a-remote-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-judges-the-directory-cheaply`, `sync-test-missing-never-looks-in-a-remote-directory` (its recorded tests, run alone) |
| `missing-unreadable-as-there` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-judges-the-directory-cheaply`, `sync-test-restore-refuses-an-unavailable-directory` (its recorded tests, run alone) |
| `missing-held-ignores-a-refused-move` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-lists-a-move-the-file-system-refused-as-held` (its recorded tests, run alone) |
| `missing-empty-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-keys-visit-restore-and-list-again`, `sync-test-missing-lists-a-deleted-file-and-sends-nothing` (its recorded tests, run alone) |
| `missing-not-listed-again` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-keys-visit-restore-and-list-again` (its recorded tests, run alone) |
| `missing-visit-of-a-deleted-file-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-keys-visit-restore-and-list-again` (its recorded tests, run alone) |
| `missing-restores-any-row` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-keys-visit-restore-and-list-again` (its recorded tests, run alone) |
| `deleted-words-name-no-command` | `techo-sync.el` | killed | shell-ert: `sync-test-a-gone-file-holds-only-its-note`, `sync-test-restore-takes-a-newer-revision-waiting` (its recorded tests, run alone) |
| `enrol-takes-a-trash-file` | `techo-sync.el` | killed | shell-ert: `sync-test-enrol-refuses-a-local-trash-file` (its recorded tests, run alone) |
| `restore-ignores-a-file-there` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-never-replaces-a-file-made-meanwhile`, `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-a-file-that-is-there` (its recorded tests, run alone) |
| `restore-ignores-an-unavailable-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-never-looks-in-a-remote-directory`, `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-an-unavailable-directory` (its recorded tests, run alone) |
| `restore-ignores-a-buffer` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-a-buffer-on-the-path` (its recorded tests, run alone) |
| `restore-ignores-a-read-only-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-a-read-only-directory` (its recorded tests, run alone) |
| `restore-of-a-purged-node` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-a-gone-or-purged-note` (its recorded tests, run alone) |
| `restore-of-a-gone-node` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-a-gone-or-purged-note` (its recorded tests, run alone) |
| `restore-of-a-note-in-its-trash` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-a-trashed-note` (its recorded tests, run alone) |
| `restore-of-a-trashed-base` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-a-trashed-note` (its recorded tests, run alone) |
| `restore-sent-signed-out` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause`, `sync-test-restore-refuses-signed-out-or-a-file-not-synced` (its recorded tests, run alone) |
| `restore-over-a-stop` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds`, `sync-test-restore-refuses-an-unsent-save-a-request-out-or-a-stop` (its recorded tests, run alone) |
| `restore-over-two-files` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds` (its recorded tests, run alone) |
| `restore-over-a-review` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds` (its recorded tests, run alone) |
| `restore-over-an-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds` (its recorded tests, run alone) |
| `restore-of-a-create` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds` (its recorded tests, run alone) |
| `restore-over-a-request-out` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds`, `sync-test-restore-refuses-an-unsent-save-a-request-out-or-a-stop` (its recorded tests, run alone) |
| `restore-with-an-unsent-save` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds` (its recorded tests, run alone) |
| `restore-over-a-given-up-request` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds` (its recorded tests, run alone) |
| `restore-over-a-request-not-settled` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds` (its recorded tests, run alone) |
| `restore-of-a-dangling-link-not-found` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-never-looks-in-a-remote-directory`, `sync-test-restore-refuses-a-file-that-is-there` (its recorded tests, run alone) |
| `restore-asked-twice` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-asked-twice-reads-once` (its recorded tests, run alone) |
| `restore-queued-words-hide-the-wait` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-during-the-wait` (its recorded tests, run alone) |
| `restore-not-sent-by-the-pump` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-of-a-note-forgotten-meanwhile-sends-nothing`, `sync-test-a-restore-waiting-out-the-wait-is-busy`, `sync-test-missing-keys-visit-restore-and-list-again` (its recorded tests, run alone) |
| `restore-not-counted-busy` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-waiting-out-the-wait-is-busy` (its recorded tests, run alone) |
| `restore-of-a-forgotten-note-read` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-of-a-note-forgotten-meanwhile-sends-nothing` (its recorded tests, run alone) |
| `restore-takes-an-old-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-read-from-a-database-left-behind-writes-nothing` (its recorded tests, run alone) |
| `restore-takes-another-mark` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-answers-that-write-nothing` (its recorded tests, run alone) |
| `restore-401-as-no-answer` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-answers-that-write-nothing` (its recorded tests, run alone) |
| `restore-no-answer-as-a-refusal` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-answers-that-write-nothing` (its recorded tests, run alone) |
| `restore-404-not-gone` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-answers-that-write-nothing` (its recorded tests, run alone) |
| `restore-not-judged-again-at-the-answer` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-never-replaces-a-file-made-meanwhile` (its recorded tests, run alone) |
| `restore-writes-a-trashed-node` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-node-problem-each-cause`, `sync-test-restore-refuses-a-trashed-note` (its recorded tests, run alone) |
| `restore-writes-an-archived-node` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-node-problem-each-cause`, `sync-test-restore-refuses-an-archived-node` (its recorded tests, run alone) |
| `restore-writes-a-tags-line-for-none` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-during-the-wait`, `sync-test-restore-is-recovered-after-a-kill-after-its-intent`, `sync-test-restore-is-recovered-after-a-kill-inside-its-write` (its recorded tests, run alone) |
| `restore-lock-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-the-restore-is-lost-with-the-lock` (its recorded tests, run alone) |
| `restore-before-its-intent` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-held-by-an-edited-buffer-at-the-open`, `sync-test-restore-is-recovered-after-a-kill-after-its-intent`, `sync-test-restore-is-recovered-after-a-kill-and-a-change-keeps-the-file` (its recorded tests, run alone) |
| `restore-intent-as-a-write` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-is-recovered-after-a-kill-after-its-intent`, `sync-test-restore-is-recovered-after-a-kill-and-a-change-keeps-the-file`, `sync-test-restore-is-recovered-after-a-kill-before-its-acknowledgement` (its recorded tests, run alone) |
| `restore-overwrites-a-file` | `techo-note.el` | killed | shell-ert: `note-test-create-never-replaces`, `sync-test-restore-never-replaces-a-file-made-meanwhile` (its recorded tests, run alone) |
| `restore-sync-failure-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-whose-sync-failed-is-acknowledged-at-the-poll` (its recorded tests, run alone) |
| `restore-failure-left-undecided` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-never-replaces-a-file-made-meanwhile`, `sync-test-restore-that-fails-before-the-file-says-why` (its recorded tests, run alone) |
| `restore-failure-over-a-file-not-decided` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-never-replaces-a-file-made-meanwhile` (its recorded tests, run alone) |
| `restore-not-settled` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-of-a-note-to-settle-settles-it` (its recorded tests, run alone) |
| `restore-done-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-writes-the-servers-version-and-rests` (its recorded tests, run alone) |
| `restore-recovery-retires-silently` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-is-recovered-after-a-kill-after-its-intent` (its recorded tests, run alone) |
| `restore-recovery-drops-as-a-write` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-is-recovered-after-a-kill-and-a-change-keeps-the-file`, `sync-test-restore-never-replaces-a-file-made-meanwhile` (its recorded tests, run alone) |
| `restore-recovery-done-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-is-recovered-after-a-kill-before-its-acknowledgement`, `sync-test-restore-is-recovered-after-a-kill-inside-its-write`, `sync-test-restore-whose-sync-failed-is-acknowledged-at-the-poll` (its recorded tests, run alone) |
| `create-leaves-the-temporary-name` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-sync-after-the-create-signals-made`, `note-test-create-makes-the-file-and-syncs-the-directory`, `sync-test-restore-is-recovered-after-a-kill-inside-its-write` (its recorded tests, run alone) |
| `create-no-directory-sync` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-sync-after-the-create-signals-made`, `note-test-create-makes-the-file-and-syncs-the-directory`, `sync-test-restore-whose-sync-failed-is-acknowledged-at-the-poll` (its recorded tests, run alone) |
| `create-reentry-unguarded` | `techo-note.el` | killed | shell-ert: `note-test-create-inside-a-write-is-refused` (its recorded tests, run alone) |
| `create-mode-private` | `techo-note.el` | killed | shell-ert: `note-test-create-makes-the-file-and-syncs-the-directory` (its recorded tests, run alone) |
| `create-failed-sync-as-a-failed-write` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-sync-after-the-create-signals-made`, `sync-test-restore-whose-sync-failed-is-acknowledged-at-the-poll` (its recorded tests, run alone) |
| `missing-empty-as-there` | `techo-sync.el` | killed | shell-ert: `sync-test-an-empty-directory-holds-its-restore-but-the-prefix`, `sync-test-missing-judges-the-directory-cheaply` (its recorded tests, run alone) |
| `restore-anyway-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-an-empty-directory-holds-its-restore-but-the-prefix`, `sync-test-restore-problem-each-cause` (its recorded tests, run alone) |
| `restore-anyway-over-any-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause` (its recorded tests, run alone) |
| `restore-anyway-forgotten-at-the-answer` | `techo-sync.el` | killed | shell-ert: `sync-test-an-empty-directory-holds-its-restore-but-the-prefix` (its recorded tests, run alone) |
| `restore-anyway-not-looked-in` | `techo-sync.el` | killed | shell-ert: `sync-test-an-empty-directory-holds-its-restore-but-the-prefix` (its recorded tests, run alone) |
| `restore-command-drops-the-prefix` | `techo-sync.el` | killed | shell-ert: `sync-test-an-empty-directory-holds-its-restore-but-the-prefix` (its recorded tests, run alone) |
| `missing-restore-drops-the-prefix` | `techo-sync.el` | killed | shell-ert: `sync-test-an-empty-directory-holds-its-restore-but-the-prefix` (its recorded tests, run alone) |
| `gone-file-words-ignore-the-directory` | `techo-sync.el` | killed | shell-ert: `sync-test-an-empty-directory-holds-its-restore-but-the-prefix` (its recorded tests, run alone) |
| `deleted-words-ignore-the-hold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-file-of-a-note-in-merging-says-what-holds-it`, `sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it` (its recorded tests, run alone) |
| `behind-misses-a-deleted-file` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-file-of-a-note-in-merging-says-what-holds-it`, `sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it` (its recorded tests, run alone) |
| `deleted-here-of-a-note-away` | `techo-sync.el` | killed | shell-ert: `sync-test-a-trash-file-gone-from-disk-is-said-so` (its recorded tests, run alone) |
| `missing-deleted-ignores-the-hold` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-file-of-a-note-in-merging-says-what-holds-it`, `sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it`, `sync-test-missing-entries-deleted` (its recorded tests, run alone) |
| `restore-over-a-merge-as-an-unsent-edit` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-file-of-a-note-in-merging-says-what-holds-it`, `sync-test-missing-entries-deleted`, `sync-test-restore-problem-what-the-record-holds` (its recorded tests, run alone) |
| `restore-over-a-refused-save-as-an-unsent-edit` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-what-the-record-holds`, `sync-test-restore-refuses-an-unsent-save-a-request-out-or-a-stop` (its recorded tests, run alone) |
| `resolve-deleted-as-unreadable` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-file-of-a-note-in-review-says-what-holds-it` (its recorded tests, run alone) |
| `undo-deleted-as-unreadable` | `techo-sync.el` | killed | shell-ert: `sync-test-an-undo-of-a-deleted-file-says-so` (its recorded tests, run alone) |
| `restore-answer-skips-the-sync` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-read-under-a-new-mark-brings-the-sync` (its recorded tests, run alone) |
| `missing-visit-asks-a-remote-name` | `techo-sync.el` | killed | shell-ert: `sync-test-ret-on-a-remote-row-asks-tramp-nothing` (its recorded tests, run alone) |
| `restore-ignores-a-buffer-at-the-answer` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-opened-while-the-restore-is-read-holds-it` (its recorded tests, run alone) |
| `restore-ignores-a-buffer-not-the-note` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-opened-after-the-deletion-is-to-be-killed`, `sync-test-a-buffer-opened-while-the-restore-is-read-holds-it`, `sync-test-restore-problem-each-cause` (its recorded tests, run alone) |
| `restore-says-save-to-any-buffer` | `techo-sync.el` | killed | shell-ert: `sync-test-a-buffer-opened-after-the-deletion-is-to-be-killed`, `sync-test-a-buffer-opened-while-the-restore-is-read-holds-it` (its recorded tests, run alone) |
| `restore-dropped-when-sent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-whose-pump-event-rolled-back-is-sent-again`, `sync-test-restore-asked-twice-reads-once` (its recorded tests, run alone) |
| `enrol-refuses-a-name-a-trash-would-take` | `techo-sync.el` | killed | shell-ert: `sync-test-enrol-refuses-a-local-trash-file` (its recorded tests, run alone) |
| `restore-link-refusal-as-any-failure` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-that-fails-before-the-file-says-why` (its recorded tests, run alone) |
| `create-link-refusal-as-a-file-error` | `techo-note.el` | killed | shell-ert: `sync-test-restore-that-fails-before-the-file-says-why` (its recorded tests, run alone) |
| `restore-writes-a-node-not-in-org` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-of-a-node-not-in-org-says-so`, `sync-test-restore-node-problem-each-cause` (its recorded tests, run alone) |
| `restore-of-a-base-not-in-org` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-problem-each-cause` (its recorded tests, run alone) |
| `restore-says-the-refusal-rule` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-of-a-title-org-cannot-hold-says-so` (its recorded tests, run alone) |
| `unwritable-title-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-of-a-title-org-cannot-hold-says-so`, `sync-test-restore-text-refusals-are-said-plainly` (its recorded tests, run alone) |
| `unwritable-body-title-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-restore-text-refusals-are-said-plainly` (its recorded tests, run alone) |
| `restores-dropped-unsaid-at-close` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-lost-with-the-session-or-a-logout-is-said` (its recorded tests, run alone) |
| `restores-dropped-unsaid-at-logout` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-lost-with-the-session-or-a-logout-is-said` (its recorded tests, run alone) |
| `restore-stalled-sync-unsaid` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-behind-a-stalled-sync-says-how-to-go-on` (its recorded tests, run alone) |
| `missing-lost-words-ignore-the-record` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-entries-gone`, `sync-test-missing-entries-purged`, `sync-test-missing-entries-trashed` (its recorded tests, run alone) |
| `restore-done-keeps-the-list` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-refreshes-an-open-missing-list`, `sync-test-missing-keys-visit-restore-and-list-again` (its recorded tests, run alone) |
| `recovery-done-keeps-the-list` | `techo-sync.el` | killed | shell-ert: `sync-test-a-restore-recovered-at-the-open-refreshes-an-open-list` (its recorded tests, run alone) |
| `missing-header-says-only-why` | `techo-sync.el` | killed | shell-ert: `sync-test-missing-lists-a-deleted-file-and-sends-nothing` (its recorded tests, run alone) |
