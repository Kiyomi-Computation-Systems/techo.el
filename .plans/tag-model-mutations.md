# Node tag mutation evidence

Each mutation ran in a disposable directory outside the repository.
The indicated unittest failed by name with an assertion failure, not
a syntax/import error; restoring the source made that test pass again.

70 mutants; 75 mutant/test pairs; 59 named tests.

| Mutation | Source | Failing test (then restored pass) |
|---|---|---|
| `incoming-acks-by-prose-only` | `check-incoming.py` | `test_incoming_tag_only_change_requires_property_write` |
| `incoming-base-is-old-snapshot` | `check-incoming.py` | `test_incoming_ack_carries_tags_without_own_snapshot` |
| `incoming-invents-tag-snapshot` | `check-incoming.py` | `test_incoming_ack_carries_tags_without_own_snapshot` |
| `incoming-forgets-original-base-tags` | `check-incoming.py` | `test_incoming_prepared_target_keeps_agreed_base_pinned` |
| `incoming-prepare-advances-base` | `check-incoming.py` | `test_incoming_prepared_target_keeps_agreed_base_pinned` |
| `incoming-write-advances-base-before-ack` | `check-incoming.py` | `test_incoming_written_file_does_not_ack_base_early` |
| `incoming-restart-loses-intent` | `check-incoming.py` | `test_incoming_restart_preserves_tag_target` |
| `incoming-ignores-local-tag-divergence` | `check-incoming.py` | `test_incoming_saved_tag_divergence_keeps_review_inputs` |
| `incoming-review-loses-full-node` | `check-incoming.py` | `test_incoming_saved_tag_divergence_keeps_review_inputs` |
| `incoming-loses-local-tag-save` | `check-incoming.py` | `test_incoming_saved_tag_divergence_keeps_review_inputs` |
| `bootstrap-drops-tags-on-download` | `check-bootstrap.py` | `test_bootstrap_fetches_current_tags_not_snapshot` |
| `bootstrap-drops-tags-on-download` | `check-bootstrap.py` | `test_bootstrap_tag_download_survives_staged_restart` |
| `bootstrap-reads-old-snapshot` | `check-bootstrap.py` | `test_bootstrap_fetches_current_tags_not_snapshot` |
| `bootstrap-body-advances-feed-cursor` | `check-bootstrap.py` | `test_bootstrap_fetches_current_tags_not_snapshot` |
| `bootstrap-crash-commits-staged-tags` | `check-bootstrap.py` | `test_bootstrap_uncommitted_tag_target_is_discarded` |
| `ignore-tags-in-clean` | `check-note-upload.py` | `test_upload_tag_only_save_is_pending` |
| `recover-by-prose-only` | `check-note-upload.py` | `test_upload_recovery_checks_tags` |
| `recover-by-prose-only` | `check-note-upload.py` | `test_upload_unverified_recovery_does_not_infer_success` |
| `omission-clears-server-tags` | `tag_model.py` | `test_upload_omitted_tags_are_preserved` |
| `create-stores-raw-tags` | `check-note-create.py` | `test_create_response_normalizes_tags` |
| `preview-keeps-duplicates` | `tag_model.py` | `test_preview_compares_sets` |
| `preview-reverses-order` | `tag_model.py` | `test_preview_compares_sets` |
| `preview-guesses-unknown-identity` | `tag_model.py` | `test_preview_unknown_is_unverified` |
| `create-inherits-an-unrelated-tag` | `check-note-create.py` | `test_create_omitted_tags_default_empty` |
| `create-tag-save-is-lost` | `check-note-create.py` | `test_create_tag_save_updates_local_content` |
| `tag-save-retires-frozen-attempt` | `check-note-upload.py` | `test_upload_tag_save_keeps_frozen_attempt` |
| `clean-invariant-not-just-prose` | `check-note-upload.py` | `test_upload_clean_includes_tag_agreement` |
| `create-recovers-by-prose-only` | `check-note-create.py` | `test_create_tag_only_collision_requires_review` |
| `create-recovers-by-prose-only` | `check-note-create.py` | `test_create_unknown_recovery_requires_review` |
| `create-compares-raw-tags` | `check-note-create.py` | `test_create_normalized_recovery_establishes` |
| `create-distrusts-own-success` | `check-note-create.py` | `test_create_success_is_authoritative` |
| `create-rebuilds-frozen-request` | `check-note-create.py` | `test_create_retry_freezes_original_tags` |
| `handoff-overwrites-local-tags` | `check-note-create.py` | `test_create_handoff_keeps_later_tag_edit_pending` |
| `handoff-loses-normalization-ack` | `check-note-create.py` | `test_create_handoff_carries_normalization_ack` |
| `create-retains-redundant-correspondence` | `check-note-create.py` | `test_create_canonical_tags_need_no_correspondence` |
| `upload-retains-redundant-correspondence` | `check-note-upload.py` | `test_upload_canonical_tags_need_no_correspondence` |
| `upload-rebuilds-frozen-attempt` | `check-note-upload.py` | `test_upload_retry_freezes_tags_and_preview` |
| `upload-loses-frozen-preview` | `check-note-upload.py` | `test_upload_retry_freezes_tags_and_preview` |
| `ack-overwrites-newer-tags` | `check-note-upload.py` | `test_upload_ack_keeps_newer_tag_edit_pending` |
| `ack-overwrites-newer-tags` | `check-note-upload.py` | `test_upload_lost_reply_keeps_newer_clear_pending` |
| `ack-retains-superseded-correspondence` | `check-note-upload.py` | `test_upload_ack_keeps_newer_tag_edit_pending` |
| `upload-distrusts-own-success` | `check-note-upload.py` | `test_upload_success_normalization_has_no_echo` |
| `ack-not-durable` | `check-note-upload.py` | `test_upload_restart_retains_normalization_ack` |
| `same-raw-save-loses-ack` | `check-note-upload.py` | `test_saving_same_raw_tags_preserves_ack` |
| `changed-raw-save-retains-ack` | `check-note-upload.py` | `test_saving_new_raw_tags_retires_ack` |
| `correspondence-matches-any-raw` | `tag_model.py` | `test_upload_old_correspondence_cannot_mask_new_tags` |
| `canonical-write-ignores-generation` | `check-note-upload.py` | `test_canonical_write_requires_current_generation` |
| `canonical-write-ignores-raw` | `check-note-upload.py` | `test_canonical_write_requires_unchanged_raw_tags` |
| `canonical-write-does-nothing` | `check-note-upload.py` | `test_canonical_write_finishes_without_upload` |
| `empty-means-omitted` | `tag_model.py` | `test_upload_explicit_empty_clears_tags` |
| `freeze-omission-as-empty` | `check-note-upload.py` | `test_upload_freezes_omitted_field_presence` |
| `unknown-base-is-clean` | `check-note-upload.py` | `test_upload_unknown_base_is_not_clean` |
| `merge-resurrects-deletions` | `tag_model.py` | `test_merge_removes_from_both_sides_and_keeps_additions` |
| `merge-drops-local-additions` | `tag_model.py` | `test_merge_divergent_renames_keeps_both_names` |
| `merge-keeps-duplicate-additions` | `tag_model.py` | `test_merge_shared_addition_is_one_tag` |
| `merge-refuses-fifty` | `tag_model.py` | `test_merge_accepts_exactly_fifty` |
| `merge-allows-fifty-one` | `tag_model.py` | `test_merge_over_fifty_requires_review` |
| `reconcile-drops-local-prose` | `tag_model.py` | `test_reconcile_local_prose_with_remote_rename` |
| `reconcile-drops-remote-prose` | `tag_model.py` | `test_reconcile_remote_prose_with_local_tags` |
| `reconcile-refuses-agreed-prose` | `tag_model.py` | `test_reconcile_matching_prose_edits_agree` |
| `reconcile-overwrites-competing-prose` | `tag_model.py` | `test_reconcile_competing_prose_requires_review` |
| `reconcile-accepts-unproved-tags` | `tag_model.py` | `test_reconcile_unverified_tags_requires_review` |
| `reconcile-accepts-unproved-tags` | `tag_model.py` | `test_reconcile_unknown_base_requires_review` |
| `reconcile-forgets-acknowledged-spelling` | `tag_model.py` | `test_reconcile_uses_acknowledged_raw_spelling` |
| `omitted-local-tags-mean-clear` | `tag_model.py` | `test_reconcile_omitted_property_keeps_remote_tags` |
| `reconcile-ignores-restored-tags` | `tag_model.py` | `test_reconcile_restored_old_tag_is_remote_change` |
| `reconcile-swallows-cap-review` | `tag_model.py` | `test_reconcile_propagates_tag_cap_review` |
| `membership-000` | `tag_model.py` | `test_merge_membership_truth_table` |
| `membership-001` | `tag_model.py` | `test_merge_membership_truth_table` |
| `membership-010` | `tag_model.py` | `test_merge_membership_truth_table` |
| `membership-011` | `tag_model.py` | `test_merge_membership_truth_table` |
| `membership-100` | `tag_model.py` | `test_merge_membership_truth_table` |
| `membership-101` | `tag_model.py` | `test_merge_membership_truth_table` |
| `membership-110` | `tag_model.py` | `test_merge_membership_truth_table` |
| `membership-111` | `tag_model.py` | `test_merge_membership_truth_table` |
