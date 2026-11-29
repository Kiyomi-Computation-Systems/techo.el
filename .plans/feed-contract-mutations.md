# Feed contract mutation evidence

22 mutants; 24 named failure/restored-pass pairs. Scratch copies only; syntax/import errors are rejected.

| Mutation | Named test |
|---|---|
| `never-caught-up` | `test_empty_account_finishes_with_string_cursor` |
| `never-caught-up` | `test_empty_poll_keeps_the_resume_cursor` |
| `never-caught-up` | `test_full_page_can_finish_without_a_target_cursor` |
| `short-page-finishes` | `test_short_page_is_not_caught_up_before_latest_seq` |
| `cursor-not-checkpointed` | `test_cursor_is_not_compared_lexically` |
| `stale-page-mutates` | `test_stale_page_after_commit_is_a_noop` |
| `event-revision-guards-head` | `test_changed_head_uses_node_revision_not_event_revision` |
| `head-regresses` | `test_older_head_does_not_replace_a_newer_observation` |
| `revision-not-snapshot` | `test_tag_only_head_reuses_body_fetched_at_later_revision` |
| `snapshot-never-refreshes` | `test_new_snapshot_needs_body_even_when_event_is_old` |
| `reverse-edge-order` | `test_equal_revision_edges_apply_in_sequence_order` |
| `unlink-ignored` | `test_unlink_is_not_skipped_by_held_revision` |
| `null-head-link-reapplied` | `test_null_node_on_old_link_drops_all_incident_edges` |
| `purged-target-reintroduced` | `test_known_purged_target_is_not_reintroduced_by_old_link` |
| `first-meeting-links-lost` | `test_first_noncreate_observation_requires_out_links` |
| `legacy-link-lost` | `test_legacy_null_link_requires_out_links` |
| `unknown-operation-lost` | `test_unknown_operation_refreshes_known_node_data` |
| `body-response-clears-newer-need` | `test_body_response_rechecks_latest_snapshot` |
| `late-body-revives-purge` | `test_body_arriving_after_purge_cannot_restore_remote_cache` |
| `links-wipe-other-source` | `test_links_refresh_replaces_only_its_source` |
| `links-refresh-ignores-new-page` | `test_links_refresh_cannot_overwrite_a_later_page` |
| `checkpoint-loses-obligation` | `test_receipt_before_checkpoint_can_be_lost_then_replayed` |
| `sequence-gap-accepted` | `test_sequence_gap_rejects_whole_page` |
| `rebuild-erases-local-edits` | `test_signaled_restore_rebuild_quarantines_unsent_work` |
