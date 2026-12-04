# Machine tables, design note, trace export and models: mutation evidence

Mutants of [techo-machine.el](../techo-machine.el), its step function and its three
tables, of [machines.md](machines.md), of the trace export,
[machine_traces.py](machine_traces.py), and of the three models it watches, each
run against the machines' ERT, [techo-machine-test.el](../test/techo-machine-test.el)
(the static checks, the replay of every named trace, every named and explored
key taken by one row, the witnessed literals and the note's vocabulary), then the
export's own check that
regenerating the named traces gives the committed files, then the check that the
table generator, [machine_tables.py](machine_tables.py), gives the committed
tables. Table and note mutants run against the ERT alone: the generator owns the
tables, and its check would catch any edit by comparison alone.

116 mutants: 110 killed, 6 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `techo-machine-test.el` 35 tests; `machine_traces.py --check` passes; `machine_tables.py --check` passes.

## Survivors

| Mutant | File | Left to |
|---|---|---|
| `X3-never-sent-counts-freezes` | `.plans/machine_traces.py` | equivalent: a node is cancelled this way only with no base, so only its create can have been frozen, and every freeze of a create counts; with no freeze counted nothing is frozen or given up. |
| `X4-trash-owed-ignores-a-queued-trash` | `.plans/machine_traces.py` | unreached: no named trace, and no transition of the explorations, answers a cancelled create's step while a trash of it is already queued (the explored keys' check passes on it too, run 2026-12-03). Left to a named trace in M1. |
| `generator-witness-any-outcome` | `.plans/machine_tables.py` | equivalent once every leaf is a row: each literal left after the merge is the one that splits its row from a sibling subtree, whose rows it alone keeps it exclusive of, so the prune keeps it without asking for a witness. |
| `generator-prune-ignores-witnesses` | `.plans/machine_tables.py` | equivalent for the same reason: with every leaf a row, exclusivity alone keeps every literal, so whether the prune asks for a witness changes nothing. |
| `generator-merge-any-literal` | `.plans/machine_tables.py` | unreached: on the committed traces no two rows of one outcome differ in one literal of two different facts, so the wider merge never fires and the tables are the same. |
| `create-revision-acknowledges-any-maker` | `.plans/check-note-create.py` | the explored keys' check in make check-models kills it (create-explored.json out of date, run 2026-12-03); no named trace reads revision 1 of a node a given-up ID made while the server folded the tags. Left to a named trace in M1. |

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `create-next-changed` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-replay` (run against techo-machine-test.el alone) |
| `create-effect-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-replay` (run against techo-machine-test.el alone) |
| `create-effect-added` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-replay` (run against techo-machine-test.el alone) |
| `create-effects-swapped` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-replay` (run against techo-machine-test.el alone) |
| `create-row-removed` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-replay` (run against techo-machine-test.el alone) |
| `create-guard-inverted` | `techo-machine.el` | killed | techo-machine-test.el: `create-deterministic`, `create-every-key-taken`, `create-replay` (run against techo-machine-test.el alone) |
| `T1-create-literal-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `create-deterministic`, `create-every-key-taken` (run against techo-machine-test.el alone) |
| `create-own-write-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `create-deterministic`, `create-every-key-taken`, `create-replay` (run against techo-machine-test.el alone) |
| `create-budget-left-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `create-deterministic`, `create-every-key-taken`, `create-replay` (run against techo-machine-test.el alone) |
| `create-state-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-replay`, `create-rows-well-formed` (run against techo-machine-test.el alone) |
| `create-fact-unused` | `techo-machine.el` | killed | techo-machine-test.el: `create-vocabulary-used` (run against techo-machine-test.el alone) |
| `create-effect-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `create-effects-declared` (run against techo-machine-test.el alone) |
| `create-row-unused` | `techo-machine.el` | killed | techo-machine-test.el: `create-rows-exercised` (run against techo-machine-test.el alone) |
| `create-stages-not-exclusive` | `techo-machine.el` | killed | techo-machine-test.el: `create-deterministic` (run against techo-machine-test.el alone) |
| `create-explored-stale-answer-moves` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken` (run against techo-machine-test.el alone) |
| `create-explored-save-writes-nothing` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken` (run against techo-machine-test.el alone) |
| `create-explored-restart-effect-changed` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken` (run against techo-machine-test.el alone) |
| `create-explored-effects-swapped` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken` (run against techo-machine-test.el alone) |
| `create-explored-row-removed` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken` (run against techo-machine-test.el alone) |
| `create-explored-idle-literal` | `techo-machine.el` | killed | techo-machine-test.el: `create-literals-witnessed` (run against techo-machine-test.el alone) |
| `create-merging-unreachable` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-reachable`, `create-replay` (run against techo-machine-test.el alone) |
| `upload-next-changed` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-effect-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-effect-added` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-effects-swapped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-row-removed` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-guard-inverted` | `techo-machine.el` | killed | techo-machine-test.el: `upload-deterministic`, `upload-every-key-taken`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-given-up-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-deterministic`, `upload-every-key-taken` (run against techo-machine-test.el alone) |
| `upload-echo-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-deterministic`, `upload-every-key-taken`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-landed-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-deterministic`, `upload-every-key-taken` (run against techo-machine-test.el alone) |
| `upload-state-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken`, `upload-replay`, `upload-rows-well-formed` (run against techo-machine-test.el alone) |
| `upload-effect-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `upload-effects-declared` (run against techo-machine-test.el alone) |
| `upload-stopped-unreachable` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken`, `upload-reachable`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-state-unused` | `techo-machine.el` | killed | techo-machine-test.el: `upload-design-vocabulary`, `upload-reachable`, `upload-vocabulary-used` (run against techo-machine-test.el alone) |
| `upload-explored-stale-answer-moves` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken` (run against techo-machine-test.el alone) |
| `upload-explored-save-title-effect-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken` (run against techo-machine-test.el alone) |
| `upload-explored-stale-guard-inverted` | `techo-machine.el` | killed | techo-machine-test.el: `upload-deterministic`, `upload-every-key-taken`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-explored-row-removed` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken` (run against techo-machine-test.el alone) |
| `upload-explored-idle-literal` | `techo-machine.el` | killed | techo-machine-test.el: `upload-literals-witnessed` (run against techo-machine-test.el alone) |
| `upload-groups-not-exclusive` | `techo-machine.el` | killed | techo-machine-test.el: `upload-deterministic` (run against techo-machine-test.el alone) |
| `queue-next-changed` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken`, `queue-reachable`, `queue-replay` and 1 more (run against techo-machine-test.el alone) |
| `queue-effect-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken`, `queue-replay` (run against techo-machine-test.el alone) |
| `queue-effect-added` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken`, `queue-replay` (run against techo-machine-test.el alone) |
| `queue-effects-swapped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken`, `queue-replay` (run against techo-machine-test.el alone) |
| `queue-explored-stale-answer-moves` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken` (run against techo-machine-test.el alone) |
| `queue-explored-idle-literal` | `techo-machine.el` | killed | techo-machine-test.el: `queue-literals-witnessed` (run against techo-machine-test.el alone) |
| `queue-explored-carrier-effect-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken` (run against techo-machine-test.el alone) |
| `queue-explored-live-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-deterministic`, `queue-every-key-taken` (run against techo-machine-test.el alone) |
| `queue-explored-effect-added` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken` (run against techo-machine-test.el alone) |
| `queue-row-removed` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken`, `queue-literals-witnessed`, `queue-replay` (run against techo-machine-test.el alone) |
| `queue-guard-inverted` | `techo-machine.el` | killed | techo-machine-test.el: `queue-deterministic`, `queue-every-key-taken`, `queue-replay` (run against techo-machine-test.el alone) |
| `T2-queue-literal-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-deterministic`, `queue-every-key-taken` (run against techo-machine-test.el alone) |
| `queue-live-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-deterministic`, `queue-every-key-taken` (run against techo-machine-test.el alone) |
| `queue-orphaning-ignored` | `techo-machine.el` | killed | techo-machine-test.el: `queue-deterministic`, `queue-every-key-taken`, `queue-replay` (run against techo-machine-test.el alone) |
| `queue-state-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken`, `queue-reachable`, `queue-replay` and 1 more (run against techo-machine-test.el alone) |
| `queue-moved-not-exclusive` | `techo-machine.el` | killed | techo-machine-test.el: `queue-deterministic` (run against techo-machine-test.el alone) |
| `queue-effect-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `queue-effects-declared` (run against techo-machine-test.el alone) |
| `negation-ignored` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-replay`, `create-rows-exercised` and 7 more |
| `last-literal-ignored` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-replay`, `create-rows-exercised` and 8 more |
| `ambiguity-unnoticed` | `techo-machine.el` | killed | techo-machine-test.el: `two-rows-signal` |
| `no-transition-silent` | `techo-machine.el` | killed | techo-machine-test.el: `guards`, `undefined-pair-signals` |
| `effects-shared` | `techo-machine.el` | killed | techo-machine-test.el: `step-is-pure` |
| `facts-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-replay`, `create-rows-exercised` and 8 more |
| `machine-untested` | `techo-machine.el` | killed | techo-machine-test.el: `every-machine-is-tested` |
| `doc-state-missing` | `.plans/machines.md` | killed | techo-machine-test.el: `create-design-vocabulary` (run against techo-machine-test.el alone) |
| `doc-answer-missing` | `.plans/machines.md` | killed | techo-machine-test.el: `queue-design-vocabulary` (run against techo-machine-test.el alone) |
| `doc-upload-state-missing` | `.plans/machines.md` | killed | techo-machine-test.el: `upload-design-vocabulary` (run against techo-machine-test.el alone) |
| `X1-holds-frozen-from-the-outcome` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-effects-reordered` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-flag-value-inverted` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-create-head-stem` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-create-ghost-write-counted` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-create-413-as-refused` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-create-restart-misnamed` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-upload-tags-as-text` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-upload-probe-flag-ignored` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-upload-unknown-as-open` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-resend-unseen` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-slot-uncredited` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-cause-misnamed` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-budget` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-step-own-lost` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-entries-unwatched` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `generator-tie-break-alphabetical` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-tie-last-wins` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-groups-not-exclusive` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-singleton-groups-skipped` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-leaf-takes-two-outcomes` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-no-merge` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-guard-order-alphabetical` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `M1-create-refusal-code-unrecorded` | `.plans/check-note-create.py` | killed | machine_traces.py --check: `(assertion)` |
| `M4-create-rebase-keeps-the-old-base` | `.plans/check-note-create.py` | killed | machine_traces.py --check: `(assertion)` |
| `M6-upload-refusal-keeps-no-request` | `.plans/check-note-upload.py` | killed | machine_traces.py --check: `(assertion)` |
| `M7-upload-probe-budget-one-lower` | `.plans/check-note-upload.py` | killed | machine_traces.py --check: `(assertion)` |
| `M8-queue-settle-keeps-settled` | `.plans/check-operations.py` | killed | machine_traces.py --check: `(assertion)` |
| `M11-create-echo-elsewhere-leaves-fresh` | `.plans/check-note-create.py` | killed | machine_traces.py --check: `(assertion)` |
| `create-refusal-gives-nothing-up` | `.plans/check-note-create.py` | killed | machine_traces.py --check: `(assertion)` |
| `create-budget-one-late` | `.plans/check-note-create.py` | killed | machine_traces.py --check: `(assertion)` |
| `create-restart-forgets-the-send` | `.plans/check-note-create.py` | killed | machine_traces.py --check: `(assertion)` |
| `create-recheck-skips-revision-1` | `.plans/check-note-create.py` | killed | machine_traces.py --check: `(assertion)` |
| `upload-412-final-uncovered` | `.plans/check-note-upload.py` | killed | machine_traces.py --check: `(assertion)` |
| `upload-tag-save-keeps-any-ack` | `.plans/check-note-upload.py` | killed | machine_traces.py --check: `(assertion)` |
| `upload-recover-forgets-the-send` | `.plans/check-note-upload.py` | killed | machine_traces.py --check: `(assertion)` |
| `upload-retry-keeps-the-refusal` | `.plans/check-note-upload.py` | killed | machine_traces.py --check: `(assertion)` |
| `upload-canonical-write-any-generation` | `.plans/check-note-upload.py` | killed | machine_traces.py --check: `(assertion)` |
| `queue-freeze-keeps-the-reason` | `.plans/check-operations.py` | killed | machine_traces.py --check: `(assertion)` |
| `queue-412-reads-without-a-true-base` | `.plans/check-operations.py` | killed | machine_traces.py --check: `(assertion)` |
| `queue-gone-never-purged` | `.plans/check-operations.py` | killed | machine_traces.py --check: `(assertion)` |
| `queue-cancel-keeps-a-create-never-sent` | `.plans/check-operations.py` | killed | machine_traces.py --check: `(assertion)` |
| `queue-move-children-stops-early` | `.plans/check-operations.py` | killed | machine_traces.py --check: `(assertion)` |
