# Incoming-write mutation evidence

Mutants of [incoming-write.el](incoming-write.el) against the whole ERT suite in
[check-incoming-writes.el](check-incoming-writes.el). Crash specs use real SIGKILL
checkpoints, files and SQLite WAL transactions.

65 mutants: 65 killed, 0 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `check-incoming-writes.el` 44 tests.

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `save-omitted` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-refuses-stale-cached-sibling`, `apply-compares-buffer-text-with-disk`, `crash-after-ack` and 11 more |
| `confirmed-target-never-acked` | `incoming-write.el` | killed | check-incoming-writes.el: `crash-after-save`, `crash-during-ack`, `newer-notification-survives-old-ack` and 2 more |
| `dirty-buffer-classified-as-review` | `incoming-write.el` | killed | check-incoming-writes.el: `dirty-shared-file-defers`, `other-file-continues-while-shared-file-dirty` |
| `intent-transaction-removed` | `incoming-write.el` | killed | check-incoming-writes.el: `crash-before-intent` |
| `restart-reconstructs-write-permission` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-refuses-reviewed-intent`, `crash-after-intent`, `crash-before-save` and 4 more |
| `base-advanced-before-file-save` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-refuses-stale-cached-sibling`, `apply-compares-buffer-text-with-disk`, `crash-after-ack` and 12 more |
| `ack-keeps-old-tag-column` | `incoming-write.el` | killed | check-incoming-writes.el: `crash-after-ack`, `crash-after-save`, `crash-during-ack` |
| `ack-keeps-old-wire-node` | `incoming-write.el` | killed | check-incoming-writes.el: `crash-after-ack`, `crash-after-save`, `crash-during-ack` and 3 more |
| `ack-transaction-removed` | `incoming-write.el` | killed | check-incoming-writes.el: `crash-during-ack` |
| `ack-keeps-retired-intent` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `crash-after-ack`, `crash-after-save` and 6 more |
| `prose-only-confirmation` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-rechecks-actual-disk`, `ack-refuses-reviewed-intent`, `crash-after-intent` and 4 more |
| `newer-obligation-deleted` | `incoming-write.el` | killed | check-incoming-writes.el: `newer-notification-survives-old-ack` |
| `dirty-file-blocks-all-files` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `other-file-continues-while-shared-file-dirty` |
| `dirty-prepare-not-deferred` | `incoming-write.el` | killed | check-incoming-writes.el: `prepare-defers-modified-file` |
| `whole-file-overwrites-sibling` | `incoming-write.el` | killed | check-incoming-writes.el: `apply-compares-buffer-text-with-disk`, `narrowed-buffer-applies-whole-file`, `payload-id-must-name-target` and 3 more |
| `saved-local-edit-not-checked` | `incoming-write.el` | killed | check-incoming-writes.el: `review-row-keeps-every-input`, `saved-local-edit-retains-review-inputs` |
| `missing-id-left-retrying` | `incoming-write.el` | killed | check-incoming-writes.el: `missing-id-preserves-file` |
| `duplicate-id-permitted` | `incoming-write.el` | killed | check-incoming-writes.el: `duplicate-id-preserves-file`, `review-row-keeps-every-input` |
| `external-change-not-retained-for-review` | `incoming-write.el` | killed | check-incoming-writes.el: `apply-compares-buffer-text-with-disk`, `external-file-change-not-overwritten`, `review-row-keeps-every-input` |
| `old-permission-applies-new-intent` | `incoming-write.el` | killed | check-incoming-writes.el: `late-permission-cannot-retire-new-intent` |
| `invalid-target-permitted` | `incoming-write.el` | killed | check-incoming-writes.el: `invalid-target-does-not-create-intent`, `payload-id-must-name-target`, `payload-revision-must-match-target` and 2 more |
| `old-target-covers-newer-notification` | `incoming-write.el` | killed | check-incoming-writes.el: `old-target-cannot-cover-newer-notification`, `prepare-needs-covering-notification` |
| `recovery-ignores-dirty-buffer` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `prepare-defers-modified-file`, `recovery-defers-unsaved-edits` |
| `ack-skips-disk-confirmation` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-rechecks-actual-disk`, `review-row-keeps-every-input` |
| `base-revision-cas-removed` | `incoming-write.el` | killed | check-incoming-writes.el: `base-cas-prevents-revision-regression` |
| `review-automatically-resolved` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `ack-refuses-reviewed-intent`, `review-stays-frozen-until-resolution` |
| `stale-cache-accepted` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `ack-refuses-stale-cached-sibling`, `recovery-names-stale-cache-as-file-change` and 2 more |
| `recovery-rewrites-confirmed-file` | `incoming-write.el` | killed | check-incoming-writes.el: `crash-after-save`, `crash-during-ack` |
| `ack-advances-feed-cursor` | `incoming-write.el` | killed | check-incoming-writes.el: `crash-after-ack`, `crash-after-save`, `crash-during-ack` and 1 more |
| `prepare-allows-older-or-equal-target` | `incoming-write.el` | killed | check-incoming-writes.el: `older-or-equal-target-cannot-prepare` |
| `recover-skips-stale-cache-check` | `incoming-write.el` | killed | check-incoming-writes.el: `recovery-names-stale-cache-as-file-change`, `review-row-keeps-every-input` |
| `observe-accepts-duplicate-ids` | `incoming-write.el` | killed | check-incoming-writes.el: `recovery-refuses-duplicated-target`, `review-row-keeps-every-input` |
| `apply-buffer-drops-modified-check` | `incoming-write.el` | killed | check-incoming-writes.el: `apply-defers-buffer-modified-under-another-name` |
| `valid-drops-payload-revision` | `incoming-write.el` | killed | check-incoming-writes.el: `payload-revision-must-match-target` |
| `valid-drops-payload-tags` | `incoming-write.el` | killed | check-incoming-writes.el: `payload-tags-must-match-target` |
| `apply-no-widen` | `incoming-write.el` | killed | check-incoming-writes.el: `narrowed-buffer-applies-whole-file` |
| `ack-drops-review-check` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `ack-refuses-reviewed-intent` |
| `prepare-allows-second-intent` | `incoming-write.el` | killed | check-incoming-writes.el: `pending-intent-blocks-second-prepare` |
| `no-atomic-change-group` | `incoming-write.el` | killed | check-incoming-writes.el: `interrupted-replacement-leaves-buffer-intact` |
| `cache-stale-no-widen` | `incoming-write.el` | killed | check-incoming-writes.el: `recovery-reads-narrowed-buffer-whole` |
| `valid-drops-payload-id` | `incoming-write.el` | killed | check-incoming-writes.el: `payload-id-must-name-target` |
| `valid-drops-whole-node-image` | `incoming-write.el` | killed | check-incoming-writes.el: `target-image-is-one-whole-node` |
| `ack-drops-dirty-check` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified` |
| `prepare-without-notification` | `incoming-write.el` | killed | check-incoming-writes.el: `prepare-needs-covering-notification` |
| `review-stores-base-as-target-revision` | `incoming-write.el` | killed | check-incoming-writes.el: `review-row-keeps-every-input` |
| `apply-skips-file-equality` | `incoming-write.el` | killed | check-incoming-writes.el: `apply-compares-buffer-text-with-disk`, `external-file-change-not-overwritten`, `review-row-keeps-every-input` |
| `valid-payload-id-prefix` | `incoming-write.el` | killed | check-incoming-writes.el: `payload-id-must-name-target` |
| `valid-payload-id-optional` | `incoming-write.el` | killed | check-incoming-writes.el: `payload-id-must-name-target` |
| `valid-payload-id-null-optional` | `incoming-write.el` | killed | check-incoming-writes.el: `payload-id-must-name-target` |
| `valid-node-image-prefix` | `incoming-write.el` | killed | check-incoming-writes.el: `target-image-is-one-whole-node` |
| `valid-node-image-ends-file-starts-heading` | `incoming-write.el` | killed | check-incoming-writes.el: `other-file-continues-while-shared-file-dirty`, `target-image-is-one-whole-node` |
| `valid-node-image-one-top-heading` | `incoming-write.el` | killed | check-incoming-writes.el: `target-image-is-one-whole-node` |
| `valid-node-image-requires-heading` | `incoming-write.el` | killed | check-incoming-writes.el: `other-file-continues-while-shared-file-dirty`, `target-image-is-one-whole-node` |
| `ack-dirty-after-cache-check` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified` |
| `ack-defers-only-changed-text` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified` |
| `prepare-reads-any-notification` | `incoming-write.el` | killed | check-incoming-writes.el: `prepare-needs-covering-notification` |
| `prepare-needs-exact-notification` | `incoming-write.el` | killed | check-incoming-writes.el: `prepare-needs-covering-notification` |
| `prepare-notification-unguarded` | `incoming-write.el` | killed | check-incoming-writes.el: `prepare-needs-covering-notification` |
| `review-identity-named-local` | `incoming-write.el` | killed | check-incoming-writes.el: `review-row-keeps-every-input` |
| `review-local-named-uncertain` | `incoming-write.el` | killed | check-incoming-writes.el: `review-row-keeps-every-input` |
| `review-disk-named-uncertain` | `incoming-write.el` | killed | check-incoming-writes.el: `review-row-keeps-every-input` |
| `review-ack-file-change-named-disk` | `incoming-write.el` | killed | check-incoming-writes.el: `review-row-keeps-every-input` |
| `apply-trusts-modtime` | `incoming-write.el` | killed | check-incoming-writes.el: `apply-compares-buffer-text-with-disk`, `review-row-keeps-every-input` |
| `apply-compares-node-only` | `incoming-write.el` | killed | check-incoming-writes.el: `apply-compares-buffer-text-with-disk`, `external-file-change-not-overwritten` |
| `cache-stale-trusts-modtime` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `review-row-keeps-every-input` |
