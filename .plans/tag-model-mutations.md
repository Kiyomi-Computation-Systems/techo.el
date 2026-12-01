# Node tag mutation evidence

Mutants of [tag_model.py](tag_model.py) and the protocol models against the named
specifications in [check-tag-nodes.py](check-tag-nodes.py), then the four explorations. `check-incoming.py` and
`check-bootstrap.py` are historical models of a superseded design; their mutants
show those models are checked, not that the design is current.

169 mutants: 168 killed, 1 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `check-tag-nodes.py` 136 tests; `check-bootstrap.py` passes; `check-incoming.py` passes; `check-note-create.py` passes; `check-note-upload.py` passes.

## Survivors

| Mutant | File | Left to |
|---|---|---|
| `merge-swaps-local-and-remote` | `tag_model.py` | equivalent: (b & l & r) | (l - b) | (r - b) and its cap are symmetric in l and r |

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
| `ignore-tags-in-clean` | `check-note-upload.py` | killed | check-tag-nodes.py: `create_handoff_keeps_later_tag_edit_pending`, `saving_new_raw_tags_retires_ack`, `upload_ack_keeps_newer_tag_edit_pending` and 11 more |
| `recover-by-prose-only` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_unverified_recovery_does_not_infer_success`, `upload_recovery_checks_tags`, `upload_lost_reply_then_peer_restore_keeps_the_restored_tag` and 2 more |
| `omission-clears-server-tags` | `tag_model.py` | killed | check-tag-nodes.py: `upload_freezes_omitted_field_presence`, `upload_omitted_tags_are_preserved`, `upload_apply_keeps_an_omitted_tags_property_omitted` |
| `create-stores-raw-tags` | `check-note-create.py` | killed | check-tag-nodes.py: `create_handoff_carries_normalization_ack`, `create_omitted_tags_default_empty`, `create_response_normalizes_tags` and 5 more |
| `preview-keeps-duplicates` | `tag_model.py` | killed | check-tag-nodes.py: `preview_compares_sets` |
| `preview-reverses-order` | `tag_model.py` | killed | check-tag-nodes.py: `preview_compares_sets` |
| `preview-guesses-unknown-identity` | `tag_model.py` | killed | check-tag-nodes.py: `create_unknown_recovery_requires_review`, `preview_is_unverified_wherever_the_unprovable_name_sits`, `preview_unknown_is_unverified` and 7 more |
| `create-inherits-an-unrelated-tag` | `check-note-create.py` | killed | check-tag-nodes.py: `create_omitted_tags_default_empty`, `create_apply_keeps_an_omitted_tags_property_omitted` |
| `create-tag-save-is-lost` | `check-note-create.py` | killed | check-tag-nodes.py: `create_tag_save_updates_local_content`, `create_title_change_frees_a_refused_create` |
| `tag-save-retires-frozen-attempt` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_ack_keeps_newer_tag_edit_pending`, `upload_lost_reply_keeps_newer_clear_pending`, `upload_retry_freezes_tags_and_preview` and 6 more |
| `clean-invariant-not-just-prose` | `check-note-upload.py` | killed | check-tag-nodes.py: `create_handoff_keeps_later_tag_edit_pending`, `saving_new_raw_tags_retires_ack`, `upload_ack_keeps_newer_tag_edit_pending` and 11 more |
| `create-recovers-by-prose-only` | `check-note-create.py` | killed | check-tag-nodes.py: `create_unknown_recovery_requires_review`, `create_unprovable_record_keeps_candidate_and_alternative` |
| `create-compares-raw-tags` | `check-note-create.py` | killed | check-tag-nodes.py: `create_revision_1_recovery_keeps_the_tag_correspondence` |
| `create-distrusts-own-success` | `check-note-create.py` | killed | check-tag-nodes.py: `create_handoff_carries_normalization_ack`, `create_reorder_during_flight_keeps_acknowledgment`, `create_reordered_tags_stay_clean_after_handoff` and 1 more |
| `create-rebuilds-frozen-request` | `check-note-create.py` | killed | check-tag-nodes.py: `create_retry_freezes_original_tags`, `create_401_keeps_the_create_frozen` |
| `handoff-overwrites-local-tags` | `check-note-create.py` | killed | check-tag-nodes.py: `create_handoff_carries_normalization_ack`, `create_handoff_keeps_later_tag_edit_pending` |
| `handoff-loses-normalization-ack` | `check-note-create.py` | killed | check-tag-nodes.py: `create_handoff_carries_normalization_ack`, `create_reorder_during_flight_keeps_acknowledgment`, `create_reordered_tags_stay_clean_after_handoff` |
| `create-retains-redundant-correspondence` | `check-note-create.py` | killed | check-tag-nodes.py: `create_canonical_tags_need_no_correspondence` |
| `upload-retains-redundant-correspondence` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_canonical_tags_need_no_correspondence` |
| `upload-rebuilds-frozen-attempt` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_retry_freezes_tags_and_preview` |
| `upload-loses-frozen-preview` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lost_reply_keeps_newer_clear_pending`, `upload_retry_freezes_tags_and_preview`, `upload_unverified_recovery_does_not_infer_success` and 12 more |
| `ack-overwrites-newer-tags` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_ack_keeps_newer_tag_edit_pending`, `upload_lost_reply_keeps_newer_clear_pending`, `upload_save_that_drops_the_tags_property_keeps_agreed_tags` |
| `ack-retains-superseded-correspondence` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_ack_keeps_newer_tag_edit_pending` |
| `upload-distrusts-own-success` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_finishes_without_upload`, `saving_new_raw_tags_retires_ack`, `saving_same_raw_tags_preserves_ack` and 5 more |
| `ack-not-durable` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_finishes_without_upload`, `saving_same_raw_tags_preserves_ack`, `upload_restart_retains_normalization_ack` and 3 more |
| `same-raw-save-loses-ack` | `check-note-upload.py` | killed | check-tag-nodes.py: `saving_same_raw_tags_preserves_ack`, `upload_reordered_tags_are_not_an_edit` |
| `changed-raw-save-retains-ack` | `check-note-upload.py` | killed | check-tag-nodes.py: `saving_new_raw_tags_retires_ack` |
| `correspondence-matches-any-raw` | `tag_model.py` | killed | check-tag-nodes.py: `upload_old_correspondence_cannot_mask_new_tags` |
| `canonical-write-ignores-generation` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_requires_current_generation` |
| `canonical-write-ignores-raw` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_requires_unchanged_raw_tags` |
| `canonical-write-does-nothing` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_finishes_without_upload` |
| `empty-means-omitted` | `tag_model.py` | killed | check-tag-nodes.py: `upload_explicit_empty_clears_tags`, `upload_lost_reply_then_peer_restore_keeps_the_restored_tag` |
| `freeze-omission-as-empty` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_freezes_omitted_field_presence` |
| `unknown-base-is-clean` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_unknown_base_is_not_clean` |
| `merge-resurrects-deletions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names`, `merge_membership_truth_table` and 8 more |
| `merge-drops-local-additions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_divergent_renames_keeps_both_names`, `merge_membership_truth_table` and 4 more |
| `merge-keeps-duplicate-additions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `merge_removes_from_both_sides_and_keeps_additions` and 13 more |
| `merge-refuses-fifty` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty` |
| `merge-allows-fifty-one` | `tag_model.py` | killed | check-tag-nodes.py: `merge_over_fifty_requires_review`, `reconcile_propagates_tag_cap_review` |
| `reconcile-drops-local-prose` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_local_prose_with_remote_rename`, `reconcile_omitted_property_keeps_remote_tags`, `upload_metadata_revision_is_not_ours` and 1 more |
| `reconcile-drops-remote-prose` | `tag_model.py` | killed | check-tag-nodes.py: `upload_apply_with_a_candidate_acts_only_on_a_merge_both_give`, `reconcile_remote_prose_with_local_tags`, `reconcile_uses_acknowledged_raw_spelling` and 8 more |
| `reconcile-refuses-agreed-prose` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_matching_prose_edits_agree` |
| `reconcile-overwrites-competing-prose` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_competing_prose_requires_review`, `upload_moved_head_while_confirming_decides_without_reading_again`, `upload_omitted_tags_copy_with_other_tags_is_not_ours` and 1 more |
| `reconcile-accepts-unproved-tags` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_unknown_base_requires_review`, `reconcile_unverified_tags_requires_review`, `reconcile_unverified_tags_requires_review_with_unchanged_remote_tags` |
| `reconcile-forgets-acknowledged-spelling` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_uses_acknowledged_raw_spelling` |
| `omitted-local-tags-mean-clear` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_omitted_property_keeps_remote_tags`, `upload_freezes_omitted_field_presence`, `upload_apply_keeps_an_omitted_tags_property_omitted` and 2 more |
| `reconcile-ignores-restored-tags` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_local_prose_with_remote_rename`, `reconcile_omitted_property_keeps_remote_tags`, `reconcile_remote_prose_with_local_tags` and 6 more |
| `reconcile-swallows-cap-review` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_propagates_tag_cap_review` |
| `merge-drops-remote-additions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names` and 12 more |
| `merge-drops-kept-tags` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `reconcile_omitted_property_keeps_remote_tags` and 8 more |
| `merge-ignores-local-removals` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `merge_removes_from_both_sides_and_keeps_additions` and 2 more |
| `merge-ignores-remote-removals` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `merge_removes_from_both_sides_and_keeps_additions` and 5 more |
| `merge-intersects-additions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names` and 13 more |
| `merge-shared-addition-cancels` | `tag_model.py` | killed | check-tag-nodes.py: `merge_membership_truth_table`, `merge_shared_addition_is_one_tag` |
| `merge-ignores-base` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `merge_removes_from_both_sides_and_keeps_additions` and 6 more |
| `merge-local-removal-as-addition` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names` and 6 more |
| `merge-remote-removal-as-addition` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names` and 12 more |
| `cap-on-input-union` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs` |
| `server-sorts-descending` | `tag_model.py` | killed | check-tag-nodes.py: `create_response_tags_are_sorted_and_distinct` |
| `unverified-passes-raw-when-remote-unchanged` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_unverified_tags_requires_review_with_unchanged_remote_tags` |
| `prose-review-loses-to-tag-review` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_competing_prose_requires_review`, `upload_moved_head_while_confirming_decides_without_reading_again`, `upload_omitted_tags_copy_with_other_tags_is_not_ours` and 1 more |
| `create-false-review-after-newer-save` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `upload-false-reconcile-past-next-revision` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_head_equal_to_attempt_is_adopted_without_probe` |
| `upload-false-reconcile-with-newer-save` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lost_reply_keeps_newer_clear_pending` |
| `merge-flips-row-100-only` | `tag_model.py` | killed | check-tag-nodes.py: `merge_divergent_renames_keeps_both_names`, `merge_membership_truth_table`, `upload_omitted_tags_keep_a_peer_tag_change` |
| `server-keeps-duplicates` | `tag_model.py` | killed | check-tag-nodes.py: `create_response_tags_are_sorted_and_distinct` |
| `server-insertion-order` | `tag_model.py` | killed | check-tag-nodes.py: `create_response_tags_are_sorted_and_distinct` |
| `preview-unverified-only-when-first` | `tag_model.py` | killed | check-tag-nodes.py: `preview_is_unverified_wherever_the_unprovable_name_sits` |
| `preview-unverified-only-after-first` | `tag_model.py` | killed | check-tag-nodes.py: `create_unknown_recovery_requires_review`, `preview_is_unverified_wherever_the_unprovable_name_sits`, `preview_unknown_is_unverified` and 7 more |
| `preview-none-as-empty` | `tag_model.py` | killed | check-tag-nodes.py: `preview_keeps_omitted_apart_from_empty` |
| `reconcile-merges-raw-local` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_uses_acknowledged_raw_spelling` |
| `upload-refuses-503` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_503_resends_the_frozen_request`, `upload_budget_stalls_a_slow_link`, `upload_resume_resets_the_count` |
| `upload-resends-blind-after-500` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_500_reads_before_resending`, `upload_applied_504_is_adopted_by_reading` |
| `upload-refusal-ignores-newer-save` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_refusal_after_newer_save_sends_the_newer_save` |
| `upload-probe-ignores-tags` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_unverified_recovery_does_not_infer_success`, `upload_apply_with_a_candidate_acts_only_on_a_merge_both_give`, `upload_omitted_tags_copy_with_other_tags_is_not_ours` and 2 more |
| `upload-probe-trusts-any-copy` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_unverified_recovery_does_not_infer_success`, `upload_apply_with_a_candidate_acts_only_on_a_merge_both_give`, `upload_omitted_tags_copy_with_other_tags_is_not_ours` and 3 more |
| `upload-probe-never-lands` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_apply_keeps_an_omitted_tags_property_omitted`, `upload_apply_takes_the_head_as_base`, `upload_crash_that_loses_a_resend_keeps_a_peer_revert` and 6 more |
| `upload-probe-404-skips-confirm` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_moved_head_while_confirming_decides_without_reading_again`, `upload_probe_404_after_a_purge_is_not_a_merge` |
| `upload-confirm-ignores-revision` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_moved_head_while_confirming_decides_without_reading_again` |
| `upload-adopts-other-lifecycle` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_moved_head_is_handed_off_with_our_write_as_base`, `upload_trashed_head_is_handed_off_with_our_write_as_base` |
| `upload-lifecycle-ignores-parent` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_moved_head_is_handed_off_with_our_write_as_base` |
| `upload-budget-off-by-one` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_budget_stalls_a_slow_link`, `upload_resume_resets_the_count` |
| `upload-resume-keeps-count` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_401_keeps_the_attempt_and_reads_on_resume`, `upload_budget_stalls_a_slow_link`, `upload_crash_that_loses_a_resend_keeps_a_peer_revert` and 1 more |
| `upload-merge-keeps-local` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_peer_title_equal_to_a_lost_attempt_survives`, `upload_apply_keeps_an_omitted_tags_property_omitted`, `upload_apply_takes_the_head_as_base` and 10 more |
| `upload-reviews-any-remote-change` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_peer_title_equal_to_a_lost_attempt_survives`, `upload_apply_keeps_an_omitted_tags_property_omitted`, `upload_apply_takes_the_head_as_base` and 10 more |
| `raw-tags-compare-order` | `tag_model.py` | killed | check-tag-nodes.py: `create_reorder_during_flight_keeps_acknowledgment`, `create_reordered_tags_stay_clean_after_handoff`, `upload_reorder_during_flight_keeps_acknowledgment` and 1 more |
| `create-refuses-503` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `create-refuses-unknown-outcome` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `create-reviews-a-refusal` | `check-note-create.py` | killed | check-tag-nodes.py: `create_400_retires_request_and_sends_the_fix`, `create_413_is_refused`, `create_invalid_parent_is_refused_and_retried` and 3 more |
| `create-probe-ignores-tags` | `check-note-create.py` | killed | check-tag-nodes.py: `create_unknown_recovery_requires_review`, `create_unprovable_record_keeps_candidate_and_alternative` |
| `create-merges-on-the-head` | `check-note-create.py` | killed | check-tag-nodes.py: `create_apply_keeps_an_omitted_tags_property_omitted`, `create_lost_201_then_peer_edit_merges_on_revision_1`, `create_lost_201_then_peer_title_merges_cleanly` |
| `create-reviews-instead-of-probing` | `check-note-create.py` | killed | check-tag-nodes.py: `create_apply_keeps_an_omitted_tags_property_omitted`, `create_child_handoff_carries_its_parent`, `create_lost_201_then_peer_edit_merges_on_revision_1` and 2 more |
| `create-lifecycle-ignores-parent` | `check-note-create.py` | killed | check-tag-nodes.py: `create_revision_1_under_another_parent_is_not_ours` |
| `create-budget-off-by-one` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `create-ack-compares-order` | `check-note-create.py` | killed | check-tag-nodes.py: `create_reorder_during_flight_keeps_acknowledgment` |
| `create-server-forgets-prop-defaults` | `check-note-create.py` | killed | check-tag-nodes.py: `create_201_trusts_server_filled_props` |
| `create-preview-forgets-prop-defaults` | `check-note-create.py` | killed | check-tag-nodes.py: `create_recovery_applies_known_prop_defaults` |
| `create-reviews-a-dead-id` | `check-note-create.py` | killed | check-tag-nodes.py: `create_404_after_412_is_handed_off_for_rekeying` |
| `create-reviews-a-moved-node` | `check-note-create.py` | killed | check-tag-nodes.py: `create_child_handoff_carries_its_parent`, `create_lost_201_then_peer_trash_is_handed_off_with_revision_1` |
| `upload-records-the-wrong-refusal` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_409_is_refused`, `upload_413_retires_request_and_sends_the_fix`, `upload_kind_refusal_is_a_409` |
| `upload-error-outlives-the-next-freeze` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_413_retires_request_and_sends_the_fix`, `upload_retry_sends_a_new_request_from_the_latest_save` |
| `upload-kept-against-base-tags` | `check-note-upload.py` | killed | check-note-upload.py: `(assertion)` |
| `create-holds-compares-body-only` | `check-note-create.py` | killed | check-tag-nodes.py: `create_title_change_frees_a_refused_create` |
| `create-settle-skips-same-meta` | `check-note-create.py` | killed | check-tag-nodes.py: `create_head_with_another_content_type_reviews` |
| `upload-omitted-tags-agree-on-prose` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_omitted_tags_read_with_other_tags_is_not_ours` |
| `upload-omitted-copy-agrees-on-prose` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_omitted_tags_copy_with_other_tags_is_not_ours` |
| `upload-faulted-read-falls-through` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_faulted_read_is_read_again`, `upload_faulted_revision_read_reads_it_again` |
| `upload-reads-never-stall` | `check-note-upload.py` | killed | check-note-upload.py: `(assertion)` |
| `upload-401-refuses` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_401_keeps_the_attempt_and_reads_on_resume`, `upload_crash_that_loses_a_resend_keeps_a_peer_revert` |
| `upload-hands-off-before-probing` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_moved_head_is_handed_off_with_our_write_as_base`, `upload_trashed_head_is_handed_off_with_our_write_as_base` |
| `upload-merging-keeps-the-old-base` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_apply_keeps_an_omitted_tags_property_omitted`, `upload_apply_takes_the_head_as_base`, `upload_crash_that_loses_a_resend_keeps_a_peer_revert` and 4 more |
| `upload-apply-keeps-the-base` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_apply_keeps_an_omitted_tags_property_omitted`, `upload_apply_takes_the_head_as_base`, `upload_crash_that_loses_a_resend_keeps_a_peer_revert` and 8 more |
| `upload-apply-ignores-a-newer-save` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_save_during_merging_is_merged_again` |
| `upload-title-not-compared` | `check-note-upload.py` | killed | check-note-upload.py: `(assertion)` |
| `upload-title-conflict-keeps-local` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_title_conflict_reviews` |
| `upload-holds-ignores-title` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_peer_title_equal_to_a_lost_attempt_survives`, `upload_title_change_frees_a_refused_request` |
| `upload-retry-resends-the-refused-request` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_retry_sends_a_new_request_from_the_latest_save` |
| `create-401-refuses` | `check-note-create.py` | killed | check-tag-nodes.py: `create_401_keeps_the_create_frozen`, `create_resume_after_412_reads_the_node` |
| `create-adopts-past-revision-1` | `check-note-create.py` | killed | check-tag-nodes.py: `create_normalized_recovery_establishes`, `create_recovery_applies_known_prop_defaults` |
| `create-apply-keeps-the-base` | `check-note-create.py` | killed | check-tag-nodes.py: `create_apply_keeps_an_omitted_tags_property_omitted`, `create_lost_201_then_peer_edit_merges_on_revision_1`, `create_lost_201_then_peer_title_merges_cleanly` |
| `create-faulted-read-sends-the-create` | `check-note-create.py` | killed | check-tag-nodes.py: `create_faulted_read_is_read_again` |
| `create-title-not-compared` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `upload-base-is-the-bare-copy` | `check-note-upload.py` | killed | check-note-upload.py: `(assertion)` |
| `upload-apply-writes-omitted-tags` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_apply_keeps_an_omitted_tags_property_omitted` |
| `upload-holds-compares-prose-only` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_peer_title_equal_to_a_lost_attempt_survives` |
| `create-apply-writes-omitted-tags` | `check-note-create.py` | killed | check-tag-nodes.py: `create_apply_keeps_an_omitted_tags_property_omitted` |
| `upload-revision-reads-not-counted` | `check-note-upload.py` | killed | check-note-upload.py: `(assertion)` |
| `upload-412-leaves-it-unresolved` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_412_means_not_ours_so_the_save_survives`, `upload_metadata_revision_is_not_ours`, `upload_peer_title_merges_cleanly` and 3 more |
| `upload-restart-keeps-it-resolved` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_unverified_recovery_does_not_infer_success`, `upload_lost_reply_keeps_newer_clear_pending`, `upload_apply_keeps_an_omitted_tags_property_omitted` and 19 more |
| `upload-504-resolves-the-send` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_500_reads_before_resending`, `upload_applied_504_is_adopted_by_reading` |
| `upload-resolved-sends-still-probe` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_412_means_not_ours_so_the_save_survives`, `upload_metadata_revision_is_not_ours`, `upload_peer_title_merges_cleanly` and 3 more |
| `upload-new-freeze-keeps-unresolved` | `check-note-upload.py` | killed | check-note-upload.py: `(assertion)` |
| `upload-unprovable-record-forgets-the-base` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_unverified_recovery_does_not_infer_success`, `upload_apply_with_a_candidate_acts_only_on_a_merge_both_give`, `upload_unprovable_record_keeps_the_agreed_base` and 1 more |
| `upload-moved-head-probes-again` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_moved_head_while_confirming_decides_without_reading_again` |
| `create-412-leaves-it-unresolved` | `check-note-create.py` | killed | check-tag-nodes.py: `create_tag_only_collision_requires_review`, `create_404_after_412_is_handed_off_for_rekeying`, `create_first_412_means_not_ours` |
| `create-restart-keeps-it-resolved` | `check-note-create.py` | killed | check-tag-nodes.py: `create_apply_keeps_an_omitted_tags_property_omitted`, `create_child_handoff_carries_its_parent`, `create_faulted_read_is_read_again` and 7 more |
| `create-resume-sends-the-create-again` | `check-note-create.py` | killed | check-tag-nodes.py: `create_resume_after_412_reads_the_node` |
| `create-revision-1-head-ignores-parent` | `check-note-create.py` | killed | check-tag-nodes.py: `create_revision_1_under_another_parent_is_not_ours` |
| `create-resolved-still-reads` | `check-note-create.py` | killed | check-tag-nodes.py: `create_tag_only_collision_requires_review`, `create_first_412_means_not_ours` |
| `create-copy-keeps-the-parent` | `check-note-create.py` | killed | check-tag-nodes.py: `create_revision_copy_has_no_parent` |
| `upload-faulted-read-reads-the-head` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_faulted_revision_read_reads_it_again` |
| `create-resume-reads-when-unresolved` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `create-base-keeps-the-copy-parent` | `check-note-create.py` | killed | check-tag-nodes.py: `create_child_handoff_carries_its_parent` |
| `create-refusal-forgets-doubtful-creates` | `check-note-create.py` | killed | check-tag-nodes.py: `create_refused_child_saved_again_still_recognises_its_own_node`, `create_refused_child_still_recognises_its_own_node` |
| `create-new-freeze-forgets-doubtful-creates` | `check-note-create.py` | killed | check-tag-nodes.py: `create_refused_child_saved_again_still_recognises_its_own_node`, `create_refused_child_still_recognises_its_own_node` |
| `create-settle-reads-only-the-frozen-create` | `check-note-create.py` | killed | check-tag-nodes.py: `create_refused_child_saved_again_still_recognises_its_own_node` |
| `create-404-of-a-free-id-is-dead` | `check-note-create.py` | killed | check-tag-nodes.py: `create_404_for_an_id_never_in_use_sends_the_create` |
| `create-unprovable-review-records-a-base` | `check-note-create.py` | killed | check-tag-nodes.py: `create_unknown_recovery_requires_review`, `create_unprovable_record_keeps_candidate_and_alternative` |
| `upload-restart-marks-only-while-waiting` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_crash_that_loses_a_resend_keeps_a_peer_revert`, `upload_restart_marks_a_frozen_attempt_unresolved` |
| `upload-unprovable-acts-on-one-base` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_unverified_recovery_does_not_infer_success`, `upload_unprovable_record_keeps_the_agreed_base` |
| `upload-unprovable-base-is-the-copy` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_unverified_recovery_does_not_infer_success`, `upload_apply_with_a_candidate_acts_only_on_a_merge_both_give`, `upload_unprovable_record_keeps_the_agreed_base` and 1 more |
| `upload-apply-acts-on-one-base` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_apply_with_a_candidate_acts_only_on_a_merge_both_give` |
| `upload-dead-id-is-only-refused` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_dead_id_sends_nothing_whatever_is_saved`, `upload_probe_404_after_a_purge_is_not_a_merge`, `upload_404_on_replace_is_refused` |
| `create-resume-keeps-count` | `check-note-create.py` | killed | check-tag-nodes.py: `create_401_keeps_the_create_frozen`, `create_resume_after_412_reads_the_node` |
