# Ask of the server: a request ID on writes

Status: **proposed**. Written 2026-11-30 during [M0](m0.md) slice 0c, for
the Techo server's planning session. The ask at the top is as first
written. The later sections record, in order, the server's plan, the
client's reviews and the owner's rulings. Techo built it as its slice 10,
merged on 2026-12-01; it is at the pin, `4e3b902`, and its guide, "Request
IDs", is the contract.

Server facts were cited at Techo `main` `eec26de`, before slice 10; slice
0g re-checked each at `453cf48`, M1r1 at `6c2d7a1`, the move of
2026-12-06 at `748a236`, the move of 2026-12-13 at `4b829a3`, and the move of 2026-12-14 at
the pin, `4e3b902`, and gives its lines there. Paths
are in the Techo repository.

## The problem

A client sends a write and the reply never arrives. It now has to learn one
thing: **did my write land?**

The server cannot say. A revision records what was written, not which
request wrote it. So the client guesses from content: "revision 8 holds what
I sent, so it was probably mine." Three adversarial reviews of the client's
[upload](note-upload.md) and [create](note-create.md) designs each found
data-losing ways the guess goes wrong:

- **A peer writes the same content.** Its revision looks like ours.
- **Some revisions keep no copy:** a state change, a move, a tag rename or
  removal (`docs/api.md:279-282`). There is nothing to compare.
- **One 404 means two things** on `GET /revisions/{n}`: no copy was kept, or
  the node was purged (`src/techo/node-routes.sls:1087-1092`).
- **A create's ID is the client's own,** so "is this node mine?" is the same
  guess. A create refused for `invalid_parent` can land later, from an
  earlier copy still in flight, and the client no longer knows its own node.
- **Stored forms the client cannot predict** (folded tags, rewritten props)
  make the comparison impossible.

The client's answer so far is extra machinery: a probe of revision `e+1`, a
second head read, an "unresolved send" flag, two candidate merge bases, a
sticky record per created ID. It is correct only if every piece is right.
The operation queue (moves, lifecycle and Task commands) would inherit all
of it.

## The ask

Let a client name each write, and let the server remember the name.

1. **Accept a request ID on every write.** A header, say
   `Techo-Request-Id: <UUID>`, on create, replace, restore, state changes,
   moves, Task commands and the tag commands. Optional: a write without one
   behaves as today.
2. **Store it with the write.** Every write already inserts one change row
   (`insert-change!` in `src/techo/node-store.sls`), copy or no copy. That
   row looks like the natural home.
3. **Replay, do not repeat.** A write whose request ID the account has
   already used is not applied again. The server answers with what the first
   one did: the node, and the revision that request produced.
4. **Check the replay before the precondition.** A retry of a PUT that
   landed carries a stale `If-Match`. It must get the replay answer, not a
   412. The same holds for a create's `If-None-Match: *`.
5. **Show it on the feed.** Each change item carries the request ID that
   made it, or `null`.

Point 3 is the one that matters. With it the client's recovery is: **send
the same request again, with the same ID.** Either it applies now, or the
server says what the earlier copy did. A copy still in flight is harmless:
whichever arrives second is the replay.

## A smaller version, if replay is too much

Store the ID and expose it (points 1, 2 and 5), plus one lookup:
`GET /v1/requests/{id}` answers the node ID, operation and revision that
request produced, or 404.

This answers "did it land?" with certainty, but only so far: a 404 does not
rule out a copy still in flight. The client would keep its "unresolved"
state, and lose the content guessing.

## What it removes from the client

| Today | With replay |
|---|---|
| Probe `/revisions/{e+1}` and compare content | Gone |
| Second head read to tell "no copy" from "purged" | Gone |
| "Unresolved send" flag, kept across restarts | Gone: resend with the same ID |
| Two candidate bases when tags cannot be proved | Gone: the replay names the revision |
| Sticky record of creates that may still land | Gone |
| A review whenever the outcome is uncertain | Only for real conflicts |

The merge base after a lost reply becomes exact: the revision the replay
names if the write landed, else the revision the request expected.

## Questions for the server

- **Where does the ID live?** The change row, a table of its own, or both?
  What does it cost per write?
