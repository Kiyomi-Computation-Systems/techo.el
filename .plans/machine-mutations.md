# Machine tables, design note, trace export and models: mutation evidence

Mutants of [techo-machine.el](../techo-machine.el), its step function and its four
tables (the sync's since round 3 of the M1r2 review), of [machines.md](machines.md), of the trace export,
[machine_traces.py](machine_traces.py), and of the three models it watches, each
run against the machines' ERT, [techo-machine-test.el](../test/techo-machine-test.el)
(the static checks, the replay of every named trace, every named and explored
key taken by one row, the witnessed literals and the note's vocabulary), then the
export's own check that
regenerating the named traces gives the committed files, then the check that the
table generator, [machine_tables.py](machine_tables.py), gives the committed
tables. Table and note mutants run against the ERT alone: the generator owns the
tables, and its check would catch any edit by comparison alone.

165 mutants: 160 killed, 5 survived.

Every mutant ran in its own scratch copy against the whole suite, and
stopped at the first check that failed. A check that did not load, or ran
a different number of tests from the baseline, would have stopped the run.

Baseline: `techo-machine-test.el` 57 tests; `machine_traces.py --check` passes; `machine_tables.py --check` passes.

## Survivors

| Mutant | File | Left to |
|---|---|---|
| `X3-never-sent-counts-freezes` | `.plans/machine_traces.py` | equivalent: a node is cancelled this way only with no base, so only its create can have been frozen, and every freeze of a create counts; with no freeze counted nothing is frozen or given up. |
| `generator-witness-any-outcome` | `.plans/machine_tables.py` | equivalent once every leaf is a row: each literal left after the merge is the one that splits its row from a sibling subtree, whose rows it alone keeps it exclusive of, so the prune keeps it without asking for a witness. |
| `generator-prune-ignores-witnesses` | `.plans/machine_tables.py` | equivalent for the same reason: with every leaf a row, exclusivity alone keeps every literal, so whether the prune asks for a witness changes nothing. |
| `generator-groups-not-exclusive` | `.plans/machine_tables.py` | equivalent since round 5's closure: a literal the prune drops only because a group keeps its row exclusive is true of every key the row then takes, so the closure puts it back, or drops it when a member of its group is in the guard; the tables come out the same. |
| `generator-event-facts-unnamed` | `.plans/machine_tables.py` | equivalent on the tables since M3b (the canary, 2026-12-21): every fact an event's keys hold is named by one of its rows, so the split never runs. It stays for an event that brings such a fact. |

## Killed

| Mutant | File | Verdict | First failing check and tests |
|---|---|---|---|
| `create-next-changed` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-replay` (run against techo-machine-test.el alone) |
| `create-effect-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `create-effects-declared`, `create-every-key-taken`, `create-replay` (run against techo-machine-test.el alone) |
| `create-effect-added` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-replay` (run against techo-machine-test.el alone) |
| `create-effects-swapped` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-replay` (run against techo-machine-test.el alone) |
| `create-row-removed` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-replay` (run against techo-machine-test.el alone) |
| `create-guard-inverted` | `techo-machine.el` | killed | techo-machine-test.el: `create-deterministic`, `create-every-key-taken`, `create-literals-witnessed` (run against techo-machine-test.el alone) |
| `T1-create-literal-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `create-deterministic`, `create-every-key-taken`, `create-replay` (run against techo-machine-test.el alone) |
| `create-own-write-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `create-deterministic`, `create-every-key-taken`, `create-replay` (run against techo-machine-test.el alone) |
| `create-budget-left-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `create-no-row-for-an-unmet-neighbour`, `create-no-row-guesses` (run against techo-machine-test.el alone) |
| `create-state-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-rows-well-formed` (run against techo-machine-test.el alone) |
| `create-fact-unused` | `techo-machine.el` | killed | techo-machine-test.el: `create-vocabulary-used` (run against techo-machine-test.el alone) |
| `create-effect-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `create-effects-declared` (run against techo-machine-test.el alone) |
| `create-row-unused` | `techo-machine.el` | killed | techo-machine-test.el: `create-no-row-guesses`, `create-rows-exercised` (run against techo-machine-test.el alone) |
| `create-stages-not-exclusive` | `techo-machine.el` | killed | techo-machine-test.el: `create-deterministic`, `create-no-row-for-an-unmet-neighbour`, `create-no-row-guesses` (run against techo-machine-test.el alone) |
| `create-explored-stale-answer-moves` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken` (run against techo-machine-test.el alone) |
| `create-explored-too-large-writes-nothing` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken` (run against techo-machine-test.el alone) |
| `create-explored-dispatch-effect-changed` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken` (run against techo-machine-test.el alone) |
| `create-explored-too-large-effects-swapped` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken` (run against techo-machine-test.el alone) |
| `create-explored-row-removed` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken` (run against techo-machine-test.el alone) |
| `create-explored-idle-literal` | `techo-machine.el` | killed | techo-machine-test.el: `create-events-name-their-facts`, `create-literals-witnessed` (run against techo-machine-test.el alone) |
| `create-state-unreached` | `techo-machine.el` | killed | techo-machine-test.el: `create-design-vocabulary`, `create-reachable`, `create-vocabulary-used` (run against techo-machine-test.el alone) |
| `create-closure-literal-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `create-deterministic`, `create-every-key-taken` (run against techo-machine-test.el alone) |
| `upload-next-changed` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken` (run against techo-machine-test.el alone) |
| `upload-effect-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-effect-added` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-effects-swapped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-row-removed` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-guard-inverted` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken`, `upload-literals-witnessed`, `upload-no-row-for-an-unmet-neighbour` and 2 more (run against techo-machine-test.el alone) |
| `upload-given-up-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-no-row-for-an-unmet-neighbour`, `upload-no-row-guesses` (run against techo-machine-test.el alone) |
| `upload-echo-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-no-row-for-an-unmet-neighbour`, `upload-no-row-guesses` (run against techo-machine-test.el alone) |
| `upload-landed-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-deterministic`, `upload-every-key-taken`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-state-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken`, `upload-replay`, `upload-rows-well-formed` (run against techo-machine-test.el alone) |
| `upload-effect-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `upload-effects-declared` (run against techo-machine-test.el alone) |
| `upload-stopped-unreachable` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken`, `upload-reachable`, `upload-replay` (run against techo-machine-test.el alone) |
| `upload-state-unused` | `techo-machine.el` | killed | techo-machine-test.el: `upload-design-vocabulary`, `upload-reachable`, `upload-vocabulary-used` (run against techo-machine-test.el alone) |
| `upload-explored-stale-answer-moves` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken` (run against techo-machine-test.el alone) |
| `upload-explored-save-title-effect-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken` (run against techo-machine-test.el alone) |
| `upload-explored-stale-guard-inverted` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken`, `upload-literals-witnessed`, `upload-no-row-for-an-unmet-neighbour` and 2 more (run against techo-machine-test.el alone) |
| `upload-explored-row-removed` | `techo-machine.el` | killed | techo-machine-test.el: `upload-every-key-taken`, `upload-literals-witnessed` (run against techo-machine-test.el alone) |
| `upload-explored-idle-literal` | `techo-machine.el` | killed | techo-machine-test.el: `upload-events-name-their-facts`, `upload-literals-witnessed` (run against techo-machine-test.el alone) |
| `upload-groups-not-exclusive` | `techo-machine.el` | killed | techo-machine-test.el: `upload-deterministic`, `upload-no-row-for-an-unmet-neighbour`, `upload-no-row-guesses` (run against techo-machine-test.el alone) |
| `upload-mark-old-literal-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-no-row-for-an-unmet-neighbour`, `upload-no-row-guesses` (run against techo-machine-test.el alone) |
| `upload-closure-literal-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `upload-no-row-for-an-unmet-neighbour`, `upload-no-row-guesses` (run against techo-machine-test.el alone) |
| `queue-next-changed` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken`, `queue-reachable`, `queue-replay` and 1 more (run against techo-machine-test.el alone) |
| `queue-effect-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken`, `queue-replay` (run against techo-machine-test.el alone) |
| `queue-effect-added` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken`, `queue-replay` (run against techo-machine-test.el alone) |
| `queue-effects-swapped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken`, `queue-replay` (run against techo-machine-test.el alone) |
| `queue-explored-stale-answer-moves` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken` (run against techo-machine-test.el alone) |
| `queue-explored-idle-literal` | `techo-machine.el` | killed | techo-machine-test.el: `queue-events-name-their-facts`, `queue-literals-witnessed` (run against techo-machine-test.el alone) |
| `queue-explored-carrier-effect-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken`, `queue-replay` (run against techo-machine-test.el alone) |
| `queue-explored-live-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-deterministic`, `queue-every-key-taken`, `queue-replay` (run against techo-machine-test.el alone) |
| `queue-explored-effect-added` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken`, `queue-replay` (run against techo-machine-test.el alone) |
| `queue-row-removed` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken`, `queue-replay` (run against techo-machine-test.el alone) |
| `queue-guard-inverted` | `techo-machine.el` | killed | techo-machine-test.el: `queue-deterministic`, `queue-every-key-taken`, `queue-replay` (run against techo-machine-test.el alone) |
| `T2-queue-literal-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-no-row-for-an-unmet-neighbour`, `queue-no-row-guesses` (run against techo-machine-test.el alone) |
| `queue-live-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-deterministic`, `queue-every-key-taken`, `queue-no-row-for-an-unmet-neighbour` and 1 more (run against techo-machine-test.el alone) |
| `queue-orphaning-ignored` | `techo-machine.el` | killed | techo-machine-test.el: `queue-deterministic`, `queue-every-key-taken`, `queue-replay` (run against techo-machine-test.el alone) |
| `queue-state-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken`, `queue-reachable`, `queue-replay` and 1 more (run against techo-machine-test.el alone) |
| `queue-moved-not-exclusive` | `techo-machine.el` | killed | techo-machine-test.el: `queue-deterministic`, `queue-no-row-for-an-unmet-neighbour`, `queue-no-row-guesses` (run against techo-machine-test.el alone) |
| `queue-effect-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `queue-effects-declared` (run against techo-machine-test.el alone) |
| `queue-closure-literal-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `queue-no-row-for-an-unmet-neighbour`, `queue-no-row-guesses` (run against techo-machine-test.el alone) |
| `sync-stall-never-taken` | `techo-machine.el` | killed | techo-machine-test.el: `sync-every-key-taken`, `sync-replay` (run against techo-machine-test.el alone) |
| `sync-restore-not-fanned-out` | `techo-machine.el` | killed | techo-machine-test.el: `sync-every-key-taken`, `sync-replay` (run against techo-machine-test.el alone) |
| `sync-guard-inverted` | `techo-machine.el` | killed | techo-machine-test.el: `sync-deterministic`, `sync-every-key-taken`, `sync-replay` (run against techo-machine-test.el alone) |
| `sync-unmarked-restored-row-removed` | `techo-machine.el` | killed | techo-machine-test.el: `sync-every-key-taken`, `sync-replay` (run against techo-machine-test.el alone) |
| `sync-answer-while-due-settles` | `techo-machine.el` | killed | techo-machine-test.el: `sync-every-key-taken`, `sync-replay` (run against techo-machine-test.el alone) |
| `sync-state-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `sync-every-key-taken`, `sync-replay`, `sync-rows-well-formed` (run against techo-machine-test.el alone) |
| `sync-fact-unused` | `techo-machine.el` | killed | techo-machine-test.el: `sync-vocabulary-used` (run against techo-machine-test.el alone) |
| `sync-literal-unwitnessed` | `techo-machine.el` | killed | techo-machine-test.el: `sync-events-name-their-facts`, `sync-literals-witnessed` (run against techo-machine-test.el alone) |
| `sync-effect-undeclared` | `techo-machine.el` | killed | techo-machine-test.el: `sync-effects-declared` (run against techo-machine-test.el alone) |
| `sync-state-unreached` | `techo-machine.el` | killed | techo-machine-test.el: `sync-design-vocabulary`, `sync-reachable`, `sync-vocabulary-used` (run against techo-machine-test.el alone) |
| `queue-sends-while-syncing` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken`, `queue-replay` (run against techo-machine-test.el alone) |
| `sync-late-read-after-the-stall-ignored` | `techo-machine.el` | killed | techo-machine-test.el: `sync-every-key-taken`, `sync-replay` (run against techo-machine-test.el alone) |
| `sync-earlier-round-decides` | `techo-machine.el` | killed | techo-machine-test.el: `sync-every-key-taken`, `sync-replay` (run against techo-machine-test.el alone) |
| `sync-closure-literal-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `sync-no-row-for-an-unmet-neighbour`, `sync-no-row-guesses` (run against techo-machine-test.el alone) |
| `sync-stalled-earlier-round-decides` | `techo-machine.el` | killed | techo-machine-test.el: `sync-every-key-taken`, `sync-replay` (run against techo-machine-test.el alone) |
| `queue-restore-holds-a-read-with-no-landing` | `techo-machine.el` | killed | techo-machine-test.el: `queue-every-key-taken` (run against techo-machine-test.el alone) |
| `negation-ignored` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-no-row-guesses`, `create-replay` and 14 more |
| `last-literal-ignored` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-no-row-guesses`, `create-replay` and 15 more |
| `ambiguity-unnoticed` | `techo-machine.el` | killed | techo-machine-test.el: `two-rows-signal` |
| `no-transition-silent` | `techo-machine.el` | killed | techo-machine-test.el: `guards`, `undefined-pair-signals` |
| `effects-shared` | `techo-machine.el` | killed | techo-machine-test.el: `step-is-pure` |
| `facts-dropped` | `techo-machine.el` | killed | techo-machine-test.el: `create-every-key-taken`, `create-replay`, `create-rows-exercised` and 11 more |
| `machine-untested` | `techo-machine.el` | killed | techo-machine-test.el: `every-machine-is-tested` |
| `doc-state-missing` | `.plans/machines.md` | killed | techo-machine-test.el: `create-design-vocabulary` (run against techo-machine-test.el alone) |
| `doc-answer-missing` | `.plans/machines.md` | killed | techo-machine-test.el: `queue-design-vocabulary` (run against techo-machine-test.el alone) |
| `doc-upload-state-missing` | `.plans/machines.md` | killed | techo-machine-test.el: `upload-design-vocabulary` (run against techo-machine-test.el alone) |
| `doc-sync-state-missing` | `.plans/machines.md` | killed | techo-machine-test.el: `sync-design-vocabulary` (run against techo-machine-test.el alone) |
| `X1-holds-frozen-from-the-outcome` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `X4-trash-owed-ignores-a-queued-trash` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-effects-reordered` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-flag-value-inverted` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-create-head-stem` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-create-413-as-refused` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-create-restart-misnamed` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-upload-tags-as-text` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-resend-unseen` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-slot-uncredited` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-cause-misnamed` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-budget` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-step-own-lost` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-entries-unwatched` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-mark-new-missed` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-upload-held-never-missed` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-upload-base-mark-stale-missed` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-held-as-it-was-missed` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-restored-as-precondition` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-mark-facts-takes-now` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-sync-fields-as-node-effects` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-sync-restore-learned-dropped` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-sync-unmarked-restored-missed` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-sync-read-first-missed` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-fan-out-skips-unchanged` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-syncing-on-sends-missed` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-sync-other-round-missed` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-no-change-cause-skipped` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-node-unnamed` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-after-is-before` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-records-keep-the-node` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-client-after-is-before` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-restore-reads-the-old-sync` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-answer-dropped` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-plain-keeps-defaults` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-purged-head-unshown` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-copies-of-every-node` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-given-up-ids-not-looked-up` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-read-unshown` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-command-dropped` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-resolve-unread` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-folder-dropped` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `export-queue-old-tag-dropped` | `.plans/machine_traces.py` | killed | machine_traces.py --check: `(assertion)` |
| `generator-tie-break-alphabetical` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-tie-last-wins` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-singleton-groups-skipped` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-leaf-takes-two-outcomes` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-merge-any-literal` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-no-merge` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-guard-order-alphabetical` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-closure-off` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-closure-never-splits` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `generator-closure-over-named-facts` | `.plans/machine_tables.py` | killed | machine_tables.py --check: `(assertion)` (run against techo-machine-test.el, machine_tables.py --check alone) |
| `M1-create-refusal-code-unrecorded` | `.plans/check-note-create.py` | killed | machine_traces.py --check: `(assertion)` |
| `M4-create-rebase-keeps-the-old-base` | `.plans/check-note-create.py` | killed | machine_traces.py --check: `(assertion)` |
| `M6-upload-refusal-keeps-no-request` | `.plans/check-note-upload.py` | killed | machine_traces.py --check: `(assertion)` |
| `M8-queue-settle-keeps-settled` | `.plans/check-operations.py` | killed | machine_traces.py --check: `(assertion)` |
| `create-refusal-gives-nothing-up` | `.plans/check-note-create.py` | killed | machine_traces.py --check: `(assertion)` |
| `create-budget-one-late` | `.plans/check-note-create.py` | killed | machine_traces.py --check: `(assertion)` |
| `create-restart-forgets-the-send` | `.plans/check-note-create.py` | killed | machine_traces.py --check: `(assertion)` |
| `create-revision-acknowledges-any-maker` | `.plans/check-note-create.py` | killed | machine_traces.py --check: `(assertion)` |
| `upload-tag-save-keeps-any-ack` | `.plans/check-note-upload.py` | killed | machine_traces.py --check: `(assertion)` |
| `upload-recover-forgets-the-send` | `.plans/check-note-upload.py` | killed | machine_traces.py --check: `(assertion)` |
| `upload-retry-keeps-the-refusal` | `.plans/check-note-upload.py` | killed | machine_traces.py --check: `(assertion)` |
| `upload-canonical-write-any-generation` | `.plans/check-note-upload.py` | killed | machine_traces.py --check: `(assertion)` |
| `queue-freeze-keeps-the-reason` | `.plans/check-operations.py` | killed | machine_traces.py --check: `(assertion)` |
| `queue-412-reads-without-a-true-base` | `.plans/check-operations.py` | killed | machine_traces.py --check: `(assertion)` |
| `queue-gone-never-purged` | `.plans/check-operations.py` | killed | machine_traces.py --check: `(assertion)` |
| `queue-cancel-keeps-a-create-never-sent` | `.plans/check-operations.py` | killed | machine_traces.py --check: `(assertion)` |
| `m1r3-queue-answer-taken-while-syncing` | `.plans/check-operations.py` | killed | machine_traces.py --check: `(assertion)` |
| `queue-move-children-stops-early` | `.plans/check-operations.py` | killed | machine_traces.py --check: `(assertion)` |
| `queue-cancel-trashes-again` | `.plans/check-operations.py` | killed | machine_traces.py --check: `(assertion)` |
