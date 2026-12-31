# Machines as data

Status: **proposed**. Slice 0j of [M0](m0.md): closes V5, the review's "no
link between the Python models and the Elisp", for the create, upload and
queue machines, and (M1r2) the restore mark's sync, which all three share. The
incoming core is [not tabled](#incoming-not-tabled): decided 2026-12-03.

[techo-machine.el](../techo-machine.el) is the first production module. Each
machine is a table. `techo-machine-step` reads one: it takes a state and an
event and returns the next state and a list of effects. It does no I/O. The
shell ([one-note.md](one-note.md), slice 0k) sends the requests, writes the
record, and feeds each answer back as an event.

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
  group (a stall's stage, the give-up rule's four outcomes, Decide's four
  outcomes).
- **Effects**: one per durable field the step writes, named for the value
  written: `set-F` or `clear-F` when the value is a flag, or a value against
  none; `write-F` for any other value. Sorted, then the request sent.

No row matching signals `techo-machine-no-transition`; two would signal
`techo-machine-ambiguous`.

## The four machines

### Create ([note-create.md](note-create.md), [check-note-create.py](check-note-create.py))

<!-- vocabulary create -->
| | |
|---|---|
| States | `empty` `queued` `creating` `checking` `fetching` `looking` `stalled` `refused` `merging` `review` `established` `handoff` |
| User and shell events | `capture` `save` `dispatch` `restart` `resume` `retry` `apply` |
| Answers | `created` (201), `replayed`, `precondition-failed` (412), `refused` (400, 409), `too-large` (413), `fault` (503, 500, 504; in the shell also an answer without the request-ID echo), `unauthorized` (401), `not-found`, `head`, `revision`, `found`, `not-so-far`, `restored` (a 412 restored) |
| The sync's event | `restore-learned` (the sync's read showed a restore: a create out is held, its node read again) |
| Effects | a field each: the save, the frozen create, its request ID, the base, the head, the tag acknowledgment, may-have-landed, the refusal, the result, the given-up IDs, the outcome and its maker's parent, the stall's stage, the request count, the hold; and `send-create`, `send-get`, `send-getrev`, `send-lookup` |
<!-- end -->

### Upload ([note-upload.md](note-upload.md), [check-note-upload.py](check-note-upload.py))

<!-- vocabulary upload -->
| | |
|---|---|
| States | `idle` `waiting` `checking` `fetching` `looking` `stalled` `refused` `merging` `review` `handoff` `dead` `stopped` |
| User and shell events | `save` `save-title` `save-tags` `canonical-write` (the acknowledged tags written back) `dispatch` `recover` (a timeout or a restart) `resume` `retry` `apply` |
| Answers | `applied` (200), `replayed`, `precondition-failed`, `refused` (400, 409, wrong_state), `too-large`, `request-id-reused`, `fault`, `unauthorized`, `not-found`, `head`, `revision`, `found`, `not-so-far`, `restored` |
| The sync's event | `restore-learned` (the frozen request held, the head read again) |
| Effects | as create's, with the attempt for the frozen create, the text, title, tags and generation for the save, and the base's mark; and `send-put` for `send-create` |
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
| Answers | `applied`, `replayed`, `precondition-failed`, `not-found`, `refused`, `has-children`, `request-id-reused`, `restored` |
| Another node's event | `orphaned` (a node it waits on is lost), `recheck-queued` (its folder's move-children answered), `carrier-marked` (a tag command's loop finished), `restore-learned` (the sync's read showed a restore: its request is held, its read and look begun again, a landing it took held again) |
| Effects | a field each of the node's record, the base's mark and the hold among them; `new-record`, `drop-record`, `keep-content-slot` and `send-request` |
<!-- end -->