- **How long is it kept?** Forever, or a window? The client needs it at
  least as long as a request can stay unresolved, which offline can mean
  days. What happens to it when the node is purged?
- **Scope.** Unique per account seems right. Is per key needed?
- **The same ID with a different request.** Another body, node or route: a
  refusal (which code?) seems safer than a silent replay.
- **What does a replay answer?** The node as it is now, plus the revision
  the request produced? A header marking it as a replay would let the
  client tell "applied now" from "applied before".
- **Refusals.** Is a refused request remembered? The client would rather it
  were not: a refusal such as `invalid_parent` can stop being true, and the
  retry should then apply.
- **500 and 504.** These may have applied
  (`src/techo/app.sls:78-81`). Does replay hold after them, that is, is the
  ID committed in the same transaction as the write?
- **Links.** `PUT` and `DELETE` of a link are already safe to repeat
  (`docs/api.md:507-521`). Do they need the ID at all?
- **Bulk tag rename and removal.** One request changes many nodes. One ID
  for the whole command?
- **Which machines and models** on the server does this touch, and is it a
  slice of its own?

## What the client does meanwhile

Slice 0c's design works without this, with the machinery above. If the
server takes the ask, the client's plan is to keep the conservative rule
(review when the outcome is uncertain) until the request ID ships, then
replace the guessing with replay.

## The server session's assessment (2026-11-30)

From the Techo planning session, read from server `main` `952d1c1`; nothing
was run. Positions for the owner, not decisions.

- **Feasible, and full replay over the lookup.** Every write is one job in
  one transaction on one write worker, so "check the ID, else apply and
  store it" is serialized for free. The lookup would cost almost as much
  and leave the in-flight hole.
- **Home:** a nullable 16-byte column on the change row, with a partial
  unique index on (owner, request). About 40 bytes and one indexed read per
  write that carries one.
- **Kept for ever.** Change rows are never deleted; a purge keeps them, so
  the ID outlives the node.
- **Scope:** per account.
- **Same ID, different request:** a new refusal (say 409
  `request_id_reused`), judged on node and operation. A different body on
  the same node and route would not be detected.
- **Replay answer:** leaning to a small one (node ID, operation, the
  revision produced, a header marking the replay); the client then reads
  the head. It holds for a purged node too.
- **Refusals** are not remembered: a refused write inserts no change row.
- **500 and 504:** replay holds; the ID commits with the write.
- **Links** would take the ID like every other write.
- **Bulk tag rename and removal would not take it** at first: one call
  makes up to 500 change rows. The header there would be a 400.
- **Size:** one medium slice of its own, a new slice 10, smaller than the
  change feed's.
- **Not checked:** a restore from backup forgets the IDs of writes made
  after the backup.

For the client this means: bulk tag commands keep today's "call again until
none are left" recovery, and a retry that reuses an ID must send the same
body, since a changed body would be replayed silently.

## The client's review of the server's plan (2026-11-30)

The server session planned full replay as a new slice 10
(`techo/.plans/2026-11-30-slice-10-request-id.md`, uncommitted there). It
differs from the ask in three ways: the bulk commands refuse the header,
a changed body under the same ID is not detected, and there is no lookup
route. Reviewed here by reasoning only; nothing was run.

- **"A 412 with an ID is final" holds.** The lookup and the 412 are one
  job, and no copy can land later: a head only grows, and a used or purged
  ID refuses a create for ever. With "send it again" this removes the
  unresolved-send flag, the `e+1` probe, the second head read and the two
  candidate bases.
- **F1, medium: other refusals are not final.** A create refused for
  `invalid_parent` can land later from a copy in flight, after the client
  has frozen a new intent with a new ID. The new create's 412 is final,
  but the node is ours. Sending the old ID again is not a safe question:
  it may apply. The feed's `request` member answers it once drained; a
  read-only `GET /v1/requests/{id}` would answer it at once. Asked for
  again, on that ground.
- **F2, low to medium: links.** A link `PUT` that found the link there
  leaves no trace, so a late copy can re-make a link the user removed
  since. Today's hazard, not a new one; the client needs a repair pass.
