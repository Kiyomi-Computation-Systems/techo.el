# Operation queue mutation evidence

Mutants of [check-operations.py](check-operations.py), slice 0d, against the named
specifications in [check-operations-specs.py](check-operations-specs.py), the server
traces in [check-request-traces.py](check-request-traces.py), and the explorations.
Each is a plain mistake in one rule of [operations.md](operations.md).

100 mutants: 100 killed, 0 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `check-operations-specs.py` 109 tests; `check-request-traces.py` passes; `check-operations.py` passes.

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `dep-parent-create-not-awaited` | `check-operations.py` | killed | check-operations-specs.py: `a_move_waiting_on_its_parent_lets_a_replace_pass`, `a_move_waiting_on_its_parent_lets_a_task_command_pass`, `a_waiting_create_holds_every_later_step_of_its_node` and 4 more |
| `dep-trashed-parent-ok` | `check-operations.py` | killed | check-operations-specs.py: `a_child_of_a_trashed_parent_waits_and_names_it`, `the_folder_purge_waits_while_the_folder_parent_is_trashed` |
| `dep-our-trash-in-flight-ignored` | `check-operations.py` | killed | check-operations-specs.py: `a_child_waits_while_our_trash_of_its_parent_is_queued_or_out` |
| `dep-trash-does-not-wait-for-a-child` | `check-operations.py` | killed | check-operations-specs.py: `a_folder_trash_waits_for_our_create_into_it` |
| `dep-move-ignores-its-parent` | `check-operations.py` | killed | check-operations-specs.py: `a_move_waiting_on_its_parent_lets_a_replace_pass`, `a_move_waiting_on_its_parent_lets_a_task_command_pass`, `nothing_else_passes_a_waiting_move` |
| `dep-children-ignore-their-target` | `check-operations.py` | killed | check-operations-specs.py: `the_folder_purge_waits_while_the_folder_parent_is_trashed` |
| `dep-promotion-waits-for-the-record-only` | `check-operations.py` | killed | check-operations-specs.py: `d9_a_refused_task_create_keeps_the_note_unsent`, `promotion_sends_the_note_once_the_task_exists` |
| `dep-promotion-not-recorded` | `check-operations.py` | killed | check-operations-specs.py: `d9_a_refused_task_create_keeps_the_note_unsent`, `promotion_sends_the_note_once_the_task_exists` |
| `dep-link-waits-for-its-source-only` | `check-operations.py` | killed | check-operations-specs.py: `a_link_waits_for_both_ends` |
| `overtaking-widened-to-lifecycle` | `check-operations.py` | killed | check-operations-specs.py: `nothing_else_passes_a_waiting_move` |
| `overtaking-by-any-waiting-step` | `check-operations.py` | killed | check-operations-specs.py: `a_waiting_create_holds_every_later_step_of_its_node` |
| `waiting-step-blocks-nothing` | `check-operations.py` | killed | check-operations-specs.py: `nothing_else_passes_a_waiting_move` |
| `held-ignored` | `check-operations.py` | killed | check-operations-specs.py: `a_purge_does_not_pass_a_held_step_with_its_own_loop_ahead`, `t1_a_folder_purge_on_a_trashed_folder_untrashes_first_and_its_held_save_goes_in_order`, `t1_a_peer_trash_under_a_queued_save_then_a_folder_purge` and 3 more |
| `held-blocks-its-untrash` | `check-operations.py` | killed | check-operations-specs.py: `t1_a_folder_purge_on_a_trashed_folder_untrashes_first_and_its_held_save_goes_in_order`, `t1_a_peer_trash_under_a_queued_save_then_a_folder_purge`, `a_step_on_a_trashed_base_is_held_and_untrash_releases_it` and 1 more |
| `slot-jumps-the-queue` | `check-operations.py` | killed | check-operations-specs.py: `archived_base_still_takes_writes`, `the_slot_takes_its_place_when_the_difference_appears` |
| `slot-stays-when-the-save-is-the-base` | `check-operations.py` | killed | check-operations-specs.py: `the_slot_leaves_when_the_save_is_the_base_again` |
| `precheck-move-after-trash` | `check-operations.py` | killed | check-operations-specs.py: `precheck_refuses_a_move_after_a_queued_trash` |
| `precheck-status-ignored` | `check-operations.py` | killed | check-operations-specs.py: `precheck_refuses_a_command_on_a_non_task_or_one_its_status_forbids` |
| `self-link-allowed` | `check-operations.py` | killed | check-operations-specs.py: `related_is_born_at_the_save_and_a_self_link_is_refused` |
| `journal-holds-any-kind` | `check-operations.py` | killed | check-operations-specs.py: `create_kinds_and_their_parents`, `precheck_refuses_a_parent_that_cannot_hold_the_kind` |
| `timeout-never-resends` | `check-operations.py` | killed | check-operations-specs.py: `a_lost_move_children_answer_still_re_checks_the_child`, `b1_the_child_never_waits_while_its_parent_can_be_created` |
| `precheck-no-loop` | `check-operations.py` | killed | check-operations-specs.py: `precheck_refuses_a_loop_in_the_projected_tree` |
| `precheck-kind-ignored` | `check-operations.py` | killed | check-operations-specs.py: `precheck_refuses_a_parent_that_cannot_hold_the_kind` |
| `precheck-after-purge` | `check-operations.py` | killed | check-operations-specs.py: `nothing_is_queued_after_a_purge` |
| `refused-step-not-blocking` | `check-operations.py` | killed | check-operations-specs.py: `refusal_gives_its_id_up_and_sends_nothing_on_its_own`, `a_given_up_carrier_learnt_by_rule_9_owes_the_sweep`, `t3_an_offline_create_with_the_old_tag_lands_after_the_loop_and_a_sweep_is_sent` and 12 more |
| `budget-never-stalls` | `check-operations.py` | killed | check-operations-specs.py: `budget_stalls_and_resume_sends_the_same_request` |
| `applied-201-not-taken` | `check-operations.py` | killed | check-operations-specs.py: `a_task_made_done`, `create_201_is_the_base`, `t3_an_offline_create_with_the_old_tag_lands_after_the_loop_and_a_sweep_is_sent` and 18 more |
| `command-answer-keeps-the-old-revision` | `check-operations.py` | killed | check-operations-specs.py: `archived_base_still_takes_writes`, `move_200_takes_parent_and_revision`, `replay_at_its_revision_adopts` and 11 more |
| `replace-answer-patches-the-old-base` | `check-operations.py` | killed | check-operations-specs.py: `replace_200_base_is_the_answer_and_the_slot_leaves`, `task_command_200_takes_status_and_keeps_prose`, `t1_a_folder_purge_on_a_trashed_folder_untrashes_first_and_its_held_save_goes_in_order` and 3 more |
| `base-takes-the-latest-save` | `check-operations.py` | killed | check-operations-specs.py: `a_refused_create_is_watched_and_a_late_201_trashes_it`, `a_watched_create_asks_the_lookup_and_unknown_is_not_final`, `t3_cancelling_an_unresolved_create_with_its_201_on_the_wire_trashes_it` and 2 more |
| `task-create-forgets-its-status` | `check-operations.py` | killed | check-operations-specs.py: `a_task_made_done` |
| `purge-204-dead` | `check-operations.py` | killed | check-operations-specs.py: `purge_204_ends_purged`, `a_delete_refused_has_children_runs_the_loop_again`, `t1_a_folder_purge_on_a_trashed_folder_untrashes_first_and_its_held_save_goes_in_order` and 3 more |
| `gone-always-purged` | `check-operations.py` | killed | check-operations-specs.py: `a_replace_404_is_dead`, `a_waiter_on_a_parent_purged_elsewhere_is_orphaned`, `purged_elsewhere_is_dead` |
| `replay-at-r-recovers` | `check-operations.py` | killed | check-operations-specs.py: `replay_at_its_revision_adopts` |
| `refusal-not-given-up` | `check-operations.py` | killed | check-operations-specs.py: `a_late_200_while_the_retry_is_out_is_marked_and_rule_9_uses_it`, `refusal_gives_its_id_up_and_sends_nothing_on_its_own`, `a_given_up_carrier_learnt_by_rule_9_owes_the_sweep` and 10 more |
| `given-up-kept-past-the-base` | `check-operations.py` | killed | check-operations-specs.py: `a_cancelled_move_with_a_given_up_id_takes_its_late_landing`, `a_late_landing_of_a_cancelled_step_leaves_another_refusal_standing`, `a_delete_refused_has_children_runs_the_loop_again` and 2 more |
| `late-answer-ignored` | `check-operations.py` | killed | check-operations-specs.py: `a_late_200_while_the_retry_is_out_is_marked_and_rule_9_uses_it`, `t3_an_offline_create_with_the_old_tag_lands_after_the_loop_and_a_sweep_is_sent`, `t3_the_carrier_answer_after_the_loop_finished_owes_the_sweep` and 5 more |
| `late-landing-leaves-the-refused-step` | `check-operations.py` | killed | check-operations-specs.py: `late_copy_lands_after_untrash_and_ends_the_refusal` |
| `replay-past-r-adopts-the-head` | `check-operations.py` | killed | check-operations-specs.py: `lifecycle_replay_past_its_revision_computes_its_effect`, `move_replay_past_its_revision_computes_its_effect`, `task_replay_past_its_revision_reads_the_copy` |
| `move-replay-reads-a-copy` | `check-operations.py` | killed | check-operations-specs.py: `move_replay_past_its_revision_computes_its_effect` |
| `task-replay-computes` | `check-operations.py` | killed | check-operations-specs.py: `task_replay_past_its_revision_reads_the_copy` |
| `purge-404-dead` | `check-operations.py` | killed | check-operations-specs.py: `purge_404_when_a_peer_purged_first_ends_purged_not_dead`, `purge_replay_of_a_purged_node_ends_purged`, `purged_elsewhere_with_our_purge_queued_is_purged` and 1 more |
| `replay-of-purged-node-dead` | `check-operations.py` | killed | check-operations-specs.py: `purge_replay_of_a_purged_node_ends_purged` |
| `create-412-skips-rule-9` | `check-operations.py` | killed | check-operations-specs.py: `a_given_up_carrier_learnt_by_rule_9_owes_the_sweep` |
| `late-landing-frees-another-refusal` | `check-operations.py` | killed | check-operations-specs.py: `a_late_landing_of_a_cancelled_step_leaves_another_refusal_standing` |
| `rule-9-skipped` | `check-operations.py` | killed | check-operations-specs.py: `a_late_200_while_the_retry_is_out_is_marked_and_rule_9_uses_it`, `rule_9_asks_the_lookup_after_the_head_read`, `rule_9_unknown_request_is_never_after_the_head_read` |
| `rule-9-landed-mark-ignored` | `check-operations.py` | killed | check-operations-specs.py: `a_late_200_while_the_retry_is_out_is_marked_and_rule_9_uses_it` |
| `request-id-reused-not-stopped` | `check-operations.py` | killed | check-operations-specs.py: `request_id_reused_stops` |
| `rebase-satisfied-steps-kept` | `check-operations.py` | killed | check-operations-specs.py: `remote_equal_to_local_drops_the_satisfied_steps` |
| `rebase-unchanged-remote-drops-steps` | `check-operations.py` | killed | check-operations-specs.py: `echoed_412_is_final_and_rebases`, `rule_9_unknown_request_is_never_after_the_head_read`, `a_head_adopted_from_another_client_gives_no_intents` and 1 more |
| `rebase-conflict-drops-steps` | `check-operations.py` | killed | check-operations-specs.py: `a_parent_changed_on_both_sides_reviews`, `both_changed_reviews_with_the_field_as_reason` |
| `rebase-keeps-the-old-parent` | `check-operations.py` | killed | check-operations-specs.py: `a_delete_refused_has_children_runs_the_loop_again`, `a_lost_move_children_answer_still_re_checks_the_child`, `t1_a_folder_purge_on_a_trashed_folder_untrashes_first_and_its_held_save_goes_in_order` and 4 more |
| `rebase-prose-conflict-keeps-ours` | `check-operations.py` | killed | check-operations-specs.py: `a_prose_conflict_reviews` |
| `rebase-content-takes-the-head` | `check-operations.py` | killed | check-operations-specs.py: `t1_a_peer_trash_under_a_queued_save_then_a_folder_purge`, `a_step_on_a_trashed_base_is_held_and_untrash_releases_it`, `a_field_with_no_step_adopts_the_head` and 1 more |
| `purged-elsewhere-dead-with-our-purge` | `check-operations.py` | killed | check-operations-specs.py: `purged_elsewhere_with_our_purge_queued_is_purged` |
| `purge-before-the-loop-ends` | `check-operations.py` | killed | check-operations-specs.py: `a_delete_refused_has_children_runs_the_loop_again`, `t1_a_folder_purge_on_a_trashed_folder_untrashes_first_and_its_held_save_goes_in_order`, `t1_a_peer_trash_under_a_queued_save_then_a_folder_purge` and 2 more |
| `has-children-ignored` | `check-operations.py` | killed | check-operations-specs.py: `a_lost_move_children_answer_still_re_checks_the_child`, `the_folder_purge_reviews_has_children_when_a_trashed_child_is_left` |
| `children-not-re-checked` | `check-operations.py` | killed | check-operations-specs.py: `a_delete_refused_has_children_runs_the_loop_again`, `a_lost_move_children_answer_still_re_checks_the_child`, `t1_a_folder_purge_on_a_trashed_folder_untrashes_first_and_its_held_save_goes_in_order` and 3 more |
| `folder-purge-without-the-loop` | `check-operations.py` | killed | check-operations-specs.py: `a_delete_refused_has_children_runs_the_loop_again`, `a_lost_move_children_answer_still_re_checks_the_child`, `cancelling_a_refused_folder_loop_drops_the_rest_of_its_purge` and 6 more |
| `cancel-never-left-is-watched` | `check-operations.py` | killed | check-operations-specs.py: `a_create_that_never_left_is_dropped_with_nothing_owed`, `t3_cancelling_an_unresolved_create_with_its_201_on_the_wire_trashes_it` |
| `cancel-drops-a-refused-create` | `check-operations.py` | killed | check-operations-specs.py: `a_refused_create_is_watched_and_a_late_201_trashes_it`, `a_watched_create_asks_the_lookup_and_unknown_is_not_final`, `a_watched_create_with_nothing_landed_stays_watched` |
| `cancel-forgets-the-trash` | `check-operations.py` | killed | check-operations-specs.py: `a_create_with_a_copy_out_runs_to_its_answer_then_trashes`, `a_refused_create_is_watched_and_a_late_201_trashes_it`, `a_watched_create_asks_the_lookup_and_unknown_is_not_final` and 2 more |
| `cancel-ignores-dependants` | `check-operations.py` | killed | check-operations-specs.py: `a_create_others_depend_on_cannot_be_cancelled` |
| `watch-takes-unknown-as-final` | `check-operations.py` | killed | check-operations-specs.py: `a_watched_create_asks_the_lookup_and_unknown_is_not_final` |
| `orphan-not-marked` | `check-operations.py` | killed | check-operations-specs.py: `cancelling_a_settled_create_orphans_a_child_still_waiting` |
| `link-opposite-frozen-early` | `check-operations.py` | killed | check-operations-specs.py: `the_opposite_request_waits_for_the_answer` |
| `intents-born-from-an-adopted-head` | `check-operations.py` | killed | check-operations-specs.py: `a_head_adopted_from_another_client_gives_no_intents` |
| `intents-never-born` | `check-operations.py` | killed | check-operations-specs.py: `a_replace_that_drops_a_link_queues_the_unlink`, `a_link_waits_for_both_ends`, `promotion_sends_the_note_once_the_task_exists` and 1 more |
| `link-put-404-present` | `check-operations.py` | killed | check-operations-specs.py: `a_link_404_makes_the_edge_moot` |
| `link-wrong-state-not-held` | `check-operations.py` | killed | check-operations-specs.py: `a_link_refused_wrong_state_is_held_until_an_end_changes`, `a_link_to_a_trashed_end_is_held_or_present_whichever_is_judged_first` |
| `link-held-sent-to-a-trashed-end` | `check-operations.py` | killed | check-operations-specs.py: `a_new_link_to_a_trashed_base_is_held` |
| `unlink-404-not-absent` | `check-operations.py` | killed | check-operations-specs.py: `a_link_already_there_is_present_and_an_unlink_404_is_absent`, `a_replace_that_drops_a_link_queues_the_unlink` |
| `sweep-not-owed-after-the-loop` | `check-operations.py` | killed | check-operations-specs.py: `a_given_up_carrier_learnt_by_rule_9_owes_the_sweep`, `t3_the_carrier_answer_after_the_loop_finished_owes_the_sweep` |
| `sweep-not-owed-during-a-call` | `check-operations.py` | killed | check-operations-specs.py: `t3_an_offline_create_with_the_old_tag_lands_after_the_loop_and_a_sweep_is_sent` |
| `given-up-carrier-not-marked` | `check-operations.py` | killed | check-operations-specs.py: `a_given_up_carrier_learnt_by_rule_9_owes_the_sweep`, `t3_the_carrier_answer_after_the_loop_finished_owes_the_sweep` |
| `loop-waits-for-later-steps` | `check-operations.py` | killed | check-operations-specs.py: `steps_queued_after_the_command_do_not_wait` |
| `loop-waits-for-nothing` | `check-operations.py` | killed | check-operations-specs.py: `the_loop_waits_for_a_step_queued_before_it_that_can_move` |
| `loop-waits-for-a-refused-step` | `check-operations.py` | killed | check-operations-specs.py: `a_given_up_carrier_learnt_by_rule_9_owes_the_sweep`, `t3_an_offline_create_with_the_old_tag_lands_after_the_loop_and_a_sweep_is_sent`, `t3_the_carrier_answer_after_the_loop_finished_owes_the_sweep` and 1 more |
| `sweep-owed-forgotten` | `check-operations.py` | killed | check-operations-specs.py: `t3_an_offline_create_with_the_old_tag_lands_after_the_loop_and_a_sweep_is_sent`, `t3_the_carrier_answer_after_the_loop_finished_owes_the_sweep` |
| `settled-review-not-re-checked` | `check-operations.py` | killed | check-operations-specs.py: `t3_cancelling_a_settled_create_rechecks_then_trashes_it`, `a_settled_review_is_re_checked_with_no_user_event`, `the_re_check_decides_on_the_learnt_true_base` |
| `late-answer-leaves-the-review-unresolved` | `check-operations.py` | killed | check-operations-specs.py: `t3_cancelling_a_settled_create_rechecks_then_trashes_it`, `a_settled_review_is_re_checked_with_no_user_event`, `the_re_check_decides_on_the_learnt_true_base` |
| `resolution-leaves-the-create-unanswered` | `check-operations.py` | killed | check-operations-specs.py: `j_a_child_waiting_on_a_parent_in_review_is_done_after_the_resolution` |
| `server-replays-a-link-by-revision` | `check-operations.py` | killed | check-request-traces.py: `(assertion)` |
| `server-move-ignores-a-trashed-parent` | `check-operations.py` | killed | check-operations-specs.py: `refusal_gives_its_id_up_and_sends_nothing_on_its_own`, `a_given_up_carrier_learnt_by_rule_9_owes_the_sweep`, `t3_an_offline_create_with_the_old_tag_lands_after_the_loop_and_a_sweep_is_sent` and 15 more |
| `server-keeps-an-id-on-a-kept-link` | `check-operations.py` | killed | check-operations-specs.py: `a_late_copy_can_undo_a_later_request_and_its_id_is_recorded` |
| `purge-accepted-with-dependants` | `check-operations.py` | killed | check-operations-specs.py: `t2_a_folder_purge_is_refused_while_a_create_into_it_waits`, `t2_a_folder_purge_is_refused_while_a_move_into_it_waits` |
| `waiter-not-orphaned` | `check-operations.py` | killed | check-operations-specs.py: `a_waiter_on_a_parent_purged_elsewhere_is_orphaned` |
| `end-accepts-waiting-on-lost` | `check-operations.py` | killed | check-operations-specs.py: `waiting_on_a_lost_node_is_stranded_not_an_end` |
| `edge-to-a-lost-end-not-moot` | `check-operations.py` | killed | check-operations-specs.py: `an_edge_to_a_lost_end_is_moot` |
| `has-children-rests-refused` | `check-operations.py` | killed | check-operations-specs.py: `a_delete_refused_has_children_runs_the_loop_again` |
| `reloop-without-untrash` | `check-operations.py` | killed | check-operations-specs.py: `a_delete_refused_has_children_runs_the_loop_again` |
| `untrash-first-skipped` | `check-operations.py` | killed | check-operations-specs.py: `t1_a_folder_purge_on_a_trashed_folder_untrashes_first_and_its_held_save_goes_in_order`, `t1_a_peer_trash_under_a_queued_save_then_a_folder_purge`, `move_children_never_goes_to_a_trashed_folder` |
| `folder-purge-trashes-first` | `check-operations.py` | killed | check-operations-specs.py: `a_delete_refused_has_children_runs_the_loop_again`, `a_lost_move_children_answer_still_re_checks_the_child`, `cancelling_a_refused_folder_loop_drops_the_rest_of_its_purge` and 6 more |
| `purge-passes-held-with-its-loop-ahead` | `check-operations.py` | killed | check-operations-specs.py: `a_purge_does_not_pass_a_held_step_with_its_own_loop_ahead` |
| `cancel-keeps-the-compound` | `check-operations.py` | killed | check-operations-specs.py: `cancelling_a_refused_folder_loop_drops_the_rest_of_its_purge` |
| `cancel-orphaned-keeps-its-step` | `check-operations.py` | killed | check-operations-specs.py: `a_waiter_on_a_parent_purged_elsewhere_is_orphaned` |
| `unresolved-review-cancel-dropped` | `check-operations.py` | killed | check-operations-specs.py: `an_edge_to_a_lost_end_is_moot`, `t3_cancelling_an_unresolved_create_watches_it_and_orphans_its_dependant`, `t3_cancelling_an_unresolved_create_with_its_201_on_the_wire_trashes_it` |
| `identity-review-cancel-watched` | `check-operations.py` | killed | check-operations-specs.py: `cancelling_an_identity_review_drops_it` |
| `link-replay-revision-read` | `check-operations.py` | killed | check-operations-specs.py: `a_link_replay_revision_is_not_read` |
| `settled-review-cancel-dropped` | `check-operations.py` | killed | check-operations-specs.py: `t3_cancelling_a_settled_create_rechecks_then_trashes_it` |
