# The queue core (slices M3a2 and M3a3): mutation evidence

Mutants of the queue core, [techo-queue.el](../techo-queue.el), each run against its ERT
suites: [techo-queue-test.el](../test/techo-queue-test.el) (a step's effect, the rebase,
a restart's event, an answer's event, what may go, the content slot, the pre-checks,
the twins of the model's silent specs, and the rules no named trace reaches) and
[techo-queue-trace-test.el](../test/techo-queue-trace-test.el) (the facts, the whole step
and the values of every step of every event, held to the operations model's named
traces, and the events a step raises on other nodes).
Each breaks one guard or one value; none touches the table, which
[machine-mutations.md](machine-mutations.md) mutates.

429 mutants: 428 killed, 1 survived.

A quick run wrote this record, each mutant in its own scratch copy.
428 met only the tests the previous record names for them, and one of
those failed: their rows say "(its recorded tests, run alone)" and name
only those that failed. The other 1 met the whole suite and stopped
at the first check that failed; there, a check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.
A quick record does not show that every test is failed by some mutant;
a whole run does.

Baseline: `queue-ert` 175 tests.

## Survivors

| Mutant | File | Left to |
|---|---|---|
| `m3-cancel-review-never-sent-kept` | `techo-queue.el` | equivalent since M3b1: a create in review that never sent is only ever orphaned (identity needs a 412 and unresolved a frozen request: the table's rows say (not never-sent) and frozen), and the orphaned branch drops one holding no given-up ID just the same; the branch stays to mirror the model's cancel_review. |

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `effect-create-keeps-the-state` | `techo-queue.el` | killed | queue-ert: `test-effect-create-makes-it-active-under-its-parent` (its recorded tests, run alone) |
| `effect-move-sets-nothing` | `techo-queue.el` | killed | queue-ert: `test-effect-move-sets-the-parent-alone`, `test-rebase-steps-the-head-already-shows-are-dropped`, `trace-test-outcomes` (its recorded tests, run alone) |
| `effect-replace-sets-the-parent` | `techo-queue.el` | killed | queue-ert: `test-effect-content-and-calls-leave-the-node` (its recorded tests, run alone) |
| `effect-changes-the-node` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `test-a-cancelled-create-resolved-owes-its-trash`, `test-a-cancelled-orphan-keeps-its-other-steps` (its recorded tests, run alone) |
| `effect-wrong-target` | `techo-queue.el` | killed | queue-ert: `test-a-table-at-odds-with-the-core-is-a-stop`, `test-decide-a-review-clears-settled`, `test-effect-lifecycle-sets-the-state` (its recorded tests, run alone) |
| `rebase-gone-head-adopted` | `techo-queue.el` | killed | queue-ert: `test-rebase-a-head-gone-is-gone`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `rebase-kept-when-the-head-left-it` | `techo-queue.el` | killed | queue-ert: `test-rebase-a-field-no-step-targets-takes-the-head`, `test-rebase-a-field-the-head-left-keeps-its-steps`, `test-rebase-steps-the-head-already-shows-are-dropped` (its recorded tests, run alone) |
| `rebase-satisfied-steps-kept` | `techo-queue.el` | killed | queue-ert: `test-rebase-steps-the-head-already-shows-are-dropped`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `rebase-fields-out-of-order` | `techo-queue.el` | killed | queue-ert: `test-rebase-judges-the-state-then-the-parent-then-the-status` (its recorded tests, run alone) |
| `rebase-projection-from-the-first-step` | `techo-queue.el` | killed | queue-ert: `test-rebase-steps-the-head-already-shows-are-dropped` (its recorded tests, run alone) |
| `merge-local-wins-always` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `merge-tags-remote-only` | `techo-queue.el` | killed | queue-ert: `test-decide-merges-the-tags-as-sets` (its recorded tests, run alone) |
| `condition-recheck-waits` | `techo-queue.el` | killed | queue-ert: `test-a-recheck-is-read-not-sent`, `test-eligible-a-recheck-always-goes`, `trace-test-outcomes` (its recorded tests, run alone) |
| `condition-no-base-never-waits` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-create-waits-for-its-parent`, `test-eligible-only-a-move-waiting-is-passed` (its recorded tests, run alone) |
| `condition-held-on-any-base` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-held-step-lets-an-untrash-or-a-purge-pass`, `test-eligible-each-held-step-waits-on-a-trashed-base`, `test-twin-a-purge-does-not-pass-a-held-step-with-its-own-loop-ahead` (its recorded tests, run alone) |
| `condition-move-never-waits` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-move-waits-and-lets-content-pass`, `test-eligible-a-trashed-parent-is-not-ready`, `test-eligible-only-a-move-waiting-is-passed` (its recorded tests, run alone) |
| `condition-trash-never-waits` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-trash-waits-for-a-stalled-write-not-its-own`, `test-eligible-a-trash-waits-for-a-write-into-the-node` (its recorded tests, run alone) |
| `condition-content-never-waits` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-promotions-content-waits-for-its-task`, `test-eligible-only-a-step-that-may-go-passes-a-move` (its recorded tests, run alone) |
| `ready-ignores-a-trash-queued` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-move-waits-and-lets-content-pass` (its recorded tests, run alone) |
| `known-takes-a-dead-node` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-create-waits-for-its-parent` (its recorded tests, run alone) |
| `eligible-no-move-pass` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-move-waits-and-lets-content-pass`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `eligible-no-held-pass` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-held-step-lets-an-untrash-or-a-purge-pass`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `eligible-purge-passes-a-loop` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-held-step-lets-an-untrash-or-a-purge-pass`, `test-twin-a-purge-does-not-pass-a-held-step-with-its-own-loop-ahead` (its recorded tests, run alone) |
| `slot-at-seq-zero` | `techo-queue.el` | killed | queue-ert: `test-a-resolution-takes-the-head-and-drops-the-field-in-question`, `test-cancels-and-a-retry-no-model-met`, `test-slot-follows-the-request-out` (its recorded tests, run alone) |
| `slot-takes-no-seq` | `techo-queue.el` | killed | queue-ert: `test-cancels-and-a-retry-no-model-met`, `test-slot-follows-the-request-out`, `trace-test-outcomes` (its recorded tests, run alone) |
| `slot-never-leaves` | `techo-queue.el` | killed | queue-ert: `test-a-resolution-takes-the-head-and-drops-the-field-in-question`, `test-slot-leaves-once-the-save-is-the-base`, `trace-test-outcomes` (its recorded tests, run alone) |
| `slot-kept-when-cancelled` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot` (its recorded tests, run alone) |
| `slot-from-the-base-while-out` | `techo-queue.el` | killed | queue-ert: `test-slot-follows-the-request-out` (its recorded tests, run alone) |
| `settle-keeps-the-old-mark` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `settle-owes-no-trash` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `test-a-cancelled-create-resolved-owes-its-trash`, `test-a-step-queued-with-no-counter-stops` (its recorded tests, run alone) |
| `settle-slot-not-made-whole` | `techo-queue.el` | killed | queue-ert: `test-a-resolution-takes-the-head-and-drops-the-field-in-question`, `test-slot-leaves-once-the-save-is-the-base` (its recorded tests, run alone) |
| `adopt-keeps-the-given-up` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `gone-never-purged` | `techo-queue.el` | killed | queue-ert: `test-a-resolution-of-a-node-gone`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `recover-takes-no-landing` | `techo-queue.el` | killed | queue-ert: `test-a-late-replay-past-its-write-at-rest-reads-the-true-base`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `recover-reads-no-copy` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `recover-effect-at-the-old-revision` | `techo-queue.el` | killed | queue-ert: `test-a-late-replay-past-its-write-at-rest-reads-the-true-base`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `hold-keeps-the-landings` | `techo-queue.el` | killed | queue-ert: `test-a-restore-asks-every-landing-anew` (its recorded tests, run alone) |
| `hold-not-held` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `read-again-forgets-the-landing-taken` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states`, `trace-test-values` (its recorded tests, run alone) |
| `read-again-create-never-looks` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `restore-leaves-a-recovery` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states`, `trace-test-values` (its recorded tests, run alone) |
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
| `refusal-gives-nothing-up` | `techo-queue.el` | killed | queue-ert: `test-a-refusal-gives-up-every-id`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `refusal-code-forgotten` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `children-moved-stops` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `learn-review-never-settles` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `late-landing-unmarked` | `techo-queue.el` | killed | queue-ert: `test-a-late-replay-past-its-write-is-marked-at-its-revision`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `late-refusal-ended-by-any-landing` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states`, `trace-test-values` (its recorded tests, run alone) |
| `late-own-step-kept` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `read-held-decides` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states`, `trace-test-values` (its recorded tests, run alone) |
| `read-rule-9-skipped` | `techo-queue.el` | killed | queue-ert: `test-rule-9-asks-only-from-the-base`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `look-held-found-unmarked` | `techo-queue.el` | killed | queue-ert: `test-a-held-lookup-asks-each-given-up-id-first`, `test-a-purged-landing-keeps-the-record-kind` (its recorded tests, run alone) |
| `look-held-landing-not-read` | `techo-queue.el` | killed | queue-ert: `test-a-held-request-after-a-landing-is-not-sent` (its recorded tests, run alone) |
| `look-held-create-found-reads-the-head` | `techo-queue.el` | killed | queue-ert: `test-a-held-create-found-reads-revision-one` (its recorded tests, run alone) |
| `look-held-sent-again-with-the-old-mark` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `look-held-not-as-it-was-for-a-create` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states`, `trace-test-values` (its recorded tests, run alone) |
| `look-unknown-create-reviewed` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `look-found-create-takes-no-landing` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `look-found-keeps-its-step` | `techo-queue.el` | killed | queue-ert: `test-a-landing-learnt-is-the-true-base-of-the-lookup`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `decide-keeps-the-old-base` | `techo-queue.el` | killed | queue-ert: `test-a-landing-learnt-is-the-true-base-of-the-lookup`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `decide-keeps-the-given-up` | `techo-queue.el` | killed | queue-ert: `test-decide-merges-the-tags-as-sets` (its recorded tests, run alone) |
| `fact-base-mark-stale-inverted` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `test-a-cancelled-create-resolved-owes-its-trash`, `test-a-cancelled-orphan-keeps-its-other-steps` (its recorded tests, run alone) |
| `fact-held-missed` | `techo-queue.el` | killed | queue-ert: `test-a-held-create-found-reads-revision-one`, `test-a-held-lookup-asks-each-given-up-id-first`, `test-a-held-lookup-unknown-asks-the-next` (its recorded tests, run alone) |
| `fact-took-landing-missed` | `techo-queue.el` | killed | queue-ert: `test-a-settled-review-is-dispatched-as-its-recheck`, `trace-test-others`, `trace-test-read-facts` (its recorded tests, run alone) |
| `fact-syncing-on-a-timeout-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-send-facts`, `trace-test-step-records` (its recorded tests, run alone) |
| `fact-budget-one-late` | `techo-queue.el` | killed | queue-ert: `test-facts-are-the-callers-to-change`, `trace-test-send-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-read-marks-missed` | `techo-queue.el` | killed | queue-ert: `test-a-read-shown-another-mark-is-set-aside` (its recorded tests, run alone) |
| `fact-read-while-held` | `techo-queue.el` | killed | queue-ert: `trace-test-read-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-copy-due-missed` | `techo-queue.el` | killed | queue-ert: `test-a-read-whose-copy-is-gone-finds-the-node-purged`, `trace-test-read-facts` (its recorded tests, run alone) |
| `fact-copy-missing-on-a-live-node` | `techo-queue.el` | killed | queue-ert: `test-a-read-whose-copy-is-gone-finds-the-node-purged` (its recorded tests, run alone) |
| `fact-rule-9-missed` | `techo-queue.el` | killed | queue-ert: `test-rule-9-asks-only-from-the-base`, `trace-test-read-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-head-gone-purge-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-read-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-prose-conflict-missed` | `techo-queue.el` | killed | queue-ert: `test-a-lookup-found-and-reviewed-drops-only-its-given-ups`, `test-decide-a-review-clears-settled`, `trace-test-read-facts` (its recorded tests, run alone) |
| `fact-trash-owed-on-decide-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-read-facts` (its recorded tests, run alone) |
| `fact-held-given-unknown` | `techo-queue.el` | killed | queue-ert: `test-a-held-lookup-asks-each-given-up-id-first` (its recorded tests, run alone) |
| `fact-held-create-step-missed` | `techo-queue.el` | killed | queue-ert: `test-a-held-create-found-reads-revision-one`, `trace-test-read-facts` (its recorded tests, run alone) |
| `fact-held-found-purged-as-found` | `techo-queue.el` | killed | queue-ert: `test-a-held-create-found-reads-revision-one` (its recorded tests, run alone) |
| `fact-held-as-it-was-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-read-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-look-no-node-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-read-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-look-found-missed` | `techo-queue.el` | killed | queue-ert: `test-a-landing-learnt-is-the-true-base-of-the-lookup`, `test-a-lookup-found-and-reviewed-drops-only-its-given-ups`, `test-a-lookup-found-with-no-copy-is-purged` (its recorded tests, run alone) |
| `fact-look-copy-missing-missed` | `techo-queue.el` | killed | queue-ert: `test-a-lookup-found-with-no-copy-is-purged` (its recorded tests, run alone) |
| `fact-ask-found-purged-as-found` | `techo-queue.el` | killed | queue-ert: `test-a-watched-create-found-purged-is-dead` (its recorded tests, run alone) |
| `fact-live-at-rest` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-applied-for-us-without-an-id` | `techo-queue.el` | killed | queue-ert: `test-a-move-children-answer-rechecks-each-child-under-the-folder`, `trace-test-answer-facts`, `trace-test-others` (its recorded tests, run alone) |
| `fact-past-revision-missed` | `techo-queue.el` | killed | queue-ert: `test-a-late-replay-past-its-write-at-rest-reads-the-true-base`, `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-purge-queued-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-others`, `trace-test-states` (its recorded tests, run alone) |
| `fact-given-up-held-missed` | `techo-queue.el` | killed | queue-ert: `test-a-late-replay-past-its-write-at-rest-reads-the-true-base`, `test-a-late-replay-past-its-write-is-marked-at-its-revision`, `test-a-replay-without-a-prose-the-core-holds-stops` (its recorded tests, run alone) |
| `fact-moved-as-left` | `techo-queue.el` | killed | queue-ert: `test-a-move-children-answer-rechecks-each-child-under-the-folder`, `trace-test-answer-facts`, `trace-test-others` (its recorded tests, run alone) |
| `fact-copy-step-missed` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-create-step-missed` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-loop-again-past-the-budget` | `techo-queue.el` | killed | queue-ert: `test-a-folder-purge-loops-again-within-its-budget` (its recorded tests, run alone) |
| `fact-review-own-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-given-up-copy-step-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-step-own-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts` (its recorded tests, run alone) |
| `fact-sent-mark-stale-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-answer-marks-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-restore-no-base-missed` | `techo-queue.el` | killed | queue-ert: `test-a-restore-asks-every-landing-anew`, `trace-test-restore-facts`, `trace-test-states` (its recorded tests, run alone) |
| `fact-restore-landed-missed` | `techo-queue.el` | killed | queue-ert: `test-a-restore-asks-every-landing-anew` (its recorded tests, run alone) |
| `fact-restore-takes-the-rest` | `techo-queue.el` | killed | queue-ert: `test-a-restore-asks-every-landing-anew`, `trace-test-restore-facts`, `trace-test-states` (its recorded tests, run alone) |
| `effects-clear-keeps-the-value` | `techo-queue.el` | killed | queue-ert: `test-a-table-at-odds-with-the-core-is-a-stop` (its recorded tests, run alone) |
| `effects-counter-never-moves` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `test-a-cancelled-create-resolved-owes-its-trash`, `test-a-command-missing-a-datum-stops` (its recorded tests, run alone) |
| `effects-slot-not-written` | `techo-queue.el` | killed | queue-ert: `test-slot-leaves-once-the-save-is-the-base`, `trace-test-states`, `trace-test-values` (its recorded tests, run alone) |
| `effects-drop-keeps-the-record` | `techo-queue.el` | killed | queue-ert: `test-a-create-dropped-in-review-orphans-its-promoted-note`, `test-drop-record-leaves-none`, `trace-test-states` (its recorded tests, run alone) |
| `take-stray-facts-taken` | `techo-queue.el` | killed | queue-ert: `test-a-lookup-found-with-no-copy-is-purged` (its recorded tests, run alone) |
| `take-next-state-not-written` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `test-a-cancelled-create-resolved-owes-its-trash`, `test-a-cancelled-orphan-keeps-its-other-steps` (its recorded tests, run alone) |
| `take-judges-the-record-state-none` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `test-a-cancelled-create-resolved-owes-its-trash`, `test-a-cancelled-orphan-keeps-its-other-steps` (its recorded tests, run alone) |
| `restart-stalled-times-out` | `techo-queue.el` | killed | queue-ert: `test-restart-times-out-a-request-in-flight` (its recorded tests, run alone) |
| `r2-recheck-dispatched` | `techo-queue.el` | killed | queue-ert: `test-a-recheck-is-read-not-sent`, `test-a-settled-review-is-dispatched-as-its-recheck` (its recorded tests, run alone) |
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
| `r2-held-no-done` | `techo-queue.el` | killed | queue-ert: `test-eligible-each-held-step-waits-on-a-trashed-base`, `test-twin-a-task-command-on-a-trashed-task-is-never-sent` (its recorded tests, run alone) |
| `r2-held-no-wontdo` | `techo-queue.el` | killed | queue-ert: `test-eligible-each-held-step-waits-on-a-trashed-base` (its recorded tests, run alone) |
| `r2-held-no-reopen` | `techo-queue.el` | killed | queue-ert: `test-eligible-each-held-step-waits-on-a-trashed-base` (its recorded tests, run alone) |
| `r-held-list-no-archive` | `techo-queue.el` | killed | queue-ert: `test-eligible-each-held-step-waits-on-a-trashed-base` (its recorded tests, run alone) |
| `r2-held-no-unarchive` | `techo-queue.el` | killed | queue-ert: `test-eligible-each-held-step-waits-on-a-trashed-base` (its recorded tests, run alone) |
| `r2-held-no-trash` | `techo-queue.el` | killed | queue-ert: `test-eligible-each-held-step-waits-on-a-trashed-base` (its recorded tests, run alone) |
| `r2-sent-into-self` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-trash-waits-for-a-stalled-write-not-its-own` (its recorded tests, run alone) |
| `r2-sent-into-out-only` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-trash-waits-for-a-stalled-write-not-its-own` (its recorded tests, run alone) |
| `r2-ready-ignores-trashed-base` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-trashed-parent-is-not-ready`, `test-eligible-only-a-move-waiting-is-passed` (its recorded tests, run alone) |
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
| `r2-absent-head-is-none` | `techo-queue.el` | killed | queue-ert: `test-a-read-not-given-stops`, `test-a-resolution-of-a-node-gone` (its recorded tests, run alone) |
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
| `r2-clear-keeps-the-old-value` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `test-a-cancelled-create-resolved-owes-its-trash`, `test-a-cancelled-orphan-keeps-its-other-steps` (its recorded tests, run alone) |
| `m3-journal-holds-a-task` | `techo-queue.el` | killed | queue-ert: `test-a-make-its-parent-refuses-makes-nothing`, `test-precheck-a-move`, `trace-test-outcomes` (its recorded tests, run alone) |
| `m3-project-holds-no-journal` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-move` (its recorded tests, run alone) |
| `m3-journal-is-no-folder` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-purge-and-a-node-gone` (its recorded tests, run alone) |
| `m3-archived-not-trashable` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-task-command-and-a-lifecycle-step` (its recorded tests, run alone) |
| `m3-active-not-trashable` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-task-command-and-a-lifecycle-step`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-wontdo-not-done` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-task-command-and-a-lifecycle-step` (its recorded tests, run alone) |
| `m3-done-not-reopened` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-task-command-and-a-lifecycle-step`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-lost-watch-waited-on` | `techo-queue.el` | killed | queue-ert: `test-a-late-orphan-stops`, `test-a-step-queued-on-a-node-lost-is-orphaned-at-once`, `test-lost-is-gone-dead-purged-or-watched` (its recorded tests, run alone) |
| `m3-lost-dead-waited-on` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-orphan-keeps-its-other-steps`, `test-a-late-orphan-stops`, `test-a-step-queued-on-a-node-lost-is-orphaned-at-once` (its recorded tests, run alone) |
| `m3-lost-none-waited-on` | `techo-queue.el` | killed | queue-ert: `test-a-late-orphan-stops`, `test-lost-is-gone-dead-purged-or-watched`, `test-orphan-a-node-at-rest-waiting-on-one-lost` (its recorded tests, run alone) |
| `m3-lost-top-level` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `test-a-cancelled-create-resolved-owes-its-trash`, `test-a-cancelled-orphan-keeps-its-other-steps` (its recorded tests, run alone) |
| `m3-depends-no-promotion` | `techo-queue.el` | killed | queue-ert: `test-orphan-a-node-at-rest-waiting-on-one-lost` (its recorded tests, run alone) |
| `m3-depends-no-move` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-orphan-keeps-its-other-steps`, `test-a-step-queued-on-a-node-lost-is-orphaned-at-once`, `trace-test-others` (its recorded tests, run alone) |
| `m3-into-no-children` | `techo-queue.el` | killed | queue-ert: `test-dependants-are-the-other-nodes-whose-steps-wait-on-it` (its recorded tests, run alone) |
| `m3-dependants-count-itself` | `techo-queue.el` | killed | queue-ert: `test-dependants-are-the-other-nodes-whose-steps-wait-on-it` (its recorded tests, run alone) |
| `m3-dependants-skip-the-frozen-step` | `techo-queue.el` | killed | queue-ert: `test-dependants-are-the-other-nodes-whose-steps-wait-on-it` (its recorded tests, run alone) |
| `m3-dependants-skip-a-promotion` | `techo-queue.el` | killed | queue-ert: `test-dependants-are-the-other-nodes-whose-steps-wait-on-it` (its recorded tests, run alone) |
| `m3-dependants-any-promotion` | `techo-queue.el` | killed | queue-ert: `test-a-create-dropped-in-review-orphans-its-promoted-note`, `test-dependants-are-the-other-nodes-whose-steps-wait-on-it` (its recorded tests, run alone) |
| `m3-dependants-on-skip-a-promotion` | `techo-queue.el` | killed | queue-ert: `test-a-create-dropped-in-review-orphans-its-promoted-note`, `test-a-create-in-review-cancelled-orphans-what-waits-at-rest` (its recorded tests, run alone) |
| `m3-orphan-any-state` | `techo-queue.el` | killed | queue-ert: `test-orphan-a-node-at-rest-waiting-on-one-lost`, `trace-test-others` (its recorded tests, run alone) |
| `m3-orphan-reason` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-on-a-node-lost-is-orphaned-at-once`, `test-orphan-a-node-at-rest-waiting-on-one-lost` (its recorded tests, run alone) |
| `m3-orphan-never` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-on-a-node-lost-is-orphaned-at-once`, `test-orphan-a-node-at-rest-waiting-on-one-lost` (its recorded tests, run alone) |
| `m3-projected-ignores-the-steps` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-move`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-projected-ignores-the-frozen-step` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-move` (its recorded tests, run alone) |
| `m3-projected-new-task-has-no-status` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-task-command-and-a-lifecycle-step`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-precheck-dead-node-taken` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-purge-and-a-node-gone` (its recorded tests, run alone) |
| `m3-precheck-after-a-purge` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-purge-and-a-node-gone`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-precheck-move-a-trashed-node` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-move`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-precheck-move-into-none` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-move` (its recorded tests, run alone) |
| `m3-precheck-move-into-a-purge` | `techo-queue.el` | killed | queue-ert: `test-a-parent-whose-delete-is-out-takes-nothing-into-it`, `test-precheck-a-move` (its recorded tests, run alone) |
| `m3-precheck-move-any-kind` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-move`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-precheck-move-loop` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-move`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-loop-from-the-base` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-user-facts` (its recorded tests, run alone) |
| `m3-precheck-task-command-any-kind` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-task-command-and-a-lifecycle-step` (its recorded tests, run alone) |
| `m3-precheck-task-command-trashed` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-task-command-and-a-lifecycle-step` (its recorded tests, run alone) |
| `m3-precheck-task-status-ignored` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-task-command-and-a-lifecycle-step`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-precheck-life-from-the-base` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-user-facts` (its recorded tests, run alone) |
| `m3-precheck-purge-depended-on` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-purge-and-a-node-gone`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-precheck-folder-purge-depended-on` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-purge-and-a-node-gone`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-precheck-purge-untrashed` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-purge-and-a-node-gone` (its recorded tests, run alone) |
| `m3-precheck-folder-purge-any-kind` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-purge-and-a-node-gone` (its recorded tests, run alone) |
| `m3-make-any-kind` | `techo-queue.el` | killed | queue-ert: `test-a-make-its-parent-refuses-makes-nothing`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-make-under-a-purge` | `techo-queue.el` | killed | queue-ert: `test-a-make-its-parent-refuses-makes-nothing`, `test-a-parent-whose-delete-is-out-takes-nothing-into-it` (its recorded tests, run alone) |
| `m3-promotion-task-refused` | `techo-queue.el` | killed | queue-ert: `test-a-make-its-parent-refuses-makes-nothing` (its recorded tests, run alone) |
| `m3-make-forgets-the-status` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `m3-promotion-task-done` | `techo-queue.el` | killed | queue-ert: `test-a-make-its-parent-refuses-makes-nothing`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-make-under-no-parent` | `techo-queue.el` | killed | queue-ert: `test-a-make-its-parent-refuses-makes-nothing`, `test-a-step-queued-on-a-node-lost-is-orphaned-at-once`, `trace-test-outcomes` (its recorded tests, run alone) |
| `m3-make-base-mark-zero` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `m3-queue-step-counter-stays` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-on-a-node-lost-is-orphaned-at-once`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-queue-step-first` | `techo-queue.el` | killed | queue-ert: `test-a-command-missing-a-datum-stops`, `test-a-step-queued-on-a-node-lost-is-orphaned-at-once`, `trace-test-outcomes` (its recorded tests, run alone) |
| `m3-save-to-a-cancelled-node` | `techo-queue.el` | killed | queue-ert: `test-a-node-cancelled-takes-no-save-nor-a-second-cancel` (its recorded tests, run alone) |
| `m3-save-no-slot` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-with-no-counter-stops`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-promote-waits-on-nothing` | `techo-queue.el` | killed | queue-ert: `test-a-command-missing-a-datum-stops`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-folder-purge-no-untrash` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `m3-folder-purge-to-the-top` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-on-a-node-lost-is-orphaned-at-once`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-folder-purge-no-trash` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-on-a-node-lost-is-orphaned-at-once`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-folder-purge-delete-forgets-the-target` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-on-a-node-lost-is-orphaned-at-once`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-folder-purge-no-group` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-on-a-node-lost-is-orphaned-at-once`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-move-forgets-its-parent` | `techo-queue.el` | killed | queue-ert: `test-a-command-missing-a-datum-stops`, `test-a-parent-whose-delete-is-out-takes-nothing-into-it`, `test-a-step-queued-on-a-node-lost-is-orphaned-at-once` (its recorded tests, run alone) |
| `m3-command-refused-queued` | `techo-queue.el` | killed | queue-ert: `test-a-parent-whose-delete-is-out-takes-nothing-into-it`, `test-precheck-a-purge-and-a-node-gone`, `trace-test-outcomes` (its recorded tests, run alone) |
| `m3-cancel-identity-settled-dropped` | `techo-queue.el` | killed | queue-ert: `test-cancels-and-a-retry-no-model-met` (its recorded tests, run alone) |
| `m3-cancel-unresolved-settled-watched` | `techo-queue.el` | killed | queue-ert: `trace-test-others`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-cancel-unresolved-forgets-the-frozen` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `m3-cancel-unresolved-keeps-the-save` | `techo-queue.el` | killed | queue-ert: `test-a-create-in-review-cancelled-orphans-what-waits-at-rest`, `test-a-step-finds-each-record-by-its-id`, `trace-test-others` (its recorded tests, run alone) |
| `m3-cancel-review-not-cancelled` | `techo-queue.el` | killed | queue-ert: `test-cancels-and-a-retry-no-model-met`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-cancel-twice` | `techo-queue.el` | killed | queue-ert: `test-a-node-cancelled-takes-no-save-nor-a-second-cancel` (its recorded tests, run alone) |
| `m3-cancel-refused-create-as-a-step` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states`, `trace-test-values` (its recorded tests, run alone) |
| `m3-cancel-keeps-the-compound` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `m3-cancel-drops-the-refused-step-only` | `techo-queue.el` | killed | queue-ert: `test-cancels-and-a-retry-no-model-met` (its recorded tests, run alone) |
| `m3-cancel-refused-step-no-slot` | `techo-queue.el` | killed | queue-ert: `test-cancels-and-a-retry-no-model-met` (its recorded tests, run alone) |
| `m3-cancel-orphaned-keeps-its-step` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-orphan-keeps-its-other-steps`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-cancel-orphaned-without-a-base` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-cancel-known-taken` | `techo-queue.el` | killed | queue-ert: `test-cancels-and-a-retry-no-model-met` (its recorded tests, run alone) |
| `m3-cancel-ignores-dependants` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-cancel-never-sent-watched` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-cancel-sent-once-dropped` | `techo-queue.el` | killed | queue-ert: `test-cancels-and-a-retry-no-model-met` (its recorded tests, run alone) |
| `m3-cancel-watch-keeps-the-save` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-cancel-frozen-keeps-the-slot` | `techo-queue.el` | killed | queue-ert: `test-a-create-cancelled-in-flight-runs-to-its-answer` (its recorded tests, run alone) |
| `m3-retry-keeps-the-reason` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-retry-at-rest` | `techo-queue.el` | killed | queue-ert: `test-cancels-and-a-retry-no-model-met` (its recorded tests, run alone) |
| `m3-resolve-a-settled-review` | `techo-queue.el` | killed | queue-ert: `test-a-resolution-takes-the-head-and-drops-the-field-in-question` (its recorded tests, run alone) |
| `m3-resolve-gone-adopted` | `techo-queue.el` | killed | queue-ert: `test-a-resolution-of-a-node-gone` (its recorded tests, run alone) |
| `m3-resolve-has-children-as-a-field` | `techo-queue.el` | killed | queue-ert: `test-a-resolution-of-has-children-lets-the-purge-go-on` (its recorded tests, run alone) |
| `m3-resolve-keeps-the-create` | `techo-queue.el` | killed | queue-ert: `test-a-resolution-takes-the-head-and-drops-the-field-in-question` (its recorded tests, run alone) |
| `m3-resolve-keeps-the-field` | `techo-queue.el` | killed | queue-ert: `test-a-resolution-takes-the-head-and-drops-the-field-in-question` (its recorded tests, run alone) |
| `m3-field-of-wrong-field` | `techo-queue.el` | killed | queue-ert: `test-a-resolution-takes-the-head-and-drops-the-field-in-question` (its recorded tests, run alone) |
| `m3-resolve-prose-keeps-the-save` | `techo-queue.el` | killed | queue-ert: `test-a-resolution-takes-the-head-and-drops-the-field-in-question` (its recorded tests, run alone) |
| `m3-resolve-keeps-the-given-up` | `techo-queue.el` | killed | queue-ert: `test-a-resolution-takes-the-head-and-drops-the-field-in-question` (its recorded tests, run alone) |
| `m3-resolve-keeps-the-old-base` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-resolved-owes-its-trash`, `test-a-resolution-takes-the-head-and-drops-the-field-in-question`, `test-a-step-queued-with-no-counter-stops` (its recorded tests, run alone) |
| `m3-recheck-unsettled-review` | `techo-queue.el` | killed | queue-ert: `test-a-settled-review-is-dispatched-as-its-recheck` (its recorded tests, run alone) |
| `m3-recheck-never-queued` | `techo-queue.el` | killed | queue-ert: `test-a-recheck-is-read-not-sent`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-recheck-settled-from-the-base` | `techo-queue.el` | killed | queue-ert: `test-a-settled-review-is-dispatched-as-its-recheck`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-recheck-settled-keeps-the-reason` | `techo-queue.el` | killed | queue-ert: `test-a-settled-review-is-dispatched-as-its-recheck`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-recheck-queued-kept` | `techo-queue.el` | killed | queue-ert: `test-a-recheck-is-read-not-sent`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-recheck-queued-from-no-base` | `techo-queue.el` | killed | queue-ert: `test-a-recheck-is-read-not-sent`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-orphaned-wrong-reason` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `m3-child-any-parent` | `techo-queue.el` | killed | queue-ert: `test-a-move-children-answer-rechecks-each-child-under-the-folder`, `test-one-answer-may-recheck-and-orphan-one-child`, `trace-test-others` (its recorded tests, run alone) |
| `m3-child-dead-rechecked` | `techo-queue.el` | killed | queue-ert: `test-a-move-children-answer-rechecks-each-child-under-the-folder` (its recorded tests, run alone) |
| `m3-child-rechecked-twice` | `techo-queue.el` | killed | queue-ert: `test-a-move-children-answer-rechecks-each-child-under-the-folder`, `test-an-event-another-node-raised-twice-stops-the-second-time`, `trace-test-others` (its recorded tests, run alone) |
| `m3-recheck-queued-last` | `techo-queue.el` | killed | queue-ert: `test-a-move-children-answer-rechecks-each-child-under-the-folder` (its recorded tests, run alone) |
| `m3-carrier-any-request` | `techo-queue.el` | killed | queue-ert: `test-a-carrier-is-a-request-whose-tags-hold-the-old-name` (its recorded tests, run alone) |
| `m3-carrier-frozen-unmarked` | `techo-queue.el` | killed | queue-ert: `test-a-carrier-is-a-request-whose-tags-hold-the-old-name` (its recorded tests, run alone) |
| `m3-carrier-given-up-unmarked` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `m3-others-children-unchecked` | `techo-queue.el` | killed | queue-ert: `test-a-move-children-answer-rechecks-each-child-under-the-folder`, `test-one-answer-may-recheck-and-orphan-one-child`, `trace-test-others` (its recorded tests, run alone) |
| `m3-others-children-on-a-set-aside-answer` | `techo-queue.el` | killed | queue-ert: `test-a-move-children-answer-rechecks-each-child-under-the-folder` (its recorded tests, run alone) |
| `m3-others-children-on-a-restored-answer` | `techo-queue.el` | killed | queue-ert: `test-a-move-children-answer-rechecks-each-child-under-the-folder` (its recorded tests, run alone) |
| `m3-others-children-of-any-answer` | `techo-queue.el` | killed | queue-ert: `test-a-move-children-answer-rechecks-each-child-under-the-folder` (its recorded tests, run alone) |
| `m3-others-cancel-orphans-none` | `techo-queue.el` | killed | queue-ert: `test-a-create-dropped-in-review-orphans-its-promoted-note`, `test-a-create-in-review-cancelled-orphans-what-waits-at-rest`, `trace-test-others` (its recorded tests, run alone) |
| `m3-others-cancel-orphans-the-busy` | `techo-queue.el` | killed | queue-ert: `test-a-create-in-review-cancelled-orphans-what-waits-at-rest` (its recorded tests, run alone) |
| `m3-others-no-orphan-waiters` | `techo-queue.el` | killed | queue-ert: `test-one-answer-may-recheck-and-orphan-one-child`, `trace-test-others` (its recorded tests, run alone) |
| `m3-others-lost-judged-before` | `techo-queue.el` | killed | queue-ert: `trace-test-others` (its recorded tests, run alone) |
| `m3-orphaning-not-after-answers` | `techo-queue.el` | killed | queue-ert: `test-one-answer-may-recheck-and-orphan-one-child`, `trace-test-others` (its recorded tests, run alone) |
| `m3-orphaning-not-after-commands` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-on-a-node-lost-is-orphaned-at-once` (its recorded tests, run alone) |
| `m3-subject-never-orphaned` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-on-a-node-lost-is-orphaned-at-once` (its recorded tests, run alone) |
| `m3-fact-make-refused-missed` | `techo-queue.el` | killed | queue-ert: `test-a-make-its-parent-refuses-makes-nothing`, `test-a-parent-whose-delete-is-out-takes-nothing-into-it`, `trace-test-states` (its recorded tests, run alone) |
| `m3-fact-make-waits-on-lost-missed` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-on-a-node-lost-is-orphaned-at-once` (its recorded tests, run alone) |
| `m3-fact-promotion-refused` | `techo-queue.el` | killed | queue-ert: `test-a-make-its-parent-refuses-makes-nothing`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-fact-command-refused-missed` | `techo-queue.el` | killed | queue-ert: `test-precheck-a-purge-and-a-node-gone`, `trace-test-user-facts` (its recorded tests, run alone) |
| `m3-fact-command-waits-on-lost-missed` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-on-a-node-lost-is-orphaned-at-once` (its recorded tests, run alone) |
| `m3-fact-folder-purge-waits-on-lost-missed` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-on-a-node-lost-is-orphaned-at-once` (its recorded tests, run alone) |
| `m3-fact-refused-step-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-states`, `trace-test-user-facts` (its recorded tests, run alone) |
| `m3-fact-orphaned-review-missed` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-orphan-keeps-its-other-steps`, `trace-test-states`, `trace-test-user-facts` (its recorded tests, run alone) |
| `m3-fact-has-base-missed` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-orphan-keeps-its-other-steps`, `trace-test-states`, `trace-test-user-facts` (its recorded tests, run alone) |
| `m3-fact-never-sent-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-states`, `trace-test-user-facts` (its recorded tests, run alone) |
| `m3-fact-identity-review-missed` | `techo-queue.el` | killed | queue-ert: `test-a-create-dropped-in-review-orphans-its-promoted-note`, `trace-test-states`, `trace-test-user-facts` (its recorded tests, run alone) |
| `m3-fact-unresolved-review-missed` | `techo-queue.el` | killed | queue-ert: `test-a-create-in-review-cancelled-orphans-what-waits-at-rest`, `test-a-step-finds-each-record-by-its-id`, `trace-test-others` (its recorded tests, run alone) |
| `m3-fact-depended-on-missed` | `techo-queue.el` | killed | queue-ert: `trace-test-states`, `trace-test-user-facts` (its recorded tests, run alone) |
| `m3-fact-frozen-missed` | `techo-queue.el` | killed | queue-ert: `test-a-create-cancelled-in-flight-keeps-its-given-up-ids`, `test-a-create-cancelled-in-flight-runs-to-its-answer`, `test-a-create-in-review-cancelled-orphans-what-waits-at-rest` (its recorded tests, run alone) |
| `m3-fact-head-gone-missed` | `techo-queue.el` | killed | queue-ert: `test-a-resolution-of-a-node-gone` (its recorded tests, run alone) |
| `m3-fact-resolve-purge-queued-missed` | `techo-queue.el` | killed | queue-ert: `test-a-resolution-of-a-node-gone` (its recorded tests, run alone) |
| `m3-fact-has-children-review-missed` | `techo-queue.el` | killed | queue-ert: `test-a-resolution-of-has-children-lets-the-purge-go-on` (its recorded tests, run alone) |
| `m3-fact-true-base-held-missed` | `techo-queue.el` | killed | queue-ert: `test-a-settled-review-is-dispatched-as-its-recheck`, `trace-test-recheck-facts`, `trace-test-states` (its recorded tests, run alone) |
| `m3-fact-others-as-any-event` | `techo-queue.el` | killed | queue-ert: `test-another-nodes-event-knows-only-a-landing-taken`, `trace-test-other-facts`, `trace-test-states` (its recorded tests, run alone) |
| `m3-fact-others-no-landing` | `techo-queue.el` | killed | queue-ert: `test-another-nodes-event-knows-only-a-landing-taken` (its recorded tests, run alone) |
| `m3-events-one-short` | `techo-queue.el` | killed | queue-ert: `test-a-recheck-is-read-not-sent`, `test-a-settled-review-is-dispatched-as-its-recheck`, `trace-test-every-event` (its recorded tests, run alone) |
| `m3-new-record-not-written` | `techo-queue.el` | killed | queue-ert: `test-a-make-its-parent-refuses-makes-nothing`, `test-a-step-queued-on-a-node-lost-is-orphaned-at-once`, `trace-test-outcomes` (its recorded tests, run alone) |
| `m3-resolve-reads-no-head` | `techo-queue.el` | killed | queue-ert: `trace-test-reads` (its recorded tests, run alone) |
| `m3-take-others-unnamed` | `techo-queue.el` | killed | queue-ert: `test-a-create-dropped-in-review-orphans-its-promoted-note`, `test-a-create-in-review-cancelled-orphans-what-waits-at-rest`, `test-a-move-children-answer-rechecks-each-child-under-the-folder` (its recorded tests, run alone) |
| `m3-ready-before-the-parent-is-made` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-create-waits-for-its-parent`, `test-eligible-a-promotions-content-waits-for-its-task`, `test-eligible-only-a-move-waiting-is-passed` (its recorded tests, run alone) |
| `m3-move-never-waits` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-move-waits-and-lets-content-pass`, `test-eligible-a-trashed-parent-is-not-ready`, `test-eligible-only-a-move-waiting-is-passed` (its recorded tests, run alone) |
| `m3-children-never-wait` | `techo-queue.el` | killed | queue-ert: `test-eligible-only-a-move-waiting-is-passed` (its recorded tests, run alone) |
| `m3-promotion-waits-for-the-record-only` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-promotions-content-waits-for-its-task`, `test-eligible-only-a-step-that-may-go-passes-a-move` (its recorded tests, run alone) |
| `m3-passing-widened` | `techo-queue.el` | killed | queue-ert: `test-eligible-only-a-move-waiting-is-passed` (its recorded tests, run alone) |
| `m3-any-waiting-step-passed` | `techo-queue.el` | killed | queue-ert: `test-eligible-only-a-move-waiting-is-passed` (its recorded tests, run alone) |
| `m3-waiting-step-blocks-nothing` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-create-waits-for-its-parent`, `test-eligible-a-held-step-lets-an-untrash-or-a-purge-pass`, `test-eligible-a-promotions-content-waits-for-its-task` (its recorded tests, run alone) |
| `m3-slot-jumps-the-queue` | `techo-queue.el` | killed | queue-ert: `test-cancels-and-a-retry-no-model-met`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-refusal-not-blocking` | `techo-queue.el` | killed | queue-ert: `test-a-refusal-gives-up-every-id`, `trace-test-others`, `trace-test-outcomes` (its recorded tests, run alone) |
| `m3-201-not-applied` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-answered-owes-its-trash-and-no-slot`, `test-answer-event-names-what-the-answer-says`, `trace-test-answer-events` (its recorded tests, run alone) |
| `m3-command-answer-keeps-the-old-revision` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `m3-base-takes-the-latest-save` | `techo-queue.el` | killed | queue-ert: `test-an-ask-adopts-the-request-found`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-purge-204-dead` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-gone-always-purged` | `techo-queue.el` | killed | queue-ert: `test-a-resolution-of-a-node-gone`, `trace-test-others`, `trace-test-outcomes` (its recorded tests, run alone) |
| `m3-replay-at-r-recovers` | `techo-queue.el` | killed | queue-ert: `test-a-replay-without-its-body-keeps-the-prose`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-late-answer-ignored` | `techo-queue.el` | killed | queue-ert: `test-a-late-replay-past-its-write-at-rest-reads-the-true-base`, `test-a-late-replay-past-its-write-is-marked-at-its-revision`, `test-a-replay-without-a-prose-the-core-holds-stops` (its recorded tests, run alone) |
| `m3-move-keeps-a-copy` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-outcomes`, `trace-test-read-facts` (its recorded tests, run alone) |
| `m3-task-command-keeps-no-copy` | `techo-queue.el` | killed | queue-ert: `trace-test-answer-facts`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-purged-replay-dead` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-create-412-skips-rule-9` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-rule-9-landed-mark-ignored` | `techo-queue.el` | killed | queue-ert: `test-a-landing-learnt-is-the-true-base-of-the-lookup` (its recorded tests, run alone) |
| `m3-rebase-conflict-drops-steps` | `techo-queue.el` | killed | queue-ert: `test-a-table-at-odds-with-the-core-is-a-stop`, `test-decide-a-review-clears-settled`, `test-rebase-a-field-changed-both-ways-is-reviewed` (its recorded tests, run alone) |
| `m3-prose-conflict-keeps-ours` | `techo-queue.el` | killed | queue-ert: `test-a-lookup-found-and-reviewed-drops-only-its-given-ups`, `test-decide-a-review-clears-settled`, `trace-test-outcomes` (its recorded tests, run alone) |
| `m3-has-children-ignored` | `techo-queue.el` | killed | queue-ert: `trace-test-others`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-has-children-rests-refused` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-states`, `trace-test-values` (its recorded tests, run alone) |
| `m3-reloop-without-untrash` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `m3-folder-purge-trashes-first` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-on-a-node-lost-is-orphaned-at-once`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-folder-purge-without-the-loop` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-on-a-node-lost-is-orphaned-at-once`, `trace-test-outcomes`, `trace-test-step-records` (its recorded tests, run alone) |
| `m3-watch-takes-unknown-as-final` | `techo-queue.el` | killed | queue-ert: `test-an-ask-adopts-the-request-found` (its recorded tests, run alone) |
| `m3-settled-review-not-rechecked` | `techo-queue.el` | killed | queue-ert: `test-a-settled-review-is-dispatched-as-its-recheck`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-cancel-unresolved-dropped` | `techo-queue.el` | killed | queue-ert: `test-a-create-in-review-cancelled-orphans-what-waits-at-rest`, `test-a-step-finds-each-record-by-its-id`, `trace-test-others` (its recorded tests, run alone) |
| `m3-cancel-identity-watched` | `techo-queue.el` | killed | queue-ert: `test-a-create-dropped-in-review-orphans-its-promoted-note`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-write-carries-the-synced-mark` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-step-records`, `trace-test-values` (its recorded tests, run alone) |
| `m3-hold-skipped` | `techo-queue.el` | killed | queue-ert: `test-a-restore-asks-every-landing-anew`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-as-it-was-on-revision-only` | `techo-queue.el` | killed | queue-ert: `trace-test-outcomes`, `trace-test-read-facts`, `trace-test-states` (its recorded tests, run alone) |
| `m3a4-same-node-ignores-the-content-type` | `techo-queue.el` | killed | queue-ert: `test-same-node-compares-content-type-and-props` (its recorded tests, run alone) |
| `m3a4-same-node-ignores-the-props` | `techo-queue.el` | killed | queue-ert: `test-same-node-compares-content-type-and-props` (its recorded tests, run alone) |
| `m3a4-note-node-without-its-title` | `techo-queue.el` | killed | queue-ert: `test-a-note-node-is-the-core-s-node` (its recorded tests, run alone) |
| `m3a4-note-view-no-create-step` | `techo-queue.el` | killed | queue-ert: `test-a-note-view-queues-its-create-till-it-is-frozen` (its recorded tests, run alone) |
| `m3a4-note-view-slot-always-queued` | `techo-queue.el` | killed | queue-ert: `test-a-note-view-queues-its-content-slot-while-pending` (its recorded tests, run alone) |
| `m3a4-note-view-frozen-step-queued` | `techo-queue.el` | killed | queue-ert: `test-a-note-view-queues-its-content-slot-while-pending`, `test-a-note-view-queues-its-create-till-it-is-frozen` (its recorded tests, run alone) |
| `m3a4-note-view-create-after-its-answer` | `techo-queue.el` | killed | queue-ert: `test-a-note-view-queues-its-create-till-it-is-frozen` (its recorded tests, run alone) |
| `m3a4-note-states-not-the-queue-s` | `techo-queue.el` | killed | queue-ert: `test-a-note-view-maps-every-machine-state` (its recorded tests, run alone) |
| `m3a4-note-states-waiting-at-rest` | `techo-queue.el` | killed | queue-ert: `test-a-note-view-queues-its-content-slot-while-pending` (its recorded tests, run alone) |
| `m3a4-note-view-attempt-not-the-request` | `techo-queue.el` | killed | queue-ert: `test-a-note-view-queues-its-create-till-it-is-frozen` (its recorded tests, run alone) |
| `m3-index-unused` | `techo-queue.el` | killed | queue-ert: `test-a-step-finds-each-record-by-its-id` (its recorded tests, run alone) |
| `m3-take-unindexed` | `techo-queue.el` | killed | queue-ert: `test-a-step-finds-each-record-by-its-id` (its recorded tests, run alone) |
| `m3-others-unindexed` | `techo-queue.el` | killed | queue-ert: `test-a-step-finds-each-record-by-its-id` (its recorded tests, run alone) |
| `m3-given-takes-absent-as-nil` | `techo-queue.el` | killed | queue-ert: `test-a-command-missing-a-datum-stops` (its recorded tests, run alone) |
| `m3-save-content-not-given-taken` | `techo-queue.el` | killed | queue-ert: `test-a-command-missing-a-datum-stops` (its recorded tests, run alone) |
| `m3-move-arg-not-given-taken` | `techo-queue.el` | killed | queue-ert: `test-a-command-missing-a-datum-stops` (its recorded tests, run alone) |
| `m3-fact-move-arg-not-given-taken` | `techo-queue.el` | killed | queue-ert: `test-a-command-missing-a-datum-stops` (its recorded tests, run alone) |
| `m3-promotion-task-not-given-taken` | `techo-queue.el` | killed | queue-ert: `test-a-command-missing-a-datum-stops` (its recorded tests, run alone) |
| `m3-make-parent-not-given-taken` | `techo-queue.el` | killed | queue-ert: `test-a-command-missing-a-datum-stops` (its recorded tests, run alone) |
| `m3-fact-make-parent-not-given-taken` | `techo-queue.el` | killed | queue-ert: `test-a-command-missing-a-datum-stops` (its recorded tests, run alone) |
| `m3-make-task-not-given-taken` | `techo-queue.el` | killed | queue-ert: `test-a-command-missing-a-datum-stops` (its recorded tests, run alone) |
| `m3-seq-defaults-to-zero` | `techo-queue.el` | killed | queue-ert: `test-a-held-create-found-reads-revision-one`, `test-a-held-lookup-asks-each-given-up-id-first`, `test-a-held-lookup-unknown-asks-the-next` (its recorded tests, run alone) |
| `m3-effects-seq-defaults-to-zero` | `techo-queue.el` | killed | queue-ert: `test-a-held-create-found-reads-revision-one`, `test-a-held-lookup-asks-each-given-up-id-first`, `test-a-held-lookup-unknown-asks-the-next` (its recorded tests, run alone) |
| `m3-seq-check-takes-none` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-with-no-counter-stops` (its recorded tests, run alone) |
| `m3-queue-step-counter-unchecked` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-with-no-counter-stops` (its recorded tests, run alone) |
| `m3-slot-counter-unchecked` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-with-no-counter-stops` (its recorded tests, run alone) |
| `m3-trash-counter-unchecked` | `techo-queue.el` | killed | queue-ert: `test-a-step-queued-with-no-counter-stops` (its recorded tests, run alone) |
| `m3-others-one-event-a-node` | `techo-queue.el` | killed | queue-ert: `test-one-answer-may-recheck-and-orphan-one-child` (its recorded tests, run alone) |
| `m3-others-orphan-twice` | `techo-queue.el` | killed | queue-ert: `test-a-create-in-review-cancelled-orphans-what-waits-at-rest`, `test-a-step-finds-each-record-by-its-id`, `trace-test-others` (its recorded tests, run alone) |
| `m3-orphan-late-taken` | `techo-queue.el` | killed | queue-ert: `test-a-late-orphan-stops` (its recorded tests, run alone) |
| `m3-orphan-due-any-state` | `techo-queue.el` | killed | queue-ert: `test-a-late-orphan-stops` (its recorded tests, run alone) |
| `m3-orphan-due-ignores-the-cancelled` | `techo-queue.el` | killed | queue-ert: `test-a-late-orphan-stops`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3-orphan-due-ignores-the-promotion` | `techo-queue.el` | killed | queue-ert: `test-a-late-orphan-stops` (its recorded tests, run alone) |
| `r-cancel-orphaned-drops-every-step` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-orphan-keeps-its-other-steps` (its recorded tests, run alone) |
| `r-resolve-forgets-the-cancelled-trash` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-resolved-owes-its-trash`, `test-a-step-queued-with-no-counter-stops` (its recorded tests, run alone) |
| `r-resolve-drops-the-owed-trash` | `techo-queue.el` | killed | queue-ert: `test-a-cancelled-create-resolved-owes-its-trash` (its recorded tests, run alone) |
| `r-precheck-move-into-a-delete-out` | `techo-queue.el` | killed | queue-ert: `test-a-parent-whose-delete-is-out-takes-nothing-into-it` (its recorded tests, run alone) |
| `r-make-under-a-delete-out` | `techo-queue.el` | killed | queue-ert: `test-a-parent-whose-delete-is-out-takes-nothing-into-it` (its recorded tests, run alone) |
| `r-cancel-frozen-forgets-the-given-up` | `techo-queue.el` | killed | queue-ert: `test-a-create-cancelled-in-flight-keeps-its-given-up-ids` (its recorded tests, run alone) |
| `r-others-cancel-only-when-kept` | `techo-queue.el` | killed | queue-ert: `test-a-create-dropped-in-review-orphans-its-promoted-note` (its recorded tests, run alone) |
| `m3-others-recheck-names-no-folder` | `techo-queue.el` | killed | queue-ert: `test-a-move-children-answer-rechecks-each-child-under-the-folder`, `test-one-answer-may-recheck-and-orphan-one-child`, `trace-test-others` (its recorded tests, run alone) |
| `m3-recheck-frozen` | `techo-queue.el` | killed | queue-ert: `test-a-recheck-step-is-never-frozen` (its recorded tests, run alone) |
| `m3b1-orphan-that-sent-dropped-not-watched` | `techo-queue.el` | killed | queue-ert: `test-an-orphaned-create-that-sent-is-watched-or-dropped`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3b1-save-in-watch-sent` | `techo-queue.el` | killed | queue-ert: `test-a-watched-create-keeps-a-save-and-refuses-a-command`, `trace-test-outcomes`, `trace-test-states` (its recorded tests, run alone) |
| `m3d3-link-frozen-before-an-end-s-create-is-answered` | `techo-queue.el` | killed | queue-ert: `test-twin-a-link-waits-for-both-ends` (its recorded tests, run alone) |
| `m3d3-an-end-with-no-record-waits` | `techo-queue.el` | killed | queue-ert: `test-twin-a-link-waits-for-both-ends` (its recorded tests, run alone) |
| `m3d3-new-link-sent-to-a-trashed-base` | `techo-queue.el` | killed | queue-ert: `test-twin-a-new-link-to-a-trashed-base-is-held` (its recorded tests, run alone) |
| `m3d3-opposite-request-frozen-while-one-is-out` | `techo-queue.el` | killed | queue-ert: `test-twin-a-held-edge-is-looked-up-then-sent-again`, `test-twin-the-opposite-request-waits-for-the-answer` (its recorded tests, run alone) |
| `m3d3-held-edge-sent-with-its-ends-as-they-were` | `techo-queue.el` | killed | queue-ert: `test-twin-a-link-refused-wrong-state-is-held-until-an-end-changes`, `test-twin-a-link-to-a-trashed-end-is-held-or-present-whichever-is-judged-first` (its recorded tests, run alone) |
| `m3d3-edge-sent-while-a-sync-is-due` | `techo-queue.el` | killed | queue-ert: `test-edge-nothing-is-frozen-while-a-sync-is-due` (its recorded tests, run alone) |
| `m3d3-resend-takes-a-new-id` | `techo-queue.el` | killed | queue-ert: `test-edge-a-resend-carries-the-same-id`, `test-twin-a-held-edge-is-looked-up-then-sent-again` (its recorded tests, run alone) |
| `m3d3-freeze-takes-an-id-sent-already` | `techo-queue.el` | killed | queue-ert: `test-edge-a-resend-carries-the-same-id` (its recorded tests, run alone) |
| `m3d3-held-request-sent-before-its-lookup` | `techo-queue.el` | killed | queue-ert: `test-twin-a-held-edge-is-looked-up-then-sent-again` (its recorded tests, run alone) |
| `m3d3-intent-for-a-member-that-did-not-change` | `techo-queue.el` | killed | queue-ert: `test-edge-intents-are-the-saves-difference`, `test-twin-a-head-adopted-from-another-client-gives-no-intents` (its recorded tests, run alone) |
| `m3d3-self-link-intent-made` | `techo-queue.el` | killed | queue-ert: `test-twin-related-is-born-at-the-save-and-a-self-link-is-refused` (its recorded tests, run alone) |
| `m3d3-link-404-taken-as-present` | `techo-queue.el` | killed | queue-ert: `test-twin-a-link-404-makes-the-edge-moot` (its recorded tests, run alone) |
| `m3d3-answer-to-another-request-taken` | `techo-queue.el` | killed | queue-ert: `test-edge-an-answer-set-aside-changes-nothing` (its recorded tests, run alone) |
| `m3d3-answer-set-aside-for-its-mark-taken` | `techo-queue.el` | killed | queue-ert: `test-edge-an-answer-set-aside-changes-nothing` (its recorded tests, run alone) |
| `m3d3-lookup-found-sent-again` | `techo-queue.el` | killed | queue-ert: `test-twin-a-held-edge-is-looked-up-then-sent-again` (its recorded tests, run alone) |
| `m3d3-moot-never-made` | `techo-queue.el` | killed | queue-ert: `test-twin-an-edge-to-a-lost-end-is-moot` (its recorded tests, run alone) |
| `m3d3-late-copy-not-queued-again` | `techo-queue.el` | killed | queue-ert: `test-twin-a-late-copy-can-undo-a-later-request-and-its-id-is-recorded` (its recorded tests, run alone) |
| `m3d3-peer-change-undone` | `techo-queue.el` | killed | queue-ert: `test-edge-a-peers-item-is-the-servers-word`, `test-twin-a-head-adopted-from-another-client-gives-no-intents` (its recorded tests, run alone) |
| `m3d3-own-change-in-the-feed-taken-as-a-late-copy` | `techo-queue.el` | killed | queue-ert: `test-edge-our-own-change-in-the-feed-is-no-news` (its recorded tests, run alone) |
| `m3d3-own-change-judged-by-the-ack` | `techo-queue.el` | killed | queue-ert: `test-edge-an-item-while-a-request-is-out-asks-for-a-read`, `test-edge-our-own-change-in-the-feed-is-no-news` (its recorded tests, run alone) |
| `m3d3-unchanged-answer-not-recorded` | `techo-queue.el` | killed | queue-ert: `test-edge-an-item-while-a-request-is-out-asks-for-a-read`, `test-twin-a-late-copy-can-undo-a-later-request-and-its-id-is-recorded` (its recorded tests, run alone) |
| `m3d3-applied-answer-leaves-the-hold` | `techo-queue.el` | killed | queue-ert: `test-edge-an-answer-ends-rule-5-s-hold` (its recorded tests, run alone) |
| `m3d3-moot-answer-leaves-the-hold` | `techo-queue.el` | killed | queue-ert: `test-edge-an-answer-ends-rule-5-s-hold` (its recorded tests, run alone) |
| `m3d3-held-answer-leaves-the-hold` | `techo-queue.el` | killed | queue-ert: `test-edge-an-answer-ends-rule-5-s-hold` (its recorded tests, run alone) |
| `m3d3-lookup-found-always-present` | `techo-queue.el` | killed | queue-ert: `test-edge-a-lookup-found-of-an-unlink-is-absent` (its recorded tests, run alone) |
| `m3d3-edge-of-another-type-taken` | `techo-queue.el` | killed | queue-ert: `test-edge-one-target-of-two-types-is-two-edges` (its recorded tests, run alone) |
| `m3d3-moot-link-never-asked-again` | `techo-queue.el` | killed | queue-ert: `test-edge-a-moot-link-asked-for-again-goes`, `test-edge-an-answer-ends-rule-5-s-hold` (its recorded tests, run alone) |
| `m3d3-moot-reopened-with-an-end-lost` | `techo-queue.el` | killed | queue-ert: `test-edge-an-edge-to-a-lost-end-stays-moot` (its recorded tests, run alone) |
| `m3d3-item-while-out-asks-no-read` | `techo-queue.el` | killed | queue-ert: `test-edge-an-item-while-a-request-is-out-asks-for-a-read` (its recorded tests, run alone) |
| `m3d3-sent-before-the-read` | `techo-queue.el` | killed | queue-ert: `test-edge-an-item-while-a-request-is-out-asks-for-a-read` (its recorded tests, run alone) |
| `m3d3-landing-in-the-feed-not-taken` | `techo-queue.el` | killed | queue-ert: `test-edge-its-landing-in-the-feed-settles-it` (its recorded tests, run alone) |
| `m3d4-retry-leaves-a-held-edge-held` | `techo-queue.el` | killed | queue-ert: `test-edge-a-retry-ends-a-hold-or-a-moot` (its recorded tests, run alone) |
| `m3d4-retry-reopens-a-moot-edge-to-a-lost-end` | `techo-queue.el` | killed | queue-ert: `test-edge-a-retry-ends-a-hold-or-a-moot` (its recorded tests, run alone) |
| `m3d4-cancel-drops-a-wish-whose-request-is-out` | `techo-queue.el` | killed | queue-ert: `test-edge-a-cancel-drops-an-unmet-wish-with-nothing-out` (its recorded tests, run alone) |
| `m3d4-refused-link-sent-again` | `techo-queue.el` | killed | queue-ert: `test-edge-an-answer-no-rule-takes-rests-it-moot` (its recorded tests, run alone) |
| `m3e3-held-passed-by-any-step` | `techo-queue.el` | killed | queue-ert: `test-eligible-a-held-step-lets-an-untrash-or-a-purge-pass`, `test-twin-a-purge-does-not-pass-a-held-step-with-its-own-loop-ahead`, `test-twin-a-step-on-a-trashed-base-is-held-and-untrash-releases-it` (its recorded tests, run alone) |
| `m3e3-life-ahead-of-content` | `techo-queue.el` | killed | queue-ert: `test-a-note-s-lifecycle-step-follows-its-content` (its recorded tests, run alone) |
| `m3e3-refused-life-step-kept` | `techo-queue.el` | killed | queue-ert: `test-a-refused-lifecycle-step-is-the-one-the-wish-asks-for` (its recorded tests, run alone) |
| `m3e3-dead-save-dropped` | `techo-queue.el` | killed | queue-ert: `test-a-dead-node-takes-a-save-and-queues-nothing`, `trace-test-a-save-on-a-dead-node-replays`, `trace-test-outcomes` (its recorded tests, run alone) |
