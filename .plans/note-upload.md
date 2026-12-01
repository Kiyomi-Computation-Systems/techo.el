# One Note upload

Status: **proposed**. Slice 0c of [M0](m0.md), revised after the second,
third and fourth reviews: closes the [review's](reviews/2026-11-29/README.md) B2, B3, O1,
V2 and T5 in design and model.

Edits to an existing Note's prose, tags and title. The model starts from a
local file and a server node that agree at revision 7 with tag `work`: with
the tags property in the file, without it, and with the Note under a parent
folder. Creation has [its own machine](note-create.md). Moves, lifecycle
commands and Task commands are slice 0d's operation queue; this machine only
hands off to it.

Server facts are cited at Techo `main` `eec26de`. Paths are in the Techo
repository: `docs/api.md` and `src/techo/*.sls`; `circuit` is the
`vendor/circuit` submodule at `a39346c`.

## State diagram

```mermaid
stateDiagram-v2
    direction TB
    state "Awaiting response" as Waiting
    state "Checking server" as Checking
    state "Reading revision e+1" as Probing
    state "Confirming the node" as Confirming
    state Compare <<choice>>
    state Decide <<choice>>
    [*] --> Clean
    Clean --> Compare: Save
    Pending --> Compare: Save
    Refused --> Compare: Save that differs from the refused request
    Refused --> Waiting: Retry
    Compare --> Clean: Latest save equals base
    Compare --> Pending: Latest save differs
    Pending --> Waiting: Freeze, send PUT with If-Match e
    Waiting --> Compare: 200, base is the answer
    Waiting --> Waiting: 503, send frozen PUT again
    Waiting --> Checking: 412, 500, 504, timeout, restart or crash
    Waiting --> Refused: 400, 409, 413, latest save is the request
    Waiting --> Compare: 400, 409, 413, latest save differs
    Waiting --> Dead: 404
    Checking --> Checking: 503, 500, 504, timeout, restart or crash, read again
    Checking --> Waiting: Head at e, send frozen PUT again
    Checking --> Decide: Every send answered not applied, base e
    Checking --> Compare: Head settles the attempt, adopt it
    Checking --> Probing: A send unresolved, head does not settle it
    Checking --> Dead: 404, node purged
    Probing --> Probing: 503, 500, 504, read again
    Probing --> Checking: Timeout, restart or crash
    Probing --> Decide: Copy kept
    Probing --> Confirming: 404
    Confirming --> Confirming: 503, 500, 504, read again
    Confirming --> Checking: Timeout, restart or crash
    Confirming --> Decide: Any head, so no copy at e+1, base e
    Confirming --> Dead: 404, node purged
    Decide --> Handoff: State or parent changed
    Decide --> Compare: Merge equals latest save, rebase on head
    Decide --> Merging: Merge changes the file
    Decide --> Review: Conflict, or the two candidates disagree
    Merging --> Compare: Apply, base is the head
    Merging --> Review: Apply meets a conflict, or the candidates disagree
    Waiting --> Stalled: Budget spent, or 401
    Checking --> Stalled: Budget spent, or 401
    Probing --> Stalled: Budget spent, or 401
    Confirming --> Stalled: Budget spent, or 401
    Stalled --> Checking: Resume
    Dead --> Dead: Save, nothing sent
```

`e` is the attempt's expected revision. Compare and Decide are choices, not
states. Review, Handoff, Refused and Dead are where this machine stops;
Refused resumes on a save that differs or a retry; Dead waits for re-keying
(slice 0h). A callback whose token was retired changes nothing.

## Durable state

SQLite holds per node: the agreed base `(revision, prose, tags, title,
state, parent)`; the latest save; the tag acknowledgment (raw set and
canonical set); at most one frozen attempt, its request count and whether a
send of it is **unresolved**; the refused request and the last refusal; a
dead ID; and, for a recovery, the observed head. Merging, Review and Handoff
are records: they keep the attempt, the head and the **true base**; when
ours cannot be proved, the base stays `e` and the copy at `e+1` is kept
beside it as a **candidate**. Record the attempt before the PUT. Each request
gets a fresh token, never reused, a restart included; only the current
token's answer is acted on.

A send is **resolved "not applied"** by a current-token 412, 503, 401, 400,
409 or 413 (a 404 kills the ID). It is **unresolved** after a 500 or a 504,
and **any restart that finds a frozen attempt marks it unresolved**, whatever
the durable state shows: a crash can lose the client's last transition after
its request went out, so the state may say "checking" while a resent PUT is
on the wire. A new freeze starts resolved.

## Transitions

| State and event | Effect | Next |
|---|---|---|
| Clean, pending, refused; save | Record it. A save that differs from the refused request in any sent field frees the node. | Clean, pending or refused |
| Pending, dispatch | Freeze prose, title, raw tags and `e`; clear the last refusal; send `PUT` with `If-Match: e`. | Waiting |
| Refused, retry | A user command: freeze a new request from the latest save and send it. | Waiting |
| Waiting, current 200 | Trust it: the base is the answer. Retire the attempt. | Clean or pending |
| Waiting, 412 | This send was not applied; read the head. | Checking |
| Waiting, 500, 504 | This send is unresolved; read the head. | Checking |
| Any open state, timeout, restart or crash | Restart from the last durable state; a frozen attempt is now unresolved; read the head. | Checking |
| Waiting, 503 | Send the frozen PUT again. | Waiting |
| Waiting, 400, 409, 413 | Record the refusal; retire the attempt. | Refused if the latest save is the refused request; else clean or pending |
| Waiting, 404 | The ID is dead. Retire the attempt. | Dead |
| Any read, 503, 500, 504 | Nothing learned. Send the same read again; never a PUT. | The same |
| Any request, 401 | Not applied. Keep the attempt; record why. | Stalled |
| Checking, head at `e` | Send the frozen PUT again. | Waiting |
| Checking or confirming, head 404 | The node was purged: the ID is dead. Retire. | Dead |
| Dead, save | Keep the save. Nothing is sent, and the node is never clean or pending. | Dead |
| Checking, head past `e`, every send resolved | The write did not land: the true base is `e`. No revision read. | Decide |
| Checking, head past `e` settles the attempt | Adopt the head as the base; retire. | Clean or pending |
| Checking, head past `e`, a send unresolved, does not settle | Keep the head; `GET /v1/nodes/{id}/revisions/{e+1}`. | Probing |
| Probing, copy equals the attempt | Our write landed. The true base is that copy. | Decide |
| Probing, copy differs | It did not land. The true base is `e`. | Decide |
| Probing, same prose and title, tags the client cannot prove | Ours or not cannot be proved: the base stays `e`, the copy is the candidate. | Decide |
| Probing, 404 | Read the head again. | Confirming |
| Confirming, any head | A purge is final, so the node exists and `e+1` kept no copy: it is not ours. The true base is `e`; decide against this head. | Decide |
| Decide, state or parent changed | Hand on the true base (or `e` and the candidate), the head, the attempt and the latest save. Never PUT. | Handoff |
| Decide, with a candidate | Merge from both `e` and the candidate; act only on a result both give, as below. If they differ, record both and the head. | As below, or review |
| Decide | Merge the true base, the latest save and the head. A conflict reviews. A merge equal to the latest save rebases: the head becomes the base, the save stays pending. Otherwise record the true base, the head and the merge. | Clean, pending, merging or review |
| Merging, apply | Merge again the recorded true base (and candidate: both must agree), the latest save and the head; write it into the file, keeping an omitted tags property omitted; the head becomes the base. A save since Decide is merged in; a conflict reviews. | Clean, pending or review |
| Stalled, resume | Reset the count; read the head first. | Checking |

A head **settles** the attempt when its prose, title and tags agree with the
attempt (below), its state and parent equal the base's, and it is either
revision `e+1` or the latest save still holds the attempt. Past `e+1`, only
revision `e+1` shows whether the write was ours; when the latest save still
holds the attempt, the merge from either base is the save itself.

Once the head is past `e`, no copy of the attempt can land: the server moves
`e` to `e+1` only where the revision is still `e` (`node-store.sls:464-469`,
`1117-1128`). So no decision sends it again. A rebase or an adoption retires
it; Merging, Review and Handoff keep it as part of their record.

## Answers

The key comes first (`api.md:1102-1103`). The body is judged before the job;
in the job come 404, 412, the state, the kind, then the props
(`node-routes.sls:76-108`). A refusal in the job rolls it back
(`node-routes.sls:119-122`).

| Answer | Codes | What it proves | Client | Server |
|---|---|---|---|---|
| 200 | | Applied, at `e+1` | Trust; base is the answer | `node-routes.sls:546-552` |
| 400 | `invalid_request`, `invalid_json` | Not applied: judged before the job, or in it after 404, 412, `wrong_state` and `kind_fixed` for props only another kind takes | Refused | `node-routes.sls:89-105`, `node-routes.sls:522-525`, `api.md:1084-1098` |
| 413 | `payload_too_large`, `props_too_large` | Not applied: before the job, or `props_too_large` in it after the same four | Refused | `node-routes.sls:89-105`, `node-routes.sls:522-525`, `api.md:1079-1080` |
| 404 | `not_found` | Not applied: purged, or never this account's | Dead: nothing more is sent (O3) | `nodes.sls:425`, `node-routes.sls:165-167`, `api.md:294-295` |
| 409 | `wrong_state`, `kind_fixed`, `status_fixed` | Not applied; the revision matched | Refused | `nodes.sls:639`, `node-routes.sls:103-105`, `api.md:286-289`, `api.md:608-611` |
| 412 | `precondition_failed` | Not applied by this send | Read the head | `nodes.sls:432`, `api.md:169-172` |
| 401 | `unauthorized` | Not applied: the key is judged first | Stall; resume reads first | `node-routes.sls:78`, `node-routes.sls:101-102`, `api.md:1102-1103` |
| 503 | `unavailable` | Not applied: the database refused before the job ran, or the worker's queue was full or it stopped before the job ran | Send again | `transaction.sls:137-145`, `doorway.sls:594-629`, `app.sls:70-72`; circuit `src/circuit/worker/machine.sls:271-288`, `414-431`, `src/circuit/worker/shell.sls:655-677` |
| 500 | `internal` | Maybe applied: the answer is built after the commit | Unresolved; read first | `app.sls:72`, `auth.sls:181-182`, `auth.sls:287`, `node-routes.sls:66-67`, `transaction.sls:159` |
| 504 | `timeout` | Maybe applied: a running write is never interrupted | Unresolved; read first | `app.sls:23-26`, `app.sls:73`, `doorway.sls:29-30`, `api.md:1108` |

A read that answers 503, 500 or 504 taught nothing and is read again.

**Refusals.** The retired frozen request is never sent again. A new freeze
needs a save that differs from the refused request in a sent field (prose,
title or tags as a set), or an explicit retry. So a save of `a`, then `b`,
then `a` again sends `a` again: that save is a retry. Retry is needed because
a 409 `wrong_state` can become acceptable with no local change. When the
latest save already differs at the refusal, the node goes straight to Compare.
In the model, 409 comes from a stand-in save the server refuses as
`kind_fixed`; `wrong_state` cannot happen, because the base is never trashed.

**A dead ID.** A 404 to a replace or to a read of a node we held means it was
purged (`api.md:294-295`): every later request to the ID is a 404. The node
goes to Dead: nothing more is sent, whatever is saved; it is never clean or
pending, and waits for re-keying (slice 0h).

**Why a refusal cannot strand an upload.** Retiring a refused request is safe
only if no copy of it can land later. Every upload refusal is judged on the
node at revision `e` alone, or is a purge. 400 and 413 depend only on the
request's content and the node's kind, which never changes, so every copy is
refused alike. 409 `wrong_state`, `kind_fixed` and `status_fixed` are judged
after the revision check (`node-routes.sls:102-105`), so the node is at `e`
in that state; leaving it (untrash, a Task command) takes a revision
(`api.md:158`), after which every copy is a 412. A 404 is a purge, which is final. No replace meets
`invalid_parent`: a replace never carries a parent, and the parent is judged
only for a create or a move (`nodes.sls:860-862`, `api.md:152`). Creation is
different: `invalid_parent` depends on another node (see
[the create machine](note-create.md)).

## Agreement

- **A current 200 is trusted** without comparing. Its tags, props and state
  are the server's own forms.
- **A read is compared on the fields sent:** prose and title always; tags
  when sent. The content type is sent too, and constant here.
- **Omitted tags are the base's.** The server keeps them (`api.md:210-211`),
  so our own revision carries the base's tags. A head or copy with the same
  prose but other tags is not ours.
- **Tags are sets.** The preview of the raw set must equal the server's set.
  Raw lists compare as sets too, so reordering or repeating a name is not an
  edit and sends nothing (T5, `tag_model.same_raw`).
- **Unprovable is not equal.** A name whose stored form the client cannot
  compute never counts as agreement.
- **A save may drop the tags property:** a missing property means "keep the
  agreed tags" (`tags.md:83-85`), so the next request omits them.

## The true merge base (B2)

**When every send was answered "not applied"**, the write did not land: the
true base is `e`, and the head is merged directly. No revision is read.

**When a send is unresolved** and the head does not settle the attempt, read
`/v1/nodes/{id}/revisions/{e+1}`:

- A PUT with `If-Match: e` can only land as `e+1` (`node-store.sls:1117-1128`).
- Every content write, restore and Task command keeps a copy at its revision:
  all three call `write-node!` (`node-routes.sls:552`, `583`, `621`), which
  writes the copy (`node-store.sls:1110-1112`, `1125`; `api.md:235-237`).
- A state change, a move and a tag rename or removal take a revision and keep
  no copy (`node-store.sls:1138-1143`, `1154-1159`, `40-43`;
  `api.md:240-243`). The revision read answers 404 for them
  (`node-routes.sls:846-851`).

So a copy whose sent fields equal the attempt, and whose omitted tags equal
the base's, means our write landed (or a peer wrote the same, which no client
can tell apart), and the copy is the true base. A copy that differs means it
did not land. A 404 is ambiguous: a revision with no copy, or a purge since
the head read. A second head read settles it: any head means the node exists,
so `e+1` kept no copy; a 404 means purged. A faulted revision or confirming
read is sent again as the same read.

