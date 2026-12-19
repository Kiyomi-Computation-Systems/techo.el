# The restore mark

Status: **proposed**. Slice M1r2 of [M1](milestones.md#m1r-the-restore-mark-before-the-store):
the mark in the models. The shell took it in M1r3
([below](#what-m1r3-implements)).

A revision number is true only inside one history of the database. After
`techo restore`, revision 2 can be other text than the revision 2 the
client holds. The guide at the pin (`d05caf1`, "The restore mark") gives
the database a **mark**, shown on its answers and taken back on writes; a
write whose mark is not the database's is a `412` `restored`, and nothing
is written. This note says how the client uses it. The guide is the
contract; the server's traces and source are what this build does.

## The five rules, as this client applies them

1. **Keep the mark with every revision held.** The base's mark is the mark
   of the answer it was read in. Upload and the queue keep it on the record
   (`mark`); the incoming core keeps it on `Base` and the epoch's mark on
   its record. A create holds no revision (a queue record made locally
   keeps the mark of the last sync until its base comes). The guide adds:
   "A revision you held before you kept marks has none: read its node
   again before you write it." This build reads none such: nothing is
   sent or taken before its first mark (rule 2), so every base it reads
   comes with one. A record an earlier build stored is not migrated
   ([store.md](store.md#what-is-kept-and-where)).
2. **Send a revision only with its own mark.** A replace, a move, a Task
   or lifecycle command, a purge and move-children carry the base's mark. A
   create, a link, an unlink and a tag command carry the mark of the last
   sync (`synced`). A client that holds no mark has a sync due from the
   start, so its first write waits for the sync's own read: the guide,
   "Before your first write, read once: `GET /v1/changes/latest` gives you
   a mark. A client that keeps marks never sends a write without one." A
   new store reads it once signed in, so a first save is one `PUT` answered
   `201`. A write frozen from a base read before the last sync carries
   that base's old mark: the server refuses it `restored`, and the node is
   read again (rule 3). A revision is never sent with a mark it was not
   read in.
3. **Another mark brings a sync; the sync's own read decides.** No mark is taken from the
   answer that shows it: an answer can be late, made by a database a restore replaced. The
   guide says so at the pin (rule 3, question 7): "The mark you are now synced to is the one
   the sync's own reads show, not the mark of the answer that told you: that answer may be a
   late one, from a database already replaced." An answer showing a mark other than the one
   synced to (or any mark, while none is held) settles nothing; a sync falls due (`suspect`,
   durable). **While a sync is due the client does not know which database is serving, so no
   answer settles anything, whatever mark it shows**, the mark synced to included (the M1r2
   review, round 3): each is set aside, its request still out, to be sent again with its ID
   or looked up once the sync decides. **Nor does a Note send anything but the sync's read**
   (round 4): a dispatch, a timer's resend or a re-check waits, so no attempt budget is
   spent and no answer (a `401` among them) is set aside unseen; once the sync decides, the
   work goes on by itself. A person's resume or retry is kept, durably: the stall or the
   refusal is left at once and its request waits for the sync like any other (round 5;
   create's resume and retry send nothing, so they never waited). The sync's own read is a
   request sent after the answer was received, so it is served after it: the mark it shows
   is the database's since. Each read carries the round of the sync it was sent for: a read
   of an earlier sync, still out when another fell due, was served before the answer that
   brought this one, and decides nothing (round 4). The same mark as synced to: the answer
   was late, its mark goes to `left`, and work goes on. None held yet: it is the first mark
   (the incoming core starts again under it). Another: a restore. The new mark is the one
   synced to, and the old one is kept in `left`. Upload, create and the queue hold every
   request sent with the old mark and read its node again (`restore-learned`, every node);
   the incoming core starts again exactly as after a `410` (the sync *is* the rebuild) and
   settles every node with a base. Nothing read under the old mark is kept across the sync:
   an upload record (merging, review, handoff) is held and reads its head again; a queue
   recovery under way (the give-up rule's read or look; the rule is the guide's "Giving a
   request up") reads again from its base, every given-up ID asked anew, and a landing it
   took under the old mark is held again, looked up and sent again on the node as it was
   (rule 5). A create's recovery has no base: its given-up IDs are asked anew, and then,
   with none of ours found and no node (none purged) under the new mark, the create goes
   again; a node none of ours made is an identity review, as after its `412` (round 4, S1).
   A given-up ID's landing learnt from the replaced database, on a record at rest or
   refused, is forgotten and asked anew too (round 4, S3-3). The queue's reads and lookups
   are atomic, each answer read with the mark the database shows then: one that shows
   another mark is set aside the same way, and none is asked while a sync is due. The marks
   left are one rule for all three outcomes: `left` gains the mark the answer that brought
   the sync showed and the mark synced to before, less the read's own mark. A `412`
   `restored` to a write whose base was read before the last sync is any database's answer
   to a stale mark: that request is held and its node read again, no sync. A `412`
   `restored` that shows no mark (a proxy stripped it), to a copy sent with the mark synced
   to, is a sign of a restore with no mark to read: a sync falls due, and its read decides
   (create, which keeps no mark per copy, always syncs). A read that shows no mark, or gets
   no answer, decides nothing: it goes again on its timer, one still out or not, at most
   four times (the attempt budget), then the sync stalls, for the person to see ("no answer
   to the sync's read showed the restore mark": true of a read lost and of one stripped) and
   resume; a read that answers after the stall still decides. A `401` to the sync's read
   stalls it at once, shown as any `401` is ("log in again"). Nothing settles while it
   lasts. The guide adds, at the pin: "Every read of one sync shows the same mark. If two
   differ, start the sync again." The client's sync decides on its one read; the reads after
   it, a held request's head read and lookup, are answers like any other, so one showing yet
   another mark brings a new sync and settles nothing. That sync's read, a restore, holds
   the request again under the new mark and starts its hold again from its read (M1r4: a
   named spec each for upload and create,
   `test_*_a_hold_whose_read_shows_another_mark_starts_the_sync_again`; the hold runs
   explore a second `techo restore` during a hold, and the tables take `restore-learned`
   with `held`). And a second read of one round, answered after the first decided, is
   dropped: the models may have two out, the shell one.
4. **An answer settles a request only under the mark it is judged by.** An
   answer showing a mark in `left` is late, from the database the restore
   replaced: it settles nothing, not a landed, not a `412`, not a link that
   was "already there". It asks for no new sync either (question 2).
5. **Hold back, look up, send again only on the node as it was.** After the
   head read under the new mark, each held request's lookup is asked, every
   given-up ID first. **Whatever meets a hold but its own answers** (a
   timeout, a `5xx`, a `401`, a save, an answer showing a mark left behind,
   a second restore) leaves the request held and changes nothing else; the
   hold then starts again from its first step, the node's read, on the
   timer's retry or the person's resume (M1r4). The hold sends only reads
   and lookups, so going again is always safe. A save is taken as at any
   time and goes after the hold; a second restore holds the request again
   under its mark. The restart is for the hold's own two steps: a copy
   read because a given-up write was found landed is read again, never
   skipped; and a sync asks again a given-up request found landed before
   it, for the database now serving to settle (the M1r4 review: else our
   own write was merged as a peer's). Found: it landed, the backup held it, at that
   revision: recovered as from a replay, never called lost, never applied
   twice. `unknown_request`: it never lands, because every copy
   carried a mark (the guide: "`unknown_request` is final here only because
   every copy carried a mark"), and every copy this client sends carries
   one. Then the
   frozen request: on the node as it was, it goes again unchanged, its ID,
   with the new mark; otherwise it is lost to the restore and decided as
   after a final `412`. A given-up request is never sent again; the guide
   says so at the pin (question 3): "A request you gave up is never sent
   again or merged. The lookup settles it, and `unknown_request` is its
   end."

## The node as it was

The guide: "the same revision and everything else a `GET` shows: content,
state, parent, tags, props; for a create, no node". Each waiting write
keeps it, taken when the request is frozen:

| Model | Kept with the write | As it was |
|---|---|---|
| Upload ([check-note-upload.py](check-note-upload.py)) | `Attempt.was`, the base `Version` | the head equals it: revision, text, title, tags, state, parent |
| Create ([check-note-create.py](check-note-create.py)) | nothing: no node | the read after the sync answers `404` |
| Queue ([check-operations.py](check-operations.py)) | `Sent.was`, the base `Node`; `None` for a create | the head equals it: revision, kind, state, parent, text, links in the body, tags, status; a create: no node, and none purged |
| Queue, a link or unlink | no revision is named | always: sent again (question 4; the guide at the pin: "A link or an unlink names no node to compare: after `unknown_request` it is sent again unchanged.") |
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
means the client is not covered. The guide describes no Techo that shows
none. This client sends no write without a mark: a client that holds none
has a sync due, and only the sync's own read can give it one. Behind a
server or proxy that shows none from the start, every such read shows
none, and the sync stalls, visibly, before the first write (the sync
table's `mark-none`, then `budget-spent`): nothing is sent and nothing
settles. The incoming core's model keeps a run on a server that shows no
mark, its write sent with none: the rollback proofs and the `410` are all
it has there, and they stay.

A proxy that strips the mark **after the client learnt one** is not
covered either; the client
stops, visibly, within a budget (the M1r2 review, round 3):

- **Stripped from the sync's read alone** (S2-C): the read decides nothing
  and goes again; after four reads the sync stalls with "no answer to the
  sync's read showed the restore mark", for the person to resume. Every answer meanwhile is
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
count no such write in the three `techo restore` runs (6, 170 and 0 before)
and assert it on every write that carried the mark.

Not covered, as the guide says: a client that sends no mark; a proxy that
strips it (above: a stall); a database file put back by hand (it keeps its mark: the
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
a base. It is M1r3's end-to-end check's first target (below), which
meets it with a real `techo restore`: still `dead`, printed as a known
gap, never a pass. A known limit of a restore since M1r4
([below](#not-done-and-where-it-goes)).

### What M1r3's end-to-end check must target

The per-Note and per-node models hold one machine each. These are the
cases only the shell, all machines at once, can show (the M1r2 review,
round 4):

1. Several Notes sharing one sync. **M1r3: met** (four Notes at the
   first of three restores).
2. Handoffs between machines across a restore: the create established by
   the replaced database and dead in upload (above); a queue child waiting
   on such a parent. **M1r3: the first met, a known gap; the queue is
   M3a's.**
3. Real retry timing, the sync's read answering after its resend or after
   the stall. **M1r3: reads that show no mark, four, then the stall and a
   resume; a read answering after its resend cannot happen here (one
   request at a time).**
4. A reverse proxy dropping custom headers on a 4xx or a 401, only on the
   sync read's route. **M1r3: a proxy that drops `Techo-Mark` from every
   answer of that route, across the second restore.**
5. A restore that rolls back the keys table: a 401 everywhere, no mark on a
   401. **M1r3: met; no sync. Since M2a2 the edit, from a base read before
   the last sync, waits for its Note's read, and the feed's `latest`
   meets the `401`. After
   the login a new create meets the third restore and is held, read,
   looked up and made again with the new mark.**
6. Two restores in a row, and a hand-copied file after a restore. **M1r3:
   three restores; no hand-copied file.**
7. A restore during the feed's bootstrap or mid-page, and the order of
   settle against the per-node holds. **Not met: the feed is one path,
   and settle M2a's.**
8. Crash durability across an establishment and across the sync's due and
   stalled states. **Not met: the store is memory until M1a.**
9. Settle's `updated` fingerprint against real timestamps. **M2a's.**
10. The cost and order of `restore-learned` with many nodes. **Order: by
    node ID, one request at a time, the rest owed; cost not measured.**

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
  is never patched by hand. The shell's own specs met one, a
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
  start). A second restore is modelled only in M1r4's hold runs (upload
  and create): `techo restore` again, from the same backup, while a
  request is held from the first. A mark that comes back is not modelled.
- **A hold interrupted** (M1r4) is explored from two seeds in each of
  upload and create, a request held after a restore with its node's read
  out or its lookup: every fault (a `401` among them), a timeout, a save
  of each field, a crash and a second restore, to depth 6, the drains
  carrying each state to its end. No peer acts there, and no refused
  save; the queue has no such run (below).
- **No lookup answered before a restore and read after it** is a bound of
  the server's reference model. Ours do explore it in upload, create and
  the incoming core: such an answer shows the old mark and is dropped
  (rule 4). The queue's reads and lookups are atomic, each answered and
  read at once, its answer showing the mark the database has then; but
  the give-up rule's read and its look are two steps: a restore, and the
  sync another node's answer brings, can come between them. The sync
  reads again any read or look under way, so no head read before it is
  used after it (the M1r2 review's case, explored to its fixpoint).
- **The mark is the client's only evidence.** No model hands a client the
  database's mark: each delivery passes the client its record and the
  answer, and the client learns the mark now only from the sync's own read,
  a request like any other (losable, sent again after a crash, within its
  budget). A named spec checks only names: that the functions judging marks
  have the record and the answer as their only parameters, and that none
  has one for the database's mark "now". The evidence is the models' own
  deliveries, not that spec.
- **The first mark.** The create model starts a fresh client too, which
  holds no mark: its sync is due, and its first create waits for the
  sync's read (the restore run serves that read on either side of a
  restore). Upload and the queue start from a client that holds the mark;
  each keeps a guard for one that holds none (`synced is None`) that no run
  reaches. The incoming core's runs start on a server that shows the mark,
  the client holding it, or on one that never does. A server that starts
  showing the mark mid-run is not modelled.
- **The bulk tag command** takes the mark its call's answer shows, with no
  sync's read: a call names no revision and goes again whatever mark it
  carried, so a late answer's mark costs a refusal and another call, never
  a write on a version unseen.
- **Every copy carries a mark.** After a sync, `unknown_request` is final
  only if every copy carried a mark. Create, upload and the queue check, on
  every transition, that no create or write goes with none (rule 2).
- Explorations: upload to depth 4 from seven restore seeds (among them the
  M1r2 review's round 3: our write landed after the backup, its `200`
  delayed and a copy out, so the replaced database's `200` meets a sync
  due; and both sides of a restore, a copy answered before it and one
  served after, in either order), to depth 5 from
  three records (merging, review, handoff) decided on a head the restore
  undoes, one peer act before the backup is restored and one after, and to
  depth 5 from a late refusal of an old copy after
  the hold released its request (the run that reaches rule 5's finality
  check); create to depth 5 from seven, the third round 3's create made
  after the backup with its `201` delayed, the sixth both sides of a
  restore in either order, the seventh a fresh client whose sync's read is
  out, served on either side of the restore; upload and create to depth 7 from a write (a
  create) out across a restore behind a proxy that strips the mark, from
  the sync's read alone or from every answer; the queue's restore script to its
  fixpoint (one peer act, one loss, no crash), the M1r2 review's script (a
  move refused, retried, refused again, three peer acts either side of the
  restore, one loss, no resend on a timeout) to its fixpoint, and a save
  across a restore behind
  each stripping proxy to its fixpoint; and (round 4, so the runs find this
  class of fault themselves) the give-up rule's recovery of every kind of step across
  a restore, each to its fixpoint: a create refused once (409, its folder
  trashed), its ID given up and still unsettled, retried, its retry's
  `412` sending it to the give-up rule's look, two peer acts, a resend and a crash,
  the backup before or after the first landing; a create whose answers are
  lost; a replace, a move, an archive and a Task's done each outdated by a
  peer's edit, with a loss and a crash. The model prints, over every
  restore run, the phase and kind of step of every record a restore's sync
  met, and fails if a required cell (each kind queued, out, stalled and in
  the give-up rule's read; a create and a move refused and in the give-up rule's look) was
  never met. A cell reached means a sync met such a record and every check
  held after it, not that each line of the sync's handling there is needed:
  the hold of a stalled request is redundant (its next copy is refused
  `restored`, which holds it), kept so the hold comes at once (round 5); the incoming core's three restore runs at
  depth 12, one behind
  each stripping proxy at depth 11, and the one
  with archives and moves again on a server that shows no mark (the run
  that exposes a base's place taken from what was sent, which the mark's
  own runs never show: no write lands blind there).
  The bulk tag command's model has no restore run: named specifications
  hold its call, its refusal and its call again. What is left: upload's
  seven restore seeds keep one peer act (with two, depth 4 grows the run
  about two and a half times and finds nothing new; the records' seeds
  carry the act before the restore instead), and its records' run reaches
  the review's path whole only in its drains (depth 6 reaches it directly,
  four times the states); the queue's review script runs with no resend on
  a timeout. The sync's
  read made the queue's restore runs about twice larger,
  round 3's sync before every
  answer about a third larger again, and round 4's quiet while a sync is
  due smaller again: the queue's twenty-four runs take about ten minutes in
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
read is sent; every record has a shape the give-up rule can decide from (a read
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
the guide's limit, "What the mark closes"); and (upload, the M1r4 review) a
step deciding on a head merges from our own write whenever the database
now serving holds one at the request's If-Match (D6). The incoming core
asserts the landing check on every write, except after a hand swap, and
both round-3 checks on every delivery. A drain ends only at rest, or at
the sync stalled behind a proxy that strips its mark: never with a sync
due and nothing to send. The M1r2
review's paths, a merge decided on a head the restore undid, a queue
recovery reading under the old mark across the sync, a landing taken under
the old mark and lost to the restore (a create, a move), are named
specifications; the explorations above reach them.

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
   request as `unknown_request` does."** Rule 5 says "Otherwise ask". The
   sentence would save one lookup. Today: the client asks the lookup.
   (As first written this cited `restore-clients.json` as the server's
   reference client. That file holds wrong clients, one trace each, as
   `scripts/request-traces.sps` says at the pin; the right client asks
   the lookup too.)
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
   again unchanged.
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

**Answered, 2026-12-05.** The owner had the list passed to the server
session; its answers are facts about the build at Techo `9066a81`, not
promises. Three became contract on Techo `main` at `748a236` (PR #38),
and are contract at the pin since it moved there on 2026-12-06: 3 and 4
in rule 5, and 7 in rule 3 (each quoted in [the rules](#the-five-rules-as-this-client-applies-them)
above), which also says "Every read of one sync shows the same mark. If
two differ, start the sync again." (where the client stands: rule 3
above). 1 and 8 are not in the guide; 2, 5 and 6 need no sentence.
As this build does it: an answer made inside the database job shows the
mark and one made before it shows none, so `props_too_large` can come
either way; `techo restore` refuses while a server holds the database,
yet an answer made before the stop can still arrive after answers of
the restored database.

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
  stopped the Note on main, with main's words (the cap is now a backstop;
  M1d2 removed it, and a create stalls at the model's 4)
  ([one-note.md](one-note.md#decisions-to-revisit)). Whether a create should
  stall sooner is not decided here.
- **A fresh client's first mark.** A client that holds no mark has a sync
  due from the start, so no create or write goes before the sync's own
  read gives one (rule 2). A new store reads `GET /v1/changes/latest`
  twice at sign-in: the login's read of the feed's end, then the sync's
  read. Proposed as is.
- **An edit not sent when a restore is learnt** (a known difference from
  the guide). The guide's rule 5, at the pin: "An edit made before the sync
  and not sent yet is held back the same way: its revision was read under
  the old mark." This client sends it once, with its base's old mark; the
  server refuses it `restored`, nothing written, and the request is then
  held and its node read (rule 3). Nothing lands on a version unseen; it
  costs one refused request. Planned for M2b.
- **The sync's stall** (round 3). Four reads that show no mark, the attempt
  budget, then a stall the person resumes. Nothing settles while it lasts,
  so every Note waits on it. Proposed as is. M1r3 shows "no answer to the
  sync's read showed the restore mark; every Note waits for it: resume
  (M-x techo-sync-resume) to read it again" (a `401`: "... log in again,
  then resume") where a stopped Note's message shows, and
  `techo-sync-resume` on any Note resumes the sync first.

## What M1r3 implements

In M1r2 the shell (`techo-sync.el`) sent no mark and read none, and a
mark effect stopped the Note "outside this slice". The regenerated tables in
[../techo-machine.el](../techo-machine.el) went from 213, 315 and 142 rows
(create, upload, the queue) to 306, 566 and 352, and a fourth table, the
sync's, has 21. Closed over each event's facts in M1r3's fix round (a late
answer showing a mark left behind, or one taken while a sync was due, had
rows no model met), they hold 793, 1,384, 565 and 21
([machines.md](machines.md#evidence-named-traces-and-explored-keys)). One
row that is no mark's was new to the shell: a
create's dispatch with its budget spent stalls; the shell counts that
budget, for a create being sent, in its own resends
(`techo-sync-create-resends`), so the stall comes where main's cap
stopped the Note.

M1r3 built the rows below; the last column says what was done and where
it differs ([one-note.md](one-note.md#the-restore-mark) says how the
shell runs it). Specs: 31 new shell ERT specifications; the round trip
restores the server three times ([one-note.md](one-note.md#verification)).

| Fact, event or effect (tables) | What the shell must do | M1r3 |
|---|---|---|
| `Techo-Mark` on every answer | Read it, 16 lower-case hex digits; keep it as that answer's mark | Done (`techo-http-mark`) |
| `techo-machine-sync` (the sync table) | One record for the client: `synced`, `due`, `stalled`; every answer a node takes goes through it first (`answer`) | Done: the store keeps it; the feed's answers go through it too |
| `mark-new`, `unmarked-restored` (sync); `set-sync-due`, `write-sync-round` | The answer shows a mark that is neither the synced one nor in `left` (or any while none is held), or is a `412` `restored` showing none that the node judges a sign (upload: to a copy of a base read under the synced mark; queue: to a copy not of a stale base; create: always): the sync falls due, durably, a new round; the answer settles nothing | Done |
| `syncing` (create, upload, queue) | A sync is due or stalled: every answer the node takes is set aside (its rows change nothing); no dispatch, resend or re-check is sent (those rows keep the state and send nothing; a timer's may note `may-have-landed`); a person's resume or retry leaves the stall or refusal and sends nothing (its request waits); the queue takes no read, look or ask | Done, before the table: an answer is set aside without asking it, and no Note is dispatched while the sync is due or stalled (below) |
| `dispatch`, `budget-spent`, `send-sync`, `write-sync-count`, `set-sync-stalled` (sync) | Send the sync's own read, carrying the sync's round, again on its timer, one still out or not; after four with no answer showing a mark, stall (`sync_stalled` "unanswered") with "no answer to the sync's read showed the restore mark" | Done: `GET /v1/changes/latest`; again after the create's backoff, never while one is out (one request at a time) |
| `resume`, `clear-sync-stalled` (sync) | The person resumes a stalled sync: a new budget of reads | Done: `techo-sync-resume` on any Note |
| `mark-read`, `unauthorized`, `mark-none`, `other-round`, `mark-first`, `mark-same` (sync) | A read's answer, due or stalled: a `401` stalls the sync (`sync_stalled` "401") with "log in again", as any 401; a fault, no mark, or a read of an earlier round decides nothing; else `clear-sync-due`, `write-synced-mark` (the read's mark), `write-marks-left` (below), `write-sync-count` (zero), `clear-sync-stalled`; and for another mark than the synced one, a restore, `restore-learned` | Done |
| `write-marks-left` (sync) | `left` gains the mark the answer that brought the sync showed (none for `unmarked-restored`) and the mark synced to before, less the read's own mark: one rule for the first mark, the same mark and a restore, from what the record holds and the read shows | Done |
| `restore-learned` (sync effect; create, upload, queue event) | Step every node machine with `restore-learned`: a request out is held and its node read again; a queue recovery reads again (a create's asks its given-up IDs anew); a landing taken is held again; a given-up ID's landing learnt is forgotten. The incoming core starts again as on a `410` (M2a ports the core) | Done for every Note, a stopped one too (its read is owed till resumed). The core's start again is M2a's: the feed's next page meets the `410` and stops |
| `mark-old` (create, upload, queue) | The answer's mark is in `left`: the answer settles nothing | Done, before the table; its request goes again after the backoff |
| `mark-none` (create, upload) | A `412` `restored` with no mark: to a copy with the synced mark, a sync (above); upload, to a base read before the sync, hold and read the node | Done |
| `took-landing`, `set-landing-taken` (queue) | A landing taken under the old mark when the sync comes: hold that request again and look it up (rule 5) | Not in the shell: the queue is M3a's |
| `base-mark-stale` (upload, queue) | The record's base mark is not the synced mark | Done (upload) |
| `sent-mark-stale` (queue) | The frozen request's copies carry a mark that is not the synced one | Not in the shell: M3a |
| `held`, `asked-held`, `no-node`, `frozen` (create); `asked-held`, `as-it-was`, `frozen` (upload); `held`, `as-it-was` (queue) | Rule 5's facts, from the record, the read after the sync and its node as it was | Done as far as the lookup: `unknown_request` on the node as it was sends the request again; not as it was, the Note stops before the merge (M2b). `found` (the backup kept the write): the tables read that revision back (`fetching`, or a stall staged there when the budget is spent), which is M2b's, so the Note stops saying the write landed. The give-up rule's lookups of given-up IDs they lead to, done |
| `restored` (event: create, upload, queue) | A `412` with code `restored` | Done (`techo-http-restored-p`) |
| `write-base-mark` (upload, queue) | Store the base's mark with the base | Done: the mark synced to |
| `set-held`, `clear-held` (all three) | The durable hold | Done (create, upload) |
| Every write | `Techo-Mark`: the base's mark for a write naming a revision; the synced mark for a create, a link, an unlink, a tag command; no write before the first mark is held (a sync is due until then) | Done for a create and a replace; the rest are M3a's |
| A record or a recovery the sync meets | Upload: hold a merging, review or handoff record and read its head again; queue: read again a node in the give-up rule's read or look (`restore-learned`) | A record here is a stopped Note: it takes `restore-learned`, its read owed till resumed |
| The node as it was | Keep it with each waiting write: the base at freeze (upload, queue), nothing for a create | Done: the attempt's `:was` |

### Not done, and where it goes

- **The create the replaced database established ends dead** (the end
  "not yet right", above): **a known limit of a restore** since M1r4
  (the owner, 2026-12-06), recorded, not modelled; the text stays in
  its file. The round trip meets it and prints it as a known gap. A fix
  would be the models', not the shell's. The upload model
  would need, carried across create's handoff, the create's request ID
  and whether every copy of it carried a mark; and, on a held read's
  `404` whose base is revision 1 of that create, the create's own lookup
  (rule 5): `unknown_request` there means the node never existed in the
  database now serving, which ends in a review (or the create made
  again), not `dead`. A model of the handoff across a restore, create
  then upload, would explore it; the regenerated upload table would then
  have the row.
- **A write from a base read before the last sync, after a keys
  rollback.** Its `401` and a resume's `dispatch` in `waiting` with
  `base-mark-stale` have no upload row: no model met them, so the Note
  stops where it should stall to log in again. The upload model would
  need a restore run that rolls the key back while a base is stale (a
  `401` to its write, then a resume). Since M2a2 the shell cannot
  send that write (a Note at rest sends nothing until its read
  settles it), so the round trip no longer meets it. It does not come of M1r4's hold: the hold sends no write,
  and a base is stale only when a restore met the Note at rest.
- **A merge after a restore** (a node not as it was): never made.
  The Note goes to review `restored` (M2b5), nothing sent.
- **The incoming core's start again**: done in M2a2
  ([one-note.md](one-note.md#the-stops)). A Note at rest when a
  restore is learnt is read again before it sends anything. The upload
  model's traces `test_upload_reorder_*_after_a_restore_learnt` hold
  rows the shell no longer reaches.
- **The queue's rows** (`took-landing`, `sent-mark-stale`, its holds and
  the mark on links, unlinks and tag commands): M3a.
- **A hold met by anything but its own answers** (the M1r3 review's F1):
  **done in M1r4** for create and upload (rule 5 above). The models
  explore a timeout, every fault, a save, a crash and a second restore
  during a hold, and the tables take each: the Note stays held and reads
  its node again, or stalls on its budget for the person to resume; a
  held upload's resume reads its node again. The create and upload
  tables grew from 793 and 1,384 rows to 839 and 1,488. Not in it: the queue (its
  model keeps its hold as before; the shell runs no queue until M3a);
  `restore-learned` in the states that have no row for it
  ([machines.md](machines.md#what-is-outside-the-tables)), still a
  visible stop; and a change the feed shows for a held Note, which no
  Note's table takes in this slice.
- **Durability** of the sync record and the holds: the store is memory
  until M1a. M1a must write the sync's decision and every Note's
  `restore-learned` step in one transaction: today
  `techo-sync--sync-answered` keeps the new mark (`techo-sync--sync-take`)
  before `techo-sync--restore-learned` steps each Note, so a crash between
  them, once the store is durable, would keep the new mark with no Note
  held (the M1r3 review's F6).

### Where the shell differs from the tables

- **The set-aside comes before the table.** An answer showing a sync
  due, a mark left behind or another mark is set aside as the models'
  `judge_mark` does first, without asking the Note's table. Belt and
  braces since M1r3's fix round: closed over each event's facts, the
  tables have no row for such an answer where no model met it (before,
  a late `200` showing a mark left behind was applied;
  [machines.md](machines.md#what-is-outside-the-tables)).
- **A fact its event's rows never name** stops the step
  (`techo-sync--event-facts`), saying that no model has met the event
  with it yet. Kept: the shell, as the export, computes `held` for
  every event. Since M1r4 a timeout, a `5xx`, a `401`, a save and a
  second restore have rows with `held`; an event no hold run met with it
  still stops the Note there.
- **No dispatch while a sync is due or stalled.** The rows would send
  nothing; where a combination has no row, the Note would stop.
- **A held head is for a person** (M2b5). Where the models would
  merge on a head in a hold (a node not as it was), the shell puts
  the Note in review `restored`; a save in that review is kept
  outside the table, which has no row for it.
- **The shell's own stops** (`techo-sync--shell-stops`):
  `create-merge`, a create's head once its write is known landed,
  and `head-not-past`, a head not past a given-up request's
  revision. Nothing reaches either.
- **A restore learnt in `looking` outside a hold** is taken as in
  `checking` (`techo-sync--table-state`): the table has no row.
- **Backoffs.** The sync's read goes again after the create's backoff,
  never while one is out; a request whose answer showed a mark left
  behind goes again after it too (the models resend at once).
- **A stall's stage** is the request the models' `issue` would have
  sent (`techo-sync--stage`), not the state before.
- **An upload read with nothing out** (after a resume, or an answer set
  aside for its mark) goes again as the models' `recover`; for a held
  request that is the node read again (M1r4), whichever of the hold's
  reads was out.
- **A resume** of a Note stopped where this slice sends nothing (a
  merge's `checking`, `fetching`, `dead`) says why again and leaves it
  stopped. While the sync is stalled, a resume resumes the sync, and a
  Note stopped while holding a request keeps its own stop and reason
  until the next resume.
- **The feed's answers** go through the sync; one while a sync is due,
  or that brings one, is set aside and asked again after it; one showing
  a mark left behind stops the feed.
