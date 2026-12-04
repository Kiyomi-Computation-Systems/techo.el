# Machine tables, design note, trace export and models: mutation evidence

Mutants of [techo-machine.el](../techo-machine.el), its step function and its three
tables, of [machines.md](machines.md), of the trace export,
[machine_traces.py](machine_traces.py), and of the three models it watches, each
run against the machines' ERT, [techo-machine-test.el](../test/techo-machine-test.el)
(the static checks, the replay of every named trace, the explored keys, the
witnessed literals and the note's lists), then the export's own check that
regenerating the named traces gives the committed files, then the check that the
table generator, [machine_tables.py](machine_tables.py), gives the committed
tables. Table and note mutants run against the ERT alone: the generator owns the
tables, and its check would catch any edit by comparison alone.

100 mutants: 96 killed, 4 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `techo-machine-test.el` 38 tests; `machine_traces.py --check` passes; `machine_tables.py --check` passes.

## Survivors

| Mutant | File | Left to |
|---|---|---|
| `X3-never-sent-counts-freezes` | `.plans/machine_traces.py` | equivalent: a node is cancelled this way only with no base, so only its create can have been frozen, and every freeze of a create counts; with no freeze counted nothing is frozen or given up. |
| `X4-trash-owed-ignores-a-queued-trash` | `.plans/machine_traces.py` | unreached: no named trace, and no transition of the explorations, answers a cancelled create's step while a trash of it is already queued (the explored keys' check passes on it too, run 2026-12-03). Left to a named trace in M1. |
| `generator-merge-any-literal` | `.plans/machine_tables.py` | unreached: on the committed traces no two rows of one outcome differ in one literal of two different facts, so the wider merge never fires and the tables are the same. |
| `create-revision-acknowledges-any-maker` | `.plans/check-note-create.py` | the explored keys' check in make check-models kills it (create-explored.json out of date, run 2026-12-03); no named trace reads revision 1 of a node a given-up ID made while the server folded the tags. Left to a named trace in M1. |

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `create-next-changed` | `techo-machine.el` | killed | techo-machine-test.el: `create-explored-agree`, `create-replay` (run against techo-machine-test.el alone) |
| `create-effect-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `create-explored-agree`, `create-replay` (run against techo-machine-test.el alone) |
| `create-effect-added` | `techo-machine.el` | killed | techo-machine-test.el: `create-explored-agree`, `create-replay` (run against techo-machine-test.el alone) |
| `create-effects-swapped` | `techo-machine.el` | killed | techo-machine-test.el: `create-explored-agree`, `create-replay` (run against techo-machine-test.el alone) |
| `create-row-removed` | `techo-machine.el` | killed | techo-machine-test.el: `create-not-covered-listed`, `create-replay` (run against techo-machine-test.el alone) |
| `create-guard-inverted` | `techo-machine.el` | killed | techo-machine-test.el: `create-deterministic`, `create-explored-agree`, `create-not-covered-listed` and 2 more (run against techo-machine-test.el alone) |
| `T1-create-literal-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `create-explored-agree` (run against techo-machine-test.el alone) |
| `create-own-write-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `create-deterministic`, `create-explored-agree`, `create-replay` and 1 more (run against techo-machine-test.el alone) |
| `create-budget-left-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `create-deterministic`, `create-explored-agree`, `create-replay` and 1 more (run against techo-machine-test.el alone) |
| `create-state-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `create-explored-agree`, `create-replay`, `create-rows-well-formed` (run against techo-machine-test.el alone) |
| `create-fact-unused` | `techo-machine.el` | killed | techo-machine-test.el: `create-vocabulary-used` (run against techo-machine-test.el alone) |
| `create-effect-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `create-effects-declared` (run against techo-machine-test.el alone) |
| `create-row-unused` | `techo-machine.el` | killed | techo-machine-test.el: `create-rows-exercised` (run against techo-machine-test.el alone) |
| `create-stages-not-exclusive` | `techo-machine.el` | killed | techo-machine-test.el: `create-deterministic` (run against techo-machine-test.el alone) |
| `create-merging-unreachable` | `techo-machine.el` | killed | techo-machine-test.el: `create-explored-agree`, `create-reachable`, `create-replay` (run against techo-machine-test.el alone) |
| `upload-next-changed` | `techo-machine.el` | killed | techo-machine-test.el: `upload-explored-agree`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-effect-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-explored-agree`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-effect-added` | `techo-machine.el` | killed | techo-machine-test.el: `upload-explored-agree`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-effects-swapped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-explored-agree`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-row-removed` | `techo-machine.el` | killed | techo-machine-test.el: `upload-not-covered-listed`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-guard-inverted` | `techo-machine.el` | killed | techo-machine-test.el: `upload-deterministic`, `upload-explored-agree`, `upload-not-covered-listed` and 2 more (run against techo-machine-test.el alone) |
| `upload-given-up-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-explored-agree`, `upload-not-covered-listed` (run against techo-machine-test.el alone) |
| `upload-echo-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-deterministic`, `upload-explored-agree`, `upload-replay` and 1 more (run against techo-machine-test.el alone) |
| `upload-landed-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-explored-agree`, `upload-not-covered-listed` (run against techo-machine-test.el alone) |
| `upload-state-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `upload-explored-agree`, `upload-replay`, `upload-rows-well-formed` (run against techo-machine-test.el alone) |
| `upload-effect-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `upload-effects-declared` (run against techo-machine-test.el alone) |
| `upload-stopped-unreachable` | `techo-machine.el` | killed | techo-machine-test.el: `upload-reachable`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-state-unused` | `techo-machine.el` | killed | techo-machine-test.el: `upload-design-vocabulary`, `upload-reachable`, `upload-vocabulary-used` (run against techo-machine-test.el alone) |
| `upload-groups-not-exclusive` | `techo-machine.el` | killed | techo-machine-test.el: `upload-deterministic` (run against techo-machine-test.el alone) |
| `queue-next-changed` | `techo-machine.el` | killed | techo-machine-test.el: `queue-reachable`, `queue-replay`, `queue-vocabulary-used` (run against techo-machine-test.el alone) |
| `queue-effect-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-explored-agree`, `queue-replay` (run against techo-machine-test.el alone) |
| `queue-effect-added` | `techo-machine.el` | killed | techo-machine-test.el: `queue-explored-agree`, `queue-replay` (run against techo-machine-test.el alone) |
| `queue-effects-swapped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-replay` (run against techo-machine-test.el alone) |
| `queue-row-removed` | `techo-machine.el` | killed | techo-machine-test.el: `queue-not-covered-listed`, `queue-replay` (run against techo-machine-test.el alone) |
| `queue-guard-inverted` | `techo-machine.el` | killed | techo-machine-test.el: `queue-deterministic`, `queue-explored-agree`, `queue-not-covered-listed` and 2 more (run against techo-machine-test.el alone) |
| `T2-queue-literal-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-explored-agree`, `queue-not-covered-listed` (run against techo-machine-test.el alone) |
| `queue-live-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-explored-agree`, `queue-not-covered-listed` (run against techo-machine-test.el alone) |
| `queue-orphaning-ignored` | `techo-machine.el` | killed | techo-machine-test.el: `queue-explored-agree`, `queue-literals-witnessed`, `queue-not-covered-listed` and 2 more (run against techo-machine-test.el alone) |
| `queue-state-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `queue-explored-agree`, `queue-reachable`, `queue-replay` and 1 more (run against techo-machine-test.el alone) |
| `queue-moved-not-exclusive` | `techo-machine.el` | killed | techo-machine-test.el: `queue-deterministic` (run against techo-machine-test.el alone) |
| `queue-effect-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `queue-effects-declared` (run against techo-machine-test.el alone) |
| `negation-ignored` | `techo-machine.el` | killed | techo-machine-test.el: `create-explored-agree`, `create-literals-witnessed`, `create-not-covered-listed` and 13 more |
| `last-literal-ignored` | `techo-machine.el` | killed | techo-machine-test.el: `create-literals-witnessed`, `create-not-covered-listed`, `create-replay` and 11 more |
| `ambiguity-unnoticed` | `techo-machine.el` | killed | techo-machine-test.el: `two-rows-signal` |
| `no-transition-silent` | `techo-machine.el` | killed | techo-machine-test.el: `guards`, `undefined-pair-signals` |
| `effects-shared` | `techo-machine.el` | killed | techo-machine-test.el: `step-is-pure` |
| `facts-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `create-explored-agree`, `create-not-covered-listed`, `create-replay` and 11 more |
| `machine-untested` | `techo-machine.el` | killed | techo-machine-test.el: `every-machine-is-tested` |
| `doc-state-missing` | `.plans/machines.md` | killed | techo-machine-test.el: `create-design-vocabulary` (run against techo-machine-test.el alone) |
| `doc-answer-missing` | `.plans/machines.md` | killed | techo-machine-test.el: `queue-design-vocabulary` (run against techo-machine-test.el alone) |
| `doc-upload-state-missing` | `.plans/machines.md` | killed | techo-machine-test.el: `upload-design-vocabulary` (run against techo-machine-test.el alone) |
| `doc-not-covered-line-dropped` | `.plans/machines.md` | killed | techo-machine-test.el: `create-not-covered-listed` (run against techo-machine-test.el alone) |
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
| `generator-witness-any-outcome` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-prune-ignores-witnesses` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-groups-not-exclusive` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-explored-leaves-rowed` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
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