**When ours cannot be proved** (the copy's prose and title match the attempt,
its tags cannot be compared), the base stays `e` and the copy is kept as a
**candidate**. Any decision, now or later (Decide, apply, and whoever resolves
a Review or a Handoff), merges from both and acts only on a result both give;
otherwise it stays a review. The true base is one of the two, so a result both
give is the right one.

The merge takes prose and tags by [`tag_model.reconcile`](tag_model.py) and
the title as one value: changed on one side wins, changed differently on both
reviews. A remote unchanged from the base merges to the latest save, even when
its tags cannot be proved. Merging, Review and Handoff carry the true base, so
the apply step and whoever resolves a review merge from it, never from `e`
after our write landed.

## Lifecycle and parent (O1)

A version is `(revision, prose, tags, title, state, parent)`. A head is
adopted or merged only when its state and parent equal the base's. Otherwise
the machine first learns the true base (from the resolved sends, or by reading
revision `e+1`), so the handoff carries it with the head, the attempt and the
latest save; when ours cannot be proved, `e` and the candidate both. Both
machines decide in one order: state and parent first (hand off), then whether
ours can be proved, then the merge. A trashed node is never a base, and no
PUT goes to one (`nodes.sls:639`, `api.md:286`).

## Attempt budget

At most **4 requests** for one frozen attempt between resumes: the first PUT,
resends, head reads, revision reads and confirming reads alike. The next
request stalls instead, as does a 401. The attempt stays frozen, since a send
may still land. A resume (a user command, re-authentication or a back-off,
all the scheduler's or slice 0f's) resets the count and reads the head first;
so does a crash.
The model's budget is small to reach Stalled; production picks its own.

