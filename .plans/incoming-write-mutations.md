# Incoming-write mutation evidence

Mutants of [incoming-write.el](incoming-write.el), and of the parts of
[local-boundary.el](local-boundary.el) only a live incoming write shows, against the
whole ERT suite in [check-incoming-writes.el](check-incoming-writes.el). Crash specs use
real SIGKILL checkpoints, files and SQLite WAL transactions.

110 mutants: 109 killed, 1 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `check-incoming-writes.el` 73 tests.

## Survivors

| Mutant | File | Left to |
|---|---|---|
| `apply-buffer-drops-modified-check` | `incoming-write.el` | Equivalent since slice 0i (L14): `techo-in-apply` defers first when any buffer visiting the file under any name is modified, and the buffer apply then works in is one of those, so its own check can never see a modified buffer. Its spec reached it only through the file-name gap. |

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `save-omitted` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-refuses-stale-cached-sibling`, `apply-compares-buffer-text-with-disk`, `apply-through-a-link-updates-the-linked-buffer` and 29 more |
| `confirmed-target-never-acked` | `incoming-write.el` | killed | check-incoming-writes.el: `crash-after-save`, `crash-during-ack`, `newer-notification-survives-old-ack` and 2 more |
| `dirty-buffer-classified-as-review` | `incoming-write.el` | killed | check-incoming-writes.el: `apply-defers-buffer-modified-under-another-name`, `dirty-shared-file-defers`, `other-file-continues-while-shared-file-dirty` and 2 more |
| `intent-transaction-removed` | `incoming-write.el` | killed | check-incoming-writes.el: `crash-before-intent` |
| `restart-reconstructs-write-permission` | `incoming-write.el` | killed | check-incoming-writes.el: `recovery-refuses-duplicated-target`, `review-row-keeps-every-input` |
| `base-advanced-before-file-save` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-refuses-stale-cached-sibling`, `apply-compares-buffer-text-with-disk`, `apply-through-a-link-updates-the-linked-buffer` and 27 more |
| `ack-keeps-old-tag-column` | `incoming-write.el` | killed | check-incoming-writes.el: `crash-after-ack`, `crash-after-save`, `crash-during-ack` |
| `ack-keeps-old-wire-node` | `incoming-write.el` | killed | check-incoming-writes.el: `crash-after-ack`, `crash-after-save`, `crash-during-ack` and 3 more |
| `ack-transaction-removed` | `incoming-write.el` | killed | check-incoming-writes.el: `crash-during-ack` |
| `ack-keeps-retired-intent` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `crash-after-ack`, `crash-after-save` and 7 more |
| `prose-only-confirmation` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-rechecks-actual-disk`, `blocked-writes-are-reviewed-until-their-cause-changes`, `crash-after-intent` and 3 more |
| `newer-obligation-deleted` | `incoming-write.el` | killed | check-incoming-writes.el: `newer-notification-survives-old-ack` |
| `dirty-file-blocks-all-files` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `other-file-continues-while-shared-file-dirty` |
| `dirty-prepare-not-deferred` | `incoming-write.el` | killed | check-incoming-writes.el: `buffer-under-a-quoted-name-is-found`, `hard-linked-buffer-defers`, `prepare-defers-modified-file` and 1 more |
| `whole-file-overwrites-sibling` | `incoming-write.el` | killed | check-incoming-writes.el: `apply-compares-buffer-text-with-disk`, `narrowed-buffer-applies-whole-file`, `outside-write-before-the-rename-is-kept` and 4 more |
| `saved-local-edit-not-checked` | `incoming-write.el` | killed | check-incoming-writes.el: `review-row-keeps-every-input`, `saved-local-edit-retains-review-inputs` |
| `missing-id-left-retrying` | `incoming-write.el` | killed | check-incoming-writes.el: `missing-id-preserves-file` |
| `duplicate-id-permitted` | `incoming-write.el` | killed | check-incoming-writes.el: `duplicate-id-preserves-file`, `review-row-keeps-every-input` |
| `external-change-not-retained-for-review` | `incoming-write.el` | killed | check-incoming-writes.el: `apply-compares-buffer-text-with-disk`, `external-file-change-not-overwritten`, `outside-write-before-the-rename-is-kept` and 1 more |
| `old-permission-applies-new-intent` | `incoming-write.el` | killed | check-incoming-writes.el: `late-permission-cannot-retire-new-intent` |
| `invalid-target-permitted` | `incoming-write.el` | killed | check-incoming-writes.el: `invalid-target-does-not-create-intent`, `payload-id-must-name-target`, `payload-revision-must-match-target` and 2 more |
| `old-target-covers-newer-notification` | `incoming-write.el` | killed | check-incoming-writes.el: `old-target-cannot-cover-newer-notification`, `prepare-needs-covering-notification` |
| `recovery-ignores-dirty-buffer` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `buffer-under-a-quoted-name-is-found`, `hard-linked-buffer-defers` and 3 more |
| `ack-skips-disk-confirmation` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-rechecks-actual-disk`, `review-row-keeps-every-input` |
| `base-revision-cas-removed` | `incoming-write.el` | killed | check-incoming-writes.el: `base-cas-prevents-revision-regression` |
| `review-automatically-resolved` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `ack-refuses-reviewed-intent`, `blocked-writes-are-reviewed-until-their-cause-changes` and 1 more |
| `stale-cache-accepted` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `ack-refuses-stale-cached-sibling`, `apply-compares-buffer-text-with-disk` and 40 more |
| `recovery-rewrites-confirmed-file` | `incoming-write.el` | killed | check-incoming-writes.el: `crash-after-save`, `crash-during-ack` |
| `ack-advances-feed-cursor` | `incoming-write.el` | killed | check-incoming-writes.el: `crash-after-ack`, `crash-after-save`, `crash-during-ack` and 1 more |
| `prepare-allows-older-or-equal-target` | `incoming-write.el` | killed | check-incoming-writes.el: `older-or-equal-target-cannot-prepare` |
| `recover-skips-stale-cache-check` | `incoming-write.el` | killed | check-incoming-writes.el: `recovery-names-stale-cache-as-file-change`, `review-row-keeps-every-input` |
| `observe-accepts-duplicate-ids` | `incoming-write.el` | killed | check-incoming-writes.el: `recovery-refuses-duplicated-target`, `review-row-keeps-every-input` |
| `valid-drops-payload-revision` | `incoming-write.el` | killed | check-incoming-writes.el: `payload-revision-must-match-target` |
| `valid-drops-payload-tags` | `incoming-write.el` | killed | check-incoming-writes.el: `payload-tags-must-match-target` |
| `apply-no-widen` | `incoming-write.el` | killed | check-incoming-writes.el: `live-apply-keeps-the-view`, `narrowed-buffer-applies-whole-file` |
| `ack-drops-review-check` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `ack-refuses-reviewed-intent` |
| `prepare-allows-second-intent` | `incoming-write.el` | killed | check-incoming-writes.el: `pending-intent-blocks-second-prepare` |
| `no-atomic-change-group` | `local-boundary.el` | killed | check-incoming-writes.el: `interrupted-replacement-leaves-buffer-intact` |
| `cache-stale-no-widen` | `incoming-write.el` | killed | check-incoming-writes.el: `recovery-reads-narrowed-buffer-whole` |
| `valid-drops-payload-id` | `incoming-write.el` | killed | check-incoming-writes.el: `payload-id-must-name-target` |
| `valid-drops-whole-node-image` | `incoming-write.el` | killed | check-incoming-writes.el: `target-image-is-one-whole-node` |
| `ack-drops-dirty-check` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `symlinked-buffer-defers-every-step` |
| `prepare-without-notification` | `incoming-write.el` | killed | check-incoming-writes.el: `prepare-needs-covering-notification` |
| `review-stores-base-as-target-revision` | `incoming-write.el` | killed | check-incoming-writes.el: `review-row-keeps-every-input` |
| `apply-skips-file-equality` | `incoming-write.el` | killed | check-incoming-writes.el: `apply-compares-buffer-text-with-disk`, `external-file-change-not-overwritten`, `outside-write-before-the-rename-is-kept` and 1 more |
| `valid-payload-id-prefix` | `incoming-write.el` | killed | check-incoming-writes.el: `payload-id-must-name-target` |
| `valid-payload-id-optional` | `incoming-write.el` | killed | check-incoming-writes.el: `payload-id-must-name-target` |
| `valid-payload-id-null-optional` | `incoming-write.el` | killed | check-incoming-writes.el: `payload-id-must-name-target` |
| `valid-node-image-prefix` | `incoming-write.el` | killed | check-incoming-writes.el: `target-image-is-one-whole-node` |
| `valid-node-image-ends-file-starts-heading` | `incoming-write.el` | killed | check-incoming-writes.el: `live-apply-is-no-undo-step`, `live-apply-keeps-the-view`, `other-file-continues-while-shared-file-dirty` and 3 more |
| `valid-node-image-one-top-heading` | `incoming-write.el` | killed | check-incoming-writes.el: `target-image-is-one-whole-node` |
| `valid-node-image-requires-heading` | `incoming-write.el` | killed | check-incoming-writes.el: `live-apply-is-no-undo-step`, `live-apply-keeps-the-view`, `other-file-continues-while-shared-file-dirty` and 3 more |
| `ack-dirty-after-cache-check` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `symlinked-buffer-defers-every-step` |
| `ack-defers-only-changed-text` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified` |
| `prepare-reads-any-notification` | `incoming-write.el` | killed | check-incoming-writes.el: `prepare-needs-covering-notification` |
| `prepare-needs-exact-notification` | `incoming-write.el` | killed | check-incoming-writes.el: `prepare-needs-covering-notification` |
| `prepare-notification-unguarded` | `incoming-write.el` | killed | check-incoming-writes.el: `prepare-needs-covering-notification` |
| `review-identity-named-local` | `incoming-write.el` | killed | check-incoming-writes.el: `review-row-keeps-every-input` |
| `review-local-named-uncertain` | `incoming-write.el` | killed | check-incoming-writes.el: `review-row-keeps-every-input` |
| `review-disk-named-uncertain` | `incoming-write.el` | killed | check-incoming-writes.el: `review-row-keeps-every-input` |
| `review-ack-file-change-named-disk` | `incoming-write.el` | killed | check-incoming-writes.el: `review-row-keeps-every-input` |
| `apply-trusts-modtime` | `incoming-write.el` | killed | check-incoming-writes.el: `apply-compares-buffer-text-with-disk`, `review-row-keeps-every-input` |
| `apply-compares-node-only` | `incoming-write.el` | killed | check-incoming-writes.el: `apply-compares-buffer-text-with-disk`, `external-file-change-not-overwritten`, `outside-write-before-the-rename-is-kept` |
| `cache-stale-trusts-modtime` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `review-row-keeps-every-input` |
| `dirty-by-name-only` | `incoming-write.el` | killed | check-incoming-writes.el: `buffer-under-a-quoted-name-is-found`, `hard-linked-buffer-defers`, `symlinked-buffer-defers-every-step` |
| `cache-stale-by-name-only` | `incoming-write.el` | killed | check-incoming-writes.el: `recovery-checks-every-buffer-on-the-file`, `recovery-sees-a-stale-buffer-through-a-link` |
| `apply-finds-buffer-by-name` | `incoming-write.el` | killed | check-incoming-writes.el: `apply-through-a-link-updates-the-linked-buffer`, `buffer-of-a-moved-file-is-not-edited`, `two-buffers-on-one-file-defer` |
| `buffers-without-file-numbers` | `local-boundary.el` | killed | check-incoming-writes.el: `buffer-of-a-moved-file-is-not-edited`, `hard-linked-buffer-defers` |
| `recover-reviews-untouched-intent` | `incoming-write.el` | killed | check-incoming-writes.el: `blocked-writes-are-reviewed-until-their-cause-changes`, `crash-after-intent`, `crash-before-save` and 2 more |
| `ack-reviews-untouched-intent` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-rechecks-actual-disk` |
| `untouched-means-the-target` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-rechecks-actual-disk`, `blocked-writes-are-reviewed-until-their-cause-changes`, `crash-after-intent` and 3 more |
| `retire-keeps-the-intent` | `incoming-write.el` | killed | check-incoming-writes.el: `blocked-writes-are-reviewed-until-their-cause-changes`, `crash-after-intent`, `crash-before-save` and 1 more |
| `retire-drops-the-incoming-work` | `incoming-write.el` | killed | check-incoming-writes.el: `blocked-writes-are-reviewed-until-their-cause-changes`, `crash-after-intent`, `crash-before-save` and 1 more |
| `ack-skips-the-durability-sync` | `incoming-write.el` | killed | check-incoming-writes.el: `write-is-durable-before-the-ack` |
| `write-with-fsync-off` | `local-boundary.el` | killed | check-incoming-writes.el: `write-is-durable-before-the-ack` |
| `ack-forgets-its-own-write` | `incoming-write.el` | killed | check-incoming-writes.el: `own-write-is-not-an-external-change` |
| `closed-file-visited` | `incoming-write.el` | killed | check-incoming-writes.el: `buffer-of-a-moved-file-is-not-edited`, `closed-file-is-written-without-visiting-it`, `external-file-change-not-overwritten` and 6 more |
| `closed-file-runs-mode-hooks` | `incoming-write.el` | killed | check-incoming-writes.el: `worker-write-runs-no-hook-and-no-timer` |
| `unwritable-file-written` | `incoming-write.el` | killed | check-incoming-writes.el: `unwritable-file-goes-to-review` |
| `file-encoding-not-checked` | `incoming-write.el` | killed | check-incoming-writes.el: `coding-cookie-file-is-not-rewritten`, `file-not-in-utf-8-is-not-rewritten` |
| `write-adds-a-final-newline` | `incoming-write.el` | killed | check-incoming-writes.el: `target-without-final-newline-is-written-exactly` |
| `live-write-takes-a-lock` | `local-boundary.el` | killed | check-incoming-writes.el: `live-apply-takes-no-lock-file` |
| `failed-write-leaves-the-remote-text` | `local-boundary.el` | killed | check-incoming-writes.el: `failed-write-restores-the-buffer`, `outside-write-before-the-rename-is-kept` |
| `apply-moves-point` | `incoming-write.el` | killed | check-incoming-writes.el: `live-apply-keeps-the-view` |
| `replace-wholesale` | `local-boundary.el` | killed | check-incoming-writes.el: `live-apply-keeps-the-view` |
| `undo-keeps-the-remote-change` | `local-boundary.el` | killed | check-incoming-writes.el: `live-apply-is-no-undo-step` |
| `visited-modtime-not-updated` | `local-boundary.el` | killed | check-incoming-writes.el: `live-apply-is-no-undo-step` |
| `file-number-left-stale` | `local-boundary.el` | killed | check-incoming-writes.el: `live-apply-is-no-undo-step` |
| `B15-closed-path-text-by-emacs-not-contract` | `incoming-write.el` | killed | check-incoming-writes.el: `written-text-comes-from-the-contract-decoder` |
| `buffer-coding-not-checked` | `incoming-write.el` | killed | check-incoming-writes.el: `buffer-not-in-utf-8-is-not-written` |
| `buffer-marked-from-the-disk-after-the-rename` | `local-boundary.el` | killed | check-incoming-writes.el: `persons-save-after-a-racing-sync-is-questioned` |
| `write-not-told-what-was-read` | `incoming-write.el` | killed | check-incoming-writes.el: `outside-write-before-the-rename-is-kept` |
| `changed-underneath-not-retried` | `incoming-write.el` | killed | check-incoming-writes.el: `outside-write-before-the-rename-is-kept` |
| `changed-underneath-retried-for-ever` | `incoming-write.el` | killed | check-incoming-writes.el: `outside-write-before-the-rename-is-kept` |
| `record-from-the-disk-not-the-receipt` | `incoming-write.el` | killed | check-incoming-writes.el: `own-write-record-is-what-the-worker-wrote` |
| `moved-buffer-edited` | `incoming-write.el` | killed | check-incoming-writes.el: `buffer-of-a-moved-file-is-not-edited` |
| `two-buffers-written` | `incoming-write.el` | killed | check-incoming-writes.el: `two-buffers-on-one-file-defer` |
| `owner-not-checked` | `incoming-write.el` | killed | check-incoming-writes.el: `file-owned-by-another-user-is-not-written` |
| `directory-not-checked` | `incoming-write.el` | killed | check-incoming-writes.el: `blocked-writes-are-reviewed-until-their-cause-changes` |
| `hard-link-not-checked` | `incoming-write.el` | killed | check-incoming-writes.el: `blocked-writes-are-reviewed-until-their-cause-changes` |
| `read-only-buffer-not-checked` | `incoming-write.el` | killed | check-incoming-writes.el: `blocked-writes-are-reviewed-until-their-cause-changes` |
| `read-only-text-not-checked` | `incoming-write.el` | killed | check-incoming-writes.el: `blocked-writes-are-reviewed-until-their-cause-changes` |
| `blocked-review-keeps-no-state` | `incoming-write.el` | killed | check-incoming-writes.el: `blocked-writes-are-reviewed-until-their-cause-changes` |
| `blocked-review-never-released` | `incoming-write.el` | killed | check-incoming-writes.el: `blocked-writes-are-reviewed-until-their-cause-changes` |
| `every-review-released` | `incoming-write.el` | killed | check-incoming-writes.el: `ack-defers-while-buffer-modified`, `ack-refuses-reviewed-intent`, `review-stays-frozen-until-resolution` |
| `write-state-ignores-the-directory` | `incoming-write.el` | killed | check-incoming-writes.el: `blocked-writes-are-reviewed-until-their-cause-changes` |
| `write-state-ignores-buffers` | `incoming-write.el` | killed | check-incoming-writes.el: `blocked-writes-are-reviewed-until-their-cause-changes` |
| `B14-stale-check-first-buffer-only` | `incoming-write.el` | killed | check-incoming-writes.el: `recovery-checks-every-buffer-on-the-file` |
| `B16-ack-syncs-dir-before-record-not-file` | `incoming-write.el` | killed | check-incoming-writes.el: `write-is-durable-before-the-ack` |
