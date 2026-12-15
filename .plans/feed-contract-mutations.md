# Incoming core mutation evidence

Mutants of the incoming core, [feed_model.py](feed_model.py), and of the shell rules in its
model, [check-feed.py](check-feed.py), against the named specifications in
[check-feed-contract.py](check-feed-contract.py), then the model's explorations. Slice 0h; the
design is [incoming.md](incoming.md). The 2026-11-29 review's twenty feed mutants keep their
names, each moved to where the corrected core makes that decision; one is turned round:
cursor-shape-checked adds the shape check whose removal the review mutated, since the core
now checks no shape (I2). The `-T1` to `-T5` mutants put back the old behaviour of the
review's five traces. The blind mutants of the review of slice 0h itself are here under their
names; three mutants (no-fingerprint, global-links-fence, no-page-fingerprint) run against the
explorations alone, to show the model by itself catches them.

194 mutants: 194 killed, 0 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `check-feed-contract.py` 128 tests; `check-feed.py` passes.

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `snapshot-ge-on-page` | `feed_model.py` | killed | check-feed-contract.py: `a_body_read_at_the_snapshot_needs_no_read`, `a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due` |
| `snapshot-ge-on-body` | `feed_model.py` | killed | check-feed-contract.py: `a_body_read_at_the_snapshot_is_appliable`, `a_target_waits_until_a_page_carries_our_landing` |
| `older-body-overwrites-newer` | `feed_model.py` | killed | check-feed-contract.py: `an_older_read_does_not_replace_a_newer_body` |
| `purged-reappear-allowed` | `feed_model.py` | killed | check-feed-contract.py: `a_node_the_feed_purged_seen_alive_proves_a_rollback` |
| `cursor-shape-checked` | `feed_model.py` | killed | check-feed-contract.py: `one_sources_answer_keeps_the_other_sources_touched_edges`, `a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due`, `a_cursor_is_opaque_text_of_any_shape` |
| `seq-above-latest-accepted` | `feed_model.py` | killed | check-feed-contract.py: `a_page_above_its_latest_is_refused` |
| `empty-page-cursor-change-accepted` | `feed_model.py` | killed | check-feed-contract.py: `an_empty_poll_keeps_the_stored_cursor` |
| `purge-keeps-body-need` | `feed_model.py` | killed | check-feed-contract.py: `a_read_404_stops_reads_until_the_feed_confirms_it` |
| `purge-keeps-links-need` | `feed_model.py` | killed | check-feed-contract.py: `T5_a_purge_retires_the_body_and_links_owed` |
| `refresh-reintroduces-purged-target` | `feed_model.py` | killed | check-feed-contract.py: `a_links_answer_never_brings_back_an_edge_to_a_purged_node` |
| `refresh-revives-purged-source` | `feed_model.py` | killed | check-feed-contract.py: `a_links_answer_for_a_source_a_read_found_gone_changes_nothing` |
| `refresh-wrong-source-accepted` | `feed_model.py` | killed | check-feed-contract.py: `links_of_another_source_are_refused` |
| `rebuild-keeps-purged` | `feed_model.py` | killed | check-feed-contract.py: `a_rebuild_drops_the_cache_and_keeps_our_requests`, `after_a_rebuild_a_node_purged_before_can_come_back` |
| `rebuild-keeps-obligations` | `feed_model.py` | killed | check-feed-contract.py: `a_rebuild_drops_the_cache_and_keeps_our_requests` |
| `caught-up-off-by-two` | `feed_model.py` | killed | check-feed-contract.py: `a_page_not_caught_up_proves_nothing_yet`, `caught_up_only_at_latest` |
| `stale-need-not-cleared` | `feed_model.py` | killed | check-feed-contract.py: `T1_a_node_read_folds_its_metadata_into_the_head`, `a_node_read_rechecks_the_latest_snapshot`, `a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due` |
| `snapshot-identity-unchecked` | `feed_model.py` | killed | check-feed-contract.py: `an_item_with_a_wrong_node_is_refused` |
| `first-meeting-includes-create` | `feed_model.py` | killed | check-feed-contract.py: `a_node_first_met_by_its_create_owes_none` |
| `null-node-drops-only-out-edges` | `feed_model.py` | killed | check-feed-contract.py: `a_null_node_drops_every_edge_to_and_from_it` |
| `purge-target-edge-kept-in-page` | `feed_model.py` | killed | check-feed-contract.py: `a_purged_target_is_not_brought_back_by_an_old_link` |
| `read-metadata-not-folded-T1` | `feed_model.py` | killed | check-feed-contract.py: `T1_a_node_read_folds_its_metadata_into_the_head` |
| `links-fence-starves-T2` | `feed_model.py` | killed | check-feed-contract.py: `T2_a_links_read_is_taken_while_pages_keep_arriving`, `a_page_change_since_the_fence_wins_over_the_answer` |
| `no-lineage-check-T3` | `feed_model.py` | killed | check-feed-contract.py: `T3_one_revision_with_two_updated_proves_a_rollback`, `a_head_a_read_made_is_held_to_its_fingerprint`, `a_revision_our_write_made_made_by_another_proves_a_rollback` and 2 more |
| `old-epoch-read-taken-T4` | `feed_model.py` | killed | check-feed-contract.py: `T4_after_a_rebuild_an_old_epoch_read_is_ignored` |
| `purge-keeps-touched-T5` | `feed_model.py` | killed | check-feed-contract.py: `T5_a_purge_retires_the_body_and_links_owed` |
| `never-caught-up` | `feed_model.py` | killed | check-feed-contract.py: `a_link_to_a_node_a_read_found_gone_is_kept`, `a_page_reaching_its_latest_is_caught_up`, `T5_a_purge_retires_the_body_and_links_owed` |
| `empty-poll-never-caught-up` | `feed_model.py` | killed | check-feed-contract.py: `a_caught_up_page_asked_after_the_answer_without_the_row_proves_a_rollback`, `an_empty_poll_keeps_the_stored_cursor`, `empty_account_finishes_with_the_cursor_it_was_given` and 1 more |
| `short-page-finishes` | `feed_model.py` | killed | check-feed-contract.py: `a_page_not_caught_up_proves_nothing_yet`, `caught_up_only_at_latest`, `short_page_is_not_caught_up_before_latest_seq` and 1 more |
| `cursor-not-checkpointed` | `feed_model.py` | killed | check-feed-contract.py: `a_stale_page_after_commit_is_a_noop`, `a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due`, `equal_revision_edges_apply_in_sequence_order` and 3 more |
| `cursor-unbounded` | `feed_model.py` | killed | check-feed-contract.py: `a_cursor_past_the_bound_or_missing_is_refused` |
| `cursor-bound-in-characters` | `feed_model.py` | killed | check-feed-contract.py: `a_cursor_past_the_bound_or_missing_is_refused` |
| `cursor-empty-taken` | `feed_model.py` | killed | check-feed-contract.py: `a_cursor_past_the_bound_or_missing_is_refused` |
| `stale-page-mutates` | `feed_model.py` | killed | check-feed-contract.py: `a_stale_page_after_commit_is_a_noop` |
| `page-epoch-unchecked` | `feed_model.py` | killed | check-feed-contract.py: `a_page_from_another_epoch_changes_nothing` |
| `sequence-gap-accepted` | `feed_model.py` | killed | check-feed-contract.py: `a_gap_or_disorder_refuses_the_whole_page` |
| `link-item-without-link-taken` | `feed_model.py` | killed | check-feed-contract.py: `a_link_item_without_its_link_is_refused` |
| `checkpoint-loses-obligation` | `feed_model.py` | killed | check-feed-contract.py: `a_legacy_null_link_owes_the_source_its_links`, `a_node_first_met_by_another_op_owes_its_links`, `T5_a_purge_retires_the_body_and_links_owed` |
| `event-revision-guards-head` | `feed_model.py` | killed | check-feed-contract.py: `an_unknown_operation_refreshes_known_node_data`, `changed_head_uses_node_revision_not_event_revision` |
| `head-regresses` | `feed_model.py` | killed | check-feed-contract.py: `older_head_does_not_replace_a_newer_observation` |
| `page-head-snapshot-not-kept` | `feed_model.py` | killed | check-feed-contract.py: `a_page_gives_the_snapshot_a_node_read_lacks` |
| `revision-not-snapshot` | `feed_model.py` | killed | check-feed-contract.py: `a_body_read_at_the_snapshot_needs_no_read`, `a_node_read_rechecks_the_latest_snapshot`, `tag_only_head_reuses_body_fetched_at_later_revision` |
| `snapshot-never-refreshes` | `feed_model.py` | killed | check-feed-contract.py: `drained_needs_every_obligation_clear`, `a_node_read_rechecks_the_latest_snapshot`, `an_unknown_operation_refreshes_known_node_data` and 2 more |
| `body-response-clears-newer-need` | `feed_model.py` | killed | check-feed-contract.py: `T1_a_node_read_folds_its_metadata_into_the_head`, `a_node_read_rechecks_the_latest_snapshot`, `a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due` |
| `late-body-revives-purge` | `feed_model.py` | killed | check-feed-contract.py: `a_body_arriving_after_a_purge_cannot_restore_the_cache` |
| `fold-loses-snapshot` | `feed_model.py` | killed | check-feed-contract.py: `T1_a_node_read_folds_its_metadata_into_the_head` |
| `read-moves-head-back` | `feed_model.py` | killed | check-feed-contract.py: `a_node_read_never_moves_a_head_back` |
| `unknown-operation-lost` | `feed_model.py` | killed | check-feed-contract.py: `an_unknown_operation_refreshes_known_node_data` |
| `reverse-edge-order` | `feed_model.py` | killed | check-feed-contract.py: `equal_revision_edges_apply_in_sequence_order` |
| `unlink-ignored` | `feed_model.py` | killed | check-feed-contract.py: `a_page_change_since_the_fence_wins_over_the_answer`, `an_unlink_is_not_skipped_by_a_held_revision`, `equal_revision_edges_apply_in_sequence_order` and 1 more |
| `first-meeting-links-lost` | `feed_model.py` | killed | check-feed-contract.py: `a_node_first_met_by_another_op_owes_its_links` |
| `legacy-link-lost` | `feed_model.py` | killed | check-feed-contract.py: `a_legacy_null_link_owes_the_source_its_links` |
| `links-wipe-other-source` | `feed_model.py` | killed | check-feed-contract.py: `a_links_answer_replaces_only_its_source`, `a_page_change_since_the_fence_wins_over_the_answer`, `one_sources_answer_keeps_the_other_sources_touched_edges` |
| `links-touched-ignored` | `feed_model.py` | killed | check-feed-contract.py: `a_page_change_since_the_fence_wins_over_the_answer`, `one_sources_answer_keeps_the_other_sources_touched_edges` |
| `touched-not-recorded` | `feed_model.py` | killed | check-feed-contract.py: `a_page_change_since_the_fence_wins_over_the_answer`, `one_sources_answer_keeps_the_other_sources_touched_edges` |
| `links-sent-keeps-touched` | `feed_model.py` | killed | check-feed-contract.py: `a_new_read_forgets_what_pages_touched_before_it` |
| `links-fence-not-recorded` | `feed_model.py` | killed | check-feed-contract.py: `T2_a_links_read_is_taken_while_pages_keep_arriving`, `a_links_answer_replaces_only_its_source`, `a_new_read_forgets_what_pages_touched_before_it` and 3 more |
| `links-answer-keeps-obligation` | `feed_model.py` | killed | check-feed-contract.py: `T2_a_links_read_is_taken_while_pages_keep_arriving`, `a_links_answer_replaces_only_its_source`, `a_page_change_since_the_fence_wins_over_the_answer` and 1 more |
| `links-answer-keeps-touched` | `feed_model.py` | killed | check-feed-contract.py: `a_page_change_since_the_fence_wins_over_the_answer` |
| `links-answer-epoch-unchecked` | `feed_model.py` | killed | check-feed-contract.py: `a_links_answer_from_another_epoch_changes_nothing` |
| `links-needed-reads-the-gone` | `feed_model.py` | killed | check-feed-contract.py: `a_read_404_stops_reads_until_the_feed_confirms_it` |
| `null-head-link-reapplied` | `feed_model.py` | killed | check-feed-contract.py: `a_null_node_drops_every_edge_to_and_from_it` |
| `purge-retires-our-requests` | `feed_model.py` | killed | check-feed-contract.py: `a_purge_keeps_our_requests_on_the_node` |
| `purge-told-every-time` | `feed_model.py` | killed | check-feed-contract.py: `a_purge_is_told_to_the_node_machine_once` |
| `purge-never-told` | `feed_model.py` | killed | check-feed-contract.py: `a_purge_is_told_to_the_node_machine_once`, `a_read_404_stops_reads_until_the_feed_confirms_it` |
| `feed-purge-keeps-read-tomb` | `feed_model.py` | killed | check-feed-contract.py: `a_read_404_stops_reads_until_the_feed_confirms_it` |
| `read-404-ignored` | `feed_model.py` | killed | check-feed-contract.py: `a_links_answer_for_a_source_a_read_found_gone_changes_nothing`, `a_page_not_caught_up_keeps_a_read_404`, `a_read_404_stops_reads_until_the_feed_confirms_it` |
| `read-404-asks-no-poll` | `feed_model.py` | killed | check-feed-contract.py: `a_read_404_stops_reads_until_the_feed_confirms_it` |
| `read-404-epoch-unchecked` | `feed_model.py` | killed | check-feed-contract.py: `a_read_404_from_another_epoch_changes_nothing` |
| `read-404-final` | `feed_model.py` | killed | check-feed-contract.py: `a_link_to_a_node_a_read_found_gone_is_kept`, `a_read_404_the_feed_never_explains_is_read_again` |
| `read-404-not-lifted-by-page` | `feed_model.py` | killed | check-feed-contract.py: `a_page_showing_a_read_404_node_alive_lifts_it` |
| `fingerprint-unchecked-on-page` | `feed_model.py` | killed | check-feed-contract.py: `T3_one_revision_with_two_updated_proves_a_rollback`, `a_head_a_read_made_is_held_to_its_fingerprint` |
| `own-revision-by-another-unchecked` | `feed_model.py` | killed | check-feed-contract.py: `a_revision_our_write_made_made_by_another_proves_a_rollback` |
| `own-request-elsewhere-unchecked` | `feed_model.py` | killed | check-feed-contract.py: `our_request_on_another_revision_proves_a_rollback` |
| `unanswered-request-judged` | `feed_model.py` | killed | check-feed-contract.py: `a_landing_retires_only_its_own_request`, `a_page_carrying_an_unanswered_request_tells_its_landing` |
| `link-row-judged-as-maker` | `feed_model.py` | killed | check-feed-contract.py: `a_link_row_at_our_revision_proves_nothing`, `an_unknown_op_at_our_revision_proves_nothing` |
| `unknown-op-judged-as-maker` | `feed_model.py` | killed | check-feed-contract.py: `an_unknown_op_at_our_revision_proves_nothing` |
| `latest-below-seq-unchecked` | `feed_model.py` | killed | check-feed-contract.py: `latest_below_our_seq_proves_a_rollback` |
| `read-floor-unchecked` | `feed_model.py` | killed | check-feed-contract.py: `a_node_read_below_its_floor_proves_a_rollback` |
| `read-floor-off-by-one` | `feed_model.py` | killed | check-feed-contract.py: `a_node_read_below_its_floor_proves_a_rollback` |
| `read-fingerprint-unchecked` | `feed_model.py` | killed | check-feed-contract.py: `a_node_read_with_two_updated_proves_a_rollback` |
| `answer-fingerprint-unchecked` | `feed_model.py` | killed | check-feed-contract.py: `an_applied_answer_with_two_updated_proves_a_rollback` |
| `landing-not-recognised` | `feed_model.py` | killed | check-feed-contract.py: `a_landing_retires_only_its_own_request`, `a_link_row_carrying_our_request_is_its_landing`, `a_page_carrying_an_unanswered_request_tells_its_landing` and 5 more |
| `landing-kept-provisional` | `feed_model.py` | killed | check-feed-contract.py: `a_landing_retires_only_its_own_request`, `a_link_row_carrying_our_request_is_its_landing`, `a_page_carrying_our_request_confirms_its_landing` and 4 more |
| `unconfirmed-landing-ignored` | `feed_model.py` | killed | check-feed-contract.py: `a_caught_up_page_asked_after_the_answer_without_the_row_proves_a_rollback` |
| `unconfirmed-landing-judged-by-any-page` | `feed_model.py` | killed | check-feed-contract.py: `a_caught_up_page_asked_before_the_answer_proves_nothing`, `a_page_judges_only_the_landings_answered_before_it` |
| `unconfirmed-landing-judged-before-caught-up` | `feed_model.py` | killed | check-feed-contract.py: `a_page_not_caught_up_proves_nothing_yet`, `a_page_not_caught_up_keeps_a_read_404` |
| `old-answer-provisional` | `feed_model.py` | killed | check-feed-contract.py: `an_answer_from_before_a_rebuild_is_settled_again` |
| `answer-asks-no-poll` | `feed_model.py` | killed | check-feed-contract.py: `an_applied_answer_asks_for_a_poll` |
| `apply-before-landing-carried` | `feed_model.py` | killed | check-feed-contract.py: `a_target_waits_until_a_page_carries_our_landing` |
| `apply-while-settling` | `feed_model.py` | killed | check-feed-contract.py: `a_target_waits_while_its_node_is_settled_or_gone` |
| `apply-on-a-gone-node` | `feed_model.py` | killed | check-feed-contract.py: `a_target_waits_while_its_node_is_settled_or_gone` |
| `provisional-counts-unanswered` | `feed_model.py` | killed | check-feed-contract.py: `drained_needs_every_obligation_clear`, `an_answer_from_before_a_rebuild_is_settled_again` |
| `link-answer-provisional` | `feed_model.py` | killed | check-feed-contract.py: `a_link_answer_retires_or_waits_never_lands` |
| `link-200-kept` | `feed_model.py` | killed | check-feed-contract.py: `a_link_answer_retires_or_waits_never_lands` |
| `link-201-retired` | `feed_model.py` | killed | check-feed-contract.py: `a_link_answer_retires_or_waits_never_lands` |
| `no-echo-provisional` | `feed_model.py` | killed | check-feed-contract.py: `without_the_echo_no_landing_is_provisional` |
| `freeze-duplicates` | `feed_model.py` | killed | check-feed-contract.py: `freeze_records_once_and_forget_drops` |
| `forget-keeps` | `feed_model.py` | killed | check-feed-contract.py: `a_link_answer_retires_or_waits_never_lands`, `freeze_records_once_and_forget_drops`, `without_the_echo_no_landing_is_provisional` and 1 more |
| `rebuild-keeps-epoch` | `feed_model.py` | killed | check-feed-contract.py: `an_answer_from_before_a_rebuild_is_settled_again`, `T4_after_a_rebuild_an_old_epoch_read_is_ignored`, `a_rebuild_drops_the_cache_and_keeps_our_requests` and 2 more |
| `rebuild-keeps-cursor` | `feed_model.py` | killed | check-feed-contract.py: `a_rebuild_drops_the_cache_and_keeps_our_requests`, `after_a_rebuild_a_node_purged_before_can_come_back`, `a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due` |
| `rebuild-keeps-answers` | `feed_model.py` | killed | check-feed-contract.py: `a_rebuild_drops_the_cache_and_keeps_our_requests` |
| `rebuild-forgets-requests` | `feed_model.py` | killed | check-feed-contract.py: `an_answer_from_before_a_rebuild_is_settled_again`, `a_purge_keeps_our_requests_on_the_node`, `a_rebuild_drops_the_cache_and_keeps_our_requests` |
| `rebuild-settles-nothing` | `feed_model.py` | killed | check-feed-contract.py: `a_rebuild_drops_the_cache_and_keeps_our_requests`, `a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due`, `a_rebuild_takes_the_new_mark_and_leaves_the_old` |
| `settled-keeps` | `feed_model.py` | killed | check-feed-contract.py: `settled_leaves_the_settle_set`, `a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due` |
| `scan-restarts-midway` | `feed_model.py` | killed | check-feed-contract.py: `a_scan_starts_from_latest_read_before_it` |
| `listing-epoch-unchecked` | `feed_model.py` | killed | check-feed-contract.py: `a_listing_never_brings_back_or_moves_back` |
| `listing-brings-back-the-purged` | `feed_model.py` | killed | check-feed-contract.py: `a_listing_never_brings_back_or_moves_back` |
| `listing-regresses-head` | `feed_model.py` | killed | check-feed-contract.py: `a_listing_never_brings_back_or_moves_back` |
| `listing-owes-no-links` | `feed_model.py` | killed | check-feed-contract.py: `every_listed_node_owes_its_body_and_links` |
| `listing-fingerprint-unchecked` | `feed_model.py` | killed | check-feed-contract.py: `a_listed_node_with_two_updated_proves_a_rollback` |
| `drained-ignores-caught-up` | `feed_model.py` | killed | check-feed-contract.py: `drained_needs_every_obligation_clear` |
| `drained-ignores-bodies` | `feed_model.py` | killed | check-feed-contract.py: `drained_needs_every_obligation_clear` |
| `drained-ignores-links` | `feed_model.py` | killed | check-feed-contract.py: `drained_needs_every_obligation_clear` |
| `drained-ignores-reads` | `feed_model.py` | killed | check-feed-contract.py: `drained_needs_every_obligation_clear` |
| `drained-ignores-settle` | `feed_model.py` | killed | check-feed-contract.py: `drained_needs_every_obligation_clear` |
| `drained-ignores-landings` | `feed_model.py` | killed | check-feed-contract.py: `drained_needs_every_obligation_clear` |
| `settle-fingerprint-ignored` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_matching_fingerprint_confirms_with_no_read` |
| `settle-head-holding-the-save-merged` | `feed_model.py` | killed | check-feed-contract.py: `settle_our_base_write_lost_reviews`, `settle_the_head_holding_the_save_adopts` |
| `settle-no-dead` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_node_not_in_this_lineage_is_dead` |
| `settle-fingerprint-ignores-updated` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_held_request_not_found_on_another_node_is_lost_to_the_restore`, `settle_a_frozen_request_the_head_is_not_past_reviews`, `settle_nothing_local_adopts` and 2 more |
| `settle-assumes-unknown` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_held_request_asks_the_lookup_first`, `settle_asks_again_once_the_head_moved_past_its_lookup`, `settle_asks_the_lookup_for_each_request_after_the_read` and 1 more |
| `settle-asks-once` | `feed_model.py` | killed | check-feed-contract.py: `settle_asks_again_once_the_head_moved_past_its_lookup` |
| `settle-kept-not-asked` | `feed_model.py` | killed | check-feed-contract.py: `settle_looks_up_every_kept_request_and_lands_the_newest` |
| `settle-landings-ignored` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_held_request_found_is_landed`, `settle_asks_again_once_the_head_moved_past_its_lookup`, `settle_looks_up_every_kept_request_and_lands_the_newest` and 2 more |
| `settle-oldest-landing` | `feed_model.py` | killed | check-feed-contract.py: `settle_looks_up_every_kept_request_and_lands_the_newest` |
| `settle-own-base-found-ignored` | `feed_model.py` | killed | check-feed-contract.py: `settle_our_base_write_found_confirms` |
| `settle-place-ignored` | `feed_model.py` | killed | check-feed-contract.py: `settle_the_same_revision_in_another_place_is_not_confirmed` |
| `settle-place-needs-no-proof` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_changed_field_nothing_proves_reviews` |
| `settle-same-revision-content-ignored` | `feed_model.py` | killed | check-feed-contract.py: `settle_the_same_revision_with_the_base_content_confirms` |
| `settle-frozen-never-retired` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_frozen_request_the_head_is_past_is_retired` |
| `settle-frozen-retired-at-its-revision` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_held_request_not_found_on_another_node_is_lost_to_the_restore`, `settle_a_frozen_request_the_head_is_not_past_reviews`, `settle_the_same_revision_in_another_place_is_not_confirmed` |
| `settle-adopt-over-frozen` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_frozen_request_above_the_head_reviews_though_the_head_holds_the_save` |
| `settle-lost-own-base-adopted` | `feed_model.py` | killed | check-feed-contract.py: `settle_our_base_write_lost_reviews` |
| `settle-frozen-may-apply-merged` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_held_request_not_found_on_another_node_is_lost_to_the_restore`, `settle_a_frozen_request_above_the_head_reviews_though_the_head_holds_the_save`, `settle_a_frozen_request_the_head_is_not_past_reviews` and 1 more |
| `settle-nothing-local-reviews` | `feed_model.py` | killed | check-feed-contract.py: `settle_nothing_local_adopts` |
| `settle-unchanged-field-needs-proof` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_field_the_save_did_not_change_needs_no_proof` |
| `settle-remote-unchanged-not-proof` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_field_the_save_did_not_change_needs_no_proof`, `settle_a_frozen_request_the_head_is_past_is_retired`, `settle_the_same_revision_in_another_place_is_not_confirmed` |
| `settle-unchanged-tags-need-proof` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_field_the_save_did_not_change_needs_no_proof`, `settle_a_frozen_request_the_head_is_past_is_retired` |
| `settle-copy-proves-nothing` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_held_request_not_found_on_another_node_is_lost_to_the_restore`, `settle_a_changed_field_proven_by_the_copy_merges` |
| `settle-copy-tags-of-a-metadata-revision` | `feed_model.py` | killed | check-feed-contract.py: `settle_tags_of_a_metadata_revision_are_proven_by_the_head` |
| `settle-copy-of-the-base-revision` | `feed_model.py` | killed | check-feed-contract.py: `settle_reads_the_copy_of_the_base_body_revision` |
| `settle-unknown-snapshot-reads` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_changed_field_nothing_proves_reviews` |
| `shell-floor-after-a-412-is-the-base` | `check-feed.py` | killed | check-feed.py: `(assertion)` |
| `shell-read-floor-ignored` | `check-feed.py` | killed | check-feed.py: `(assertion)` |
| `shell-page-asked-with-no-landings` | `check-feed.py` | killed | check-feed.py: `(assertion)` |
| `shell-no-poll-for-a-landing` | `check-feed.py` | killed | check-feed.py: `(assertion)` |
| `shell-dead-not-settled` | `check-feed.py` | killed | check-feed.py: `(assertion)` |
| `shell-dead-retires-ids` | `check-feed.py` | killed | check-feed.py: `(assertion)` |
| `shell-lookup-head-not-recorded` | `check-feed.py` | killed | check-feed-contract.py: `a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due` |
| `shell-answer-place-from-what-was-sent` | `check-feed.py` | killed | check-feed.py: `(assertion)` |
| `first-meet-update-owes-nothing` | `feed_model.py` | killed | check-feed-contract.py: `a_node_first_met_by_another_op_owes_its_links` |
| `link-to-read-tombed-target-dropped` | `feed_model.py` | killed | check-feed-contract.py: `a_link_to_a_node_a_read_found_gone_is_kept` |
| `settle-same-content-any-revision` | `feed_model.py` | killed | check-feed-contract.py: `settle_our_base_write_lost_reviews` |
| `answer-fingerprint-with-unknown-updated` | `feed_model.py` | killed | check-feed-contract.py: `an_applied_answer_with_two_updated_proves_a_rollback` |
| `read-tomb-lifted-by-any-page` | `feed_model.py` | killed | check-feed-contract.py: `a_page_not_caught_up_keeps_a_read_404` |
| `own-landing-only-for-revision-ops` | `feed_model.py` | killed | check-feed-contract.py: `a_link_row_carrying_our_request_is_its_landing` |
| `own-row-skips-the-head` | `feed_model.py` | killed | check-feed-contract.py: `a_row_carrying_our_request_updates_the_head` |
| `target-waits-on-unanswered-requests` | `feed_model.py` | killed | check-feed-contract.py: `an_unanswered_request_does_not_hold_the_target` |
| `settle-landed-at-head-revision` | `feed_model.py` | killed | check-feed-contract.py: `settle_looks_up_every_kept_request_and_lands_the_newest`, `settle_our_frozen_request_found_is_landed` |
| `links-answer-clears-every-touched` | `feed_model.py` | killed | check-feed-contract.py: `one_sources_answer_keeps_the_other_sources_touched_edges` |
| `fingerprint-skipped-for-unknown-snapshot` | `feed_model.py` | killed | check-feed-contract.py: `a_head_a_read_made_is_held_to_its_fingerprint` |
| `node-gone-demotes-feed-tomb` | `feed_model.py` | killed | check-feed-contract.py: `a_read_404_never_demotes_a_feed_tombstone` |
| `landing-retires-every-request-on-the-node` | `feed_model.py` | killed | check-feed-contract.py: `a_landing_retires_only_its_own_request` |
| `landing-confirmed-by-a-row-at-its-revision` | `feed_model.py` | killed | check-feed-contract.py: `a_link_row_at_our_revision_proves_nothing` |
| `since-judges-every-landing` | `feed_model.py` | killed | check-feed-contract.py: `a_page_judges_only_the_landings_answered_before_it` |
| `no-fingerprint` | `feed_model.py` | killed | check-feed.py: `(assertion)` (run against check-feed.py alone) |
| `global-links-fence` | `feed_model.py` | killed | check-feed.py: `(assertion)` (run against check-feed.py alone) |
| `no-page-fingerprint` | `feed_model.py` | killed | check-feed.py: `(assertion)` (run against check-feed.py alone) |
| `m1r2-mark-ignored` | `feed_model.py` | killed | check-feed-contract.py: `a_late_answer_after_the_first_mark_does_not_wedge`, `a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due`, `another_mark_is_a_restore_only_if_the_syncs_read_shows_it` and 1 more |
| `m1r2-wrong-mark-answer-settles` | `feed_model.py` | killed | check-feed-contract.py: `a_mark_synced_away_from_is_dropped` |
| `m1r2-rebuild-keeps-no-old-mark` | `feed_model.py` | killed | check-feed-contract.py: `a_rebuild_takes_the_new_mark_and_leaves_the_old` |
| `m1r2-no-mark-held-as-covered` | `feed_model.py` | killed | check-feed-contract.py: `held_back_are_the_requests_sent_with_a_mark_left` |
| `m1r2-hold-skipped-lookup-skipped` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_held_request_asks_the_lookup_first` |
| `m1r2-held-unknown-not-final` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_held_request_not_found_on_another_node_is_lost_to_the_restore` |
| `m1r2-resend-without-comparing` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_held_request_not_found_on_another_node_is_lost_to_the_restore` |
| `m1r2-resend-on-revision-only` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_held_request_not_found_on_another_node_is_lost_to_the_restore` |
| `m1r2-server-ignores-the-mark` | `check-feed.py` | killed | check-feed-contract.py: `a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due`, `a_proxy_that_strips_every_mark_stalls_the_sync_rather_than_restart_without_end` |
| `m1r2-no-mark-is-a-restore` | `feed_model.py` | killed | check-feed-contract.py: `an_answer_with_no_mark_is_taken_as_before` |
| `m1r2-first-mark-kept-from-the-answer` | `feed_model.py` | killed | check-feed-contract.py: `the_first_mark_is_confirmed_by_the_syncs_read` |
| `m1r2-late-mark-taken-as-a-restore` | `feed_model.py` | killed | check-feed-contract.py: `a_late_answer_after_the_first_mark_does_not_wedge`, `another_mark_is_a_restore_only_if_the_syncs_read_shows_it` |
| `m1r2-sync-read-never-sent` | `check-feed.py` | killed | check-feed-contract.py: `a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due`, `a_proxy_that_strips_every_mark_stalls_the_sync_rather_than_restart_without_end` |
| `m1r3-seen-mark-takes-while-syncing` | `feed_model.py` | killed | check-feed-contract.py: `a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due` |
| `m1r3-stripped-restored-ignored` | `feed_model.py` | killed | check-feed-contract.py: `a_proxy_that_strips_every_mark_stalls_the_sync_rather_than_restart_without_end`, `a_restored_refusal_with_no_mark_brings_a_sync` |
| `m1r3-stripped-restored-of-an-older-mark-syncs` | `feed_model.py` | killed | check-feed-contract.py: `a_restored_refusal_with_no_mark_brings_a_sync` |
| `m1r3-sync-never-stalls` | `feed_model.py` | killed | check-feed-contract.py: `a_proxy_that_strips_every_mark_stalls_the_sync_rather_than_restart_without_end`, `a_sync_whose_read_shows_no_mark_stalls_after_its_budget` |
| `m1r3-resume-keeps-the-count` | `feed_model.py` | killed | check-feed-contract.py: `a_sync_whose_read_shows_no_mark_stalls_after_its_budget` |
| `m1r3-leave-keeps-the-mark-now` | `feed_model.py` | killed | check-feed-contract.py: `a_late_answer_after_the_first_mark_does_not_wedge`, `a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due`, `a_sync_whose_read_shows_no_mark_stalls_after_its_budget` and 2 more |
| `m1r3-strip-stall-never-ends-the-drain` | `check-feed.py` | killed | check-feed-contract.py: `a_proxy_that_strips_every_mark_stalls_the_sync_rather_than_restart_without_end` |
| `m1r2-seen-mark-takes-now` | `feed_model.py` | killed | check-feed-contract.py: `marks_are_judged_from_the_answer_alone` |
| `m1r2-stripped-restored-ignored` | `check-feed.py` | killed | check-feed-contract.py: `a_proxy_that_strips_every_mark_stalls_the_sync_rather_than_restart_without_end`, `a_restored_refusal_with_no_mark_brings_a_sync` |
| `m1r2-held-found-called-lost` | `feed_model.py` | killed | check-feed-contract.py: `settle_a_held_request_found_is_landed` |
| `m1r2-held-request-never-resent` | `feed_model.py` | killed | check-feed-contract.py: `a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due`, `settle_a_held_request_not_found_on_another_node_is_lost_to_the_restore`, `settle_a_held_request_not_found_on_the_node_as_it_was_is_sent_again` |
| `m1r2-confirmed-keeps-the-old-mark` | `check-feed.py` | killed | check-feed-contract.py: `a_late_answer_of_the_replaced_database_is_set_aside_while_a_sync_is_due` |
| `m1r2-settle-keeps-held-kept-requests` | `check-feed.py` | killed | check-feed-contract.py: `settle_forgets_a_held_kept_request` |