## Local pre-checks

Refuse these before freezing, with the error shown on the save. No code yet.

| Check | Limit | Server |
|---|---|---|
| Node ID | UUID version 7, RFC 9562 variant | `nodes.sls:96-105`, `api.md:149` |
| Title | At most 1,000 characters | `nodes.sls:77-79`, `nodes.sls:330`, `api.md:153` |
| Body | At most 1,048,576 bytes of UTF-8 | `nodes.sls:69-71`, `nodes.sls:335-342`, `api.md:154` |
| Whole request | At most 2,097,152 bytes of JSON | `nodes.sls:73-75`, `api.md:1079`, `api.md:1105-1107` |
| U+0000 | Not in the title or the body | `nodes.sls:240-245`, `nodes.sls:331`, `nodes.sls:336`, `api.md:161` |
| Content type | 1 to 255 of U+0020-U+007E, with a `/` | `nodes.sls:214`, `nodes.sls:247-257`, `api.md:155` |
| Props | At most 4,096 bytes of the client's own canonical text, for kinds whose form it knows | `props.sls:23-28`, `props.sls:47-50`, `api.md:504` |
| Tag count | At most 50, counted as sent | `tags.sls:52-55`, `api.md:742` |
| Tag length | At most 256 characters as sent; 64 once stored | `tags.sls:56-64`, `api.md:735` |

