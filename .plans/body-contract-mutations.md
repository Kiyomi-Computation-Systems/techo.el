# Org contract mutation evidence

Mutants of the Org contract prototype, [body-contract.el](body-contract.el), each run
against the whole ERT suite in [check-body-contract.el](check-body-contract.el).

163 mutants: 163 killed, 0 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `check-body-contract.el` 84 tests.

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `file-head-counted-after-it-is-reversed` | `body-contract.el` | killed | check-body-contract.el: `a-comment-head-of-two-lines-is-not-the-body` |
| `star-alone-is-a-heading` | `body-contract.el` | killed | check-body-contract.el: `agrees-with-org`, `broken-drawers-are-refused`, `file-nodes-agree-with-org` and 24 more |
| `planning-case-sensitive` | `body-contract.el` | killed | check-body-contract.el: `planning-key-org-does-not-read-is-refused` |
| `clocks-not-local` | `body-contract.el` | killed | check-body-contract.el: `agrees-with-org`, `broken-drawers-are-refused`, `fuzz-agrees-with-org` and 6 more |
| `logbooks-not-local` | `body-contract.el` | killed | check-body-contract.el: `agrees-with-org`, `contact-block`, `fuzz-agrees-with-org` and 13 more |
| `drawer-name-case-sensitive` | `body-contract.el` | killed | check-body-contract.el: `agrees-with-org` |
| `element-takes-its-blank-lines` | `body-contract.el` | killed | check-body-contract.el: `agrees-with-org`, `broken-drawers-are-refused`, `contact-block` and 41 more |
| `notes-never-local` | `body-contract.el` | killed | check-body-contract.el: `hostile-incoming-bodies`, `local-only-text-in-every-position`, `merge-runs-on-projected-bodies` and 3 more |
| `note-is-its-first-line` | `body-contract.el` | killed | check-body-contract.el: `local-only-text-in-every-position`, `merge-runs-on-projected-bodies`, `remote-body-keeps-local-text-in-place` and 2 more |
| `log-position-outlives-prose` | `body-contract.el` | killed | check-body-contract.el: `contact-block`, `hostile-incoming-bodies`, `injected-value-projects-back` and 4 more |
| `notes-after-a-non-note-item` | `body-contract.el` | killed | check-body-contract.el: `local-only-text-in-every-position` |
| `log-position-outlives-a-drawer` | `body-contract.el` | killed | check-body-contract.el: `local-only-text-in-every-position` |
| `log-position-never-closes` | `body-contract.el` | killed | check-body-contract.el: `contact-block` |
| `nested-managed-allowed` | `body-contract.el` | killed | check-body-contract.el: `hostile-incoming-bodies`, `nested-managed-heading-is-refused` |
| `own-heading-read-as-nested` | `body-contract.el` | killed | check-body-contract.el: `agrees-with-org`, `broken-drawers-are-refused`, `contact-block` and 49 more |
| `titles-not-read` | `body-contract.el` | killed | check-body-contract.el: `agrees-with-org`, `content-type-invalid`, `foreign-body-malformed` and 16 more |
| `contact-lines-not-joined` | `body-contract.el` | killed | check-body-contract.el: `agrees-with-org`, `contact-block`, `contact-projects-exactly` and 5 more |
| `state-note-needs-a-keyword` | `body-contract.el` | killed | check-body-contract.el: `local-only-text-in-every-position` |
| `B9-only-state-note-and-closing-headings-are-notes` | `body-contract.el` | killed | check-body-contract.el: `local-only-text-in-every-position` |
| `own-level-heading-allowed` | `body-contract.el` | killed | check-body-contract.el: `text-after-the-subtree-is-refused` |
| `inline-task-level-allowed` | `body-contract.el` | killed | check-body-contract.el: `heading-too-deep`, `hostile-incoming-bodies` |
| `drawer-end-case-sensitive` | `body-contract.el` | killed | check-body-contract.el: `agrees-with-org` |
| `blank-line-before-file-drawer` | `body-contract.el` | killed | check-body-contract.el: `what-is-no-managed-node` |
| `drawer-takes-any-line` | `body-contract.el` | killed | check-body-contract.el: `broken-drawers-are-refused` |
| `managed-key-twice-allowed` | `body-contract.el` | killed | check-body-contract.el: `malformed-tags-are-refused`, `mentions-property-is-checked` |
| `continued-key-allowed` | `body-contract.el` | killed | check-body-contract.el: `malformed-tags-are-refused` |
| `property-key-case-sensitive` | `body-contract.el` | killed | check-body-contract.el: `malformed-tags-are-refused` |
| `done-keywords-not-parsed` | `body-contract.el` | killed | check-body-contract.el: `agrees-with-org`, `injected-value-projects-back`, `keywords-map-to-status` and 8 more |
| `native-tags-in-title` | `body-contract.el` | killed | check-body-contract.el: `agrees-with-org`, `native-tags-are-local`, `new-task-shows-its-status` and 3 more |
| `B10-tab-before-native-tags-not-tags` | `body-contract.el` | killed | check-body-contract.el: `agrees-with-org` |
| `kind-anywhere` | `body-contract.el` | killed | check-body-contract.el: `what-is-no-managed-node` |
| `planning-on-contact-allowed` | `body-contract.el` | killed | check-body-contract.el: `planning-unreadable` |
| `title-in-task-body-allowed` | `body-contract.el` | killed | check-body-contract.el: `title-keyword-once` |
| `title-twice-allowed` | `body-contract.el` | killed | check-body-contract.el: `title-keyword-once` |
| `techo-id-ignored` | `body-contract.el` | killed | check-body-contract.el: `agrees-with-org`, `edited-identity-is-refused`, `enrolled-ids-are-kept` and 6 more |
| `org-id-is-node-id` | `body-contract.el` | killed | check-body-contract.el: `agrees-with-org`, `enrolled-ids-are-kept`, `ids` |
| `v7-any-version` | `body-contract.el` | killed | check-body-contract.el: `ids`, `mentions-property-is-checked`, `parent-is-a-node-id` and 2 more |
| `v7-any-variant` | `body-contract.el` | killed | check-body-contract.el: `ids` |
| `v7-any-case` | `body-contract.el` | killed | check-body-contract.el: `ids`, `link-property-ids-are-lower-case`, `parent-is-a-node-id` |
| `v7-unchecked` | `body-contract.el` | killed | check-body-contract.el: `ids` |
| `fresh-node-loses-techo-id` | `body-contract.el` | killed | check-body-contract.el: `enrolled-ids-are-kept` |
| `identity-unchecked` | `body-contract.el` | killed | check-body-contract.el: `enrolled-ids-are-kept` |
| `identity-edit-not-refused` | `body-contract.el` | killed | check-body-contract.el: `edited-identity-is-refused` |
| `title-not-trimmed` | `body-contract.el` | killed | check-body-contract.el: `steps-compare-normal-forms`, `titles-and-bodies-are-normalised` |
| `title-keyword-keeps-cr` | `body-contract.el` | killed | check-body-contract.el: `title-keyword-trimmed-as-org-trims` |
| `body-final-newline-not-added` | `body-contract.el` | killed | check-body-contract.el: `bytes-are-utf-8-with-unix-lines`, `inject-output-is-normal`, `markdown-is-a-read-only-source-block` and 3 more |
| `heading-levels-absolute` | `body-contract.el` | killed | check-body-contract.el: `broken-drawers-are-refused`, `fuzz-agrees-with-org`, `heading-levels-are-relative` and 12 more |
| `missing-tags-mean-none` | `body-contract.el` | killed | check-body-contract.el: `markdown-is-a-read-only-source-block`, `missing-tags-are-kept-and-restored` |
| `empty-tags-invalid` | `body-contract.el` | killed | check-body-contract.el: `empty-tags-value-clears` |
| `bad-tags-mean-none` | `body-contract.el` | killed | check-body-contract.el: `malformed-tags-are-refused` |
| `link-ids-any-string` | `body-contract.el` | killed | check-body-contract.el: `link-property-ids-are-lower-case`, `mentions-property-is-checked`, `related-and-blocks` |
| `self-link-allowed` | `body-contract.el` | killed | check-body-contract.el: `link-to-the-node-itself-is-refused` |
| `parent-is-the-whole-link` | `body-contract.el` | killed | check-body-contract.el: `agrees-with-org`, `injected-value-projects-back`, `links-come-from-the-body-only` and 10 more |
| `parent-any-token` | `body-contract.el` | killed | check-body-contract.el: `parent-forms`, `parent-is-a-node-id` |
| `parent-index-ignored` | `body-contract.el` | killed | check-body-contract.el: `parent-is-a-node-id` |
| `parent-index-unchecked` | `body-contract.el` | killed | check-body-contract.el: `parent-is-a-node-id` |
| `content-type-needs-no-slash` | `body-contract.el` | killed | check-body-contract.el: `content-type-invalid` |
| `content-type-256` | `body-contract.el` | killed | check-body-contract.el: `content-type-invalid` |
| `missing-content-type-is-org` | `body-contract.el` | killed | check-body-contract.el: `missing-content-type-keeps-the-agreed-one` |
| `unknown-agreed-type-not-org` | `body-contract.el` | killed | check-body-contract.el: `empty-tags-value-clears`, `missing-tags-are-kept-and-restored` |
| `kept-type-reads-the-block-as-org` | `body-contract.el` | killed | check-body-contract.el: `missing-content-type-keeps-the-agreed-one` |
| `content-type-change-sent` | `body-contract.el` | killed | check-body-contract.el: `missing-content-type-keeps-the-agreed-one` |
| `org-type-compared-exactly` | `body-contract.el` | killed | check-body-contract.el: `org-is-read-by-the-guide-rule` |
| `wontdo-keywords-mean-done` | `body-contract.el` | killed | check-body-contract.el: `injected-value-projects-back`, `keywords-map-to-status`, `new-task-shows-its-status` and 3 more |
| `unknown-keyword-means-done` | `body-contract.el` | killed | check-body-contract.el: `injected-value-projects-back`, `keywords-map-to-status`, `markdown-task-keeps-its-commands` and 8 more |
| `at-not-validated` | `body-contract.el` | killed | check-body-contract.el: `note-at` |
| `contact-absent-means-empty` | `body-contract.el` | killed | check-body-contract.el: `broken-drawers-are-refused`, `contact-block` |
| `contact-not-an-object-accepted` | `body-contract.el` | killed | check-body-contract.el: `contact-block` |
| `contact-props-as-hash-table` | `body-contract.el` | killed | check-body-contract.el: `agrees-with-org`, `contact-block`, `contact-projects-exactly` and 5 more |
| `foreign-body-loose` | `body-contract.el` | killed | check-body-contract.el: `foreign-body-malformed` |
| `foreign-body-not-unescaped` | `body-contract.el` | killed | check-body-contract.el: `injected-value-projects-back`, `markdown-is-a-read-only-source-block`, `missing-content-type-keeps-the-agreed-one` and 3 more |
| `props-compared-in-order` | `body-contract.el` | killed | check-body-contract.el: `props-are-owned-members-in-any-order` |
| `unknown-props-kept` | `body-contract.el` | killed | check-body-contract.el: `props-are-owned-members-in-any-order` |
| `json-members-in-order` | `body-contract.el` | killed | check-body-contract.el: `props-are-owned-members-in-any-order` |
| `moment-property-ignored` | `body-contract.el` | killed | check-body-contract.el: `moments-are-kept-whole`, `moments-at-other-offsets`, `new-node-of-every-kind` |
| `moment-trusted-unchecked` | `body-contract.el` | killed | check-body-contract.el: `moments-are-kept-whole` |
| `impossible-dates-read` | `body-contract.el` | killed | check-body-contract.el: `planning-unreadable` |
| `month-has-31-days` | `body-contract.el` | killed | check-body-contract.el: `planning-unreadable`, `when-forms` |
| `hour-24-read` | `body-contract.el` | killed | check-body-contract.el: `planning-unreadable` |
| `second-60-read` | `body-contract.el` | killed | check-body-contract.el: `when-forms` |
| `hour-not-padded` | `body-contract.el` | killed | check-body-contract.el: `planning-line-to-props` |
| `day-names-shifted` | `body-contract.el` | killed | check-body-contract.el: `moments-are-kept-whole`, `moments-at-other-offsets`, `planning-line-written-in-place` |
| `planning-junk-ignored` | `body-contract.el` | killed | check-body-contract.el: `planning-unreadable` |
| `B8-planning-key-any-case` | `body-contract.el` | killed | check-body-contract.el: `planning-key-org-does-not-read-is-refused` |
| `planning-key-twice-allowed` | `body-contract.el` | killed | check-body-contract.el: `planning-key-org-does-not-read-is-refused`, `planning-unreadable` |
| `B3-offset-minutes-dropped` | `body-contract.el` | killed | check-body-contract.el: `moments-at-other-offsets` |
| `B4-moment-offset-sign-ignored` | `body-contract.el` | killed | check-body-contract.el: `moments-at-other-offsets` |
| `incoming-headings-not-demoted` | `body-contract.el` | killed | check-body-contract.el: `fuzz-agrees-with-org`, `heading-too-deep`, `hostile-incoming-bodies` and 10 more |
| `keyword-always-replaced` | `body-contract.el` | killed | check-body-contract.el: `new-task-shows-its-status`, `status-keeps-a-keyword-that-shows-it` |
| `wontdo-shown-as-first-done` | `body-contract.el` | killed | check-body-contract.el: `injected-value-projects-back`, `new-task-shows-its-status`, `status-change-leaves-closed-alone` and 1 more |
| `done-shown-as-first-done` | `body-contract.el` | killed | check-body-contract.el: `status-keeps-a-keyword-that-shows-it` |
| `new-task-has-no-keyword` | `body-contract.el` | killed | check-body-contract.el: `new-task-shows-its-status` |
| `repeater-dropped` | `body-contract.el` | killed | check-body-contract.el: `planning-line-written-in-place` |
| `range-end-on-a-date` | `body-contract.el` | killed | check-body-contract.el: `planning-line-written-in-place` |
| `moment-not-kept` | `body-contract.el` | killed | check-body-contract.el: `moments-are-kept-whole`, `moments-at-other-offsets`, `new-node-of-every-kind` |
| `moment-shown-in-utc` | `body-contract.el` | killed | check-body-contract.el: `moments-are-kept-whole`, `moments-at-other-offsets` |
| `stale-moment-kept` | `body-contract.el` | killed | check-body-contract.el: `moments-are-kept-whole` |
| `planning-separator-kept` | `body-contract.el` | killed | check-body-contract.el: `planning-line-written-in-place` |
| `empty-planning-line-kept` | `body-contract.el` | killed | check-body-contract.el: `markdown-task-keeps-its-commands`, `planning-line-written-in-place` |
| `planning-trail-dropped` | `body-contract.el` | killed | check-body-contract.el: `unchanged-lines-are-kept` |
| `tags-line-always-rewritten` | `body-contract.el` | killed | check-body-contract.el: `unchanged-lines-are-kept` |
| `parent-line-always-rewritten` | `body-contract.el` | killed | check-body-contract.el: `normal-text-round-trips-byte-for-byte`, `parent-is-a-node-id` |
| `link-property-written-from-a-value-without-it` | `body-contract.el` | killed | check-body-contract.el: `inject-keeps-link-properties-it-is-not-given` |
| `empty-link-set-written` | `body-contract.el` | killed | check-body-contract.el: `mentions-property-is-checked`, `related-and-blocks` |
| `content-type-not-restored` | `body-contract.el` | killed | check-body-contract.el: `enrolled-ids-are-kept`, `markdown-is-a-read-only-source-block`, `missing-content-type-keeps-the-agreed-one` and 3 more |
| `contact-block-before-notes` | `body-contract.el` | killed | check-body-contract.el: `contact-block` |
| `contact-block-rewritten-for-order` | `body-contract.el` | killed | check-body-contract.el: `props-are-owned-members-in-any-order` |
| `new-property-unindented` | `body-contract.el` | killed | check-body-contract.el: `unchanged-lines-are-kept` |
| `title-keyword-respelled` | `body-contract.el` | killed | check-body-contract.el: `unchanged-lines-are-kept` |
| `new-title-goes-last` | `body-contract.el` | killed | check-body-contract.el: `titles-org-cannot-hold-are-refused` |
| `heading-title-drops-tags` | `body-contract.el` | killed | check-body-contract.el: `titles-org-cannot-hold-are-refused` |
| `incoming-body-unchecked` | `body-contract.el` | killed | check-body-contract.el: `heading-too-deep`, `hostile-incoming-bodies` |
| `local-syntax-in-body-allowed` | `body-contract.el` | killed | check-body-contract.el: `hostile-incoming-bodies` |
| `title-newline-not-refused` | `body-contract.el` | killed | check-body-contract.el: `titles-org-cannot-hold-are-refused` |
| `nul-written` | `body-contract.el` | killed | check-body-contract.el: `files-emacs-reads-otherwise-are-refused`, `hostile-incoming-bodies` |
| `self-check-skipped` | `body-contract.el` | killed | check-body-contract.el: `hostile-incoming-bodies`, `local-text-cannot-be-written-into-a-block`, `titles-org-cannot-hold-are-refused` |
| `lost-anchor-goes-to-top` | `body-contract.el` | killed | check-body-contract.el: `local-text-never-changes-heading` |
| `local-text-before-its-anchor` | `body-contract.el` | killed | check-body-contract.el: `local-text-never-changes-heading` |
| `one-alignment-only` | `body-contract.el` | killed | check-body-contract.el: `local-text-never-changes-heading` |
| `log-run-after-the-heading-line` | `body-contract.el` | killed | check-body-contract.el: `local-text-after-incoming-planning-and-drawer` |
| `meta-takes-no-planning-line` | `body-contract.el` | killed | check-body-contract.el: `local-text-after-incoming-planning-and-drawer` |
| `meta-takes-no-drawer` | `body-contract.el` | killed | check-body-contract.el: `local-text-after-incoming-planning-and-drawer` |
| `chain-check-skipped` | `body-contract.el` | killed | check-body-contract.el: `local-text-never-changes-heading` |
| `lost-chain-accepted` | `body-contract.el` | killed | check-body-contract.el: `local-text-never-changes-heading` |
| `sibling-headings-nest` | `body-contract.el` | killed | check-body-contract.el: `local-only-text-in-every-position` |
| `lcs-shorter-branch` | `body-contract.el` | killed | check-body-contract.el: `injected-value-projects-back`, `lcs-tie-and-late-alignment`, `local-text-cannot-be-written-into-a-block` and 2 more |
| `B1-lcs-tie-prefers-new-side` | `body-contract.el` | killed | check-body-contract.el: `lcs-tie-and-late-alignment` |
| `lcs-matches-uncounted` | `body-contract.el` | killed | check-body-contract.el: `injected-value-projects-back`, `local-text-cannot-be-written-into-a-block`, `local-text-never-changes-heading` and 1 more |
| `merge-local-wins-overlap` | `body-contract.el` | killed | check-body-contract.el: `merge-reviews-overlapping-changes` |
| `merge-same-change-conflicts` | `body-contract.el` | killed | check-body-contract.el: `merge-same-change-and-one-side` |
| `merge-takes-local-for-remote` | `body-contract.el` | killed | check-body-contract.el: `merge-runs-on-projected-bodies`, `merge-same-change-and-one-side`, `merge-takes-an-insertion-before-a-stable-line` and 1 more |
| `merge-stable-on-one-side` | `body-contract.el` | killed | check-body-contract.el: `merge-reviews-overlapping-changes`, `merge-same-change-and-one-side`, `merge-takes-separate-changes` |
| `merge-remote-hunk-unrecorded` | `body-contract.el` | killed | check-body-contract.el: `merge-runs-on-projected-bodies`, `merge-same-change-and-one-side`, `merge-takes-an-insertion-before-a-stable-line` and 1 more |
| `B2-merge-drops-remote-insertion-before-stable-line` | `body-contract.el` | killed | check-body-contract.el: `merge-takes-an-insertion-before-a-stable-line` |
| `wontdo-sent-as-reopen` | `body-contract.el` | killed | check-body-contract.el: `steps-from-org-edits` |
| `status-sent-as-content` | `body-contract.el` | killed | check-body-contract.el: `steps-from-org-edits` |
| `move-not-sent` | `body-contract.el` | killed | check-body-contract.el: `markdown-is-a-read-only-source-block`, `steps-from-org-edits` |
| `unlink-not-sent` | `body-contract.el` | killed | check-body-contract.el: `id-links-in-a-body-make-no-step`, `link-property-duplicates-give-one-step`, `mentions-property-makes-link-steps` and 1 more |
| `read-only-body-sent` | `body-contract.el` | killed | check-body-contract.el: `markdown-is-a-read-only-source-block`, `missing-content-type-keeps-the-agreed-one` |
| `kept-tags-sent` | `body-contract.el` | killed | check-body-contract.el: `missing-tags-are-kept-and-restored` |
| `removed-mentions-ignored` | `body-contract.el` | killed | check-body-contract.el: `id-links-in-a-body-make-no-step`, `link-property-duplicates-give-one-step`, `mentions-property-makes-link-steps` |
| `body-links-make-mentions` | `body-contract.el` | killed | check-body-contract.el: `id-links-in-a-body-make-no-step`, `steps-from-org-edits` |
| `any-link-is-a-backlink` | `body-contract.el` | killed | check-body-contract.el: `links-come-from-the-body-only` |
| `foreign-body-has-backlinks` | `body-contract.el` | killed | check-body-contract.el: `markdown-is-a-read-only-source-block` |
| `backlinks-out-of-context` | `body-contract.el` | killed | check-body-contract.el: `links-in-a-leading-drawer` |
| `B5-steps-title-not-normalised` | `body-contract.el` | killed | check-body-contract.el: `steps-compare-normal-forms` |
| `B6-steps-foreign-base-body-not-normalised` | `body-contract.el` | killed | check-body-contract.el: `steps-compare-normal-forms` |
| `contact-base-members-checked` | `body-contract.el` | killed | check-body-contract.el: `contact-problems` |
| `contact-required-unchecked` | `body-contract.el` | killed | check-body-contract.el: `contact-problems` |
| `contact-pref-zero` | `body-contract.el` | killed | check-body-contract.el: `contact-problems` |
| `contact-entry-id-any` | `body-contract.el` | killed | check-body-contract.el: `contact-problems` |
| `contact-newline-in-full-refused` | `body-contract.el` | killed | check-body-contract.el: `contact-problems` |
| `B7-contact-blank-string-not-empty` | `body-contract.el` | killed | check-body-contract.el: `contact-blank-strings-are-empty` |
| `title-1001-ok` | `body-contract.el` | killed | check-body-contract.el: `prechecks` |
| `body-counted-in-characters` | `body-contract.el` | killed | check-body-contract.el: `prechecks` |
| `bom-accepted` | `body-contract.el` | killed | check-body-contract.el: `bytes-are-utf-8-with-unix-lines` |
| `raw-bytes-accepted` | `body-contract.el` | killed | check-body-contract.el: `bytes-are-utf-8-with-unix-lines` |
| `nul-file-accepted` | `body-contract.el` | killed | check-body-contract.el: `files-emacs-reads-otherwise-are-refused` |
| `cr-only-file-accepted` | `body-contract.el` | killed | check-body-contract.el: `files-emacs-reads-otherwise-are-refused` |
| `any-crlf-refused` | `body-contract.el` | killed | check-body-contract.el: `bytes-are-utf-8-with-unix-lines`, `inject-output-is-normal`, `title-keyword-trimmed-as-org-trims` |
| `encode-without-final-newline` | `body-contract.el` | killed | check-body-contract.el: `bytes-are-utf-8-with-unix-lines` |
| `subtree-ends-at-deeper-heading` | `body-contract.el` | killed | check-body-contract.el: `file-nodes-agree-with-org`, `incoming-headings-are-demoted-not-siblings` |
| `unmanaged-headings-listed` | `body-contract.el` | killed | check-body-contract.el: `file-nodes-agree-with-org` |
