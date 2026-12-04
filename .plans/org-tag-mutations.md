# Org tag boundary mutation evidence

Mutants of the Org tag reader, writer, preview and the two probes against the
whole ERT suite in [check-org-tags.el](check-org-tags.el). Persistence specs use
real disposable Emacs children, SIGKILL, files and SQLite WAL transactions.

77 mutants: 77 killed, 0 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `check-org-tags.el` 56 tests.

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `borrow-parent-property` | `org-tags.el` | killed | check-org-tags.el: `direct-property-only` |
| `allow-duplicate-properties` | `org-tags.el` | killed | check-org-tags.el: `duplicate-property-invalid`, `indented-property-lines`, `property-key-any-case` |
| `ignore-continuation-marker` | `org-tags.el` | killed | check-org-tags.el: `continuation-invalid` |
| `reader-moves-point` | `org-tags.el` | killed | check-org-tags.el: `promotion-keeps-direct-server-tags`, `unicode-file-read-is-pure` |
| `empty-array-means-absent` | `org-tags.el` | killed | check-org-tags.el: `crash-omitted-to-empty`, `empty-is-present` |
| `borrow-native-tags` | `org-tags.el` | killed | check-org-tags.el: `crash-absent-is-not-empty`, `crash-omitted-to-empty`, `native-labels-are-not-node-tags` and 1 more |
| `broken-drawer-means-absent` | `org-tags.el` | killed | check-org-tags.el: `drawer-after-planning-line`, `indented-unterminated-drawer-invalid`, `unterminated-drawer-invalid` and 1 more |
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
| `ascii-preview-not-folded` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii`, `known-words-and-new-ascii-provable`, `safe-ascii-folded-length-cap` and 4 more |
| `unicode-preview-trusted` | `tag-normalize.el` | killed | check-org-tags.el: `safe-preview-proves-only-ascii`, `safe-unicode-preview-unverified`, `unproved-word-not-trusted-by-known-data` |
| `ascii-control-accepted` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii`, `safe-ascii-refuses-control`, `safe-ascii-refuses-every-control` |
| `ascii-preview-uses-buffer-case-table` | `tag-normalize.el` | killed | check-org-tags.el: `safe-ascii-independent-of-buffer-case-table` |
| `known-canonical-words-refolded` | `tag-normalize.el` | killed | check-org-tags.el: `known-words-and-new-ascii-provable` |
| `new-word-trusted-by-unrelated-base` | `tag-normalize.el` | killed | check-org-tags.el: `known-words-and-new-ascii-provable`, `unproved-word-not-trusted-by-known-data` |
| `new-ascii-word-not-normalized` | `tag-normalize.el` | killed | check-org-tags.el: `known-words-and-new-ascii-provable`, `unproved-word-not-trusted-by-known-data` |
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
| `preview-64-to-65` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii`, `safe-ascii-folded-length-cap` |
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
| `preview-accepts-empty` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii`, `safe-ascii-refuses-empty` |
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
| `preview-empty-judged-before-trim` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii`, `safe-ascii-refuses-empty` |
| `preview-accepts-null` | `tag-normalize.el` | killed | check-org-tags.el: `safe-ascii-refuses-every-control` |
| `preview-controls-judged-after-trim` | `tag-normalize.el` | killed | check-org-tags.el: `safe-ascii-refuses-every-control` |
| `preview-c1-as-ascii` | `tag-normalize.el` | killed | check-org-tags.el: `safe-preview-proves-only-ascii` |
| `candidate-accepts-empty` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii` |
| `candidate-raw-cap-257` | `tag-normalize.el` | killed | check-org-tags.el: `candidate-agrees-on-ascii` |
