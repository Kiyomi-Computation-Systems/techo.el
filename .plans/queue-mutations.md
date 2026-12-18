# Slice M3a2's queue core: mutation evidence

Mutants of the queue core, [techo-queue.el](../techo-queue.el), each run against its ERT
suites: [techo-queue-test.el](../test/techo-queue-test.el) (a step's effect, the rebase,
a restart's event, an answer's event, what may go, the content slot, and the rules
of an answer, a restore, a read and a lookup that no named trace reaches) and
[techo-queue-trace-test.el](../test/techo-queue-trace-test.el) (the facts, the whole step
and the values of every step of a send, a timeout, a resume, an answer, a read, a
lookup, an ask and a restore learnt, held to the operations model's named traces).
Each breaks one guard or one value; none touches the table, which
[machine-mutations.md](machine-mutations.md) mutates.

172 mutants: 172 killed, 0 survived.

A quick run wrote this record, each mutant in its own scratch copy.
172 met only the tests the previous record names for them, and one of
those failed: their rows say "(its recorded tests, run alone)" and name
only those that failed. The other 0 met the whole suite and stopped
at the first check that failed; there, a check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.
A quick record does not show that every test is failed by some mutant;
a whole run does.

Baseline: `queue-ert` 72 tests.

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `effect-create-keeps-the-state` | `techo-queue.el` | killed | queue-ert: `test-effect-create-makes-it-active-under-its-parent` (its recorded tests, run alone) |
| `effect-move-sets-nothing` | `techo-queue.el` | killed | queue-ert: `test-effect-move-sets-the-parent-alone`, `test-rebase-steps-the-head-already-shows-are-dropped`, `trace-test-outcomes` (its recorded tests, run alone) |
| `effect-replace-sets-the-parent` | `techo-queue.el` | killed | queue-ert: `test-effect-content-and-calls-leave-the-node` (its recorded tests, run alone) |
| `effect-changes-the-node` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `test-a-held-create-found-reads-revision-one`, `test-a-lookup-unknown-with-more-to-ask-has-no-row` (its recorded tests, run alone) |
| `effect-wrong-target` | `techo-queue.el` | killed | queue-ert: `test-effect-lifecycle-sets-the-state`, `test-rebase-a-field-changed-both-ways-is-reviewed`, `test-rebase-judges-the-state-then-the-parent-then-the-status` (its recorded tests, run alone) |
| `rebase-gone-head-adopted` | `techo-queue.el` | killed | queue-ert: `test-rebase-a-head-gone-is-gone`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `rebase-kept-when-the-head-left-it` | `techo-queue.el` | killed | queue-ert: `test-rebase-a-field-no-step-targets-takes-the-head`, `test-rebase-a-field-the-head-left-keeps-its-steps`, `test-rebase-steps-the-head-already-shows-are-dropped` (its recorded tests, run alone) |
| `rebase-satisfied-steps-kept` | `techo-queue.el` | killed | queue-ert: `test-rebase-steps-the-head-already-shows-are-dropped`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `rebase-fields-out-of-order` | `techo-queue.el` | killed | queue-ert: `test-rebase-judges-the-state-then-the-parent-then-the-status` (its recorded tests, run alone) |
| `rebase-projection-from-the-first-step` | `techo-queue.el` | killed | queue-ert: `test-rebase-steps-the-head-already-shows-are-dropped` (its recorded tests, run alone) |
| `merge-local-wins-always` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `merge-tags-remote-only` | `techo-queue.el` | killed | queue-ert: `test-decide-merges-the-tags-as-sets` (its recorded tests, run alone) |
| `condition-recheck-waits` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-recheck-always-goes` (its recorded tests, run alone) |
| `condition-no-base-never-waits` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-create-waits-for-its-parent` (its recorded tests, run alone) |
| `condition-held-on-any-base` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-held-step-lets-an-untrash-or-a-purge-pass`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `condition-move-never-waits` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-move-waits-and-lets-content-pass`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `condition-trash-never-waits` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-trash-waits-for-a-write-into-the-node` (its recorded tests, run alone) |
| `condition-content-never-waits` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-promotions-content-waits-for-its-task` (its recorded tests, run alone) |
| `ready-ignores-a-trash-queued` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-move-waits-and-lets-content-pass` (its recorded tests, run alone) |
| `known-takes-a-dead-node` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-create-waits-for-its-parent` (its recorded tests, run alone) |
| `eligible-no-move-pass` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-move-waits-and-lets-content-pass`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `eligible-no-held-pass` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-held-step-lets-an-untrash-or-a-purge-pass`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `eligible-purge-passes-a-loop` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-held-step-lets-an-untrash-or-a-purge-pass` (its recorded tests, run alone) |
| `slot-at-seq-zero` | `techo-queue.el` | killed | queue-ert: `test-slot-follows-the-request-out` (its recorded tests, run alone) |
| `slot-takes-no-seq` | `techo-queue.el` | killed | queue-ert: `test-slot-follows-the-request-out` (its recorded tests, run alone) |
| `slot-never-leaves` | `techo-queue.el` | killed | queue-ert: `test-slot-leaves-once-the-save-is-the-base` (its recorded tests, run alone) |
| `slot-kept-when-cancelled` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot` (its recorded tests, run alone) |
| `slot-from-the-base-while-out` | `techo-queue.el` | killed | queue-ert: `test-slot-follows-the-request-out` (its recorded tests, run alone) |
| `settle-keeps-the-old-mark` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `settle-owes-no-trash` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `settle-slot-not-made-whole` | `techo-queue.el` | killed | queue-ert: `test-slot-leaves-once-the-save-is-the-base` (its recorded tests, run alone) |
| `adopt-keeps-the-given-up` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `gone-never-purged` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `recover-takes-no-landing` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `recover-reads-no-copy` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `recover-effect-at-the-old-revision` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `hold-keeps-the-landings` | `techo-queue.el` | killed | queue-ert: `test-a-restore-asks-every-landing-anew` (its recorded tests, run alone) |
| `hold-not-held` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `read-again-forgets-the-landing-taken` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `read-again-create-never-looks` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `restore-leaves-a-recovery` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `restore-keeps-the-landings` | `techo-queue.el` | killed | queue-ert: `test-a-restore-asks-every-landing-anew` (its recorded tests, run alone) |
| `freeze-children-takes-an-id` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `freeze-sends-no-body` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `freeze-create-carries-the-base-mark` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `freeze-forgets-the-node-as-it-was` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `freeze-counts-every-call` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `freeze-keeps-the-step-queued` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `dispatch-sends-while-syncing` | `techo-queue.el` | killed | queue-ert: `test-a-dispatch-while-a-sync-is-due-freezes-nothing` (its recorded tests, run alone) |
| `timeout-budget-one-late` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `timeout-counts-nothing` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `resume-while-syncing-counts-a-send` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `answer-event-replay-as-applied` | `techo-queue.el` | killed | queue-ert: `test-answer-event-names-what-the-answer-says`, `trace-test-answer-events` (its recorded tests, run alone) |
| `answer-event-restored-as-412` | `techo-queue.el` | killed | queue-ert: `test-answer-event-names-what-the-answer-says`, `trace-test-answer-events` (its recorded tests, run alone) |
| `answer-event-reused-as-refused` | `techo-queue.el` | killed | queue-ert: `test-answer-event-names-what-the-answer-says`, `trace-test-answer-events` (its recorded tests, run alone) |
| `answer-set-aside-ignored` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `restored-never-holds` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states`, `trace-test-values` (its recorded tests, run alone) |
| `stale-copy-ignores-the-mark` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `reused-is-dead` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `past-replay-adopted` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states`, `trace-test-values` (its recorded tests, run alone) |
| `412-requeues-nothing` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `412-reads-from-no-base` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `412-create-looks-with-none-given` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states`, `trace-test-values` (its recorded tests, run alone) |
| `loop-again-counts-no-loop` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `refusal-gives-nothing-up` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `refusal-code-forgotten` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `children-moved-stops` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `learn-review-never-settles` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `late-landing-unmarked` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states`, `trace-test-values` (its recorded tests, run alone) |
| `late-refusal-ended-by-any-landing` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states`, `trace-test-values` (its recorded tests, run alone) |
| `late-own-step-kept` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `read-held-decides` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states`, `trace-test-values` (its recorded tests, run alone) |
| `read-rule-9-skipped` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states`, `trace-test-values` (its recorded tests, run alone) |
| `look-held-found-unmarked` | `techo-queue.el` | killed | queue-ert: `test-a-held-lookup-asks-each-given-up-id-first` (its recorded tests, run alone) |
| `look-held-landing-not-read` | `techo-queue.el` | killed | queue-ert: `test-a-held-request-after-a-landing-is-not-sent` (its recorded tests, run alone) |
| `look-held-create-found-reads-the-head` | `techo-queue.el` | killed | queue-ert: `test-a-held-create-found-reads-revision-one` (its recorded tests, run alone) |
| `look-held-sent-again-with-the-old-mark` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `look-held-not-as-it-was-for-a-create` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states`, `trace-test-values` (its recorded tests, run alone) |
| `look-unknown-create-reviewed` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `look-found-create-takes-no-landing` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `look-found-keeps-its-step` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `decide-keeps-the-old-base` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `decide-keeps-the-given-up` | `techo-queue.el` | killed | queue-ert: `test-decide-merges-the-tags-as-sets` (its recorded tests, run alone) |
| `fact-base-mark-stale-inverted` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `test-a-dead-node-takes-no-answer`, `test-a-dispatch-while-a-sync-is-due-freezes-nothing` (its recorded tests, run alone) |
| `fact-held-missed` | `techo-queue.el` | killed | queue-ert: `test-a-held-create-found-reads-revision-one`, `test-a-held-lookup-asks-each-given-up-id-first`, `test-a-held-request-after-a-landing-is-not-sent` (its recorded tests, run alone) |
| `fact-took-landing-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-read-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-syncing-on-a-timeout-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-send-facts`, `trace-test-step-records` (its recorded tests, run alone) |
| `fact-budget-one-late` | `techo-queue.el` | killed | queue-ert: `trace-test-send-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-read-marks-missed` | `techo-queue.el` | killed | queue-ert: `test-a-read-shown-another-mark-is-set-aside` (its recorded tests, run alone) |
| `fact-read-while-held` | `techo-queue.el` | killed | queue-ert: `trace-test-read-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-copy-due-missed` | `techo-queue.el` | killed | queue-ert: `test-a-read-whose-copy-is-gone-finds-the-node-purged`, `trace-test-read-facts` (its recorded tests, run alone) |
| `fact-copy-missing-on-a-live-node` | `techo-queue.el` | killed | queue-ert: `test-a-read-whose-copy-is-gone-finds-the-node-purged` (its recorded tests, run alone) |
| `fact-rule-9-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-read-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-head-gone-purge-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-read-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-prose-conflict-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-read-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-trash-owed-on-decide-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-read-facts` (its recorded tests, run alone) |
| `fact-held-given-unknown` | `techo-queue.el` | killed | queue-ert: `test-a-held-lookup-asks-each-given-up-id-first` (its recorded tests, run alone) |
| `fact-held-create-step-missed` | `techo-queue.el` | killed | queue-ert: `test-a-held-create-found-reads-revision-one`, `trace-test-read-facts` (its recorded tests, run alone) |
| `fact-held-found-purged-as-found` | `techo-queue.el` | killed | queue-ert: `test-a-held-create-found-reads-revision-one` (its recorded tests, run alone) |
| `fact-held-as-it-was-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-read-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-look-no-node-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-read-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-look-found-missed` | `techo-queue.el` | killed | queue-ert: `test-a-lookup-found-with-no-copy-is-purged`, `trace-test-read-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-look-copy-missing-missed` | `techo-queue.el` | killed | queue-ert: `test-a-lookup-found-with-no-copy-is-purged` (its recorded tests, run alone) |
| `fact-ask-found-purged-as-found` | `techo-queue.el` | killed | queue-ert: `test-a-watched-create-found-purged-is-dead` (its recorded tests, run alone) |
| `fact-live-at-rest` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-applied-for-us-without-an-id` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-past-revision-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-purge-queued-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-given-up-held-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-moved-as-left` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-copy-step-missed` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-create-step-missed` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-loop-again-past-the-budget` | `techo-queue.el` | killed | queue-ert: `test-a-folder-purge-loops-again-within-its-budget` (its recorded tests, run alone) |
| `fact-review-own-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-given-up-copy-step-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-step-own-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-sent-mark-stale-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-answer-marks-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-restore-no-base-missed` | `techo-queue.el` | killed | queue-ert: `test-a-restore-asks-every-landing-anew`, `trace-test-restore-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-restore-landed-missed` | `techo-queue.el` | killed | queue-ert: `test-a-restore-asks-every-landing-anew` (its recorded tests, run alone) |
| `fact-restore-takes-the-rest` | `techo-queue.el` | killed | queue-ert: `test-a-restore-asks-every-landing-anew`, `trace-test-restore-facts`, `trace-test-states` (its recorded tests, run alone) |
| `effects-clear-keeps-the-value` | `techo-queue.el` | killed | queue-ert: `trace-test-later-events-excused` (its recorded tests, run alone) |
| `effects-counter-never-moves` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `trace-test-values` (its recorded tests, run alone) |
| `effects-slot-not-written` | `techo-queue.el` | killed | queue-ert: `test-slot-leaves-once-the-save-is-the-base` (its recorded tests, run alone) |
| `effects-drop-keeps-the-record` | `techo-queue.el` | killed | queue-ert: `test-drop-record-leaves-none` (its recorded tests, run alone) |
| `take-stray-facts-taken` | `techo-queue.el` | killed | queue-ert: `test-a-lookup-found-with-no-copy-is-purged`, `test-a-lookup-unknown-with-more-to-ask-has-no-row` (its recorded tests, run alone) |
| `take-next-state-not-written` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `test-a-freeze-needs-a-request-id`, `test-a-held-create-found-reads-revision-one` (its recorded tests, run alone) |
| `take-judges-the-record-state-none` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `test-a-dead-node-takes-no-answer`, `test-a-held-create-found-reads-revision-one` (its recorded tests, run alone) |
| `restart-stalled-times-out` | `techo-queue.el` | killed | queue-ert: `test-restart-times-out-a-request-in-flight` (its recorded tests, run alone) |
| `r2-recheck-dispatched` | `techo-queue.el` | killed | queue-ert: `test-a-recheck-is-read-not-sent` (its recorded tests, run alone) |
| `r-give-up-forgets-older` | `techo-queue.el` | killed | queue-ert: `test-a-refusal-gives-up-every-id` (its recorded tests, run alone) |
| `r-look-held-unknown-kept` | `techo-queue.el` | killed | queue-ert: `test-a-held-lookup-unknown-asks-the-next` (its recorded tests, run alone) |
| `r-late-open-landing-at-base-rev` | `techo-queue.el` | killed | queue-ert: `test-a-late-replay-past-its-write-is-marked-at-its-revision` (its recorded tests, run alone) |
| `r2-late-open-past-node` | `techo-queue.el` | killed | queue-ert: `test-a-late-replay-past-its-write-is-marked-at-its-revision` (its recorded tests, run alone) |
| `r2-late-rest-past-adopted` | `techo-queue.el` | killed | queue-ert: `test-a-late-replay-past-its-write-at-rest-reads-the-true-base` (its recorded tests, run alone) |
| `r2-late-rest-past-at-base-rev` | `techo-queue.el` | killed | queue-ert: `test-a-late-replay-past-its-write-at-rest-reads-the-true-base` (its recorded tests, run alone) |
| `r-look-found-keeps-given` | `techo-queue.el` | killed | queue-ert: `test-a-lookup-found-and-reviewed-drops-only-its-given-ups` (its recorded tests, run alone) |
| `r2-ask-adopt-wrong-given` | `techo-queue.el` | killed | queue-ert: `test-an-ask-adopts-the-request-found` (its recorded tests, run alone) |
| `r2-held-no-move` | `techo-queue.el` | killed | queue-ert: `test-eligible-each-held-step-waits-on-a-trashed-base` (its recorded tests, run alone) |
| `r2-held-no-children` | `techo-queue.el` | killed | queue-ert: `test-eligible-each-held-step-waits-on-a-trashed-base` (its recorded tests, run alone) |
| `r2-held-no-done` | `techo-queue.el` | killed | queue-ert: `test-eligible-each-held-step-waits-on-a-trashed-base` (its recorded tests, run alone) |
| `r2-held-no-wontdo` | `techo-queue.el` | killed | queue-ert: `test-eligible-each-held-step-waits-on-a-trashed-base` (its recorded tests, run alone) |
| `r2-held-no-reopen` | `techo-queue.el` | killed | queue-ert: `test-eligible-each-held-step-waits-on-a-trashed-base` (its recorded tests, run alone) |
| `r-held-list-no-archive` | `techo-queue.el` | killed | queue-ert: `test-eligible-each-held-step-waits-on-a-trashed-base` (its recorded tests, run alone) |
| `r2-held-no-unarchive` | `techo-queue.el` | killed | queue-ert: `test-eligible-each-held-step-waits-on-a-trashed-base` (its recorded tests, run alone) |
| `r2-held-no-trash` | `techo-queue.el` | killed | queue-ert: `test-eligible-each-held-step-waits-on-a-trashed-base` (its recorded tests, run alone) |
| `r2-sent-into-self` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-trash-waits-for-a-stalled-write-not-its-own` (its recorded tests, run alone) |
| `r2-sent-into-out-only` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-trash-waits-for-a-stalled-write-not-its-own` (its recorded tests, run alone) |
| `r2-ready-ignores-trashed-base` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-trashed-parent-is-not-ready` (its recorded tests, run alone) |
| `r2-move-pass-unchecked` | `techo-queue.el` | killed | queue-ert: `test-eligible-only-a-step-that-may-go-passes-a-move` (its recorded tests, run alone) |
| `r2-decide-review-keeps-settled` | `techo-queue.el` | killed | queue-ert: `test-decide-a-review-clears-settled` (its recorded tests, run alone) |
| `r2-prose-review-keeps-settled` | `techo-queue.el` | killed | queue-ert: `test-decide-a-review-clears-settled` (its recorded tests, run alone) |
| `r-rule-9-any-revision` | `techo-queue.el` | killed | queue-ert: `test-rule-9-asks-only-from-the-base` (its recorded tests, run alone) |
| `r-landed-node-note` | `techo-queue.el` | killed | queue-ert: `test-a-purged-landing-keeps-the-record-kind` (its recorded tests, run alone) |
| `r2-facts-shared` | `techo-queue.el` | killed | queue-ert: `test-facts-are-the-callers-to-change`, `trace-test-send-facts`, `trace-test-states` (its recorded tests, run alone) |
| `r2-freeze-without-an-id` | `techo-queue.el` | killed | queue-ert: `test-a-freeze-needs-a-request-id` (its recorded tests, run alone) |
| `r2-look-with-nothing-to-ask` | `techo-queue.el` | killed | queue-ert: `test-a-lookup-with-nothing-to-ask-stops` (its recorded tests, run alone) |
| `r2-held-look-with-nothing-held` | `techo-queue.el` | killed | queue-ert: `test-a-lookup-with-nothing-to-ask-stops` (its recorded tests, run alone) |
| `r2-table-error-escapes` | `techo-queue.el` | killed | queue-ert: `test-a-table-in-error-is-a-stop` (its recorded tests, run alone) |
| `r2-table-effects-trusted` | `techo-queue.el` | killed | queue-ert: `test-a-table-at-odds-with-the-core-is-a-stop` (its recorded tests, run alone) |
| `r2-absent-head-is-none` | `techo-queue.el` | killed | queue-ert: `test-a-read-not-given-stops` (its recorded tests, run alone) |
| `r2-absent-lookup-is-unknown` | `techo-queue.el` | killed | queue-ert: `test-a-read-not-given-stops` (its recorded tests, run alone) |
| `r2-absent-copy-is-none` | `techo-queue.el` | killed | queue-ert: `test-a-read-not-given-stops` (its recorded tests, run alone) |
| `r2-reads-no-head` | `techo-queue.el` | killed | queue-ert: `test-reads-name-what-the-step-reads`, `trace-test-reads` (its recorded tests, run alone) |
| `r2-reads-no-copy` | `techo-queue.el` | killed | queue-ert: `test-reads-name-what-the-step-reads`, `trace-test-reads` (its recorded tests, run alone) |
| `r2-reads-no-copy-found` | `techo-queue.el` | killed | queue-ert: `test-reads-name-what-the-step-reads` (its recorded tests, run alone) |
| `r2-reads-held-create-no-head` | `techo-queue.el` | killed | queue-ert: `test-reads-name-what-the-step-reads`, `trace-test-reads` (its recorded tests, run alone) |
| `r2-reads-ask-first-only` | `techo-queue.el` | killed | queue-ert: `test-reads-name-what-the-step-reads` (its recorded tests, run alone) |
| `r2-bodiless-node-taken` | `techo-queue.el` | killed | queue-ert: `test-a-replay-without-a-prose-the-core-holds-stops`, `test-a-replay-without-its-body-keeps-the-prose` (its recorded tests, run alone) |
| `r2-bodiless-prose-made-up` | `techo-queue.el` | killed | queue-ert: `test-a-replay-without-a-prose-the-core-holds-stops` (its recorded tests, run alone) |
| `adopt-takes-the-servers-prose` | `techo-queue.el` | killed | queue-ert: `test-a-replay-without-its-body-keeps-the-prose`, `test-an-ask-adopts-the-request-found` (its recorded tests, run alone) |
| `r2-clear-keeps-the-old-value` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `test-a-held-create-found-reads-revision-one`, `test-a-held-request-after-a-landing-is-not-sent` (its recorded tests, run alone) |
