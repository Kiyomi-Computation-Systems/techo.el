# The restore mark

Status: **proposed**. Slice M1r2 of [M1](milestones.md#m1r-the-restore-mark-before-the-store):
the mark in the models. The shell takes it in M1r3.

A revision number is true only inside one history of the database. After
`techo restore`, revision 2 can be other text than the revision 2 the
client holds. The guide at the pin (`6c2d7a1`, "The restore mark") gives
the database a **mark**, shown on its answers and taken back on writes; a
write whose mark is not the database's is a `412` `restored`, and nothing
is written. This note says how the client uses it. The guide is the
contract; the server's traces and source are what this build does.

## The five rules, as this client applies them

1. **Keep the mark with every revision held.** The base's mark is the mark
   of the answer it was read in. Upload and the queue keep it on the record
   (`mark`); the incoming core keeps it on `Base` and the epoch's mark on
   its record. A create holds no revision (a queue record made locally
   keeps the mark of the last sync until its base comes). A base held from before the
   client kept marks has none: once the client holds a mark, the node is
   read again before that base is written (upload's `reading`: the request
   is frozen, the head read, and it goes with the head's mark only on the
   node as it was, else it is decided as after a `412`; the queue's
   dispatch reads first).
2. **Send a revision only with its own mark.** A replace, a move, a Task
   or lifecycle command, a purge and move-children carry the base's mark. A
   create, a link, an unlink and a tag command carry the mark of the last
   sync (`synced`). Before a first mark is held, none (a create that went
   with none is marked `bare`: after a sync its `unknown_request` is not
   final). A write frozen from a base read before the last sync carries
   that base's old mark: the server refuses it `restored`, and the node is
   read again (rule 3). A revision is never sent with a mark it was not
   read in.
3. **Another mark brings a sync; the sync's own read decides.** No mark is
   taken from the answer that shows it: an answer can be late, made by a
   database a restore replaced. An answer showing a mark other than the
   one synced to (or any mark, while none is held) settles nothing; a sync
   falls due (`suspect`, durable). **While a sync is due the client does
   not know which database is serving, so no answer settles anything,
   whatever mark it shows**, the mark synced to included (the M1r2
   review, round 3): each is set aside, its request still out, to be sent
   again with its ID or looked up once the sync decides. **Nor does a Note
   send anything but the sync's read** (round 4): a dispatch, a timer's
   resend or a re-check waits, so no attempt budget is spent and no answer
   (a `401` among them) is set aside unseen; once the sync decides, the
   work goes on by itself. A person's resume or retry is kept, durably: the
   stall or the refusal is left at once and its request waits for the sync
   like any other (round 5; create's resume and retry send nothing, so they
   never waited). The sync's own
   read is a request sent after the answer was received, so it is served
   after it: the mark it shows is the database's since. Each read carries
   the round of the sync it was sent for: a read of an earlier sync, still
   out when another fell due, was served before the answer that brought
   this one, and decides nothing (round 4). The same mark as
   synced to: the answer was late, its mark goes to `left`, and work goes
   on. None held yet: it is the first mark (the incoming core starts again
   under it, so what it held from before the mark is read again). Another:
   a restore. The new mark is the one synced to, and the old one is kept
   in `left`. Upload, create and the queue hold every request sent with
   the old mark and read its node again (`restore-learned`, every node);
   the incoming core starts again exactly as after a `410` (the sync *is*
   the rebuild) and settles every node with a base. Nothing read under the
   old mark is kept across the sync: an upload record (merging, review,
   handoff) is held and reads its head again; a queue recovery under way
   (rule 9's read or look) reads again from its base, every given-up ID
   asked anew, and a landing it took under the old mark is held again,
   looked up and sent again on the node as it was (rule 5). A create's
   recovery has no base: its given-up IDs are asked anew, and then, with
   none of ours found and no node (none purged) under the new mark, the
   create goes again; a node none of ours made is an identity review, as
   after its `412` (round 4, S1). A given-up ID's landing learnt from the
   replaced database, on a record at rest or refused, is forgotten and
   asked anew too (round 4, S3-3). The queue's
   reads and lookups are atomic, each answer read with the mark the
   database shows then: one that shows another mark is set aside the same
   way, and none is asked while a sync is due. The marks left are one
   rule for all three outcomes: `left` gains the mark the answer that
   brought the sync showed and the mark synced to before, less the read's
   own mark. A `412` `restored` to a write whose base was read before the
   last sync is any database's answer to a stale mark: that request is
   held and its node read again, no sync. A `412` `restored` that shows no
   mark (a proxy stripped it), to a copy sent with the mark synced to, is
   a sign of a restore with no mark to read: a sync falls due, and its
   read decides (create, which keeps no mark per copy, always syncs). A
   read that shows no mark, or gets no answer, decides nothing: it goes
   again on its timer, one still out or not, at most four times (the
   attempt budget), then the sync stalls, for the person to see ("no
   answer to the sync's read showed the restore mark": true of a read lost
   and of one stripped) and resume; a read that answers after the stall
   still decides. A `401` to the sync's read stalls it at once, shown as
   any `401` is ("log in again"). Nothing settles while it lasts.
4. **An answer settles a request only under the mark it is judged by.** An
   answer showing a mark in `left` is late, from the database the restore
   replaced: it settles nothing, not a landed, not a `412`, not a link that
   was "already there". It asks for no new sync either (question 2).
5. **Hold back, look up, send again only on the node as it was.** After the
   head read under the new mark, each held request's lookup is asked, every
   given-up ID first. Found: it landed, the backup held it, at that
   revision: recovered as from a replay, never called lost, never applied
   twice. `unknown_request`: it never lands, but only because every copy
   carried a mark; a copy with none can still land, so such a request is
   not final and reviews `unresolved`, as an uncovered one does. Then the
   frozen request: on the node as it was, it goes again unchanged, its ID,
   with the new mark; otherwise it is lost to the restore and decided as
   after a final `412`. A given-up request is never sent again
   (question 3).

## The node as it was

The guide: "the same revision and everything else a `GET` shows: content,
state, parent, tags, props; for a create, no node". Each waiting write
keeps it, taken when the request is frozen:

| Model | Kept with the write | As it was |
|---|---|---|
| Upload ([check-note-upload.py](check-note-upload.py)) | `Attempt.was`, the base `Version` | the head equals it: revision, text, title, tags, state, parent |
| Create ([check-note-create.py](check-note-create.py)) | nothing: no node | the read after the sync answers `404` |
| Queue ([check-operations.py](check-operations.py)) | `Sent.was`, the base `Node`; `None` for a create | the head equals it: revision, kind, state, parent, text, links in the body, tags, status; a create: no node, and none purged |
| Queue, a link or unlink | no revision is named | always: sent again (question 4) |
| Queue, move-children, a tag command | no request ID: no lookup | move-children: the folder as it was; a tag command is called again |
| Incoming core ([feed_model.py](feed_model.py)) | the `Base` the frozen request was sent from | settle's "confirmed": the head at the base's revision holding its body, tags and place |

Not as it was, the write is merged as after a `412`, from the node it was
made from. Revision alone is not enough: a peer's other text at the same
revision is not the node as it was (a named spec holds it).

## How a restore is learned, and slice 0h's proofs

There are now four ways, and they fit together:

- **The mark** on any answer (rule 3), the first answer after the restore:
  it brings the sync, whose own read confirms the restore.
- **A `412` `restored`** to a write: also the mark (and, stripped of it by
  a proxy, a sync all the same, whose read decides).
- **The feed's `410`**: every cursor from before a `techo restore` expires.
- **Slice 0h's rollback proofs** (fingerprint, our rows, a purged node
  alive, a page below us, a read's floor, a provisional landing missing).

On a server that shows the mark, the mark comes first: every answer about
the nodes shows it, so the first answer after `techo restore` reveals the
restore before a 410 or any proof can. In the explorations of
[check-feed.py](check-feed.py) on such a server no proof fires (rollbacks
proved without a 410: none). The proofs are **redundant there and kept**,
because the mark does not cover:

- a server or proxy that shows no mark: the proofs and the 410 are all the
  client has; the run "with archives and moves on a server that shows no
  mark" holds 0h's figures;
- a file put back by hand, or by a disk snapshot: it keeps its mark; the
  hand-swap run still proves rollbacks and still counts its blind writes;
- a cursor format change: a `410` with the mark unchanged.

No proof is deleted. Settle (0h, I1) stays the per-node half of the sync:
its rule-9 lookups, its copy read and its H4 review `restored` for a base
it cannot prove. The mark adds the hold (`held_back`): a held frozen request
is looked up before anything, even with the fingerprint matching, and its
`unknown_request` is final.

## A server or proxy that shows no mark

The guide, "What it does not cover": no `Techo-Mark` where one should be
means the client is not covered. A server that never shows one leaves the
client as safe as it is today:

- An answer with no mark is judged exactly as before. It neither reveals a
  restore nor settles anything the mark would.
- A request sent with no mark is never held as final by the mark: its
  `unknown_request` after a restore is not final (a copy with none can still
  land), and the old rules decide: rule 9, the covered flag, the review.
- The rollback proofs and the `410` stay.

A proxy that strips the mark **after the client learnt one** is not
covered either, and the client does not claim today's safety there; it
stops, visibly, within a budget (the M1r2 review, round 3):

- **Stripped from the sync's read alone** (S2-C): the read decides nothing
  and goes again; after four reads the sync stalls with "the restore mark
  could not be read", for the person to resume. Every answer meanwhile is
  set aside: nothing settles, nothing is written blind.
- **Stripped from every answer** (S3-3): a `412` `restored` to a copy with
  the mark synced to brings a sync whose read shows none, so it stalls the
  same way. Without that, the queue would rebase and send again, and the
  incoming core start again, on every refusal, without end.

Each model explores both, across a restore, and ends at that stall.

The incoming model's "no mark" run reproduces 0h's restore run with
archives and moves end for end, 170 writes of ours landed over another's
version among them.

## What the mark closes, and what it does not

The 0h window: after `techo restore` a write of ours could land on a
revision number the restore reused, over another device's version, unseen.
With the mark sent, it cannot: an old-mark copy is refused, and a copy with
the new mark names a revision read under it. The incoming explorations
count no such write in the four `techo restore` runs (6, 170 and 0 before in
the first three; the fourth starts from an install that holds no mark)
and assert it on every write that carried the mark.

Not covered, as the guide says: a client that sends no mark; a server
before the mark, or a proxy that strips it (above: a stall, not today's
safety); a database file put back by hand (it keeps its mark: the
hand-swap run keeps its 8 writes, each the guide's limit). And, from this
client: **what was settled before any sign of the restore stays**. A
write that landed, was answered and taken before the client saw any
answer of the restored database, then lost to the restore, is not sent
again by the mark's rules (no request is waiting); incoming's settle
reviews it `restored` (0h, H4). Once the client has a sign (a sync due,
or the new mark synced to), nothing is settled by an answer of the
replaced database: every model checks it on every transition.
Nor is a bulk tag command that finished before the restore run again when
the restore undid its renames: a rename names no node and holds no request
once its loop ends, so nothing is held or looked up; the old name comes
back on the nodes the backup holds.

**One end is not yet right** (the M1r2 review, round 4, S2-2). A create
established by the replaced database inside that window (its `201` taken
before any sign of the restore) hands the Note to upload. Upload's first
`PUT` is refused `412` `restored`, the sync shows the restore, and the head
read under the new mark answers `404`: the node never existed in the
database now serving. Upload ends `dead`, though the Note is the user's
and should be reviewed (made again, or chosen by the person). Neither
per-Note model can show it: create ends at the handoff, upload starts at
a base. It is M1r3's end-to-end check's first target (below).

### What M1r3's end-to-end check must target

The per-Note and per-node models hold one machine each. These are the
cases only the shell, all machines at once, can show (the M1r2 review,
round 4):

1. Several Notes sharing one sync.
2. Handoffs between machines across a restore: the create established by
   the replaced database and dead in upload (above); a queue child waiting
   on such a parent.
3. Real retry timing, the sync's read answering after its resend or after
   the stall.
4. A reverse proxy dropping custom headers on a 4xx or a 401, only on the
   sync read's route.
5. A restore that rolls back the keys table: a 401 everywhere, no mark on a
   401.
6. Two restores in a row, and a hand-copied file after a restore.
7. A restore during the feed's bootstrap or mid-page, and the order of
   settle against the per-node holds.
8. Crash durability across an establishment and across the sync's due and
   stalled states.
9. Settle's `updated` fingerprint against real timestamps.
10. The cost and order of `restore-learned` with many nodes.

And the kinds and phases no restore run has (Bounds): a purge, move-children,
trash, untrash, unarchive, wontdo, reopen, link and unlink edges, the tag
command, `review` and `watch`. The review's advice, round 5:

- dependency chains across a restore: a child's held move into a parent
  whose create the restore lost; orphaning;
- a folder purge's compound with a `has_children` loop;
- many nodes receiving `restore-learned` together, and the order of their
  reads and holds;
- a tag command's loop;
- reviews and watches holding landings taken under the old mark;
- more than three peer acts, more than one crash, two restores;
- a stalled sync with many records out;
- late sync reads of an earlier round through a real HTTP stack;
- every `techo-machine-no-transition` stop: since round 5 a row takes only
  combinations of facts the models met (machines.md), so such a stop
  names a combination to explore in its model, then regenerate; the table
  is never patched by hand. The shell's own specs met one, an uncovered
  create's budget spent, now a named spec.

## Bounds

- **What no queue restore run has** (round 5). No restore run takes these
  across a restore: a purge (its `has_children` 409 depends on other
  nodes), move-children, trash, untrash, unarchive, wontdo, reopen, link
  and unlink edges, the tag command, and the `review` and `watch` phases
  of every kind (the coverage table requires none of them). Named
  specifications hold a held edge and a tag command called again; the rest
  is M1r3's end-to-end check's (below).
- **One backup and one `techo restore` a run**, in every model. The
  backup may be taken at any point (the server traces take it at the
  start). A second restore, and a mark that comes back, are not modelled.
- **No lookup answered before a restore and read after it** is a bound of
  the server's reference model. Ours do explore it in upload, create and
  the incoming core: such an answer shows the old mark and is dropped
  (rule 4). The queue's reads and lookups are atomic, each answered and
  read at once, its answer showing the mark the database has then; but
  rule 9's read and its look are two steps: a restore, and the sync another
  node's answer brings, can come between them. The sync reads again any
  read or look under way, so no head read before it is used after it (the
  M1r2 review's case, explored to its fixpoint).
- **The mark is the client's only evidence.** No model hands a client the
  database's mark: each delivery passes the client its record and the
  answer, and the client learns the mark now only from the sync's own read,
  a request like any other (losable, sent again after a crash, within its
  budget). A named spec checks only names: that the functions judging marks
  have the record and the answer as their only parameters, and that none
  has one for the database's mark "now". The evidence is the models' own
  deliveries, not that spec.
- **The first mark.** Runs start on a server that shows the mark, with the
  client holding it, or on one that never does; and, since the M1r2
  review, from an install from before the mark (its bases hold none), with
  no mark met yet or one met on another Note, with and without a restore.
  The model's upgrade is to slice 10, before the mark: a server that starts
  showing the mark mid-run is not modelled.
- **The bulk tag command** takes the mark its call's answer shows, with no
  sync's read: a call names no revision and goes again whatever mark it
  carried, so a late answer's mark costs a refusal and another call, never
  a write on a version unseen.
- **A copy sent with no mark.** After a sync, `unknown_request` is final
  only if every copy carried a mark: upload keeps each request's mark,
  the queue each `Sent`'s, create notes a copy sent with none (`bare`).
- Explorations: upload to depth 4 from six restore seeds (the sixth, the
  M1r2 review's round 3: our write landed after the backup, its `200`
  delayed and a copy out, so the replaced database's `200` meets a sync
  due), to depth 5 from
  three records (merging, review, handoff) decided on a head the restore
  undoes, one peer act before the backup is restored and one after, and to
  depth 5 from an install from before the mark (and one refused with its
  base still unmarked, whose retry reads first), with and without a
  restore, and from both sides of a restore (a copy answered before it,
  one served after, in either order, for a client holding the mark and one
  holding none), and to depth 5 from a late refusal of an old copy after
  the hold released its request (the run that reaches rule 5's finality
  check); create to depth 5 from seven, the third round 3's create made
  after the backup with its `201` delayed, the last two both sides of a
  restore in either order; upload and create to depth 7 from a write (a
  create) out across a restore behind a proxy that strips the mark, from
  the sync's read alone or from every answer; the queue's restore script to its
  fixpoint (one peer act, one loss, no crash), the M1r2 review's script (a
  move refused, retried, refused again, three peer acts either side of the
  restore, one loss, no resend on a timeout) to its fixpoint, and the restore
  script from an install from before the mark, without a restore (with
  resends) and with one (without), and a save across a restore behind
  each stripping proxy to its fixpoint; and (round 4, so the runs find this
  class of fault themselves) rule 9's recovery of every kind of step across
  a restore, each to its fixpoint: a create refused once (409, its folder
  trashed), its ID given up and still unsettled, retried, its retry's
  `412` sending it to rule 9's look, two peer acts, a resend and a crash,
  the backup before or after the first landing; a create whose answers are
  lost; a replace, a move, an archive and a Task's done each outdated by a
  peer's edit, with a loss and a crash. The model prints, over every
  restore run, the phase and kind of step of every record a restore's sync
  met, and fails if a required cell (each kind queued, out, stalled and in
  rule 9's read; a create and a move refused and in rule 9's look) was
  never met. A cell reached means a sync met such a record and every check
  held after it, not that each line of the sync's handling there is needed:
  the hold of a stalled request is redundant (its next copy is refused
  `restored`, which holds it), kept so the hold comes at once (round 5); the incoming core's four restore runs at
  depth 12 (the fourth from an install from before the mark), one behind
  each stripping proxy at depth 11, and the one
  with archives and moves again on a server that shows no mark (the run
  that exposes a base's place taken from what was sent, which the mark's
  own runs never show: no write lands blind there).
  The bulk tag command's model has no restore run: named specifications
  hold its call, its refusal and its call again. What is left: upload's
  five restore seeds keep one peer act (with two, depth 4 grows the run
  about two and a half times and finds nothing new; the records' seeds
  carry the act before the restore instead), and its records' run reaches
  the review's path whole only in its drains (depth 6 reaches it directly,
  four times the states); the queue's review script runs with no resend on
  a timeout, and so does its first-mark run across a restore. The sync's
  read made the queue's restore runs about twice and its first-mark run
  across a restore about ten times larger, round 3's sync before every
  answer about a third larger again, and round 4's quiet while a sync is
  due smaller again: the queue's twenty-six runs take about ten minutes in
  the container.
- After a restore, the per-node models check the mark's properties (below),
  not the one lineage's oracle (true base, precision): that oracle assumes
  one history.

## Verification

Named specifications, each failed by a mutant of its suite:
[check-tag-nodes.py](check-tag-nodes.py) `RestoreMarkTests` (create and
upload), [check-operations-specs.py](check-operations-specs.py)
`RestoreMark`, [check-feed-contract.py](check-feed-contract.py)
`RestoreMark`, [check-tag-bulk-specs.py](check-tag-bulk-specs.py)
`RestoreMarkTests`. After a restore, every transition of a per-node model
is checked for: R2 (a copy of a write that landed in the database now
serving is never refused `restored`); no request changes that database
twice; while a sync is due no answer settles anything and nothing but its
read is sent; every record has a shape rule 9 can decide from (a read
holds a base, a true base or a copy: round 4, the check the widened run
tripped first); once the client has
a sign of the restore (a sync due, or the new mark synced to), no request
is called landed unless the database now serving holds it (the M1r2
review, round 3, S1-A: each model's run of the old judgement, which took a
late answer showing the mark synced to, trips it: upload, create and the
queue in their restore runs, the incoming core in its first `techo
restore` run); a landed belief from an answer under the new mark is true of it, a
never one cannot land there; an answer of the replaced database changes
nothing; a held request is sent again only after its own lookup said
`unknown_request` under the new mark, and that answer is taken as final
only while no copy of it with the mark now is out (upload; the late-refusal
run reaches it, and the mutant that holds again is caught there); a write
that carried the mark lands only on the version it was made from; a node is
called dead only after a purge of it in either database, and no sync drops
a landing a record took under the old mark and was still recovering: it is
held again (the queue; one settled before the client learned the restore is
the guide's limit, "What the mark closes"). The incoming core
asserts the landing check on every write, except after a hand swap, and
both round-3 checks on every delivery. A drain ends only at rest, or at
the sync stalled behind a proxy that strips its mark: never with a sync
due and nothing to send. The M1r2
review's paths, a merge decided on a head the restore undid, a queue
recovery reading under the old mark across the sync, a landing taken under
the old mark and lost to the restore (a create, a move), and a landing of
the replaced database met with no mark held, are named specifications;
the explorations above reach them.

The server's six restore trace files replay whole in
[check-request-traces.py](check-request-traces.py), every mark compared.
Of their 774 copies that arrive after a restore, 1 carries the new mark:
the replay holds above all the refusal of old-mark copies and the replay
of landed ones; a write sent under the new mark is held by the models'
explorations.

## Questions for the guide

The one list for this slice. Each: the sentence to add, why the client
needs it, what the client does today.

1. **"A `412` `restored` showing the mark you synced to settles a held
   request as `unknown_request` does."** The server's reference client sends
   a held request again after such a refusal with no lookup
   (`restore-clients.json`, any-mark and the others); rule 5 says
   "Otherwise ask". The sentence would save one lookup. Today: the client
   asks the lookup.
2. **"An answer showing a mark you synced away from is late: drop it; it
   asks for no new sync."** Rule 3, read alone, syncs again on any mark not
   the one synced to. A second sync after the held request went again with
   the new mark would hold it once more, and its `unknown_request` would
   then not be final (a copy with the new mark is out). Today: the client
   keeps the marks it synced away from and drops such answers (rule 4); and
   a late `restored` refusal of an old copy, showing the mark synced to,
   holds nothing again once the base is read under it (a named spec; the
   upload model checks that no `unknown_request` is taken as final while a
   copy with the mark now is out).
3. **"Rule 5's re-send is for a request you still want; a given-up one is
   settled by the lookup and never sent again."** Rule 5 holds back "one you
   gave up too", then says "send the request again". Today: a given-up
   request is never sent again; its `unknown_request` after the sync is final
   when every copy carried a mark, and it is dropped.
4. **"A link or an unlink names no node to compare: after
   `unknown_request` it is sent again."** Rule 5 gives the node as it was for
   a create (no node), not for a link. Today: a held link or unlink is sent
   again unchanged, as the reference client does.
5. **"Which `400` and `413` show the mark."** "A `400` that needed the node
   read first has it": a refused tag, a body too large and props too large
   are not named. Today: the models show none on them, and an answer with
   no mark is judged as before: right either way.
6. **"Move-children and a tag command, refused `restored`, are called
   again with the new mark."** They take no request ID, so rule 5's lookup
   cannot apply. Today: a tag command calls again; move-children reads the
   folder and calls again on the folder as it was, else rebases.
7. **"Take your first mark, and the mark of every sync, from a read you send
   after the answer that showed you another: that answer may have been made
   by a database a restore has since replaced."** Rule 2 ("Before your first
   answer you hold no mark") reads as if the first answer gives it; rule 3
   reads as if the answer that shows another mark gives the one to sync to.
   Either, taken from a late answer of the replaced database, syncs the
   client to it, and every answer after is dropped (the queue's
   explorations wedge on it). Today: no mark is taken from such an answer;
   the sync's own read, sent after it was received, decides. That rests on
   what the guide already says, "It was read at the same moment as the
   answer's data" ("The restore mark", "On answers"), and on order alone: a
   request sent after an answer was received is served after that answer
   was, so it never shows an older database. No sentence is needed for
   that; the one above is for rules 2 and 3.
8. **"While you sync, an answer settles nothing, whatever mark it shows."**
   Rule 3 says an answer showing another mark means sync; it says nothing
   of an answer that comes while the sync is under way showing the mark
   synced to. Such an answer can come from the database a restore replaced
   (its `200` delayed, the restore's `412` `restored` first): taken, it
   calls a write landed that the database now serving never held, and
   nothing after it is held or sent again (the M1r2 review, round 3,
   S1-A). Today: every answer but the sync's own read is set aside while a
   sync is due; its request is sent again or looked up once the sync
   decides. This rests on the guide as it is; the sentence would say it.

## Open, for the owner

- **A merge from a base the restore may have lost.** Rule 5 merges a write
  lost to the restore "as after a `412`", from the node it was made from.
  When that node was itself a write of ours the restore lost, the merge
  takes the restore's undoing of it as a peer's change. Incoming's settle
  (0h, H4) reviews `restored` when it cannot prove the base; the per-node
  models follow the guide's merge. Proposed: settle decides first in
  production (M2a), so the per-node merge only meets a proven base; else
  the per-node machines review instead.
- **The create's attempt budget in the shell.** The regenerated create
  table stalls a create whose budget is spent (the model's; its
  restore run reaches the row first; main's tables had none).
  The shell keeps main's behaviour: for a create being sent it counts that
  budget in its own resends, so the table's stall comes where its cap
  (`techo-sync-create-resends`, 7 sends, about a minute of backoff)
  stopped the Note on main, with main's words (the cap is now a backstop)
  ([one-note.md](one-note.md#decisions-to-revisit)). Whether a create should
  stall sooner is not decided here.
- **A fresh client's first mark.** A create or a write sent before a first
  mark is held carries none and is not covered by it. Proposed as is.
- **The sync's stall** (round 3). Four reads that show no mark, the attempt
  budget, then a stall the person resumes, with "the restore mark could not
  be read". Nothing settles while it lasts, so every Note waits on it.
  Proposed as is; the words and where they show are M1r3's.

## What M1r3 implements

The shell (`techo-sync.el`) sends no mark and reads none in M1r2: every
answer is judged as one that shows none, so no mark fact holds and no row
that needs one is taken; a mark effect stops the Note with "outside this
slice" (one-note.md). The regenerated tables in
[../techo-machine.el](../techo-machine.el) went from 213, 315 and 142 rows
(create, upload, the queue) to 306, 566 and 352, and a fourth table, the
sync's, has 21 (round 3 moved the sync out of the create and upload
tables, and added the queue's keys that change nothing; round 4 added the
sends that wait while a sync is due, the sync's round, its `401`, and a
read answered after the stall; round 5 added a stalled sync's late reads
and kept every row to the combinations of facts the models met, so one
no model met has no row and the Note stops, machines.md says how). One
row that is no mark's is new to the shell: a create's dispatch with its
budget spent stalls, as the model always did; the explorations reach it
first in M1r2's restore run, for a covered create, and a named spec for
an uncovered one (round 5: until then the kept rows left the shell's own
case, `techo-sync-test-a-create-with-no-answer-stops-after-the-cap`, no
row). The shell counts that budget, for a create being sent, in its
own resends (`techo-sync-create-resends`), so the stall comes where main's
cap stopped the Note. M1r3 implements:

| Fact, event or effect (tables) | What the shell must do |
|---|---|
| `Techo-Mark` on every answer | Read it, 16 lower-case hex digits; keep it as that answer's mark |
| `techo-machine-sync` (the sync table) | One record for the client: `synced`, `due`, `stalled`; every answer a node takes goes through it first (`answer`) |
| `mark-new`, `unmarked-restored` (sync); `set-sync-due`, `write-sync-round` | The answer shows a mark that is neither the synced one nor in `left` (or any while none is held), or is a `412` `restored` showing none that the node judges a sign (upload: to a copy of a base read under the synced mark; queue: to a copy not of a stale base; create: always): the sync falls due, durably, a new round; the answer settles nothing |
| `syncing` (create, upload, queue) | A sync is due or stalled: every answer the node takes is set aside (its rows change nothing); no dispatch, resend or re-check is sent (those rows keep the state and send nothing; a timer's may note `may-have-landed`); a person's resume or retry leaves the stall or refusal and sends nothing (its request waits); the queue takes no read, look or ask |
| `dispatch`, `budget-spent`, `send-sync`, `write-sync-count`, `set-sync-stalled` (sync) | Send the sync's own read, carrying the sync's round, again on its timer, one still out or not; after four with no answer showing a mark, stall (`sync_stalled` "unanswered") with "no answer to the sync's read showed the restore mark" |
| `resume`, `clear-sync-stalled` (sync) | The person resumes a stalled sync: a new budget of reads |
| `mark-read`, `unauthorized`, `mark-none`, `other-round`, `mark-first`, `mark-same` (sync) | A read's answer, due or stalled: a `401` stalls the sync (`sync_stalled` "401") with "log in again", as any 401; a fault, no mark, or a read of an earlier round decides nothing; else `clear-sync-due`, `write-synced-mark` (the read's mark), `write-marks-left` (below), `write-sync-count` (zero), `clear-sync-stalled`; and for another mark than the synced one, a restore, `restore-learned` |
| `write-marks-left` (sync) | `left` gains the mark the answer that brought the sync showed (none for `unmarked-restored`) and the mark synced to before, less the read's own mark: one rule for the first mark, the same mark and a restore, from what the record holds and the read shows |
| `restore-learned` (sync effect; create, upload, queue event) | Step every node machine with `restore-learned`: a request out is held and its node read again; a queue recovery reads again (a create's asks its given-up IDs anew); a landing taken is held again; a given-up ID's landing learnt is forgotten. The incoming core starts again as on a `410` (M2a ports the core) |
| `mark-old` (create, upload, queue) | The answer's mark is in `left`: the answer settles nothing |
| `mark-none` (create, upload) | A `412` `restored` with no mark: to a copy with the synced mark, a sync (above); upload, to a base read before the sync, hold and read the node |
| `mark-unheld`, `bare`, `set-sent-unmarked` (create) | A create sent before any mark was held: noted, so its `unknown_request` after a sync is not final |
| `took-landing`, `set-landing-taken` (queue) | A landing taken under the old mark when the sync comes: hold that request again and look it up (rule 5) |
| `base-mark-stale` (upload, queue) | The record's base mark is not the synced mark |
| `base-unmarked` (upload, queue) | A base from before any mark was kept: read the node before writing it |
| `reading`, `set-reading`, `clear-reading` (upload) | Rule 1's read, durable: the frozen request waits for it, none of it sent |
| `sent-mark-stale` (queue) | The frozen request's copies carry a mark that is not the synced one |
| `held`, `asked-held`, `no-node`, `frozen` (create); `asked-held`, `marked`, `as-it-was`, `frozen` (upload); `held`, `as-it-was` (queue) | Rule 5's facts, from the record, the read after the sync, the request's mark and its node as it was |
| `restored` (event: create, upload, queue) | A `412` with code `restored` |
| `write-base-mark` (upload, queue) | Store the base's mark with the base |
| `set-held`, `clear-held` (all three) | The durable hold |
| Every write | `Techo-Mark`: the base's mark for a write naming a revision; the synced mark for a create, a link, an unlink, a tag command; none before any mark was met |
| Rule 1 | A base kept from before any mark was met: read its node again before writing it (`base-unmarked`) |
| A record or a recovery the sync meets | Upload: hold a merging, review or handoff record and read its head again; queue: read again a node in rule 9's read or look (`restore-learned`) |
| The node as it was | Keep it with each waiting write: the base at freeze (upload, queue), nothing for a create |