- **F3, low:** an applied answer or a replay is the truth whenever it
  arrives, even after a refusal for the same ID.
- **F4, low:** a replay still needs a body that passes the pre-job checks.
- **Withdrawn:** the request ID on tag rename and removal.

What the client would keep: one durable record per frozen request with
its ID, written before the first send, and a small set of IDs that were
refused but may still land.

## Second look and the owner's rulings (2026-11-30)

The server's plan was revised with the owner's rulings and a server-side
review. For the client:

- **The lookup is in:** `GET /v1/requests/{id}` answers the change that ID
  made, or a 404 with a code of its own. A 404 means "not so far".
- **Final answers for an ID:** applied, a replay, a 412 whose `If-Match`
  names a revision the server has answered, and a 404 on a node's own
  routes for a node the client has seen. Never a link's 404. Every other
  refusal means "not at that moment".
- **The echo.** The plan echoed `Techo-Request-Id` only when an ID was
  kept or replayed, so a 412 carried none, and a client ahead of its
  server could not tell a final 412 from an older server's. The client
  asked for the echo on every answer from a route that takes the header.
  **The owner ruled that the server will implement the echo.** An answer
  without it is from a server that ignored the header: the client falls
  back to the design in [note-upload.md](note-upload.md) and
  [note-create.md](note-create.md).
- **The client never pipelines:** each step's `If-Match` is the revision
  in the previous step's final answer.
- Bulk commands refuse the header; the body, a move's parent and a
  restore's source are not judged; key and login routes ignore it.

## The server's model, the give-up rule and later answers (2026-11-30)

The server session built a model of the contract with a reference client
and explored it. What it added for the client:

- **The give-up rule, when to settle a given-up ID.** Before a merge or an
  identity decision on a node: read the head, then ask the lookup for each
  ID given up on that node. Found: it landed, and its revision is the
  base. `unknown_request` is final only if the evidence was known **before
  the lookup was asked**: for a replace, a head above its `If-Match`; for
  a create, a head that shows the node, or an echoed 412 to a create of
  that node. An earlier `unknown_request` proves nothing; ask again.
- **A refusal is final only with the echo,** a node's 404 included. An
  applied answer or a replay is true on any server.
- **The give-up rule covers replace and move too.** In the client's
  create and upload models a request is given up only after a refusal,
  so given-up IDs arise only for creates there; cancel and move are
  slice 0d's.
- **A given-up ID with no successor** (a cancelled create) is settled only
  by a lookup or the feed.
- **`request_id_reused`** is final for that ID and a client fault.
- **The echo on 401, 500, 503 and 504** is not ruled yet (the server's
  K9). Proposed: none promised. The client relies on none.
- **The lookup's 404 is always `unknown_request`** on a server of the
  slice. A plain `not_found` there means an older server.
- **A create and a replace always keep a copy** at the revision they make,
  with the stored tags. For a revision a replay named, a 404 on that copy
  means purged. A later tag rename does not rewrite the copy.

The server's traces are in [request-traces/](request-traces/), copied
2026-11-30 from its untracked `build/request-traces/` (branch
`slice-10-request-id` on `952d1c1`, uncommitted; format
`techo-request-traces/1`, described in its `scripts/request-traces.sps`).
Slice M1r1 exported them again at `6c2d7a1`, from a `git archive`
of it: the 21 files are byte for byte the same, and six new ones (slice
11's restore runs) show the mark. At `913a884`, as at `4891289`, `99b1b40`, `d05caf1`, `3a37dba`, `da5e736`, `c2e63f0`, `aab486a`, `fc17c17`, `4b829a3` and `748a236` before it, the export's
script and every library it loads are those of `6c2d7a1` (`git diff`), so
the 27 files stand. At the pin, `4e3b902`, the export's script and every library it loads are those of `99c8f03` (`git diff`). At `99c8f03`, the export's reference client takes a node's `409 wrong_state` as final, as the guide now says: `depth-trash-purge.json` differs in the end of five traces, in that client's belief alone (`unknown` to `never`), and is held as exported at the pin; the others are the same byte for byte (exported and compared, 2026-12-26).
