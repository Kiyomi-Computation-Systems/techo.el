# Incoming: the feed, the cache and what they owe

Status: **accepted**, slice 0h of [M0](m0.md), 2026-12-02. It replaces the
content-apply design first written here, and the rules
[feed-contract.md](feed-contract.md) and [bootstrap.md](bootstrap.md) held
before it. What the guide promises, and what this build does beyond it,
is in [feed-contract.md](feed-contract.md); this is what the client does.

The core is pure: [feed_model.py](feed_model.py) takes a page, a node
read, a links read or an answer to our own write, and returns the durable
record and the events the per-node machines take
([note-upload.md](note-upload.md), [note-create.md](note-create.md),
[operations.md](operations.md)). The shell sends the requests, commits
each result in one transaction, and applies targets to Org (0i).

## What it closes

| Gap | How |
|---|---|
| I1, every pending edit reviewed after a 410 | [Settling after a rebuild](#settling-after-a-rebuild): each node is settled by a current read; a base the server still holds goes on, frozen request and all. A new cursor format's 410 costs reads, never a review |
| I2, the cursor parsed | [The cursor](#the-cursor): opaque text, stored as received, bounded in bytes, never read |
| I3, 404 read as "not purged" | [Purges and a read's 404](#purges-and-a-reads-404): a read's 404 is purged, as the guide says; reads stop, and the next page confirms it |
| I4, own writes outside rollback detection | [Rollback](#rollback): the fingerprint `(revision, updated)`, our request IDs in the feed, a read's floor, and an own write provisional until a page carries its row |
| I5, O3, a purge strands offline edits | [Purged with unsent edits](#purged-with-unsent-edits-re-key-or-keep-local): a re-key operation and "keep local only"; the owner's choice, H1 |
| I6, GET metadata never folded | [Heads and bodies](#heads-and-bodies): a node read's answer is a head too |
| I7, an old-epoch callback accepted | Every request carries the epoch; a page, node read or links answer from another is dropped. An applied answer to our own write sent before the rebuild is true of some lineage: it sets the base as 0c says, and the node is settled again |
| I8, scan misses archived and trashed nodes | [Bootstrap](bootstrap.md): the scan lists all three states; replay holds every node |
| I9, the links fence starves | [Links](#links): a fence per source; what pages changed meanwhile wins over the answer |
| I10, durable records missing | [The durable record](#the-durable-record): every record, its fields and its retirement |
| The 18 listed feed survivors, the review's twenty feed mutants | [Verification](#verification): all killed |

## The cursor

Opaque text, stored as the bytes received and sent back as they are: never
parsed, built, compared as text or checked for a shape (I2). The guide
shows 64 hex digits and says a 48-character cursor from before gets one
410; the client relies on neither. A page whose cursor is missing, empty
or longer than **65,536 bytes** is refused like any malformed page:
nothing is taken, the stored cursor stays, and the protocol error is
shown. The bound is the client's own, a thousand times this build's
cursor and far above the guide's at the pin: "It is at most 255
characters." ([gaps](#questions-for-the-guide)).

## Receiving a page

One page request is out at a time, asked with the stored cursor and the
epoch. Its answer is taken only if it carries both; any other is stale and
changes nothing. A page is refused whole, with nothing taken, when its
seqs are not the next ones in order, its last seq is past its
`latest.seq`, an empty page's `latest.seq` is past ours, an item's node is
another node's or its snapshot is outside `1..revision` or its revision
below the item's, or a link item has no `link` member. A `latest.seq`
below the seq already consumed proves a rollback ([below](#rollback)).

Items apply in order. Everything a page decides, its obligations, and the
new cursor and seq, commit in one transaction. A crash before it replays
the page; a stale answer after it is a no-op. The guide says to save a
cursor only after its reads are done; the client saves the reads owed with
it, which keeps them across a crash the same way. An empty page keeps the
stored cursor (the guide: it gives `after` back); with none stored, it
keeps the page's.

**Caught up** when a page is empty or its last seq reaches that page's
`latest.seq`, never by "fewer than `limit`". An unknown op is "this node
changed"; an unknown member is ignored.

## Heads and bodies

A head is the newest bodyless node seen: from a page's `node`, a node read
(`GET /v1/nodes/{id}`), a listing, or our write's answer. A newer revision
replaces it; an older one never does. **A node read is a head too** (I6):
its answer's metadata replaces an older head, so no target pairs a
revision-5 title with a revision-6 body (T1). A node read has no
`snapshot` (this build's `node->json`, `node-routes.sls:326-346`): a head
it makes keeps the snapshot the feed last gave, and a page at the same
revision fills it in.

A body is kept with the revision of the answer that supplied it. It is
read when none is held or the head's snapshot is above that revision (the
guide's rule 3), so a tag change, a move or a state change costs no read.
An older answer never replaces a newer body. A head and a body make a
**target** the apply may take when the body's revision is at least the
head's snapshot, the node has no tombstone and is not being settled, and
no landing of ours on it waits for a page ([below](#our-own-writes-in-the-feed)).

**A folder's children are read again (production, M3e5).** Whatever a
folder purge's move-children call answers, each node held under the
folder is marked (`:recheck`), and the next poll reads it before the
page, as a catch-up: the answer names no child, and a lost one cannot
be replayed ([operations.md](operations.md#dependencies-across-nodes-e)).
The read is taken as any read is; one showing the node at its base's
revision writes nothing. A node its own edit or buffer holds from a
read is not told behind for it: its next write meets a 412 and reads
the head then. Its answer, or a base past the marked revision, ends
the mark.

## Links

**Built otherwise in M3d5**
([one-note.md](one-note.md#edges-from-the-feed-and-the-replay-m3d5)):
each edge keeps the seq that set it and a read is stamped with its
page's `latest.seq`, in place of the fence and the touched set; a
source is read only for `link: null` and for an edge's `:read-due`;
purges leave tombstones, a read's `404` from Techo too.

The edge cache holds `(source, type, target)`. A `link` or `unlink` item
applies in seq order whatever revision is held (rule 2). A link to a node
the feed purged is not taken. A source **owes its links** (a read of
`GET /v1/nodes/{id}/links`, all pages staged before any is applied) when
it is first met by an item other than its create (rule 5), when a link
item's `link` is null (written before the feed), and when a scan lists it.

**The fence is per source** (I9). When a source's read goes out, its fence
is the consumed seq, and what pages accepted after it change on that
source's edges is recorded (touched). The answer is taken if it carries
the source's current fence, whatever pages arrived meanwhile: it replaces
the source's edges, except that a touched edge keeps what its page said,
and an edge to a purged node is never taken. A new read of the source
forgets the old touched set. The answer to an older read is ignored. So
the answer is never starved (T2), and never undoes a later page: each item
sets an edge present or absent, so applying the page's items after the
answer gives the same edges whichever moment between the fence and the
answer the server read. A links answer naming another source is refused.
Backlinks come from the cache: the feed shows a link on its source only.

## Purges and a read's 404

A null `node` (on any item of that node: rule 4) drops its head, body,
every edge to and from it and its links owed, records a **feed
tombstone**, ignores that item's `link`, and tells the per-node machine
once: Dead (note-upload.md). It retires **no** request ID of ours on the
node: they stay with the Dead record and the tombstone, for the epoch and
across a rebuild, since a restore can bring the node back with our write
in it ([settle](#settling-after-a-rebuild) looks each one up). Local text
and saves are untouched; H1 and H2 decide what follows (H2 is built,
M2d1: the file moves to its local trash, [one-note.md](one-note.md#the-local-trash);
such Notes, and one whose file is missing here, are listed by `M-x techo-missing`, M2d2). Our own purge's
row carries our request ID: that node ends Purged by us (operations.md),
and H1 is never asked. In the shell (M3e4) our purge's answer ends the
record first, its queue-table record `purged`: the feed's row for it is
passed over, nothing is offered, the record keeps its request IDs, and
its text stays where it is, synced no more
([one-note.md](one-note.md#trash-untrash-and-purge-in-the-shell-m3e4)).

**A read's 404** (`not_found`, to a node or links read) means purged, as
the guide says (I3; rule 4). The node gets a **read tombstone**: its reads
stop at once (no body or links read is sent for it), and its answers are
no longer taken. The purge's own item, op `purge`, is past the cursor, so
the next pages carry it: the tombstone becomes a feed tombstone. If a page
shows the node alive, or the client catches up with no purge row, the 404
was not this lineage's (a proxy's, or a read raced by a restore): the
tombstone goes and the node is read again, as the guide's rule cannot
explain it. If that keeps happening (the caught-up feed shows the node
alive, its read answers 404, no purge row comes: a hand-swapped file, say),
each recheck waits twice as long as the last, up to a cap, and the node is
shown as "missing on the server": no rebuild, never Dead.

**Dead** comes only from the feed's `purge` row (or any `node: null`),
from an answer to our own write that carries our request's echo and says
the node is gone (0c's L2), or from a replay naming a purged node. A 404
on any node read, 0c's head and copy reads included, makes a read
tombstone and nothing more (note-upload.md).

## Our own writes in the feed

Every request of ours (0c's frozen and given-up IDs, a watched create,
an edge record's IDs, a bulk carrier) is recorded from its freeze until its
fate is known. A page item whose `request` is one of them is **its
landing**, true whenever it arrives, as a replay is: the per-node machine
takes it as one (note-upload.md E1 and E2, operations.md F, G and H). This
is how the feed settles an Unsettled node, a watched create and a given-up
carrier. An item carrying our own write is ours: never merged as a peer's
change (D6).

A link's PUT or DELETE names no revision in its answer. A PUT answered
200 (the link was there) or a DELETE answered 404 (none was) keeps no ID
on the server ("What you may rely on", 4), so no row will ever carry it:
the request is retired at that answer. A 201 or 204 made a change whose
row will carry it: the page retires it. A link's answer is never a
provisional landing. A given-up ID with no successor stays recorded:
the guide keeps IDs "for ever" ("What you may rely on", 5), so it can
land whenever the node is at its `If-Match`; it is retired only once a
read of the node past that revision is followed by a lookup that does not
find it. That is one row per such node.

**Provisional until a page carries it** (I4). An applied answer (a 200, a
replay, a lookup's found) records the revision and `updated` it gave, and
asks for a poll. Until an accepted page carries that request's row, the
landing is provisional: no target is built for the node, because the
answer may come from a lineage the server has lost. The guide at the pin
says the same of an applied answer and a replay ("What you may rely on",
2): "True of the database that made them". Each page is asked
with the set of landings already answered then. A caught-up page asked
after the answer that does not carry the row proves the row is gone: a
rollback. A page asked earlier, or not caught up, proves nothing. An
applied answer to a request sent before a rebuild makes no provisional
landing: its node is settled again.

**Only while the server echoes.** Rows carry request IDs only on a server
that keeps them, so "our rows" and "a provisional landing missing" below
apply only while the server echoes. The guide's always does, and 0c takes
an answer without the echo as a fault, never as applied; the model keeps
the other case (`answered`'s `echoes`, held by one named spec). Without
the echo, an
applied answer makes no provisional landing and nothing waits for a row.
What the client then loses: a hand-swapped file that drops our write with
the cursor still valid goes unproved, a row at our revision made by
another goes unjudged, and a target may be built from our write's answer
before any page could confirm it. The fingerprint, the floor, a page below
us and a purged node alive still prove what they prove.

## Rollback

`techo restore` expires every cursor: the next page is a 410. A file
swapped in by hand does not ("What a restore can still hide"), and between
a restore and the next poll the client reads and writes a server that has
lost what it holds. Each of these **proves** a rollback, and the client
starts again exactly as on a 410:

- **The fingerprint.** One revision of a node seen with two `updated`
  values, in a page, a node read, a listing or our write's answer. This
  rests on `updated` changing only with `revision`, which the guide says
  at the pin: "`updated` changes only when `revision` does." (Q1). A false
  proof would cost a needless rebuild, never data.
- **Our rows.** A page item of an op that makes a revision, at the revision
  our write's answer gave, carrying another request; or carrying our
  request at another revision. A link row carries its source's revision,
  and an unknown op may make none, so neither counts.
- **A purged node alive.** A feed tombstone's node in a later page.
- **A page below us.** `latest.seq` below the seq consumed.
- **A read's floor.** A node read answering a revision below one the server
  showed before the read was sent: the head held, or, after a 412 to
  `If-Match: e`, `e + 1`. 0c's head reads use the same floor.
- **A provisional landing missing** from a caught-up page asked after it
  ([above](#our-own-writes-in-the-feed)).

None of these can fire in one lineage. What none of them closes: a write
of ours can land on a revision number a restore reused, over another
device's version, when it was sent before the client learned of the
restore (after it, or before it and still out when it happened). Its
answer shows only the revision it made; nothing the client can read tells
it what it overwrote.

**The restore mark closes it** (slice M1r2, [restore-mark.md](restore-mark.md)):
every write carries the mark its base was read in, and the server refuses
one whose mark is not the database's (`412` `restored`), so an old copy
never lands on the restored data. The mark also reveals the restore: an
answer showing another mark, or a first one, is set aside and a sync falls
due; its own read, sent after that answer, decides (round 2 of the M1r2
review): the mark synced to (the answer was late, its mark is left), the
first (the client starts again under it), or another, a restore, which starts the client again as a
`410` does. While a sync is due every answer is set aside, whatever mark it
shows: one showing the mark synced to can be a late answer of the replaced
database (the M1r2 review, round 3). A `412` `restored` with its mark
stripped, to a write that carried the mark synced to, brings a sync too; a
sync's read that shows no mark goes again, four times at most, then the
sync stalls for the person (`sync_sent`, `sync_resumed`). On a server that
shows the mark it comes first,
before any proof here. In
the three `techo restore` runs the model counts no write of ours landed
over another's version (0h counted 6, 170 and 0) and asserts it of every
write that carried the mark. The proofs stay, for what the mark does not
cover: a server or proxy that shows no mark (a run on such a server keeps
0h's 170), and a file put back by hand, which keeps its mark (that run keeps
its 8, the guide's limit). A read made after a hand-swap's last cursor can
stay wrong for good, the guide's own limit; the model holds that to an
exact ghost predicate.

## After a 410: starting again

On a 410, or a proven rollback: the epoch goes up, so every page, node
read or links answer to a request sent before is dropped (I7, T4); an
applied answer to our own write still sets the base, as 0c says, and its
node is settled again. The cursor, seq, heads, bodies,
edges, links owed, touched edges and tombstones go: a node purged before a
restore may exist again. Our requests are kept with what their answers
said forgotten, since that lineage is gone. Every node with a base, Dead
nodes included, is put in **settle**: it sends nothing until settled.
Local files, saves and missing-local records are untouched. Then the
client starts again from "the first time" ([bootstrap.md](bootstrap.md)).

### Settling after a rebuild

Status: **accepted**, slice 0h (I1); the mark's hold, M1r2. Settle runs once the new epoch holds
the node's head and fresh body (or the feed shows it purged, or the client
caught up with no sign of it). It reads, in this order, what it needs and
no more: the lookup for every request ID the node keeps (the frozen one,
the one that made the base, the given-up ones and those kept on a Dead
node), each after the head was read (the guide, "Giving a request up");
then the copy of the base's content revision (`/revisions/{snapshot}`).
The settle record keeps, per lookup, the head revision read before it. A
lookup that found nothing counts only for that head: once the head has
moved, it is asked again. After a restore the read and the lookup show one
mark, the epoch's (M1r2): an answer showing the mark synced away from is
dropped before settle sees it. A request every copy of which carried a
mark the database now serving refuses is **held** (`held_back`, the guide's
rule 5): its lookup comes first, even with the fingerprint matching; its
`unknown_request` is final; then on the node as it was it is sent again
unchanged ("confirmed", its ID, the new mark), and otherwise it is lost to
the restore and settled as below with no frozen request. It decides
(`settle` in [feed_model.py](feed_model.py)):

| Found | Decision |
|---|---|
| No node in this lineage | **Dead** (H1) |
| The head at the base's `(revision, updated)` | **Confirmed**: carry on; a frozen request is sent again as it is |
| A request of ours found, newer than any other of ours found, and not the base's own | **Landed**: 0c recovers it, as from a replay |
| The base's own request found at the base's revision, and no newer of ours | Confirmed |
| The head at the base's revision, holding every field the base recorded from the node answer (kind, state, parent, title, body, content type, props, tags), all but `updated` | Confirmed |
| A frozen request the head is past | Retired: it never lands here (the give-up rule); decide as with none |
| The head holds the latest save | **Adopt**: the head is the base |
| The base was our write, and this lineage lacks it | **Review** `restored`: our content is unsent again |
| A frozen request the head is not past | Review: it may still land on a reused revision |
| Nothing local beyond the base | Adopt (the guide's rule 7: replace your copy) |
| Each field the save changed is proven: the head or the copy holds the base's value (tags from the copy only when the base revision kept it; kind, state and parent from the head alone, as no copy keeps them) | **Merge**: 0c's Decide with that base and the head, as after a final 412 |
| Otherwise | Review `restored` (H4) |

A field the save did not change needs no proof: any merge takes the head's
value for it. "Confirmed" is the only decision that keeps the base's
revision as an `If-Match`; a merge takes the head's. A new cursor format's
410 settles every node a peer left alone by the fingerprint, with no read
beyond the rebuild's own, and every other one by the lookup or the copy:
the model's run of it ends in no `restored` review. The m0 ask for "a
distinct answer for a format change" is not needed.

## Purged with unsent edits: re-key or keep local

Status: **accepted**, slice 0h (I5, O3); re-cut in M3e0 to the owner's
D1, D2 and D4 (2026-12-23). A Dead node whose local copy holds
something the server never took: a save that differs from the base, or a
request whose landing is unknown. The local text is always kept. What
follows is the owner's choice, **H1**: to ask, decided 2026-12-02.

**When it is asked (D4).** On a node the feed shows purged (rule 4's
null `node`), or Dead from an echoed `not_found` to a write of ours.
Never on a node gone only by a read's `404` (a read tombstone), nor by a
bare `404`, which is not Techo's. Until the person chooses, a save sends
nothing: no `PUT` that would only meet a `404`. A save after the purge is
still taken, as the latest save. In the missing list `k`
re-keys it and `l` keeps it here only; at point, `techo-rekey` and
`techo-keep-local`. A node kept here can be re-keyed later.

**Re-key** publishes the local copy as a new node N:

1. One local transaction (0i): mint a v7 node ID N; record the intent
   (O, N, the node's shape) and the re-key row, "O was re-keyed to N",
   on O's record (`:intent`, `:rekeyed`; no schema change), O's slot
   and any request out retired (M3e2).
2. The guarded write (0i): the drawer keeps its Org `ID` (O) and gains
   `TECHO_ID: N`, the enrolled form of body-contract.md's
   [Identity](body-contract.md#identity); every other byte stays (D1,
   H3). The client writes it, so it is no `identity-changed` refusal.
   `TECHO_ID` is allowed for the pair the re-key row names, and for a
   node enrolled beside its own Org ID (M4b). `[[id:O]]` keeps opening the
   text through Org's own `ID`; `[[id:N]]` from another client opens it
   while a session is open (M4b3).
3. In the commit that acknowledges the write: N's create record from the
   file as written, read under the pair (O, N): the latest save, the
   file's text at the choice, or after a kill the file as it is then;
   its kind and its parent (the file's `TECHO_PARENT`), its link sets
   born as at enrolment, marked `:rekey-of` O. N's create is any create
   ([operations.md](operations.md#re-key-and-keep-local-m3e0)): it waits
   on its parent by condition E, and under a lost parent it is orphaned,
   never sent. O's record stays, marked re-keyed to N, with its
   request IDs; its feed tombstone stays. From the intent on it is its
   file's record no more: a save is N's, and while the re-key is not
   finished nobody's. An item for O is passed over: nothing of it is
   read, and nothing written onto N's file.
4. **What names O stays O's (D2).** A `TECHO_PARENT`, `TECHO_MENTIONS`,
   `TECHO_RELATED` or `TECHO_BLOCKS` member naming O is lost: a child
   waiting on O is orphaned and an edge to O is moot, with words naming
   N. Nothing is re-targeted, and no other file is written: the person
   moves the child or edits the property. Re-targeted, a child whose base
   and file both name O would read as moved to N
   ([trap](traps.md#a-line-techo-wrote-was-sent-as-the-persons-move)).
5. A crash between the steps finishes from the intent (0i), by what the
   drawer shows: no `TECHO_ID`, written; N, acknowledged; another N, or
   anything else, held with words and nothing written
   ([one-note.md](one-note.md#re-key-and-keep-local-in-the-shell-m3e2)).
6. The re-key row stays. If O is alive again after a rebuild (a restore
   from before its purge), it is a different node from N, and the row
   keeps O's items off N's heading: the person is told once. Not
   modelled.
7. **No chains.** N purged in its turn with unsent edits is offered
   keep-local only: its drawer holds `TECHO_ID` N already, and a re-key
   of a re-key is not built (D1 does not cover it). N's record is
   marked `:rekey-of` O for that (M3e1, `techo-sync-rekey-offer`; set
   from M3e2).

**Keep local only**: the heading stays with its text, out of sync: no
outgoing state, its drawer unchanged, and a durable local-only mark,
listed "kept here only" (the buffer's mark was built in M4c4: it is the
status list's row, [body-contract.md](body-contract.md), "How the queue
shows in a buffer"). Its slot and any
request out are retired at the choice; nothing of it is sent or read
again, no retry, no request owed, and no item of the feed or answer
to a read is taken for it (M3e2). Before the choice no write is sent
for a node offered it; its reads go, for a restore can bring it back. A save after it is
taken as the latest save and sends nothing; a re-key later carries it.
Another device that
saw the purge holds its own Dead copy; after a re-key it also gets N from
the feed as a new node beside it.

**The model** ([operations.md](operations.md#re-key-and-keep-local-m3e0),
D3): the two events from Dead, four named specs and one exploration; not
tabled.

## Applying a node

What the incoming apply does with a newer target, by the node's state in
the per-node machine and the queue. It never redesigns them: 0c's Decide
and body-contract.md's three-way prose merge do the merging, 0i the write.

| The node | What incoming does |
|---|---|
| Clean: latest save is the base | Apply the target through 0i's guarded write; the base moves on acknowledgment |
| Pending: a save not yet sent | 0c's Decide with the base and the target: rebase, Merging (a merge written into the file), Review on a conflict body-contract.md's merge cannot resolve; state or parent changed hands off to the queue's [rebase](operations.md#the-rebase-d) |
| Frozen: a request out, read, asked or stalled | Nothing applied; the head waits in the cache. 0c meets the 412 and decides itself. An item carrying the frozen ID is its answer |
| Refused | As pending; a merge keeps the refusal on the new base (0c H2) |
| Unsettled | 0c's give-up rule at the target's head; an item carrying the given-up ID is its landing. In the shell (M4a2b) the next poll's lookup settles both, before the node is read ([one-note.md](one-note.md#the-give-up-rule-from-rest-m4a2b)) |
| Merging, Review, Handoff | Nothing applied; the record's re-check reads afresh (operations.md I) |
| Dead, Stopped | Nothing applied; H1 for Dead |
| In a modified buffer | Every node of that file waits; the save, when it comes, goes through 0c first |
| A landing of ours no page carried; being settled | Waits for that page; for settle |
| Our own purge's row (it carries our request) | Purged by us (operations.md); H1 is never asked. In the shell the record is ended already by our purge's answer, and the row is passed over (M3e4) |

- **A bulk command's `tags` items** ([tags.md](tags.md#the-bulk-command))
  are remote tag changes through the same rows: the base holds `from`, the
  target `to`. A node with "rewrite owed" sits in a modified buffer, so it
  waits; its tags line is changed right after its save is taken, with
  the mark kept meanwhile (M4a8), and the merge then meets `to` on both
  sides. The command is done locally
  once the consumed seq reaches the `/changes/latest` seq read after its
  last answer. A carrier's landing seen in the feed owes the sweep
  (operations.md H).
- **An edge record's ID** on a `link` or `unlink` item is our copy. One of
  its older IDs is the late copy operations.md G's limit names: the client
  compares the node's links with what the record wants (the guide, "What
  you may rely on", 4) and queues the edge step again.
- **A content type change** is a content field: 0c's merge decides it like
  the title; a body that is no longer Org shows read-only (decision 7).
- **An edge another client made** is kept in the edge cache and shown
  by the links view, never written into prose or a property; only an
  edge into our node is a backlink (decision 8, re-cut by the owner on
  2026-12-22: [body-contract.md](body-contract.md#links-and-the-parent)).

## The durable record

Status: **accepted**, slice 0h (I10). What 0i's SQLite store must hold,
per scope; one row each, committed with the page, read or answer that
makes it. Fields, not a schema. The local boundary's own records are in
[local-boundary.md](local-boundary.md#the-durable-record-for-m1s-store).

| Record | Fields | Retired |
|---|---|---|
| Feed checkpoint | epoch; cursor bytes; consumed seq; caught up; bootstrap phase (replay, or scan: start cursor and seq, the state being listed, its `after`) | Replaced by each page; reset by a rebuild |
| Head | node ID; revision; `updated`; snapshot (0 when unknown); the bodyless node JSON whole, unknown members kept | Replaced by a newer revision; dropped by a purge or a rebuild |
| Body | node ID; the revision of the answer that supplied it; the text | Replaced by a newer answer; dropped by a purge or a rebuild |
| Edge cache | source, type, target | An unlink; a purge of either end; a links answer replacing its source's edges; a rebuild |
| Links owed | source; fence (the consumed seq when its read went out, or none yet); the staged answer pages | The answer applied; the source purged; a rebuild |
| Touched | source, type, target, for a source whose read is out | The answer applied; the read sent again; the source purged; a rebuild |
| Tombstone | node ID; feed or read; for a read one, the rechecks made and when the next is due | A read one: confirmed into a feed one, or lifted by a page. A feed one: kept for the epoch (a late answer or an old link item could otherwise bring the node back), one small row per purge per epoch, accepted; a rebuild clears it |
| Our requests | request ID; node; whether a link's; the revision and `updated` its applied answer gave, or none | A page carrying it; the per-node machine settling it as never (a lookup after a read past its `If-Match`); a link's answer that kept no ID. Never a purge: they stay with the Dead record. A rebuild keeps them, the answers forgotten |
| Settle | node ID; per lookup, its request, its answer and the head revision read before it was asked; the copy read | Settle decided |
| Re-key intent | old ID, new ID, file, heading, step reached | The local write acknowledged and N's create record made |
| Re-keyed | old ID, new ID | Never: it names the pair `TECHO_ID` may hold, and keeps O's items off N |

0c's base record gains the base's `updated`, its snapshot, the request
that made it when ours, and every field the node answer gave apart from
those (kind, state and parent included): settle needs all of them. Its Dead
record keeps the request IDs it held.

## Verification

[check-feed-contract.py](check-feed-contract.py) holds 128 named incoming
specifications, the review's five traces and M1r2's seventeen of the restore mark
among them (T1 to T5, each
watched failing on its old behaviour through the mutants `-T1` to `-T5`);
[check-feed.py](check-feed.py) explores the core inside a model of the
server, the wire and the per-node machine. Every mutant ran against both,
in the [mutation record](feed-contract-mutations.md): 194 mutants: 194
killed, 0 survived. A `412` `restored` never meets the live epoch (the sync
that brings it starts a new one): the model asserts it, so the mutant that
took one as a final 412 there, unreachable, is gone. They include the review's twenty feed mutants (the
18 the first record listed as survivors among them) and the fifteen blind
mutants of the slice's own review, each moved to where the corrected core
decides; one of the first twenty is turned round, since the core now
checks no cursor shape. Three (`no-fingerprint`, `global-links-fence`,
`no-page-fingerprint`) ran against the explorations alone, and the
explorations alone killed them, as they did the shell's own mutants.
Every specification is failed by some mutant. Figures and bounds are in
[Bounds](#bounds).

```sh
python3 -B .plans/check-feed-contract.py -v
python3 -B .plans/check-feed.py
python3 -B .plans/check-feed-mutations.py
```

**The DRAIN property.** From every explored state, the quiet scheduler
drains: no more peer acts, restores or faults; every message delivered;
the client's own work done, with a timer poll whenever a poll would teach
it something or a landing of ours waits for a page. Every drain reaches a
fixpoint, and there: nothing is on the wire; the feed is caught up; no
body or links read is owed; no read tombstone, settle or provisional
landing is left; node `a` is clean and agrees with the server in every
field, or in a review, or dead and the server has no node `a`; and the
cache equals the server, node for node and edge for edge, with one
exception held to an exact predicate: after a file swapped in by hand that
the client never noticed, every difference must be a version only a lost
lineage held, made by a peer, which only a node read served before the
swap can have shown. Anything else fails. In every run that restores by
`techo restore` the cache must equal the server at every end.

**Checked at every end, against the ghosts.** No `restored` review whose
base the current lineage holds; none at all in the runs with no restore.
No conflict review whose save is a write of ours this lineage holds (that
would be our own write merged as a peer's change). Node `a` never ends
dead in the run where a proxy's 404 meets the head read after a 412. In
the runs whose history needs one, a rollback is proved.

**Checked on every transition:** a purged node has no head, body or edge;
the cursor is the server's text; no write goes out while settling, ended
or behind a 412, and its `If-Match` is the base's revision; a field of the
latest save changes only by an edit or where it held the base's value;
the client never still holds a head at a revision an answer it just took
showed with another `updated` (the fingerprint, held to the ghost); a
links answer to a source's current read is always taken (the per-source
fence, T2); and, while the client has started again since the server's
last restore, every head and body held is a version of the server's and
every target is one version (T1). A rollback is proved only after a
restore that changed what the server held. A write of ours that lands on
a version the client never saw was sent before the client learned of a
restore, or was out across one: never one sent while the client knew of
every restore, with none while it was out. The rest are counted at the
ends that keep them.

**The model's own findings.** Its first runs found five faults in the
design as first written, each now a rule above: a node read answering
below the head held after a restore looped for ever (the read's floor); a
hand-swapped file losing our write with the cursor still valid went
unseen (a landing provisional until a page carries it, judged only by a
page asked after the answer); an apply built a target from our own
unconfirmed write's body and another lineage's head, which settle then
"confirmed" (no target while a landing is provisional); an answer from
before a rebuild became a provisional landing in the new epoch (settle it
again instead); and a 412 from before a restore, read back at the base's
own revision, looped (the floor after a 412 is `e + 1`). The fix round's
model found one more: a write's base must take the fields the write does
not send (its place) from the answer, not from what was sent.

### Bounds

The model holds two nodes and one edge made before the feed, two items a
page, at most three messages on the wire and one page request out at a
time. A node's place (state and parent) is kept apart from its content,
as no copy keeps it. Peer acts: a content write, a tag write, an archive or
a move (a new revision, the content kept), a link or unlink, a purge. Our
side: one edit, sent as a PUT with a request ID; a 412 reads the head and
merges three fields (body, tags, place) by 0c's Decide; a conflict is a
review. Faults: a lost message, a reordered one (the wire is a set), a
crash (settle's reads survive it), a proxy's 404 to a read. Restores: a
backup then `techo restore`, on a server that shows the restore mark and on
one that shows none; a hand-swapped file, which keeps its mark; a new
cursor format. A write carries the mark its base was read in (M1r2).
Each run explores to the depth given, then drains every state within 160
steps:

| Run | Depth | Explored | Distinct drained ends |
|---|---|---|---|
| One lineage: two peer acts, our edit, a loss, a crash | 12 | 212,116 states, 608,461 transitions | 324 clean, 54 review prose |
| A purge: a peer act, a purge, a proxy's 404, a loss | 14 | 1,448 states, 3,268 transitions | 14 clean, 10 dead |
| A 412, then a proxy's 404 on the head read: a peer act, our edit | 14 | 2,037 states, 4,593 transitions | 20 clean, 2 review prose; never dead |
| Bootstrap by replay: a peer act, a purge, a loss, a crash | 12 | 141,807 states, 435,229 transitions | 42 clean, 26 dead |
| Restore from a backup, the mark: a backup, two peer acts, our edit, a loss | 12 | 204,121 states, 491,113 transitions | 1,845 clean, 257 review prose, 508 review restored; none keeps a write of ours landed over another's version |
| Restore with archives and moves, the mark: a backup, two archives or moves, a peer act, our edit | 12 | 353,349 states, 733,291 transitions | 10,337 clean, 1,063 review prose, 2,048 review restored; none keeps a write of ours landed over another's version |
| Restore and purge, the mark: a backup, a peer act, a purge, our edit | 12 | 52,393 states, 106,779 transitions | 710 clean, 552 dead, 72 review prose, 186 review restored |
| A proxy strips the mark from the sync's read, a restore: a backup, a peer act, our edit, a loss | 11 | 14,136 states, 32,301 transitions | 70 clean, 6 review prose; 426 end at the sync stalled, no mark to read (the person resumes) |
| A proxy strips every mark after one was learnt, a restore: a backup, a peer act, our edit, a loss | 11 | 14,203 states, 32,504 transitions | 155 clean, 13 review prose, 82 review restored; 176 end at the sync stalled, no mark to read |
| Restore with archives and moves on a server that shows no mark, a 410: a backup, two archives or moves, a peer act, our edit | 12 | 345,462 states, 721,881 transitions | 11,622 clean, 1,033 review prose, 3,049 review restored; 170 keep a write of ours landed over another's version, never learned |
| A file swapped in by hand, its mark kept: a backup, two peer acts, our edit | 12 | 100,803 states, 208,054 transitions | 1,809 clean, 223 review prose, 744 review restored; 347 unnoticed with the cache still the server's, 79 the guide's limit (a node read served before the swap, never noticed); 8 keep a write of ours landed over another's version, never learned |
| A new cursor format, a 410: two peer acts, our edit, a loss, a crash | 11 | 212,354 states, 628,159 transitions | 647 clean, 99 review prose |

Every check passed in every run. On a server that shows the restore mark
(M1r2, [restore-mark.md](restore-mark.md)), the three `techo restore`
runs learn every restore from the mark, before any proof, and end with no
write of ours landed over another's version (0h counted 6, 170 and 0):
each write that carried the mark is asserted to land only on the version
it was sent from. The run on a server that shows no mark, and the
hand-swap run (the file keeps its mark), prove rollbacks without a 410 and
keep 0h's 170 and 8, the guide's "What it does not cover": each such write
was sent before the client learned of the restore, or was out across it.
After the client has started again it never happens. The runs take about
three and a half minutes in the container.

Not modelled: the scan (named specs hold it), more than one write of ours,
given-up IDs and the give-up rule beyond settle's (0c's models), the prose
merge (body-contract.md), lifecycle and parent steps of our own
(operations.md), re-keying (the operations model holds its queue side
since M3e0) and H2, a restored node O coming back after its re-key, links reads of more than one source (the named specs hold two),
our own link and edge writes, a Merging record across a rebuild, Org
writes (0i), a cursor longer than the bound, the HTTP wire (0k).

## Product choices

Recommended, each with its alternative. **Decided 2026-12-02:** the owner
took every recommendation, H1 to H4.

| # | Choice | Recommendation | Alternative |
|---|---|---|---|
| H1 | A node purged elsewhere whose local copy holds unsent edits | Ask: show it as purged, its text kept, with one key to re-key it as a new node and one to keep it local only. A purge is someone's deliberate act; publishing over it unasked fights it | Re-key at once: nothing is lost on the server, but a purge from another device comes back unasked under a new ID, and every device that saw the purge holds a dead copy beside it. Or keep local only at once: quiet, but the edits never reach another device unless the person acts |
| H2 | A node purged elsewhere with no local edits | Move its text, with its local-only text, out of the managed file into the local trash file, as F8 does for a trash | Leave it in place, marked purged: simpler, but the agenda still shows it |
| H3 | What a re-key writes | Keep the Org `ID`, add `TECHO_ID` (body-contract.md's enrolled form): no link text changes, and `[[id:O]]` keeps opening the text through Org's own `ID`; a property member naming O is lost, not resolved to N (D2, the re-key section, step 4). Its cost: if a restore brings O back, O is a second node beside N, and the re-key row keeps O's items off N's heading (step 6) | Rewrite `ID`, every `[[id:O]]` link and every `TECHO_PARENT`, `TECHO_RELATED` and `TECHO_BLOCKS` naming O in the managed files: other clients see links that resolve, and O coming back after a restore is just another node; but every node holding one is uploaded, and each may conflict |
| H4 | A node settle cannot prove after a restore | A review `restored` showing the save, the head and the old base | Merge from the old base anyway: no review, but the restore may have taken that base away, and the merge can then drop or bring back a peer's change |

## Questions for the guide

The one list for this slice. Each: the sentence to add, why the client
needs it, what the client does today.

**Answered, and contract at the pin since slice M1r1** (`6c2d7a1`; the pin
is `4e3b902` since 2026-12-27, `99c8f03`, `913a884`, `4891289`, `99b1b40`, `d05caf1`, `3a37dba`, `da5e736`, `c2e63f0`, `aab486a`, `fc17c17`, `4b829a3` and `748a236` before it, and each sentence below is unchanged there but the cursor's, which now adds "and never empty"): Q1,
since `0af1484`: "`updated` changes only when `revision` does." The
cursor's bound, too: "It is at most 255 characters." Q3, as the server's
slice 11, in another shape than asked: the mark is its own header, not
part of `If-Match`. "A mark that is not the database's is a `412` with the
code `restored`. Nothing is written." ("The restore mark".) The
models send it since M1r2 ([restore-mark.md](restore-mark.md)) and the
shell in M1r3; until then the shell's write "behaves as it always did".
The `created` candidate was left out. The questions stay below as they were
asked.

1. **Q1. "A node's `updated` changes only when its `revision` does."** The
   fingerprint proves a rollback by one revision seen with two `updated`
   values. Today: this build sets `updated` only with `revision`
   (`node-store.sls:507-528`, `node-store.sls:651-654`; links never write
   `nodes`), and the client relies on it. If a server changed `updated`
   alone, each such change would cost a needless rebuild, never data.
2. **Q3. "`If-Match` may carry the restore mark with the revision, and a
   write whose mark is not the server's is a `412`."** (M0's lineage ask,
   made exact.) A restore reuses revision numbers; a write of ours sent
   after it and before our next poll can land on a reused revision over
   another device's edit, and nothing the client can read prevents it.
   Today: the client proves the restore at the next page, node read or
   answer that shows it, and settles; the window stays, and the model
   counts the writes that use it, in every restore run.
3. **A candidate: "A change row's `created` is its node's `updated` at
   that revision."** What it would catch: after a rebuild, the replayed row
   at our write's `If-Match` revision would show, by its `created`, whether
   that revision was the version our write was sent from; a write of ours
   that landed over a version it never saw would then be found. This build
   writes both from one clock reading (`node-store.sls:1240-1251`,
   `node-store.sls:1261-1266`, `node-store.sls:1277-1282`). The client does
   not rely on it today.
   The server session's fact (2026-12-02, not a promise): this is false for
   `link` and `unlink` items, whose `created` is the link's time and later
   than the source's `updated`. Any use must leave link items out.
4. **An ask, not needed for correctness: "A node read's answer carries
   `snapshot`, as the feed's `node` does."** A head made by a node read has
   only the snapshot the feed last gave, so settle may read the wrong copy
   and review needlessly. Today: the feed fills it in at the next page.

**A gap, not a question (Q2 before), closed at the pin:** the guide now
bounds a cursor at 255 characters. The client's own bound is 65,536 bytes,
above it, so it is right either way.

**Withdrawn:** M0's "a distinct answer for a cursor format change". Settle
makes that 410 cost reads, not reviews.

## Hand-offs

- **0c** ([note-upload.md](note-upload.md), [note-create.md](note-create.md)):
  a feed item carrying our ID is a replay (E1, E2, D6); Dead comes only
  from the feed's purge row, an echoed answer saying the node is gone, or
  a replay naming a purged node, never from a read's 404; the Dead record
  keeps its request IDs; a rebuild settles Dead nodes, which can live
  again; a head read's floor; the base record's new fields; settle's
  `landed` and `merge` enter its recovery and Decide; an applied answer
  0c takes is always echoed (one without the echo is its fault), so its
  landing is provisional as above.
- **0d** ([operations.md](operations.md)): the re-key's create, modelled
  in M3e0 (no edge is re-targeted: D2); a watched create, an edge record's
  IDs and a carrier settled from the feed.
- **0e** ([body-contract.md](body-contract.md)): a re-keyed node's
  `TECHO_ID`, allowed only for the pair its re-key row names (D1).
- **0g** ([tags.md](tags.md)): the bulk command's end and carriers from the
  feed, as above.
- **0i**: the durable record above; the guarded write for apply. 0i did
  not take the re-key write, H2's local trash file or the local-only mark
  (local-boundary.md, "Not done here"): they are M3e's and M2d's
  ([milestones.md](milestones.md)).
- **0j**: decided 2026-12-03, the core is not tabled
  ([machines.md](machines.md#incoming-not-tabled)). M2a ports the part
  enrolled Notes need (re-cut 2026-12-13,
  [milestones.md](milestones.md#m2a-the-incoming-core)): the specs for
  pages, heads and purges run against the port; the cache, links, own
  writes in the feed, the rollback proofs and settle's merge stay the
  model's.
- **0k**: the cursor bound, the wire facts and a 410 through real HTTP.

The superseded content-only design is kept as historical evidence in
[check-incoming.py](check-incoming.py) and
[check-bootstrap.py](check-bootstrap.py), historical models of the
two-cursor design. They still hold the tag-aware apply and acknowledgment
rules (a tag-only target, a base pinned until acknowledged, a review's
inputs) that the [incoming-write prototype](incoming-write-verification.md)
builds on, and the tag suite's specs run them; 0h's model does not repeat
them.
