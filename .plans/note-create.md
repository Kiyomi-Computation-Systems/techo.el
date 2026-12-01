# Offline Note creation

Status: **proposed**. Slice 0c of [M0](m0.md), revised after four reviews
and rebuilt in round 5 around the server's request ID: closes the
[review's](reviews/2026-11-29/README.md) B3, O2 and O4 for creation, and the
model half of O3.

One locally authored Note, from its first Org save to its first agreed
server revision. On capture, generate a UUIDv7 once and save it in the Org
file. Index the Note at once for offline lookup, completion and membership.
Queue the create under that ID for the configured server and account. A
rescan after a crash between the file save and the SQLite transaction must
recover the saved ID.

Server facts are cited as in [the upload](note-upload.md): by file and line
at Techo `main` `eec26de`, and, for the request ID, from the server's
**planned slice 10** (`techo/.plans/2026-11-30-slice-10-request-id.md`,
2026-11-30), not built and not at `eec26de`, by section.

## The request ID, as a create uses it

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
  review, F1). The ID of such a create is **given up**: it is never sent
  again, because a resend could apply it.
- **The lookup.** `GET /v1/requests/{id}` answers the change that ID made,
  or a 404 with a code of its own, `unknown_request`, "not so far" (the
  plan, J7 and K3). It writes nothing, so it is the safe question about a
  given-up ID.
- **Rule 9** (decided 2026-11-30, from the server session's model of the
  contract). Before any merge or identity decision on a node, settle every
  ID given up on that node: read the head first, then ask the lookup for
  each. Found: it landed, and its revision is the base. `unknown_request` is
  final ("never") only when the request's precondition was already passed
  before the lookup was made: for a create, the head just read shows the
  node, or an echoed 412 to any create of that node was received, since the
  ID is then occupied or purged for ever. A lookup made before that evidence
  proves nothing: the copy can land between. Without it, `unknown_request`
  is only "not so far" and the ID stays open.
- **N1: the evidence first.** An `unknown_request` is final only if the
  evidence (the head read showing the node, or the echoed 412) was known
  before the lookup was asked. One answered before proves nothing; it is
  never combined with later evidence, and the lookup is asked again. In this
  machine no lookup is asked before the echoed 412: a create is given up only
  after a refusal, and its lookups wait for the successor's 412 and a head
  read. The models hold it as an invariant: a lookup is asked only after
  both, and its answer is used only if it was asked then.
- **L2 and N5: a refusal is final only with the echo,** a 404 included; an
  answer that applied, or a replay, is true on any server. A 404 to a plain
  read of a node we held means the node is gone, a dead ID, and says nothing
  of whether our request landed.

## State diagram

The primary path, on a server that echoes the ID:

```mermaid
stateDiagram-v2
    direction TB
    state "Reading revision 1" as Fetching
    state "Reading the head" as Checking
    state "Asking about a given-up ID" as Looking
    state "Reading the head first" as Settling
    state Decide <<choice>>
    [*] --> Queued: First local save
    Queued --> Queued: Edit offline or wait for parent
    Queued --> Creating: Online and parent ready; freeze with a new ID
    Creating --> Creating: 503, 500, 504, timeout or restart, the same create again
    Creating --> Established: 201, or a replay at revision 1
    Creating --> Fetching: Replay, the head moved on
    Creating --> Handoff: Replay of a purged node, the ID is dead
    Creating --> Settling: 412, given-up IDs to settle
    Creating --> Review: 412, no given-up ID, so not ours
    Settling --> Looking: The head, or its 404
    Creating --> Refused: 400, 409, 413, latest save is the create
    Creating --> Queued: 400, 409, 413, latest save differs
    Refused --> Queued: Save that differs, or retry, with a new ID
    Looking --> Looking: Not so far, ask about the next
    Looking --> Fetching: Found, the node is ours
    Looking --> Handoff: Found, purged since
    Looking --> Review: None of them, so not ours
    Looking --> Handoff: None of them, and the head was gone
    Fetching --> Checking: Revision 1 as stored is the base
    Fetching --> Handoff: 404, purged since
    Checking --> Decide: The head
    Checking --> Handoff: 404, purged since
    Decide --> Handoff: State or parent changed
    Decide --> Review: A field no merge covers changed
    Decide --> Established: Merge equals latest save, rebase on the head
    Decide --> Merging: Merge changes the file
    Decide --> Review: A merge conflict
    Merging --> Established: Apply, base is the head
    Merging --> Review: Apply meets a conflict
    Creating --> Stalled: Budget spent, or 401
    Fetching --> Stalled: Budget spent, or 401
    Checking --> Stalled: Budget spent, or 401
    Looking --> Stalled: Budget spent, or 401
    Settling --> Stalled: Budget spent, or 401
    Stalled --> Creating: Resume, the same create
    Stalled --> Fetching: Resume, the same read
    Stalled --> Checking: Resume, the same read
    Stalled --> Looking: Resume, the same question
```

