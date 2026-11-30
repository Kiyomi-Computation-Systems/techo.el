# Offline Note creation

Status: **proposed**. Slice 0c of [M0](m0.md), revised after the second and
third reviews: closes the [review's](reviews/2026-11-29/README.md) B3, O2 and
O4 for creation, and the model half of O3.

One locally authored Note, from its first Org save to its first agreed
server revision. On capture, generate a UUIDv7 once and save it in the Org
file. Index the Note at once for offline lookup, completion and membership.
Queue the create under that ID for the configured server and account. A
rescan after a crash between the file save and the SQLite transaction must
recover the saved ID.

Server facts are cited at Techo `main` `eec26de`, as in
[the upload](note-upload.md).

## State diagram

```mermaid
stateDiagram-v2
    direction TB
    state "Reading revision 1" as Probing
    state Decide <<choice>>
    [*] --> Queued: First local save
    Queued --> Queued: Edit offline or wait for parent
    Queued --> Creating: Online and parent ready
    Creating --> Creating: 503, 500, 504, timeout: send frozen create again
    Creating --> Established: 201
    Creating --> Refused: 400, 409, 413, latest save is the create
    Creating --> Queued: 400, 409, 413, latest save differs
    Creating --> Checking: 412, the ID is in use
    Refused --> Queued: Save that differs, or retry
    Checking --> Checking: 503, 500, 504, timeout, read again
    Checking --> Review: Every create answered not applied, so not ours
    Checking --> Established: Head at revision 1 is our create, active, same parent
    Checking --> Review: Head at revision 1 is not our create
    Checking --> Probing: A create unresolved, head past revision 1
    Checking --> Handoff: 404, the ID is dead
    Probing --> Probing: 503, 500, 504, timeout, read again
    Probing --> Review: Revision 1 is not our create
    Probing --> Decide: Revision 1 is our create
    Probing --> Handoff: 404, purged since
    Decide --> Handoff: State or parent changed
    Decide --> Established: Merge equals latest save, rebase on head
    Decide --> Merging: Merge changes the file
    Decide --> Review: Conflict, a field no merge covers changed, or ours unprovable
    Merging --> Established: Apply, base is the head
    Merging --> Review: Apply meets a conflicting save
    Creating --> Stalled: Budget spent, or 401
    Checking --> Stalled: Budget spent, or 401
    Probing --> Stalled: Budget spent, or 401
    Stalled --> Creating: Resume, ID not yet shown in use
    Stalled --> Checking: Resume, after a 412
```

**Established** hands the base (state and parent included), the latest save
and the tag correspondence to the [upload machine](note-upload.md).
**Review** keeps the local Note, the frozen create, the observed head and,
once known, the true base. **Handoff** goes to slice 0d (state, move) with
the true base, or for a dead ID to slice 0h (re-keying). **Merging** keeps
the frozen create, the head and the true base until apply.

## Durable state

Per Note: the latest save; at most one frozen create, its request count,
whether a create sent is **unresolved**, and whether a 412 has shown the ID
in use; the refused create and the last refusal; and the base, head and
merge of a recovery. A create sent is resolved "not applied" by a
current-token 400, 409, 413, 503 or 401; it is unresolved after a lost reply,
a timeout, a restart, a 500 or a 504. A 412 shows only that the ID is in use:
by our own earlier create if one is unresolved, else by someone else.

## Transitions

| Event | Durable effect and next action |
|---|---|
| Save while queued, creating, checking, probing, stalled, refused or merging | Keep the latest save under the same ID. A save that differs from a refused create in any sent field (body, title, parent, tags as a set) queues a new one. |
| Dispatch | Freeze the create, clear the last refusal, send `PUT /v1/nodes/{id}` with `If-None-Match: *` and the parent when assigned. A child of a local Project or Journal waits for its parent. |
| Retry, while refused | A user command: queue a new create from the latest save. |
| 201 for the current token | Trust it without comparing: the base is the answer, with the server's tags and props. |
| 400, 409, 413 | Not applied. Record the refusal and retire the frozen create. |
| 503 | Not applied: send the frozen create again. |
| 500, 504, timeout, restart | Unresolved: send the frozen create again. Its 412 then shows the ID in use, and only a read tells by whom. |
| 503, 500, 504 to a read | Nothing learned: read again. |
| 401 to any request | Not applied. Keep the create frozen; stall. A resume sends it again, or once a 412 has shown the ID in use, reads the node. |
| 412 | The ID is in use. Read the node. |
| Read, every create answered not applied | Our create never landed: the node is someone else's. Review. |
| Read, head at revision 1 | Revision 1 shows everything a create sends, the parent included. Ours: adopt it. Not ours: review. Ours but tags unprovable: review with revision 1 as the candidate base. |
| Read, head past revision 1, a create unresolved | Read `/v1/nodes/{id}/revisions/1`: only revision 1 can be our create. |
| Revision 1 is not our create | Review: another device's node under this ID. |
| Revision 1 is our create (O2) | It is the true base. A head in another state or under another parent hands off with it. A changed field no merge covers (kind, content type, props) reviews. Otherwise merge it with the latest save and the head: a merge equal to the latest save rebases on the head, a conflict reviews, any other merge goes to Merging. |
| Revision 1 matches but its tags are unprovable | Review, with revision 1 as the candidate base. |
| Merging, apply | Merge again the true base, the latest save and the head; write it into the file, keeping an omitted tags property omitted; the head becomes the base. |
| 404 to the read, or to revision 1 | The ID is another account's or purged, and dead for everyone. Hand off for re-keying (O3). |
| Late callback | Ignore a retired token. Other nodes keep syncing. |

At most **4 requests** for one frozen create between resumes: creates, head
reads and revision reads alike, counted by the model on the wire.

## Answers to a create

The key comes first; the body is judged before the job; in the job, a used ID
is a 412 before the parent is judged (`node-routes.sls:76-108`,
`nodes.sls:846-851`). A refusal in the job rolls it back
(`node-routes.sls:119-122`). The 401, 503, 500 and 504 rows of
[the upload's table](note-upload.md#answers) hold for a create too.

| Answer | Codes | What it proves | Client | Server |
|---|---|---|---|---|
| 201 | | Applied at revision 1 | Trust | `node-routes.sls:543-545`, `node-store.sls:1075-1083` |
| 400 | `invalid_request` | Not applied: before the job, or in it for props | Refused | `node-routes.sls:89-105`, `api.md:1084-1098` |
| 413 | `payload_too_large`, `props_too_large` | Not applied | Refused | `node-routes.sls:89-105`, `api.md:1079-1080` |
| 409 | `invalid_parent` | Not applied | Refused | `nodes.sls:846`, `api.md:348-352` |
| 412 | `precondition_failed` | The ID is in use: ours, a peer's, another account's or purged | Read | `node-store.sls:706-711`, `api.md:192-193`, `api.md:1109-1110` |

A create has no 404: a free ID is created or its parent is judged. A parent
refused with 409 can become valid with no local change, when the folder is
made or untrashed, or the user changes the Note's intended parent locally
(a sent field). Either way the create waits in Refused for a retry or a save:
no node exists yet to move.

## Agreement

- **A current 201 is trusted.** The server fills defaults and rewrites props
  (`node-routes.sls:63-64`, `props.sls:14`, `api.md:524-526`); comparing the
  answer would review a Task created as `TODO` (O4).
- **A read is compared on the fields sent:** kind, title, body, content type,
  props with the defaults the client knows filled in, tags as sets, and, on a
  head at revision 1, the parent.
- **Revision 1 always has a copy** (`node-store.sls:1079`). A copy has no
  state or parent (`node-routes.sls:59-60`), so past revision 1 it is
  compared on the rest.
- **The title merges as one value:** changed on one side wins, changed
  differently on both reviews.

## Lifecycle and parent (O1)

Adopt or merge only an active node under the intended parent. Otherwise
learn the true base first (revision 1), so the handoff carries it. A head at
revision 1 under another parent is not ours: a move would have taken a
revision.

## Local pre-checks

The same list as [the upload's](note-upload.md#local-pre-checks): v7 ID and
variant, title, body, request, U+0000, content type, props, tag count and
length.

## Executable verification

Run `python3 -B .plans/check-note-create.py`. The [model](check-note-create.py)
has an independent server with an atomic create-if-absent rule and the pin's
order of checks. Requests, replies, disconnection and saves are separate
events. It prints:

- Every peer action, refusal and fault, depth 8: **323,676 states, 1,351,028
  transitions**; FIFO recovery passed. The oracle agreed with every recovery
  decision: 1,646 adopt, 1,381 rebase, 1,772 merging, 44,180 review, 11,076
  handoff.
- 5 initial server configurations; recovery settles in fewer than 32 steps
  from every state. Attempt budget 4 requests between resumes; 1 peer action;
  at most 2 requests on the wire. The run takes about a minute.

**Bounds.** One Note ID; bodies `A`, `B` and an oversized stand-in (413);
title `Mine` and back; tags `Work Space`, `office`, a name the client cannot
fold (`Server Future`), an emoji (400) and the property dropped; capture at
the top level, under a Project, or with no tags property. Server seeds:
empty, another account's ID, our content at revision 1, another title at
revision 1, a parent that is refused. One peer action of: an edit, tag writes
(`office`, and the client's own `work-space`), title writes (`Theirs`, and
the client's own `Mine`), a restore of revision 1, trash, move, purge, a bulk
tag rename. Answers 401, 503, a 500 not applied and a 504 to any request (the
504 applied for a create); to a create also 201, 412, 400, 409, 413. The
content type is sent and constant.

**Checks.** Identity is stable; the frozen create never changes and is sent
only once its parent is known, and never again once a 412 has shown the ID in
use; an occupied slot never changes; a refused create was never applied, and
Refused holds only while the latest save is the refused create; between
resumes at most 4 requests, counted on the wire; the client's unresolved
record equals what the model saw; a faulted read is read again; a 401 stalls
with the create frozen; a recorded base is content the server held; apply
writes the oracle's merge and keeps an omitted tags property omitted. Every
recovery decision is held to an oracle of ground truth: the model's server
records whether our create made the node, and then revision 1 is the true
base; else the node is not ours. One exception no client can tell apart, and
only while a create sent is unresolved: a revision 1 whose sent fields equal
the frozen create (the parent too, when the head is revision 1) may be taken
as ours. Adoption, rebase and merging must equal the merge from an accepted
base, and Merging, Review and Handoff carry it. Review only when that merge
conflicts, the node is not ours, the client's tags are unprovable (then with
revision 1 as the candidate), or a field no merge covers changed. Hand off
only for a dead ID or a state or parent change. Read revision 1 only while a
create is unresolved and the head is past it. One trace hands its base to the
upload model, which delivers the newer save at revision 2.

The named cases are in [check-tag-nodes.py](check-tag-nodes.py). The
[mutation record](tag-model-mutations.md) covers this model.

## Open

- **O3, re-keying:** the model stops at a dead ID. A new v7 ID, rewriting
  `ID`, links and `TECHO_PARENT`, is slice 0h's.
- **Identity past revision 1 is only as good as a copy.** A copy has no
  parent, so a node another device created under our ID with our content,
  while a create of ours is unresolved, would pass as ours. With v7 IDs that
  is our own create.
- **Props** are not modelled beyond Task defaults. A Contact's stored props
  cannot be previewed, so its recovery read reviews; slice 0e defines the
  stored form, and a peer's change of content type.
- **Authentication** (what resumes after a 401) is slice 0f's.
- Parent rejection and identity review hand off; their UI is open.
