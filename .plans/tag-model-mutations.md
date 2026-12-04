# Node tag mutation evidence

Mutants of [tag_model.py](tag_model.py) and the protocol models against the named
specifications in [check-tag-nodes.py](check-tag-nodes.py), then the four explorations. `check-incoming.py` and
`check-bootstrap.py` are historical models of a superseded design; their mutants
show those models are checked, not that the design is current.

86 mutants: 83 killed, 3 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `check-tag-nodes.py` 64 tests; `check-bootstrap.py` passes; `check-incoming.py` passes; `check-note-create.py` passes; `check-note-upload.py` passes.

## Survivors

| Mutant | File | Left to |
|---|---|---|
| `merge-swaps-local-and-remote` | `tag_model.py` | equivalent: (b & l & r) | (l - b) | (r - b) and its cap are symmetric in l and r |
| `create-false-review-after-newer-save` | `check-note-create.py` | slice 0c: the explorations accept any review as an end |
| `upload-false-reconcile-past-next-revision` | `check-note-upload.py` | slice 0c: the explorations accept any reconcile as an end |

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `incoming-acks-by-prose-only` | `check-incoming.py` | killed | check-tag-nodes.py: `incoming_ack_carries_tags_without_own_snapshot`, `incoming_restart_preserves_tag_target`, `incoming_tag_only_change_requires_property_write` and 1 more |
| `incoming-base-is-old-snapshot` | `check-incoming.py` | killed | check-tag-nodes.py: `incoming_ack_carries_tags_without_own_snapshot` |
| `incoming-invents-tag-snapshot` | `check-incoming.py` | killed | check-tag-nodes.py: `incoming_ack_carries_tags_without_own_snapshot` |
| `incoming-forgets-original-base-tags` | `check-incoming.py` | killed | check-tag-nodes.py: `incoming_prepared_target_keeps_agreed_base_pinned`, `incoming_written_file_does_not_ack_base_early` |
| `incoming-prepare-advances-base` | `check-incoming.py` | killed | check-tag-nodes.py: `incoming_ack_carries_tags_without_own_snapshot`, `incoming_prepared_target_keeps_agreed_base_pinned`, `incoming_restart_preserves_tag_target` and 2 more |
| `incoming-write-advances-base-before-ack` | `check-incoming.py` | killed | check-tag-nodes.py: `incoming_written_file_does_not_ack_base_early` |
| `incoming-restart-loses-intent` | `check-incoming.py` | killed | check-tag-nodes.py: `incoming_restart_preserves_tag_target` |
| `incoming-ignores-local-tag-divergence` | `check-incoming.py` | killed | check-tag-nodes.py: `incoming_saved_tag_divergence_keeps_review_inputs` |
| `incoming-review-loses-full-node` | `check-incoming.py` | killed | check-tag-nodes.py: `incoming_saved_tag_divergence_keeps_review_inputs` |
| `incoming-loses-local-tag-save` | `check-incoming.py` | killed | check-tag-nodes.py: `incoming_saved_tag_divergence_keeps_review_inputs` |
| `bootstrap-drops-tags-on-download` | `check-bootstrap.py` | killed | check-tag-nodes.py: `bootstrap_fetches_current_tags_not_snapshot`, `bootstrap_tag_download_survives_staged_restart`, `bootstrap_uncommitted_tag_target_is_discarded` |
| `bootstrap-reads-old-snapshot` | `check-bootstrap.py` | killed | check-tag-nodes.py: `bootstrap_fetches_current_tags_not_snapshot`, `bootstrap_tag_download_survives_staged_restart`, `bootstrap_uncommitted_tag_target_is_discarded` |
| `bootstrap-body-advances-feed-cursor` | `check-bootstrap.py` | killed | check-tag-nodes.py: `bootstrap_fetches_current_tags_not_snapshot`, `bootstrap_tag_download_survives_staged_restart` |
| `bootstrap-crash-commits-staged-tags` | `check-bootstrap.py` | killed | check-tag-nodes.py: `bootstrap_tag_download_survives_staged_restart`, `bootstrap_uncommitted_tag_target_is_discarded` |
| `ignore-tags-in-clean` | `check-note-upload.py` | killed | check-tag-nodes.py: `create_handoff_keeps_later_tag_edit_pending`, `saving_new_raw_tags_retires_ack`, `upload_ack_keeps_newer_tag_edit_pending` and 4 more |
| `recover-by-prose-only` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_recovery_checks_tags`, `upload_unverified_recovery_does_not_infer_success` |
| `omission-clears-server-tags` | `tag_model.py` | killed | check-tag-nodes.py: `upload_freezes_omitted_field_presence`, `upload_omitted_tags_are_preserved` |
| `create-stores-raw-tags` | `check-note-create.py` | killed | check-tag-nodes.py: `create_handoff_carries_normalization_ack`, `create_omitted_tags_default_empty`, `create_response_normalizes_tags` and 2 more |
| `preview-keeps-duplicates` | `tag_model.py` | killed | check-tag-nodes.py: `preview_compares_sets` |
| `preview-reverses-order` | `tag_model.py` | killed | check-tag-nodes.py: `preview_compares_sets` |
| `preview-guesses-unknown-identity` | `tag_model.py` | killed | check-tag-nodes.py: `preview_is_unverified_wherever_the_unprovable_name_sits`, `preview_unknown_is_unverified`, `reconcile_unverified_tags_requires_review` and 1 more |
| `create-inherits-an-unrelated-tag` | `check-note-create.py` | killed | check-tag-nodes.py: `create_omitted_tags_default_empty` |
| `create-tag-save-is-lost` | `check-note-create.py` | killed | check-tag-nodes.py: `create_tag_save_updates_local_content` |
| `tag-save-retires-frozen-attempt` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_ack_keeps_newer_tag_edit_pending`, `upload_lost_reply_keeps_newer_clear_pending`, `upload_retry_freezes_tags_and_preview` and 1 more |
| `clean-invariant-not-just-prose` | `check-note-upload.py` | killed | check-tag-nodes.py: `create_handoff_keeps_later_tag_edit_pending`, `saving_new_raw_tags_retires_ack`, `upload_ack_keeps_newer_tag_edit_pending` and 4 more |
| `create-recovers-by-prose-only` | `check-note-create.py` | killed | check-tag-nodes.py: `create_tag_only_collision_requires_review`, `create_unknown_recovery_requires_review` |
| `create-compares-raw-tags` | `check-note-create.py` | killed | check-tag-nodes.py: `create_normalized_recovery_establishes` |
| `create-distrusts-own-success` | `check-note-create.py` | killed | check-tag-nodes.py: `create_handoff_carries_normalization_ack`, `create_success_is_authoritative` |
| `create-rebuilds-frozen-request` | `check-note-create.py` | killed | check-tag-nodes.py: `create_retry_freezes_original_tags` |
| `handoff-overwrites-local-tags` | `check-note-create.py` | killed | check-tag-nodes.py: `create_handoff_carries_normalization_ack`, `create_handoff_keeps_later_tag_edit_pending` |
| `handoff-loses-normalization-ack` | `check-note-create.py` | killed | check-tag-nodes.py: `create_handoff_carries_normalization_ack` |
| `create-retains-redundant-correspondence` | `check-note-create.py` | killed | check-tag-nodes.py: `create_canonical_tags_need_no_correspondence` |
| `upload-retains-redundant-correspondence` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_canonical_tags_need_no_correspondence` |
| `upload-rebuilds-frozen-attempt` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_retry_freezes_tags_and_preview` |
| `upload-loses-frozen-preview` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lost_reply_keeps_newer_clear_pending`, `upload_retry_freezes_tags_and_preview` |
| `ack-overwrites-newer-tags` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_ack_keeps_newer_tag_edit_pending`, `upload_lost_reply_keeps_newer_clear_pending` |
| `ack-retains-superseded-correspondence` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_ack_keeps_newer_tag_edit_pending` |
| `upload-distrusts-own-success` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_finishes_without_upload`, `saving_new_raw_tags_retires_ack`, `saving_same_raw_tags_preserves_ack` and 3 more |
| `ack-not-durable` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_finishes_without_upload`, `saving_same_raw_tags_preserves_ack`, `upload_restart_retains_normalization_ack` and 1 more |
| `same-raw-save-loses-ack` | `check-note-upload.py` | killed | check-tag-nodes.py: `saving_same_raw_tags_preserves_ack` |
| `changed-raw-save-retains-ack` | `check-note-upload.py` | killed | check-tag-nodes.py: `saving_new_raw_tags_retires_ack` |
| `correspondence-matches-any-raw` | `tag_model.py` | killed | check-tag-nodes.py: `upload_old_correspondence_cannot_mask_new_tags` |
| `canonical-write-ignores-generation` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_requires_current_generation` |
| `canonical-write-ignores-raw` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_requires_unchanged_raw_tags` |
| `canonical-write-does-nothing` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_finishes_without_upload` |
| `empty-means-omitted` | `tag_model.py` | killed | check-tag-nodes.py: `upload_explicit_empty_clears_tags` |
| `freeze-omission-as-empty` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_freezes_omitted_field_presence` |
| `unknown-base-is-clean` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_unknown_base_is_not_clean` |
| `merge-resurrects-deletions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names`, `merge_membership_truth_table` and 4 more |
| `merge-drops-local-additions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_divergent_renames_keeps_both_names`, `merge_membership_truth_table` and 4 more |
| `merge-keeps-duplicate-additions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `merge_removes_from_both_sides_and_keeps_additions` and 6 more |
| `merge-refuses-fifty` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty` |
| `merge-allows-fifty-one` | `tag_model.py` | killed | check-tag-nodes.py: `merge_over_fifty_requires_review`, `reconcile_propagates_tag_cap_review` |
| `reconcile-drops-local-prose` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_local_prose_with_remote_rename`, `reconcile_omitted_property_keeps_remote_tags` |
| `reconcile-drops-remote-prose` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_remote_prose_with_local_tags`, `reconcile_uses_acknowledged_raw_spelling` |
| `reconcile-refuses-agreed-prose` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_matching_prose_edits_agree` |
| `reconcile-overwrites-competing-prose` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_competing_prose_requires_review` |
| `reconcile-accepts-unproved-tags` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_unknown_base_requires_review`, `reconcile_unverified_tags_requires_review`, `reconcile_unverified_tags_requires_review_with_unchanged_remote_tags` |
| `reconcile-forgets-acknowledged-spelling` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_uses_acknowledged_raw_spelling` |
| `omitted-local-tags-mean-clear` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_omitted_property_keeps_remote_tags`, `upload_freezes_omitted_field_presence` |
| `reconcile-ignores-restored-tags` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_local_prose_with_remote_rename`, `reconcile_omitted_property_keeps_remote_tags`, `reconcile_remote_prose_with_local_tags` and 1 more |
| `reconcile-swallows-cap-review` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_propagates_tag_cap_review` |
| `merge-drops-remote-additions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names` and 7 more |
| `merge-drops-kept-tags` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `reconcile_omitted_property_keeps_remote_tags` and 1 more |
| `merge-ignores-local-removals` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `merge_removes_from_both_sides_and_keeps_additions` and 1 more |
| `merge-ignores-remote-removals` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `merge_removes_from_both_sides_and_keeps_additions` and 2 more |
| `merge-intersects-additions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names` and 8 more |
| `merge-shared-addition-cancels` | `tag_model.py` | killed | check-tag-nodes.py: `merge_membership_truth_table`, `merge_shared_addition_is_one_tag` |
| `merge-ignores-base` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `merge_removes_from_both_sides_and_keeps_additions` and 3 more |
| `merge-local-removal-as-addition` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names` and 5 more |
| `merge-remote-removal-as-addition` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names` and 7 more |
| `cap-on-input-union` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs` |
| `server-sorts-descending` | `tag_model.py` | killed | check-tag-nodes.py: `create_response_tags_are_sorted_and_distinct` |
| `unverified-passes-raw-when-remote-unchanged` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_unverified_tags_requires_review_with_unchanged_remote_tags` |
| `prose-review-loses-to-tag-review` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_competing_prose_requires_review` |
| `upload-false-reconcile-with-newer-save` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lost_reply_keeps_newer_clear_pending` |
| `merge-flips-row-100-only` | `tag_model.py` | killed | check-tag-nodes.py: `merge_divergent_renames_keeps_both_names`, `merge_membership_truth_table` |
| `server-keeps-duplicates` | `tag_model.py` | killed | check-tag-nodes.py: `create_response_tags_are_sorted_and_distinct` |
| `server-insertion-order` | `tag_model.py` | killed | check-tag-nodes.py: `create_response_tags_are_sorted_and_distinct` |
| `preview-unverified-only-when-first` | `tag_model.py` | killed | check-tag-nodes.py: `preview_is_unverified_wherever_the_unprovable_name_sits` |
| `preview-unverified-only-after-first` | `tag_model.py` | killed | check-tag-nodes.py: `preview_is_unverified_wherever_the_unprovable_name_sits`, `preview_unknown_is_unverified`, `reconcile_unverified_tags_requires_review` and 1 more |
| `preview-none-as-empty` | `tag_model.py` | killed | check-tag-nodes.py: `preview_keeps_omitted_apart_from_empty` |
| `reconcile-merges-raw-local` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_uses_acknowledged_raw_spelling` |
