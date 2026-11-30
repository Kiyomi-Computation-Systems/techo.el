# Feed contract mutation evidence

Mutants of [feed_model.py](feed_model.py) against the whole named suite in
[check-feed-contract.py](check-feed-contract.py).

42 mutants: 24 killed, 18 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `check-feed-contract.py` 24 tests.

## Survivors

| Mutant | File | Left to |
|---|---|---|
| `snapshot-ge-on-page` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `snapshot-ge-on-body` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `older-body-overwrites-newer` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `purged-reappear-allowed` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `cursor-shape-unchecked` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `seq-above-latest-accepted` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `empty-page-cursor-change-accepted` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `purge-keeps-body-need` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `purge-keeps-links-need` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `refresh-reintroduces-purged-target` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `refresh-revives-purged-source` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `refresh-wrong-source-accepted` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `rebuild-keeps-purged` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `rebuild-keeps-obligations` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `caught-up-off-by-two` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `stale-need-not-cleared` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `snapshot-identity-unchecked` | `feed_model.py` | slice 0h: needs the corrected feed model |
| `first-meeting-includes-create` | `feed_model.py` | slice 0h: needs the corrected feed model |

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `never-caught-up` | `feed_model.py` | killed | check-feed-contract.py: `empty_account_finishes_with_string_cursor`, `empty_poll_keeps_the_resume_cursor`, `full_page_can_finish_without_a_target_cursor` |
| `short-page-finishes` | `feed_model.py` | killed | check-feed-contract.py: `short_page_is_not_caught_up_before_latest_seq` |
| `cursor-not-checkpointed` | `feed_model.py` | killed | check-feed-contract.py: `stale_page_after_commit_is_a_noop`, `cursor_is_not_compared_lexically`, `empty_account_finishes_with_string_cursor` and 2 more |
| `stale-page-mutates` | `feed_model.py` | killed | check-feed-contract.py: `stale_page_after_commit_is_a_noop` |
| `event-revision-guards-head` | `feed_model.py` | killed | check-feed-contract.py: `changed_head_uses_node_revision_not_event_revision` |
| `head-regresses` | `feed_model.py` | killed | check-feed-contract.py: `older_head_does_not_replace_a_newer_observation` |
| `revision-not-snapshot` | `feed_model.py` | killed | check-feed-contract.py: `tag_only_head_reuses_body_fetched_at_later_revision` |
| `snapshot-never-refreshes` | `feed_model.py` | killed | check-feed-contract.py: `new_snapshot_needs_body_even_when_event_is_old`, `older_head_does_not_replace_a_newer_observation` |
| `reverse-edge-order` | `feed_model.py` | killed | check-feed-contract.py: `equal_revision_edges_apply_in_sequence_order` |
| `unlink-ignored` | `feed_model.py` | killed | check-feed-contract.py: `equal_revision_edges_apply_in_sequence_order`, `unlink_is_not_skipped_by_held_revision` |
| `null-head-link-reapplied` | `feed_model.py` | killed | check-feed-contract.py: `null_node_on_old_link_drops_all_incident_edges` |
| `purged-target-reintroduced` | `feed_model.py` | killed | check-feed-contract.py: `known_purged_target_is_not_reintroduced_by_old_link` |
| `first-meeting-links-lost` | `feed_model.py` | killed | check-feed-contract.py: `first_noncreate_observation_requires_out_links` |
| `legacy-link-lost` | `feed_model.py` | killed | check-feed-contract.py: `legacy_null_link_requires_out_links` |
| `unknown-operation-lost` | `feed_model.py` | killed | check-feed-contract.py: `unknown_operation_refreshes_known_node_data` |
| `body-response-clears-newer-need` | `feed_model.py` | killed | check-feed-contract.py: `body_response_rechecks_latest_snapshot` |
| `late-body-revives-purge` | `feed_model.py` | killed | check-feed-contract.py: `body_arriving_after_purge_cannot_restore_remote_cache` |
| `links-wipe-other-source` | `feed_model.py` | killed | check-feed-contract.py: `links_refresh_replaces_only_its_source` |
| `links-refresh-ignores-new-page` | `feed_model.py` | killed | check-feed-contract.py: `links_refresh_cannot_overwrite_a_later_page` |
| `checkpoint-loses-obligation` | `feed_model.py` | killed | check-feed-contract.py: `full_page_can_finish_without_a_target_cursor`, `new_snapshot_needs_body_even_when_event_is_old`, `older_head_does_not_replace_a_newer_observation` and 3 more |
| `sequence-gap-accepted` | `feed_model.py` | killed | check-feed-contract.py: `sequence_gap_rejects_whole_page` |
| `rebuild-erases-local-edits` | `feed_model.py` | killed | check-feed-contract.py: `signaled_restore_rebuild_quarantines_unsent_work` |
| `null-node-drops-only-out-edges` | `feed_model.py` | killed | check-feed-contract.py: `null_node_on_old_link_drops_all_incident_edges` |
| `purge-target-edge-kept-in-page` | `feed_model.py` | killed | check-feed-contract.py: `known_purged_target_is_not_reintroduced_by_old_link` |
