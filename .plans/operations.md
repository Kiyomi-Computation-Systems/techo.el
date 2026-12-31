# The operation queue

Status: **proposed**. Slice 0d of [M0](m0.md): closes the
[review's](reviews/2026-11-29/README.md) B1, D9 and T3, the outgoing half of
D6 and the dispatch half of T4, in design and model.

Everything Emacs sends to Techo goes through one queue per node: a create, a
content replace, a move, a Task command, archive and trash and their
reverses, a purge, a folder's move-children, a link or an unlink. A bulk tag
rename or removal is one entry for the whole account. The replace is [the
upload](note-upload.md) and the create is [the create
machine](note-create.md). This document reuses their rules and does not
redesign them. It adds the order: which step goes next, what it waits for,
and what a node's queue does after a 412.

**The contract, and this build.** The server's guide, `docs/api.md`, is the
only contract; it is cited by section. Slice 10, the request ID, is at the
pin, `4e3b902` in `server_pin.py` (moved from `eec26de` to `453cf48` in
slice 0g, to `6c2d7a1` in M1r1, to `748a236` on 2026-12-06, to
`4b829a3` on 2026-12-13, to `fc17c17` on 2026-12-14, to `aab486a`
on 2026-12-15, to `c2e63f0` on 2026-12-16, to `da5e736` on
2026-12-17, to `3a37dba` on 2026-12-18, to `d05caf1` on
2026-12-19, to `99b1b40` on 2026-12-22, to `4891289` on
2026-12-23, to `913a884` on 2026-12-25, to `99c8f03` on
2026-12-26, and to `4e3b902` on 2026-12-27), so
the guide's "Request IDs" section is contract. A fact read from the
server's source, its tests
or its traces is **what this build does**, not a promise. It is cited by file
and line at the pin, labelled "this build", and the client must be correct
whichever way a server behaves ([where the guide is
silent](#this-build-where-the-guide-is-silent)). The server traces the model
is held to were generated at `f0122af`; no source changed between it and
the pin, only the guide and the server's tests.

## What it closes

- **B1.** A Note filed into a new local Project is created after the
  Project. It never waits while the Project can be created: the Project's
  create is a step like any other, and the child's create waits on it
  ([dependencies](#dependencies-across-nodes-e)).
- **D9.** Promotion records that the Note's next content step waits until
  the Task's create is applied. A refused Task create leaves the Note unsent.
- **T3.** A bulk rename waits for the node steps queued before it. It owes
  one more call for any write of ours with the old name that lands where a
  call could have missed it.
- **D6, outgoing half.** Edges follow their properties: `TECHO_MENTIONS`,
  `TECHO_RELATED` and `TECHO_BLOCKS`, in the contract since M3d0;
  production from M3d3 and M3d4 (today it refuses `TECHO_RELATED` and
  `TECHO_BLOCKS`, and `TECHO_MENTIONS` is local text). The model still
  has `mentions` follow our own writes ([G](#links-g)). Where each lives
  in Org is 0e's.
- **T4, dispatch half.** Where a bulk command sits in the queue and what it
  waits for. Its machine is 0g's.

## The steps (A)

| Step | Route | Precondition | Request ID | An applied answer makes the base | Copy at `/revisions/{r}` | Refused with |
|---|---|---|---|---|---|---|
| create | `PUT /v1/nodes/{id}` | `If-None-Match: *` | takes it | the answer, revision 1 | yes | 409 `invalid_parent`; 400, 413 |
| replace | `PUT /v1/nodes/{id}` | `If-Match` | takes it | the answer: content, tags, title | yes | 409 `wrong_state`, `kind_fixed`, `status_fixed`; 400, 413 |
| move | `POST …/move` | `If-Match` | takes it | the answer's revision and parent; prose the base's | no | 409 `wrong_state`, `invalid_parent`, `would_loop` |
| Task command | `POST …/done`, `wontdo`, `reopen` | `If-Match` | takes it | the answer's revision, `status` and `closed`; prose the base's | yes | 409 `wrong_state`, `not_a_task`, `wrong_status` |
| lifecycle | `POST …/archive`, `unarchive`, `trash`, `untrash` | `If-Match` | takes it | the answer's revision and state | no | 409 `wrong_state` |
| purge | `DELETE /v1/nodes/{id}` | `If-Match` | takes it | none: Purged | no | 409 `wrong_state`, `has_children` (a folder purge's sends its loop back) |
| move-children | `POST …/move-children` | the folder's `If-Match` | refuses it | none: each child moved gets a revision | no | 409 `invalid_parent`, `would_loop` |
| link | `PUT …/links/{type}/{target}` | none | takes it | the edge present | not a revision | 409 `wrong_state`; 404 |
| unlink | `DELETE …/links/{type}/{target}` | none | takes it | the edge absent | not a revision | none: a 404 means absent |
| tag rename or removal | `POST /v1/tags/rename`, `…/remove` | none | refuses it | none: each carrier gets a revision | no | 400 |

The routes are the guide's "Putting a node away", "Folders", "Links", "A
Task" and "Rename or remove a tag". The guide judges every write in one
order: 404, then 412, then `wrong_state`, then `kind_fixed`, then the props
("What can go wrong with a node"). A link already there is a 200, trash or
not ("Links"). move-children answers `{"moved", "left"}`; once `moved` is 0,
what is left is trashed or of a kind the new parent cannot hold ("Deleting a
folder"). The order of checks within a route is this build's, and the client
does not depend on it ([below](#this-build-where-the-guide-is-silent)).

## One step machine (B)

Every step that takes a request ID is an instance of 0c's machine. These
rules are the same for every class:

- Frozen with a new ID, written before its first send. Sent again the same,
  with the same ID, after a fault, a
  timeout or a crash. The server replays a copy whose ID is on the change it
  made.
- An echoed 412 is final: it did not land and never
  will.
- A refusal gives its ID up, whatever was answered (D1). No given-up ID
  outlives a base advance (D2). The give-up rule (the guide's "Giving a
  request up") settles every ID given up at the base before a Decide.
- An applied answer or a replay, for the frozen request or a given-up one,
  is taken whenever it arrives (E1 to E5).
- A review `settled` is re-checked, never resolved without one (H1). A
  refused step is never sent on its own (H2).
- Dead, Stalled and the attempt budget are 0c's.

What differs between classes is a parameter:

| Answer | create | replace | move | Task command | lifecycle | purge |
|---|---|---|---|---|---|---|
| applied | 201: the base | 200: the base | 200: the base | 200: the base, our prose | 200: the base | 204: Purged |
| replay at `r` | adopt, with our body | adopt, with our body | adopt | adopt | adopt | node `null`: Purged |
| replay past `r` | read revision 1, then the head | read `/revisions/{r}`, then the head | compute the base moved, at `e+1`; read the head | read `/revisions/{r}`, then the head | compute the base's new state, at `e+1`; read the head | node `null`: Purged |
| echoed 412 | the give-up rule's lookups; none found: review `identity` | read the head, Decide | read the head, Decide | read the head, Decide | read the head, Decide | read the head, Decide |
| 404 | none | Dead | Dead | Dead | Dead | Purged |
| 409 | Refused, ID given up | Refused | Refused | Refused | Refused | Refused |

A move and a lifecycle command keep no copy (the guide, "`GET
/v1/nodes/{id}/revisions`": "The numbers can skip"). Reading
`/revisions/{r}` for one answers 404, which 0c reads as a purge. So their
true base is computed locally: the old base with the command's own effect,
at `e+1`. A Task command keeps a copy, and its `closed` is the server's, so
the copy is read. A purge's 204, a replay of a purged node, and an echoed
404 to a DELETE (the guide, "What you may rely on", 3) all end in
**Purged**. Purged is an end of our own making, distinct from Dead: nothing
is re-keyed.

### Creates by kind

Project, Journal, Task and Contact are instances of [the
create](note-create.md): one machine, with these parameters.

| Kind | Its parent may be | Props at create | Local pre-checks |
|---|---|---|---|
| Note | a Project or a Journal | `at` | note-create.md's list |
| Project | a Project | none | the same, and a parent that holds it |
| Journal | a Project | none | the same |
| Task | a Project | `status`; `closed` for DONE or WONTDO; `deadline`, `scheduled`. A finished Task is sent with its `closed` | the same, and `status` one of the three words |
| Contact | a Project | JSContact | the same; the props size cannot be computed, so the server's 413 is the check |

A Journal holds Notes only ("Folders"). A Task made finished keeps its
`status`, and its `closed` when given, else the time it was made ("A Task").
The model makes a Task DONE at its create.

## The queue (C)

Each node has an ordered list of the steps the user asked for, and one more:
the **content slot**. The slot exists whenever the latest save differs from
the projected content: the frozen replace's body while one is out, else the
base's. It takes its place in the queue when the difference first appears,
and leaves when the difference is gone. It freezes the latest save at its
dispatch, as 0c's upload does. One step of a node is frozen at a time. Its
`If-Match` is the base's revision, which is the previous answer's.

- **Pre-checks at the command.** A step invalid in the projected state (the
  base, then the frozen step, then the queue) is refused when the user gives
  it, not queued. That covers a move after a queued trash, a Task command on
  a node that is no Task or whose status forbids it, a move that makes a loop
  in the projected tree, a parent that cannot hold the child's kind, a
  self-link, anything after a queued purge, and a purge of a node another
  node's step depends on (a create or a move into it, a move-children aimed
  at it): the same rule cancel uses ([review 0d-1, T2](#what-the-model-showed)).
- **Held.** A replace, a move, a move-children, a Task command, an archive or
  a trash on a trashed base is held: shown, not sent, not refused. Nothing but
  untrash and purge is ever sent to a trashed base. **An untrash passes a held
  step**, so the untrash that releases it can be sent ([finding
  2](#what-the-model-showed)); **a purge passes one only on a node with no
  move-children step of its own ahead of it**, so it never skips its own loop
  (review 0d-1, T1).
- **No coalescing** in M0, but one: a create that never left, then a cancel,
  drops both.
- **A refused step blocks its own node** until the user retries or cancels
  it. Nothing refused goes out on its own (H2). Cancelling a refused step
  drops it with the rest of its compound ([cancel](#cancel-f)). The one
  refusal that does not block is a folder purge's DELETE refused
  `has_children` ([below](#dependencies-across-nodes-e)). In the shell
  (M3e4) a plain purge's DELETE refused `has_children`, which no row of
  the queue table takes, rests refused by the shell's hand, its ID given
  up, for retry and cancel; since M3e5 `techo-purge` on a folder runs
  the compound, and its DELETE so refused is the review `has_children`.

## The rebase (D)

After a final 412, or wherever 0c reads the head and would Decide, the
node's queue is rebased onto the head, field by field. This replaces 0c's
Handoff for state and parent.

- **Content** (prose, title, tags): 0c's merge, unchanged.
- **Each scalar a step targets** (the state, the parent, a Task's status):
  the base is the true base's value, local is the value after the node's
  steps on that field, and remote is the head's.
  - Remote equals base: the steps stay.
  - Remote equals local: the steps are done already, and are dropped.
  - Otherwise: a review, its reason `state`, `parent` or `status`.
  - With no step on the field, the head's value is taken.
- An adopted trashed state holds the node's other steps (C). An archived head
  is taken, and writes go on: an archived node takes them ("Putting a node
  away").
- The head is gone: Dead, as in 0c. But when a purge of ours was queued, the
  node is **Purged**, since that purge's effect is reached.
- **Where the shell differs (M3e4):** the rebase keeps a purge whenever the
  head is still trashed, whatever its content, so it could delete a peer's
  edit made in between (an untrash, an edit, a trash). In the shell a
  purge's wish lives only while the stored base is trashed and holds what
  the person was asked of, all but its state; anything else drops it,
  nothing deleted and the person told, wherever the base moves, a `412`'s
  read and a feed write alike
  ([one-note.md](one-note.md#trash-untrash-and-purge-in-the-shell-m3e4)).
  The model and the core are unchanged.
- **Where the shell differs (M3e8a):** an edit of a node whose stored base
  is archived adds an `unarchive` after its replace, which lives on that
  edit; a lifecycle step answered `200` with the node in another state, and
  a `400` to one, rest refused by hand
  ([one-note.md](one-note.md#the-small-rules-m3e8a)).
- **Where the shell differs (M3e7):** an archive wished on a node whose
  create is not answered waits on the create's record (`:life`), not as
  a step behind the create in the queue. It is handed over with the
  answer and goes then, after any `PUT` and Task command. A wish not sent
  that the heading's move back undoes is cleared, not run as a pair of
  steps ([one-note.md](one-note.md#archive-in-the-shell-m3e7)).

The base
then
becomes the
head. The
give-up
rule
settled
every ID
given up at
the old
base first.

## Dependencies across nodes (E)

A dependency is a condition on another node's base, checked at dispatch. It
is never a link between steps.

| Step | Waits until |
|---|---|
| a create with a parent P, a move to P | P's create is answered, P is not trashed in its base, and no trash of ours for P is queued or out ([finding 4](#what-the-model-showed)) |
| a link or an unlink | both ends' creates are answered. A new link is held while an end is trashed in its base |
| the source Note's next content step, in a promotion | the Task's create is applied. Promotion's finalisation records this, in the transaction that queues both |
| a folder's move-children | the folder's own parent, where the children go, is ready, as for a move |
| a trash of a folder P | no create, move or move-children of ours into P is out ([finding 4](#what-the-model-showed)) |

A step whose condition is unmet **waits**, naming the node it waits on. It
blocks the node's later steps, with one exception: a move waiting on its new
parent lets later replaces and Task commands of the same node pass it.
Nothing else passes a waiting step.

**A folder purge** is one compound on the folder, and relies only on the
guide: if the folder is trashed, untrash it first; then call move-children
to the folder's own parent until an answer says `moved` 0; then trash it;
then DELETE it. The guide says a trashed folder's children "can be moved
out", not that move-children runs on one, so the client never sends it to a
trashed folder. `left` above 0 when `moved` is 0 is a review `has_children`:
what is left is trashed, or of a kind the new parent cannot hold ("Deleting
a folder"). An answer names no child, and a lost answer cannot be replayed,
since move-children takes no request ID. So **whatever a call answers, the
queue re-checks each child it holds under the folder** ([finding
3](#what-the-model-showed)): reads and the one Decide, which takes the
child's new parent and revision. The DELETE goes only after `moved` 0 and
`left` 0. A child that arrives after the loop makes it a 409 `has_children`:
its ID is given up (D1), and **the loop goes back ahead of the DELETE**,
untrash first, within the attempt budget; past it, the DELETE rests Refused.
A purge is refused at the command while any step of ours depends on the
folder (C), so a child of ours never arrives that way.

- **Where the shell differs (M3e5):** the compound's phase is the
  record's (`:life-folder`): the queue-table record at rest keeps no
  step, so each phase's step is handed to the table at its turn, the
  move-children call as the table's `folder-purge` command's first
  step, the untrash, trash and DELETE as their own commands. Its DELETE
  refused `has_children` is not looped by itself: it rests in the review
  `has_children` by the shell's hand, its ID given up, and the person's
  resolve sends the loop again, untrash first (D11). The review's cancel
  is the shell's too, as the model has no cancel there; it drops the
  rest of the compound, and nothing untrashes or trashes the folder (F).
  The re-check is a read of each child by the feed, its writes not held:
  a child with an edit not sent meets a 412 at its next write and reads
  the head then. The wish lives only on what its question was asked of,
  in the state and at the revision its own steps left the folder
  (M3e4's rule, and the revision): any write elsewhere drops the rest,
  a state changed and changed back among them, where the core keeps a
  purge while the head is trashed. A move-children answer carries no echo: a
  4xx is taken as Techo's word when it names a code, anything else sent
  again. The table has no row for a 412 or a 404 to the call, nor the
  core a rule for a 400: the shell takes each by hand, the record never
  left out. A 412 reads the folder's head, as a move's does, and the
  base a 200 to that read gives drops the wish; a 404 is never Purged,
  for a server without the route answers so too: the compound rests
  refused and the folder is read, whose 404 marks it gone; a 400, or
  any other answer the table stops on, rests refused. A stalled call
  may be cancelled: it carries no ID. A purge
  whose folder's own parent is not ready is refused at the command, for
  its call would wait for ever ([one-note.md](one-note.md#a-folders-purge-in-the-shell-m3e5)).
  The model and the core are unchanged.

A node that is Refused, in Review, Stalled or Dead blocks only the nodes
whose steps wait on it. A child of a parent in review waits, naming the
parent (J). **When a node others wait on is lost** (Purged, Dead, watched,
or dropped by a cancel), each node whose step waits on it becomes
**orphaned**: a review the user resolves by cancelling the step or pointing
it elsewhere; and each edge with that end is moot. Waiting on a lost node is
never an end ([review 0d-1, T2](#what-the-model-showed)). Cancelling a create
that is queued or being sent is refused while another node's step depends on
it, unless the user cancels those first; cancelling one in review orphans
them.

## Cancel (F)

| A create that is | On cancel |
|---|---|
| never sent: no copy of any ID ever left | dropped; nothing is owed |
| frozen, with a copy maybe out | it runs to its answer, and a `trash` is queued behind it (owner decision 2: removal trashes; purge is its own command) |
| refused, or holding given-up IDs with nothing frozen | a **watch** keeps the given-up IDs. A late 201, a lookup's found, or the feed (0h, [incoming.md](incoming.md#our-own-writes-in-the-feed)) makes the node known, and the trash follows. `unknown_request` is never final here: no successor's evidence came first. The guide, "Giving a request up": "An ID you gave up and replaced with nothing is settled by no merge." |
| in an `identity` review, not settled | dropped: the give-up rule has run, and the node under our ID is not ours |
| in an `unresolved` review, not settled | a **watch**, keeping the frozen and given-up IDs: a copy of ours may have made it ([review 0d-1, T3](#what-the-model-showed)). No model makes such a review now ([I](#the-re-check-i-and-a-child-waiting-on-a-review-j)) |
| in a review `settled`, or any other | ours: the review ends as it would (the queue's re-check for `settled`), and the trash follows |

Cancelling a create in review orphans the nodes that depend on it.

**A refused step that is no create**, cancelled, is dropped with the rest of
its compound; its given-up ID leaves the node 0c's Unsettled, until the next
write's give-up rule, a late answer or the feed settles it, and a late
landing becomes the base. A cancelled folder purge drops its remaining loop,
trash and DELETE, and nothing untrashes or trashes the folder on its own: it
stays as the compound left it, active if the loop had begun with its
children moved to its parent, or trashed if the trash was answered, and the
user sees it there. **An orphaned step**, cancelled, is dropped.

## Links (G)

Owner decision 8. There is an **edge record** per source, type and target.
It holds what is desired (present, absent, or no opinion), what was
acknowledged, at most one frozen request, and the ID of every PUT and DELETE
sent for the edge, kept for 0h ([incoming.md](incoming.md#applying-a-node)).

- **`mentions` intents**, in the model, are born when a content write of
  ours becomes the base, in the same transaction. From a create: every
  `id:` link in its body. From a replace: the difference from the
  previous base. A head taken from another client gives none. An edge
  Emacs never saw in a body has no opinion and is left alone. This source
  is superseded: see the note below.
- **`related` and `blocks`** live in Org properties, the person's lists,
  which a link made elsewhere never changes. Their intents are born at
  the save, from the difference from the sets of the last save whose
  steps were taken (a save refused locally is not it), never from the
  server's edges; pinned by a spec in M3d3 where the agreed value and
  the last save differ.
- A link step has no `If-Match` and is not in the revision chain. It waits
  for condition E. A PUT answered 201 or 200 means present; a DELETE answered
  204 or 404 means absent. A 409 `wrong_state` holds the step until either
  end's base state changes, or the user retries. A PUT's 404 means an end is
  gone, and the edge is moot. A link's 404 is never final about our request
  (the guide, "What you may rely on", 3).
- The opposite request for an edge is frozen only once the current one is
  answered.

**The limit.** The server keeps an ID only on a change: a PUT answered 200,
or a DELETE answered 404, keeps none (the guide, "What you may rely on", 4). So
a late copy of an earlier request can undo a later one, and the client
cannot prevent it. The edge record's IDs let the feed (0h, [incoming.md](incoming.md#applying-a-node)) tell our late
copy from another client's edge. The model reaches this end; its check
accepts it only when the edge's last change carries one of the record's
earlier IDs.

**The model and production** (the owner, 2026-12-16; M3d0). A body's
`id:` links make no link (the guide, "A link written in a body"). The
model's source for `mentions`, the body's `id:` links (its content token,
check (h)'s last clause, the links exploration), is superseded by
`TECHO_MENTIONS`, whose intents are born at the save as `related`'s are
([body-contract.md](body-contract.md#links-and-the-parent)). The model is
left as it is. Its edge record, when a link may go, the freeze and the
answers are otherwise what production ports (M3d3: `techo-queue.el`,
"Edges"; where it differs is in
[one-note.md](one-note.md#edges-pure-m3d3) and, for retry, cancel,
the refusal and the budget,
[the shell's section](one-note.md#link-steps-in-the-shell-m3d4)).

## Bulk tag commands (H)

T3. The machine itself is 0g's. A rename or a removal is one entry for the
account, and these entries are serialised. Each refuses the request-ID
header and takes no `If-Match` ("Rename or remove a tag").

- Its loop starts once the node steps queued before it that can move have
  been answered. It does not wait for a blocked step: refused, in review,
  waiting or stalled. Steps queued after the command do not wait for it.
- A **carrier** is any request of ours, frozen before the loop finished,
  whose raw tags hold the old name. **A carrier's applied answer that
  arrives while a call of the loop is out, or after the loop finished, owes
  one more call: the final sweep.** That covers an answer live, replayed or
  late, a given-up ID's, and a lookup's found. "While a call is out" is
  [finding 1](#what-the-model-showed).
- A given-up carrier whose copy lands with its answer lost is learnt only
  from the give-up rule, a lookup or the feed (0h,
  [incoming.md](incoming.md#applying-a-node)). The sweep is owed then.
- A step queued before the command but frozen after its loop finished, such
  as a refused create retried later, carries whatever the local save holds.
  Rewriting local saves for a rename is 0g's.

## The re-check (I) and a child waiting on a review (J)

0c left open who issues the re-check of a review `settled`. The queue does,
as the node's next dispatch, before any other step of that node: reads, then
the one Decide. It needs no person, and a `settled` review is never shown as
a human review.

**A known difference from 0c's machines.** Create and upload make no
`unresolved` or `settled` review now: every request carries the ID and the
server always echoes, so a review is final and a late answer is no news to
it. The queue's model keeps a review's learning from a late answer and the
re-check; only the reviews run's three hand-made seeds, each a review
`unresolved`, reach them. A child waiting on a parent in review waits visibly, naming
the parent. The person's resolution of the parent releases it; the parent's
cancel orphans it (E).

## A queue entry's states

```mermaid
stateDiagram-v2
    direction TB
    state "In 0c's machine" as Frozen
    [*] --> Queued: the user's command, or the content slot
    Queued --> Waiting: a condition on another node unmet (E)
    Waiting --> Queued: the other node's base meets it
    Queued --> Held: the base is trashed
    Held --> Queued: an untrash answered
    Queued --> Frozen: dispatch, with a new ID
    Frozen --> Done: applied, or a replay
    Frozen --> Queued: a final 412, the steps kept (D)
    Frozen --> Done: a final 412, the steps done already (D)
    Frozen --> Review: a final 412, the field changed on both sides (D)
    Frozen --> Refused: 409, its ID given up
    Refused --> Queued: retry, with a new ID
    Refused --> Done: a late applied answer for its ID
    Refused --> [*]: cancel
    Waiting --> Review: the node waited on is lost: orphaned
    Review --> Queued: the person's resolution, or the queue's re-check of settled
    Review --> [*]: cancel
    Done --> [*]
```

| State | What the user sees |
|---|---|
| queued | it goes when its node's earlier steps are done |
| waiting on X | the node it waits on; that node's own state says why. Never a node that is lost: then the step is orphaned |
| held | the base is trashed |
| frozen | in 0c's machine: out, reading, asking, or stalled |
| refused | the error; retry or cancel |
| review | `state`, `parent`, `status`, `prose`, `identity`, `has_children` or `orphaned`. `settled` is never shown: the queue re-checks it |
| done | its effect is in the base |

A node ends **Purged** (by our purge), **Dead** (purged elsewhere),
**Watch** (a cancelled create with given-up IDs), or Stopped
(`request_id_reused`, which the client never causes). A Dead node the
person re-keys or keeps here only stays Dead, marked so: **re-keyed** to
a new node, or **kept** ([below](#re-key-and-keep-local-m3e0)).

## Re-key and keep-local (M3e0)

Decided by the owner on 2026-12-23 (D1 to D4;
[incoming.md](incoming.md#purged-with-unsent-edits-re-key-or-keep-local)
holds the local side). Two of the person's events take a Dead node O:

- **`rekey O N`** makes N as a `make` would: from O's latest save, its
  kind and its parent (in the model, its base's; in the shell, the
  file's `TECHO_PARENT`), refused at the command where a make is (O2). N's
  create is any create: it waits on its parent by E, and under a lost
  parent it is orphaned, never sent. O stays Dead, marked re-keyed to N,
  with its record and request IDs. A Task's status comes from the base
  (`status0`), as its parent does: a `done` queued when O died went with
  its queue, so a Task finished here is re-keyed open. A create in the
  shell takes its status from the file's keyword (M3c4), which the model
  does not hold. The shell's re-key follows the file, as a create does
  (decided for M3e1, `techo-sync-rekey-value`): N is made from the
  latest save, so a Task finished here stays done. Since M3e2 it is
  read from the file as written, which holds that save, or, after a
  kill, from the file as it is then
  ([one-note.md](one-note.md#re-key-and-keep-local-in-the-shell-m3e2)).
- **`keep O`** leaves O Dead, marked kept. It sends nothing, and a
  re-key stays possible.
- **A save on a Dead node** is taken as the latest save and queues
  nothing, before the choice or after keep-local, as the shell's upload
  table takes it; a re-key carries it. Once O is re-keyed, saves are N's.
  Since M3e3 the queue table has the row too, one row, `(dead save
  ((not base-mark-stale)) dead (set-save))`, which takes both keys, with
  and without `took-landing`, and the core takes it as the model does:
  M3e0 left the first key to the upload table whole
  (`QUEUE_UPLOAD_SAVE`, gone). No shell step gives the queue a save, so
  the row costs production nothing.
- **Offered, in the model, on Dead alone**, on a node the client knew
  (it has a base), not re-keyed already. Never on a node gone only by a
  `404` it did not take as its end (a late copy's, or a link's, whose
  edge is moot), nor on one our own purge ended. The model's server
  answers every `404` `not_found`; a bare one is the shell's to tell
  (M3e1). The model's Dead also comes from a recovery read's `404`: the
  0c models take it straight to Dead, standing for a read tombstone then
  the feed's purge row ([note-upload.md](note-upload.md)). D4 does not
  offer on a read's `404` alone, so the shell's twin must not copy "Dead
  is offered" for that path. It does not (M3e1,
  `techo-sync-rekey-offer`): Dead is offered only with
  `:write-not-found`, a write's echoed `not_found`, which the shell sets
  since M3e2; a bare `404` is never one, as an answer without the echo
  is a fault. The shell adds a clause the model has no need of: it
  offers only while the record holds something the server never took
  (incoming.md's rule), so a clean node purged goes to its local trash
  as before.
- **D4's feed clause is not modelled.** D4 also offers on the feed's
  null item, the common path in production: the Note is then idle with
  a slot, held, or with a `PUT` out, not Dead. M3e1 and M3e2 offer at
  `:purged` whatever O's upload state; M3e2 retires O's slot and any
  request out at the choice, and passes over every answer for it after,
its writes', its reads', a move's, a link's and a feed read's; no write
is sent for O, offered, kept or re-keyed, an owed request or a retry
among it, and once chosen no read either. In the model "nothing is sent for O" holds
  because `gone()` cleared the queue.
- **What names O stays lost (D2(a)).** O stays Dead, so a child waiting
  on it stays orphaned and an edge to it moot. Nothing moves to N.
- **Not modelled:** the feed's purge row (above); O back after a restore
  (two nodes, nothing lost); the local intent and its recovery, which are
  the local boundary's (M3e1's table by what the drawer shows, ERT and
  the trash kill trip).

**Four named specs** (`Rekey` in
[check-operations-specs.py](check-operations-specs.py)), each failed by
mutants named with it: N's create carries O's latest save and lands once,
whatever is lost or resent; nothing is sent for O after either event, a
save after keep-local is taken and N carries it, and an edge naming O
stays moot; a re-key's create under a lost parent is orphaned, never
sent; a re-key is not offered on a node that is not Dead. One
exploration, re-key's, below. Its check (k), nothing sent for a node kept
or re-keyed, kills `kept-save-is-sent` (a save on a kept node revives
it): (l) watches only the two events, and the save comes after
keep-local. Its end check (m) is the person's last save of O, as the
script gave it, not the record's field the code reads; it kills
`dead-save-not-written`.

**Not tabled (D3).** The trace export passes over both events
(`QUEUE_UNTABLED` in [machine_traces.py](machine_traces.py)); the steps
before and after them are exported as any, and replay through the core.
Since M3e3 the export walks the re-key exploration too, and the model
has no untabled run (its `UNTABLED`, and the export's
`QUEUE_UNTABLED_GAPS` with its check, are gone: with no run left to
walk, the check could fail on nothing). M3e0 found that its save racing
a peer's purge, under a loss, a crash and slow links, met nine keys of
the queue machine no tabled run met: four a late answer to a Dead record
that had taken a landing; two a `404` or a purged replay to a record in
`read`; two a stalled replace's `404` or purged replay; and a save on a
Dead record that had taken a landing. They are the queue's, not the
re-key's, and each is taken now: the queue table went from 516 rows to
521. Five are new: two in `read` (a `404` and a purged replay that
change nothing) and three in `dead` (the save, and two replays split by
the closure). Eight rows already there changed guard: five `not-found` rows (in
`idle`, three in `out`, in `stalled`) now refuse keys with
`took-landing` they took before, for `not-found` now has keys that hold
it; three rows (`stalled not-found`, `stalled replayed`, and `out
not-found` not live; two of them among the five) now take `copy-step`
keys they refused, and `dead
applied` and `dead precondition-failed` take `took-landing` keys: their
next states and effects are the same. None of the changed guards is
reachable by a Note today: its move record holds no `:landing-taken` at
rest, out or stalled (a read is handed to the upload and the record put
back at rest), and the answer to a stalled request, or to one not out,
is never delivered: one request is on the wire at a time, closed at its
timeout. A new run meets the same keys from
the production side, a Task command racing a peer's edit, trash and
purge (below): eight of the nine, all but the save, for a `done`, which
keeps a copy as a replace does. Production cannot reach them
today: one request is on the wire at a time, each answered once and
closed at its timeout, and a move's or a Task command's `read` is
handed to the upload in the same event. If one were met, the core takes
it as the model does.

## This build, where the guide is silent

Seven things this design first read from the build's source, where the
guide said nothing. **The guide at `f0122af` now says six of them**; each
point below ends with what is contract now. Point 1's full order is still
only what this build does. The client was made correct whichever way a
server does each, and stays so: nothing here leans on the new sentences. The model's server follows the build, which the traces
hold; `Server.quirks` makes it behave the other way, and the specs in
`Silent` and three explorations run the client against that server.

1. **The order of a move's checks:** this build answers 404, 412,
   `wrong_state`, then the new parent: missing, trashed, loop, kind, too deep
   (`nodes.sls:757-776`, `nodes.sls:879-905`). The guide gives 404, 412,
   `wrong_state` first ("What can go wrong with a node") and "too deep before
   a loop", not the rest. *Either way:* any 409 to a move is Refused with its
   ID given up, whatever its code; the client reads no code. Run against a
   server that judges a loop first, in the loop exploration.
   *Now in the guide, in part:* "`would_loop` is answered only when the new
   parent is there and not in the trash". The rest of the order is this
   build's.
2. **A link PUT to an end that does not exist** is a 404 before any 409 in
   this build (`links.sls:149-164`); the guide says a link already there is a
   200 "trash or not", but not where the 404 falls. *Either way:* a PUT's 404
   makes the edge moot, its 409 holds it, its 200 or 201 makes it present;
   each is a named end and nothing is sent again on its own. Run against a
   server that judges a trashed end first, in the links exploration.
   *Now in the guide:* "A `404` comes before any `409`: when either end is
   no node of yours."
3. **move-children on a trashed folder** runs in this build
   (`nodes.sls:642`). The guide says only that a trashed folder's children
   "can be moved out". *Either way:* the client never sends move-children to
   a trashed folder: a folder purge untrashes first, and every transition
   checks that nothing but untrash and purge goes to a trashed base. Run
   against a server that refuses it, in the waits exploration, whose states
   are the build's: the client never reaches where the two differ.
   *Now in the guide:* "`move-children` takes a trashed folder".
4. **A Task command's order:** `wrong_state`, then `not_a_task`, then
   `wrong_status` (`tasks.sls:99-123`). *Either way:* the client sends no
   command to a trashed base, and refuses at the command one whose status
   forbids it; any 409 it does meet is Refused.
   *Now in the guide:* a node in the trash takes none, "whatever its kind or
   status".
5. **A link's replay names the source's revision** when the link was made,
   as the traces show; the guide says only "the revision your request made".
   *Either way:* the client never reads a link replay's `revision`: a replay
   is present or absent by its request's own op.
   *Now in the guide:* "For a link it is the source's revision when the link
   was made or removed".
6. **An echoed 404 to a DELETE** of a node seen: the guide's "What you may
   rely on", 3, makes a 404 "on a node's own routes" final; whether a DELETE
   is one of them it does not say. *Either way:* the client ends Purged, since
   the purge's effect is reached, final or not.
   *Now in the guide:* "a `404` on a node's own routes, its `DELETE`
   included".
7. **move-children to a trashed or missing target** is `invalid_parent` in
   this build (`node-routes.sls:928-946`); the guide says only that the
   target cannot be the folder or anything inside it. *Either way:* the loop
   waits until its target is ready, as a move does, and any 409 it meets is
   Refused; cancelled, the rest of the folder purge goes with it.
   *Now in the guide:* a target "that is missing, in the trash, or that
   holds no children" is `invalid_parent`.

## What the model showed

Four of the decided rules were unsound as first worded. Each repair stays
within the rule's intent, and each trace is a named spec.

1. **H: a sweep owed only after the loop finished misses a race.** X, a
   create carrying `old`, is refused `invalid_parent` while its parent is
   trashed, with a second copy still out. The loop does not wait for the
   refused step. Its last call runs. The parent is untrashed and X's copy
   lands. X's 201 arrives while the call's answer is still on its way, so the
   loop has not finished. The call's answer (`left` 0) then ends the loop,
   and X keeps `old`. Trace: `user make X`, `user rename old`, `peer trash
   Q`, `dispatch X create`, `recover X`, `serve X1` (409), `peer untrash Q`,
   `deliver X1 409`, `dispatch rename`, `serve rename`, `serve X1` (201),
   `deliver X1 201`, `deliver rename`. The repair: a carrier's answer owes
   the sweep while a call is out as well.
2. **C: a held step blocks the untrash that releases it.** N's replace meets
   a peer's trash, and the rebase takes the trashed head: the replace is
   held. The user's untrash is queued behind it and is never sent. The
   repair: an untrash, one of the two writes a trashed base takes, passes a
   held step; a purge passes one only with no move-children of its own ahead
   of it (review 0d-1, T1, below).
3. **E: re-checking a folder's children only when the loop ends with
   `left` 0 leaves stale bases.** A loop that ends in a `has_children`
   review, after a call moved C1, never re-checks C1. A call whose answer is
   lost moves C1 unseen. The repair: whatever a move-children call answers,
   re-check each child held under the folder.
4. **E: "not trashed in its base" lets a child race our own trash of its
   parent.** With no peer at all: the user trashes G, then makes T in G. G's
   trash goes out while G's base is still active, so T's create goes too;
   the server applies the trash first and refuses T `invalid_parent`. Trace:
   `user trash G`, `user make T`, `dispatch G trash`, `dispatch T create`.
   Judging G's projected state is not enough: with an untrash queued behind
   the trash, the projected state is active, and the window is still there.
   The repair has two halves: a parent is ready only while no trash of ours
   for it is queued or out; and a trash of a folder waits while a create,
   move or move-children of ours into it is out, or the race runs the other
   way.

**Review 0d-1.** A review reproduced three more traces, each now a named
spec that fails on the model before its repair:

- **T1: a DELETE passed a held step and skipped its own loop.** F trashed by
  the user, then saved (held), then purged as a folder: the DELETE passed the
  held save, was refused `has_children`, and the folder was wedged. Repair:
  the folder purge untrashes first (so held steps go in their order before
  the loop), and a purge passes a held step only with no move-children of its
  own ahead of it.
- **T2: a child queued into a folder we then purge waited for ever.** Repair:
  a purge is refused at the command while any step of ours depends on the
  node; and a node waiting on one that becomes Purged, Dead, watched or gone
  is orphaned, which the end check now requires: waiting on a lost node is
  stranded, not an end.
- **T3: cancelling a create in an `unresolved` review dropped a node of ours.**
  Repair: only an `identity` review not settled is dropped; `unresolved` is
  watched with its IDs; `settled` is ours, re-checked, then trashed.

The owner then made the guide the only contract, and the folder purge was
rebuilt on it ([dependencies](#dependencies-across-nodes-e)).

Choices made by hand, not found: a head gone with a purge of ours queued is
Purged, not Dead; an archive, unarchive or trash on a trashed base is held as
well, since the server refuses each; a Task command whose status forbids it
is refused at the command; a folder's move-children waits on its target as a
move does; a create in review may be cancelled with dependants, which
orphans them, while a queued or sending one may not; and a folder purge's
DELETE refused `has_children` runs its loop again at most 4 times (the
attempt budget) before it rests Refused.

## Executable verification

**The production core** (M3a2, M3a3, [techo-queue.el](../techo-queue.el))
is this model's step in Elisp, pure, held to the named traces
([machines.md](machines.md#what-is-outside-the-tables)). Where it
departs from the model, on purpose:

- **A read not given is a stop.** The shell gives the head, the
  copy and the lookups `techo-queue-reads` names; an absent one is
  never read as "unknown" or "gone".
- **A replayed answer's node has no body** (the guide). The core
  takes the prose it sent or the base's, and stops where it holds
  neither.
- **A freeze with no request ID and a lookup with nothing to ask**
  are stops. So is a command missing a datum it reads, and a step
  queued with no counter.
- **A dispatch with a re-check due is the re-check,** the model's
  label for it: nothing is sent.
- **A promotion is two steps,** the Task's `make` then the Note's
  `promote`, where the model has one event.
- **A late `orphaned` is a stop:** the event is taken only by a
  node at rest that still depends on a node lost or cancelled.
- **The model's `precheck` tests `n not in HOLDS[q.kind]`,** a
  node's ID against kind names: always true. The core judges the
  kind alone.
- **A purged landing of a given-up create** keeps the record's kind,
  where the model writes "note".

**The shell's contract** (the docstring of `techo-queue-take`): a
step's record and the records of the events it names in `:others`
commit in one transaction, taken in order on the records as the
step left them; a promotion's two steps are one transaction; an
event raised twice stops the second time; `carrier-marked` is the
shell's to raise. Records are found by ID through an index made
once a step: among 10,000 records with 5,000 waiting on a folder,
a save takes 16 ms byte-compiled (3.1 s before the index).

**Met in M3b1 (2026-12-19):** each of these is now a table row or
a refusal before the table; a save in `watch` is kept and not
sent, and an orphaned create that sent before is watched while it
holds given-up IDs, else dropped. A settled identity review was
not reached by any run: a named spec holds the argument. The
list, as it stood:

**Before any node runs on the queue (M3b), the model must meet**
what the table has no row for, where the core stops today:

- a `save` on a node that is `stalled`, in `look`, in `review` or
  in `watch`;
- a `cancel` in `read`, `look` or `watch`; of a refused step that
  was ever sent; of an orphaned step on a node that has sent; of a
  settled identity review;
- a `command` in `watch`;
- a create in an `orphaned` review that has sent before: its
  cancel keeps it as a cancelled review, and then no cancel,
  resolution or dispatch has a rule: it stays in review for good.

**The seam** (M3a4): `techo-queue-note-view` gives a Note's record
as a queue record, and the shell sends nothing the core holds
ineligible. "As it was" compares the content type and the props
too.
A head the shell cannot rule out as purged must be given as
`purged`, or a create is sent once more and refused before its
review. **For a later exploration:** a late landing while refused,
past the base, has no row and stops.

**A Note's lifecycle step** (M3e3, A1): a wish on the record
(`:life`), the step last in the Note's view, after its content slot,
its move and its Task command, run on the move's queue-table record;
on a trashed base an untrash, or a purge, passes the steps held there,
and nothing passes a move waiting on its parent. Once the feed shows the
node out of the trash, the view's base is active though the stored one is
not, so what was held goes (M3e8a,
[one-note.md](one-note.md#the-small-rules-m3e8a)). A purge is asked for
only from the server's trash. Its request, its answers and its words
are the shell's pure parts
([one-note.md](one-note.md#a-nodes-lifecycle-step-pure-m3e3)); since
M3e4 `techo-trash`, `techo-untrash` and `techo-purge` make the wish and
the shell sends it
([one-note.md](one-note.md#trash-untrash-and-purge-in-the-shell-m3e4)).

Run `python3 -B .plans/check-operations.py` (in `make check-models`), its
named specs `python3 -B .plans/check-operations-specs.py` (in `make test`),
and its mutants `python3 -B .plans/check-operations-mutations.py` (in `make
check-frozen-mutations`). The [model](check-operations.py) keeps a pure client
apart from a server of its own. The server holds nodes (kind, revision,
state, parent, a content token with its `id:` links, tags, a Task's status),
the revisions that keep a copy, the edges, and the request-ID table with its
replay, `request_id_reused` and lookup; it judges in the pin's order. The
client holds, per node, its base, latest save, queue, frozen request and
given-up IDs; an edge record per edge; and a tag command's entry.

Events: the user's commands, in a script's order; peer acts, each at most
once; dispatch; a request served; an answer delivered; a message lost; a
timeout that sends the frozen request again, also while a copy is still out
(a slow link); a crash, which loses every answer on its way; a stall and a
resume. Reads, lookups and re-checks are atomic. Every transition is a
durable step, so a crash between two steps is a crash between events, and a
crash between a send and its record is a send whose copy is still out: both
are explored. From every state reached, a drain (no command, no peer, no
loss) reaches a named end, every step checked. It prints:

| Run | Explored | Drained nodes rest in |
|---|---|---|
| Tree: a Project made locally, a child made in it, a Note moved into it, trashed and untrashed | 527,729 states, 1,825,569 transitions | 559 dead, 3,951 done, 543 refused, 255 waiting |
| Late copy: a move refused while its parent is trashed lands once it is untrashed | 24,517 states, 66,899 transitions | 1,371 done, 159 held, 181 refused, 143 review |
| Waits: steps waiting on a parent not yet made or trashed by the user, steps behind them, and untrash | 77,817 states, 247,720 transitions | 242 done, 6 purged, 20 waiting |
| Depended on: a create and a move into a folder, then the folder purged while they wait, and after | 3,093 states, 9,751 transitions | 53 done, 6 purged |
| Orphans: steps waiting on a parent a peer purges, orphaned, then cancelled | 1,052 states, 2,197 transitions | 16 dead, 53 done, 17 review, 12 waiting |
| Loop: a move into a parent a peer moves under it and trashes | 2,304 states, 5,611 transitions | 283 done, 97 refused |
| Promotion and Task commands: the Note waits for its Task; done, reopen; peer status changes | 287,756 states, 1,004,426 transitions | 1,855 done, 83 refused, 188 review, 103 waiting |
| Folder purge: move-children until moved is 0, trash, DELETE; a child trashed, one arriving late, the folder untrashed | 273,187 states, 905,674 transitions | 1,352 done, 156 purged, 172 review |
| Links: mentions born from our writes, a related edge, the ends made and trashed | 147,864 states, 431,333 transitions | 1,213 done |
| Bulk rename: an offline create carrying the old tag, refused, retried, landing late | 622,790 states, 1,878,139 transitions | 3,102 done, 519 refused |
| Cancel: a create never sent, maybe landed, refused and watched | 1,450 states, 4,107 transitions | 111 done, 22 refused, 11 watch |
| Reviews: a settled review re-checked by the queue; a child waiting on its parent's review | 110 states, 188 transitions | 29 done, 4 refused, 4 waiting |
| Loop, against a server with loop-first | 2,106 states, 5,125 transitions | 271 done, 85 refused |
| Waits, against a server with no-trashed-children | 77,817 states, 247,720 transitions | 242 done, 6 purged, 20 waiting |
| Links, against a server with link-state-first | 145,194 states, 421,028 transitions | 1,205 done |
| Restore: a backup and `techo restore`; a Project made, a Note replaced and moved into it, related to it | 722,709 states, 2,164,701 transitions | 4,151 done, 126 refused, 206 review |
| Restore: a move refused and retried, the give-up rule's read and look across a restore, three peer acts | 588,384 states, 1,629,353 transitions | 16,575 done, 4,245 refused |
| A proxy that strips the mark from the sync's read, or from every answer, across a restore | 1,200 states, 2,992 transitions | 26 done, 19 the sync stalled |
| Restore: a create refused, retried, in the give-up rule's look across a restore, two peer acts | 165,767 states, 435,868 transitions | 2,601 done, 402 refused |
| Restore, the give-up rule across it: a create whose answers are lost | 1,504 states, 3,700 transitions | 75 done |
| Restore, the give-up rule across it: a replace a peer's edit outdates | 8,145 states, 21,384 transitions | 170 done, 36 review |
| Restore, the give-up rule across it: a move a peer's edit outdates | 12,896 states, 34,118 transitions | 452 done |
| Restore, the give-up rule across it: an archive a peer's edit outdates | 12,896 states, 34,118 transitions | 226 done |
| Restore, the give-up rule across it: a Task's done a peer's edit outdates | 12,896 states, 34,118 transitions | 226 done |
| Everywhere: a save and a cancel in every state a moved node meets | 74,547 states, 222,514 transitions | 3,695 done, 248 refused, 302 review |
| Orphan that sent: a create refused, retried, orphaned by a peer's purge, cancelled, then commanded and saved | 13,093 states, 37,200 transitions | 286 dead, 655 done, 210 held, 777 refused, 272 review, 853 waiting, 35 watch |
| Re-key: a Note purged elsewhere with its save unsent, kept here only, saved, then re-keyed; alone or in a Project | 3,626 states, 8,302 transitions | 54 dead, 251 done, 16 held, 108 kept, 62 re-keyed |
| A Task command racing a peer's edit, trash and purge, one loss, one crash, resends | 2,603 states, 6,643 transitions | 85 dead, 78 done, 24 held |

What each run reached, as printed (a count per transition):

| Run | Reached |
|---|---|
| Tree | 843 a late applied answer for a given-up ID taken at rest, 10,172 a replay past its revision: the effect computed, 9,148 dead, 92 rebase: parent adopted from the head, 3,423 rebase: parent steps kept, 4,563 rebase: parent steps satisfied, 300 rebase: state adopted from the head, 22,808 rebase: state steps kept, 33,150 refused invalid_parent, 2,837 stalled |
| Late copy | 212 a given-up ID marked landed while a request is out, 113 a late applied answer for a given-up ID taken at rest, 538 a replay past its revision: the copy read, 383 a replay past its revision: the effect computed, 404 rebase: parent steps kept, 1,210 rebase: state adopted from the head, 1,473 refused invalid_parent, 655 review prose, 532 the give-up rule: a lookup settled a given-up ID |
| Waits | 5,436 purged, 19,605 rebase: parent adopted from the head, 117,630 the queue re-checked a node |
| Depended on | 288 purged, 1,848 rebase: parent adopted from the head, 7,536 the queue re-checked a node |
| Orphans | 9 dead, 14 review orphaned |
| Loop | 90 a given-up ID marked landed while a request is out, 55 a late applied answer for a given-up ID taken at rest, 328 refused invalid_parent, 260 refused would_loop, 80 the give-up rule: a lookup settled a given-up ID |
| Promotion and Task commands | 41 a given-up ID marked landed while a request is out, 34 a late applied answer for a given-up ID taken at rest, 7,241 a replay past its revision: the copy read, 5,482 rebase: status adopted from the head, 36 rebase: status steps kept, 4,575 rebase: status steps satisfied, 528 refused invalid_parent, 6,654 review prose, 4,575 review status, 35 the give-up rule: a lookup settled a given-up ID, 1,231 stalled |
| Folder purge | 1,802 a replay past its revision: the copy read, 1,776 a replay past its revision: the effect computed, 11,025 purged, 112,622 rebase: parent adopted from the head, 57,292 rebase: state adopted from the head, 6,794 review has_children, 7,230 review state, 606 the give-up rule: a lookup settled a given-up ID, 545,496 the queue re-checked a node |
| Links | 34 (h) left to the feed: a late copy of an earlier request of ours undid a later one, 46 (h) left to the feed: a peer changed the edge after our answer, 10,741 an edge held, 654 rebase: state adopted from the head |
| Bulk rename | 50 (g) left to the feed: a given-up carrier landed, its answer lost, 4,114 a given-up ID marked landed while a request is out, 8,142 a late applied answer for a given-up ID taken at rest, 14,040 a replay past its revision: the copy read, 59,424 a tag command owed the final sweep, 27,655 refused invalid_parent, 41,408 the give-up rule: a lookup settled a given-up ID, 2,973 stalled |
| Cancel | 18 a late applied answer for a given-up ID taken at rest, 108 refused invalid_parent, 34 stalled, 35 watch invalid_parent |
| Reviews | 4 a review learnt a late answer: settled, 1 rebase: state adopted from the head, 7 refused invalid_parent, 6 the queue re-checked a node |
| Loop, against a server with loop-first | 90 a given-up ID marked landed while a request is out, 55 a late applied answer for a given-up ID taken at rest, 241 refused invalid_parent, 236 refused would_loop, 80 the give-up rule: a lookup settled a given-up ID |
| Waits, against a server with no-trashed-children | 5,436 purged, 19,605 rebase: parent adopted from the head, 117,630 the queue re-checked a node |
| Links, against a server with link-state-first | 34 (h) left to the feed: a late copy of an earlier request of ours undid a later one, 46 (h) left to the feed: a peer changed the edge after our answer, 11,237 an edge held, 654 rebase: state adopted from the head |
| Restore | 2,691 a replay past its revision: the copy read, 3,218 a replay past its revision: the effect computed, 13,749 after the restore: an edge found, 27,011 after the restore: an edge sent again, 28,537 after the restore: found: the backup held it, 20,158 after the restore: lost to the restore: idle, 8,053 after the restore: lost to the restore: review, 37,393 after the restore: sent again as it was, 39,535 after the restore: the mark showed it, 8,869 an edge moot, 39,610 rebase: parent steps kept, 7,964 refused invalid_parent, 14,533 review prose |
| Restore: a move refused and retried | 1,250 a replay past its revision: the effect computed, 14,733 after the restore: found: the backup held it, 29,296 after the restore: lost to the restore: idle, 77,725 after the restore: sent again as it was, 31,686 after the restore: the mark showed it, 49,338 rebase: parent steps kept, 45,545 refused invalid_parent, 54,141 the give-up rule: a lookup settled a given-up ID |
| A proxy strips the mark | none |
| Restore: a create refused, retried, in the give-up rule's look across a restore, two peer acts | 1,345 a given-up ID marked landed while a request is out, 869 a late applied answer for a given-up ID taken at rest, 6,797 after the restore: found: the backup held it, 1,032 after the restore: lost to the restore: look, 23,664 after the restore: sent again as it was, 11,821 after the restore: the mark showed it, 10,424 refused invalid_parent, 11,716 the give-up rule: a lookup settled a given-up ID |
| Restore, the give-up rule across it: a create whose answers are lost | 54 after the restore: found: the backup held it, 71 after the restore: sent again as it was, 264 after the restore: the mark showed it, 14 stalled |
| Restore, the give-up rule across it: a replace a peer's edit outdates | 231 a replay past its revision: the copy read, 340 after the restore: found: the backup held it, 141 after the restore: lost to the restore: review, 250 after the restore: sent again as it was, 1,430 after the restore: the mark showed it, 234 review prose, 64 stalled |
| Restore, the give-up rule across it: a move a peer's edit outdates | 231 a replay past its revision: the effect computed, 431 after the restore: found: the backup held it, 252 after the restore: lost to the restore: idle, 361 after the restore: sent again as it was, 2,091 after the restore: the mark showed it, 369 rebase: parent steps kept, 91 stalled |
| Restore, the give-up rule across it: an archive a peer's edit outdates | 231 a replay past its revision: the effect computed, 431 after the restore: found: the backup held it, 252 after the restore: lost to the restore: idle, 361 after the restore: sent again as it was, 2,091 after the restore: the mark showed it, 369 rebase: state steps kept, 91 stalled |
| Restore, the give-up rule across it: a Task's done a peer's edit outdates | 231 a replay past its revision: the copy read, 431 after the restore: found: the backup held it, 252 after the restore: lost to the restore: idle, 361 after the restore: sent again as it was, 2,091 after the restore: the mark showed it, 369 rebase: status steps kept, 91 stalled |
| Everywhere | 968 a given-up ID marked landed while a request is out, 256 a late applied answer for a given-up ID taken at rest, 1,759 a replay past its revision: the copy read, 805 a replay past its revision: the effect computed, 850 rebase: parent steps kept, 2,414 refused invalid_parent, 1,889 review prose, 802 stalled, 1,924 the give-up rule: a lookup settled a given-up ID |
| Orphan that sent | 229 a replay past its revision: the copy read, 1,425 dead, 835 rebase: state adopted from the head, 6,352 refused invalid_parent, 1,125 review orphaned, 7 watch orphaned |
| Re-key | 98 a replay past its revision: the copy read, 174 dead, 186 kept here only, 186 re-keyed: the new node's create queued, 54 rebase: state adopted from the head, 48 stalled |
| A Task command racing a peer's edit, trash and purge | 275 a replay past its revision: the copy read, 353 dead, 100 rebase: state adopted from the head, 56 rebase: status steps kept, 47 stalled |

What a restore's sync met, over every restore run (`COVER`, printed by the model; every required cell
reached):

| Phase | Kind of step | Met by a restore's sync (transitions) |
|---|---|---|
| idle | archive | 128 |
| idle | create | 3,502 |
| idle | done | 128 |
| idle | move | 11,646 |
| idle | none | 176,567 (not required) |
| idle | replace | 9,795 |
| look | create | 2,125 |
| look | move | 5,580 |
| out | archive | 2,354 |
| out | create | 18,408 |
| out | done | 2,354 |
| out | move | 56,704 |
| out | replace | 50,150 |
| read | archive | 449 |
| read | create | 2,345 |
| read | done | 449 |
| read | move | 13,313 |
| read | replace | 6,076 |
| refused | create | 2,871 |
| refused | move | 4,350 |
| review | replace | 1,767 (not required) |
| stalled | archive | 66 |
| stalled | create | 12 |
| stalled | done | 66 |
| stalled | move | 66 |
| stalled | replace | 48 |

All checks passed in every run. The twenty-eight run to a fixpoint, with no
depth cut, in about nine minutes in the container; the last two, re-key's
and a Task command's race (M3e3), take under a second each, and since M3e3
every run is the tables' evidence, re-key's two events aside
([above](#re-key-and-keep-local-m3e0)). Three run the client against a
server with a quirk, the other way from this build where the guide is silent
([above](#this-build-where-the-guide-is-silent)). Nine, M1r2's (the restore runs), hold
the restore mark: after a restore each transition is held to the mark's checks
(restore-mark.md, "Verification") and each drained node to a named end with
nothing held or out, not to the one lineage's checks below. Round 3's puts a
proxy that strips the mark (from the sync's read alone, or from every answer)
across a restore: every drain ends at the sync stalled, the node as it was,
nothing settled meanwhile. Round 4's six take the give-up rule's recovery of
every kind of step across a restore, so that the runs find that class of fault
themselves: a create refused (409, its folder trashed), its ID given up, retried
and sent to the give-up rule's look by its retry's `412`, two peer acts, a
resend and a crash; a create whose answers are lost; a replace, a move, an
archive and a Task's done each outdated by a peer's edit, with a loss and a
crash. The first of them, run on the code before round 4, failed by the model's
own check on a path shorter than the review's: a create's recovery sent to
`read` with no base. The model then prints the table below and fails if a
required cell is empty: the phase and kind of step of every record a restore's
sync met, over every restore run (each kind queued, out, stalled and in the
give-up rule's read; a create and a move refused and in the give-up rule's look;
`none` and `review` are not required). What the table shows, and what it does
not (the M1r2 review, round 5): a cell reached means a restore's sync met such a
record and every check held on every step after it; it does not mean each line
of the sync's handling there is needed. The review skipped the hold for a
stalled archive and the runs still passed: the hold is redundant there, since
the stalled request's next copy carries the old mark, is refused `restored`, and
that refusal holds it (as for any base read before the sync). It is kept, so the
hold comes at once rather than after a refused round trip. Forgetting a given-up
landing of the replaced database on a refused or resting record (round 4, S3-3)
is held by a named specification alone, on the sync's own step
(`a_given_up_landing_of_the_replaced_database_is_asked_anew`): no run reaches
that state, which needs a refused record, a late copy landing in the replaced
database, a restore and a retry in one run. No restore run ends a node dead:
none has a purge, and the check says a node is dead only after one (M1r2's first
round ended 65 dead in "restore", a create's copy read in the database the
restore had replaced).

**Checked on every transition.** (a) No request is sent before its
dependency holds, judged at its first send against the client's base (the
other node's create answered, not trashed, no trash of ours for it queued or
out) and the server's real state (that node made). (c) The server's Note is
never stripped while the Task does not exist on the server. (d) Nothing but
untrash and purge is sent to a trashed base, move-children included; no
create once the node is known; one frozen request per node and per edge. (e) No DELETE of a folder before a move-children answer
the client took said `moved` 0 and `left` 0. Every write carries a mark
(rule 2). And 0c's rules: a given-up ID
is never sent again (D1); every given-up ID's `If-Match` is the base's (D2);
a refused step is sent again only after a retry, judged from a ghost of the
refusals (H2); (k) nothing is sent for a node kept or re-keyed; (l) either
is given on a Dead node alone; (m) a re-key makes its new node from the old
one's latest save, kind and parent, and changes the old one only by its mark; a node is never taken as ours unless one of our creates made
it, and never reviewed as not ours when one did (S4); the base is never
ahead of the server, never moves back, and equals what the server kept at
its revision; Dead and Purged only for a node the server deleted. Each
Decide is held to the oracle: its true base is the write of ours that took
`If-Match` to the next revision, else the base; each field's steps are
kept, dropped or reviewed as D says; and the prose with its `id:` links
(the model's `mentions` source, superseded: [G](#links-g)) by three
values: a change on one side is taken, a change on both reviews, and a
review is never needless.

**Checked at every drained end.** (b, j) Every node rests in a named end:
done, held, waiting on a node that is itself blocked (refused, in review,
dead, purged, watched, trashed, or waiting itself), refused, review, dead,
purged or watch; never stranded, and never waiting on a node that is lost
(gone, Purged, Dead or watched): that waiter must have been orphaned. (i) No
review rests `settled`. (e) A child
move-children moved has that revision in its base, and the user's save is in
a write of ours. (f) A cancelled create is gone with no create of ours ever
landing, or watched, or trashed: never active and forgotten. (g) No node
carries the old tag by a write of ours frozen before the loop finished, but
a given-up carrier whose answer was lost, which is the feed's (0h, [incoming.md](incoming.md#applying-a-node)). (h) The
server's edge is the one desired where the client has an opinion, but where
an earlier request's late copy or a peer changed it after our answer (0h, [incoming.md](incoming.md#applying-a-node));
no request of ours touched an edge with no opinion; and a write of ours that
is the base has, for each `id:` link in it, an edge record that wants it
(the model's `mentions` source, superseded: [G](#links-g)).
(j) Where a person
resolves every review, no review is left and the children waiting on them
are released. (m) A re-key's new node that rests done holds the person's
last save of the old one, as the script gave it, made by one create. With no peer act, nothing reviews, is refused or dies, and a
step is held only behind a trash of ours queued before it.

**Bounds.** A request is sent only while fewer than 2 messages are on the
wire; 4 sends of one frozen request between resumes; move-children moves one
child a call and a tag command changes one node a call, so each loops; a
drain ends within 80 steps. The explorations, as `EXPLORATIONS` gives them:
the tree (N exists; P made, C made in P, N moved into P, trashed and
untrashed; two of: P trashed, untrashed, N edited, moved, purged; one loss,
one crash, slow links); the late copy (N moved into P, saved, retried, then
untrashed; up to three of: P trashed, untrashed, N edited, N trashed; one
loss, slow links); the waits, with no peer (N, and F under G holding C; P
made, N moved into P, saved and trashed; G trashed; T made in G and done; F
purged; G untrashed; one loss); depended on, with no peer (G, F under G, N;
C made in F, N moved into F, F purged twice: refused while they wait,
accepted after; one loss); orphans (P, N; P trashed, C made in P, N moved
into P, P untrashed, C and N cancelled; a peer's purge of P; one loss); the
loop (A, P; A moved into P, a retry; up to three of: P moved under A,
trashed, untrashed, moved back; one loss, slow links); promotion
(S promoted into T under Q, T done and reopened, a retry; two of: Q trashed,
untrashed, T done, S edited; one loss, one crash, slow links); the folder
purge (F with C1 and C2, X at the top; F purged, C1 saved, the person
resolving F; two of: C2 trashed, F untrashed, X moved into F; one loss);
links (A exists; B made, A
saved with an `id:` link to B and then without it, B related to A; two of: a
peer's link and unlink of A to B, B trashed and untrashed; one loss, slow
links); the bulk rename (Q and Y with `old`; X made under Q with `old`, the
rename, Y saved with `old`, a retry; Q trashed and untrashed; one loss, one
crash, slow links); cancel (X made under Q, then cancelled; Q trashed and
untrashed; one loss, one crash, slow links); and the reviews (three seeds,
each a review `unresolved` made by hand:
N's replace landed, its 200 late, a peer's edit after it; P's
create landed with C waiting on it, its 201 late or lost; a person
resolves; one peer act, one loss); the loop, the waits and the links
again, against a server that judges a loop first, refuses move-children on a
trashed folder, and judges a link's trashed end first; re-key (O alone
or in P; O saved, kept here only, saved again, re-keyed as N; a peer's trash
and purge of O; one loss, one crash, slow links); and a Task command's race
(T done; a peer's edit, trash and purge of T; one loss, one crash, slow
links). Each runs to a fixpoint, with no depth cut.

**Named specs.** 154 named operations specifications in
[check-operations-specs.py](check-operations-specs.py), each a trace with
every step checked as the explorations check it, in groups: the answer rows
of the tables (A, B), given-up IDs and the give-up rule, the queue (C), the rebase (D),
dependencies with B1 and D9 (E), cancel (F), links (G), tag commands with T3
(H), the re-check with J (I, J), the points where the guide is silent, the
restore mark (M1r2, `RestoreMark`), and re-key and keep-local (M3e0,
`Rekey`).
Each was watched failing: the mutation
runner fails a run in which any named spec is failed by no mutant. The
[mutation record](operations-mutations.md), 149 mutants: 149 killed, 0 survived, lists each mutant's
first failing tests. Each group is failed by the mutants of its own rule:

| Spec group | Failed by mutants of |
|---|---|
| answer rows (A, B) | the answers' (14), the queue's (4), the rebase's, the server's |
| given-up IDs and the give-up rule | the answers' (6: D1, D2, E1, E2, the give-up rule, H3) |
| the queue (C) | the queue's (11), the answers' (3) |
| the rebase (D) | the rebase's (7), the answers' (2) |
| dependencies, B1, D9, review 0d-1's T1 and T2 (E) | the dependencies' (12), the review's (10), the answers' (6), the folder's (4), the queue's (4) |
| cancel, review 0d-1's T3 (F) | cancel's (6), the answers' (5), the review's (3), the re-check's (2) |
| links (G) | the links' (7) |
| tag commands, T3 (H) | the tag commands' (7), the answers' (4) |
| the re-check, J (I, J) | the re-check's (3) |
| where the guide is silent | the answers' (5), the review's (3), the folder's (3), the queue's (3) |
| the restore mark (M1r2) | the mark's (31) |
| re-key and keep-local (M3e0) | the re-key's (11), each named with its spec |

**The server, held to Techo's.** [check-request-traces.py](check-request-traces.py)
drives this model's server through the Techo server's traces of a move, a
link, two nodes, a trash and purge, and a create and replace, from
`depth-move`, `depth-link`, `depth-two-nodes`, `depth-trash-purge` and
`depth-create-replace` and the named ones in `rule-9`, `own` and
`limits`, and slice 11's `depth-restore-link` and `restore-clients`, whole,
restores and every mark included (M1r2): 5,054 traces replayed in all
(5,051 whole; 3 in part, none of them for the mark), with 5,964 end parents
and 2,783 traces' end links compared. It drives the 0c models' servers
through those for creates and replaces, as before. Every answer, lookup,
head read, sync read, merge head, end node, stamped change and mark agrees.
The `v7` wrong server, which compares a link's revision when it judges the
same request, disagrees, as it must. The traces were generated by the
server's `scripts/request-traces.sps` at `f0122af`; its export at
`6c2d7a1` holds the same 21 files byte for byte and six restore files that
show the mark. At `913a884`, as at `4891289`, `99b1b40`, `d05caf1`, `3a37dba`, `da5e736`, `c2e63f0`, `aab486a`, `fc17c17`, `4b829a3` and `748a236` before it, the export's sources are those of
`6c2d7a1` (`git diff`), so the 27 files stand. At the pin, `4e3b902`, the export's script and every library it loads are those of `99c8f03` (`git diff`). At `99c8f03`, the export's reference client takes a node's `409 wrong_state` as final, as the guide now says: `depth-trash-purge.json` differs in the end of five traces, in that client's belief alone (`unknown` to `never`), and is held as exported at the pin; the others are the same byte for byte (exported and compared, 2026-12-26). 26 are held here: not
`upgrade.json`, runs of a build from before the request ID upgraded
mid-trace, a Techo the guide does not describe. `v2`, a server from before
the request ID, is replayed as a wrong server: it must disagree.

**The restore mark** (M1r2, [restore-mark.md](restore-mark.md)). Every
request carries a mark: a write that names a revision its base's, a
create, a link, an unlink and a tag command the mark of the last sync. An
answer of the database a restore replaced settles nothing; another mark
holds every frozen request (it is read again, then looked up: sent again on
the node as it was, `Sent.was`, else rebased as after a 412) and every
edge's (looked up, then sent again); a tag command is called again. A
recovery under way when the sync comes (the give-up rule's read or look) keeps
nothing read under the old mark: it reads again from its base, every
given-up ID asked anew, and a landing it took under the old mark held again
and looked up (rule 5). No mark is taken from an answer or a read: one
showing another mark settles nothing and a sync falls due,
whose own read (`dispatch sync`), sent after it, decides: the mark synced
to (that answer was late), or a restore; on a restore every node
takes `restore-learned`. While a sync is due no answer settles anything,
whatever mark it shows, and no read, look or ask is taken (the M1r2 review,
round 3); a sync whose read shows no mark goes again within the budget,
then stalls for the person. A `412` `restored` with no mark, to a copy
with the mark synced to, brings a sync; to a copy of a base read before
the sync, it holds the request. Every client of this model holds a mark,
and every write carries one (rule 2). A
person's resume of a stalled request while a sync is due is kept: the
stall is left at once and the request waits for the sync like any other
(round 5, S3-3). Its named specification holds it; the mutation suite
stops at that failed check, so whether a run reaches it is not shown. The explorations "restore", the review's "restore: a move
refused and retried" hold it, with checks of
their own after the restore.

## Open

- **The pin moved** to `453cf48` in slice 0g, with the request ID at it,
  to `6c2d7a1` in M1r1, with the restore mark, which this model sends
  since M1r2, and to `748a236` on 2026-12-06, with the guide's sentences on
  a held link or unlink and a given-up request after a restore (rule 5):
  M1r2's questions 4 and 3, which this model asked for and follows
  ([restore-mark.md](restore-mark.md#questions-for-the-guide)).
- **Not modelled here:** tag
  folding (0g); a replace refused for its content (0c); a second restore,
  and a file put back by hand (lineage, 0h, [incoming.md](incoming.md#rollback));
  the 64-folder depth cap (a move under a deep folder
  is `invalid_parent`, refused like any other); props: a Contact's, a Task's
  `closed`, `deadline` and `scheduled` (0e). Without `closed`, computing a
  Task command's true base would give what reading its copy gives here; the
  spec that the copy is read holds the rule.
- **Reads are atomic.** A peer acts only before or after a read or a lookup.
  0c's models explore faulted and racing reads. The give-up rule's read and
  its look are two steps, though: a restore and a sync can come between
  them, and the sync reads again (the M1r2 review's case).
- **0e:** where each step comes from in Org. A TODO keyword change is a Task
  command, a heading moved to its file's archive file an archive and back
  an unarchive ([body-contract.md](body-contract.md#delete-and-archive)),
  a killed heading a trash after
  review (decision 2), a `TECHO_PARENT` change a move (a refile is
  location only: F4, decided 2026-12-02, [body-contract.md](body-contract.md#links-and-the-parent)),
  and properties carry `mentions`, `related` and `blocks` (an `id:` link
  in a body makes no link since M3d0: [G](#links-g)). How held, waiting, refused
  and review show in the buffer.
- **0g:** the bulk machine's internals on the feed's `tags` rows; rewriting
  local saves for a rename, which decides what a step frozen after the loop
  carries; the step budget.
- **0h** ([incoming.md](incoming.md#applying-a-node)): retiring an edge's IDs, and telling our late link copy from
  another client's by the feed's `request`; settling a given-up carrier's or
  a watched create's landing from the feed; re-keying a Dead node with its
  links and its children's `TECHO_PARENT`; a peer's change after our answer,
  which leaves the base stale until the feed brings it.
- **The resolution UI** for each review reason, `orphaned` and
  `has_children` among them, is built (M2b to M3e, shown first in M4c:
  [milestones.md](milestones.md#exit-coverage)); `state` is never reached
  in the shell. The model's person takes the head.
- **Coalescing** steps, beyond a never-sent create cancelled, is not in M0.