Faulted reads and lookups (503, 500, 504, a timeout) are asked again. A
dead ID gets no further request to the node; rule 9's lookups, which ask
about request IDs, still settle its given-up IDs.
**Established** hands the base (state and parent included), the latest save
and the tag correspondence to the [upload machine](note-upload.md).
**Review** keeps the local Note, the frozen create, and, once known, the head
and the true base. **Handoff** goes to slice 0d (state, move) with the true
base, or for a dead ID to slice 0h (re-keying); a dead ID gets no further
request. **Merging** keeps the frozen create, the head and the true base
until apply. Without the echo, a 412 reads the head instead: see
[A server without the echo](#a-server-without-the-echo).

## Durable state

Per Note: the latest save; at most one frozen create **with its request
ID**, written before the first send, and its request count; whether a send
of it **may have landed** (no answer, a 500, a 504, or any restart); the
refused create and the last refusal; the base, head and merge of a recovery,
and its outcome (made by which of our IDs, or never); and, per node ID, the
**given-up IDs**, each with the parent its create sent.

### Given-up IDs

- **Given up:** only after a refusal (400, 409, 413, with the echo), never
  for want of an answer: a request that gets none stalls and resumes with
  the same ID. It is recorded at the refusal when a send of it may have
  landed, and nothing is sent until a differing save or a retry freezes its
  successor. If every send was answered, none landed: the ID is dropped at
  once. A user's cancel would give a request up too; the models do not
  explore it ([Open](#open)).
- **Never sent again;** settled by rule 9 with the lookup.
- **Dropped,** all of them, once the node exists and its maker is known: a
  201 or a replay for the current ID (the maker is that ID, and an occupied
  ID refuses every other create for ever, rule 4, so each lookup would answer
  a final `unknown_request`); a lookup that finds one; or, after the head
  read and an echoed 412, lookups that find none. This is the smallest sound
  rule: a given-up ID matters only until the node exists, and it is needed
  until then.
- **The parent is kept** with each, because a copy of revision 1 has no
  parent, and the base must carry the one that create sent.

The upload keeps no given-up IDs: no copy of a refused replace can land
([why](note-upload.md#refusals)).

## Transitions

| Event | Durable effect and next action |
|---|---|
| Save while queued, creating, reading, asking, stalled, refused or merging | Keep the latest save under the same ID. A save that differs from a refused create in any sent field (body, title, parent, tags as a set) queues a new one. |
| Dispatch | Freeze the create with a new ID; clear the last refusal; send `PUT /v1/nodes/{id}` with `If-None-Match: *`, the ID, and the parent when assigned. A child of a local Project or Journal waits for its parent. |
| Retry, while refused | A user command: queue a new create, with a new ID, from the latest save. |
| 201 | Trust it without comparing: the base is the answer, with the server's tags and props. Drop the given-up IDs. |
| Replay, node at revision 1 | The node is ours and unchanged: adopt the node shown, with the body we sent. Drop the given-up IDs. |
| Replay, node past revision 1 | Ours, written since. Read `/v1/nodes/{id}/revisions/1`, then the head. Drop the given-up IDs. |
| Replay, node `null` | Ours, purged since: the ID is dead. Hand off for re-keying (O3). |
| 412 with the echo | This create did not land and never will. With given-up IDs, settle them (rule 9): read the head, then ask about each in turn. With none, the node is not ours: an identity review. We never merge into a node we have not established as ours. |
| The head, while settling | Keep it, or its 404, and ask about the first given-up ID. |
| 400, 409, 413 | This send was not applied. Record the refusal and retire the frozen create. Give its ID up if a send may have landed. |
| 503, 500, 504, timeout, restart | Send the same create again, with the same ID. A 500, a 504 or a restart may have landed it: the resend is replayed if so. |
| 401 to any request | Not applied. Keep the create frozen; stall. A resume sends again what was out. |
| Lookup found, node shown | That ID made the node: it is ours. Read revision 1, then the head. |
| Lookup found, node `null` | Ours, purged since: hand off for re-keying. |
| Lookup not so far | Final, after the echoed 412: that ID never made the node and never will. Ask about the next. After the last, the node is not ours: an identity review, or, when the head read was a 404, the ID is dead: hand off for re-keying. |
| Revision 1 | The true base: revision 1 as stored, active, under the parent that create sent. |
| The head | State and parent first: a head in another state or under another parent than intended hands off with the true base. Then a changed field no merge covers (kind, content type, props) reviews. Then the merge: equal to the latest save rebases on the head, a conflict reviews, any other merge goes to Merging. |
| 404 to a read | The node was purged since: the ID is dead. Hand off for re-keying. |
| Merging, apply | Merge again the true base, the latest save and the head; write it into the file, keeping an omitted tags property omitted; the head becomes the base. |
| Late callback | Ignore a retired token. An applied answer it carried is learnt again by a resend or a lookup. Other nodes keep syncing. |

At most **4 requests** for one frozen create between resumes: creates,
reads and lookups alike, counted by the model on the wire.

## Answers to a create

The key comes first; the body is judged before the job; in the job, a used ID
is a 412 before the parent is judged (`node-routes.sls:76-108`,
`nodes.sls:846-851`). A refusal in the job rolls it back
(`node-routes.sls:119-122`). Slice 10's lookup comes before the 412 (the
plan, "What the server does with it"). The 401, 503, 500 and 504 rows of
[the upload's table](note-upload.md#answers) hold for a create too.

| Answer | Codes | What it proves | Client | Server |
|---|---|---|---|---|
| 201 | | Applied at revision 1 | Trust | `node-routes.sls:543-545`, `node-store.sls:1075-1083` |
| 200, replayed | | Our create made the node (slice 10) | Adopt, or read revision 1 and the head | the plan, "A replay's answer" |
| 400 | `invalid_request` | Not applied: before the job, or in it for props | Refused | `node-routes.sls:89-105`, `api.md:1084-1098` |
| 413 | `payload_too_large`, `props_too_large` | Not applied | Refused | `node-routes.sls:89-105`, `api.md:1079-1080` |
| 409 | `invalid_parent` | Not applied: this send, at that moment | Refused; given up if a send may have landed | `nodes.sls:846`, `api.md:348-352`; the plan, rule 2 |
| 412 | `precondition_failed` | The ID is in use. With the echo: not by this create, ever | Ask about given-up IDs, or review | `node-store.sls:706-711`, `api.md:192-193`, `api.md:1109-1110`; the plan, rule 4 |

A create has no 404: a free ID is created or its parent is judged. A parent
refused with 409 can become valid with no local change, when the folder is
made or untrashed, or the user changes the Note's intended parent locally
(a sent field). Either way the create waits in Refused for a retry or a save:
no node exists yet to move.

## A server without the echo

An answer without the echo comes from a server that ignored the header. The
client keeps only "may have landed", as the upload does. A refusal without
the echo gives nothing up, since there is no lookup to ask. A 201 is trusted.
A 412 reads the head: it is adopted only when a send may have landed, the
latest save is still the frozen create, and the head is revision 1, active,
under the intended parent, and equal to the create on every sent field,
provably. Anything else is an **identity review**. A 404 to that read means
the ID is in use and gone: hand off for re-keying. No merge, no probe: a
create's node that is ours but was edited since, and a refused child that
landed later from a copy in flight, both review. Never a wrong merge;
needless reviews are accepted here, and the model counts them, with the
adopts of a node another device made with exactly our content.

## Agreement

- **A 201 and a replay are trusted.** The server fills defaults and rewrites
  props (`node-routes.sls:63-64`, `props.sls:14`, `api.md:524-526`);
  comparing the answer would review a Task created as `TODO` (O4).
- **Without the echo, a head is compared on the fields sent:** kind, title,
  body, content type, props with the defaults the client knows filled in,
  tags as sets, and the parent. Tags the client cannot fold never agree.
- **Revision 1 always has a copy** (`node-store.sls:1079`). A copy has no
  state or parent (`node-routes.sls:59-60`): ours was active, under the
  parent its create sent.
- **The title merges as one value:** changed on one side wins, changed
  differently on both reviews.

## Lifecycle and parent (O1)

Adopt or merge only an active node under the intended parent. Otherwise
learn the true base first (revision 1), so the handoff carries it. A node a
given-up create made under an earlier intended parent hands off as a move.

## Local pre-checks

The same list as [the upload's](note-upload.md#local-pre-checks): v7 ID and
variant, the request ID, title, body, request, U+0000, content type, props,
tag count and length.

## Executable verification

Run `python3 -B .plans/check-note-create.py`. The [model](check-note-create.py)
has an independent server with an atomic create-if-absent rule and the pin's
order of checks, with slice 10's request ID and lookup when the seed says
so. Requests, replies, disconnection and saves are separate events. It
prints:

| Run | Depth | Explored |
|---|---|---|
| With the ID, every peer action, refusal and fault | 7 | 105,862 states, 374,162 transitions |
| Without the ID, every peer action, refusal and fault | 7 | 106,025 states, 375,301 transitions |
| Mid-flight, a refused child saved again, two peer actions and every fault | 6 | 255,478 states, 1,204,830 transitions |

FIFO recovery passed from every state; it settles in fewer than 32 steps.
Attempt budget 4 requests between resumes; at most 2 requests on the wire.
The run takes about two minutes in the container. **Decisions and reviews,
as printed:**

| Run | With the ID | Without it |
|---|---|---|
| Every peer action, refusal and fault | 8,983 created, 1,836 replayed, 533 rebase, 885 merging, 592 handoff, 444 dead; reviews: 29,267 identity, 296 fields, 90 prose, 45 title, 151 normalization | 8,865 created, 226 adopted, 24 adopted though not ours, 5,027 dead; reviews: 23,312 identity, 4,202 identity and needless |
| Mid-flight | 3,095 created, 347 replayed, 7,695 rebase, 4,110 merging, 3,938 handoff, 2,012 dead; reviews: 1,969 fields, 1,183 prose, 712 title, 1,618 normalization | 32 adopted, 1,521 dead; reviews: 12,884 identity and needless |

With the ID every identity review is of a node none of our IDs made (S4).
Without it, "needless" means the node was ours; "adopted though not ours"
is a node another device made under our ID with exactly our content, which
the fallback cannot tell from its own and which loses nothing.

**Bounds.** One Note ID; bodies `A`, `B` and an oversized stand-in (413);
title `Mine` and back; tags `Work Space`, `office`, a name the client cannot
fold (`Server Future`), an emoji (400) and the property dropped; capture at
the top level, under a Project, or with no tags property. Server seeds, each
with the ID and without: empty, another account's ID, our content at revision
1, another title at revision 1, a parent that is refused. One peer action
of: an edit, tag writes (`office`, and the client's own `work-space`), title
writes (`Theirs`, and the client's own `Mine`), a props edit, a restore of
revision 1, trash, move, purge, a bulk tag rename, and making the refused
folder. A peer purges only a trashed node, at its revision plus one
(`docs/api.md:271`): a purge of an active node is a trash then a purge, two
revisions. Answers 401, 503, a 500 not applied and a 504 to any request (the
504 applied for a create); to a create also 201, a replay, 412, 400, 409,
413; to a lookup, found or not so far. The content type is sent and
constant. The mid-flight run starts from four traces: three of a child whose
create was refused for its parent while a copy may land, then saved again
(before the folder is made, after the copy made the node, and once the new
create's 412 is answered), and, without the ID, a lost 201. Depths are cut
to keep the run near two minutes; seeds and actions are not.

**Ghosts.** The checks read the model's own record of the wire and the
world, never the client's fields: which of our IDs made the node, the
creates sent under each ID, the IDs the client gave up, the IDs it has
concluded will never land, the requests counted since a freeze or resume,
the creates no "not applied" answer settled while deliverable, whether a
restart followed a create, whether the ID was shown in use, and whether the
node was shown gone.

**Slice 10's properties**, named as in the server's plan, on every
transition: S1, an ID is kept on the one change it made; S2, a final belief
is true, and an ID believed never to land never does; **S4, mine is mine:
after a final answer, the client takes the node as its own exactly when one
of its IDs made it**; S5, a refusal, a 412 or a not-so-far, a given-up ID
dropped included, is final only with the echo, while an applied answer or a
replay is true on any server (N5); rule 2, a refusal stores nothing; rule 9,
every given-up ID is settled before a decision, the head is read before any
lookup, and a given-up ID is dropped as "never" only once the node was shown
to exist; N1, a lookup is asked only after an echoed 412, and its answer is
used only if it was asked then.
S3 holds trivially: a create names no base. And ours: an ID is never sent
with two different creates; a given-up ID is never sent again, and only a
given-up ID is asked about; a refused create that may still land is given
up; with the echo, a review is only a merge conflict, a changed field no
merge covers, or a node that is not ours; without it, an adopt only of a
node provably the frozen create while a send may have made it.

| Variant | Watched failing |
|---|---|
| V1, the lookup after the precondition | S2 |
| V2, a 412 trusted without the echo | S5 |
| V3, the echo only where an ID was kept | S4 |
| V4, a refusal remembered | Rule 2 |
| V5, a given-up ID sent again | A given-up ID is never sent again |
| V6, the ID on no change | S2 |
| A final 412 that skips the given-up IDs | Rule 9: settled before a decision |
| A lookup asked before the head read | Rule 9: the head first |
| An earlier `unknown_request` judged with a later 412 (N1): the given-up IDs dropped when the successor is frozen | S4 |

**Checks.** Identity is stable; the frozen create and its ID never change,
the create is sent only once its parent is known, and never again once the
ID was shown in use; reads only after that; no request goes to a dead ID; an
occupied slot never changes; a refused create was never applied, and
Refused holds only while the latest save is the refused create; between
resumes at most 4 requests, counted on the wire, and a resume resets the
count; while reading, asking or stalled, the client's "may have landed"
equals the ghosts'; a faulted read is read again; a 401 stalls with the
create frozen; a recorded base is content the server held; apply writes the
oracle's merge and keeps an omitted tags property omitted. Every recovery
decision is held to an oracle of ground truth: the model's server records
which of our IDs made the node, and then revision 1, with its state and
parent, is the true base. With the echo the client must match it exactly.
One trace hands its base to the upload model, which delivers the newer save
at revision 2.

The server half is also held to the Techo server's own traces:
[check-request-traces.py](check-request-traces.py) replays them and compares
each answer, lookup, end node and the request ID on each change.

The named cases are in [check-tag-nodes.py](check-tag-nodes.py). The
[mutation record](tag-model-mutations.md) covers this model.

## Open

- **The request ID is planned, not built**; until it lands the fallback is
  what runs, and a create edited by another device before its lost 201 is
  read reviews.
- **A cancelled create** (a given-up ID with no successor) is never settled
  by rule 9: it stays open until a lookup or the feed's `request` closes it.
  The models do not explore cancel; slice 0d's operation queue owns it.
- **The given-up IDs grow** by one for each create refused while a send was
  out, until the node exists. Nothing bounds the user's retries; the model
  reaches two.
- **O3, re-keying:** the model stops at a dead ID. A new v7 ID, rewriting
  `ID`, links and `TECHO_PARENT`, is slice 0h's.
- **Props** are not modelled beyond Task defaults and one peer edit. A
  Contact's stored props cannot be previewed, so its recovery without the
  echo reviews; slice 0e defines the stored form.
- **Authentication** (what resumes after a 401) is slice 0f's.
- Parent rejection and identity review hand off; their UI is open.
