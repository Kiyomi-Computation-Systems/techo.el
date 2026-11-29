# Incoming-write mutation evidence

29 mutants; 30 named failure/restored-pass pairs; 27 ERT tests.

All mutations ran in disposable copies outside the repository.
The named ERT assertion failed, then passed after restoration.
Syntax/import errors do not count. Crash rows use real SIGKILL
checkpoints, files and SQLite WAL transactions.

| Mutation | Failing test, then restored pass |
|---|---|
| `save-omitted` | `techo-in-live-apply-persists-target` |
| `confirmed-target-never-acked` | `techo-in-recovery-acknowledges-confirmed-target` |
| `dirty-buffer-classified-as-review` | `techo-in-dirty-shared-file-defers` |
| `intent-transaction-removed` | `techo-in-crash-before-intent` |
| `restart-reconstructs-write-permission` | `techo-in-crash-after-intent` |
| `base-advanced-before-file-save` | `techo-in-crash-before-save` |
| `ack-keeps-old-tag-column` | `techo-in-crash-after-save` |
| `ack-keeps-old-wire-node` | `techo-in-crash-after-save` |
| `ack-transaction-removed` | `techo-in-crash-during-ack` |
| `ack-keeps-retired-intent` | `techo-in-crash-after-ack` |
| `prose-only-confirmation` | `techo-in-tag-only-target-must-be-on-disk` |
| `newer-obligation-deleted` | `techo-in-newer-notification-survives-old-ack` |
| `dirty-file-blocks-all-files` | `techo-in-other-file-continues-while-shared-file-dirty` |
| `dirty-prepare-not-deferred` | `techo-in-prepare-defers-modified-file` |
| `whole-file-overwrites-sibling` | `techo-in-saved-sibling-preserved` |
| `saved-local-edit-not-checked` | `techo-in-saved-local-edit-retains-review-inputs` |
| `missing-id-left-retrying` | `techo-in-missing-id-preserves-file` |
| `duplicate-id-permitted` | `techo-in-duplicate-id-preserves-file` |
| `external-change-not-retained-for-review` | `techo-in-external-file-change-not-overwritten` |
| `old-permission-applies-new-intent` | `techo-in-late-permission-cannot-retire-new-intent` |
| `invalid-target-permitted` | `techo-in-invalid-target-does-not-create-intent` |
| `old-target-covers-newer-notification` | `techo-in-old-target-cannot-cover-newer-notification` |
| `recovery-ignores-dirty-buffer` | `techo-in-recovery-defers-unsaved-edits` |
| `ack-skips-disk-confirmation` | `techo-in-ack-rechecks-actual-disk` |
| `base-revision-cas-removed` | `techo-in-base-cas-prevents-revision-regression` |
| `review-automatically-resolved` | `techo-in-review-stays-frozen-until-resolution` |
| `stale-cache-accepted` | `techo-in-recovery-refuses-stale-cached-buffer` |
| `stale-cache-accepted` | `techo-in-ack-refuses-stale-cached-sibling` |
| `recovery-rewrites-confirmed-file` | `techo-in-crash-after-save` |
| `ack-advances-feed-cursor` | `techo-in-newer-notification-survives-old-ack` |
