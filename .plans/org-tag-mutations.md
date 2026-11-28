# Org tag boundary mutation evidence

39 mutants; 39 named failure/restored-pass pairs; 37 ERT tests.

Each mutation ran outside the repository. Syntax and import failures
were rejected. Every targeted ERT assertion failed by name, then passed
with the source restored. Persistence cases use actual disposable Emacs
children, SIGKILL, files and SQLite WAL transactions.

| Mutation | Source | Named test |
|---|---|---|
| `borrow-parent-property` | `org-tags.el` | `techo-tags-direct-property-only` |
| `allow-duplicate-properties` | `org-tags.el` | `techo-tags-duplicate-property-invalid` |
| `ignore-continuation-marker` | `org-tags.el` | `techo-tags-continuation-invalid` |
| `reader-moves-point` | `org-tags.el` | `techo-tags-unicode-file-read-is-pure` |
| `empty-array-means-absent` | `org-tags.el` | `techo-tags-empty-is-present` |
| `borrow-native-tags` | `org-tags.el` | `techo-tags-native-labels-are-not-node-tags` |
| `broken-drawer-means-absent` | `org-tags.el` | `techo-tags-unterminated-drawer-invalid` |
| `bad-json-values-accepted` | `org-tags.el` | `techo-tags-invalid-json-shapes` |
| `fifty-refused` | `org-tags.el` | `techo-tags-fifty-raw-members-accepted` |
| `fifty-one-accepted` | `org-tags.el` | `techo-tags-fifty-one-raw-members-refused` |
| `raw-cap-not-enforced` | `org-tags.el` | `techo-tags-raw-length-cap` |
| `reader-refuses-valid-raw-limit` | `org-tags.el` | `techo-tags-raw-limit-accepted-before-folding` |
| `writer-refuses-valid-raw-limit` | `org-tags.el` | `techo-tags-raw-limit-accepted-before-folding` |
| `json-bytes-inserted-as-text` | `org-tags.el` | `techo-tags-write-preserves-siblings-and-prose` |
| `file-node-not-found` | `org-tags.el` | `techo-tags-write-file-property` |
| `dirty-buffer-not-deferred` | `org-tags.el` | `techo-tags-write-defers-modified-buffer` |
| `stale-node-not-checked` | `org-tags.el` | `techo-tags-write-refuses-stale-node` |
| `duplicate-id-accepted` | `org-tags.el` | `techo-tags-write-refuses-duplicate-id` |
| `bad-property-overwritten` | `org-tags.el` | `techo-tags-write-refuses-invalid-property` |
| `bad-outgoing-array-accepted` | `org-tags.el` | `techo-tags-write-rejects-invalid-array-without-edit` |
| `wrong-id-selected` | `org-tags.el` | `techo-tags-write-refuses-missing-id` |
| `json-strings-interpolated` | `org-tags.el` | `techo-tags-json-escaping-round-trip` |
| `ascii-preview-not-folded` | `tag-normalize.el` | `techo-tags-safe-ascii-preview` |
| `unicode-preview-trusted` | `tag-normalize.el` | `techo-tags-safe-unicode-preview-unverified` |
| `ascii-control-accepted` | `tag-normalize.el` | `techo-tags-safe-ascii-refuses-control` |
| `ascii-preview-uses-buffer-case-table` | `tag-normalize.el` | `techo-tags-safe-ascii-independent-of-buffer-case-table` |
| `known-canonical-words-refolded` | `tag-normalize.el` | `techo-tags-known-words-and-new-ascii-provable` |
| `new-word-trusted-by-unrelated-base` | `tag-normalize.el` | `techo-tags-unproved-word-not-trusted-by-known-data` |
| `new-ascii-word-not-normalized` | `tag-normalize.el` | `techo-tags-known-words-and-new-ascii-provable` |
| `tag-only-save-not-indexed` | `probe-save-recovery.el` | `techo-tags-crash-tag-only-save` |
| `null-to-empty-save-not-indexed` | `probe-save-recovery.el` | `techo-tags-crash-omitted-to-empty` |
| `frozen-tag-field-lost` | `probe-save-recovery.el` | `techo-tags-crash-frozen-tags-preserved` |
| `base-mutated-by-local-scan` | `probe-save-recovery.el` | `techo-tags-crash-base-pinned` |
| `same-raw-ack-lost` | `probe-save-recovery.el` | `techo-tags-crash-normalization-ack-preserved` |
| `superseded-ack-kept` | `probe-save-recovery.el` | `techo-tags-crash-superseded-ack-retired` |
| `local-transaction-removed` | `probe-save-recovery.el` | `techo-tags-crash-transaction-rolls-back` |
| `absent-indexed-as-empty` | `probe-save-recovery.el` | `techo-tags-crash-absent-is-not-empty` |
| `promoted-property-dropped` | `probe-task-promotion.el` | `techo-tags-promotion-keeps-direct-server-tags` |
| `promotion-borrows-source-tags` | `probe-task-promotion.el` | `techo-tags-promotion-does-not-inherit-server-tags` |
