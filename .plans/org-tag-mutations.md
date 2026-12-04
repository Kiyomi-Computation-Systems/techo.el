# Org tag boundary mutation evidence

Mutants of the Org tag reader, writer, preview and the two probes against the
whole ERT suite in [check-org-tags.el](check-org-tags.el). Persistence specs use
real disposable Emacs children, SIGKILL, files and SQLite WAL transactions.

107 mutants: 107 killed, 0 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `check-org-tags.el` 71 tests.

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `borrow-parent-property` | `org-tags.el` | killed | check-org-tags.el: `direct-property-only` |
| `allow-duplicate-properties` | `org-tags.el` | killed | check-org-tags.el: `duplicate-property-invalid`, `indented-property-lines`, `property-key-any-case` |
| `ignore-continuation-marker` | `org-tags.el` | killed | check-org-tags.el: `continuation-invalid` |
| `reader-moves-point` | `org-tags.el` | killed | check-org-tags.el: `promotion-keeps-direct-server-tags`, `unicode-file-read-is-pure` |
| `empty-array-means-absent` | `org-tags.el` | killed | check-org-tags.el: `crash-omitted-to-empty`, `empty-is-present` |
| `borrow-native-tags` | `org-tags.el` | killed | check-org-tags.el: `crash-absent-is-not-empty`, `crash-omitted-to-empty`, `native-labels-are-not-node-tags` and 1 more |
| `broken-drawer-means-absent` | `org-tags.el` | killed | check-org-tags.el: `drawer-after-planning-line`, `file-drawer-after-comment-lines`, `indented-unterminated-drawer-invalid` and 2 more |
| `bad-json-values-accepted` | `org-tags.el` | killed | check-org-tags.el: `fifty-one-raw-members-refused`, `invalid-json-shapes`, `raw-length-cap` |
| `fifty-refused` | `org-tags.el` | killed | check-org-tags.el: `fifty-raw-members-accepted`, `write-member-count-cap` |
| `fifty-one-accepted` | `org-tags.el` | killed | check-org-tags.el: `fifty-one-raw-members-refused` |
| `raw-cap-not-enforced` | `org-tags.el` | killed | check-org-tags.el: `raw-length-cap` |
| `reader-refuses-valid-raw-limit` | `org-tags.el` | killed | check-org-tags.el: `raw-limit-accepted-before-folding`, `write-member-length-cap` |
| `writer-refuses-valid-raw-limit` | `org-tags.el` | killed | check-org-tags.el: `raw-limit-accepted-before-folding`, `write-member-length-cap` |
| `json-bytes-inserted-as-text` | `org-tags.el` | killed | check-org-tags.el: `crash-base-pinned`, `crash-frozen-tags-preserved`, `crash-superseded-ack-retired` and 4 more |
| `file-node-not-found` | `org-tags.el` | killed | check-org-tags.el: `write-file-property`, `write-through-narrowing` |
| `dirty-buffer-not-deferred` | `org-tags.el` | killed | check-org-tags.el: `write-defers-modified-buffer` |
| `stale-node-not-checked` | `org-tags.el` | killed | check-org-tags.el: `write-refuses-stale-node` |
| `duplicate-id-accepted` | `org-tags.el` | killed | check-org-tags.el: `write-refuses-duplicate-id`, `write-through-narrowing` |
| `bad-property-overwritten` | `org-tags.el` | killed | check-org-tags.el: `write-indented-drawer`, `write-refuses-invalid-property` |
| `bad-outgoing-array-accepted` | `org-tags.el` | killed | check-org-tags.el: `write-member-count-cap`, `write-member-length-cap`, `write-rejects-invalid-array-without-edit` |
| `wrong-id-selected` | `org-tags.el` | killed | check-org-tags.el: `write-preserves-siblings-and-prose`, `write-refuses-missing-id`, `write-through-narrowing` |
| `json-strings-interpolated` | `org-tags.el` | killed | check-org-tags.el: `json-escaping-round-trip` |
| `ascii-preview-not-folded` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii`, `classify-stored-first-then-refused`, `known-words-and-new-ascii-provable` and 7 more |
| `unicode-preview-trusted` | `tag-normalize.el` | killed | check-org-tags.el: `classify-stored-first-then-refused`, `known-words-match-exactly`, `safe-preview-proves-only-ascii` and 3 more |
| `ascii-control-accepted` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii`, `classify-stored-first-then-refused`, `safe-ascii-refuses-control` and 2 more |
| `ascii-preview-uses-buffer-case-table` | `tag-normalize.el` | killed | check-org-tags.el: `safe-ascii-independent-of-buffer-case-table` |
| `known-canonical-words-refolded` | `tag-normalize.el` | killed | check-org-tags.el: `classify-stored-first-then-refused`, `known-words-and-new-ascii-provable` |
| `new-word-trusted-by-unrelated-base` | `tag-normalize.el` | killed | check-org-tags.el: `known-words-and-new-ascii-provable`, `known-words-match-exactly`, `unproved-word-not-trusted-by-known-data` |
| `new-ascii-word-not-normalized` | `tag-normalize.el` | killed | check-org-tags.el: `classify-stored-first-then-refused`, `known-words-and-new-ascii-provable`, `known-words-match-exactly` and 4 more |
| `tag-only-save-not-indexed` | `probe-save-recovery.el` | killed | check-org-tags.el: `crash-omitted-to-empty`, `crash-tag-only-save` |
| `null-to-empty-save-not-indexed` | `probe-save-recovery.el` | killed | check-org-tags.el: `crash-omitted-to-empty` |
| `frozen-tag-field-lost` | `probe-save-recovery.el` | killed | check-org-tags.el: `crash-base-pinned`, `crash-frozen-tags-preserved`, `crash-normalization-ack-preserved` and 3 more |
| `base-mutated-by-local-scan` | `probe-save-recovery.el` | killed | check-org-tags.el: `crash-base-pinned`, `crash-frozen-tags-preserved`, `crash-normalization-ack-preserved` and 4 more |
| `same-raw-ack-lost` | `probe-save-recovery.el` | killed | check-org-tags.el: `crash-normalization-ack-preserved` |
| `superseded-ack-kept` | `probe-save-recovery.el` | killed | check-org-tags.el: `crash-normalization-ack-preserved`, `crash-superseded-ack-retired` |
| `local-transaction-removed` | `probe-save-recovery.el` | killed | check-org-tags.el: `crash-transaction-rolls-back` |
| `absent-indexed-as-empty` | `probe-save-recovery.el` | killed | check-org-tags.el: `crash-absent-is-not-empty`, `crash-omitted-to-empty` |
| `promoted-property-dropped` | `probe-task-promotion.el` | killed | check-org-tags.el: `promotion-keeps-direct-server-tags` |
| `promotion-borrows-source-tags` | `probe-task-promotion.el` | killed | check-org-tags.el: `promotion-does-not-inherit-server-tags` |
| `refused-c1-controls-accepted` | `tag-normalize.el` | killed | check-org-tags.el: `refused-anywhere-in-the-word`, `refused-counts-match-the-server`, `refused-list-edges` and 1 more |
| `refused-line-break-short` | `tag-normalize.el` | killed | check-org-tags.el: `refused-counts-match-the-server`, `refused-list-edges`, `refused-lists-match-the-recorded-server` |
| `refused-noncharacters-one-plane-short` | `tag-normalize.el` | killed | check-org-tags.el: `refused-anywhere-in-the-word`, `refused-counts-match-the-server`, `refused-list-edges` and 1 more |
| `refused-variation-selectors-short` | `tag-normalize.el` | killed | check-org-tags.el: `classify-stored-first-then-refused`, `refused-anywhere-in-the-word`, `refused-counts-match-the-server` and 3 more |
| `refused-forgets-format-characters` | `tag-normalize.el` | killed | check-org-tags.el: `refused-counts-match-the-server`, `refused-list-edges`, `refused-lists-match-the-recorded-server` |
| `refused-forgets-blank-looking-characters` | `tag-normalize.el` | killed | check-org-tags.el: `refused-anywhere-in-the-word`, `refused-counts-match-the-server`, `refused-list-edges` and 1 more |
| `refused-tag-characters-short` | `tag-normalize.el` | killed | check-org-tags.el: `refused-anywhere-in-the-word`, `refused-counts-match-the-server`, `refused-list-edges` and 1 more |
| `refused-private-plane-16-accepted` | `tag-normalize.el` | killed | check-org-tags.el: `refused-anywhere-in-the-word`, `refused-counts-match-the-server`, `refused-list-edges` and 1 more |
| `refused-claims-a-visible-character` | `tag-normalize.el` | killed | check-org-tags.el: `classify-stored-first-then-refused`, `refused-claims-nothing-it-cannot-prove`, `refused-counts-match-the-server` and 4 more |
| `refused-first-character-only` | `tag-normalize.el` | killed | check-org-tags.el: `classify-stored-first-then-refused`, `refused-anywhere-in-the-word`, `refused-emoji-variation-selector` and 1 more |
| `refused-index-off-by-one` | `tag-normalize.el` | killed | check-org-tags.el: `classify-stored-first-then-refused`, `refused-anywhere-in-the-word`, `refused-claims-nothing-it-cannot-prove` and 1 more |
| `refused-blank-not-judged` | `tag-normalize.el` | killed | check-org-tags.el: `refused-blank` |
| `refused-space-list-short` | `tag-normalize.el` | killed | check-org-tags.el: `refused-blank`, `refused-lists-match-the-recorded-server` |
| `refused-raw-cap-off-by-one` | `tag-normalize.el` | killed | check-org-tags.el: `refused-raw-cap` |
| `strip-drops-every-variation-selector` | `tag-normalize.el` | killed | check-org-tags.el: `strip-fe0f-offer` |
| `strip-offers-a-still-refused-word` | `tag-normalize.el` | killed | check-org-tags.el: `strip-fe0f-offer`, `strip-offers-nothing-the-classifier-refuses` |
| `strip-checks-only-the-lists` | `tag-normalize.el` | killed | check-org-tags.el: `strip-offers-nothing-the-classifier-refuses` |
| `nil-is-a-word` | `tag-normalize.el` | killed | check-org-tags.el: `only-words-are-judged` |
| `unibyte-bytes-are-a-word` | `tag-normalize.el` | killed | check-org-tags.el: `only-words-are-judged` |
| `refused-lists-claim-a-combining-mark` | `tag-normalize.el` | killed | check-org-tags.el: `refused-characters-survive-folding`, `refused-claims-nothing-it-cannot-prove`, `refused-counts-match-the-server` and 1 more |
| `strip-offered-without-fe0f` | `tag-normalize.el` | killed | check-org-tags.el: `strip-fe0f-offer` |
| `classify-refuses-a-stored-word` | `tag-normalize.el` | killed | check-org-tags.el: `classify-stored-first-then-refused` |
| `classify-unproven-as-refused` | `tag-normalize.el` | killed | check-org-tags.el: `classify-stored-first-then-refused`, `known-words-match-exactly`, `strip-fe0f-offer` and 1 more |
| `classify-ascii-rule-ignored` | `tag-normalize.el` | killed | check-org-tags.el: `classify-stored-first-then-refused`, `strip-offers-nothing-the-classifier-refuses` |
| `file-drawer-after-comments-unseen` | `org-tags.el` | killed | check-org-tags.el: `file-drawer-after-comment-lines` |
| `file-drawer-after-a-blank-line` | `org-tags.el` | killed | check-org-tags.el: `file-drawer-after-comment-lines` |
| `preview-64-to-65` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii`, `classify-stored-first-then-refused`, `safe-ascii-folded-length-cap` and 1 more |
| `preview-raw-256-to-300` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii`, `safe-ascii-raw-length-cap` |
| `preview-accepts-DEL` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii`, `safe-ascii-refuses-delete`, `safe-ascii-refuses-every-control` and 1 more |
| `reader-case-sensitive` | `org-tags.el` | killed | check-org-tags.el: `indented-unterminated-drawer-invalid`, `property-key-any-case` |
| `reader-heading-broken-drawer-absent` | `org-tags.el` | killed | check-org-tags.el: `drawer-after-planning-line`, `indented-unterminated-drawer-invalid`, `unterminated-heading-drawer-invalid` |
| `reader-ignores-planning-lines` | `org-tags.el` | killed | check-org-tags.el: `drawer-after-planning-line`, `indented-unterminated-drawer-invalid` |
| `reader-unindented-broken-drawer-only` | `org-tags.el` | killed | check-org-tags.el: `indented-unterminated-drawer-invalid` |
| `reader-ignores-indented-property` | `org-tags.el` | killed | check-org-tags.el: `indented-property-lines`, `indented-unterminated-drawer-invalid`, `write-indented-drawer` |
| `encode-allows-51` | `org-tags.el` | killed | check-org-tags.el: `write-member-count-cap` |
| `encode-allows-257` | `org-tags.el` | killed | check-org-tags.el: `write-member-length-cap` |
| `write-ignores-narrowing` | `org-tags.el` | killed | check-org-tags.el: `write-through-narrowing` |
| `write-not-atomic` | `org-tags.el` | killed | check-org-tags.el: `write-interrupted-changes-nothing` |
| `reader-search-unbounded` | `org-tags.el` | killed | check-org-tags.el: `write-preserves-siblings-and-prose`, `write-through-narrowing` |
| `preview-accepts-empty` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii`, `safe-ascii-refuses-empty`, `strip-fe0f-offer` and 1 more |
| `preview-latin1-as-ascii` | `tag-normalize.el` | killed | check-org-tags.el: `safe-preview-proves-only-ascii` |
| `preview-accepts-unit-separator` | `tag-normalize.el` | killed | check-org-tags.el: `safe-ascii-refuses-every-control` |
| `preview-collapses-dashes` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii`, `safe-ascii-hyphens-not-trimmed`, `safe-ascii-only-spaces-collapse` |
| `preview-trims-dashes` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii`, `safe-ascii-hyphens-not-trimmed` |
| `candidate-cap-65` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii` |
| `drawer-check-spaces-only` | `org-tags.el` | killed | check-org-tags.el: `indented-unterminated-drawer-invalid` |
| `drawer-check-bare-line-only` | `org-tags.el` | killed | check-org-tags.el: `indented-unterminated-drawer-invalid` |
| `drawer-check-case-sensitive` | `org-tags.el` | killed | check-org-tags.el: `indented-unterminated-drawer-invalid` |
| `drawer-check-unanchored` | `org-tags.el` | killed | check-org-tags.el: `indented-unterminated-drawer-invalid` |
| `property-search-spaces-only` | `org-tags.el` | killed | check-org-tags.el: `indented-property-lines` |
| `encode-counts-distinct` | `org-tags.el` | killed | check-org-tags.el: `write-member-count-cap` |
| `encode-checks-first-member-only` | `org-tags.el` | killed | check-org-tags.el: `write-member-length-cap` |
| `encode-counts-bytes` | `org-tags.el` | killed | check-org-tags.el: `write-member-length-cap` |
| `decode-counts-bytes` | `org-tags.el` | killed | check-org-tags.el: `write-member-length-cap` |
| `write-loses-narrowing` | `org-tags.el` | killed | check-org-tags.el: `write-through-narrowing` |
| `write-moves-point` | `org-tags.el` | killed | check-org-tags.el: `write-through-narrowing` |
| `write-widens-only-to-find` | `org-tags.el` | killed | check-org-tags.el: `write-through-narrowing` |
| `write-swallows-interruption` | `org-tags.el` | killed | check-org-tags.el: `write-interrupted-changes-nothing` |
| `preview-empty-judged-before-trim` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii`, `safe-ascii-refuses-empty`, `strip-offers-nothing-the-classifier-refuses` |
| `preview-accepts-null` | `tag-normalize.el` | killed | check-org-tags.el: `safe-ascii-refuses-every-control` |
| `preview-controls-judged-after-trim` | `tag-normalize.el` | killed | check-org-tags.el: `safe-ascii-refuses-every-control` |
| `preview-c1-as-ascii` | `tag-normalize.el` | killed | check-org-tags.el: `safe-preview-proves-only-ascii` |
| `candidate-accepts-empty` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii` |
| `candidate-raw-cap-257` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii` |
| `el-strip-first-fe0f-only` | `tag-normalize.el` | killed | check-org-tags.el: `strip-offers-nothing-the-classifier-refuses` |
| `el-space-list-drops-u2005` | `tag-normalize.el` | killed | check-org-tags.el: `refused-lists-match-the-recorded-server` |
| `el-invisible-swaps-lrm-for-e-acute` | `tag-normalize.el` | killed | check-org-tags.el: `refused-lists-match-the-recorded-server` |
| `el-known-matched-ignoring-case` | `tag-normalize.el` | killed | check-org-tags.el: `known-words-match-exactly` |