The cap is on the server's stored text (`props.sls:23-28`), which the client
cannot compute for a Contact; there the server's 413 is the check. The stored
tag length and the fixed lists of refused characters, U+FE0F among them
(`chars.sls:88`, `api.md:748-750`), need the server's folding: slice 0g.

## Executable verification

Run `python3 -B .plans/check-note-upload.py`. The [model](check-note-upload.py)
keeps a pure client apart from a server that judges as the pin does and
records which request created each revision. It drops, reorders and fails
requests freely, and a crash can return the client to its state before its
last request went out. It prints:

- Every peer action, refusal and fault, depth 5: **92,592 states, 252,638
  transitions**. The oracle agreed with every recovery decision: 3,158 adopt,
  8,944 rebase, 12,396 merging, 9,074 review, 6,670 handoff, 1,257 dead.
- Two peer actions, depth 5: **65,688 states, 179,316 transitions**; 1,038
  adopt, 7,203 rebase, 10,384 merging, 9,231 review, 8,800 handoff, 526 dead.
- Three peer actions, depth 4: **36,754 states, 87,120 transitions**; 165
  adopt, 3,504 rebase, 7,187 merging, 4,993 review, 7,509 handoff, 15 dead.
- Mid-flight, two peer actions and every fault, depth 4: **113,926 states,
  333,270 transitions**; 3,986 adopt, 6,274 rebase, 15,433 merging, 10,504
  review, 8,386 handoff, 3,119 dead.
