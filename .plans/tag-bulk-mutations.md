# Bulk tag command mutation evidence

Mutants of the bulk tag command's model, [check-tag-bulk.py](check-tag-bulk.py), against the
named specifications in [check-tag-bulk-specs.py](check-tag-bulk-specs.py), then the model's
explorations. Slice 0g; the design is [tags.md](tags.md), "The bulk command". The blind
mutants the read-only review of slice 0g found surviving are here too, but one, left out as
equivalent: bulk-restart-forgets-the-sweep. A restart retires the live call, and the next
call, sent after every landing the client knew of, is the sweep.

41 mutants: 41 killed, 0 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `check-tag-bulk-specs.py` 33 tests; `check-tag-bulk.py` passes.

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `client-folds-the-new-name` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_crash_keeps_the_record_and_the_count`, `every_call_sends_the_frozen_names`, `issue_freezes_the_raw_names_and_rewrites_nothing` and 1 more |
| `no-rewrite-at-the-first-200` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_retry_after_the_loop_finished_carries_the_rewritten_save`, `a_retry_before_the_first_200_carries_the_name_and_is_a_carrier`, `the_first_live_200_rewrites_saves_not_requests` and 1 more |
| `rewrite-at-issue` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_400_refuses_and_nothing_more_is_sent`, `a_refused_command_rewrites_nothing`, `a_retry_before_the_first_200_carries_the_name_and_is_a_carrier` and 3 more |
| `a-400-rewrites` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_400_refuses_and_nothing_more_is_sent`, `a_refused_command_rewrites_nothing`, `every_seed_drains_to_a_sound_end` |
| `rewrite-touches-frozen-requests` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_carrier_learnt_after_the_loop_finished_owes_the_sweep`, `a_growing_left_keeps_calling`, `a_retry_before_the_first_200_carries_the_name_and_is_a_carrier` and 1 more |
| `retry-resends-the-old-request` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_retry_after_the_loop_finished_carries_the_rewritten_save` |
| `no-barrier` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `the_first_call_waits_for_a_step_sent_before_it` |
| `barrier-waits-for-a-refused-step` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_400_refuses_and_nothing_more_is_sent`, `a_401_or_a_404_stalls_until_resumed`, `a_500_may_have_run_and_a_503_did_not_both_call_again` and 29 more |
| `refusal-not-given-up` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_call_sent_after_a_carriers_answer_is_the_sweep`, `a_carrier_learnt_after_the_loop_finished_owes_the_sweep`, `a_carriers_answer_while_a_call_is_out_owes_the_sweep` and 3 more |
| `no-sweep-while-a-call-is-out` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_carriers_answer_while_a_call_is_out_owes_the_sweep` |
| `no-sweep-after-the-loop-finished` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_carrier_learnt_after_the_loop_finished_owes_the_sweep`, `a_retry_before_the_first_200_carries_the_name_and_is_a_carrier` |
| `carriers-never-marked` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_carrier_learnt_after_the_loop_finished_owes_the_sweep`, `a_retry_before_the_first_200_carries_the_name_and_is_a_carrier` |
| `a-call-sent-after-a-landing-still-owes` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_call_sent_after_a_carriers_answer_is_the_sweep` |
| `finish-on-any-left` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_call_sent_after_a_carriers_answer_is_the_sweep`, `a_growing_left_keeps_calling`, `a_late_copy_changes_only_the_server` and 8 more |
| `finish-ignores-the-sweep-owed` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_carriers_answer_while_a_call_is_out_owes_the_sweep` |
| `retired-answer-taken` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_crash_keeps_the_record_and_the_count`, `left_zero_from_a_retired_call_finishes_nothing` |
| `answers-after-the-end-taken` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_crash_keeps_the_record_and_the_count`, `cancel_sends_nothing_more_but_a_call_out_may_land`, `left_zero_from_a_retired_call_finishes_nothing` |
| `a-400-called-again` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_400_refuses_and_nothing_more_is_sent`, `a_refused_command_rewrites_nothing`, `every_seed_drains_to_a_sound_end` |
| `a-401-or-404-called-again` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_401_or_a_404_stalls_until_resumed` |
| `a-503-final` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_500_may_have_run_and_a_503_did_not_both_call_again`, `a_503_keeps_the_count`, `only_the_first_call_waits` and 1 more |
| `lost-reply-never-sent-again` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_call_sent_after_a_carriers_answer_is_the_sweep`, `a_late_copy_changes_only_the_server`, `a_lost_reply_is_a_call_sent_again` and 3 more |
| `budget-off-by-one` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_growing_left_keeps_calling`, `every_call_sends_the_frozen_names`, `the_budget_stalls_and_only_a_resume_resets_it` |
| `resume-keeps-the-count` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_401_or_a_404_stalls_until_resumed`, `every_call_sends_the_frozen_names`, `the_budget_stalls_and_only_a_resume_resets_it` |
| `crash-resets-the-count` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_crash_keeps_the_record_and_the_count`, `every_call_sends_the_frozen_names`, `the_budget_stalls_and_only_a_resume_resets_it` |
| `crash-keeps-the-live-call` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_crash_keeps_the_record_and_the_count`, `every_call_sends_the_frozen_names` |
| `cancel-still-calls` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `cancel_sends_nothing_more_but_a_call_out_may_land` |
| `learn-never` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_carrier_learnt_after_the_loop_finished_owes_the_sweep` |
| `server-changes-nothing` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_500_may_have_run_and_a_503_did_not_both_call_again`, `a_call_changes_one_node_and_says_how_many_are_left`, `a_call_sent_after_a_carriers_answer_is_the_sweep` and 14 more |
| `server-left-counts-the-changed` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_call_changes_one_node_and_says_how_many_are_left`, `a_call_sent_after_a_carriers_answer_is_the_sweep`, `a_carrier_learnt_after_the_loop_finished_owes_the_sweep` and 7 more |
| `server-rename-drops-the-new-name` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_call_changes_one_node_and_says_how_many_are_left` |
| `server-removal-renames` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_removal_takes_the_name_off` |
| `server-applies-every-copy` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_retry_while_the_old_copy_is_out_learns_which_landed` |
| `bulk-restart-clears-a-stall` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `the_budget_stalls_and_only_a_resume_resets_it` |
| `bulk-503-backoff-resets-the-count` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_500_may_have_run_and_a_503_did_not_both_call_again`, `a_503_keeps_the_count`, `only_the_first_call_waits` and 1 more |
| `bulk-resume-from-ready` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `resume_is_from_a_stall_only` |
| `bulk-barrier-on-every-call` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_retry_before_the_first_200_carries_the_name_and_is_a_carrier`, `only_the_first_call_waits` |
| `m1r2-call-sends-no-mark` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `the_first_call_waits_for_a_step_sent_before_it`, `a_call_carries_the_mark_of_the_last_sync`, `a_call_with_another_mark_is_refused_restored_and_changes_nothing` and 1 more |
| `m1r2-restored-answer-settles` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_restored_answer_calls_again_with_the_new_mark` |
| `m1r2-call-again-keeps-the-old-mark` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_restored_answer_calls_again_with_the_new_mark` |
| `m1r2-no-mark-is-a-restore` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_400_refuses_and_nothing_more_is_sent`, `a_401_or_a_404_stalls_until_resumed`, `a_refused_command_rewrites_nothing` and 1 more |
| `m1r2-server-ignores-the-mark` | `check-tag-bulk.py` | killed | check-tag-bulk-specs.py: `a_call_with_another_mark_is_refused_restored_and_changes_nothing` |
