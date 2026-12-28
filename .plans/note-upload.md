# One Note upload

Status: **proposed**. Slice 0c of [M0](m0.md), revised after six reviews,
rebuilt in round 5 around the server's request ID, in round 8 for a server
upgraded between copies, in round 9 for given-up IDs, in round 10 for
answers that arrive late, and on 2026-12-14 for a guide with no rule 7 of
request IDs: closes the
[review's](reviews/2026-11-29/README.md) B2, B3, O1, V2 and T5 in design and
model.

Edits to an existing Note's prose, tags and title. The model starts from a
local file and a server node that agree at revision 7 with tag `work`: with
the tags property in the file, without it, and with the Note under a parent
folder. Creation has [its own machine](note-create.md). Moves, lifecycle
commands and Task commands are the [operation queue](operations.md)'s (slice
0d); this machine's Handoff, for state and parent, is the queue's
[rebase](operations.md#the-rebase-d).

**Two kinds of server fact.** Facts cited by file and line hold at the
pin, Techo `main` `4e3b902`: paths are in the Techo repository
(`docs/api.md`, `src/techo/*.sls`; `circuit` is the `vendor/circuit`
submodule at `45697ce`). They were first read at `eec26de`; slices 0g
(to `453cf48`) and M1r1 (to `6c2d7a1`), and the moves of 2026-12-06 (to
`748a236`), 2026-12-13 (to `4b829a3`), 2026-12-14 (to `fc17c17`), 2026-12-15 (to `aab486a`), 2026-12-16 (to `c2e63f0`), 2026-12-17 (to `da5e736`), 2026-12-18 (to `3a37dba`), 2026-12-19 (to `d05caf1`), 2026-12-22 (to `99b1b40`), 2026-12-23 (to `4891289`), 2026-12-25 (to `913a884`), 2026-12-26 (to `99c8f03`) and 2026-12-27 (to `4e3b902`), moved the pin and re-checked each line there. The request ID, the server's **slice 10**, is at the pin: its
contract is the guide, `docs/api.md`, "Request IDs", and what its plan
says beyond the guide is what this build does. Those facts are cited from the plan,
`techo/.plans/2026-11-30-slice-10-request-id.md` (2026-11-30), by section.
Where the plan's text and its later reviews and rulings differ, the later
ones are used.

## The request ID, as the client uses it

**The one rule for applied answers (E1).** A 200 or a replay for any ID the
client still records, its frozen request's or a given-up one, is taken,
whatever copy or token carried it: it is true on any server. For the frozen
request it is simply its answer; a refusal or 412 of another copy after it
changes nothing. A replay whose node is `null` means the node is purged: a
dead ID, late or live (E3). Dead and Stopped take nothing more.

From the plan's "The contract" and "What a client may rely on", with ruling
K7:

- **One ID per frozen request.** `Techo-Request-Id`, a lower-case UUID, on
  the PUT. It is written to disk with the request before the first send. A
  new freeze, for new content or a retry after a refusal, takes a new ID
  (the guide: "A new request gets a new ID"). The same ID is only ever sent with the same request.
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
  answer without it "may be a proxy's" (the guide, "The echo"): it is not
  Techo's word, and the client takes it as a fault
  ([below](#an-answer-that-is-not-techos)).
- **Final answers.** An answer that applied, or a replay, is true on any server
  (E1). A 412 is final only with the echo (N5), and a lookup's `unknown_request`
  only when asked after the head read (the give-up rule, the guide's "Giving a
  request up"); no answer without the echo, a 404 included (L2). A refusal is
  never final: it says only "not at that moment", and its ID is given up (D1). A
  404 says the node is gone, never whether our request landed.
- **`409 request_id_reused`** is final for that ID and the client's own
  fault: the node stops, with the error recorded. The client never causes
  one, since each freeze takes a new ID.
- **The lookup.** `GET /v1/requests/{id}` answers the change that ID made,
  `revision` and the node as it is now (`null` once purged), or a 404 of its
  own, `unknown_request`: "not so far" (the plan, J7 and K3). It takes no
  header, so it has no echo: its own code is its proof (S5). A 404 with
  another code (`not_found`, no such route) or none is not Techo's answer: a
  fault. Its 200, 400, 401 and 404 carry `Cache-Control: no-store`, so no
  cache answers the give-up rule with a stale "not so far" (the guide, "`GET
  /v1/requests/{id}`").
- **Given-up IDs.** A refused request's ID is always given up, whatever was
  answered (D1). It is never sent again while its refusal is recorded (a
  crash that loses that record sends it once more, which is safe), and is
  settled before the base moves past its `If-Match`
  ([given-up IDs](#given-up-ids)).

## State diagram

The primary path:

```mermaid
stateDiagram-v2
    direction TB
    state "Awaiting response" as Waiting
    state "Reading our write" as Fetching
    state "Reading the head" as Checking
    state "Asking about a given-up ID" as Looking
    state Compare <<choice>>
    state Decide <<choice>>
    [*] --> Clean
    Clean --> Compare: Save
    Pending --> Compare: Save
    Refused --> Compare: Save that differs from the refused request
    Refused --> Refused: A late 200 for an older given-up ID, the base still not the latest save (G5)
    Refused --> Compare: A late 200 for the refused request itself, or one that makes the base provably the latest save (H2)
    Refused --> Fetching: A late replay past r for a given-up ID: recover it (G5, H2)
    Refused --> Waiting: Retry, with a new ID
    Compare --> Clean: Latest save equals base, no given-up ID
    Compare --> Unsettled: Latest save equals base, an ID given up
    Compare --> Pending: Latest save differs
    Unsettled --> Compare: Save, a late 200, or a late replay at r, for the given-up ID
    Unsettled --> Fetching: A late replay past r for the given-up ID: read its copy, then the head
    Pending --> Waiting: Freeze with a new ID, send PUT with If-Match e
    Waiting --> Waiting: 503, 500, 504, an answer without the echo, timeout, restart or crash, the same request again
    Waiting --> Compare: 200, base is the answer, given-up IDs dropped
    Waiting --> Compare: Replay at the head, base is our write
    Waiting --> Fetching: Replay, the head moved on
    Waiting --> Checking: Echoed 412, base e
    Waiting --> Refused: 400, 409, 413, latest save is the request; ID given up
    Waiting --> Compare: 400, 409, 413, latest save differs; ID given up
    Waiting --> Dead: 404 with the echo, or a replay of a purged node
    Fetching --> Fetching: 503, 500, 504, timeout or restart, read again
    Fetching --> Checking: Our write as stored is the base
    Fetching --> Dead: a read's 404: a tombstone, then the feed's purge row
    Checking --> Checking: 503, 500, 504, timeout or restart, read again
    Checking --> Looking: The head, given-up IDs to settle (the give-up rule)
    Checking --> Fetching: The head, a given-up ID known to have landed
    Checking --> Decide: The head, no given-up ID
    Checking --> Dead: a read's 404: a tombstone, then the feed's purge row
    Looking --> Looking: Not so far, ask about the next; a fault or restart, ask again
    Looking --> Fetching: Found, or a late 200 or replay for it: that write landed at r
    Looking --> Dead: Found, purged since
    Looking --> Decide: None landed, each final
    Decide --> Refused: Rebase in a recovery begun in Refused, the latest save still refused (H2)
    Decide --> Handoff: State or parent changed
    Decide --> Compare: Merge equals latest save, rebase on the head
    Decide --> Merging: Merge changes the file
    Decide --> Review: A merge conflict
    Merging --> Compare: Apply, base is the head
    Merging --> Review: Apply meets a conflict
    Merging --> Refused: Apply in a recovery begun in Refused: the refusal goes with the merge (H2)
    Waiting --> Stalled: Budget spent, or 401
    Fetching --> Stalled: Budget spent, or 401
    Checking --> Stalled: Budget spent, or 401
    Looking --> Stalled: Budget spent, or 401
    Stalled --> Waiting: Resume, the same request
    Stalled --> Fetching: Resume, the same read
    Stalled --> Checking: Resume, the same read
    Stalled --> Looking: Resume, the same question
    Waiting --> Stopped: 409 request_id_reused, the client's fault
    Dead --> Dead: Save, nothing sent
```

`e` is the frozen request's expected revision, `r` the revision a replay or
a lookup names. Compare and Decide are choices, not states. Clean,
Unsettled, Review, Handoff, Refused, Dead and Stopped are where this machine
stops. Refused ends on a save that differs, a retry, the refused request's
own late 200, or a base the client can prove equals the latest save (H2); a late
applied answer that leaves the base short of the latest save leaves it
Refused (G5). A recovery begun in Refused ends Refused while the latest save
is still refused: a merge it makes takes the refusal with it, so nothing is
sent on its own (H2). Unsettled resumes on a save or a
late applied answer; Dead waits for
re-keying (slice 0h, [incoming.md](incoming.md#purged-with-unsent-edits-re-key-or-keep-local)). A callback whose token was retired changes nothing,
unless it is an applied answer or a replay for a given-up ID. An answer
without the echo settles nothing: see
[An answer that is not Techo's](#an-answer-that-is-not-techos).

## Durable state

SQLite holds, per node: the
agreed base `(revision, prose, tags, title, state, parent)`; the latest save;
the tag acknowledgment (raw set and canonical set); at most one frozen
request **with its request ID**, written before the
first send, and its request count; whether a send of it **may have landed**;
the refused request and the last refusal; a dead ID; the **given-up IDs**,
each with its `If-Match` and what is known of it (nothing
yet, or landed at `r`), and **the request itself as sent**, for its
recovery should it land (E2); and, for a recovery, its outcome (landed at
`r`, or never) and the head. Merging, Review and Handoff are records: they
keep the request, the head and the **true base**, and a review its reason.
Every given-up
ID's `If-Match` is the base's revision: none outlives a base advance (D2).

## Transitions

| State and event | Effect | Next |
|---|---|---|
| Any state; save | Record it. A save that differs from the refused request in any sent field frees the node, in Refused or in a recovery begun there (H2). | The same, or clean or pending |
| Pending, dispatch | Freeze prose, title, raw tags and `e` with a new ID; clear the last refusal. Send `PUT` with `If-Match: e` and the base's mark. | Waiting |
| Refused, retry | A user command: freeze a new request, with a new ID, from the latest save. | Waiting |
| Waiting, 200 | Trust it: the base is the answer. Retire the request. It took `e` to `e+1`, so every ID given up at `e` never lands: drop them. | Clean or pending |
| Waiting, 503, 500, 504 | Send the same request again, with the same ID. A 500 or 504 may have landed: the resend is replayed if so. | Waiting |
| Waiting, an answer without the echo, but a 401 | Not Techo's word ([below](#an-answer-that-is-not-techos)): a fault. Send the same request again, with the same ID; it may have landed. | Waiting |
| Any open state, timeout, restart or crash | Restart from the last durable state; a frozen request may have landed. Send the same request or read again. | The same |
| Waiting, replay, node at `r` | Our write is the head: adopt the node shown, with the prose we sent. Drop every ID given up at `e`, as for a 200. | Clean or pending |
| Waiting, replay, node past `r` | Our write landed at `r` and someone wrote after it. Drop the given-up IDs; read `GET /v1/nodes/{id}/revisions/{r}`. | Fetching |
| Waiting, replay, node `null` | Our write landed; the node was purged since. | Dead |
| Waiting, 412 | With the echo: final, this request did not land and no copy of it ever can; the base is `e`. Read the head. | Checking |
| Waiting, 400, 409, 413 | Record the refusal; retire the request; give its ID up, always (D1). | Refused if the latest save is the request; else unsettled or pending |
| Waiting, 404 | With the echo (L2): the node is gone, the ID is dead. It says nothing of whether our write landed; the request's ID stays with the Dead record. Without the echo (a router's or a proxy's 404) nothing is learnt: it is a fault, the same request goes again within the budget, and the feed's purge row decides. The models' 404 to a PUT stands for the echoed one. | Dead |
| Waiting, 409 `request_id_reused` | The client's fault: stop, recording the error. Never met: each freeze takes a new ID. | Stopped |
| Fetching, the copy | Our write as stored is the base: prose, title, stored tags; state and parent are `e`'s, which a replace keeps. | Checking |
| Fetching or checking, 404 | A read's 404 makes a read tombstone ([incoming.md](incoming.md#purges-and-a-reads-404)): the read waits; the feed's purge row then makes the node Dead, and a caught-up page with no such row makes the read again. The model takes the 404 straight to Dead, which stands for "a tombstone, then the purge row". | Waits, then Dead |
| Any read or lookup, 503, 500, 504 | Nothing learned. Send the same read again; never a `PUT`. | The same |
| Any request, 401 | Not applied. Keep the request; record why. | Stalled |
| Checking, the head, given-up IDs | The give-up rule, whatever the 412 carried: the head is past `e`. One known to have landed: read its copy; it is the true base, and no other ID at `e`, this request's included, landed. Else ask the lookup about each in turn. | Fetching or looking |
| Checking, the head, no given-up ID | Decide on the true base: our write, or `e`. | Decide |
| Looking, found | That write landed at `r`: read its copy, then the head. Drop the given-up IDs. Node `null`: dead. | Fetching or dead |
| Looking, `unknown_request` | Asked after the head read: never; drop it. Ask about the next; after the last, decide on the head. | Looking or decide |
| Looking, a 404 with another code | Not Techo's answer: a fault; ask again. | Looking |
| Looking, a fault, a restart or a resume | Ask what is still unsettled; if a late answer settled it, read that write's copy. | Looking or fetching |
| Any open state, a 200 or replay of the frozen request by an older copy | Its answer, as if live (E1): adopt, or read our write's copy. A refusal or 412 of another copy after it changes nothing. | Clean, pending, refused or fetching |
| At rest (clean, unsettled, pending, refused), a late 200 for a given-up ID | That write is the base: it took `e` to `e+1`, so the other IDs are dropped (E2). The acknowledgment from that request's own answer, as a live 200 gives it (H3, D4). Refused stays Refused while the latest save is the refused request and not provably the new base, unless the 200 is the refused request's own (G5, H2). | Clean, pending or refused |
| At rest, a late replay for a given-up ID | Recover that request, kept as sent: node at `r`, adopt it with the body sent; past `r`, read its copy, then the head, then decide (E2). Begun in Refused, it ends Refused while the latest save is still the refused request and not provably the base; a merge it applies takes the refusal with it, so the merged content is not sent on its own (H2). | Clean, pending, refused or fetching |
| Looking, a late 200 or replay for a given-up ID | The lookup's found; the lookup's own answer is then stale (D5). | Fetching |
| Waiting, checking, fetching or stalled, a late 200 or replay for a given-up ID | Marked landed at `r`; the give-up rule uses it after the 412. Refused after it, the marked write is recovered at once, its request the one that landed (E2, G6), ending Refused while the latest save is still refused (G5). | The same, or fetching |
| Merging, review or handoff, a late 200 or replay | No news: a record is reached only by Decide, with the true base known and every ID given up at `e` settled (D3, G4). It stays (E5). | The same |
| Any state but Dead and Stopped, a replay whose node is `null` | Purged: the ID is dead, whatever ID of ours it names (E3). | Dead |
| Dead or Stopped, any late answer | Nothing (E5): 0h re-keys from the file ([incoming.md](incoming.md#purged-with-unsent-edits-re-key-or-keep-local)), so no record is kept. | The same |
| Any state, a late 200 or replay for an ID no longer recorded, or naming a revision at or below the base, or a landing already known | No news (D3). | The same |
| Unsettled | The latest save equals the base, but a given-up ID's copy may still land. Settled by the next write's give-up rule, a late answer (as above, at rest), or the feed (slice 0h, [incoming.md](incoming.md#our-own-writes-in-the-feed)), which names our request ID on the change (D6). Never rests with a given-up ID known to have landed. | Unsettled |
| Dead, save | Keep the save. Nothing is sent; the node is never clean or pending. | Dead |
| Decide, state or parent changed | Hand on the true base, the head, the request and the latest save. Never PUT. | Handoff |
| Decide | Merge the true base, the latest save and the head. A conflict reviews. A merge equal to the latest save rebases: the head becomes the base, the save stays pending. Otherwise record the true base, the head and the merge. | Clean, pending, merging or review |
| Merging, apply | Merge again the recorded true base, the latest save and the head; write it into the file, keeping an omitted tags property omitted; the head becomes the base. A save since Decide is merged in; a conflict reviews. | Clean, pending or review |
| Stalled, resume | Reset the count; send again what was out; from Looking, ask what is still unsettled. | Waiting, fetching, checking or looking |

## The true merge base (B2)

The server says it. A replay or a lookup names the revision our write made,
`r`; an echoed 412 says our write never landed, so the
base is `e`. No content is compared and no copy is guessed at.

**Reading our write.** When the head has moved past `r`, the client reads
`/revisions/{r}` for our write as stored. This is a choice: the prose and
title are what we sent, but the tags are the server's folding, which the
client cannot always predict (`Server Future`). Reading the copy gives the
exact stored tags, so the merge needs no "unprovable" case, and the tag
acknowledgment for the raw tags we sent is set from it. A content write
always keeps a copy (`api.md:279-282`), so a 404 there means purged
(`node-routes.sls:1087-1092`), as a 404 on any read does: a read tombstone,
which the feed's purge row confirms ([incoming.md](incoming.md#purges-and-a-reads-404)). When the replay's node is at `r`, nothing is
read: the node shown is what our request made, and its body is ours (the
plan, "A replay's answer").

The merge takes prose and tags by [`tag_model.reconcile`](tag_model.py) and
the title as one value: changed on one side wins, changed differently on both
reviews. A remote unchanged from the base merges to the latest save. Merging,
Review and Handoff carry the true base, so the apply step and whoever
resolves a review merge from it.

## An answer that is not Techo's

Every answer of the PUT's route to a request with a good ID carries the ID
back; one without it "may be a proxy's" (the guide, "The echo"). The
models' server always echoes. The shell takes such an answer, a 200, a
412, a 404 or a refusal alike, as a `fault`: it proves nothing and settles
nothing. The same request goes again, with the same ID, within the
[budget](#attempt-budget); what the server did is not known, so it **may
have landed**, as after a send with no answer, a 500, a 504 or any restart
(a new freeze clears that). With the budget spent the Note stalls, saying how
many answers came without the echo. A `413`
for a request past the server's size limit carries no echo either (the
guide), and a proxy's has none: the shell sends it once and stops the
Note, nothing given up. A `401` is `unauthorized`, echo or none:
the guide says to read nothing from its echo. A lookup takes no header:
its own code is its proof, and a 404 whose code is not `unknown_request`
is a fault too, asked again.

There is no "head at `e`, send again" case: after a lost answer the client
sends the same request again rather than reading, and it reads only after a
412, when the head is past `e`.

## Answers

The key comes first (`api.md:1586-1587`). The body is judged before the job;
in the job come 404, 412, the state, the kind, then the props
(`node-routes.sls:85-131`). A refusal in the job rolls it back
(`node-routes.sls:142-145`). Slice 10 puts the request ID's lookup before
404 (the plan, "What the server does with it"). Slice 11, at the pin, puts
the restore mark after the lookup and before 404 (`node-routes.sls:121-125`).
A final `412` below holds within one history of the database. Since M1r2
the model's PUT carries the mark its base was read in, and an answer
showing another mark, or a `412` `restored` to a write from a base read
before the sync, holds the frozen request: the head is read again, the
lookup asked, every given-up ID's first; on the node as it was
(`Attempt.was`: the same revision, text, title, tags, state and parent) it
goes again unchanged, else it is decided as after a final `412` from that
node ([restore-mark.md](restore-mark.md)). Whatever meets the hold but its
own answers (a timeout, a fault, a `401`, a save, a late answer, a second
restore) leaves it held, and the hold starts again from the head read
(M1r4), except while a given-up write found landed has its copy read: that
read goes again. Its own `200`, showing the mark synced to, settles it as
any `200` does, and a given-up write found landed before a sync is asked
again after it (the M1r4 review). A record (merging, review,
handoff) the sync meets keeps nothing read under the old mark: it is held
and reads its head again. An answer of the database the restore replaced
settles nothing; no mark is taken from an answer either: one showing
another mark settles nothing and a sync falls due, whose own
read, sent after it, decides: the mark synced to (that answer was late),
the first, or a restore (the sync is the client's, `techo-machine-sync`;
the Note takes `restore-learned`). While a sync is due no answer settles
anything, whatever mark it shows (the M1r2 review, round 3): each is set
aside, its request still out. A `412` `restored` that shows no mark brings
a sync when the copy carried the mark synced to, and holds the request
when its base was read before the sync. The sync's read that shows no mark
goes again within the attempt budget, then the sync stalls for the person.
Every base the model holds was read with a mark, and every PUT carries one
(the guide, rule 2: "A client that keeps marks never sends a write without
one").

| Answer | Codes | What it proves | Client | Server |
|---|---|---|---|---|
| 200 | | Applied, at `e+1` | Trust; base is the answer | `node-routes.sls:787-793` |
| 200, replayed | | Our write landed at `r` (slice 10) | Adopt, or read `r` and the head | the plan, "A replay's answer" |
| 400 | `invalid_request`, `invalid_json` | Not applied: judged before the job, or in it after 404, 412, `wrong_state` and `kind_fixed` for props only another kind takes | Refused | `node-routes.sls:106-128`, `node-routes.sls:763-766`, `api.md:1558-1574` |
| 413 | `payload_too_large`, `props_too_large` | Not applied: before the job, or `props_too_large` in it after the same four | Refused | `node-routes.sls:106-128`, `node-routes.sls:763-766`, `api.md:1553-1554` |
| 404 | `not_found` | The node is purged, or never this account's; nothing of whether our write landed (L2) | Dead: nothing more is sent (O3) | `nodes.sls:425`, `node-routes.sls:188-190`, `api.md:338-339` |
| 409 | `wrong_state`, `kind_fixed`, `status_fixed` | Not applied; the revision matched | Refused | `nodes.sls:640`, `node-routes.sls:126-128`, `api.md:329-333`, `api.md:716-719` |
| 409 | `request_id_reused` | The ID is on another change (slice 10) | Stop, recording the error: the client's fault, never met | the plan, "What the server does with it" |
| 412 | `precondition_failed` | With the echo: did not land and never will | Read the head | `nodes.sls:432`, `api.md:195-199`; the plan, rule 4 |
| 412 | `restored` | The mark sent is not the database's: nothing written, no ID kept; not final (slice 11) | Hold the request: read the head, then the lookup ([restore-mark.md](restore-mark.md)) | the guide, "The restore mark" |
| Any but a 401, without the echo | | Nothing: not Techo's word | A fault: send the same request again ([above](#an-answer-that-is-not-techos)) | the guide, "The echo" |
| 401 | `unauthorized` | Not applied: the key is judged first | Stall; resume sends the same request | `node-routes.sls:87`, `node-routes.sls:121-122`, `api.md:1586-1587` |
| 503 | `unavailable` | Not applied: the database refused before the job ran, or the worker's queue was full or it stopped before the job ran | Send the same request again | `transaction.sls:137-145`, `doorway.sls:594-629`, `app.sls:78-80`; circuit `src/circuit/worker/machine.sls:271-288`, `414-431`, `src/circuit/worker/shell.sls:655-677` |
| 500 | `internal` | Maybe applied: the answer is built after the commit | Send the same request again | `app.sls:80`, `auth.sls:218-219`, `auth.sls:338`, `node-routes.sls:74-75`, `transaction.sls:159` |
| 504 | `timeout` | Maybe applied: a running write is never interrupted | Send the same request again | `app.sls:23-26`, `app.sls:81`, `doorway.sls:29-30`, `api.md:1598` |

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
save already differs at the refusal, the node goes straight to Compare.

**No refused content goes out on its own (H2).** While the latest save is
the refused request, nothing the client makes by itself is sent: a recovery
begun in Refused (a late replay for an older given-up ID, or a refusal that
finds a given-up write landed) that merges a peer's change into it carries
the refusal over to the merged content, which stays Refused on the new base.
A save that differs frees the node, in Refused or during that recovery, so
`a`, `b`, `a` is a retry either way. Refused is moot once the client can
prove the base equals the latest save (a late applied answer, or a
recovery's head), its tags by the acknowledgment: the node is clean. Where
it cannot prove it (the tags omitted, then re-added, with no
acknowledgment), it stays Refused, and a retry sends an identical write:
accepted. A crash that loses the record of a refusal loses the give-up with it:
the request is sent again, with its ID, which is safe (Rule 2: a refusal
stores nothing).

In the model, the client's 409 comes from a stand-in save the server refuses
as `kind_fixed`; the server answers `wrong_state`, judged first, for a
replace of a trashed node at its If-Match, which the client never sends,
because the base is never trashed.

### Given-up IDs

**Always given up (D1).** A refused request's ID is given up whatever was
answered: a copy may still be out; validation may loosen across deploys, so
a refused copy can land later (the model's looser deploy takes the body it
refused as too large); and a proxy or a transport retry can send
one PUT twice. It is never sent again. The normal path costs nothing: the
next write that lands drops it.

**None outlives a base advance (D2).** Every given-up ID's `If-Match` is the
base's revision `e`. Before the base moves past `e` (a 200, a replay, a
rebase, an apply), every ID given up at `e` is settled:

- **pruned as never, for free,** when a write of ours is known to have taken
  `e` to `e+1`: a 200 or replay for this request, or a lookup that finds, or a
  late 200 or replay for, another ID. Only one write can take `e` to `e+1`;
- **landed at `r`,** by a lookup's found, a late 200 or a late replay: that
  write is the true base, its copy read if the head is past it;
- **never,** by the give-up rule: the head
  is read past `e` first, then the lookup
  answers `unknown_request`.

**The give-up rule** is the server model's reference
client's rule, adopted here. It runs after every 412 of a
successor at `e`: the head is past `e`, so no copy at `e`
can land any more.

**Late answers (E1 to E5, D3, D5).** A 200 or replay for an ID the client
still records is taken, by any copy (see the transitions):

- for the frozen request, it is its answer, as if live (E1);
- at rest (clean, unsettled, pending, refused), a 200 is the base, and a
  replay recovers that request: the client keeps each given-up request as
  sent, so it adopts the node at `r` with that body, or reads the copy at `r`
  and the head and decides (E2). A node never rests with a given-up ID known
  to have landed; a refusal of a request that is out while one is marked
  starts that recovery at once, its request the one that landed (G6). Refused
  stays Refused while the latest save is still the refused request and not
  provably the base: refused content is never sent again on its own, only
  after a differing save or a retry (G5, H2). The refused request's own 200
  ends it, with that answer's acknowledgment (H3);
- in Looking it is the lookup's found (D5); while a request is out, it is
  marked for the give-up rule;
- a record (merging, review, handoff) already knows its true base: a late
  answer is no news to it, and it stays (E5, G4);
- a replay whose node is `null` is a dead ID, whatever ID of ours it names
  (E3); Dead and Stopped take nothing (E5): re-keying (0h, [incoming.md](incoming.md#purged-with-unsent-edits-re-key-or-keep-local)) starts from the
  file, so no record of the landing is kept.

One for an ID the client no longer records, naming a revision at or below
the base, or a replay repeating a landing it knows, is no news (D3).

**The acknowledgment (D4).** The tag acknowledgment pairs a request's raw
tags with their stored form, so it comes only from that request's own answer
or copy. A given-up request's copy gives the base, never an acknowledgment
for its successor.

**Unsettled (D6).** A node whose latest save equals the base while an ID is
given up is not clean: a copy may still land, after a looser
deploy. It is settled by the next write's give-up rule, a late answer (which
recovers the write at once, E2), or the feed (slice 0h, [incoming.md](incoming.md#our-own-writes-in-the-feed)), which names our
request ID on the change. Its landed write is ours, never merged as a
peer's. The shell does the feed's part by the lookup (M4a2b): once the feed
shows the node past every given-up `If-Match`, under the mark synced to and the
base was read under, a poll runs the give-up rule with no write of its own. A
revision shown before a restore proves nothing after it
([one-note.md](one-note.md#the-give-up-rule-from-rest-m4a2b)). While the node
stays at the `If-Match`, nothing is asked.

**A review's resolution or a hand-off drops the IDs.** The give-up
rule read the head past `e`, so no copy can land later, and the
human (or the queue's [rebase](operations.md#the-rebase-d)) judges
the content.

**Assumptions.** A cached lookup 404 would defeat the give-up rule;
the lookup's answers carry `Cache-Control: no-store`, which the guide
promises ("`GET /v1/requests/{id}`").

**A dead ID.** A 404 to a replace, with the echo, means it was purged
(`api.md:338-339`): every later request to the ID is a 404. A replay whose
node is `null` says the same. A 404 to a read makes a read tombstone, and
the feed's purge row makes the node Dead ([incoming.md](incoming.md#purges-and-a-reads-404)); the model takes that read's
404 straight to Dead, standing for both. The node goes to Dead: nothing more is
sent, whatever is saved; it is never clean or pending, and waits for
re-keying (slice 0h, [incoming.md](incoming.md#purged-with-unsent-edits-re-key-or-keep-local)).

## Agreement

- **A 200 is trusted** without comparing. Its tags, props and state are the
  server's own forms.
- **A replay is trusted.** The node shown carries the server's forms; its
  body is ours.
- **Tags are sets.** Raw lists compare as sets too, so reordering or
  repeating a name is not an edit and sends nothing (T5,
  `tag_model.same_raw`).

## Lifecycle and parent (O1)

A version is `(revision, prose, tags, title, state, parent)`. A head is
adopted or merged only when its state and parent equal the base's. Otherwise
the machine first learns the true base, so the handoff carries it with the
head, the request and the latest save. Both machines decide in one order:
state and parent first (hand off), then the merge. A trashed node is never a
base, and no PUT goes to one (`nodes.sls:640`, `api.md:329-330`).

## Attempt budget

At most **4 requests** for one frozen request between resumes:
the first PUT, resends, reads of our write, head reads and lookups alike.
The next request stalls instead, as does a 401. The request stays frozen,
since a send may still land. A resume (a user command, re-authentication or
a back-off, all the scheduler's or slice 0f's) resets the count and sends
again what was out. The model's budget is small to reach Stalled;
production picks its own.

## Local pre-checks

Refuse these before freezing, with the error shown on the save. No code yet.

| Check | Limit | Server |
|---|---|---|
| Node ID | UUID version 7, RFC 9562 variant | `nodes.sls:96-105`, `api.md:166` |
| Request ID | A lower-case UUID, one per frozen request | the plan, "The header" |
| Title | At most 1,000 characters (code points) | `nodes.sls:77-79`, `nodes.sls:330`, `api.md:170` |
| Body | At most 1,048,576 bytes of UTF-8 | `nodes.sls:69-71`, `nodes.sls:335-342`, `api.md:171` |
| Whole request | At most 2,097,152 bytes of JSON | `nodes.sls:73-75`, `api.md:1553`, `api.md:1592-1594` |
| U+0000 | Not in the title or the body | `nodes.sls:240-245`, `nodes.sls:331`, `nodes.sls:336`, `api.md:178` |
| Content type | 1 to 255 of U+0020-U+007E, with a `/` | `nodes.sls:214`, `nodes.sls:247-257`, `api.md:172` |
| Props | At most 4,096 bytes of the client's own canonical text, for kinds whose form it knows | `props.sls:23-28`, `props.sls:47-50`, `api.md:591` |
| Tag count | At most 50, counted as sent | `tags.sls:54-57`, `api.md:854` |
| Tag length | At most 256 characters as sent; 64 once stored | `tags.sls:58-66`, `api.md:847` |
| Tag characters | None of the server's written-out lists (controls, line breaks, noncharacters, invisible, private use), and not empty or only spaces; slice 0g, [tags.md](tags.md#proven-refused-unproven) | `chars.sls:26-38`, `chars.sls:53-63`, `chars.sls:65-98`, `chars.sls:100-107`; the guide, "Tags" |

The cap is on the server's stored text (`props.sls:23-28`), which the client
cannot compute for a Contact; there the server's 413 is the check. The stored
tag length needs the server's folding. The fixed lists of refused
characters, U+FE0F among them (`chars.sls:88`, `api.md:863-865`), do not:
folding keeps every listed character, so slice 0g checks them on the raw
word. Since a later Techo may take what this one refuses (the guide, "What
can go wrong with a node"), that check never decides alone: "send anyway"
marks that word of that node, durably, and while the word stays in the
node's tags freezes and resends skip the lists for it
([tags.md](tags.md#proven-refused-unproven), G1). A
replay needs a request that passes the checks before the job (the plan, rule
3): the frozen request already passed them once.

## Executable verification

Run `python3 -B .plans/check-note-upload.py`. The [model](check-note-upload.py)
keeps a pure client apart from a server that judges as the pin does, with
slice 10's request ID, and that records which request
made each revision. It echoes the ID on every answer its PUT route makes.
It may be **deployed again with looser validation** once, on the same
data, IDs kept (the given-up run, and the seeds built for N2): it then
takes the body it refused as too large. The model drops,
reorders and fails requests freely, holds several copies of one request on
the wire, and a crash can return the client to its state before its last
request went out. It prints:

| Run | Depth | Explored |
|---|---|---|
| With the ID, every peer action, refusal and fault | 5 | 92,219 states, 252,382 transitions |
| With the ID, two peer actions | 4 | 14,814 states, 41,000 transitions |
| With the ID, three peer actions | 3 | 6,919 states, 11,888 transitions |
| Mid-flight, two peer actions and every fault | 4 | 100,806 states, 291,044 transitions |
| Given-up IDs mid-flight, two peer actions and every fault | 3 | 70,042 states, 168,934 transitions |
| A backup and a restore, one peer action, refusal and every fault | 4 | 72,348 states, 256,493 transitions |
| Records across a restore, a peer action each side and every fault | 5 | 94,204 states, 400,095 transitions |
| A late refusal of an old copy after the hold released its request, every fault | 5 | 650 states, 1,265 transitions |
| A proxy that strips the mark from the sync's read, or from every answer, across a restore, every fault | 7 | 229,492 states, 944,276 transitions |
| A hold met by a timeout, every fault, a save, a crash or a second restore | 6 | 81,682 states, 364,257 transitions |

The restore run (M1r2, [restore-mark.md](restore-mark.md)) starts from seven
seeds before a `techo restore`: the backup at the start; the server
review's case, a backup holding our write whose answer was lost (never
called lost, never applied twice: a replay showing the new mark); our write
landed after the backup, its 200 delayed and a copy out (the M1r2 review,
round 3); our write
answered after the backup, so the restore loses the base; a 412's head
read out; a given-up ID with its successor out; and both sides of the
restore, a copy answered before it and one served after, in either order;
refused saves are explored
too (a retry after a refusal meets the old mark). After the restore each
transition is held to the mark's checks (restore-mark.md, "Verification"),
not the one lineage's oracle, and the restore paths are counted: sent again
as it was, a replay or a lookup finding the backup held it, lost to the
restore and decided. Every run before it ends as before the mark. The
M1r2 review's case gets a run of its own: three records (merging, review,
handoff) decided on a head the restore undoes, a copy of their request
still out, a peer action before the backup is restored and one after. A
run starts from a late refusal of an old copy after the
hold released its request: the one that reaches rule 5's finality check.
The last (M1r4) starts from a request held after a restore, its head read
out or its lookup, and meets it with every fault, a timeout, a save of
each field, a crash and a second `techo restore` from the same backup:
the request stays held and its head is read again. It found one slip,
now fixed and a named spec: a crash that lost the hold's release, its
request already sent again with the new mark, left the request held
after that copy's own `200` was adopted, and a save made meanwhile was
then sent while held.

All checks passed in every run, and recovery reached clean, unsettled,
refused, review, handoff, dead or stopped from every explored state within
32 steps, each step checked. Attempt budget 4 requests between resumes; a
request is sent only while fewer than 2 messages, requests and answers
together, are on the wire. The run takes about four minutes in the
container. **Reviews by reason**, as printed:

| Run | Reviews |
|---|---|
| Every peer action, refusal and fault | 3,680 prose, 859 title, 2,036 normalization |
| Two peer actions | 915 prose, 300 title, 604 normalization |
| Three peer actions | 183 prose, 62 title, 136 normalization |
| Mid-flight | 7,313 prose, 623 title, 1,756 normalization, 1 normalization and needless |
| Given-up IDs | 7,611 prose, 783 title, 1,248 normalization |

"Needless" means the merge from the true base would not have conflicted.
Every decision is the oracle's: in the first run, 28,299
applied, 1,608 replayed, 2,919 applied late (an earlier copy's answer, E1),
8,623 rebase, 13,083 merging, 6,304 handoff; in the given-up run,
15,743 late applied answers that moved the base. Slice 0g's
[review rule](tags.md#when-a-tag-difference-goes-to-review) turned
normalization reviews into merges: the first run had 4,796 before it.

**Bounds.** One server, which keeps slice 10's contract and echoes the
ID. Seeds: tags kept,
omitted, and a parent folder, each with its base's mark held. Local saves: prose
`A`, `B` and the original, and stand-ins for an oversized body (413 before
a looser deploy, the route's own, echoed)
and a replace naming another kind (409); title `Mine` and back;
tags cleared, `Work Space`, a name the client cannot fold (`Server Future`),
an emoji with U+FE0F (400), and the property dropped. Peer actions: the same
edit, another edit, tag writes (`office`, and the client's own `work-space`
and cleared), title writes (`Theirs`, and the client's own `Mine`), a revert,
a restore of revision 7, trash, move, purge, a bulk tag rename. A peer
purges only a trashed node, at its revision plus one (`docs/api.md:313`;
every change of state takes a revision, `docs/api.md:175`): a purge of an
active node is a trash then a purge, two revisions. Answers to every request:
401, 503, a 500 not applied, a 504 (applied for a PUT); to a PUT also 200, a
replay, 412, 400, 404, 409 and 413; to a lookup, found or not so far.
The runs with two and three peer actions have no faults and no refused
saves. The mid-flight run starts from six traces: a resend of a write that
landed under a later head, reading our write (with tags it cannot fold),
checking after a final 412,
one request from its budget, omitted tags, and N2: a replace
refused while a copy was out, landed after a looser deploy, its
successor's echoed 412 answered. The given-up run starts from fifteen, each
just before a step a review found wrong: N2 with the given-up write's 200
kept, late; N2 with the successor's tags another set; that 200 late while a
successor, its send unresolved, is out; the give-up rule for a
successor whose every send was answered; a proxy's duplicate of the given-up
write on the wire after its first copy landed (a late replay); two IDs given
up at once; an unsettled node with a copy out; Refused with the given-up
write's 200 on its way; two IDs asked in turn;
two IDs given up, the first landing after
a **looser deploy**; reading our write's copy while an earlier copy's 200 is on its
way; two IDs given up, the newer landing and replayed at rest; the server
session's four IDs: x1's tag edit merged into x2, x2 given up and landing
after a looser deploy, its 200 late, a peer removing the tag, x3 out (x1's
edit must be in the history once: a named spec holds that it is); two kept
requests of different tags, both 413, the older landing after a looser
deploy, its 200 on its way (an acknowledgment only from its own tags); and
two 413s that differ only in title, the older landing (Refused stays). That
run also has refused saves, a proxy's duplicate of any given-up PUT as an
event, and the looser deploy: the server deployed again with looser
validation, once, on the same data, IDs kept, so a given-up ID can
land. Depths are cut to keep the run near four and a half minutes; seeds and
actions are not. The mid-flight run is at depth 4
again (round 10 had cut it to 3, losing a review kind and three late-answer
branches); the given-up run stays at depth 3 (the review's duplicate run at
depth 4 took 141 seconds). Recovery from every state reached drains each
trace to its end, checking every step.
Stopped is never reached (the client never causes `request_id_reused`): a
spec holds that it takes nothing.

**Ground truth, and where the checks read the client.** The oracle reads
the model's own record of the wire and the world: the writes the server
applied and the request ID of each, the requests sent under each ID, the IDs
whose refusal the client took (given up), and these, kept from the answers
the client takes (its live answers, and the applied answers E1 takes by any
copy):

- **known**: the IDs such an answer settled: a 200, replay or found names the
  one write that took its `If-Match` to the next revision, so every ID of
  ours at that `If-Match` is known; an ID's `unknown_request`, asked
  after a head read past its `If-Match`, is known never;
- **seen**: the revisions whose content reached the client, from its live
  answers and from the applied answers it takes for its request or a
  recorded given-up one;
- **shown**: the IDs an answer delivered to the client showed landed;
- each lookup asked and whether a head read past its `If-Match` came first,
  and the head the latest read answered.

Also: the IDs the client has concluded will never land, the requests
counted since a freeze, resume or crash, the write tokens no "not applied"
answer has settled while deliverable, whether a restart has happened since,
whether the client took an answer showing a purge (or was delivered any
replay of a purged node). A crash rolls back the
records the lost transitions made, `shown` among them. The true base, the head and the tag
acknowledgment are computed from these, and so are the give-up rule's checks: a
decision is a base move or the start of a record, judged from the ghosts,
not from the client's own marking. Where a check reads a client field, it is
a check of that field: the path the client chose (its outcome and "may have
landed"), held to the ghosts; its given-up IDs, held to D1 and to "no
resting state holds a landed mark"; its acknowledgment, held to the
server's own folding.

**Slice 10's properties**, named as in the server's plan ("The protocol,
modelled and verified"), each a check on every transition:

| | Property, as the check names it |
|---|---|
| S1 | No request changes the server twice; an ID is kept on the change it made. |
| S2 | A final belief is true; an ID believed never to land never does. |
| S3 | A write of ours names a base the client has seen, and so does one that applies. |
| S5 | A 412 is final only with the echo (a refusal is never final, D1). |
| Rule 2 | A refusal stores nothing. |
| The give-up rule | No merge, adopt, rebase or hand-off while an ID given up at the base is unsettled; `unknown_request` is final only if asked after a head read past its `If-Match`. |
| D1, D2 | A refused request is given up; every given-up ID's `If-Match` is the base's revision, and, from the ghosts, no given-up ID the client was not shown settled is below the base; a given-up ID is never sent again; a lookup asks only about a given-up ID. |
| D6 | Our own landed write is the base, never merged as a peer's. |
| E1 | A refused request was not applied, as far as the client was told: never refused for an ID whose applied answer it was shown. |
| E2 | No resting state holds a given-up ID known to have landed; unsettled only while no given-up copy was shown to land. |
| G5, H2 | No write is sent while a refusal of the latest save stands with no save or retry since (the refusal rolled back with a crash that loses it); Refused never rests where the client can prove the base equals the latest save, its tags by the acknowledgment. Where it cannot, it stays Refused, and a retry sends an identical write: accepted. |
| G6 | A given-up request is the request only of its own recovery. |
| E3 | A dead ID gets no request: the purge shown by an answer the client took, or by any replay of a purged node. |

S4 is the create machine's. **No guessed `If-Match`:** the upload machine
starts only from a base a server answer gave (Established, for a new Note),
and every write names a revision the client was shown (S3, `m.data.expected
in before.seen`). And ours: an ID is never sent with two different
requests; every PUT carries a mark (rule 2); a review is only a merge
conflict (prose, title, or the tag merge's
own normalization and cap). The variants V1, V3 and V6,
and the mutants of each round, are each killed by a named spec or one of
these checks: see the [mutation record](tag-model-mutations.md).

**Safety, on every transition:** saves survive; the frozen request never
changes; the base is in the server's history, never moves back, and is
never trashed; no PUT expects a trashed revision; between resumes no
request makes more than 4 requests, counted on the wire, and a resume resets
the count; a faulted read is sent again as the same read, never a PUT; only
a 401 stalls for authentication; a restart or crash marks a frozen request
as possibly landed, and while reading or stalled the client's record equals
the ghost's; a refusal is recorded only from its answer; Refused holds only
while the latest save is the refused request; a dead ID gets no request and
stays dead; apply writes the oracle's merge, takes the head and keeps an
omitted tags property omitted; clean means the server agrees when no peer
wrote, and never for a dead ID; and in clean, no PUT on the wire can still
land, by this deploy or by a looser one.

**Precision, on every recovery decision (V2 of the 2026-11-29 review).** The
oracle is ground truth: the model's server records which request made each
revision. The true base is the revision a request of ours with the same
`If-Match` made, else `e`. The client must match it
exactly, with no exception: a replay's base is our write, our copy is the
true base, and adopt, rebase, merging, review and handoff each equal what
the merge from the true base gives. **The oracle finds no wrong merge at
these bounds**, and one needless review: a normalization review in the
mid-flight run, where the client cannot know the folding the server
stored.

The server half is also held to the Techo server's own traces (its slice
10 model, whose server steps are the server's pure functions):
[check-request-traces.py](check-request-traces.py) replays them, a wrong
client's reused ID included, and compares
each answer (with `node_revision`), lookup, head read, end node and the
request ID on each change. It prints what the traces it follows only in part
leave uncompared.

The traces that broke earlier rounds are named regression cases in
[check-tag-nodes.py](check-tag-nodes.py) (`OutgoingTests`); so are the
fifth review's scripts. They assert what
the server and the file end with and what was sent. Mutants of this model
run against the whole suite: [mutation record](tag-model-mutations.md),
317 mutants: 316 killed, 1 survived.

## Open

- **The request ID is at our pin,** `4e3b902` (since slice 0g's `453cf48`;
  moved again in M1r1 and on 2026-12-06). The guide describes no Techo
  older than its first release, and this client runs against none: an
  answer without the echo is a fault ([above](#an-answer-that-is-not-techos)).
- **The restore mark is at our pin** (the server's slice 11); this model
  takes it since M1r2 ([restore-mark.md](restore-mark.md)): one backup and
  one `techo restore` a run, a server that shows the mark from the start, a
  client holding it; the shell takes
  it in M1r3.
- **One looser deploy.** Validation only loosens across the model's
  redeploy; a deploy that tightens it is not explored.
- **A given-up ID with no successor** (the user reverted after the refusal)
  leaves the node unsettled, not clean: a copy may still land. Nothing is
  sent for it; the next write's give-up rule, a late answer or the feed's request
  ID (slice 0h, [incoming.md](incoming.md#our-own-writes-in-the-feed)) settles it. Until then the mark stays visible.
- **The echo on faults** is said by the guide ("The echo"): none on a
  500, 503 or 504, the router's own 404 or 405, or a request unreadable or
  past the size limit; nothing is read from one on a 401. The models give
  these none; the shell takes a 401 as `unauthorized` and the rest as
  faults.
- **A restore from a backup** undoes a "final" answer (the plan, rule 7). The
  mark tells the client at its next answer, and the feed's `410` at its next
  page; the per-node machine settles its held request (restore-mark.md), and
  incoming settles the base ([incoming.md](incoming.md#settling-after-a-rebuild)).
- **O3, re-keying:** a 404 retires the request and records the dead ID. What
  happens to the Note and its links is slice 0h's ([incoming.md](incoming.md#purged-with-unsent-edits-re-key-or-keep-local)).
- **Handoff**, for state and parent, is the operation queue's
  [rebase](operations.md#the-rebase-d) (slice 0d); incoming apply is slice
  0h's ([incoming.md](incoming.md#applying-a-node)). The rebase takes an archived head and goes on writing.
- **Props and the content type** are not modelled: a Note's `at`, and a
  peer's change of content type, which this machine would overwrite. Slice
  0e defines both.
- **Unverifiable tags** review only where the remote removed a base tag
  ([tags.md](tags.md#when-a-tag-difference-goes-to-review), slice 0g's
  rule 5). After our own write the stored copy settles them.
- **Authentication** (what resumes after a 401) is slice 0f's.