- Recovery reaches clean, refused, review, handoff or dead from every explored
  state within 32 steps. Attempt budget 4 requests between resumes; at most 2
  requests on the wire. The run takes about 80 seconds in the container.

**Bounds.** Local saves: prose `A`, `B` and the original, and stand-ins for
an oversized body (413) and a replace naming another kind (409); title
`Mine` and back; tags cleared, `Work Space`, a name the client cannot fold
(`Server Future`), an emoji with U+FE0F (400), and the property dropped.
Peer actions: the same edit, another edit, tag writes (`office`, and the
client's own `work-space` and cleared), title writes (`Theirs`, and the
client's own `Mine`), a revert, a restore of revision 7, trash, move, purge,
a bulk tag rename. Answers to every request: 401, 503, a 500 not applied, a
504 (applied for a PUT); to a PUT also 200, 412, 400, 404, 409 and 413. The
runs with two and three peer actions have no faults and no refused saves.
The mid-flight run starts from seven traces that leave the client probing,
confirming, waiting on a write that landed, checking after an applied 504,
one request from its budget, and probing with tags it cannot prove or has
omitted; there faults, 401, stalls, crashes, purges and trashes between the
reads are explored.

**Ghosts.** The checks read the model's own record of the wire and the
world, never the client's fields: the requests sent, the writes the server
applied, the requests counted since a freeze, resume or crash, the write
tokens no "not applied" answer has settled while deliverable, whether a
restart has happened since, and whether a 404 was delivered.

**Safety, on every transition:** saves survive; the frozen attempt never
changes; the base is in the server's history, never moves back and is never
trashed; no PUT expects a trashed revision; between resumes no attempt makes
more than 4 requests, counted on the wire, and a resume resets the count; a
faulted read is sent again as the same read, never a PUT; only a 401 stalls
for authentication; a restart or crash marks a frozen attempt unresolved;
outside Waiting, the client's unresolved record equals the ghost's; a
refusal is recorded only from its answer and never for an applied request,
unless the node was purged; Refused holds only while the latest save is the
refused request; a dead ID gets no request and stays dead; apply writes the
oracle's merge (from both candidates, when there are two), takes the head and
keeps an omitted tags property omitted; clean means the server agrees when no
peer wrote, and never for a dead ID; and in clean, no PUT on the wire can
still land.

**Precision, on every recovery decision (V2).** The oracle is ground truth,
not content: the model's server records which request created each revision.
The true base is the revision our request created, else revision `e`. One
exception, because no client can tell them apart, and only while the ghost
says a send may be unresolved: a kept copy at exactly `e+1` whose sent fields
equal the attempt, and whose omitted tags equal revision `e`'s, may be taken
as ours; then the merge from either base is accepted. Adopt and rebase must
leave the latest save equal to an accepted merge; merging must record an
accepted base and its merge, and change the file; review only when that
base's merge conflicts. With a candidate, the base must be `e`, the true base
must be `e` or the candidate, any action must be one both give, and the
unprovable review only when they disagree. Hand off only for a state or
parent change. Probe only while the ghost says a send may be unresolved, only
from a head read, and only when the head does not settle the attempt. A
revision 404 decides nothing until a head read confirms the node. **The
oracle finds no wrong merge and no needless review at these bounds.**

The review's traces are named regression cases in
[check-tag-nodes.py](check-tag-nodes.py) (`OutgoingTests`). They assert what
the server and the file end with and what was sent. Mutants of this model run
against the whole suite: [mutation record](tag-model-mutations.md),
169 mutants: 168 killed, 1 survived.

## Open

- **O3, re-keying:** a 404 retires the request and records the dead ID. What
  happens to the Note and its links is slice 0h's.
- **Handoff** goes to slice 0d (state, move) and slice 0h (incoming apply).
  An archived head hands off too, though the server writes archived nodes;
  0d may treat archived as the same lifecycle.
- **Props and the content type** are not modelled: a Note's `at`, and a
  peer's change of content type, which this machine would overwrite. Slice
  0e defines both.
- **Unverifiable tags** still review when the remote changed the node, even
  if it did not touch tags (T1, slice 0g). An unchanged remote no longer
  reviews.
- **Authentication** (what resumes after a 401) is slice 0f's.
