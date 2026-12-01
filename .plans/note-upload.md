# One Note upload

Status: **proposed**. Slice 0c of [M0](m0.md), revised after four reviews
and rebuilt in round 5 around the server's request ID: closes the
[review's](reviews/2026-11-29/README.md) B2, B3, O1, V2 and T5 in design and
model.

Edits to an existing Note's prose, tags and title. The model starts from a
local file and a server node that agree at revision 7 with tag `work`: with
the tags property in the file, without it, and with the Note under a parent
folder. Creation has [its own machine](note-create.md). Moves, lifecycle
commands and Task commands are slice 0d's operation queue; this machine only
hands off to it.

**Two kinds of server fact.** Facts cited by file and line hold at Techo
`main` `eec26de`: paths are in the Techo repository (`docs/api.md`,
`src/techo/*.sls`; `circuit` is the `vendor/circuit` submodule at
`a39346c`). The request ID is the server's **planned slice 10**, not built
and not at `eec26de`: its facts are cited from the plan,
`techo/.plans/2026-11-30-slice-10-request-id.md` (2026-11-30), by section.
Where the plan's text and its later reviews and rulings differ, the later
ones are used.

## The request ID, as the client uses it

From the plan's "The contract" and "What a client may rely on", with ruling
K7:

- **One ID per frozen request.** `Techo-Request-Id`, a lower-case UUID, on
  the PUT. It is written to disk with the request before the first send. A
  new freeze, for new content or a retry after a refusal, takes a new ID
  (rule 8). The same ID is only ever sent with the same request.
- **Replayed, not repeated.** In the job, before the node is read, so
  before 404, 412 and every 409: an ID already on a change this request
  would have made (same node, `update`, the change's revision is
  `If-Match + 1`) changes nothing. The answer is 200, `Techo-Replayed: true`,
  and the feed's item: `revision`, the revision that request made, and
  `node`, the node as it is now without its body, or `null` once purged. An
  ID on another change is a 409 `request_id_reused`. The body is not judged.
- **A refusal stores nothing.** The ID stays free (rule 2).
- **The echo.** Every answer of a route that takes the header echoes it,
  refusals and 412 included, when the request carried a good one (K7). An
  answer without it comes from a server older than the slice, which ignored
  the header.
- **Final answers.** An answer that applied, or a replay, is true on any
  server. A refusal is final only with the echo (N5): a 412, and a 404 for a
  node the client has seen (it holds a revision of it from a read, an echoed
  answer or a feed item), no answer without the echo, a 404 included (L2).
  Every other refusal says only "not at that moment". A 404 to a plain read
  of a node we held still means the node is gone, but says nothing of
  whether our request landed.
- **`409 request_id_reused`** is final for that ID and the client's own
  fault: the node stops, with the error recorded. The client never causes
  one, since each freeze takes a new ID.

## State diagram

The primary path, on a server that echoes the ID:

```mermaid
stateDiagram-v2
    direction TB
    state "Awaiting response" as Waiting
    state "Reading our write" as Fetching
    state "Reading the head" as Checking
    state Compare <<choice>>
    state Decide <<choice>>
    [*] --> Clean
    Clean --> Compare: Save
    Pending --> Compare: Save
    Refused --> Compare: Save that differs from the refused request
    Refused --> Waiting: Retry, with a new ID
    Compare --> Clean: Latest save equals base
    Compare --> Pending: Latest save differs
    Pending --> Waiting: Freeze with a new ID, send PUT with If-Match e
    Waiting --> Waiting: 503, 500, 504, timeout, restart or crash, the same request again
    Waiting --> Compare: 200, base is the answer
    Waiting --> Compare: Replay at the head, base is our write
    Waiting --> Fetching: Replay, the head moved on
    Waiting --> Checking: 412, base e
    Waiting --> Refused: 400, 409, 413, latest save is the request
    Waiting --> Compare: 400, 409, 413, latest save differs
    Waiting --> Dead: 404, or a replay of a purged node
    Fetching --> Fetching: 503, 500, 504, timeout or restart, read again
    Fetching --> Checking: Our write as stored is the base
    Fetching --> Dead: 404, purged
    Checking --> Checking: 503, 500, 504, timeout or restart, read again
    Checking --> Decide: The head
    Checking --> Dead: 404, purged
    Decide --> Handoff: State or parent changed
    Decide --> Compare: Merge equals latest save, rebase on the head
    Decide --> Merging: Merge changes the file
    Decide --> Review: A merge conflict
    Merging --> Compare: Apply, base is the head
    Merging --> Review: Apply meets a conflict
    Waiting --> Stalled: Budget spent, or 401
    Fetching --> Stalled: Budget spent, or 401
    Checking --> Stalled: Budget spent, or 401
    Stalled --> Waiting: Resume, the same request
    Stalled --> Fetching: Resume, the same read
    Stalled --> Checking: Resume, the same read
    Waiting --> Stopped: 409 request_id_reused, the client's fault
    Dead --> Dead: Save, nothing sent
```

`e` is the frozen request's expected revision, `r` the revision a replay
names. Compare and Decide are choices, not states. Review, Handoff, Refused,
Dead and Stopped are where this machine stops; Refused resumes on a save that
differs or a retry; Dead waits for re-keying (slice 0h). A callback whose
token was retired changes nothing. Without the echo, Checking decides
differently: see [A server without the echo](#a-server-without-the-echo).

## Durable state

SQLite holds per node: the agreed base `(revision, prose, tags, title,
state, parent)`; the latest save; the tag acknowledgment (raw set and
canonical set); at most one frozen request **with its request ID**, written
before the first send, and its request count; whether a send of it **may
have landed** (used only without the echo); the refused request and the last
refusal; a dead ID; and, for a recovery, its outcome (landed at `r`, or
never) and the head. Merging, Review and Handoff are records: they keep the
request, the head and the **true base**. A replace keeps no given-up IDs:
no copy of a refused replace can land ([below](#refusals)).

## Transitions

| State and event | Effect | Next |
|---|---|---|
| Clean, pending, refused; save | Record it. A save that differs from the refused request in any sent field frees the node. | Clean, pending or refused |
| Pending, dispatch | Freeze prose, title, raw tags and `e` with a new ID; clear the last refusal; send `PUT` with `If-Match: e`. | Waiting |
| Refused, retry | A user command: freeze a new request, with a new ID, from the latest save. | Waiting |
| Waiting, 200 | Trust it: the base is the answer. Retire the request. | Clean or pending |
| Waiting, 503, 500, 504 | Send the same request again, with the same ID. A 500 or 504 may have landed: the resend is replayed if so. | Waiting |
| Any open state, timeout, restart or crash | Restart from the last durable state; a frozen request may have landed. Send the same request or read again. | The same |
| Waiting, replay, node at `r` | Our write is the head: adopt the node shown, with the prose we sent. | Clean or pending |
| Waiting, replay, node past `r` | Our write landed at `r` and someone wrote after it. Read `GET /v1/nodes/{id}/revisions/{r}`. | Fetching |
| Waiting, replay, node `null` | Our write landed; the node was purged since. | Dead |
| Waiting, 412 | Final: this request did not land and no copy of it ever can. The base is `e`; read the head. | Checking |
| Waiting, 400, 409, 413 | Record the refusal; retire the request. | Refused if the latest save is the request; else clean or pending |
| Waiting, 404 | The node is gone: the ID is dead. It says nothing of whether our write landed (L2). Retire the request. | Dead |
| Waiting, 409 `request_id_reused` | The client's fault: stop, recording the error. Never met: each freeze takes a new ID. | Stopped |
| Fetching, the copy | Our write as stored is the base: prose, title, stored tags; state and parent are `e`'s, which a replace keeps. | Checking |
| Fetching or checking, 404 | A content write always keeps its copy, so either 404 is a purge. | Dead |
| Any read, 503, 500, 504 | Nothing learned. Send the same read again; never a PUT. | The same |
| Any request, 401 | Not applied. Keep the request; record why. | Stalled |
| Checking, the head | Decide on the true base: our write, or `e`. | Decide |
| Dead, save | Keep the save. Nothing is sent; the node is never clean or pending. | Dead |
| Decide, state or parent changed | Hand on the true base, the head, the request and the latest save. Never PUT. | Handoff |
| Decide | Merge the true base, the latest save and the head. A conflict reviews. A merge equal to the latest save rebases: the head becomes the base, the save stays pending. Otherwise record the true base, the head and the merge. | Clean, pending, merging or review |
| Merging, apply | Merge again the recorded true base, the latest save and the head; write it into the file, keeping an omitted tags property omitted; the head becomes the base. A save since Decide is merged in; a conflict reviews. | Clean, pending or review |
| Stalled, resume | Reset the count; send again what was out. | Waiting, fetching or checking |

## The true merge base (B2)

The server says it. A replay names the revision our write made, `r`; a 412
says our write never landed, so the base is `e`. No content is compared and
no copy is guessed at.

**Reading our write.** When the head has moved past `r`, the client reads
`/revisions/{r}` for our write as stored. This is a choice: the prose and
title are what we sent, but the tags are the server's folding, which the
client cannot always predict (`Server Future`). Reading the copy gives the
exact stored tags, so the merge needs no "unprovable" case, and the tag
acknowledgment for the raw tags we sent is set from it. A content write
always keeps a copy (`api.md:240-243`), so a 404 there means purged
(`node-routes.sls:846-851`). When the replay's node is at `r`, nothing is
read: the node shown is what our request made, and its body is ours (the
plan, "A replay's answer").

The merge takes prose and tags by [`tag_model.reconcile`](tag_model.py) and
the title as one value: changed on one side wins, changed differently on both
reviews. A remote unchanged from the base merges to the latest save. Merging,
Review and Handoff carry the true base, so the apply step and whoever
resolves a review merge from it.

## A server without the echo

An answer to a PUT that carries no echo comes from a server that ignored the
header: it has no replay, and its 412 promises nothing. The client keeps the
request ID on every request, and judges each answer by its echo. For such
answers it keeps only:

- **"May have landed"**: a send with no answer, a 500, a 504, or any
  restart. A new freeze clears it.
- **A 200** is trusted as today: that copy applied now.
- **A 412** reads the head, then:
  - every send was answered "not applied": the base is `e`; merge as normal;
  - a send may have landed, the latest save is still the request, and the
    head equals the request on every sent field, provably, with the base's
    state and parent: adopt the head;
  - anything else: **Review**, reason `unresolved`, carrying `e` and the
    head. No merge, no probe.

The adopt needs the latest save to still be the request: then the file and
the head hold the same content, and the merge from either possible base is
that content. With a newer save it is not: a peer's write of the same text
from `e` makes the true merge a conflict. "Provably" is as on the
[agreement](#agreement) list: tags the client cannot fold never agree.

There is no "head at `e`, send again" case: after a lost answer the client
sends the same request again rather than reading, and it reads only after a
412, when the head is past `e`.

Never a wrong merge; needless reviews are accepted here, and the model
counts them.

## Answers

The key comes first (`api.md:1102-1103`). The body is judged before the job;
in the job come 404, 412, the state, the kind, then the props
(`node-routes.sls:76-108`). A refusal in the job rolls it back
(`node-routes.sls:119-122`). Slice 10 puts the request ID's lookup before
404 (the plan, "What the server does with it").

| Answer | Codes | What it proves | Client | Server |
|---|---|---|---|---|
| 200 | | Applied, at `e+1` | Trust; base is the answer | `node-routes.sls:546-552` |
| 200, replayed | | Our write landed at `r` (slice 10) | Adopt, or read `r` and the head | the plan, "A replay's answer" |
| 400 | `invalid_request`, `invalid_json` | Not applied: judged before the job, or in it after 404, 412, `wrong_state` and `kind_fixed` for props only another kind takes | Refused | `node-routes.sls:89-105`, `node-routes.sls:522-525`, `api.md:1084-1098` |
| 413 | `payload_too_large`, `props_too_large` | Not applied: before the job, or `props_too_large` in it after the same four | Refused | `node-routes.sls:89-105`, `node-routes.sls:522-525`, `api.md:1079-1080` |
| 404 | `not_found` | Not applied: purged, or never this account's | Dead: nothing more is sent (O3) | `nodes.sls:425`, `node-routes.sls:165-167`, `api.md:294-295` |
| 409 | `wrong_state`, `kind_fixed`, `status_fixed` | Not applied; the revision matched | Refused | `nodes.sls:639`, `node-routes.sls:103-105`, `api.md:286-289`, `api.md:608-611` |
| 409 | `request_id_reused` | The ID is on another change (slice 10) | Stop, recording the error: the client's fault, never met | the plan, "What the server does with it" |
| 412 | `precondition_failed` | With the echo: did not land and never will. Without: this send only | Read the head | `nodes.sls:432`, `api.md:169-172`; the plan, rule 4 |
| 401 | `unauthorized` | Not applied: the key is judged first | Stall; resume sends the same request | `node-routes.sls:78`, `node-routes.sls:101-102`, `api.md:1102-1103` |
| 503 | `unavailable` | Not applied: the database refused before the job ran, or the worker's queue was full or it stopped before the job ran | Send the same request again | `transaction.sls:137-145`, `doorway.sls:594-629`, `app.sls:70-72`; circuit `src/circuit/worker/machine.sls:271-288`, `414-431`, `src/circuit/worker/shell.sls:655-677` |
| 500 | `internal` | Maybe applied: the answer is built after the commit | Send the same request again | `app.sls:72`, `auth.sls:181-182`, `auth.sls:287`, `node-routes.sls:66-67`, `transaction.sls:159` |
| 504 | `timeout` | Maybe applied: a running write is never interrupted | Send the same request again | `app.sls:23-26`, `app.sls:73`, `doorway.sls:29-30`, `api.md:1108` |

The ID commits with the write, so after a 500, a 504 or no answer the resend
is replayed if the first copy landed (the plan, rule 1). A read that answers
503, 500 or 504 taught nothing and is read again. The client never relies on
the echo of a 401, 503, 500 or 504; the model gives them none.

### Refusals

The refused request is never sent again. A new freeze, with a new ID, needs
a save that differs from the refused request in a sent field (prose, title
or tags as a set), or an explicit retry. So a save of `a`, then `b`, then `a`
again sends `a` again: that save is a retry. Retry is needed because a 409
`wrong_state` can become acceptable with no local change. When the latest
save already differs at the refusal, the node goes straight to Compare. In
the model, the client's 409 comes from a stand-in save the server refuses
as `kind_fixed`; the server answers `wrong_state`, judged first, for a
replace of a trashed node at its If-Match, which the client never sends,
because the base is never trashed.

**Why a refused replace keeps no given-up ID.** A refusal is final for a
replace, though the contract calls it "not at that moment", because every
upload refusal is judged on the node at revision `e` alone, or is a purge.
400 and 413 depend only on the request's content and the node's kind, which
never changes, so every copy is refused alike. 409 `wrong_state`,
`kind_fixed` and `status_fixed` are judged after the revision check
(`node-routes.sls:102-105`), so the node is at `e` in that state; leaving it
(untrash, a Task command) takes a revision (`api.md:158`), after which every
copy is a 412. A 404 is a purge, which is final. No replace meets
`invalid_parent`: a replace never carries a parent, and the parent is judged
only for a create or a move (`nodes.sls:860-862`, `api.md:152`). Slice 10
does not change this: its lookup finds nothing for a refused ID (rule 2),
and the job runs as before. So the smallest sound rule is to drop a refused
replace's ID at once; the model holds the client to it (S2: "never lands").
So rule 9, which settles given-up IDs before any merge, has nothing to settle
for a replace. Were a replace refusal ever to become acceptable with no new
revision, rule 9's form for a replace would apply instead: keep the ID, and
settle it by a lookup made after a head read above its `If-Match`. Creation
is different: `invalid_parent` depends on another node (see
[the create machine](note-create.md)).

**A dead ID.** A 404 to a replace or to a read of a node we held means it was
purged (`api.md:294-295`): every later request to the ID is a 404. A replay
whose node is `null` says the same. The node goes to Dead: nothing more is
sent, whatever is saved; it is never clean or pending, and waits for
re-keying (slice 0h).

## Agreement

- **A 200 is trusted** without comparing. Its tags, props and state are the
  server's own forms.
- **A replay is trusted.** The node shown carries the server's forms; its
  body is ours.
- **Without the echo, a head is compared on the fields sent:** prose and
  title always; tags when sent, the preview of the raw set equal to the
  server's set. Omitted tags are the base's: the server keeps them
  (`api.md:210-211`). Tags the client cannot fold never agree.
- **Tags are sets.** Raw lists compare as sets too, so reordering or
  repeating a name is not an edit and sends nothing (T5,
  `tag_model.same_raw`).

## Lifecycle and parent (O1)

A version is `(revision, prose, tags, title, state, parent)`. A head is
adopted or merged only when its state and parent equal the base's. Otherwise
the machine first learns the true base, so the handoff carries it with the
head, the request and the latest save. Both machines decide in one order:
state and parent first (hand off), then the merge. A trashed node is never a
base, and no PUT goes to one (`nodes.sls:639`, `api.md:286`).

## Attempt budget

At most **4 requests** for one frozen request between resumes: the first
PUT, resends, reads of our write and head reads alike. The next request
stalls instead, as does a 401. The request stays frozen, since a send may
still land. A resume (a user command, re-authentication or a back-off, all
the scheduler's or slice 0f's) resets the count and sends again what was
out. The model's budget is small to reach Stalled; production picks its own.

## Local pre-checks

Refuse these before freezing, with the error shown on the save. No code yet.

| Check | Limit | Server |
|---|---|---|
| Node ID | UUID version 7, RFC 9562 variant | `nodes.sls:96-105`, `api.md:149` |
| Request ID | A lower-case UUID, one per frozen request | the plan, "The header" |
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
(`chars.sls:88`, `api.md:748-750`), need the server's folding: slice 0g. A
replay needs a request that passes the checks before the job (the plan, rule
3): the frozen request already passed them once.

## Executable verification

Run `python3 -B .plans/check-note-upload.py`. The [model](check-note-upload.py)
keeps a pure client apart from a server that judges as the pin does, with
slice 10's request ID when the seed says so, and that records which request
made each revision. It drops, reorders and fails requests freely, holds
several copies of one request on the wire, and a crash can return the
client to its state before its last request went out. It prints:

| Run | Depth | Explored |
|---|---|---|
| With the ID, every peer action, refusal and fault | 5 | 92,204 states, 252,382 transitions |
| Without the ID, every peer action, refusal and fault | 5 | 92,204 states, 252,382 transitions |
| With the ID, two peer actions | 5 | 65,699 states, 179,310 transitions |
| Without the ID, two peer actions | 5 | 65,699 states, 179,310 transitions |
| With the ID, three peer actions | 4 | 36,754 states, 87,120 transitions |
| Without the ID, three peer actions | 4 | 36,754 states, 87,120 transitions |
| Mid-flight, two peer actions and every fault | 4 | 94,799 states, 288,042 transitions |

All checks passed in every run, and recovery reached clean, refused, review,
handoff or dead from every explored state within 32 steps. Attempt budget 4
requests between resumes; at most 2 requests on the wire. The two server
kinds give the same number of worlds: they differ in what each answer
carries, not in how many there are. The run takes about two and a half
minutes in the container. **Reviews by reason**, as printed:

| Run | With the ID | Without it |
|---|---|---|
| Every peer action, refusal and fault | 3,680 prose, 737 title, 3,544 normalization | 2,954 prose, 602 title, 2,847 normalization, 1,734 unresolved, 9,361 unresolved and needless |
| Two peer actions | 3,870 prose, 1,193 title, 3,965 normalization | 3,600 prose, 1,106 title, 3,602 normalization, 822 unresolved, 3,430 unresolved and needless |
| Three peer actions | 2,238 prose, 726 title, 2,005 normalization | 2,229 prose, 723 title, 1,989 normalization, 28 unresolved, 235 unresolved and needless |
| Mid-flight | 3,509 prose, 385 title, 1,963 normalization | 5,820 unresolved, 6,930 unresolved and needless |

"Needless" means the merge from the true base would not have conflicted.
With the ID no review is `unresolved`, and every decision is the oracle's:
in the first run, 27,121 applied, 3,332 replayed, 8,623 rebase, 11,697
merging, 6,304 handoff; without it, 25,310 applied, 613 adopted by the
fallback, 6,674 rebase, 8,247 merging, 4,744 handoff.

**Bounds.** Two servers: one that keeps slice 10's contract, one older that
ignores the header. Local saves: prose `A`, `B` and the original, and
stand-ins for an oversized body (413) and a replace naming another kind
(409); title `Mine` and back; tags cleared, `Work Space`, a name the client
cannot fold (`Server Future`), an emoji with U+FE0F (400), and the property
dropped. Peer actions: the same edit, another edit, tag writes (`office`,
and the client's own `work-space` and cleared), title writes (`Theirs`, and
the client's own `Mine`), a revert, a restore of revision 7, trash, move,
purge, a bulk tag rename. A peer purges only a trashed node, at its revision
plus one (`docs/api.md:271`): a purge of an active node is a trash then a
purge, two revisions. Answers to every request: 401, 503, a 500 not
applied, a 504 (applied for a PUT); to a PUT also 200, a replay, 412, 400,
404, 409 and 413. The runs with two and three peer actions have no faults
and no refused saves. The mid-flight run starts from seven traces: a resend
of a write that landed under a later head, reading our write, checking after
a final 412, one request from its budget, omitted tags, and, without the
ID, checking after a lost answer and a resend of tags it cannot fold. Depths
are cut to keep the run near two minutes; seeds and actions are not.

**Ghosts.** The checks read the model's own record of the wire and the
world, never the client's fields: the writes the server applied and the
request ID of each, the requests sent under each ID, the IDs the client has
concluded will never land, the revisions whose content reached the client,
the requests counted since a freeze, resume or crash, the write tokens no
"not applied" answer has settled while deliverable, whether a restart has
happened since, and whether a purge was answered.

**Slice 10's properties**, named as in the server's plan ("The protocol,
modelled and verified"), on every transition:

| | Property | The variant watched failing it |
|---|---|---|
| S1 | At most once: no request changes the server twice; an ID is kept on the change it made. | V6, the ID on the wrong change |
| S2 | A final belief is true: "landed at `r`" names the ID's change; an ID believed never to land never does. | V1, the lookup after the precondition; V6, the ID on no change |
| S3 | No blind write: every write of ours that applies names a base whose content reached the client. | A request naming `e+1` |
| S5 | The echo is the promise: a refusal or a 412 is a final belief only with the echo; an applied answer or a replay is true on any server (N5). | V2, a 412 trusted without the echo; an unechoed 404 taken as "never landed" |
| Rule 2 | A refusal stores nothing. | (create) V4, a refusal remembered |

S4 is the create machine's. And ours: an ID is never sent with two different
requests; with the echo, a review is only a merge conflict (prose, title,
or the tag merge's own normalization and cap); without it, never a wrong
merge. V3 (the echo only where an ID was kept) fails the second.

**Safety, on every transition:** saves survive; the frozen request never
changes; the base is in the server's history, never moves back and is never
trashed; no PUT expects a trashed revision; between resumes no request makes
more than 4 requests, counted on the wire, and a resume resets the count; a
faulted read is sent again as the same read, never a PUT; only a 401 stalls
for authentication; a restart or crash marks a frozen request as possibly
landed, and while reading or stalled the client's record equals the
ghost's; a refusal is recorded only from its answer and never for an applied
request, unless the node was purged; Refused holds only while the latest
save is the refused request; a dead ID gets no request and stays dead; apply
writes the oracle's merge, takes the head and keeps an omitted tags
property omitted; clean means the server agrees when no peer wrote, and
never for a dead ID; and in clean, no PUT on the wire can still land.

**Precision, on every recovery decision (V2 of the 2026-11-29 review).** The
oracle is ground truth: the model's server records which request made each
revision. The true base is the revision this request made, else `e`. With
the echo the client must match it exactly, with no exception: a replay's
base is our write, our copy is the true base, and adopt, rebase, merging,
review and handoff each equal what the merge from the true base gives.
Without the echo, a review `unresolved` is allowed while a send may have
landed, and an adopt must still equal the merge from the true base.
**The oracle finds no wrong merge at these bounds, and with the echo no
needless review.**

The server half is also held to the Techo server's own traces (its slice
10 model, whose server steps are the server's pure functions):
[check-request-traces.py](check-request-traces.py) replays them and compares
each answer, lookup, end node and the request ID on each change; for it the
upload model's server also answers the lookup, which its client never asks.

The traces that broke earlier rounds are named regression cases in
[check-tag-nodes.py](check-tag-nodes.py) (`OutgoingTests`), each also run on
a server without the ID. They assert what the server and the file end with
and what was sent. Mutants of this model run against the whole suite:
[mutation record](tag-model-mutations.md), 185 mutants: 184 killed, 1 survived.

## Open

- **The request ID is planned, not built.** The client's pin moves when
  slice 10 lands; until then the fallback is what runs.
- **The echo on faults.** Whether a 401, 503, 500 or 504 carries the echo is
  not said; the client does not need it, and the model gives them none.
- **A restore from a backup** undoes a "final" answer (the plan, rule 7). The
  feed's `410` tells the client; what it then does is the lineage ask's.
- **O3, re-keying:** a 404 retires the request and records the dead ID. What
  happens to the Note and its links is slice 0h's.
- **Handoff** goes to slice 0d (state, move) and slice 0h (incoming apply).
  An archived head hands off too, though the server writes archived nodes;
  0d may treat archived as the same lifecycle.
- **Props and the content type** are not modelled: a Note's `at`, and a
  peer's change of content type, which this machine would overwrite. Slice
  0e defines both.
- **Unverifiable tags** still review when a merge needs them and the remote
  changed the node (T1, slice 0g). After our own write the stored copy
  settles them.
- **Authentication** (what resumes after a 401) is slice 0f's.
