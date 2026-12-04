# Machines as data

Status: **proposed**. Slice 0j of [M0](m0.md): closes V5, the review's "no
link between the Python models and the Elisp", for the create, upload and
queue machines. The incoming core is [not tabled](#incoming-not-tabled): decided
2026-12-03.

[techo-machine.el](../techo-machine.el) is the first production module. Each
machine is a table. `techo-machine-step` reads one: it takes a state and an
event and returns the next state and a list of effects. It does no I/O. The
shell (M1) sends the requests, writes the record, and feeds each answer back
as an event.

## How a table reads

A row is `(STATE EVENT GUARD NEXT EFFECTS)`.

- **State**: the model's control state, by the model's own name.
- **Event**: what happened, by name. An answer is named for what it says
  (`created`, `replayed`, `precondition-failed`…), not for its status code.
- **Facts**: the named guard predicates that hold for this event. A fact
  answers a yes-or-no question about the data the table leaves out, such as
  "is this the live answer?" (`live`) or "did the server store our raw tags
  in another form?" (`tags-acknowledged`). The shell computes every fact of
  the event's kind, live or not; the event carries those that hold, as
  `(NAME . FACTS)`.
- **Guard**: a list of facts and `(not FACT)`s; the row matches when all
  hold. Two rows of one state and event can never both match: one negates a
  fact the other names, or each names a different fact of one `:exclusive`
  group (a stall's stage, rule 9's four outcomes, Decide's four outcomes).
- **Effects**: one per durable field the step writes, named for the value
  written: `set-F` or `clear-F` when the value is a flag, or a value against
  none; `write-F` for any other value. Sorted, then the request sent.

No row matching signals `techo-machine-no-transition`; two would signal
`techo-machine-ambiguous`.

## The three machines

### Create ([note-create.md](note-create.md), [check-note-create.py](check-note-create.py))

<!-- vocabulary create -->
| | |
|---|---|
| States | `empty` `queued` `probing` `creating` `checking` `fetching` `looking` `stalled` `refused` `merging` `review` `established` `handoff` |
| User and shell events | `capture` `save` `flag-set` (another Note's echo) `dispatch` `restart` `resume` `retry` `apply` `recheck` |
| Answers | `created` (201), `replayed`, `precondition-failed` (412), `refused` (400, 409), `too-large` (413), `fault` (503, 500, 504), `unauthorized` (401), `not-found`, `head`, `revision`, `found`, `not-so-far` |
| Effects | a field each: the save, the frozen create, its request ID and covered mark, the base, the head, the tag acknowledgment, may-have-landed, the refusal, the result, the given-up IDs, the outcome and its maker's parent, the flag, the stall's stage, the request count; and `send-create`, `send-probe`, `send-get`, `send-getrev`, `send-lookup` |
<!-- end -->

### Upload ([note-upload.md](note-upload.md), [check-note-upload.py](check-note-upload.py))

<!-- vocabulary upload -->
| | |
|---|---|
| States | `idle` `waiting` `probing` `checking` `fetching` `looking` `stalled` `refused` `merging` `review` `handoff` `dead` `stopped` |
| User and shell events | `save` `save-title` `save-tags` `canonical-write` (the acknowledged tags written back) `flag-set` `dispatch` `recover` (a timeout or a restart) `resume` `retry` `apply` `recheck` |
| Answers | `applied` (200), `replayed`, `precondition-failed`, `refused` (400, 409, wrong_state), `too-large`, `request-id-reused`, `fault`, `unauthorized`, `not-found`, `head`, `revision`, `found`, `not-so-far` |
| Effects | as create's, with the attempt for the frozen create and the text, title, tags and generation for the save; and `send-put` for `send-create` |
<!-- end -->

The model's `clean`, `unsettled` and `pending` are `idle` seen through its
data: the base equals the latest save, and given-up IDs are held. Here they
are facts (`pending`, the `given-up-*` group), not states, so no step's next
state hangs on a comparison of content.

### The queue ([operations.md](operations.md), [check-operations.py](check-operations.py))

<!-- vocabulary queue -->
| | |
|---|---|
| States | `none` `idle` `out` `read` `look` `stalled` `refused` `review` `watch` `dead` `purged` `stopped` |
| User events | `make` `save` `promote` `command` (a step queued: move, a Task command, archive, trash, untrash, purge, folder purge) `cancel` `retry` `resolve` |
| Queue events | `dispatch` `recheck` `timeout` `resume` `read` `look` `ask` (a watched create's lookup) |
| Answers | `applied`, `replayed`, `precondition-failed`, `not-found`, `refused`, `has-children`, `request-id-reused` |
| Another node's event | `orphaned` (a node it waits on is lost), `recheck-queued` (its folder's move-children answered), `carrier-marked` (a tag command's loop finished) |
| Effects | a field each of the node's record; `new-record`, `drop-record`, `keep-content-slot` and `send-request` |
<!-- end -->

One table per node; the state `none` is a node with no record yet. An event
on one node that changes another is a step of the other node's own trace,
named for the model function that made the change (`orphan_waiters` and
`orphan`, `on_children`, `on_bulk`), never for what it did.

## What the tables leave out

The tables are the control. Everything else is data the shell keeps and the
facts summarise:

- **Payloads and identities**: bodies, titles, tags, request IDs, revisions.
  The callback tokens are the shell's, not the record's.
- **Values that are neither a flag nor none against a value**: the base, the
  given-up IDs, the request count are `write-F`; what to write comes from
  pure functions M1 builds. Create's maker's parent and upload's tags are
  values even when `None`: it means the top level, the property omitted.
- **Review reasons**: `identity`, `unresolved`, `prose`… are the value of
  `set-result` or `set-reason`. The table knows only that the record is in
  `review`.
- **The merge and the precondition checks**: `merge-conflict`, `merge-kept`,
  `life-changed`, `adoptable`, `refusal-stands`, `refused-at-command` and the
  like are computed by the model's own functions (`merge`, `holds`,
  `agrees`, `precheck`) and enter as facts.
- **The queue's entries**: operations.md's per-entry diagram (queued,
  waiting, held, frozen, done) is never stored by the model: waiting and
  held are worked out at dispatch. The table is the node's record.
- **The content slot** (operations.md C): what it changes depends on the
  save, not on the step, so the table says only that the slot is kept
  (`keep-content-slot`).
- **Edge records and the bulk tag command**: machines of their own in the
  model (`Edge.ph`, `Bulk`), not tabled here. Their effects on node records
  (`carrier-marked`) are.

## Evidence: named traces and explored keys

[machine_traces.py](machine_traces.py) watches each model run, unchanged:

- **Named traces** (`test/traces/NAME.json`, `make test` checks they are
  current): create and upload's `scenarios()` and named seeds and the specs
  in [check-tag-nodes.py](check-tag-nodes.py) that drive them; the queue's
  named specs in [check-operations-specs.py](check-operations-specs.py), one
  trace per node a spec touches. A spec drives a model through its steps or
  by calling a client's entry methods itself (`receive`, `issue`, `save`…):
  both are watched. A named spec that moves no machine is listed in the
  export's `SILENT` with its reason (a pure function, a server, a historical
  model, a link or the tag command, a dispatch rule asked directly, a held
  step, a derived view of a hand-made client), and the export fails on a
  spec that moves none unlisted, or moves one and is listed.
- **Explored keys** (`test/traces/NAME-explored.json`, `make check-models`
  checks they are current; a few minutes): every transition of the model's
  own explorations, recovery and drains included, projected the same way and
  kept once.

A step's facts come from the record before it and the event's own data,
never from the outcome; its effects, from the fields the model's own code
writes on its path and the values they end with (the export wraps `replace`
and, for the queue, each record's `_replace` chain into `setrec`). A trace's
state jumps only at a `restore`: the record a crash restored, or one a spec
set by hand; the export fails on any other jump. The model files are
imported, never edited.

[techo-machine-test.el](../test/techo-machine-test.el) then checks each
table: its vocabulary is declared and used, and matches this note; every
state is reached from the initial one; no two rows can match one event;
every effect is declared and used; every named trace replays step by step
with the same next state and effects, and every row is taken by one; every
explored key a row takes, it takes as the model did, and no key matches two
rows; every guard literal is needed; and the lists below are exactly the
explored keys no row takes.

**The tables are generated, and why each literal is there.**
[machine_tables.py](machine_tables.py) writes the three tables into
techo-machine.el, between its two generated-section lines, from the committed
`test/traces/` (`make machine-tables`, under a second). `make test` fails
when the tables differ from what it gives; everything else in the file is
written by hand. For each state and event a named step reaches, the rows are
a decision tree over the facts of every key there, named and explored, split
where their outcomes differ, the models' own branch order breaking ties. A
leaf a named step reaches is a row; a leaf only explored keys reach has none.
Rows of one outcome that differ in one fact merge, and a literal nothing
needs is dropped. A literal is needed when
some key matches its row without it but not with it, and has another
outcome: without the literal the row would take that key wrongly. Or when
it alone keeps its row exclusive of a sibling row: no key falls between the
two, and the determinism spec holds the literal. Every literal is one or the
other, which the specs check; none is kept on an argument alone.

The [mutation record](machine-mutations.md), 100 mutants: 96 killed, 4 survived, mutates the step
function, each table (a next state changed, an effect dropped, added or
swapped, a row removed, a guard inverted or dropped, and one per static
check), the generator (its tie-break, prune, exclusivity, merge and leaf
rules), the export, and the models themselves; every ERT spec is failed by
some mutant.

## Not covered

A table holds only rows some named trace takes, so every row is checked.
The branches below exist in the models' explorations but no named trace
reaches them; each is a row M1 must add with a named trace of its own. Each
line is a state, then each event and the states it leads to, for the
explored keys no row takes. Branches the explorations do not reach either
are not listed.

**Create.**

<!-- not-covered create -->
- `empty`: `flag-set` → `empty`.
- `queued`: `created` → `established`, `handoff`; `fault` → `queued`; `precondition-failed` → `queued`; `refused` → `queued`; `replayed` → `fetching`, `handoff`; `unauthorized` → `queued`.
- `probing`: `created` → `established`; `dispatch` → `creating`; `flag-set` → `probing`; `not-found` → `creating`, `probing`; `not-so-far` → `probing`; `restart` → `probing`; `save` → `probing`; `unauthorized` → `probing`, `stalled`.
- `creating`: `created` → `established`; `dispatch` → `creating`; `fault` → `creating`; `flag-set` → `creating`; `not-found` → `creating`; `not-so-far` → `creating`; `precondition-failed` → `creating`; `refused` → `creating`, `queued`; `replayed` → `established`, `fetching`; `too-large` → `creating`, `queued`; `unauthorized` → `creating`.
- `checking`: `fault` → `checking`; `flag-set` → `checking`; `found` → `checking`; `head` → `checking`; `not-found` → `checking`, `handoff`; `replayed` → `checking`, `fetching`, `handoff`; `restart` → `checking`; `save` → `checking`; `unauthorized` → `checking`, `stalled`.
- `fetching`: `created` → `established`, `fetching`; `dispatch` → `stalled`; `flag-set` → `fetching`; `head` → `fetching`; `not-found` → `fetching`, `handoff`; `refused` → `fetching`; `replayed` → `fetching`, `handoff`; `restart` → `fetching`; `revision` → `fetching`; `too-large` → `fetching`; `unauthorized` → `fetching`, `stalled`.
- `looking`: `created` → `handoff`; `found` → `handoff`, `looking`; `not-so-far` → `looking`; `precondition-failed` → `looking`; `replayed` → `handoff`; `restart` → `looking`; `save` → `looking`; `unauthorized` → `looking`, `stalled`.
- `stalled`: `created` → `established`, `handoff`; `fault` → `stalled`; `flag-set` → `stalled`; `found` → `stalled`; `not-found` → `stalled`; `not-so-far` → `stalled`; `precondition-failed` → `stalled`; `refused` → `stalled`; `replayed` → `fetching`, `handoff`, `stalled`; `resume` → `fetching`, `looking`, `probing`; `too-large` → `stalled`; `unauthorized` → `stalled`.
- `refused`: `created` → `handoff`; `fault` → `refused`; `precondition-failed` → `refused`; `refused` → `refused`; `replayed` → `handoff`; `too-large` → `refused`; `unauthorized` → `refused`.
- `review`: `fault` → `review`; `not-so-far` → `review`; `precondition-failed` → `review`; `save` → `review`; `unauthorized` → `review`.
- `established`: `fault` → `established`; `flag-set` → `established`; `found` → `established`; `head` → `established`; `not-found` → `established`; `not-so-far` → `established`; `precondition-failed` → `established`; `replayed` → `handoff`; `revision` → `established`; `too-large` → `established`; `unauthorized` → `established`.
- `handoff`: `created` → `handoff`; `fault` → `handoff`; `flag-set` → `handoff`; `found` → `handoff`; `not-found` → `handoff`; `precondition-failed` → `handoff`; `refused` → `handoff`; `replayed` → `handoff`; `too-large` → `handoff`; `unauthorized` → `handoff`.
<!-- end -->

**Upload.**

<!-- not-covered upload -->
- `idle`: `applied` → `idle`; `fault` → `idle`; `head` → `idle`; `not-found` → `idle`; `not-so-far` → `idle`; `precondition-failed` → `idle`; `refused` → `idle`; `replayed` → `fetching`, `idle`; `revision` → `idle`; `unauthorized` → `idle`.
- `waiting`: `applied` → `idle`; `fault` → `stalled`, `waiting`; `flag-set` → `waiting`; `head` → `waiting`; `not-found` → `waiting`; `not-so-far` → `waiting`; `precondition-failed` → `stalled`, `waiting`; `refused` → `fetching`, `idle`, `waiting`; `replayed` → `dead`, `fetching`, `idle`, `stalled`, `waiting`; `revision` → `waiting`; `save-title` → `waiting`; `too-large` → `waiting`; `unauthorized` → `waiting`.
- `probing`: `applied` → `idle`; `fault` → `probing`, `waiting`; `flag-set` → `probing`; `not-found` → `probing`; `not-so-far` → `probing`; `recover` → `probing`, `waiting`; `refused` → `probing`; `save` → `probing`; `save-tags` → `probing`; `save-title` → `probing`; `too-large` → `probing`; `unauthorized` → `probing`, `stalled`.
- `checking`: `applied` → `checking`; `fault` → `checking`, `stalled`; `flag-set` → `checking`; `found` → `checking`; `head` → `checking`, `idle`, `refused`, `stalled`; `not-found` → `checking`; `not-so-far` → `checking`; `precondition-failed` → `checking`; `recover` → `checking`, `stalled`; `replayed` → `checking`, `dead`; `revision` → `checking`; `save-tags` → `checking`; `save-title` → `checking`; `too-large` → `checking`; `unauthorized` → `checking`, `stalled`.
- `fetching`: `applied` → `idle`; `fault` → `fetching`, `stalled`; `head` → `fetching`; `not-found` → `fetching`; `precondition-failed` → `fetching`; `recover` → `fetching`, `stalled`; `replayed` → `dead`, `fetching`; `revision` → `checking`, `fetching`, `stalled`; `save-tags` → `fetching`; `save-title` → `fetching`; `unauthorized` → `fetching`, `stalled`.
- `looking`: `fault` → `looking`, `stalled`; `found` → `looking`; `head` → `looking`; `not-found` → `looking`; `not-so-far` → `handoff`, `idle`, `looking`, `merging`, `review`, `stalled`; `precondition-failed` → `looking`; `recover` → `stalled`; `replayed` → `dead`, `fetching`, `stalled`; `save` → `looking`; `save-tags` → `looking`; `save-title` → `looking`; `unauthorized` → `looking`, `stalled`.
- `stalled`: `applied` → `idle`, `stalled`; `fault` → `stalled`; `flag-set` → `stalled`; `found` → `stalled`; `head` → `stalled`; `not-found` → `stalled`; `not-so-far` → `stalled`; `precondition-failed` → `stalled`; `recover` → `stalled`; `refused` → `stalled`; `replayed` → `dead`, `fetching`, `idle`, `stalled`; `resume` → `looking`, `probing`, `waiting`; `revision` → `stalled`; `save` → `stalled`; `save-tags` → `stalled`; `save-title` → `stalled`; `too-large` → `stalled`; `unauthorized` → `stalled`.
- `refused`: `applied` → `refused`; `fault` → `refused`; `flag-set` → `refused`; `not-found` → `refused`; `not-so-far` → `refused`; `precondition-failed` → `refused`; `refused` → `refused`; `replayed` → `dead`, `refused`; `retry` → `waiting`; `too-large` → `refused`; `unauthorized` → `refused`.
- `merging`: `apply` → `review`; `fault` → `merging`; `head` → `merging`; `not-found` → `merging`; `save-tags` → `merging`; `save-title` → `merging`; `unauthorized` → `merging`.
- `review`: `fault` → `review`; `flag-set` → `review`; `head` → `review`; `not-found` → `review`; `precondition-failed` → `review`; `recover` → `review`; `save` → `review`; `save-tags` → `review`; `save-title` → `review`; `unauthorized` → `review`.
- `handoff`: `fault` → `handoff`; `head` → `handoff`; `save` → `handoff`; `save-tags` → `handoff`; `save-title` → `handoff`; `unauthorized` → `handoff`.
- `dead`: `fault` → `dead`; `found` → `dead`; `not-found` → `dead`; `not-so-far` → `dead`; `refused` → `dead`; `replayed` → `dead`; `save-tags` → `dead`; `save-title` → `dead`; `too-large` → `dead`; `unauthorized` → `dead`.
<!-- end -->

**Queue.**

<!-- not-covered queue -->
- `none`: `make` → `review`.
- `idle`: `applied` → `idle`; `carrier-marked` → `idle`; `command` → `review`; `not-found` → `idle`; `precondition-failed` → `idle`; `refused` → `idle`; `replayed` → `idle`, `read`.
- `out`: `applied` → `out`; `carrier-marked` → `out`; `command` → `out`; `not-found` → `out`; `precondition-failed` → `out`; `recheck-queued` → `out`; `refused` → `out`; `replayed` → `dead`, `idle`, `out`.
- `read`: `applied` → `read`; `command` → `read`; `precondition-failed` → `read`; `read` → `review`; `recheck-queued` → `read`; `refused` → `read`; `replayed` → `read`; `save` → `read`.
- `look`: `applied` → `look`; `carrier-marked` → `look`; `command` → `look`; `look` → `review`; `precondition-failed` → `look`; `refused` → `look`; `replayed` → `look`.
- `stalled`: `applied` → `idle`; `cancel` → `stalled`; `carrier-marked` → `stalled`; `command` → `stalled`; `not-found` → `dead`; `precondition-failed` → `look`, `read`; `refused` → `refused`; `replayed` → `dead`, `idle`, `read`.
- `refused`: `applied` → `refused`; `command` → `refused`; `precondition-failed` → `refused`; `replayed` → `idle`, `read`, `refused`; `save` → `refused`.
- `review`: `applied` → `review`; `command` → `review`; `precondition-failed` → `review`; `refused` → `review`; `replayed` → `review`; `resolve` → `idle`.
- `watch`: `refused` → `watch`; `replayed` → `idle`.
- `dead`: `applied` → `dead`; `command` → `dead`; `not-found` → `dead`; `precondition-failed` → `dead`; `replayed` → `dead`.
- `purged`: `command` → `purged`.
<!-- end -->

## Incoming: not tabled

Decided 2026-12-03: **B**. The incoming core,
[feed_model.py](feed_model.py), has no control state: it is pure functions
over one record that already return the new record and a list of events,
and its named specs in [check-feed-contract.py](check-feed-contract.py) check
records, not traces through states. A table would be a split this slice
chose, not one 0h designed, so M1 ports the core as it is and holds it to
those specs.

## Open

- **Changing a model.** `make machine-traces` (minutes), then `make
  machine-tables`; the specs then say whether the new tables are right. The
  generator's choices (its tie-break and merge) change which right table it
  writes, not whether it is right: the mutants of them show the specs accept
  the other tables too, and `make test` pins the committed one.
- **Effects name fields, not actions.** M1 may want actions with
  arguments, as identity's are; the rows would not change.
- **`check-all` runs `checkdoc`, not `machine-traces`**: the second writes
  the committed files; their checks run in `test` and `check-models`.
- **The facts mirror the models' code.** A fact the export computes wrongly
  would make the table agree with a wrong reading of the model. The
  explorations found several such slips while this slice was built, each
  now a fact: a probe asked again only while the flag is still fresh; a
  read with a copy due; the head a lookup decides against; a step queued
  on a lost node; and, with one effect per field, the values a step writes
  that hang on data (`tags-acknowledged`, the covered mark of the write
  recovered, a fault's code).