One table per node; the state `none` is a node with no record yet. An event
on one node that changes another is a step of the other node's own trace,
named for the model function that made the change (`orphan_waiters` and
`orphan`, `on_children`, `on_bulk`), never for what it did; a node that
function stored again unchanged takes the step too (the M1r2 review, round
3: a key that changes nothing is evidence that the row's guard needs). On a
restore every node takes `restore-learned`, changed or not.

### The sync (M1r2, [restore-mark.md](restore-mark.md))

<!-- vocabulary sync -->
| | |
|---|---|
| States | `synced` `due` `stalled` |
| Events | `answer` (any answer a node takes, taken here first) `dispatch` (the sync's own read sent, again on its timer, within its budget) `mark-read` (a read's answer) `resume` (the person, after a stall) |
| Facts | `mark-new` (a mark that is neither the one synced to nor in `left`, or any mark while none is held), `unmarked-restored` (a 412 restored showing no mark that the node judges a sign of a restore: upload's to a copy of a base read under the mark synced to, the queue's to a copy that is not a stale base's, create's always); on `mark-read`, `unauthorized` (a 401), `mark-none` (a fault, or no mark shown), `other-round` (a read of an earlier sync), `mark-first`, `mark-same`; on `dispatch`, `budget-spent`. The export also computes `mark-old`; no row needs it here |
| Effects | the sync due, the mark synced to, the marks left, the read count, the sync's round, the stall and why; `send-sync`; `restore-learned`, every node machine's step of that name |
<!-- end -->

One table for the client: the mark is the server's, so the sync is too. The
queue's model keeps it on the client; the create and upload models keep it
on their one Note's record, so the export projects its five fields (the
sync due, the mark synced to, the marks left, the read count, the stall)
there, and never as a node's effects. Every model's sync is the same code
over those fields, and the generator writes this table from all three
models' keys at once: a key two of them took differently would fail it.
While the sync is `due` or `stalled` a node sends nothing and takes no read,
look or ask (the M1r2 review, round 4): its send events (a dispatch, a
timer's resend, a resume, a retry, a re-check) and every answer it takes
have the fact `syncing`, and the generator checks that each such row sends
nothing, and that an answer's changes nothing at all (a person's resume or
retry leaves the stall or the refusal, its request waiting: round 5).
Each sync read carries the sync's round: an answer to a read of an earlier
sync decides nothing (`other-round`), since it was served before the answer
that brought this one.

