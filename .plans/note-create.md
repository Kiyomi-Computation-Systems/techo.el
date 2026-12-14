# Offline Note creation

Status: **proposed**. Slice 0c of [M0](m0.md), revised after six reviews,
rebuilt in round 5 around the server's request ID, in round 8 for a server
upgraded between copies, in round 9 for given-up IDs, and in round 10 for
answers that arrive late: closes the
[review's](reviews/2026-11-29/README.md) B3, O2 and O4 for creation, and the
model half of O3.

One locally authored Note, from its first Org save to its first agreed
server revision. On capture, generate a UUIDv7 once and save it in the Org
file. Index the Note at once for offline lookup, completion and membership.
Queue the create under that ID for the configured server and account. A
rescan after a crash between the file save and the SQLite transaction must
recover the saved ID.

**Since the pin `fc17c17` (2026-12-14) the guide has no rule 7** of request
IDs: no saved flag, no probe before the first write, no "uncovered"
request. It describes no Techo older than its first release. What this
record says of the flag, the probe and `covered` is what this client
builds, more careful than the guide asks, and no longer contract; taking
it out is planned ([progress.md](progress.md)).

Server facts are cited as in [the upload](note-upload.md): by file and line
at the pin, Techo `main` `fc17c17` (first read at `eec26de`; slices 0g
and M1r1, and the move of 2026-12-06, moved the pin and re-checked each
line), and, for the request ID,
the server's **slice 10**, which is at the pin, from its plan
(`techo/.plans/2026-11-30-slice-10-request-id.md`, 2026-11-30), by
section. Its contract is the guide, `docs/api.md`, "Request IDs"; what the
plan says beyond the guide is what this build does.

## The request ID, as a create uses it

**The one rule for applied answers (E1, E4).** A 201 or a replay for any ID
the client still records, its frozen create's, a given-up one, or the maker
a review learnt, is taken at
once, whatever copy or token carried it, in every phase but a handoff. For
the frozen create it is simply its answer; a refusal or 412 of another copy
after it changes nothing. Once one of our IDs is known to have made the node,
no create for it is sent again: a successor is retired into the node. A
replay whose node is `null` means the node is purged: a dead ID, whatever ID
of ours it names (E3).

As for the upload: one ID per frozen create, written with it before the
first send; a new freeze takes a new ID; the server replays the same create
before it reads the node, so before the 412; every answer of the route
echoes the ID (K7). For a create, "the same request" is the same node and
the `create` operation, whose change is revision 1. A replay answers
`revision` 1 and the node as it is now, without its body, or `null` once
purged.

What is the create's own, and the rulings of 2026-11-30 that shape it:

- **A refusal is not final.** A create refused `invalid_parent` can land
  later from a copy still in flight, once the folder is made (the plan's
  review, F1), and after an upgrade any refused copy might. The ID of such a
  create is **given up**, whatever its answer carried: it is never sent
  again, because a resend could apply it.
- **The lookup.** `GET /v1/requests/{id}` answers the change that ID made,
  or a 404 with a code of its own, `unknown_request`, "not so far" (the
  plan, J7 and K3). It writes nothing, so it is the safe question about a
  given-up ID. It takes no header and has no echo: its own code is its
  proof. A plain 404 comes from an older server.
- **Rule 9** is the server model's reference client's rule, adopted by this
  client. Before any merge or identity decision on a node, settle every ID
  given up on that node. One exception: the fallback's adopt, which takes
  only revision 1 equal to the frozen create. That node is ours whichever of
  our IDs made it, and the occupied ID means no given-up create can make it
  later, so the adopt drops them. For a create, the successor's echoed 412 is already
  the evidence (the ID is occupied or purged for ever), so the client asks
  the lookup about each given-up ID at once, with no head read first, and
  reads the head once, after, when it needs it. Found: it landed, and its
  revision 1 is the base. `unknown_request` asked after that evidence is
  final ("never") for a covered create; for an uncovered one it proves
  nothing, and its outcome stays unknown.
- **N1: the evidence first.** An `unknown_request` is final only if the
  evidence was known before the lookup was asked. One answered before proves
  nothing; it is never combined with later evidence. In this machine no
  lookup is asked before the echoed 412: a create is given up only after a
  refusal, and its lookups wait for the successor's 412. The models hold it
  as an invariant.
- **The covered rule, the flag and the probe** are the upload's
  ([there](note-upload.md#the-flag-the-probe-and-the-covered-rule)): a
  create is covered only if the flag was set before its first send and
  stayed set; an uncovered create's 412 and `unknown_request` are never
  final. On a fresh flag the client probes before its first create. The
  route's own 413 carries the echo, which sets the flag; an unechoed 413
  never clears it, since a request past the server's size limit is refused
  before any route, with none (the draft guide, "The echo").
- **L2 and N5:** an answer that applied, or a replay, is true on any server
  (E1). A 412 is final only with the echo and for a covered create. A
  refusal is never final: its ID is given up (D1). A 404 to a plain read of a
  node we held makes a read tombstone; the feed's purge row then makes it a
  dead ID ([incoming.md](incoming.md#purges-and-a-reads-404)). Neither says whether our request landed.

## State diagram

The primary path, on a server that echoes the ID:

```mermaid
stateDiagram-v2
    direction TB
    state "Asking about a fresh ID" as Probing
    state "Reading revision 1" as Fetching
    state "Reading the head" as Checking
    state "Asking about a given-up ID" as Looking
    state Decide <<choice>>
    [*] --> Queued: First local save
    Queued --> Queued: Edit offline or wait for parent
    Queued --> Creating: Online and parent ready; freeze with a new ID
    Queued --> Probing: The same, on a fresh flag no probe has set
    Probing --> Probing: 503, 500, 504, timeout or restart, ask again within the budget
    Probing --> Creating: unknown_request or a plain 404; or one request left
    Creating --> Creating: 503, 500, 504, timeout or restart, the same create again
    Creating --> Established: 201, or a replay at revision 1
    Creating --> Fetching: Replay, the head moved on
    Creating --> Handoff: Replay of a purged node, the ID is dead
    Creating --> Looking: Final 412, given-up IDs to settle
    Creating --> Review: Final 412, no given-up ID, so not ours
    Creating --> Established: A 201 of an older copy, or a late 201 for a given-up ID
    Creating --> Handoff: A late 201 for a given-up ID: a parent the create does not intend (G3)
    Creating --> Fetching: A late replay for a given-up ID: the successor is retired
    Creating --> Checking: 412 not final, the fallback
    Creating --> Refused: 400, 409, 413, latest save is the create
    Creating --> Queued: 400, 409, 413, latest save differs
    Refused --> Queued: Save that differs, or retry, with a new ID
    Refused --> Established: A late 201 for a given-up ID (Handoff for a parent the file does not intend)
    Refused --> Fetching: A late replay for a given-up ID: read revision 1, judged against the latest save
    Queued --> Established: A late 201 for a given-up ID (Handoff for a parent the file does not intend)
    Queued --> Fetching: A late replay for a given-up ID
    Looking --> Looking: Not so far, ask about the next; a fault, ask again
    Looking --> Fetching: Found, or a late replay for the ID asked: the node is ours
    Looking --> Established: A late 201 for a given-up ID (Handoff for a parent the create does not intend)
    Review --> Review: A late 201 or replay for one of our IDs: identity or unresolved becomes settled (H1)
    Review --> Fetching: Re-check from settled, revision 1 not yet shown: read it, then the head
    Review --> Checking: Re-check from settled, revision 1 known: read the head
    Looking --> Handoff: Found, purged since
    Looking --> Review: None of them, so not ours
    Looking --> Review: An outcome still unknown, or a plain 404
    Fetching --> Checking: Revision 1 as stored is the base
    Fetching --> Established: A 201 of an older copy of the frozen create: revision 1 as made
    Checking --> Established: In the fallback, a 201 of an older copy of the frozen create
    Fetching --> Handoff: a read's 404: a tombstone, then the feed's purge row
    Checking --> Decide: The head
    Checking --> Handoff: a read's 404: a tombstone, then the feed's purge row
    Decide --> Handoff: State or parent changed
    Decide --> Review: A field no merge covers changed
    Decide --> Established: Merge equals latest save, rebase on the head
    Decide --> Merging: Merge changes the file
    Decide --> Review: A merge conflict
    Merging --> Established: Apply, base is the head
    Merging --> Review: Apply meets a conflict
    Creating --> Stalled: Budget spent, or 401
    Probing --> Stalled: Budget spent by lost probes, or 401
    Fetching --> Stalled: Budget spent, or 401
    Checking --> Stalled: Budget spent, or 401
    Looking --> Stalled: Budget spent, or 401
    Stalled --> Creating: Resume, the same create
    Stalled --> Probing: Resume, the same question
    Stalled --> Fetching: Resume, the same read
    Stalled --> Checking: Resume, the same read
    Stalled --> Looking: Resume, the same question
```

A final 412 is echoed, to a covered create. Faulted reads and lookups (503,
500, 504, a timeout) are asked again.
**Established** hands the base (state and parent included), the latest save
and the tag correspondence to the [upload machine](note-upload.md).
**Review** keeps the local Note, the frozen create, and, once known, the
head and the true base. A review `settled` decides nothing: the question
that opened it (is the node ours?) is answered, and its **re-check** takes
the ordinary reads and the one Decide. It is never safe to resolve without
one. **Handoff** goes to the operation queue's
[rebase](operations.md#the-rebase-d) (state, move) with the true base, or for
a dead ID to slice 0h (re-keying, [incoming.md](incoming.md#purged-with-unsent-edits-re-key-or-keep-local)); a dead ID gets no further request.
**Merging** keeps the frozen create, the head and the true base until apply.
A 412 that is not final reads the head instead: see
[An uncovered create](#an-uncovered-create).

## Durable state

Per server: **the flag**, set, clear or fresh. Every Note shares it. It
stays fresh until a create is sent, so a probe's answer sets it while it is
still fresh: a Note that freezes then sends its create covered, with no
probe of its own (M1a3); nor does a Note still probing, its probe not
settled and nothing in doubt, send a second one once the flag is set
and no longer fresh (M1a5). Per Note: the latest save; at
most one frozen create **with its request ID and its covered mark**, written
before the first send, and its request count; whether a send of it **may
have landed** (no answer, a 500, a 504, or any restart); the refused create
and the last refusal; the base, head and merge of a recovery, and its
outcome (made by which of our IDs, or never); and, per node ID, the
**given-up IDs**, each with the parent its create sent, its covered mark and
what is known of it (nothing yet, landed, or unknown).

### Given-up IDs

- **Given up:** after a refusal (400, 409, 413), always, echoed or not,
  every send answered or not (D1): a proxy or a transport retry can send one
  PUT twice, and `invalid_parent` can pass later. Never for want of an
  answer: a request that gets none stalls and resumes with the same ID.
  Nothing is sent until a differing save or a retry freezes its successor,
  whose 201 drops it at no cost. A user's cancel would give a request up
  too; the models do not explore it ([Open](#open)). A crash that loses the
  refusal's record loses the give-up with it: the same create is sent again,
  which is safe.
- **Never sent again;** settled by rule 9 with the lookup, or at once by a
  late 201 or replay.
- **Dropped,** all of them, once the node exists and its maker is known: a
  201 or a replay for the current ID (the maker is that ID, and an occupied
  ID refuses every other create for ever, rule 4); a lookup that finds one;
  or, after a final 412, lookups that find none; or the fallback's adopt (the
  node exists: none can make it now). A covered ID not found is dropped as
  "never"; an uncovered one is kept as unknown, and the decision waits in
  **Review**, reason `unresolved`.
- **The parent is kept** with each, because a copy of revision 1 has no
  parent, and the base must carry the one that create sent.

The upload gives IDs up the same way
([why](note-upload.md#given-up-ids)).

## Transitions

| Event | Durable effect and next action |
|---|---|
| Save while queued, creating, reading, asking, stalled, refused, merging or review | Keep the latest save under the same ID. A save that differs from a refused create in any sent field (body, title, parent, tags as a set) queues a new one. |
| Dispatch | Freeze the create with a new ID, covered while the flag is set; clear the last refusal. On a fresh flag, probe first, unless another Note's probe has set it since: it is learnt, though nothing is sent yet (M1a3). Send `PUT /v1/nodes/{id}` with `If-None-Match: *`, the ID, and the parent when assigned. A child of a local Project or Journal waits for its parent. |
| Probe answered | `unknown_request` sets the flag, a plain 404 clears it; send the create. A fault asks again while more than one request is left; else the create goes, uncovered. |
| Probe lost (timeout, restart) | Ask again, the same question, within the budget. Spent, which only lost probes reach (a fault with one request left sends the create), the next dispatch stalls in the probe; a resume asks again from a new count, so no create goes uncovered for want of an answer (M1a2). |
| Retry, while refused | A user command: queue a new create, with a new ID, from the latest save. |
| 201 | Trust it without comparing: the base is the answer, with the server's tags and props. Drop the given-up IDs. |
| Replay, node at revision 1 | The node is ours and unchanged: adopt the node shown, with the body we sent. Drop the given-up IDs. |
| Replay, node past revision 1 | Ours, written since. Read `/v1/nodes/{id}/revisions/1`, then the head. Drop the given-up IDs. |
| Replay, node `null` | Ours, purged since: the ID is dead. Hand off for re-keying (O3). |
| Final 412 | Echoed, to a covered create: this create did not land and never will, and the node exists. Ask the lookup about each given-up ID (rule 9); none is ever marked landed, since a late answer is taken at once (E4). With none, the node is not ours: an identity review. We never merge into a node we have not established as ours. |
| 412 not final | Uncovered, or without the echo: the fallback reads the head. |
| 400, 409, 413 | This send was not applied. Record the refusal and retire the frozen create. Give its ID up, always (D1). |
| 503, 500, 504, timeout, restart | Send the same create again, with the same ID. A 500, a 504 or a restart may have landed it: the resend is replayed if so. |
| 401 to any request | Not applied. Keep the create frozen; stall. A resume sends again what was out. |
| Lookup found, node shown | That ID made the node: it is ours. Read revision 1, then the head. |
| Lookup found, node `null` | Ours, purged since: hand off for re-keying. |
| Lookup not so far | For a covered ID, final after the echoed 412: drop it. For an uncovered ID, unknown: keep it. Ask about the next. After the last, the node is not ours: an identity review; or, with an outcome unknown, a review `unresolved`. |
| Lookup, a plain 404 | An older server: clear the flag; nothing is final. An identity review. |
| Revision 1 | The true base: revision 1 as stored, active, under the parent that create sent. |
| The head | State and parent first: a head in another state or under another parent than intended hands off with the true base. Then a changed field no merge covers (kind, content type, props) reviews. Then the merge: equal to the latest save rebases on the head, a conflict reviews, any other merge goes to Merging. |
| 404 to a read | A read tombstone ([incoming.md](incoming.md#purges-and-a-reads-404)): the read waits; the feed's purge row then makes the ID dead, handed off for re-keying, and a caught-up page with no such row makes the read again. The model hands off at the 404, standing for both. |
| Merging, apply | Merge again the true base, the latest save and the head; write it into the file, keeping an omitted tags property omitted; the head becomes the base. |
| A 201 or replay of the frozen create by an older copy | Its answer, as if live (E1). A refusal or 412 of another copy after it changes nothing. |
| Late 201 for a given-up ID | True whenever it arrives, in every phase but review and handoff: the node is ours, as that create made it, judged as a live answer would be (G3). Revision 1's parent against the create frozen, or at rest the file: a difference hands off (O1); else establish from the node the 201 shows, the latest save going to the upload machine. Any create in flight is retired, its answers ignored. A late replay judges the head instead (below): the two differ only when a peer moved the node since, and both end safely, in a hand-off, or established at revision 1 with the upload's first write answered 412, whose recovery hands the move off (H4). |
| Late replay for a given-up ID | The node is ours; no create for it is sent again. In Looking it is the lookup's found. With a create frozen, that create is retired into the node: read revision 1, then the head, then decide against it. At rest (queued, refused), the latest save is the record the head is judged against: read revision 1, then the head (E4). |
| Review, a late 201 or replay for a recorded ID | The review learns that the node is ours: from a 201, revision 1 as made, its true base; from a replay, only the maker, which stays recorded, so a 201 after it still teaches revision 1 (G4). An `identity` or `unresolved` review becomes `settled`, deciding nothing (H1). It stays (E5). Merging, and any review reached by a decision, already holds revision 1: a late answer is no news (G4). |
| Review `settled`, re-check | A command: the [queue's](operations.md#the-re-check-i-and-a-child-waiting-on-a-review-j), as the node's next dispatch, or the user's: read revision 1 if no 201 showed it, then the head; then Decide against the latest save, as every other path does: established, merging, a review with its real reason, or a hand-off (H1). |
| A replay whose node is `null`, for any ID of ours | Purged: hand off a dead ID for re-keying, in every phase but a handoff (E3). |
| Handoff, any late answer | Nothing (E5): re-keying (0h, [incoming.md](incoming.md#purged-with-unsent-edits-re-key-or-keep-local)) starts from the file. |
| Other late callbacks | Ignore a retired token; a landing already known is no news. Other nodes keep syncing. |

At most **4 requests** for one frozen create between resumes: probes,
creates, reads and lookups alike, counted by the model on the wire.

## Answers to a create

The key comes first; the body is judged before the job; in the job, a used ID
is a 412 before the parent is judged (`node-routes.sls:85-131`,
`nodes.sls:847-852`). A refusal in the job rolls it back
(`node-routes.sls:142-145`). Slice 10's lookup comes before the 412 (the
plan, "What the server does with it"). Slice 11's restore mark, at the pin,
is judged after the lookup and before the node (`node-routes.sls:121-125`;
the guide, "The restore mark", "The order"). Since M1r2 a create carries the
mark of the last sync, none before a first mark is held (noted, `bare`:
after a sync its `unknown_request` is not final). No mark is taken from an
answer: one showing another mark, or the first, settles nothing and a sync
falls due, whose own read, sent after it, decides: the mark synced to (the
answer was late), the first, or a restore. A create held back after a
restore is read again, looked up, and sent again on no node, else reviewed
as after an echoed 412; a `412` `restored` showing no mark holds it all the
same, the mark synced to kept ([restore-mark.md](restore-mark.md)).
Whatever meets the hold but its own answers (a timeout, a fault, a `401`, a
save, a late answer, a second restore) leaves it held, and the hold starts
again from the node's read (M1r4). The
shell sends none until M1r3. The 401, 503, 500 and 504 rows of [the upload's table](note-upload.md#answers) hold for a create too.

| Answer | Codes | What it proves | Client | Server |
|---|---|---|---|---|
| 201 | | Applied at revision 1 | Trust | `node-routes.sls:784-786`, `node-store.sls:1198-1206` |
| 200, replayed | | Our create made the node (slice 10) | Adopt, or read revision 1 and the head | the plan, "A replay's answer" |
| 400 | `invalid_request` | Not applied: before the job, or in it for props | Refused | `node-routes.sls:106-128`, `api.md:1471-1487` |
| 413 | `payload_too_large`, `props_too_large` | Not applied | Refused | `node-routes.sls:106-128`, `api.md:1466-1467` |
| 409 | `invalid_parent` | Not applied: this send, at that moment | Refused; given up, always (D1) | `nodes.sls:807-814`, `api.md:387-391`; the plan, rule 2 |
| 412 | `precondition_failed` | The ID is in use. With the echo: not by this create, ever | Ask about given-up IDs, or review | `node-store.sls:763-768`, `api.md:222-225`, `api.md:1502-1503`; the plan, rule 4 |
| 412 | `restored` | The mark sent is not the database's: nothing written, no ID kept; not final (slice 11) | Hold the create: read the node, then the lookup ([restore-mark.md](restore-mark.md)) | the guide, "The restore mark" |

A create has no 404: a free ID is created or its parent is judged. A parent
refused with 409 can become valid with no local change, when the folder is
made or untrashed, or the user changes the Note's intended parent locally
(a sent field). Either way the create waits in Refused for a retry or a save:
no node exists yet to move.

## An uncovered create

An answer without the echo comes from a server that ignored the header, and
an uncovered create's echoed 412 promises nothing either: a copy may have
made the node on the old build, unstamped. The client keeps only "may have
landed", as the upload does. A refusal gives its ID up, always. A 201 or a
replay is trusted. A 412 reads the head: it is adopted
only when a send may have landed, the latest save is still the frozen
create, and the head is revision 1, active, under the intended parent, and
equal to the create on every sent field, provably; the adopt drops the
given-up IDs. Anything else is an **identity review**. A 404 to that read is a read tombstone; once the feed's purge
row confirms it the ID is in use and gone: hand off for re-keying ([incoming.md](incoming.md#purges-and-a-reads-404)). No merge: a create's node that is ours but was edited
since, and a refused child that landed later from a copy in flight, both
review. Never a wrong merge; needless reviews are accepted here, and the
model counts them, with the adopts of a node another device made with
exactly our content.

## Agreement

- **A 201 and a replay are trusted.** The server fills defaults and rewrites
  props (`node-routes.sls:71-72`, `props.sls:14`, `api.md:573-575`);
  comparing the answer would review a Task created as `TODO` (O4).
- **Without the echo, a head is compared on the fields sent:** kind, title,
  body, content type, props with the defaults the client knows filled in,
  tags as sets, and the parent. Tags the client cannot fold never agree.
- **Revision 1 always has a copy** (`node-store.sls:1202`). A copy has no
  state or parent (`node-routes.sls:67-68`): ours was active, under the
  parent its create sent.
- **The title merges as one value:** changed on one side wins, changed
  differently on both reviews.

## Lifecycle and parent (O1)

Adopt or merge only an active node under the intended parent. Otherwise
learn the true base first (revision 1), so the handoff carries it. A node a
given-up create made under an earlier intended parent hands off as a move,
whichever answer tells of it: a late 201 judges revision 1 at once against
the intended parent, a late replay the head, read after revision 1 (G3). A
peer's move in between can make them differ; both end safely (H4).
The model changes the intended parent locally while a copy is out.

## Local pre-checks

The same list as [the upload's](note-upload.md#local-pre-checks): v7 ID and
variant, the request ID, title, body, request, U+0000, content type, props,
tag count and length.

## Executable verification

Run `python3 -B .plans/check-note-create.py`. The [model](check-note-create.py)
has an independent server with an atomic create-if-absent rule and the pin's
order of checks, with slice 10's request ID and lookup when the seed says
so; a server without them may be upgraded once, on the same data, and
another Note's write answered with the echo may set the flag after that.
Requests, replies, disconnection, saves and changes of the intended parent
are separate events; a crash returns the client to its state before its last
request went out. It prints:

| Run | Depth | Explored |
|---|---|---|
| With the ID, every peer action, refusal and fault | 7 | 156,616 states, 542,470 transitions |
| Without the ID, every peer action, refusal and fault | 6 | 46,687 states, 181,736 transitions |
| Mid-flight, a refused child saved again, two peer actions and every fault | 5 | 337,326 states, 1,268,416 transitions |
| Answers late, two peer actions and every fault | 4 | 145,813 states, 563,898 transitions |
| A backup and a restore, one peer action and every fault | 5 | 98,744 states, 381,792 transitions |
| A proxy that strips the mark from the sync's read, or from every answer, across a restore, every fault | 7 | 106,140 states, 558,048 transitions |
| A hold met by a timeout, every fault, a save, a crash or a second restore | 6 | 65,640 states, 299,180 transitions |

The first run's fresh client holds no mark until a sync's own read shows
one (M1r2): the first answer that shows a mark is set aside and the read
sent. Its states grew by those a client still without the mark reaches;
its decisions are the same kinds. The restore run
(M1r2, [restore-mark.md](restore-mark.md)) starts from six seeds before a
`techo restore`: the backup at the start; the server review's case, a
backup holding our create whose answer was lost; a refused child with a
copy out; a 412 to a node none of ours made; and both sides of the
restore, a copy answered before it and one served after, in either order,
for a client holding the mark and one holding none; and (the M1r2 review,
round 3) our create made after the backup, its 201 delayed and a copy out,
so a late 201 of the replaced database meets a sync due: set aside, as
every answer is while a sync is due. After the restore each transition is
held to the mark's checks, not the one lineage's oracle. The hold run
(M1r4) starts from a create held after a restore, its node's read out
or its lookup, and meets it with every fault, a timeout, a save, a crash
and a second `techo restore` from the same backup: the create stays held
and reads its node again, and each ends made once, with the mark synced
to. FIFO recovery passed from every state; it settles in fewer than 32 steps,
and re-checks each review `settled` it reaches, so the re-check's decision
is held to the oracle like any other (H1).
Attempt budget 4 requests between resumes; a request is sent only while
fewer than 2 messages, requests and answers together, are on the wire. The
run takes about four minutes in the container. **Decisions and
reviews, as printed** ("with the ID" counts a server that keeps the
contract, upgraded included):

| Run | With the ID | Without it |
|---|---|---|
| Every peer action, refusal and fault | 17,178 created, 1,584 replayed, 632 rebase, 1,239 merging, 702 handoff, 351 dead; reviews: 40,309 identity, 351 fields, 98 prose, 53 title, 6 normalization | after the upgrade: 1,363 created, 67 replayed, 23 adopted, 4 adopted though not ours, 8 rebase, 16 merging, 8 handoff, 479 dead; reviews: 2,870 identity, 72 identity and needless, 24 an earlier create unknown, 4 fields. Before it: 4,464 created, 68 adopted, 16 adopted though not ours, 1,959 dead; reviews: 8,044 identity, 823 identity and needless |
| Mid-flight | 2,294 created, 249 replayed, 21 adopted, 1,513 rebase, 977 merging, 1,037 handoff, 912 dead; reviews: 32,651 identity, 4,569 identity and needless, 1,960 an earlier create unknown, 289 learnt and settled, 298 fields, 200 prose, 64 title | 34 adopted, 1,395 dead; reviews: 12,160 identity and needless |
| Answers late | 56 adopted, 105 replayed, 5,119 rebase, 3,797 merging, 4,095 handoff, 1,248 dead; reviews: 4,670 identity and needless, 1,176 fields, 1,007 prose, 316 title, 957 learnt and settled, 134 an earlier create unknown | 68 adopted, 380 dead; reviews: 4,315 identity and needless, 39 learnt and settled; then, re-checked: 2 rebase, 18 merging, 4 handoff; reviews 2 fields, 2 prose |

For a covered create every identity review is of a node none of our IDs
made (S4). Adopts and needless reviews with the ID are of uncovered creates,
sent before the upgrade. Otherwise "needless" means the node was ours;
"adopted though not ours" is a node another device made under our ID with
exactly our content, which the fallback cannot tell from its own and which
loses nothing. "An earlier create unknown" is addendum C's case: a given-up
create the old build made unstamped; its successor's merge waits in Review.

**Bounds.** One Note ID; saves in every open state, Review included; bodies
`A`, `B` and an oversized stand-in (413, the route's own, echoed);
title `Mine` and back; tags `Work Space`, `office`, a name the client cannot
fold (`Server Future`), an emoji (400) and the property dropped; capture at
the top level, under a Project, or with no tags property; the intended
parent changed to none or to the Project. Server seeds, each with the ID
(the flag set) and without (the flag clear; one upgrade at most, no
downgrade): empty, another account's ID, our content at revision 1, another
title at revision 1, a parent that is refused; and a fresh client on an
empty server of each kind, which probes. One peer action of: an edit, tag
writes (`office`, and the client's own `work-space`), title writes
(`Theirs`, and the client's own `Mine`), a props edit, a restore of revision
1, trash, move, purge, a bulk tag rename, and making the refused folder. A
peer purges only a trashed node, at its revision plus one
(`docs/api.md:308`; every change of state takes a revision, `docs/api.md:173`): a
purge of an active node is a trash then a purge, two
revisions. Answers 401, 503, a 500 not applied and a 504 to any request (the
504 applied for a create); to a create also 201, a replay, 412, 400, 409,
413; to a lookup, found, not so far, or a plain 404. The content type is
sent and constant. The mid-flight run starts from six traces: three of a
child whose create was refused for its parent while a copy may land, then
saved again (before the folder is made, after the copy made the node, and
once the new create's 412 is answered); the first of those with a node
another device made under our ID; without the ID, a lost 201; and without
it, a refused child whose copy the old build made unstamped, then the
upgrade, the flag set elsewhere, and its successor's echoed 412. The
late-answer run starts from twelve: a proxy's duplicate of the given-up c1,
replayed at rest, in Looking, with a successor out, and after an upgrade
with an uncovered successor out; the review's f2 trace (copy 1's 201 before
copy 2's 409); the fallback's adopt with given-up IDs held (c1 made the
node, c2 did, and after the upgrade); an identity review whose own create's
201 is still on its way; c1's 201 on its way after the file moved the Note
to the top level; reading revision 1 after a replay while the first copy's
201 is on its way; and a review `unresolved` whose given-up c1 landed
unstamped, its 201 on its way while c2 carries tags the client cannot fold
(no acknowledgment from them). Depths are cut to keep the run near four
minutes; seeds and actions are not.

**Ground truth, and where the checks read the client.** The oracle reads
the model's own record of the wire and the world: which of our IDs made the
node, the creates sent under each ID, the IDs whose refusals the client took
(given up, rolled back with a crash that loses them), the IDs an answer
delivered to the client showed made the node (a 201, a replay, a found), the
covered IDs whose lookup, asked after the evidence, said not so far, the IDs
it has concluded will never land, the requests counted since a freeze,
resume or a record begun at rest, the creates no "not applied" answer
settled while deliverable, whether a restart followed a create, whether the
ID was shown in use (by a live 412, replay or found, or a late 201 or replay
the client takes), whether the node was shown gone (by an answer the client
took, or any replay of a purged node), whether the server has shown it keeps
the contract, and which creates were sent before it had. The true base and
the tag acknowledgment are computed from these, and so is rule 9's check:
before a decision the maker was shown, or each given-up ID shown never, or
the decision is the fallback's, or a review of an uncovered ID. The create
the head is judged against is the create as sent, by its ID, or, for a
record a late answer began at rest, the save the user had then, kept as a
ghost, never the client's own record. A crash rolls back `shown` and the
never-settled IDs with the rest. And from the ghosts: no `identity` or
`unresolved` review while the client was shown that one of our IDs made the
node (H1); a review learns from a late answer and stays, saying `settled` if
it was uncertain, else keeping its reason, and from a late 201 its base is
revision 1 (E5, H1); a `settled` review records the maker, the parent it
sent and, once shown, revision 1 as made (H1); a late 201 hands off only a
parent the create, or the file, does not intend (G3). Where a check reads a
client field, it is a check of that field: the path the client chose (its
outcome), held to the ghosts; its given-up IDs, held to D1; its
acknowledgment, held to the server's own folding; its covered mark, held to
the creates sent on a clear flag.

**Slice 10's properties**, named as in the server's plan, on every
transition: S1, an ID is kept on the one change it made; S2, a final belief
is true, and an ID believed never to land never does; **S4, mine is mine:
after a final answer, the client takes the node as its own exactly when one
of its IDs made it**, for every decision whose own create, and the IDs it
gave up and could not settle, went out on a set flag; S5, a 412 or a
given-up ID dropped as never is final only with the echo (a refusal never
is, D1), a lookup's answer by its own code, while an applied answer or a
replay is true on any server (N5); a final belief is held only for a covered
create; rule 2, a refusal stores nothing; rule 9, every given-up ID is
settled before a decision but the fallback's adopt, and dropped as "never"
only once the node was shown to exist, and only if covered; N1, a lookup is
asked only after an echoed 412, and its answer is used only if it was asked
then.
S3 holds trivially: a create names no base. **No write before Established:**
this machine sends only creates, reads and lookups (`REQUESTS`), and hands
the upload machine a base a server answer gave, so no write goes to the node
with a guessed `If-Match`. And ours: an ID is never sent with two different
creates; a given-up ID is never sent again, and only a given-up ID is asked
about; a refused create is given up; a probe only on a fresh flag; a late
201 is our node as it was made; for a covered create, a review is only a
merge conflict, a changed field no merge covers, or a node that is not ours;
otherwise, an adopt only of a node provably the frozen create while a send
may have made it.

| Variant | Watched failing |
|---|---|
| V1, the lookup after the precondition | S2 |
| V2, a 412 trusted without the echo | S5 |
| V3, the echo only where an ID was kept | S4 |
| V4, a refusal remembered | Rule 2 |
| V5, a given-up ID sent again | A given-up ID is never sent again |
| V6, the ID on no change | S2 |
| An uncovered create's echoed 412 taken as final | A final belief is held only for a covered create |
| A final 412 that skips the given-up IDs | Named specs (the model's check not watched) |
| A final 412 that merges without the lookups | Named specs (the model's check not watched) |
| An earlier `unknown_request` judged with a later 412 (N1): the given-up IDs dropped when the successor is frozen | S4 |

**Checks.** Identity is stable; the frozen create and its ID never change,
the create is sent only once its parent is known, and never again once the
ID was shown in use; reads only after that; no request goes to a dead ID; an
occupied slot never changes; a refusal is recorded only from a 400, 409 or
413, and retires the create, and Refused holds only while the latest save is
the refused create; between resumes at most 4 requests, counted on the wire,
and a resume resets the count; while reading, asking or stalled, the
client's "may have landed" equals the ghosts'; a faulted read is read again,
and a faulted probe asked again within the budget; a 401 stalls with the
create frozen; a recorded base is content the server held, and never moves
back; apply writes the oracle's merge and keeps an omitted tags property
omitted. Every recovery decision is held to an oracle of ground truth: the
model's server records which of our IDs made the node, and then revision 1,
with its state and parent, is the true base. For a covered create the client
must match it exactly. One trace hands its base to the upload model, which
delivers the newer save at revision 2; 14 more start the upload
model's tag-reorder runs from the hand-off (M1d6).

The server half is also held to the Techo server's own traces:
[check-request-traces.py](check-request-traces.py) replays them and compares
each answer (with `node_revision`), lookup, end node and the request ID on
each change.

The named cases are in [check-tag-nodes.py](check-tag-nodes.py). The
[mutation record](tag-model-mutations.md) covers this model.

## Open

- **The request ID is at our pin,** `fc17c17` (since slice 0g's `453cf48`;
  moved again in M1r1 and on 2026-12-06). Against an older server, one without it, the
  fallback is what runs, and a create edited by another device before its
  lost 201 is read reviews.
- **The restore mark is at our pin** (the server's slice 11); this model
  takes it since M1r2 ([restore-mark.md](restore-mark.md)): one backup and
  one `techo restore` a run; an install that keeps the flag and holds no
  mark is not a seed (asserted); the shell takes it in M1r3.
- **One upgrade, no downgrade.** The models upgrade once; a set flag never
  meets an older server.
- **A cancelled create** (a given-up ID with no successor) is never settled
  by rule 9: it stays open until a lookup or the feed's `request` closes it.
  This model does not explore cancel; the operation queue's
  [watch](operations.md#cancel-f) does.
- **The given-up IDs grow** by one for each refused create (D1), until the
  node exists. Nothing bounds the user's retries; the model reaches two.
- **An identity review carries no head** when rule 9 finds none of our IDs:
  the echoed 412 already shows the node exists, so the head is not read. A
  purged node under our ID then reviews rather than handing off as dead;
  both end in re-keying.
- **O3, re-keying:** the model stops at a dead ID. Re-keying is slice 0h's
  design ([incoming.md](incoming.md#purged-with-unsent-edits-re-key-or-keep-local)):
  a new v7 ID in `TECHO_ID`, the Org `ID` kept and no link text changed
  (decision H3, 2026-12-02). Its model and build are M3e's
  ([milestones.md](milestones.md)).
- **Props** are not modelled beyond Task defaults and one peer edit. A
  Contact's stored props cannot be previewed, so its recovery without the
  echo reviews; slice 0e defines the stored form.
- **Authentication** (what resumes after a 401) is slice 0f's.
- **The re-check.** A review `settled` decides nothing until it is
  re-checked; the [operation queue](operations.md#the-re-check-i-and-a-child-waiting-on-a-review-j)
  issues it, as the node's next dispatch. The models re-check every settled
  review recovery reaches.
- Parent rejection and identity review hand off; their UI is open.
