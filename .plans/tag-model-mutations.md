# Node tag mutation evidence

Mutants of [tag_model.py](tag_model.py) and the protocol models against the named
specifications in [check-tag-nodes.py](check-tag-nodes.py), then the four explorations. `check-incoming.py` and
`check-bootstrap.py` are historical models of a superseded design; their mutants
show those models are checked, not that the design is current.

317 mutants: 316 killed, 1 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `check-tag-nodes.py` 274 tests; `check-bootstrap.py` passes; `check-incoming.py` passes; `check-request-traces.py` passes; `check-note-create.py` passes; `check-note-upload.py` passes.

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
| `ignore-tags-in-clean` | `check-note-upload.py` | killed | check-tag-nodes.py: `create_handoff_keeps_later_tag_edit_pending`, `saving_new_raw_tags_retires_ack`, `upload_ack_keeps_newer_tag_edit_pending` and 12 more |
| `omission-clears-server-tags` | `tag_model.py` | killed | check-tag-nodes.py: `upload_freezes_omitted_field_presence`, `upload_omitted_tags_are_preserved`, `upload_apply_keeps_an_omitted_tags_property_omitted` and 1 more |
| `create-stores-raw-tags` | `check-note-create.py` | killed | check-tag-nodes.py: `create_handoff_carries_normalization_ack`, `create_normalized_recovery_establishes`, `create_omitted_tags_default_empty` and 13 more |
| `preview-keeps-duplicates` | `tag_model.py` | killed | check-tag-nodes.py: `preview_compares_sets` |
| `preview-reverses-order` | `tag_model.py` | killed | check-tag-nodes.py: `effective_tags_proves_words_stored_in_the_base`, `preview_compares_sets`, `upload_nihon_added_offline_syncs_without_review_when_remote_tags_are_unchanged` and 1 more |
| `preview-guesses-unknown-identity` | `tag_model.py` | killed | check-tag-nodes.py: `preview_is_unverified_wherever_the_unprovable_name_sits`, `preview_proves_a_word_equal_to_a_stored_tag`, `preview_unknown_is_unverified` and 4 more |
| `create-inherits-an-unrelated-tag` | `check-note-create.py` | killed | check-tag-nodes.py: `create_omitted_tags_default_empty` |
| `create-tag-save-is-lost` | `check-note-create.py` | killed | check-tag-nodes.py: `create_normalized_recovery_establishes`, `create_tag_save_updates_local_content`, `create_400_retires_request_and_sends_the_fix` and 3 more |
| `tag-save-retires-frozen-attempt` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_ack_keeps_newer_tag_edit_pending`, `upload_lost_reply_keeps_newer_clear_pending`, `upload_retry_freezes_tags_and_preview` and 8 more |
| `clean-invariant-not-just-prose` | `check-note-upload.py` | killed | check-tag-nodes.py: `create_handoff_keeps_later_tag_edit_pending`, `saving_new_raw_tags_retires_ack`, `upload_ack_keeps_newer_tag_edit_pending` and 12 more |
| `handoff-overwrites-local-tags` | `check-note-create.py` | killed | check-tag-nodes.py: `create_handoff_carries_normalization_ack`, `create_handoff_keeps_later_tag_edit_pending`, `upload_reorder_after_the_hand_off_keeps_the_acknowledgment` and 6 more |
| `handoff-loses-normalization-ack` | `check-note-create.py` | killed | check-tag-nodes.py: `create_handoff_carries_normalization_ack`, `upload_reorder_after_the_hand_off_keeps_the_acknowledgment`, `upload_reorder_at_rest_after_a_restore_learnt` and 5 more |
| `upload-loses-frozen-preview` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_retry_freezes_tags_and_preview` |
| `same-raw-save-loses-ack` | `check-note-upload.py` | killed | check-tag-nodes.py: `saving_same_raw_tags_preserves_ack`, `upload_reorder_after_the_hand_off_keeps_the_acknowledgment`, `upload_reorder_at_rest_after_a_restore_learnt` and 5 more |
| `changed-raw-save-retains-ack` | `check-note-upload.py` | killed | check-tag-nodes.py: `saving_new_raw_tags_retires_ack` |
| `correspondence-matches-any-raw` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_uses_an_acknowledgment_only_for_its_own_raw_set`, `upload_old_correspondence_cannot_mask_new_tags` |
| `canonical-write-ignores-generation` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_requires_current_generation` |
| `canonical-write-ignores-raw` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_requires_unchanged_raw_tags` |
| `canonical-write-does-nothing` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_finishes_without_upload` |
| `empty-means-omitted` | `tag_model.py` | killed | check-tag-nodes.py: `upload_explicit_empty_clears_tags`, `upload_lost_reply_then_peer_restore_keeps_the_restored_tag` |
| `unknown-base-is-clean` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_unknown_base_is_not_clean` |
| `merge-resurrects-deletions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names`, `merge_membership_truth_table` and 7 more |
| `merge-drops-local-additions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_divergent_renames_keeps_both_names`, `merge_membership_truth_table` and 7 more |
| `merge-keeps-duplicate-additions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `merge_removes_from_both_sides_and_keeps_additions` and 14 more |
| `merge-refuses-fifty` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty` |
| `merge-allows-fifty-one` | `tag_model.py` | killed | check-tag-nodes.py: `merge_over_fifty_requires_review`, `reconcile_propagates_tag_cap_review` |
| `reconcile-drops-local-prose` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_local_prose_with_remote_rename`, `reconcile_omitted_property_keeps_remote_tags`, `reconcile_unknown_base_with_omitted_tags_keeps_the_remote` and 5 more |
| `reconcile-drops-remote-prose` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_nihon_added_offline_with_remote_prose_is_sent_raw`, `reconcile_raw_words_count_as_sent_against_the_cap`, `reconcile_remote_prose_with_local_tags` and 13 more |
| `reconcile-refuses-agreed-prose` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_matching_prose_edits_agree`, `upload_412_while_a_peer_wrote_the_same_text_is_not_ours`, `upload_late_200_after_rule_9_never_moves_the_base_back` and 2 more |
| `reconcile-overwrites-competing-prose` | `tag_model.py` | killed | check-tag-nodes.py: `upload_record_living_through_a_sync_reads_the_head_again`, `reconcile_competing_prose_requires_review`, `upload_two_ids_are_asked_in_turn` and 1 more |
| `reconcile-accepts-unproved-tags` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_is_sound_and_precise_over_small_sets`, `reconcile_unknown_base_with_local_tags_reviews`, `reconcile_unproven_word_with_remote_removal_reviews` and 2 more |
| `reconcile-forgets-acknowledged-spelling` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_uses_acknowledged_raw_spelling`, `create_revision_1_recovery_keeps_the_tag_correspondence`, `upload_unprovable_tags_after_a_lost_reply_need_no_review` |
| `omitted-local-tags-mean-clear` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_omitted_property_keeps_remote_tags`, `reconcile_unknown_base_with_omitted_tags_keeps_the_remote` |
| `reconcile-ignores-restored-tags` | `tag_model.py` | killed | check-tag-nodes.py: `upload_node_not_as_it_was_merges_as_after_a_412`, `reconcile_is_sound_and_precise_over_small_sets`, `reconcile_local_prose_with_remote_rename` and 5 more |
| `reconcile-swallows-cap-review` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_propagates_tag_cap_review` |
| `merge-drops-remote-additions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names` and 9 more |
| `merge-drops-kept-tags` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `reconcile_is_sound_and_precise_over_small_sets` and 11 more |
| `merge-ignores-local-removals` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `merge_removes_from_both_sides_and_keeps_additions` and 3 more |
| `merge-ignores-remote-removals` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `merge_removes_from_both_sides_and_keeps_additions` and 5 more |
| `merge-intersects-additions` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names` and 11 more |
| `merge-shared-addition-cancels` | `tag_model.py` | killed | check-tag-nodes.py: `merge_membership_truth_table`, `merge_shared_addition_is_one_tag`, `reconcile_is_sound_and_precise_over_small_sets` and 1 more |
| `merge-ignores-base` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs`, `merge_membership_truth_table`, `merge_removes_from_both_sides_and_keeps_additions` and 6 more |
| `merge-local-removal-as-addition` | `tag_model.py` | killed | check-tag-nodes.py: `merge_accepts_exactly_fifty`, `merge_cap_counts_the_result_not_the_inputs`, `merge_divergent_renames_keeps_both_names` and 8 more |
| `merge-remote-removal-as-addition` | `tag_model.py` | killed | check-tag-nodes.py: `upload_node_not_as_it_was_merges_as_after_a_412`, `merge_accepts_exactly_fifty`, `merge_cap_counts_the_result_not_the_inputs` and 11 more |
| `cap-on-input-union` | `tag_model.py` | killed | check-tag-nodes.py: `merge_cap_counts_the_result_not_the_inputs` |
| `server-sorts-descending` | `tag_model.py` | killed | check-tag-nodes.py: `create_response_tags_are_sorted_and_distinct`, `create_reordered_tags_keep_the_acknowledgment`, `upload_nihon_added_offline_syncs_without_review_when_remote_tags_are_unchanged` and 8 more |
| `unverified-passes-raw-when-remote-unchanged` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_is_sound_and_precise_over_small_sets`, `reconcile_nihon_added_offline_with_remote_prose_is_sent_raw`, `reconcile_raw_words_count_as_sent_against_the_cap` and 5 more |
| `prose-review-loses-to-tag-review` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_competing_prose_requires_review`, `upload_two_ids_are_asked_in_turn`, `upload_node_with_the_same_revision_and_other_content_is_not_as_it_was` and 1 more |
| `merge-flips-row-100-only` | `tag_model.py` | killed | check-tag-nodes.py: `merge_divergent_renames_keeps_both_names`, `merge_membership_truth_table`, `reconcile_is_sound_and_precise_over_small_sets` |
| `server-keeps-duplicates` | `tag_model.py` | killed | check-tag-nodes.py: `create_response_tags_are_sorted_and_distinct` |
| `server-insertion-order` | `tag_model.py` | killed | check-tag-nodes.py: `create_response_tags_are_sorted_and_distinct`, `upload_reorder_after_the_hand_off_keeps_the_acknowledgment`, `upload_reorder_at_rest_after_a_restore_learnt` and 5 more |
| `preview-unverified-only-when-first` | `tag_model.py` | killed | check-tag-nodes.py: `preview_is_unverified_wherever_the_unprovable_name_sits`, `reconcile_is_sound_and_precise_over_small_sets`, `reconcile_unproven_word_with_remote_removal_reviews` and 1 more |
| `preview-unverified-only-after-first` | `tag_model.py` | killed | check-tag-nodes.py: `preview_is_unverified_wherever_the_unprovable_name_sits`, `preview_proves_a_word_equal_to_a_stored_tag`, `preview_unknown_is_unverified` and 2 more |
| `preview-none-as-empty` | `tag_model.py` | killed | check-tag-nodes.py: `preview_keeps_omitted_apart_from_empty` |
| `reconcile-merges-raw-local` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_is_sound_and_precise_over_small_sets`, `reconcile_uses_acknowledged_raw_spelling`, `create_revision_1_recovery_keeps_the_tag_correspondence` and 2 more |
| `upload-refusal-ignores-newer-save` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_crash_rolls_back_what_the_client_was_shown`, `upload_refusal_after_newer_save_sends_the_newer_save` |
| `upload-adopts-other-lifecycle` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovered_request_is_the_one_that_landed`, `upload_moved_head_is_handed_off_with_our_write_as_base`, `upload_trashed_head_is_handed_off_with_our_write_as_base` |
| `upload-lifecycle-ignores-parent` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovered_request_is_the_one_that_landed`, `upload_moved_head_is_handed_off_with_our_write_as_base` |
| `upload-budget-off-by-one` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_an_answer_after_the_client_stopped_waiting_is_taken`, `upload_budget_stalls_and_resume_resets_the_count`, `upload_given_up_copy_gives_a_base_never_an_acknowledgment` and 8 more |
| `upload-merge-keeps-local` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_node_not_as_it_was_merges_as_after_a_412`, `upload_recovery_checks_tags`, `upload_a_recovery_from_refused_never_sends_the_refused_content_on_its_own` and 13 more |
| `raw-tags-compare-order` | `tag_model.py` | killed | check-tag-nodes.py: `create_reordered_tags_keep_the_acknowledgment`, `upload_reorder_after_the_hand_off_keeps_the_acknowledgment`, `upload_reorder_at_rest_after_a_restore_learnt` and 6 more |
| `create-refuses-503` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `create-budget-off-by-one` | `check-note-create.py` | killed | check-tag-nodes.py: `create_a_create_with_no_answer_stalls_its_budget_spent`, `create_second_given_up_id_is_found_after_the_first_is_unknown` |
| `create-server-forgets-prop-defaults` | `check-note-create.py` | killed | check-tag-nodes.py: `create_201_trusts_server_filled_props`, `create_replayed_task_read_back_matches_the_props_the_server_filled` |
| `create-preview-forgets-prop-defaults` | `check-note-create.py` | killed | check-tag-nodes.py: `create_replayed_task_read_back_matches_the_props_the_server_filled` |
| `upload-kept-against-base-tags` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_omitted_tags_keep_a_peer_tag_change` |
| `create-holds-compares-body-only` | `check-note-create.py` | killed | check-tag-nodes.py: `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_late_201_and_late_replay_both_hand_off_a_parent_change`, `create_title_change_frees_a_refused_create` |
| `upload-reads-never-stall` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_given_up_copy_gives_a_base_never_an_acknowledgment`, `upload_late_200_after_rule_9_never_moves_the_base_back`, `upload_late_200_for_the_id_being_asked_is_the_lookups_found` and 6 more |
| `upload-apply-keeps-the-base` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovery_from_refused_never_sends_the_refused_content_on_its_own`, `upload_apply_keeps_an_omitted_tags_property_omitted`, `upload_final_412_merges_a_peer_title_on_e` and 10 more |
| `upload-apply-ignores-a-newer-save` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_save_during_merging_is_merged_again_on_apply` |
| `upload-title-conflict-keeps-local` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_title_conflict_reviews` |
| `upload-holds-ignores-title` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_rule_9_on_a_successor_with_every_send_answered`, `upload_title_change_frees_a_refused_request` |
| `upload-retry-resends-the-refused-request` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_refused_ends_when_the_base_equals_the_latest_save`, `upload_refused_stays_where_the_client_cannot_prove_the_base_is_the_save`, `upload_retry_sends_a_new_request_with_a_new_id` |
| `create-apply-keeps-the-base` | `check-note-create.py` | killed | check-tag-nodes.py: `create_apply_keeps_an_omitted_tags_property_omitted`, `create_lost_201_then_peer_edit_merges_on_revision_1`, `create_lost_201_then_peer_title_merges_cleanly` and 2 more |
| `upload-apply-writes-omitted-tags` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_apply_keeps_an_omitted_tags_property_omitted` |
| `create-apply-writes-omitted-tags` | `check-note-create.py` | killed | check-tag-nodes.py: `create_apply_keeps_an_omitted_tags_property_omitted` |
| `upload-revision-reads-not-counted` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_given_up_copy_gives_a_base_never_an_acknowledgment`, `upload_late_200_after_rule_9_never_moves_the_base_back`, `upload_late_200_for_the_id_being_asked_is_the_lookups_found` and 5 more |
| `upload-restart-keeps-it-resolved` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lost_reply_keeps_newer_clear_pending`, `upload_a_crash_that_loses_a_refusal_sends_the_request_again`, `upload_a_recovered_request_is_the_one_that_landed` and 46 more |
| `upload-504-resolves-the-send` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_500_resends_the_same_request_and_id`, `upload_late_200_after_rule_9_never_moves_the_base_back`, `upload_late_200_while_a_request_is_out_settles_by_rule_9` and 1 more |
| `upload-faulted-read-reads-the-head` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_faulted_revision_read_reads_it_again`, `upload_a_fault_to_a_found_given_up_writes_copy_read_reads_the_copy_again` |
| `create-refusal-forgets-given-up` | `check-note-create.py` | killed | check-tag-nodes.py: `create_400_retires_request_and_sends_the_fix`, `create_answers_read_out_as_the_wire_carries_them`, `create_crash_that_loses_a_refusal_sends_the_same_create_again` and 18 more |
| `upload-restart-marks-only-while-waiting` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_recover_and_resume_in_looking_never_raise` |
| `upload-retains-redundant-correspondence` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_canonical_tags_need_no_correspondence` |
| `ack-retains-superseded-correspondence` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_ack_keeps_newer_tag_edit_pending` |
| `ack-not-durable` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_finishes_without_upload`, `saving_same_raw_tags_preserves_ack`, `upload_restart_retains_normalization_ack` and 11 more |
| `ack-overwrites-newer-tags` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_ack_keeps_newer_tag_edit_pending`, `upload_lost_reply_keeps_newer_clear_pending`, `upload_reorder_while_a_put_is_out_after_a_restore_learnt` and 3 more |
| `upload-distrusts-own-success` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_finishes_without_upload`, `saving_new_raw_tags_retires_ack`, `saving_same_raw_tags_preserves_ack` and 49 more |
| `freeze-omission-as-empty` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_freezes_omitted_field_presence`, `upload_apply_keeps_an_omitted_tags_property_omitted`, `upload_refused_stays_where_the_client_cannot_prove_the_base_is_the_save` |
| `upload-rebuilds-frozen-attempt` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_held_requests_own_answer_showing_the_mark_synced_to_settles_it`, `upload_a_save_during_the_hold_is_kept_and_sent_after_it` |
| `upload-refuses-503` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_503_resends_the_same_request_and_id`, `upload_a_crash_that_loses_a_refusal_sends_the_request_again`, `upload_budget_stalls_and_resume_resets_the_count` and 6 more |
| `upload-reads-after-500` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_500_resends_the_same_request_and_id`, `upload_503_resends_the_same_request_and_id`, `upload_a_crash_that_loses_a_refusal_sends_the_request_again` and 2 more |
| `upload-resume-keeps-count` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_401_stalls_and_resume_resends_the_same_request`, `upload_budget_stalls_and_resume_resets_the_count`, `upload_given_up_copy_gives_a_base_never_an_acknowledgment` and 12 more |
| `upload-reviews-any-remote-change` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovery_from_refused_never_sends_the_refused_content_on_its_own`, `upload_apply_keeps_an_omitted_tags_property_omitted`, `upload_final_412_merges_a_peer_title_on_e` and 12 more |
| `upload-fetch-keeps-e-as-base` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovered_request_is_the_one_that_landed`, `upload_a_recovery_from_refused_never_sends_the_refused_content_on_its_own`, `upload_a_save_that_differs_frees_the_node_during_a_recovery` and 20 more |
| `upload-base-is-the-bare-copy` | `check-note-upload.py` | killed | check-note-upload.py: `(assertion)` |
| `upload-records-the-wrong-refusal` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_413_retires_request_and_sends_the_fix`, `upload_a_crash_that_loses_a_refusal_sends_the_request_again`, `upload_a_recovered_request_is_the_one_that_landed` and 30 more |
| `upload-error-outlives-the-next-freeze` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_413_retires_request_and_sends_the_fix` |
| `upload-new-freeze-keeps-unresolved` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_four_ids_merge_the_first_edit_once`, `upload_given_up_copy_gives_a_base_never_an_acknowledgment`, `upload_late_200_for_the_id_being_asked_is_the_lookups_found` and 6 more |
| `upload-401-refuses` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_401_stalls_and_resume_resends_the_same_request`, `upload_a_hold_out_of_budget_stalls_and_its_resume_reads_the_node_again` |
| `upload-412-leaves-it-unresolved` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_412_while_a_peer_wrote_the_same_text_is_not_ours`, `upload_faulted_head_read_reads_it_again`, `upload_final_412_merges_a_peer_title_on_e` and 15 more |
| `upload-dead-id-is-only-refused` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_dead_id_sends_nothing_whatever_is_saved`, `upload_purge_before_the_write_kills_the_id` |
| `create-distrusts-own-success` | `check-note-create.py` | killed | check-tag-nodes.py: `create_handoff_carries_normalization_ack`, `create_handoff_keeps_later_tag_edit_pending`, `create_201_trusts_server_filled_props` and 21 more |
| `create-rebuilds-frozen-request` | `check-note-create.py` | killed | check-tag-nodes.py: `create_retry_freezes_original_tags`, `create_401_keeps_the_create_frozen_and_resume_resends`, `create_a_save_during_the_hold_is_kept_and_sent_after_it` |
| `create-retains-redundant-correspondence` | `check-note-create.py` | killed | check-tag-nodes.py: `create_canonical_tags_need_no_correspondence` |
| `create-ack-compares-order` | `check-note-create.py` | killed | check-tag-nodes.py: `create_reordered_tags_keep_the_acknowledgment` |
| `create-reviews-instead-of-fetching` | `check-note-create.py` | killed | check-tag-nodes.py: `create_apply_keeps_an_omitted_tags_property_omitted`, `create_child_handoff_carries_its_parent`, `create_faulted_read_is_read_again` and 7 more |
| `create-refuses-unknown-outcome` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `create-reviews-a-refusal` | `check-note-create.py` | killed | check-tag-nodes.py: `create_400_retires_request_and_sends_the_fix`, `create_answers_read_out_as_the_wire_carries_them`, `create_crash_that_loses_a_refusal_sends_the_same_create_again` and 18 more |
| `create-merges-on-the-head` | `check-note-create.py` | killed | check-tag-nodes.py: `create_apply_keeps_an_omitted_tags_property_omitted`, `create_lost_201_then_peer_edit_merges_on_revision_1`, `create_lost_201_then_peer_title_merges_cleanly` and 2 more |
| `create-lifecycle-ignores-parent` | `check-note-create.py` | killed | check-tag-nodes.py: `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_late_201_and_late_replay_both_hand_off_a_parent_change` |
| `create-reviews-a-moved-node` | `check-note-create.py` | killed | check-tag-nodes.py: `create_child_handoff_carries_its_parent`, `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_late_201_and_late_replay_both_hand_off_a_parent_change` and 1 more |
| `create-reviews-a-dead-id` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `create-settle-skips-same-meta` | `check-note-create.py` | killed | check-tag-nodes.py: `create_peer_props_change_reviews_fields` |
| `create-401-refuses` | `check-note-create.py` | killed | check-tag-nodes.py: `create_401_keeps_the_create_frozen_and_resume_resends`, `create_a_hold_out_of_budget_stalls_and_its_resume_reads_the_node_again` |
| `create-faulted-read-sends-the-create` | `check-note-create.py` | killed | check-tag-nodes.py: `create_faulted_lookup_is_asked_again`, `create_faulted_read_is_read_again` |
| `create-412-leaves-it-unresolved` | `check-note-create.py` | killed | check-tag-nodes.py: `create_faulted_lookup_is_asked_again`, `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_given_up_id_is_asked_never_sent_again` and 8 more |
| `create-restart-keeps-it-resolved` | `check-note-create.py` | killed | check-tag-nodes.py: `create_normalized_recovery_establishes`, `create_a_create_with_no_answer_stalls_its_budget_spent`, `create_answers_read_out_as_the_wire_carries_them` and 33 more |
| `create-resume-sends-the-create-again` | `check-note-create.py` | killed | check-tag-nodes.py: `create_second_given_up_id_is_found_after_the_first_is_unknown` |
| `create-resume-keeps-count` | `check-note-create.py` | killed | check-tag-nodes.py: `create_401_keeps_the_create_frozen_and_resume_resends`, `create_second_given_up_id_is_found_after_the_first_is_unknown`, `create_a_hold_out_of_budget_stalls_and_its_resume_reads_the_node_again` and 5 more |
| `create-base-keeps-the-copy-parent` | `check-note-create.py` | killed | check-tag-nodes.py: `create_child_handoff_carries_its_parent`, `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_given_up_id_is_asked_never_sent_again` and 8 more |
| `create-new-freeze-keeps-unresolved` | `check-note-create.py` | killed | check-tag-nodes.py: `create_faulted_lookup_is_asked_again`, `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_given_up_id_is_asked_never_sent_again` and 8 more |
| `v1-upload-lookup-after-the-precondition` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lost_reply_keeps_newer_clear_pending`, `upload_a_recovery_from_refused_never_sends_the_refused_content_on_its_own`, `upload_a_save_that_differs_frees_the_node_during_a_recovery` and 24 more |
| `v1-create-lookup-after-the-precondition` | `check-note-create.py` | killed | check-tag-nodes.py: `create_normalized_recovery_establishes`, `create_apply_keeps_an_omitted_tags_property_omitted`, `create_child_handoff_carries_its_parent` and 24 more |
| `v3-upload-412-without-the-echo` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_412_while_a_peer_wrote_the_same_text_is_not_ours`, `upload_faulted_head_read_reads_it_again`, `upload_final_412_merges_a_peer_title_on_e` and 17 more |
| `v3-create-412-without-the-echo` | `check-note-create.py` | killed | check-tag-nodes.py: `create_tag_only_collision_requires_review`, `create_answers_read_out_as_the_wire_carries_them`, `create_faulted_lookup_is_asked_again` and 11 more |
| `v4-create-a-refusal-remembered` | `check-note-create.py` | killed | check-tag-nodes.py: `create_answers_read_out_as_the_wire_carries_them`, `create_applied_answer_then_a_refusal_of_another_copy`, `create_applied_then_refusal_keeps_the_node` and 16 more |
| `v5-create-sends-a-given-up-id-again` | `check-note-create.py` | killed | check-tag-nodes.py: `create_faulted_lookup_is_asked_again`, `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_given_up_id_is_asked_never_sent_again` and 16 more |
| `v6-upload-id-kept-on-no-change` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lost_reply_keeps_newer_clear_pending`, `upload_a_recovery_from_refused_never_sends_the_refused_content_on_its_own`, `upload_a_save_that_differs_frees_the_node_during_a_recovery` and 28 more |
| `v6-upload-id-kept-on-the-wrong-change` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lost_reply_keeps_newer_clear_pending`, `upload_400_retires_request_and_sends_the_fix`, `upload_413_retires_request_and_sends_the_fix` and 58 more |
| `v6-create-id-kept-on-no-change` | `check-note-create.py` | killed | check-tag-nodes.py: `create_normalized_recovery_establishes`, `create_apply_keeps_an_omitted_tags_property_omitted`, `create_child_handoff_carries_its_parent` and 27 more |
| `upload-expects-the-next-revision` | `check-note-upload.py` | killed | check-tag-nodes.py: `canonical_write_finishes_without_upload`, `saving_new_raw_tags_retires_ack`, `saving_same_raw_tags_preserves_ack` and 104 more |
| `upload-replay-later-adopts-the-head` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_replay_at_rest_recovers_that_write`, `upload_a_recovery_from_refused_never_sends_the_refused_content_on_its_own`, `upload_a_save_that_differs_frees_the_node_during_a_recovery` and 12 more |
| `upload-replay-null-is-refused` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_null_replay_is_a_dead_id`, `upload_replay_with_node_null_kills_the_id` |
| `upload-final-412-reviews` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_server_that_shows_no_mark_is_judged_as_before`, `upload_412_while_a_peer_wrote_the_same_text_is_not_ours`, `upload_faulted_head_read_reads_it_again` and 18 more |
| `upload-new-freeze-reuses-the-id` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lost_reply_keeps_newer_clear_pending`, `upload_400_retires_request_and_sends_the_fix`, `upload_413_retires_request_and_sends_the_fix` and 35 more |
| `upload-replay-belief-names-e` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovery_from_refused_never_sends_the_refused_content_on_its_own`, `upload_a_save_that_differs_frees_the_node_during_a_recovery`, `upload_apply_keeps_an_omitted_tags_property_omitted` and 12 more |
| `create-final-412-skips-the-given-up` | `check-note-create.py` | killed | check-tag-nodes.py: `create_faulted_lookup_is_asked_again`, `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_given_up_id_is_asked_never_sent_again` and 8 more |
| `create-412-merges-without-the-lookups` | `check-note-create.py` | killed | check-tag-nodes.py: `create_given_up_id_is_asked_never_sent_again`, `create_n1_asks_no_lookup_before_the_412_and_finds_its_create_after`, `create_refused_child_that_lands_later_is_found_by_lookup` and 7 more |
| `n1-create-earlier-unknown-request-judged-with-a-later-412` | `check-note-create.py` | killed | check-tag-nodes.py: `create_late_201_and_late_replay_both_hand_off_a_parent_change`, `create_faulted_lookup_is_asked_again`, `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move` and 10 more |
| `upload-answer-hides-the-replay` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_answers_read_out_as_the_wire_carries_them` |
| `create-answer-hides-the-echo` | `check-note-create.py` | killed | check-tag-nodes.py: `create_answers_read_out_as_the_wire_carries_them` |
| `upload-reused-is-only-refused` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_request_id_reused_stops_the_node` |
| `upload-purges-an-active-node` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_dead_id_sends_nothing_whatever_is_saved`, `upload_late_null_replay_is_a_dead_id`, `upload_purge_after_a_final_412_kills_the_id` and 3 more |
| `create-purges-an-active-node` | `check-note-create.py` | killed | check-tag-nodes.py: `create_replay_with_node_null_is_a_dead_id` |
| `upload-purge-takes-no-revision` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_dead_id_sends_nothing_whatever_is_saved`, `upload_late_null_replay_is_a_dead_id`, `upload_purge_after_a_final_412_kills_the_id` and 3 more |
| `upload-lookup-forgets-the-change` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_given_up_copy_gives_a_base_never_an_acknowledgment`, `upload_late_200_after_rule_9_never_moves_the_base_back`, `upload_lookup_of_a_purged_node_shows_no_node` and 6 more |
| `upload-server-answers-kind-fixed-for-a-trashed-node` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_server_answers_wrong_state_before_kind_fixed` |
| `create-replay-later-adopts-without-reading` | `check-note-create.py` | killed | check-tag-nodes.py: `create_apply_keeps_an_omitted_tags_property_omitted`, `create_child_handoff_carries_its_parent`, `create_faulted_read_is_read_again` and 7 more |
| `create-lookup-unknown-ends-the-search` | `check-note-create.py` | killed | check-tag-nodes.py: `create_second_given_up_id_is_found_after_the_first_is_unknown` |
| `create-lookup-found-is-not-ours` | `check-note-create.py` | killed | check-tag-nodes.py: `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_given_up_id_is_asked_never_sent_again`, `create_n1_asks_no_lookup_before_the_412_and_finds_its_create_after` and 4 more |
| `create-refusal-gives-up-nothing` | `check-note-create.py` | killed | check-tag-nodes.py: `create_400_retires_request_and_sends_the_fix`, `create_answers_read_out_as_the_wire_carries_them`, `create_crash_that_loses_a_refusal_sends_the_same_create_again` and 18 more |
| `create-new-freeze-reuses-the-id` | `check-note-create.py` | killed | check-tag-nodes.py: `create_400_retires_request_and_sends_the_fix`, `create_answers_read_out_as_the_wire_carries_them`, `create_faulted_lookup_is_asked_again` and 13 more |
| `create-lookup-asks-the-current-id` | `check-note-create.py` | killed | check-tag-nodes.py: `create_faulted_lookup_is_asked_again`, `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_given_up_id_is_asked_never_sent_again` and 7 more |
| `u2-upload-replays-an-id-reused-with-another-if-match` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_server_refuses_an_id_reused_with_another_if_match`, `server_answers_request_id_reused_whatever_mark_it_sends` |
| `u3-upload-lookup-shows-a-purged-node` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lookup_of_a_purged_node_shows_no_node` |
| `c1-create-acknowledges-another-ids-tags` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `c3-create-replay-shows-a-purged-node` | `check-note-create.py` | killed | check-tag-nodes.py: `create_replay_of_a_purged_node_shows_no_node` |
| `c5-create-base-takes-the-current-parent` | `check-note-create.py` | killed | check-tag-nodes.py: `create_given_up_create_under_an_earlier_parent_hands_off_as_a_move`, `create_late_201_and_late_replay_both_hand_off_a_parent_change` |
| `upload-refused-replace-gives-up-nothing` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_400_retires_request_and_sends_the_fix`, `upload_413_retires_request_and_sends_the_fix`, `upload_a_crash_that_loses_a_refusal_sends_the_request_again` and 31 more |
| `upload-rule-9-skips-the-lookup` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_an_id_not_found_leaves_the_others_to_ask`, `upload_given_up_copy_gives_a_base_never_an_acknowledgment`, `upload_late_200_after_rule_9_never_moves_the_base_back` and 7 more |
| `upload-late-answer-ignored` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovered_request_is_the_one_that_landed`, `canonical_write_finishes_without_upload`, `saving_new_raw_tags_retires_ack` and 76 more |
| `create-late-answer-ignored` | `check-note-create.py` | killed | check-tag-nodes.py: `create_late_201_and_late_replay_both_hand_off_a_parent_change`, `create_applied_answer_then_a_refusal_of_another_copy`, `create_late_replay_at_rest_never_sends_a_create_again` and 6 more |
| `create-late-replay-at-rest-waits` | `check-note-create.py` | killed | check-tag-nodes.py: `create_late_replay_at_rest_never_sends_a_create_again`, `create_late_replay_at_rest_reads_revision_1` |
| `upload-late-replay-at-rest-only-marks` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovery_from_refused_never_sends_the_refused_content_on_its_own`, `upload_a_save_that_differs_frees_the_node_during_a_recovery`, `upload_late_replay_at_rest_recovers_that_write` and 3 more |
| `u-late-200-adopts-while-a-request-is-out` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovered_request_is_the_one_that_landed`, `upload_four_ids_merge_the_first_edit_once`, `upload_late_200_for_the_id_being_asked_is_the_lookups_found` and 1 more |
| `u-unknown-drops-every-given-up-id` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_an_id_not_found_leaves_the_others_to_ask`, `upload_two_ids_are_asked_in_turn` |
| `u-rule-9-only-after-an-echoed-412` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_reorder_while_held_looking_keeps_the_acknowledgment`, `upload_reorder_while_held_reading_the_node_keeps_the_acknowledgment`, `upload_reorder_at_rest_after_a_restore_learnt` and 17 more |
| `u-lookup-found-purged-reviews` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lookup_found_purged_is_dead` |
| `u-found-keeps-the-given-up` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_given_up_copy_gives_a_base_never_an_acknowledgment`, `upload_late_200_after_rule_9_never_moves_the_base_back`, `upload_lost_200_of_a_given_up_id_is_settled_before_the_decision` and 4 more |
| `u-late-replay-marks-the-head-revision` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_replay_marks_the_revision_it_names` |
| `upload-refusal-drops-an-answered-id` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_400_retires_request_and_sends_the_fix`, `upload_413_retires_request_and_sends_the_fix`, `upload_a_crash_that_loses_a_refusal_sends_the_request_again` and 14 more |
| `create-refusal-drops-an-answered-id` | `check-note-create.py` | killed | check-tag-nodes.py: `create_400_retires_request_and_sends_the_fix`, `create_invalid_parent_is_refused_and_retried_with_a_new_id`, `create_refusal_with_every_send_answered_is_still_given_up` and 1 more |
| `upload-200-keeps-the-given-up` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_400_retires_request_and_sends_the_fix`, `upload_413_retires_request_and_sends_the_fix`, `upload_refusal_after_newer_save_sends_the_newer_save` and 3 more |
| `upload-landed-keeps-the-given-up` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_four_ids_merge_the_first_edit_once`, `upload_late_200_for_the_id_being_asked_is_the_lookups_found`, `upload_late_200_while_a_request_is_out_settles_by_rule_9` and 1 more |
| `upload-late-200-moves-the-base-back` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_200_at_or_below_the_base_changes_nothing` |
| `upload-late-answer-in-looking-waits` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_200_for_the_id_being_asked_is_the_lookups_found` |
| `upload-copy-of-a-given-up-acknowledges` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_given_up_copy_gives_a_base_never_an_acknowledgment` |
| `upload-unsettled-is-clean` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_crash_rolls_back_what_the_client_was_shown`, `upload_given_up_copy_on_an_unsettled_node_is_ours`, `upload_late_replay_while_unsettled_recovers_and_sends_the_revert` and 2 more |
| `upload-found-merges-on-e` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_given_up_copy_gives_a_base_never_an_acknowledgment`, `upload_late_200_after_rule_9_never_moves_the_base_back`, `upload_lost_200_of_a_given_up_id_is_settled_before_the_decision` and 4 more |
| `upload-lands-forgets-the-looser-deploy` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_given_up_copy_on_an_unsettled_node_is_ours` |
| `u-late-200-in-idle-only-marks` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_given_up_copy_on_an_unsettled_node_is_ours`, `upload_late_replay_while_unsettled_recovers_and_sends_the_revert` |
| `u-settle-reviews-before-landed` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_rule_9_reads_a_landed_id_before_asking_about_the_others` |
| `c-late-201-keeps-live` | `check-note-create.py` | killed | check-tag-nodes.py: `create_late_201_and_late_replay_both_hand_off_a_parent_change`, `create_late_replay_in_looking_is_the_lookups_found`, `create_late_replay_retires_a_successor_in_flight` |
| `upload-older-copy-ignored` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_applied_answer_then_a_refusal_of_another_copy`, `upload_crash_after_a_resend_went_out_keeps_a_peer_revert`, `upload_own_200_after_its_replay_is_taken_at_once` and 1 more |
| `create-older-copy-ignored` | `check-note-create.py` | killed | check-tag-nodes.py: `create_applied_answer_then_a_refusal_of_another_copy`, `create_own_201_after_its_replay_teaches_revision_1_at_once` |
| `upload-null-replay-marks` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_null_replay_is_a_dead_id`, `upload_replay_with_node_null_kills_the_id` |
| `upload-dead-takes-a-late-200` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_dead_and_stopped_take_no_late_200` |
| `upload-rest-keeps-the-mark` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovered_request_is_the_one_that_landed` |
| `create-null-replay-only-for-recorded-ids` | `check-note-create.py` | killed | check-note-create.py: `(assertion)` |
| `create-at-rest-replay-sends-a-create` | `check-note-create.py` | killed | check-tag-nodes.py: `create_late_replay_at_rest_never_sends_a_create_again`, `create_late_replay_at_rest_reads_revision_1` |
| `u7-rest-carries-the-refused-request` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovered_request_is_the_one_that_landed` |
| `u7-at-rest-replay-oldest-kept` | `check-note-upload.py` | killed | check-note-upload.py: `(assertion)` |
| `c7-maker-known-not-checked` | `check-note-create.py` | killed | check-tag-nodes.py: `create_late_201_once_revision_1_is_known_is_no_news` |
| `c7-at-rest-record-parent-dropped` | `check-note-create.py` | killed | check-tag-nodes.py: `create_late_replay_at_rest_never_sends_a_create_again` |
| `upload-200-after-replay-no-news` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_own_200_after_its_replay_is_taken_at_once` |
| `upload-late-200-leaves-refused` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_200_while_refused_keeps_the_refusal`, `upload_refused_stays_where_the_client_cannot_prove_the_base_is_the_save` |
| `upload-recovery-forgets-the-refusal` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovery_from_refused_never_sends_the_refused_content_on_its_own`, `upload_replay_recovery_from_refused_ends_refused` |
| `create-late-201-establishes-a-parent-change` | `check-note-create.py` | killed | check-tag-nodes.py: `create_late_201_and_late_replay_both_hand_off_a_parent_change` |
| `u8-rest-clears-refusal` | `check-note-upload.py` | killed | check-note-upload.py: `(assertion)` |
| `c8-no-news-without-base` | `check-note-create.py` | killed | check-tag-nodes.py: `create_own_201_after_its_replay_teaches_revision_1_at_once` |
| `u12-refused-not-moot-at-rest` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_refused_ends_when_the_base_equals_the_latest_save` |
| `u12-refused-not-moot-on-a-recovery` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_refused_ends_when_the_base_equals_the_latest_save` |
| `u12-save-in-a-recovery-keeps-the-refusal` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_save_that_differs_frees_the_node_during_a_recovery` |
| `u12-apply-drops-the-refusal` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_recovery_from_refused_never_sends_the_refused_content_on_its_own` |
| `u12-own-late-200-without-ack` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_refused_requests_own_late_200_acknowledges_its_tags` |
| `r9-u-at-rest-ack-newest-kept` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_refused_stays_where_the_client_cannot_prove_the_base_is_the_save` |
| `r9-u-moot-at-rest-ignores-title` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_refused_stays_where_the_client_cannot_prove_the_base_is_the_save` |
| `u13-moot-by-the-servers-folding` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_refused_stays_where_the_client_cannot_prove_the_base_is_the_save` |
| `reconcile-reviews-unproven-whenever-remote-tags-changed` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_is_sound_and_precise_over_small_sets`, `reconcile_raw_words_count_as_sent_against_the_cap`, `reconcile_unproven_word_with_remote_additions_keeps_both` |
| `reconcile-reviews-unproven-always` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_is_sound_and_precise_over_small_sets`, `reconcile_nihon_added_offline_with_remote_prose_is_sent_raw`, `reconcile_raw_words_count_as_sent_against_the_cap` and 5 more |
| `reconcile-sends-raw-after-a-remote-removal` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_is_sound_and_precise_over_small_sets`, `reconcile_unproven_word_with_remote_removal_reviews`, `reconcile_unverified_tags_requires_review` and 1 more |
| `raw-send-drops-remote-additions` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_is_sound_and_precise_over_small_sets`, `reconcile_raw_words_count_as_sent_against_the_cap`, `reconcile_unproven_word_with_remote_additions_keeps_both` |
| `raw-send-takes-remote-removals-back` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_is_sound_and_precise_over_small_sets`, `reconcile_raw_words_count_as_sent_against_the_cap`, `reconcile_unproven_word_with_remote_additions_keeps_both` and 1 more |
| `raw-send-cap-at-fifty-one` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_raw_words_count_as_sent_against_the_cap` |
| `raw-send-sends-proven-words-raw` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_raw_words_count_as_sent_against_the_cap`, `reconcile_sends_a_proven_word_as_its_stored_form` |
| `omitted-local-tags-take-the-base` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_omitted_property_keeps_remote_tags`, `reconcile_unknown_base_with_omitted_tags_keeps_the_remote` |
| `omitted-local-tags-review-an-unknown-base` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_unknown_base_with_omitted_tags_keeps_the_remote` |
| `stored-remote-tags-prove-nothing` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_is_sound_and_precise_over_small_sets`, `reconcile_word_equal_to_a_stored_tag_is_proven` |
| `stored-account-tags-prove-nothing` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_word_equal_to_a_stored_tag_is_proven` |
| `preview-ignores-stored-tags` | `tag_model.py` | killed | check-tag-nodes.py: `effective_tags_proves_words_stored_in_the_base`, `preview_proves_a_word_equal_to_a_stored_tag`, `reconcile_is_sound_and_precise_over_small_sets` and 2 more |
| `preview-trusts-any-stored-tag` | `tag_model.py` | killed | check-tag-nodes.py: `preview_proves_a_word_equal_to_a_stored_tag`, `reconcile_is_sound_and_precise_over_small_sets`, `reconcile_raw_words_count_as_sent_against_the_cap` and 5 more |
| `stored-base-tags-prove-nothing` | `tag_model.py` | killed | check-tag-nodes.py: `effective_tags_proves_words_stored_in_the_base`, `reconcile_is_sound_and_precise_over_small_sets`, `upload_nihon_added_offline_syncs_without_review_when_remote_tags_are_unchanged` |
| `nihon-provable` | `tag_model.py` | killed | check-tag-nodes.py: `preview_proves_a_word_equal_to_a_stored_tag`, `reconcile_is_sound_and_precise_over_small_sets`, `reconcile_unproven_word_with_remote_removal_reviews` and 1 more |
| `effective-omitted-means-clear` | `tag_model.py` | killed | check-tag-nodes.py: `upload_freezes_omitted_field_presence`, `upload_apply_keeps_an_omitted_tags_property_omitted`, `upload_crash_rolls_back_what_the_client_was_shown` and 1 more |
| `tm-ack-reused-for-a-subset` | `tag_model.py` | killed | check-tag-nodes.py: `reconcile_uses_an_acknowledgment_only_for_its_own_raw_set` |
| `m1r2-upload-base-mark-not-kept` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_reorder_at_rest_after_a_restore_learnt`, `upload_reorder_while_a_put_is_out_after_a_restore_learnt`, `upload_reorder_while_held_looking_keeps_the_acknowledgment` and 12 more |
| `m1r2-upload-put-carries-the-synced-mark` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_write_from_a_base_read_before_the_sync_carries_that_base_mark` |
| `m1r2-upload-wrong-mark-answer-settles` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_late_answer_during_the_hold_is_set_aside_and_the_hold_reads_again`, `upload_answer_of_the_replaced_database_settles_nothing` |
| `m1r2-upload-hold-skipped` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_reorder_while_held_looking_keeps_the_acknowledgment`, `upload_reorder_while_held_reading_the_node_keeps_the_acknowledgment`, `upload_hold_asks_every_given_up_id_anew` and 28 more |
| `m1r2-upload-lookup-skipped` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_reorder_while_held_looking_keeps_the_acknowledgment`, `upload_reorder_while_held_reading_the_node_keeps_the_acknowledgment`, `upload_reorder_at_rest_after_a_restore_learnt` and 15 more |
| `m1r2-upload-resend-without-comparing` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_node_not_as_it_was_merges_as_after_a_412`, `upload_record_living_through_a_sync_reads_the_head_again`, `upload_node_with_the_same_revision_and_other_content_is_not_as_it_was` |
| `m1r2-upload-resend-on-revision-only` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_node_with_the_same_revision_and_other_content_is_not_as_it_was` |
| `m1r2-upload-restored-as-a-plain-412` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_reorder_at_rest_after_a_restore_learnt`, `upload_reorder_while_a_put_is_out_after_a_restore_learnt`, `upload_reorder_while_held_looking_keeps_the_acknowledgment` and 24 more |
| `m1r2-upload-old-restored-holds-again` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_late_restored_of_an_old_copy_after_the_release_is_dropped` |
| `m1r2-upload-server-ignores-the-mark` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_reorder_while_held_looking_keeps_the_acknowledgment`, `upload_reorder_while_held_reading_the_node_keeps_the_acknowledgment`, `upload_node_as_it_was_sends_the_same_request_with_the_new_mark` and 8 more |
| `m1r2-upload-server-judges-the-mark-first` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_reorder_at_rest_after_a_restore_learnt`, `upload_reorder_while_a_put_is_out_after_a_restore_learnt`, `server_answers_request_id_reused_whatever_mark_it_sends` and 2 more |
| `m1r2-upload-put-sends-no-mark` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lost_reply_keeps_newer_clear_pending`, `upload_tag_save_keeps_frozen_attempt`, `upload_400_retires_request_and_sends_the_fix` and 94 more |
| `m1r2-upload-backup-held-write-called-lost` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_backup_holding_our_landed_write_is_neither_lost_nor_applied_twice`, `upload_lookup_found_after_a_sync_takes_the_write_as_landed` |
| `m1r2-upload-no-mark-is-a-restore` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_400_retires_request_and_sends_the_fix`, `upload_401_stalls_and_resume_resends_the_same_request`, `upload_413_retires_request_and_sends_the_fix` and 43 more |
| `m1r2-create-sends-no-mark` | `check-note-create.py` | killed | check-tag-nodes.py: `create_normalized_recovery_establishes`, `create_tag_only_collision_requires_review`, `create_400_retires_request_and_sends_the_fix` and 59 more |
| `m1r2-create-wrong-mark-answer-settles` | `check-note-create.py` | killed | check-tag-nodes.py: `create_a_late_answer_during_the_hold_is_set_aside_and_the_hold_reads_again`, `create_answer_of_the_replaced_database_settles_nothing` |
| `m1r2-create-resend-on-a-node` | `check-note-create.py` | killed | check-tag-nodes.py: `create_held_create_meeting_a_node_none_of_ours_made_reviews` |
| `m1r2-create-hold-skipped` | `check-note-create.py` | killed | check-tag-nodes.py: `create_a_fault_during_the_hold_reads_the_node_again`, `create_a_hold_out_of_budget_stalls_and_its_resume_reads_the_node_again`, `create_a_hold_whose_read_shows_another_mark_starts_the_sync_again` and 7 more |
| `m1r2-create-server-judges-the-mark-first` | `check-note-create.py` | killed | check-tag-nodes.py: `create_held_create_found_is_ours`, `create_server_judges_the_mark_after_the_request_id` |
| `m1r2-upload-records-exempt-from-the-hold` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_record_living_through_a_sync_reads_the_head_again`, `upload_record_meeting_the_new_mark_is_held_and_reads_the_head` |
| `m1r2-upload-hold-keeps-given-up-results` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_hold_asks_every_given_up_id_anew` |
| `m1r2-upload-hold-keeps-the-outcome` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_sync_asks_again_a_given_up_write_found_landed_before_it`, `upload_hold_forgets_a_landing_the_replaced_database_showed`, `upload_record_living_through_a_sync_reads_the_head_again` |
| `m1r2-upload-another-mark-taken-at-once` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_reorder_at_rest_after_a_restore_learnt`, `upload_reorder_while_a_put_is_out_after_a_restore_learnt`, `upload_reorder_while_held_looking_keeps_the_acknowledgment` and 25 more |
| `m1r2-upload-late-mark-taken-as-a-restore` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_resume_while_a_sync_is_due_is_kept`, `upload_a_stalled_syncs_read_showing_the_mark_synced_to_was_late_not_a_restore`, `upload_answer_of_a_mark_the_syncs_read_does_not_show_was_late` and 1 more |
| `m1r2-create-first-mark-kept-from-the-answer` | `check-note-create.py` | killed | check-tag-nodes.py: `create_a_syncs_read_answered_after_it_stalled_or_decided`, `fresh_create_waits_for_the_syncs_read_before_its_first_create` |
| `m1r2-upload-sync-read-never-sent` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_reorder_at_rest_after_a_restore_learnt`, `upload_reorder_while_a_put_is_out_after_a_restore_learnt`, `upload_reorder_while_held_looking_keeps_the_acknowledgment` and 24 more |
| `m1r2-upload-receive-takes-now` | `check-note-upload.py` | killed | check-tag-nodes.py: `marks_are_judged_from_the_answer_alone` |
| `m1r2-upload-stripped-restored-dropped` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_restored_showing_no_mark_to_a_base_from_before_the_sync_holds_it` |
| `m1r2-create-another-mark-taken-at-once` | `check-note-create.py` | killed | check-tag-nodes.py: `create_a_fault_during_the_hold_reads_the_node_again`, `create_a_hold_out_of_budget_stalls_and_its_resume_reads_the_node_again`, `create_a_hold_whose_read_shows_another_mark_starts_the_sync_again` and 9 more |
| `m1r2-create-late-mark-taken-as-a-restore` | `check-note-create.py` | killed | check-tag-nodes.py: `create_restored_showing_no_mark_brings_a_sync` |
| `m1r2-create-stripped-restored-dropped` | `check-note-create.py` | killed | check-tag-nodes.py: `create_restored_showing_no_mark_brings_a_sync` |
| `m1r3-upload-answer-taken-while-syncing` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_answer_showing_the_mark_synced_to_is_set_aside_while_a_sync_is_due`, `upload_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due` |
| `m1r3-create-answer-taken-while-syncing` | `check-note-create.py` | killed | check-tag-nodes.py: `create_answers_while_a_sync_is_due_or_stalled_settle_nothing`, `create_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due` |
| `m1r3-upload-unshown-restored-holds-at-once` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_proxy_that_strips_every_mark_stalls_the_sync`, `upload_restored_showing_no_mark_brings_a_sync` |
| `m1r3-upload-unshown-restored-of-an-older-base-syncs` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_restored_showing_no_mark_to_a_base_from_before_the_sync_holds_it` |
| `m1r3-upload-sync-never-stalls` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_proxy_that_strips_every_mark_stalls_the_sync`, `upload_sync_whose_read_shows_no_mark_stalls_after_its_budget` |
| `m1r3-create-sync-never-stalls` | `check-note-create.py` | killed | check-tag-nodes.py: `create_sync_whose_read_shows_no_mark_stalls_after_its_budget` |
| `m1r3-create-resume-keeps-the-count` | `check-note-create.py` | killed | check-tag-nodes.py: `create_sync_whose_read_shows_no_mark_stalls_after_its_budget` |
| `m1r3-upload-leave-keeps-the-mark-now` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_reorder_while_held_looking_keeps_the_acknowledgment`, `upload_reorder_while_held_reading_the_node_keeps_the_acknowledgment`, `upload_reorder_at_rest_after_a_restore_learnt` and 25 more |
| `m1r3-upload-strip-stall-never-ends-the-drain` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_proxy_that_strips_every_mark_stalls_the_sync` |
| `m1r3-create-strip-stall-never-ends-the-drain` | `check-note-create.py` | killed | check-tag-nodes.py: `create_sync_whose_read_shows_no_mark_stalls_after_its_budget` |
| `m1r4-upload-sends-go-while-syncing` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_sends_wait_while_a_sync_is_due` |
| `m1r4-upload-timer-sends-while-syncing` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_sends_wait_while_a_sync_is_due` |
| `m1r4-upload-401-to-the-sync-read-unseen` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_401_to_the_syncs_read_stalls_it_as_any_401` |
| `m1r4-upload-earlier-round-decides` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_read_of_an_earlier_sync_decides_nothing`, `upload_a_stalled_syncs_late_read_of_an_earlier_round_decides_nothing` |
| `m1r4-upload-late-read-after-the-stall-ignored` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_stalled_syncs_read_showing_the_mark_synced_to_was_late_not_a_restore`, `upload_a_syncs_read_answered_after_the_stall_decides` |
| `m1r4-create-dispatch-while-syncing` | `check-note-create.py` | killed | check-tag-nodes.py: `create_dispatch_waits_while_a_sync_is_due`, `fresh_create_waits_for_the_syncs_read_before_its_first_create` |
| `m1r4-create-401-to-the-sync-read-unseen` | `check-note-create.py` | killed | check-tag-nodes.py: `create_a_401_to_the_syncs_read_stalls_it_and_a_late_read_decides`, `create_a_syncs_read_answered_after_it_stalled_or_decided` |
| `m1r4-create-earlier-round-decides` | `check-note-create.py` | killed | check-tag-nodes.py: `create_a_read_of_an_earlier_sync_decides_nothing`, `create_a_stalled_syncs_late_reads` |
| `m1r5-upload-resume-while-syncing-swallowed` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_resume_while_a_sync_is_due_is_kept` |
| `m1r5-upload-retry-while-syncing-swallowed` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_retry_while_a_sync_is_due_is_kept` |
| `m1r5-upload-read-with-no-sync-due-decides` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_read_while_no_sync_is_due_decides_nothing` |
| `m1r4-create-crash-undoes-a-record` | `check-note-create.py` | killed | check-tag-nodes.py: `create_crash_that_loses_a_refusal_sends_the_same_create_again`, `create_a_crash_never_undoes_an_establishment` |
| `m1r4-upload-hold-timeout-waits` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_held_requests_own_answer_showing_the_mark_synced_to_settles_it`, `upload_a_late_answer_during_the_hold_is_set_aside_and_the_hold_reads_again`, `upload_a_timeout_during_the_hold_reads_the_node_again` |
| `m1r4-upload-hold-timeout-asks-again` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_timeout_during_the_hold_reads_the_node_again` |
| `m1r4-upload-hold-fault-asks-again` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_fault_during_the_hold_reads_the_node_again` |
| `m1r4-upload-hold-fault-ends-the-hold` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_fault_during_the_hold_reads_the_node_again`, `upload_a_hold_out_of_budget_stalls_and_its_resume_reads_the_node_again` |
| `m1r4-upload-hold-fault-spends-no-budget` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_hold_out_of_budget_stalls_and_its_resume_reads_the_node_again` |
| `m1r4-upload-hold-resume-asks-again` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_hold_out_of_budget_stalls_and_its_resume_reads_the_node_again` |
| `m1r4-upload-save-ends-the-hold` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_held_requests_own_answer_showing_the_mark_synced_to_settles_it`, `upload_a_save_during_the_hold_is_kept_and_sent_after_it` |
| `m1r4-upload-second-restore-keeps-the-hold` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_hold_whose_read_shows_another_mark_starts_the_sync_again`, `upload_a_sync_asks_again_a_given_up_write_found_landed_before_it` |
| `m1r4-upload-held-read-of-another-mark-taken` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_hold_whose_read_shows_another_mark_starts_the_sync_again`, `upload_a_sync_asks_again_a_given_up_write_found_landed_before_it` |
| `m1r4-upload-held-own-answer-keeps-the-hold` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_held_requests_own_answer_showing_the_mark_synced_to_settles_it` |
| `m1r4-create-hold-timeout-ends-the-hold` | `check-note-create.py` | killed | check-tag-nodes.py: `create_a_late_answer_during_the_hold_is_set_aside_and_the_hold_reads_again`, `create_a_timeout_during_the_hold_reads_the_node_again` |
| `m1r4-create-hold-timeout-asks-again` | `check-note-create.py` | killed | check-tag-nodes.py: `create_a_late_answer_during_the_hold_is_set_aside_and_the_hold_reads_again`, `create_a_timeout_during_the_hold_reads_the_node_again` |
| `m1r4-create-hold-fault-asks-again` | `check-note-create.py` | killed | check-tag-nodes.py: `create_a_fault_during_the_hold_reads_the_node_again` |
| `m1r4-create-hold-fault-spends-no-budget` | `check-note-create.py` | killed | check-tag-nodes.py: `create_a_hold_out_of_budget_stalls_and_its_resume_reads_the_node_again` |
| `m1r4-create-hold-resume-asks-again` | `check-note-create.py` | killed | check-tag-nodes.py: `create_a_hold_out_of_budget_stalls_and_its_resume_reads_the_node_again` |
| `m1r4-create-save-ends-the-hold` | `check-note-create.py` | killed | check-tag-nodes.py: `create_a_save_during_the_hold_is_kept_and_sent_after_it` |
| `m1r4-create-second-restore-keeps-the-hold` | `check-note-create.py` | killed | check-tag-nodes.py: `create_a_hold_whose_read_shows_another_mark_starts_the_sync_again` |
| `m1r4-create-held-read-of-another-mark-taken` | `check-note-create.py` | killed | check-tag-nodes.py: `create_a_hold_whose_read_shows_another_mark_starts_the_sync_again` |
| `m1r4-review-held-fault-in-fetching-reads-the-head` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_fault_to_a_found_given_up_writes_copy_read_reads_the_copy_again` |
| `m1r4-review-held-resume-in-fetching-reads-the-head` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_fault_to_a_found_given_up_writes_copy_read_reads_the_copy_again` |
| `m1r4-review-upload-sync-forgets-a-found-given-up` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_a_sync_asks_again_a_given_up_write_found_landed_before_it` |
| `m1r4-review-create-sync-forgets-a-found-given-up` | `check-note-create.py` | killed | check-tag-nodes.py: `create_a_sync_asks_again_a_given_up_create_found_landed_before_it` |
| `rule2-create-first-write-before-the-mark-is-read` | `check-note-create.py` | killed | check-tag-nodes.py: `fresh_create_waits_for_the_syncs_read_before_its_first_create` |
| `rule2-upload-put-sent-with-no-mark` | `check-note-upload.py` | killed | check-tag-nodes.py: `upload_lost_reply_keeps_newer_clear_pending`, `upload_tag_save_keeps_frozen_attempt`, `upload_400_retires_request_and_sends_the_fix` and 94 more |