The shell (slice M1r3, [one-note.md](one-note.md#the-restore-mark)) keeps
this record in its store, steps it with every answer before the Note's own
table, sends its read as `GET /v1/changes/latest`, and on `restore-learned`
steps every Note's table with that event. Since slice M1a the store is SQLite
([store.md](store.md)): one event's steps, the Note's record, the server's
fields and this record commit in one transaction, the sync's decision with
every Note's hold. A session that opens a store an earlier one left gives
each Note whose request was out the models' event for a timeout or a
restart, `restart` (create) or `recover` (upload), through its table.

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
  `life-changed`, `refusal-stands`, `refused-at-command` and the
  like are computed by the model's own functions (`merge`, `holds`,
  `precheck`) and enter as facts.
- **The queue's entries**: operations.md's per-entry diagram (queued,
  waiting, held, frozen, done) is never stored by the model: waiting and
  held are worked out at dispatch. The table is the node's record.
- **The content slot** (operations.md C): what it changes depends on the
  save, not on the step, so the table says only that the slot is kept
  (`keep-content-slot`).
- **Edge records and the bulk tag command**: machines of their own in the
  model (`Edge.ph`, `Bulk`), not tabled here. Their effects on node records
  (`carrier-marked`) are.
- **Re-key and keep-local** (M3e0, D3): two of the person's events on a
  Dead node. The export passes over both; the steps around them, in the
  named specs and, since M3e3, in the re-key exploration, which the
  export walks as any other, are exported
  ([operations.md](operations.md#re-key-and-keep-local-m3e0)). A save on
  a Dead node, taken and sending nothing, has its queue row since M3e3,
  as it has its upload row. That walk, and the run of a Task command
  racing a peer's purge, took the queue table from 516 rows to 521, and
  changed the guards of eight rows, their outcomes kept: five
  `not-found` rows now refuse `took-landing` keys they took before,
  three rows (two of those among them) now take `copy-step` keys they
  refused, and two `dead` rows take `took-landing` keys. None is reachable by a Note today: its move
  record holds no `:landing-taken` at rest, out or stalled, and the
  answer to a stalled request, or to one not out, is never delivered
  ([operations.md](operations.md#re-key-and-keep-local-m3e0)).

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
  kept once. Each model's file also keeps the sync's keys its explorations
  reached (`sync`); `sync-explored.json` is their union, checked from the
  three files.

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
with the same next state and effects; every key, each named step and each
explored key, matches exactly one row, which takes it as the model did, and
every row takes some key; and every guard literal is needed.

**The tables are generated, and why each literal is there.**
[machine_tables.py](machine_tables.py) writes the four tables into
techo-machine.el, between its two generated-section lines, from the committed
`test/traces/` (`make machine-tables`, under a second). `make test` fails
when the tables differ from what it gives; everything else in the file is
written by hand. For each state and event a key reaches, the rows are a
decision tree over the facts of every key there, named and explored, split
where their outcomes differ, the models' own branch order breaking ties.
Every leaf is a row, so every key of both corpora has one. A row only
explored keys reach is held by the same check as any other: change its next
state, effects or guard and some explored key is taken wrongly. Rows of one
outcome that differ in one fact merge, and a literal nothing
needs is dropped; with every leaf a row none is, since each literal left
keeps its row apart from a sibling's. A literal is needed when
some key matches its row without it but not with it, and has another
outcome: without the literal the row would take that key wrongly. Or when
it alone keeps its row exclusive of a sibling row: no key falls between the
two, and the determinism spec holds the literal. Every literal is one or the
other, which the specs check; none is kept on an argument alone. The
generator then replays every key, named and explored, no-change ones
included, through the rows it wrote: each must be taken by exactly one row,
as the model took it, or it writes nothing (the M1r2 review, round 3).
Last (round 5), every row takes only combinations of facts the models
met. The facts are those any key of the event holds, in any state (slice
M1r3: round 5 took those the event's rows named, so the rows of many
answers took `syncing` or `mark-old` where no model met them, a late `200`
showing a mark left behind among them); a row's free ones, those its guard
neither names nor rules out by an exclusive group. A
free fact true in every key the row takes becomes a literal, as does one
true in none; while the row's keys still lack some combination of the
rest, the row splits on the first in PREFER order, both halves keeping its
outcome. So an event in a state with facts no model met together has no
row, and the machine signals `techo-machine-no-transition` rather than
guess (the sync table's stalled sync once took a late read of an earlier
round as a restore that way). Before it, 202 of create's 268 rows, 385 of
upload's 428 and 203 of the queue's 243 took combinations no key has:
8,152, 226,807 and 415,711 of them (the sync's none, once its stalled
reads were explored). After it the tables held 306, 566, 352 and 21 rows;
closed over each event's facts (M1r3), 793, 1,384, 565 and 21; with M1r4's
hold runs and its review's specs, 839, 1,488, 565 and 21 (the file 1,173,410
bytes); with M1a2's lost probes, 842, 1,488, 565 and 21 (1,173,961); with
M1a3's two Notes, 843, 1,488, 565 and 21 (1,174,404); with M1a5's
probe not settled, the same counts, one create row wider (1,174,378);
with M1d3b2's four waiting runs, 848 create rows, the others unchanged
(1,175,879); with M1d6's tag-reorder runs, 1,498 upload rows
(1,178,001); with the guide's rule 7 gone (2026-12-14), 449, 763, 489 and
21 (562,220). Each
event's rows then name every fact its keys hold: one free in every row, met both
ways in each, is split on once, both halves keeping the outcome.
A combination with two facts of one exclusive group is impossible by
construction: the export asserts no key holds one. The rest may be
reachable; each one met is a combination to explore, never a row to add
by hand. Since M1a4 a Note waits, sending nothing, where no row takes
an event the client raises itself, and is tried again when its facts
change; an answer with no row still stops it
([one-note.md](one-note.md#waiting), which lists the combinations met
since). The shell met one, now a named spec: a create's budget spent.
`python3 -B machine_tables.py --unmet` lists each
row the tree gave and how many combinations it took that no key has. The
specs hold it: no row of any table takes a combination its keys lack
(`no-row-guesses`), nor a key's unmet one-fact neighbour
(`no-row-for-an-unmet-neighbour`, which the generator asserts too); each
event's rows name exactly the facts its keys hold
(`events-name-their-facts`); and a literal the closure alone needs counts
as needed.
The [mutation record](machine-mutations.md), 165 mutants: 161 killed, 4 survived, mutates the step
function, each table (a next state changed, an effect dropped, added or
swapped, a row removed, a guard inverted or dropped, and one per static
check), the generator (its tie-break, prune, exclusivity, merge, leaf and
closure rules), the export, and the models themselves; every ERT spec is failed by
some mutant.

## What is outside the tables

Nothing the models' named traces or explorations reach is: every key of
both has its row. These are outside.

- **What the explorations do not reach.** They are bounded. Create's runs
  go four to seven events deep (one Note, one or two peer actions, the
  seeds note-create.md lists); upload's three to seven (one Note, at most
  three peer actions); the queue's twenty-eight
  scripted runs go to a fixpoint, so each script is whole, but nothing
  beyond its nodes, commands and peer actions is in. An event in a state
  with facts no key of either corpus has together signals
  `techo-machine-no-transition`, loudly (round 5).
- **What the projection abstracts.** The values the effects stand for, the
  review reasons and the payloads; a fact the export computes from the
  models' own predicates. A model change that moves no state, effect name or
  fact is invisible here (machine-mutations.md lists the survivors).
- **The shell's own facts and values, but for the sync's, the
  create's and the upload's** (M1d3a, M1d3b, M1d3c). A replay through the tables holds the
  tables, not the shell that computes the facts and writes the values.
  So each named step of the sync, the create and the upload carries the model's
  record before and after it and the answer's data, and three specs
  files hold the shell to them, each step from the model's own record.
  - **The sync**
    ([techo-sync-trace-test.el](../test/techo-sync-trace-test.el)):
    all 1,251 named steps, 281 with an effect: its facts, its state
    and the six values its effects write. They agree everywhere, with
    no exception. Since M1d3b every sync key the explorations reach
    has a named step (two runs in `check-tag-nodes.py`).
  - **The create**
    ([techo-create-trace-test.el](../test/techo-create-trace-test.el)):
    all 824 named steps, 767 with an effect: the event the shell
    gives an answer; its judgement of a `412` `restored` showing no
    mark; whether its mark sets the answer aside; its facts; its whole
    step (`techo-sync--take`: facts, table, effects) and the record
    that step returns; and the 18 values the effects write.
  - **Ten exceptions, each named with its slice,** and each excuses
    only the difference its reason names; one that nothing needs fails
    the specs. Not built yet: Decide, a
    late answer, a revision read, a merge's apply (M2b); a maker's
    parent, a save of the parent alone (M3b). By
    design: the shell sets a request's token on the wire and never
    clears it, the model clears it at each answer; no token is matched
    twice. Three are findings, below.
  - **Findings** (none reached by a person today but the third):
    `set-result` writes the event's name, so a review not ours reads
    in the shell as some other result, not `identity`. Closed as
    harmless (M4c5): the review's reason is set apart, by
    `techo-sync--reviewed`, and no person sees the result. A
    replay of a purged node writes no head where the models write
    "404" (M3e); nothing reads it. When a restore is learnt the shell
    forgets a landed ID it had given up on, where the models give it
    back to be asked again: reached today by a second restore and then
    a resume, and it ends in a review or one more create that
    `If-None-Match` keeps from making a second node (for the owner).
  - **The queue** (M3a2, M3a3,
    [techo-queue-trace-test.el](../test/techo-queue-trace-test.el)):
    all 894 named steps replay through `techo-queue-take`: the
    facts as a set, the state, the record after field by field,
    and the ported step whole. Every read, lookup, ask and
    resolution is taken again on only the data `techo-queue-reads`
    names. Each event a step raises on another node (`:others`) is
    one the model raised, with its data, and none twice. One
    exception, by design: a promotion is one model event and two
    node steps, which share the export's counter. Since M3a3 a
    step also carries the person's command, a resolution's head, a
    re-check's folder and a carrier's old tag. Rules only
    explorations reach are held by hand-built steps, each a
    combination in `queue-explored.json`; a rule no exploration
    reaches, on the core's own step. `techo-queue-take` stops
    where the table's effects and the core's own step differ. The
    core is pure. Since M3a4 a Note asks it whether its step may
    go (`techo-queue-note-view`); a Note's steps still run on the
    create and upload tables.
  - **The upload**
    ([techo-upload-trace-test.el](../test/techo-upload-trace-test.el)):
    all 1,089 named steps, 1,025 with an effect, compared as the
    create's are. Eight exceptions: Decide and the give-up rule's
    judgement on a head, a late answer, a landing read back, a revision
    read, a merge's apply (M2b); a purged replay (M3e); the canonical
    write (M4a); and by design the token, which the shell takes on the
    wire and the model at the step.
  - **The upload's findings,** listed apart from the exceptions in the
    specs file. A lookup that finds its ID landed on a
    purged node writes 200 as the refusal's code where the models
    write 404; nothing reads it (M3e). A landed given-up ID is
    forgotten at a sync, as the create's, here only in `fetching`
    (M2b). Fixed in M1d3c: a given-up request's record stayed after
    its ID was dropped, so a Note's record grew with each refusal.
  - **What it does not hold.** The named traces only: of the 1,197
    create keys the explorations reach, 1,065 have no named step. Of
    the 11 keys where a landed ID is found on a purged node (the head
    `gone`), one has a named step since M1d3b2.
    Two guards no shell spec fails without: `frozen` at a learnt
    restore needing a request ID, and the intended parent read from
    the save. The sync answer's `unmarked` flag and its read's round
    are the model's, fed in. Transport errors and a 5xx to the sync's
    read are in no trace. Of the 1,546 upload keys the explorations
    reach, 1,384 have no named step, the largest share (240) a head read
    while `checking`. Four upload guards no spec fails without: no news from
    a replay of a landing already known; `refusal-stands` on our own
    answer; rule 5's lookup finding a purged node; the landed IDs
    dropped at a head. The
    replays run the pure core (the facts, `techo-sync--take`, the
    effects): what `:agreed` holds, which events a save raises, the
    pump, the hand-off and its carried values no trace can hold. The
    upload model never starts from a hand-off. The queue's core steps no
    Note yet (M3a4).
  - **The feed** (M2a1b,
    [techo-feed-trace-test.el](../test/techo-feed-trace-test.el)):
    the feed model has no table, so its named specs' `accept_page`
    calls are exported (`test/traces/feed.json`) and replayed
    through the shell's pure feed functions,
    `techo-sync-page-problem`, `techo-sync-caught-up-p`,
    `techo-sync-page-position` and `techo-sync-item-action`. Of the
    128 named specs, 37 replay in 56 calls (Pages 11, Heads 7,
    Purges 7, Links 11, Rebuilds 1): 12 refused, each by its class,
    and 16 item actions. The expected answers are the model's
    outputs. No exception is listed.
  - **The feed's excuses.** 91 specs are excused by name: settle
    20, landings 18, mark 17, rollback 11, heads 7, edges 6, scan
    4, restart 3, stale 3, one-gone 2. The export holds each
    excuse: 68 make no page call, 21 make a call the projection
    cannot hold, and two differ from the shell by design, which a
    spec requires: a link item without its link is taken (no links
    kept until M3d), and a purge row for a Note a `404` already
    marked gone is passed over. An excuse that excuses nothing
    fails the export.
  - **What the feed replay does not hold.** The pure functions
    only: reads, the gone mark and the store's writes are the
    shell's, held by its specs. A node the model does not know is
    not compared, only its page. Whether the body is read is
    compared only where the model holds a body (4 calls). A gone
    Note's second decision mirrors `techo-sync--feed-next`. The 13
    explorations of `check-feed.py` are not replayed.
- **A fact no key of its event holds.** The closure is over each event's
  facts, not every fact of the machine: a key holding a fact no key of its
  event holds still matches a row. The shell does not take such a step
  (`techo-sync--event-facts`): the Note stops, or since M1a4 waits when
  the client raised the event, as for no row
  ([one-note.md](one-note.md#waiting)); the specs hold that each event's rows name
  exactly the facts its keys hold), and that guard is load-bearing. Most
  facts the export and the shell compute per event, so no such key comes
  of them; but both compute `held` for every
  event. Since M1r4 the hold runs (a request held after a restore, met
  by every fault, a timeout, a save, a crash and a second restore) give
  explored keys holding it for upload's `fault`, `recover`,
  `unauthorized`, `save`, `save-title`, `save-tags`, `restore-learned`
  and `restored` too, and create's `fault`, `restart`, `unauthorized`,
  `save` and `restore-learned`. Any other event a held Note meets (a
  late `replayed`, a `412`, a refusal) still stops it there. Closing
  over every fact of the machine
  instead made the same rows with 145,133 literals, not 40,244, and a file
  of 3.9 MB, not 1.1 MB (measured in M1r3).
- **The mark's set-aside, twice.** Since the closure over each event's
  facts, no row takes an answer showing `syncing`, `mark-new` or
  `mark-old` where no model met it. The shell still sets such an answer
  aside before asking the table, as the models' `judge_mark` comes first
  ([one-note.md](one-note.md#the-restore-mark)): belt and braces.
- **`restore-learned` where no model met it.** Upload's `stopped`, and
  create's `merging` and `review` have no row for it, so a Note there at a
  restore stops (`techo-machine-no-transition`); each is a combination to
  explore.

## Incoming: not tabled

Decided 2026-12-03: **B**. The incoming core,
[feed_model.py](feed_model.py), has no control state: it is pure functions
over one record that already return the new record and a list of events,
and its named specs in [check-feed-contract.py](check-feed-contract.py) check
records, not traces through states. A table would be a split this slice
chose, not one 0h designed, so the core is ported as it is and held to
those specs: M1 by the decision, M2a in the re-cut, after M1's store
([milestones.md](milestones.md#m2a-the-incoming-core)).
Narrowed on 2026-12-13 (the owner): M2a ports only the part enrolled
Notes need.

## Open

- **Changing a model.** `make machine-traces` (minutes), then `make
  machine-tables`; the specs then say whether the new tables are right. The
  generator's choices (its tie-break and merge) change which right table it
  writes, not whether it is right: the mutants of them show the specs accept
  the other tables too, and `make test` pins the committed one.
- **Effects name fields, not actions.** M1 may want actions with
  arguments, as identity's are; the rows would not change.
- **`check-slice` runs `checkdoc`, not `machine-traces`**: the second writes
  the committed files; their checks run in `test` and `check-models`.
- **The facts mirror the models' code.** A fact the export computes wrongly
  would make the table agree with a wrong reading of the model. The
  explorations found several such slips while this slice was built, each
  now a fact: a
  read with a copy due; the head a lookup decides against; a step queued
  on a lost node; and, with one effect per field, the values a step writes
  that hang on data (`tags-acknowledged`, a fault's code).
