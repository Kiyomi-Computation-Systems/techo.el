# Node tag mutation evidence

Mutants of [tag_model.py](tag_model.py) and the protocol models against the named
specifications in [check-tag-nodes.py](check-tag-nodes.py), then the four explorations. `check-incoming.py` and
`check-bootstrap.py` are historical models of a superseded design; their mutants
show those models are checked, not that the design is current.

266 mutants: 265 killed, 1 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `check-tag-nodes.py` 210 tests; `check-bootstrap.py` passes; `check-incoming.py` passes; `check-request-traces.py` passes; `check-note-create.py` passes; `check-note-upload.py` passes.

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
| `ignore-tags-in-clean` | `check-note-upload.py` | killed | check-tag-nodes.py: `create_handoff_keeps_later_tag_edit_pending`, `saving_new_raw_tags_retires_ack`, `upload_ack_keeps_newer_tag_edit_pending` and 10 more |
| `omission-clears-server-tags` | `tag_model.py` | killed | check-tag-nodes.py: `upload_freezes_omitted_field_presence`, `upload_omitted_tags_are_preserved`, `upload_apply_keeps_an_omitted_tags_property_omitted` |
| `create-stores-raw-tags` | `check-note-create.py` | killed | check-tag-nodes.py: `create_handoff_carries_normalization_ack`, `create_normalized_recovery_establishes`, `create_omitted_tags_default_empty` and 7 more |
| `preview-keeps-duplicates` | `tag_model.py` | killed | check-tag-nodes.py: `preview_compares_sets` |
| `preview-reverses-order` | `tag_model.py` | killed | check-tag-nodes.py: `preview_compares_sets`, `upload_reordered_tags_are_not_an_edit` |
| `preview-guesses-unknown-identity` | `tag_model.py` | killed | check-tag-nodes.py: `preview_is_unverified_wherever_the_unprovable_name_sits`, `preview_unknown_is_unverified`, `reconcile_unverified_tags_requires_review` and 1 more |
| `create-inherits-an-unrelated-tag` | `check-note-create.py` | killed | check-tag-nodes.py: `create_omitted_tags_default_empty` |
| `create-tag-save-is-lost` | `check-note-create.py` | killed | check-tag-nodes.py: `create_normalized_recovery_establishes`, `create_tag_save_updates_local_content`, `create_unknown_recovery_requires_review` and 4 more |
| `tag-save-retires-frozen-attempt` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_ack_keeps_newer_tag_edit_pending`, `upload_lost_reply_keeps_newer_clear_pending`, `upload_retry_freezes_tags_and_preview` and 3 more |
| `clean-invariant-not-just-prose` | `check-note-upload.py` | killed | check-tag-nodes.py: `create_handoff_keeps_later_tag_edit_pending`, `saving_new_raw_tags_retires_ack`, `upload_ack_keeps_newer_tag_edit_pending` and 10 more |
| `handoff-overwrites-local-tags` | `check-note-create.py` | killed | check-tag-nodes.py: `create_handoff_carries_normalization_ack`, `create_handoff_keeps_later_tag_edit_pending` |
| `handoff-loses-normalization-ack` | `check-note-create.py` | killed | check-tag-nodes.py: `create_handoff_carries_normalization_ack` |
| `upload-loses-frozen-preview` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_retry_freezes_tags_and_preview`, `old_server_head_equal_to_the_attempt_is_adopted` |
| `same-raw-save-loses-ack` | `check-note-upload.py` | killed | check-tag-nodes.py: `saving_same_raw_tags_preserves_ack` |
| `changed-raw-save-retains-ack` | `check-note-upload.py` | killed | check-tag-nodes.py: `saving_new_raw_tags_retires_ack` |
| `correspondence-matches-any-raw` | `tag_model.py` | killed | check-tag-nodes.py: `upload_old_correspondence_cannot_mask_new_tags` |
| `canonical-write-ignores-generation` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_requires_current_generation` |
| `canonical-write-ignores-raw` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_requires_unchanged_raw_tags` |
| `canonical-write-does-nothing` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_finishes_without_upload` |
| `empty-means-omitted` | `tag_model.py` | killed | check-tag-nodes.py: `upload_explicit_empty_clears_tags`, `upload_lost_reply_then_peer_restore_keeps_the_restored_tag` |
| `unknown-base-is-clean` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_unknown_base_is_not_clean` |
| `merge-resurrects-deletions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names`, `merge_membership_truth_table` and 5 more |
| `merge-drops-local-additions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_divergent_renames_keeps_both_names`, `merge_membership_truth_table` and 5 more |
| `merge-keeps-duplicate-additions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `merge_removes_from_both_sides_and_keeps_additions` and 14 more |
| `merge-refuses-fifty` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty` |
| `merge-allows-fifty-one` | `tag_model.py` | killed | check-tag-nodes.py: `merge_over_fifty_requires_review`, `reconcile_propagates_tag_cap_review` |
| `reconcile-drops-local-prose` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_local_prose_with_remote_rename`, `reconcile_omitted_property_keeps_remote_tags`, `old_server_412_with_every_send_answered_merges_on_e` and 3 more |
| `reconcile-drops-remote-prose` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_remote_prose_with_local_tags`, `reconcile_uses_acknowledged_raw_spelling`, `create_lost_201_then_peer_edit_merges_on_revision_1` and 7 more |
| `reconcile-refuses-agreed-prose` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_matching_prose_edits_agree`, `upload_412_while_a_peer_wrote_the_same_text_is_not_ours`, `upload_late_200_after_the_fallback_never_moves_the_base_back` and 2 more |
| `reconcile-overwrites-competing-prose` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_competing_prose_requires_review` |
| `reconcile-accepts-unproved-tags` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_unknown_base_requires_review`, `reconcile_unverified_tags_requires_review`, `reconcile_unverified_tags_requires_review_with_unchanged_remote_tags` |
| `reconcile-forgets-acknowledged-spelling` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_uses_acknowledged_raw_spelling`, `create_revision_1_recovery_keeps_the_tag_correspondence`, `upload_unprovable_tags_after_a_lost_reply_need_no_review` |
| `omitted-local-tags-mean-clear` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_omitted_property_keeps_remote_tags`, `upload_freezes_omitted_field_presence`, `upload_apply_keeps_an_omitted_tags_property_omitted` and 2 more |
| `reconcile-ignores-restored-tags` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_local_prose_with_remote_rename`, `reconcile_omitted_property_keeps_remote_tags`, `reconcile_remote_prose_with_local_tags` and 3 more |
| `reconcile-swallows-cap-review` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_propagates_tag_cap_review` |
| `merge-drops-remote-additions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names` and 8 more |
| `merge-drops-kept-tags` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `reconcile_omitted_property_keeps_remote_tags` and 11 more |
| `merge-ignores-local-removals` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `merge_removes_from_both_sides_and_keeps_additions` and 2 more |
| `merge-ignores-remote-removals` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `merge_removes_from_both_sides_and_keeps_additions` and 3 more |
| `merge-intersects-additions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names` and 10 more |
| `merge-shared-addition-cancels` | `tag_model.py` | killed | check-tag-nodes.py: `merge_membership_truth_table`, `merge_shared_addition_is_one_tag` |
| `merge-ignores-base` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `merge_removes_from_both_sides_and_keeps_additions` and 4 more |
| `merge-local-removal-as-addition` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names` and 6 more |
| `merge-remote-removal-as-addition` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names` and 9 more |
| `cap-on-input-union` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs` |
| `server-sorts-descending` | `tag_model.py` | killed | check-tag-nodes.py: `create_response_tags_are_sorted_and_distinct`, `create_reordered_tags_keep_the_acknowledgment`, `upload_reordered_tags_are_not_an_edit` |
| `unverified-passes-raw-when-remote-unchanged` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_unverified_tags_requires_review_with_unchanged_remote_tags` |
| `prose-review-loses-to-tag-review` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_competing_prose_requires_review` |
| `merge-flips-row-100-only` | `tag_model.py` | killed | check-tag-nodes.py: `merge_divergent_renames_keeps_both_names`, `merge_membership_truth_table` |
| `server-keeps-duplicates` | `tag_model.py` | killed | check-tag-nodes.py: `create_response_tags_are_sorted_and_distinct` |
| `server-insertion-order` | `tag_model.py` | killed | check-tag-nodes.py: `create_response_tags_are_sorted_and_distinct` |
| `preview-unverified-only-when-first` | `tag_model.py` | killed | check-tag-nodes.py: `preview_is_unverified_wherever_the_unprovable_name_sits` |
| `preview-unverified-only-after-first` | `tag_model.py` | killed | check-tag-nodes.py: `preview_is_unverified_wherever_the_unprovable_name_sits`, `preview_unknown_is_unverified`, `reconcile_unverified_tags_requires_review` and 1 more |
| `preview-none-as-empty` | `tag_model.py` | killed | check-tag-nodes.py: `preview_keeps_omitted_apart_from_empty` |
| `reconcile-merges-raw-local` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_uses_acknowledged_raw_spelling`, `create_revision_1_recovery_keeps_the_tag_correspondence`, `upload_four_ids_merge_the_first_edit_once` and 1 more |
| `upload-refusal-ignores-newer-save` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_crash_rolls_back_what_the_client_was_shown`, `upload_refusal_after_newer_save_sends_the_newer_save` |
| `upload-adopts-other-lifecycle` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovered_request_is_the_one_that_landed`, `upload_moved_head_is_handed_off_with_our_write_as_base`, `upload_trashed_head_is_handed_off_with_our_write_as_base` |
| `upload-lifecycle-ignores-parent` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_moved_head_is_not_adopted`, `upload_a_recovered_request_is_the_one_that_landed`, `upload_moved_head_is_handed_off_with_our_write_as_base` |
| `upload-budget-off-by-one` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_budget_stalls_and_resume_resets_the_count`, `upload_given_up_copy_gives_a_base_never_an_acknowledgment`, `upload_late_200_after_the_fallback_never_moves_the_base_back` and 5 more |
| `upload-merge-keeps-local` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_412_with_every_send_answered_merges_on_e`, `upload_apply_keeps_an_omitted_tags_property_omitted`, `upload_final_412_merges_a_peer_title_on_e` and 9 more |
| `raw-tags-compare-order` | `tag_model.py` | killed | check-tag-nodes.py: `create_reordered_tags_keep_the_acknowledgment`, `upload_reordered_tags_are_not_an_edit` |
| `create-refuses-503` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `create-budget-off-by-one` | `check-note-create.py` | killed | check-tag-nodes.py: `create_second_given_up_id_is_found_after_the_first_is_unknown` |
| `create-server-forgets-prop-defaults` | `check-note-create.py` | killed | check-tag-nodes.py: `create_201_trusts_server_filled_props` |
| `create-preview-forgets-prop-defaults` | `check-note-create.py` | killed | check-tag-nodes.py: `old_server_adopts_only_revision_1_exactly_as_the_create_stores` |
| `upload-kept-against-base-tags` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_omitted_tags_keep_a_peer_tag_change` |
| `create-holds-compares-body-only` | `check-note-create.py` | killed | check-tag-nodes.py: `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_late_201_and_late_replay_end_the_same`, `create_title_change_frees_a_refused_create` |
| `upload-reads-never-stall` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_given_up_copy_gives_a_base_never_an_acknowledgment`, `upload_late_200_after_the_fallback_never_moves_the_base_back`, `upload_late_200_for_the_id_being_asked_is_the_lookups_found` and 4 more |
| `upload-apply-keeps-the-base` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_412_with_every_send_answered_merges_on_e`, `upload_apply_keeps_an_omitted_tags_property_omitted`, `upload_final_412_merges_a_peer_title_on_e` and 10 more |
| `upload-apply-ignores-a-newer-save` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_merging_and_handoff_learn_their_own_late_answers`, `upload_save_during_merging_is_merged_again_on_apply` |
| `upload-title-conflict-keeps-local` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_title_conflict_reviews` |
| `upload-holds-ignores-title` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_rule_9_on_an_uncovered_successor_with_every_send_answered`, `upload_title_change_frees_a_refused_request` |
| `upload-retry-resends-the-refused-request` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_retry_sends_a_new_request_with_a_new_id` |
| `create-apply-keeps-the-base` | `check-note-create.py` | killed | check-tag-nodes.py: `create_apply_keeps_an_omitted_tags_property_omitted`, `create_lost_201_then_peer_edit_merges_on_revision_1`, `create_lost_201_then_peer_title_merges_cleanly` and 1 more |
| `upload-apply-writes-omitted-tags` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_apply_keeps_an_omitted_tags_property_omitted` |
| `create-apply-writes-omitted-tags` | `check-note-create.py` | killed | check-tag-nodes.py: `create_apply_keeps_an_omitted_tags_property_omitted` |
| `upload-revision-reads-not-counted` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_given_up_copy_gives_a_base_never_an_acknowledgment`, `upload_late_200_after_the_fallback_never_moves_the_base_back`, `upload_late_200_for_the_id_being_asked_is_the_lookups_found` and 4 more |
| `upload-restart-keeps-it-resolved` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lost_reply_keeps_newer_clear_pending`, `upload_unverified_recovery_does_not_infer_success`, `old_server_412_after_a_lost_reply_is_not_final` and 44 more |
| `upload-504-resolves-the-send` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_500_resends_the_same_request_and_id`, `upload_late_200_after_the_fallback_never_moves_the_base_back`, `upload_late_200_while_a_request_is_out_settles_by_rule_9` and 1 more |
| `upload-faulted-read-reads-the-head` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_faulted_revision_read_reads_it_again` |
| `create-refusal-forgets-given-up` | `check-note-create.py` | killed | check-tag-nodes.py: `create_400_retires_request_and_sends_the_fix`, `create_answers_read_out_as_the_wire_carries_them`, `create_crash_that_loses_a_refusal_sends_the_same_create_again` and 22 more |
| `upload-restart-marks-only-while-waiting` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_recover_and_resume_in_looking_never_raise` |
| `recover-by-prose-only` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_recovery_checks_tags`, `upload_unverified_recovery_does_not_infer_success`, `old_server_omitted_tags_and_a_peer_tag_change_review` and 1 more |
| `upload-title-not-compared` | `check-note-upload.py` | killed | check-note-upload.py: `(assertion)` |
| `upload-omitted-tags-agree-on-prose` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_omitted_tags_and_a_peer_tag_change_review` |
| `upload-retains-redundant-correspondence` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_canonical_tags_need_no_correspondence` |
| `ack-retains-superseded-correspondence` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_ack_keeps_newer_tag_edit_pending` |
| `ack-not-durable` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_finishes_without_upload`, `saving_same_raw_tags_preserves_ack`, `upload_restart_retains_normalization_ack` and 2 more |
| `ack-overwrites-newer-tags` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_ack_keeps_newer_tag_edit_pending`, `upload_lost_reply_keeps_newer_clear_pending` |
| `upload-distrusts-own-success` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_finishes_without_upload`, `saving_new_raw_tags_retires_ack`, `saving_same_raw_tags_preserves_ack` and 29 more |
| `freeze-omission-as-empty` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_freezes_omitted_field_presence`, `upload_apply_keeps_an_omitted_tags_property_omitted` |
| `upload-rebuilds-frozen-attempt` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_adopts_only_while_the_latest_save_is_the_attempt`, `upload_resend_after_an_upgrade_is_uncovered_so_its_412_is_not_final` |
| `upload-refuses-503` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_503_resends_the_same_request_and_id`, `upload_budget_stalls_and_resume_resets_the_count`, `upload_crash_after_a_resend_went_out_keeps_a_peer_revert` and 6 more |
| `upload-reads-after-500` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_500_resends_the_same_request_and_id`, `upload_503_resends_the_same_request_and_id`, `upload_applied_504_is_replayed` and 1 more |
| `upload-resume-keeps-count` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_401_stalls_and_resume_resends_the_same_request`, `upload_budget_stalls_and_resume_resets_the_count`, `upload_given_up_copy_gives_a_base_never_an_acknowledgment` and 6 more |
| `upload-reviews-any-remote-change` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_412_with_every_send_answered_merges_on_e`, `upload_apply_keeps_an_omitted_tags_property_omitted`, `upload_final_412_merges_a_peer_title_on_e` and 9 more |
| `upload-fetch-keeps-e-as-base` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovered_request_is_the_one_that_landed`, `upload_apply_keeps_an_omitted_tags_property_omitted`, `upload_four_ids_merge_the_first_edit_once` and 15 more |
| `upload-base-is-the-bare-copy` | `check-note-upload.py` | killed | check-note-upload.py: `(assertion)` |
| `upload-records-the-wrong-refusal` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_413_retires_request_and_sends_the_fix`, `upload_a_recovered_request_is_the_one_that_landed`, `upload_crash_rolls_back_what_the_client_was_shown` and 21 more |
| `upload-error-outlives-the-next-freeze` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_413_retires_request_and_sends_the_fix` |
| `upload-new-freeze-keeps-unresolved` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_four_ids_merge_the_first_edit_once`, `upload_given_up_copy_gives_a_base_never_an_acknowledgment`, `upload_late_200_for_the_id_being_asked_is_the_lookups_found` and 6 more |
| `upload-401-refuses` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_401_stalls_and_resume_resends_the_same_request` |
| `upload-412-leaves-it-unresolved` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_412_with_every_send_answered_merges_on_e`, `upload_412_while_a_peer_wrote_the_same_text_is_not_ours`, `upload_faulted_head_read_reads_it_again` and 13 more |
| `upload-resolved-sends-still-review` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_412_with_every_send_answered_merges_on_e` |
| `upload-fallback-adopts-under-a-newer-save` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_adopts_only_while_the_latest_save_is_the_attempt`, `upload_resend_after_an_upgrade_is_uncovered_so_its_412_is_not_final`, `upload_unresolved_review_learning_its_base_is_rejudged` |
| `upload-fallback-adopts-other-lifecycle` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_moved_head_is_not_adopted` |
| `upload-dead-id-is-only-refused` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_unechoed_404_says_nothing_of_our_write`, `upload_dead_id_sends_nothing_whatever_is_saved`, `upload_purge_before_the_write_kills_the_id` |
| `create-recovers-by-prose-only` | `check-note-create.py` | killed | check-tag-nodes.py: `create_unknown_recovery_requires_review`, `old_server_adopts_only_revision_1_exactly_as_the_create_stores` |
| `create-compares-raw-tags` | `check-note-create.py` | killed | check-tag-nodes.py: `old_server_adopts_only_revision_1_exactly_as_the_create_stores` |
| `create-adopts-past-revision-1` | `check-note-create.py` | killed | check-tag-nodes.py: `old_server_adopts_only_revision_1_exactly_as_the_create_stores` |
| `create-title-not-compared` | `check-note-create.py` | killed | check-tag-nodes.py: `old_server_adopts_only_revision_1_exactly_as_the_create_stores` |
| `create-revision-1-head-ignores-parent` | `check-note-create.py` | killed | check-tag-nodes.py: `old_server_adopts_only_revision_1_exactly_as_the_create_stores` |
| `create-distrusts-own-success` | `check-note-create.py` | killed | check-tag-nodes.py: `create_handoff_carries_normalization_ack`, `create_handoff_keeps_later_tag_edit_pending`, `create_201_trusts_server_filled_props` and 7 more |
| `create-rebuilds-frozen-request` | `check-note-create.py` | killed | check-tag-nodes.py: `create_retry_freezes_original_tags`, `create_401_keeps_the_create_frozen_and_resume_resends` |
| `create-retains-redundant-correspondence` | `check-note-create.py` | killed | check-tag-nodes.py: `create_canonical_tags_need_no_correspondence` |
| `create-ack-compares-order` | `check-note-create.py` | killed | check-tag-nodes.py: `create_reordered_tags_keep_the_acknowledgment` |
| `create-reviews-instead-of-fetching` | `check-note-create.py` | killed | check-tag-nodes.py: `create_apply_keeps_an_omitted_tags_property_omitted`, `create_child_handoff_carries_its_parent`, `create_faulted_read_is_read_again` and 5 more |
| `create-refuses-unknown-outcome` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `create-reviews-a-refusal` | `check-note-create.py` | killed | check-tag-nodes.py: `create_400_retires_request_and_sends_the_fix`, `create_answers_read_out_as_the_wire_carries_them`, `create_crash_that_loses_a_refusal_sends_the_same_create_again` and 22 more |
| `create-merges-on-the-head` | `check-note-create.py` | killed | check-tag-nodes.py: `create_apply_keeps_an_omitted_tags_property_omitted`, `create_lost_201_then_peer_edit_merges_on_revision_1`, `create_lost_201_then_peer_title_merges_cleanly` and 1 more |
| `create-lifecycle-ignores-parent` | `check-note-create.py` | killed | check-tag-nodes.py: `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_late_201_and_late_replay_end_the_same` |
| `create-reviews-a-moved-node` | `check-note-create.py` | killed | check-tag-nodes.py: `create_child_handoff_carries_its_parent`, `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_late_201_and_late_replay_end_the_same` and 1 more |
| `create-reviews-a-dead-id` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `create-settle-skips-same-meta` | `check-note-create.py` | killed | check-tag-nodes.py: `create_peer_props_change_reviews_fields` |
| `create-401-refuses` | `check-note-create.py` | killed | check-tag-nodes.py: `create_401_keeps_the_create_frozen_and_resume_resends` |
| `create-faulted-read-sends-the-create` | `check-note-create.py` | killed | check-tag-nodes.py: `create_faulted_lookup_is_asked_again`, `create_faulted_read_is_read_again` |
| `create-412-leaves-it-unresolved` | `check-note-create.py` | killed | check-tag-nodes.py: `create_faulted_lookup_is_asked_again`, `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_given_up_id_is_asked_never_sent_again` and 9 more |
| `create-restart-keeps-it-resolved` | `check-note-create.py` | killed | check-tag-nodes.py: `create_normalized_recovery_establishes`, `create_unknown_recovery_requires_review`, `create_answers_read_out_as_the_wire_carries_them` and 37 more |
| `create-resume-sends-the-create-again` | `check-note-create.py` | killed | check-tag-nodes.py: `create_second_given_up_id_is_found_after_the_first_is_unknown` |
| `create-resume-keeps-count` | `check-note-create.py` | killed | check-tag-nodes.py: `create_401_keeps_the_create_frozen_and_resume_resends`, `create_second_given_up_id_is_found_after_the_first_is_unknown` |
| `create-base-keeps-the-copy-parent` | `check-note-create.py` | killed | check-tag-nodes.py: `create_child_handoff_carries_its_parent`, `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_given_up_id_is_asked_never_sent_again` and 10 more |
| `create-new-freeze-keeps-unresolved` | `check-note-create.py` | killed | check-tag-nodes.py: `create_faulted_lookup_is_asked_again`, `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_given_up_id_is_asked_never_sent_again` and 10 more |
| `v1-upload-lookup-after-the-precondition` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lost_reply_keeps_newer_clear_pending`, `upload_answers_read_out_as_the_wire_carries_them`, `upload_applied_504_is_replayed` and 16 more |
| `v1-create-lookup-after-the-precondition` | `check-note-create.py` | killed | check-tag-nodes.py: `create_normalized_recovery_establishes`, `create_apply_keeps_an_omitted_tags_property_omitted`, `create_child_handoff_carries_its_parent` and 21 more |
| `v2-upload-trusts-a-412-without-the-echo` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_unverified_recovery_does_not_infer_success`, `old_server_412_after_a_lost_reply_is_not_final`, `old_server_412_with_every_send_answered_merges_on_e` and 13 more |
| `v2-create-trusts-a-412-without-the-echo` | `check-note-create.py` | killed | check-tag-nodes.py: `create_unknown_recovery_requires_review`, `create_fallback_adopt_drops_the_given_up_ids`, `create_identity_review_learning_ours_is_rejudged` and 5 more |
| `v3-upload-412-without-the-echo` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_four_ids_merge_the_first_edit_once`, `upload_resend_after_an_upgrade_is_uncovered_so_its_412_is_not_final` |
| `v3-create-412-without-the-echo` | `check-note-create.py` | killed | check-tag-nodes.py: `create_tag_only_collision_requires_review`, `create_answers_read_out_as_the_wire_carries_them`, `create_faulted_lookup_is_asked_again` and 12 more |
| `v4-create-a-refusal-remembered` | `check-note-create.py` | killed | check-tag-nodes.py: `create_answers_read_out_as_the_wire_carries_them`, `create_applied_answer_then_a_refusal_of_another_copy`, `create_applied_then_refusal_keeps_the_node` and 20 more |
| `v5-create-sends-a-given-up-id-again` | `check-note-create.py` | killed | check-tag-nodes.py: `create_faulted_lookup_is_asked_again`, `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_given_up_id_is_asked_never_sent_again` and 8 more |
| `v6-upload-id-kept-on-no-change` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lost_reply_keeps_newer_clear_pending`, `upload_answers_read_out_as_the_wire_carries_them`, `upload_applied_504_is_replayed` and 21 more |
| `v6-upload-id-kept-on-the-wrong-change` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lost_reply_keeps_newer_clear_pending`, `upload_400_retires_request_and_sends_the_fix`, `upload_413_retires_request_and_sends_the_fix` and 41 more |
| `v6-create-id-kept-on-no-change` | `check-note-create.py` | killed | check-tag-nodes.py: `create_normalized_recovery_establishes`, `create_apply_keeps_an_omitted_tags_property_omitted`, `create_child_handoff_carries_its_parent` and 20 more |
| `upload-expects-the-next-revision` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_finishes_without_upload`, `saving_new_raw_tags_retires_ack`, `saving_same_raw_tags_preserves_ack` and 80 more |
| `upload-replay-later-adopts-the-head` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_replay_at_rest_recovers_that_write`, `upload_apply_keeps_an_omitted_tags_property_omitted`, `upload_faulted_revision_read_reads_it_again` and 9 more |
| `upload-replay-null-is-refused` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_null_replay_is_a_dead_id`, `upload_replay_with_node_null_kills_the_id` |
| `upload-final-412-reviews` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_200_for_the_id_being_asked_is_the_lookups_found`, `upload_recover_and_resume_in_looking_never_raise`, `upload_unresolved_review_learning_its_base_is_rejudged` and 18 more |
| `upload-fallback-merges-on-e` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_unverified_recovery_does_not_infer_success`, `old_server_412_after_a_lost_reply_is_not_final`, `old_server_adopts_only_while_the_latest_save_is_the_attempt` and 6 more |
| `upload-new-freeze-reuses-the-id` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lost_reply_keeps_newer_clear_pending`, `old_server_412_with_every_send_answered_merges_on_e`, `upload_400_retires_request_and_sends_the_fix` and 22 more |
| `upload-replay-belief-names-e` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_apply_keeps_an_omitted_tags_property_omitted`, `upload_faulted_revision_read_reads_it_again`, `upload_late_replay_at_rest_recovers_that_write` and 9 more |
| `create-final-412-skips-the-given-up` | `check-note-create.py` | killed | check-tag-nodes.py: `create_faulted_lookup_is_asked_again`, `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_given_up_id_is_asked_never_sent_again` and 9 more |
| `create-412-merges-without-the-lookups` | `check-note-create.py` | killed | check-tag-nodes.py: `create_given_up_id_is_asked_never_sent_again`, `create_n1_asks_no_lookup_before_the_412_and_finds_its_create_after`, `create_refused_child_landed_before_the_upgrade_reviews_unresolved` and 8 more |
| `n1-create-earlier-unknown-request-judged-with-a-later-412` | `check-note-create.py` | killed | check-tag-nodes.py: `create_late_201_and_late_replay_end_the_same`, `create_fallback_adopt_drops_the_given_up_ids`, `create_faulted_lookup_is_asked_again` and 14 more |
| `upload-answer-hides-the-replay` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_answers_read_out_as_the_wire_carries_them` |
| `create-answer-hides-the-echo` | `check-note-create.py` | killed | check-tag-nodes.py: `create_answers_read_out_as_the_wire_carries_them` |
| `upload-reused-is-only-refused` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_request_id_reused_stops_the_node` |
| `upload-purges-an-active-node` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_unechoed_404_says_nothing_of_our_write`, `upload_dead_id_sends_nothing_whatever_is_saved`, `upload_late_null_replay_is_a_dead_id` and 4 more |
| `create-purges-an-active-node` | `check-note-create.py` | killed | check-tag-nodes.py: `create_replay_with_node_null_is_a_dead_id` |
| `upload-purge-takes-no-revision` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_unechoed_404_says_nothing_of_our_write`, `upload_dead_id_sends_nothing_whatever_is_saved`, `upload_late_null_replay_is_a_dead_id` and 4 more |
| `upload-lookup-forgets-the-change` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_given_up_copy_gives_a_base_never_an_acknowledgment`, `upload_late_200_after_the_fallback_never_moves_the_base_back`, `upload_lookup_of_a_purged_node_shows_no_node` and 3 more |
| `upload-server-answers-kind-fixed-for-a-trashed-node` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_server_answers_wrong_state_before_kind_fixed` |
| `upload-unechoed-404-is-never` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_unechoed_404_says_nothing_of_our_write` |
| `create-replay-later-adopts-without-reading` | `check-note-create.py` | killed | check-tag-nodes.py: `create_apply_keeps_an_omitted_tags_property_omitted`, `create_child_handoff_carries_its_parent`, `create_faulted_read_is_read_again` and 5 more |
| `create-lookup-unknown-ends-the-search` | `check-note-create.py` | killed | check-tag-nodes.py: `create_second_given_up_id_is_found_after_the_first_is_unknown` |
| `create-lookup-found-is-not-ours` | `check-note-create.py` | killed | check-tag-nodes.py: `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_given_up_id_is_asked_never_sent_again`, `create_n1_asks_no_lookup_before_the_412_and_finds_its_create_after` and 4 more |
| `create-refusal-gives-up-nothing` | `check-note-create.py` | killed | check-tag-nodes.py: `create_400_retires_request_and_sends_the_fix`, `create_answers_read_out_as_the_wire_carries_them`, `create_crash_that_loses_a_refusal_sends_the_same_create_again` and 22 more |
| `create-new-freeze-reuses-the-id` | `check-note-create.py` | killed | check-tag-nodes.py: `create_400_retires_request_and_sends_the_fix`, `create_answers_read_out_as_the_wire_carries_them`, `create_fallback_adopt_drops_the_given_up_ids` and 17 more |
| `create-fallback-adopts-under-a-newer-save` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `create-fallback-adopts-when-resolved` | `check-note-create.py` | killed | check-tag-nodes.py: `old_server_first_412_reads_the_node_and_reviews`, `old_server_refused_child_that_lands_later_reviews_identity` |
| `create-lookup-asks-the-current-id` | `check-note-create.py` | killed | check-tag-nodes.py: `create_faulted_lookup_is_asked_again`, `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_given_up_id_is_asked_never_sent_again` and 8 more |
| `u2-upload-replays-an-id-reused-with-another-if-match` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_server_refuses_an_id_reused_with_another_if_match` |
| `u3-upload-lookup-shows-a-purged-node` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lookup_of_a_purged_node_shows_no_node` |
| `c1-create-acknowledges-another-ids-tags` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `c3-create-replay-shows-a-purged-node` | `check-note-create.py` | killed | check-tag-nodes.py: `create_replay_of_a_purged_node_shows_no_node` |
| `c5-create-base-takes-the-current-parent` | `check-note-create.py` | killed | check-tag-nodes.py: `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_late_201_and_late_replay_end_the_same` |
| `u4b-upload-fallback-adopts-a-moved-head` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_moved_head_is_not_adopted` |
| `upload-uncovered-echoed-412-taken-as-final` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_200_after_the_fallback_never_moves_the_base_back`, `upload_late_200_while_a_request_is_out_settles_by_rule_9`, `upload_lost_200_of_a_given_up_id_is_settled_before_the_fallback` and 3 more |
| `create-uncovered-echoed-412-taken-as-final` | `check-note-create.py` | killed | check-tag-nodes.py: `create_resend_after_an_upgrade_adopts_our_own_node` |
| `upload-covered-ignores-the-flag` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_412_after_a_lost_reply_is_not_final`, `old_server_412_with_every_send_answered_merges_on_e`, `old_server_adopts_only_while_the_latest_save_is_the_attempt` and 29 more |
| `create-covered-ignores-the-flag` | `check-note-create.py` | killed | check-tag-nodes.py: `create_unknown_recovery_requires_review`, `create_fallback_adopt_drops_the_given_up_ids`, `create_faulted_probe_is_asked_again` and 9 more |
| `upload-probe-404-sets-the-flag` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lookup_answered_404_keeps_the_id_to_ask`, `upload_probe_answered_404_sends_the_write_uncovered` |
| `create-lookup-404-keeps-the-flag` | `check-note-create.py` | killed | check-tag-nodes.py: `create_lookup_answered_404_is_an_older_server` |
| `upload-writes-without-a-probe` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_probe_answered_404_sends_the_write_uncovered`, `upload_faulted_probe_is_asked_again`, `upload_fresh_client_probes_before_its_first_write` |
| `upload-probes-on-every-clear-flag` | `check-note-upload.py` | killed | check-tag-nodes.py: `old_server_412_after_a_lost_reply_is_not_final`, `old_server_412_with_every_send_answered_merges_on_e`, `old_server_adopts_only_while_the_latest_save_is_the_attempt` and 27 more |
| `create-probes-on-every-clear-flag` | `check-note-create.py` | killed | check-tag-nodes.py: `create_unknown_recovery_requires_review`, `create_fallback_adopt_drops_the_given_up_ids`, `create_identity_review_learning_ours_is_rejudged` and 8 more |
| `upload-send-leaves-the-flag-fresh` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_fresh_client_probes_before_its_first_write`, `upload_probe_answered_404_sends_the_write_uncovered` |
| `create-send-leaves-the-flag-fresh` | `check-note-create.py` | killed | check-tag-nodes.py: `create_fresh_client_probes_once` |
| `upload-faulted-probe-sends-the-write` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_faulted_probe_is_asked_again` |
| `upload-unanswered-probe-stalls` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_probe_unanswered_within_the_budget_sends_the_write_uncovered` |
| `create-faulted-probe-sends-the-create` | `check-note-create.py` | killed | check-tag-nodes.py: `create_faulted_probe_is_asked_again` |
| `create-unanswered-probe-stalls` | `check-note-create.py` | killed | check-tag-nodes.py: `create_faulted_probe_is_asked_again` |
| `upload-refused-replace-gives-up-nothing` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_400_retires_request_and_sends_the_fix`, `upload_413_retires_request_and_sends_the_fix`, `upload_a_recovered_request_is_the_one_that_landed` and 22 more |
| `upload-gives-up-only-a-covered-replace` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovered_request_is_the_one_that_landed`, `upload_crash_rolls_back_what_the_client_was_shown`, `upload_given_up_copy_gives_a_base_never_an_acknowledgment` and 13 more |
| `create-gives-up-only-a-covered-create` | `check-note-create.py` | killed | check-tag-nodes.py: `create_fallback_adopt_drops_the_given_up_ids`, `create_late_replay_with_an_uncovered_successor_is_ours`, `create_refused_child_landed_before_the_upgrade_reviews_unresolved` and 2 more |
| `upload-rule-9-skips-the-lookup` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_covered_id_not_found_leaves_the_others_to_ask`, `upload_given_up_copy_gives_a_base_never_an_acknowledgment`, `upload_late_200_after_the_fallback_never_moves_the_base_back` and 6 more |
| `upload-unknown-drops-an-uncovered-id` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_two_uncovered_ids_are_asked_in_turn`, `upload_uncovered_id_not_found_is_kept_unknown` |
| `create-unknown-drops-an-uncovered-id` | `check-note-create.py` | killed | check-tag-nodes.py: `create_refused_child_landed_before_the_upgrade_reviews_unresolved` |
| `upload-late-answer-ignored` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovered_request_is_the_one_that_landed`, `canonical_write_finishes_without_upload`, `saving_new_raw_tags_retires_ack` and 56 more |
| `create-late-answer-ignored` | `check-note-create.py` | killed | check-tag-nodes.py: `create_late_201_and_late_replay_end_the_same`, `create_applied_answer_then_a_refusal_of_another_copy`, `create_identity_review_learning_ours_is_rejudged` and 8 more |
| `create-late-replay-at-rest-waits` | `check-note-create.py` | killed | check-tag-nodes.py: `create_late_replay_at_rest_never_sends_a_create_again`, `create_late_replay_at_rest_reads_revision_1` |
| `upload-lookup-404-is-not-so-far` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lookup_answered_404_keeps_the_id_to_ask` |
| `upload-late-replay-at-rest-only-marks` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_replay_at_rest_recovers_that_write`, `upload_late_replay_while_unsettled_recovers_and_sends_the_revert`, `upload_replay_recovery_from_refused_ends_refused` |
| `u-late-200-adopts-while-a-request-is-out` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovered_request_is_the_one_that_landed`, `upload_four_ids_merge_the_first_edit_once`, `upload_late_200_for_the_id_being_asked_is_the_lookups_found` and 1 more |
| `u-unknown-drops-every-given-up-id` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_covered_id_not_found_leaves_the_others_to_ask` |
| `u-rule-9-only-after-an-echoed-412` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_200_after_the_fallback_never_moves_the_base_back`, `upload_late_200_while_a_request_is_out_settles_by_rule_9`, `upload_lost_200_of_a_given_up_id_is_settled_before_the_fallback` and 2 more |
| `u-lookup-found-purged-reviews` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lookup_found_purged_is_dead` |
| `u-found-keeps-the-given-up` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_given_up_copy_gives_a_base_never_an_acknowledgment`, `upload_late_200_after_the_fallback_never_moves_the_base_back`, `upload_lost_200_of_a_given_up_id_is_settled_before_the_fallback` and 2 more |
| `u-unechoed-write-keeps-the-flag` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_live_answers_judge_the_flag_first`, `upload_unechoed_write_answer_clears_the_flag` |
| `u-late-replay-marks-the-head-revision` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_replay_marks_the_revision_it_names` |
| `upload-refusal-drops-an-answered-id` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_400_retires_request_and_sends_the_fix`, `upload_413_retires_request_and_sends_the_fix`, `upload_kind_refusal_is_a_409` and 6 more |
| `create-refusal-drops-an-answered-id` | `check-note-create.py` | killed | check-tag-nodes.py: `create_400_retires_request_and_sends_the_fix`, `create_invalid_parent_is_refused_and_retried_with_a_new_id`, `create_refusal_with_every_send_answered_is_still_given_up` and 1 more |
| `upload-200-keeps-the-given-up` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_400_retires_request_and_sends_the_fix`, `upload_413_retires_request_and_sends_the_fix`, `upload_refusal_after_newer_save_sends_the_newer_save` and 2 more |
| `upload-landed-keeps-the-given-up` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_four_ids_merge_the_first_edit_once`, `upload_late_200_for_the_id_being_asked_is_the_lookups_found`, `upload_late_200_while_a_request_is_out_settles_by_rule_9` and 1 more |
| `upload-late-200-moves-the-base-back` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_200_at_or_below_the_base_changes_nothing` |
| `upload-late-answer-in-looking-waits` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_200_for_the_id_being_asked_is_the_lookups_found` |
| `upload-copy-of-a-given-up-acknowledges` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_given_up_copy_gives_a_base_never_an_acknowledgment` |
| `upload-unsettled-is-clean` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_crash_rolls_back_what_the_client_was_shown`, `upload_given_up_copy_on_an_unsettled_node_is_ours`, `upload_late_replay_while_unsettled_recovers_and_sends_the_revert` |
| `upload-found-merges-on-e` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_given_up_copy_gives_a_base_never_an_acknowledgment`, `upload_late_200_after_the_fallback_never_moves_the_base_back`, `upload_lost_200_of_a_given_up_id_is_settled_before_the_fallback` and 2 more |
| `upload-lands-forgets-the-upgrade` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_given_up_copy_on_an_unsettled_node_is_ours` |
| `create-establish-keeps-the-given-up` | `check-note-create.py` | killed | check-tag-nodes.py: `create_fallback_adopt_drops_the_given_up_ids` |
| `u-late-200-in-idle-only-marks` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_given_up_copy_on_an_unsettled_node_is_ours`, `upload_late_replay_while_unsettled_recovers_and_sends_the_revert` |
| `u-looked-attributes-to-first` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_two_uncovered_ids_are_asked_in_turn` |
| `u-settle-reviews-before-landed` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_rule_9_reads_a_landed_id_before_asking_about_the_others` |
| `u-found-for-a-covered-id-reviews` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lookup_found_purged_is_dead` |
| `c-late-201-ignored-in-review` | `check-note-create.py` | killed | check-tag-nodes.py: `create_identity_review_learning_ours_is_rejudged`, `create_late_201_in_a_review_teaches_the_record` |
| `c-late-201-keeps-live` | `check-note-create.py` | killed | check-tag-nodes.py: `create_late_201_and_late_replay_end_the_same`, `create_late_replay_in_looking_is_the_lookups_found`, `create_late_replay_retires_a_successor_in_flight` and 1 more |
| `upload-older-copy-ignored` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_applied_answer_then_a_refusal_of_another_copy`, `upload_crash_after_a_resend_went_out_keeps_a_peer_revert`, `upload_merging_and_handoff_learn_their_own_late_answers` and 2 more |
| `create-older-copy-ignored` | `check-note-create.py` | killed | check-tag-nodes.py: `create_applied_answer_then_a_refusal_of_another_copy`, `create_identity_review_learning_ours_is_rejudged` |
| `upload-null-replay-marks` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_null_replay_is_a_dead_id`, `upload_replay_with_node_null_kills_the_id` |
| `upload-learn-leaves-the-review` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_200_in_a_review_teaches_the_record`, `upload_review_learns_a_given_up_200`, `upload_unresolved_review_learning_its_base_is_rejudged` |
| `upload-dead-takes-a-late-200` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_200_in_a_review_teaches_the_record` |
| `upload-rest-keeps-the-mark` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovered_request_is_the_one_that_landed` |
| `create-null-replay-only-for-recorded-ids` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `create-at-rest-replay-sends-a-create` | `check-note-create.py` | killed | check-tag-nodes.py: `create_late_replay_at_rest_never_sends_a_create_again`, `create_late_replay_at_rest_reads_revision_1` |
| `create-late-201-establishes-a-review` | `check-note-create.py` | killed | check-tag-nodes.py: `create_identity_review_learning_ours_is_rejudged`, `create_late_201_in_a_review_teaches_the_record` |
| `u7-rest-carries-the-refused-request` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovered_request_is_the_one_that_landed` |
| `u7-at-rest-replay-oldest-kept` | `check-note-upload.py` | killed | check-note-upload.py: `(assertion)` |
| `u7-learn-at-r-without-body` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_merging_and_handoff_learn_their_own_late_answers` |
| `u7-learn-replay-at-r-no-base` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_merging_and_handoff_learn_their_own_late_answers` |
| `u7-merging-not-a-record` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_merging_and_handoff_learn_their_own_late_answers` |
| `c7-own-late-in-review-ignored` | `check-note-create.py` | killed | check-tag-nodes.py: `create_identity_review_learning_ours_is_rejudged` |
| `c7-maker-known-not-checked` | `check-note-create.py` | killed | check-tag-nodes.py: `create_late_201_once_revision_1_is_known_is_no_news` |
| `c7-at-rest-record-parent-dropped` | `check-note-create.py` | killed | check-tag-nodes.py: `create_late_replay_at_rest_never_sends_a_create_again` |
| `upload-flag-after-applied` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_live_answers_judge_the_flag_first` |
| `upload-learn-keeps-unresolved` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_review_learns_a_given_up_200`, `upload_unresolved_review_learning_its_base_is_rejudged` |
| `upload-200-after-replay-no-news` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_what_a_record_learns_does_not_depend_on_order` |
| `upload-late-200-leaves-refused` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_200_while_refused_keeps_the_refusal` |
| `upload-recovery-forgets-the-refusal` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_replay_recovery_from_refused_ends_refused` |
| `create-late-201-establishes-a-parent-change` | `check-note-create.py` | killed | check-tag-nodes.py: `create_late_201_and_late_replay_end_the_same` |
| `create-rejudge-keeps-identity` | `check-note-create.py` | killed | check-tag-nodes.py: `create_identity_review_learning_ours_is_rejudged` |
| `create-rejudge-replay-keeps-identity` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
