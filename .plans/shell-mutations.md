# Slice 0k's shell: mutation evidence

Mutants of the shell's production Elisp, [techo-note.el](../techo-note.el),
[techo-http.el](../techo-http.el), [techo-sync.el](../techo-sync.el) and
[techo-store.el](../techo-store.el), each run against the shell's ERT suites:
[techo-note-test.el](../test/techo-note-test.el) (held to the Org contract's prototype),
[techo-http-test.el](../test/techo-http-test.el) (url.el against a loopback server
written in the spec) and
[techo-sync-test.el](../test/techo-sync-test.el) (the shell through a fake transport).
No Techo server: the end-to-end run and its deliberate breakages are
[one-note.md](one-note.md)'s.

103 mutants: 101 killed, 2 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `shell-ert` 84 tests.

## Survivors

| Mutant | File | Left to |
|---|---|---|
| `sync-no-resend-cap` | `techo-sync.el` | equivalent since M1r2's round 2: the create table's budget row now stalls every create, covered or not, and the shell counts that budget in the same resends, so the table stalls the Note before this cap would stop it; the cap stays as a backstop. |
| `store-ids-unsorted` | `techo-store.el` | equivalent here: the order only picks which of two Notes due at once goes first, and no rule of this slice orders Notes; M1's operation queue (operations.md) does, with specs of its own. |

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `note-at-dropped` | `techo-note.el` | killed | shell-ert: `note-test-agrees-with-the-prototype`, `note-test-injects-a-remote-value`, `note-test-injects-props-and-a-first-title` and 3 more |
| `note-title-not-trimmed` | `techo-note.el` | killed | shell-ert: `note-test-agrees-with-the-prototype`, `note-test-enrols-a-plain-file`, `note-test-holds-every-script` and 11 more |
| `note-techo-id-in-slice` | `techo-note.el` | killed | shell-ert: `note-test-names-each-slice-limit` |
| `note-title-twice-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-agrees-with-the-prototype`, `note-test-contract-refusals` |
| `note-tags-never-written` | `techo-note.el` | killed | shell-ert: `note-test-holds-every-script`, `note-test-injects-a-remote-value`, `note-test-injects-props-and-a-first-title` and 5 more |
| `note-new-title-last` | `techo-note.el` | killed | shell-ert: `note-test-injects-props-and-a-first-title` |
| `note-body-clock-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-inject-refuses-what-org-would-misread` |
| `note-enrol-no-content-type` | `techo-note.el` | killed | shell-ert: `note-test-enrols-a-plain-file` |
| `note-crlf-accepted` | `techo-note.el` | killed | shell-ert: `note-test-decodes-strict-utf-8` |
| `note-coding-cookie-ignored` | `techo-note.el` | killed | shell-ert: `note-test-reads-a-file-and-refuses-a-cookie` |
| `note-decoded-as-latin-1` | `techo-note.el` | killed | shell-ert: `note-test-decodes-strict-utf-8`, `note-test-holds-every-script`, `note-test-reads-a-file-and-refuses-a-cookie` |
| `note-mode-not-kept` | `techo-note.el` | killed | shell-ert: `note-test-writes-exact-bytes-with-no-hook` |
| `note-changed-underneath-unchecked` | `techo-note.el` | killed | shell-ert: `note-test-write-refuses-a-file-changed-since-the-read` |
| `note-no-directory-sync` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-sync-says-the-file-is-replaced`, `note-test-writes-exact-bytes-with-no-hook`, `sync-test-a-failed-sync-after-the-rename-is-agreed` |
| `note-failed-sync-is-a-failed-write` | `techo-note.el` | killed | shell-ert: `note-test-a-failed-sync-says-the-file-is-replaced`, `sync-test-a-failed-sync-after-the-rename-is-agreed` |
| `note-buffers-by-name` | `techo-note.el` | killed | shell-ert: `note-test-finds-a-buffer-through-a-symlink` |
| `http-header-case-kept` | `techo-http.el` | killed | shell-ert: `http-test-reads-an-answer`, `http-test-reads-headers-as-url-el-leaves-them` |
| `http-crlf-only-headers` | `techo-http.el` | killed | shell-ert: `http-test-reads-headers-as-url-el-leaves-them`, `http-test-url-sends-text-that-is-not-ascii` |
| `http-invalid-json-is-nil` | `techo-http.el` | killed | shell-ert: `http-test-refuses-what-is-no-answer` |
| `http-no-content-type` | `techo-http.el` | killed | shell-ert: `http-test-builds-a-request` |
| `url-first-header-dropped` | `techo-http.el` | killed | shell-ert: `http-test-url-sends-text-that-is-not-ascii`, `sync-test-logs-in-and-keeps-the-key-out-of-logs` |
| `http-no-expect-header` | `techo-http.el` | killed | shell-ert: `http-test-writes-curl-a-config` |
| `http-vertical-tab-raw` | `techo-http.el` | killed | shell-ert: `http-test-writes-curl-a-config` |
| `http-request-changed` | `techo-http.el` | killed | shell-ert: `http-test-sends-through-the-chosen-transport`, `sync-test-a-later-session-uses-the-stored-key`, `sync-test-a-poll-during-a-page-is-kept` and 6 more |
| `http-interim-not-skipped` | `techo-http.el` | killed | shell-ert: `http-test-reads-an-answer` |
| `http-header-check-dropped` | `techo-http.el` | killed | shell-ert: `http-test-no-failure-carries-the-key`, `http-test-sendable-is-unibyte-or-refused` |
| `http-url-debug-ignored` | `techo-http.el` | killed | shell-ert: `http-test-url-refuses-while-url-debug-is-on` |
| `url-no-timeout` | `techo-http.el` | killed | shell-ert: `http-test-curl-reads-no-curlrc`, `http-test-url-closes-a-request-with-no-answer` |
| `http-curl-reads-curlrc` | `techo-http.el` | killed | shell-ert: `http-test-curl-reads-no-curlrc` |
| `http-curl-stderr-kept` | `techo-http.el` | killed | shell-ert: `http-test-no-failure-carries-the-key` |
| `sync-412-is-a-refusal` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-stops-and-reads-nothing`, `sync-test-answers-become-events` |
| `sync-refused-send-is-lost` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-transport-stops-without-the-key`, `sync-test-answers-become-events` |
| `sync-echo-always` | `techo-sync.el` | killed | shell-ert: `sync-test-facts-of-a-create-answer` |
| `sync-live-ignores-the-token` | `techo-sync.el` | killed | shell-ert: `sync-test-facts-of-a-create-answer` |
| `sync-fresh-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-stalls-and-says-log-in`, `sync-test-a-412-stops-and-reads-nothing`, `sync-test-a-copy-of-a-note-blocks-both` and 32 more |
| `sync-resume-keeps-the-count` | `techo-sync.el` | killed | shell-ert: `sync-test-counts-requests-as-the-models-do` |
| `sync-server-changed-in-place` | `techo-sync.el` | killed | shell-ert: `sync-test-effects-write-their-fields` |
| `sync-attempt-without-hash` | `techo-sync.el` | killed | shell-ert: `sync-test-effects-write-their-fields` |
| `sync-base-from-any-answer` | `techo-sync.el` | killed | shell-ert: `sync-test-values-only-for-our-own-live-answer` |
| `holds-ignores-title` | `techo-sync.el` | killed | shell-ert: `sync-test-holds-compares-every-sent-field` |
| `sync-pending-against-the-base` | `techo-sync.el` | killed | shell-ert: `sync-test-a-copy-of-a-note-blocks-both`, `sync-test-a-deleted-file-stops-the-feed-once`, `sync-test-a-failed-sync-after-the-rename-is-agreed` and 16 more |
| `sync-v7-says-4` | `techo-sync.el` | killed | shell-ert: `sync-test-enrolment-adds-a-drawer-and-a-save-sends`, `sync-test-makes-uuids` |
| `sync-cursor-bound-off-by-one` | `techo-sync.el` | killed | shell-ert: `sync-test-checks-a-page` |
| `sync-held-strictly` | `techo-sync.el` | killed | shell-ert: `sync-test-what-the-feed-does-with-an-item` |
| `pending-not-checked` | `techo-sync.el` | killed | shell-ert: `sync-test-what-the-feed-does-with-an-item` |
| `sync-in-flight-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-what-the-feed-does-with-an-item` |
| `sync-an-effect-unhandled` | `techo-sync.el` | killed | shell-ert: `sync-test-every-reachable-row-is-handled` |
| `sync-a-mark-fact-uncomputed` | `techo-sync.el` | killed | shell-ert: `sync-test-every-reachable-row-is-handled` |
| `sync-create-without-if-none-match` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-probes-then-creates` |
| `sync-probe-asks-the-node` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-probes-then-creates` |
| `sync-echo-not-logged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-probes-then-creates` |
| `sync-if-match-off-by-one` | `techo-sync.el` | killed | shell-ert: `sync-test-a-later-save-replaces`, `sync-test-a-moved-note-keeps-its-record`, `sync-test-a-second-save-while-probing-is-kept` and 1 more |
| `sync-put-without-body` | `techo-sync.el` | killed | shell-ert: `sync-test-a-copy-of-a-note-blocks-both`, `sync-test-a-later-save-replaces`, `sync-test-a-save-during-the-node-read-is-kept` and 3 more |
| `sync-412-reads-on` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-stops-and-reads-nothing` |
| `sync-refusal-not-given-up` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refusal-waits-for-a-save-that-differs` |
| `sync-stop-changes-the-state` | `techo-sync.el` | killed | shell-ert: `sync-test-a-412-stops-and-reads-nothing`, `sync-test-a-create-with-no-answer-stops-after-the-cap`, `sync-test-a-handler-error-stops-the-note-to-resume` and 5 more |
| `sync-partial-save-kept` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-is-taken-whole-or-not-at-all` |
| `sync-only-the-first-change` | `techo-sync.el` | killed | shell-ert: `sync-test-a-later-save-replaces`, `sync-test-a-refusal-waits-for-a-save-that-differs`, `sync-test-a-save-is-taken-whole-or-not-at-all` and 1 more |
| `sync-415-is-a-fault` | `techo-sync.el` | killed | shell-ert: `sync-test-an-unknown-answer-stops`, `sync-test-answers-become-events` |
| `sync-no-answer-is-a-fault` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-with-no-answer-stops-after-the-cap`, `sync-test-answers-become-events`, `sync-test-no-answer-sends-the-same-create-again` |
| `sync-no-backoff` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-with-no-answer-stops-after-the-cap` |
| `sync-budget-spent-late` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-while-a-put-is-out-then-503`, `sync-test-faults-resend-until-the-budget` |
| `sync-stall-reason-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-stalls-and-says-log-in` |
| `sync-create-budget-the-attempt-budget` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-with-no-answer-stops-after-the-cap`, `sync-test-facts-of-a-dispatch` |
| `sync-create-stall-reason-the-attempt-budget` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-with-no-answer-stops-after-the-cap` |
| `sync-tags-never-acknowledged` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-while-creating-keeps-the-answer-live`, `sync-test-facts-of-a-create-answer`, `sync-test-folded-tags-are-acknowledged` |
| `sync-props-change-sent` | `techo-sync.el` | killed | shell-ert: `sync-test-a-props-change-stops-an-upload`, `sync-test-an-answer-to-a-stopped-note-is-settled` |
| `sync-save-clears-live` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-while-creating-keeps-the-answer-live`, `sync-test-a-second-save-while-probing-is-kept`, `sync-test-a-title-save-while-a-put-is-out` |
| `sync-stopped-answer-dropped` | `techo-sync.el` | killed | shell-ert: `sync-test-an-answer-to-a-stopped-note-is-settled` |
| `sync-answer-keeps-in-flight` | `techo-sync.el` | killed | shell-ert: `sync-test-a-401-stalls-and-says-log-in`, `sync-test-a-412-stops-and-reads-nothing`, `sync-test-a-copy-of-a-note-blocks-both` and 30 more |
| `sync-malformed-answer-taken` | `techo-sync.el` | killed | shell-ert: `sync-test-a-handler-error-stops-the-note-to-resume` |
| `sync-resume-keeps-the-stop` | `techo-sync.el` | killed | shell-ert: `sync-test-a-create-with-no-answer-stops-after-the-cap`, `sync-test-a-handler-error-stops-the-note-to-resume` |
| `sync-copy-replaces-the-record` | `techo-sync.el` | killed | shell-ert: `sync-test-a-copy-of-a-note-blocks-both` |
| `sync-move-is-a-new-note` | `techo-sync.el` | killed | shell-ert: `sync-test-a-moved-note-keeps-its-record` |
| `sync-never-reads-the-node` | `techo-sync.el` | killed | shell-ert: `sync-test-what-the-feed-does-with-an-item` |
| `sync-race-not-redecided` | `techo-sync.el` | killed | shell-ert: `sync-test-a-save-during-the-node-read-is-kept` |
| `sync-agreed-is-the-server-value` | `techo-sync.el` | killed | shell-ert: `sync-test-a-remote-body-without-a-newline-sends-nothing` |
| `sync-open-buffer-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-an-open-buffer-stops-the-feed` |
| `sync-disk-hash-unchecked` | `techo-sync.el` | killed | shell-ert: `sync-test-a-file-changed-on-disk-stops-the-feed` |
| `sync-gone-file-unnamed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-deleted-file-stops-the-feed-once` |
| `sync-feed-error-swallowed` | `techo-sync.el` | killed | shell-ert: `sync-test-any-error-in-a-page-stops-the-feed-once` |
| `base-before-write` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-write-moves-no-base` |
| `sync-unsynced-write-not-agreed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-failed-sync-after-the-rename-is-agreed` |
| `sync-poll-wipes-the-page` | `techo-sync.el` | killed | shell-ert: `sync-test-a-poll-during-a-page-is-kept` |
| `sync-410-unnamed` | `techo-sync.el` | killed | shell-ert: `sync-test-a-410-stops-the-feed` |
| `sync-caught-up-by-count` | `techo-sync.el` | killed | shell-ert: `sync-test-checks-a-page`, `sync-test-pages-until-caught-up` |
| `sync-cursor-not-moved` | `techo-sync.el` | killed | shell-ert: `sync-test-a-poll-during-a-page-is-kept`, `sync-test-pages-until-caught-up`, `sync-test-polls-a-remote-edit-into-the-closed-file` |
| `sync-key-under-the-account` | `techo-sync.el` | killed | shell-ert: `sync-test-logs-in-and-keeps-the-key-out-of-logs` |
| `sync-forgets-every-cached-secret` | `techo-sync.el` | killed | shell-ert: `sync-test-logs-in-and-keeps-the-key-out-of-logs` |
| `sync-stored-key-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-later-session-uses-the-stored-key`, `sync-test-a-refused-stored-key-logs-in-again` |
| `sync-refused-key-is-lost` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-stored-key-logs-in-again` |
| `sync-wrong-password-lost` | `techo-sync.el` | killed | shell-ert: `sync-test-a-wrong-password-is-told` |
| `sync-enrol-without-hook` | `techo-sync.el` | killed | shell-ert: `sync-test-enrolment-adds-a-drawer-and-a-save-sends` |
| `sync-forget-keeps-the-hook` | `techo-sync.el` | killed | shell-ert: `sync-test-enrolment-adds-a-drawer-and-a-save-sends` |
| `sync-enrol-refusal-ignored` | `techo-sync.el` | killed | shell-ert: `sync-test-a-refused-enrolment-leaves-the-buffer` |
| `sync-hook-calls-truename` | `techo-sync.el` | killed | shell-ert: `sync-test-the-save-hook-is-cheap` |
| `sync-hook-looks-at-remote` | `techo-sync.el` | killed | shell-ert: `sync-test-the-save-hook-is-cheap` |
| `sync-logs-unbounded` | `techo-sync.el` | killed | shell-ert: `sync-test-the-logs-are-bounded` |
| `sync-resume-not-autoloaded` | `techo-sync.el` | killed | shell-ert: `sync-test-settings-and-commands-are-declared` |
| `sync-absent-fact-unlisted` | `techo-sync.el` | killed | shell-ert: `sync-test-every-reachable-row-is-handled` |
| `store-record-not-copied` | `techo-store.el` | killed | shell-ert: `sync-test-the-store-hands-out-copies` |
