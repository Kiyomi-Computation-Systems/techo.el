# Production worker and feed integration

Status: **proposed**. Its milestone table is superseded by
[milestones.md](milestones.md), the re-cut of [M0](m0.md) slice 0l; the
module, storage and feed contracts below still stand.

Prepared 2026-11-28. This is the implementation sequence after the
[incoming-write verification](incoming-write-verification.md), not a claim
that a production worker exists. The requirements are the accepted
decisions in [sync.md](sync.md) and [tags.md](tags.md), the accepted
sections of [org-format.md](org-format.md) (Tags, Contacts), and the
owner's decisions recorded in [m0.md](m0.md) and the M0 designs; where an
older text disagrees, the later decision holds. Module boundaries, storage
names and scheduling choices below are proposed implementation decisions.

Amended 2026-11-29 for [Techo's decided slice-8 contract](feed-contract.md).
That correction supersedes the original target-cursor requirement,
revision-only body fetching and refresh-only handling of link events.

## Current evidence and dependency gate

Production code exists since M0 slices 0j and 0k: the machine tables and
a shell that runs one Note ([one-note.md](one-note.md)), its records in
SQLite since M1a ([store.md](store.md)).
Under it are the probes under `.plans/`: 73 incoming-write ERT specifications,
its [mutation record](incoming-write-mutations.md) (110 mutants: 109 killed, 1 survived), six process-crash checkpoints and a live tag-only HTTP
write/recovery case; slice 0i's [local boundary](local-boundary.md) is under it. These establish bounded behavior; they do not establish
general serialization, feed ingestion or editor responsiveness.

The sibling Techo checkout was first inspected at
`2f0075a4b77ed54deb292384b9704f883aa99d6e`, on `slice-7b-search` (historical:
that commit is on no branch now). The server pin is `913a884`, `main` after
slice 13, the OpenAPI description, and the guide's changes of its PRs #42
to #58; the guide stays the contract ([server_pin.py](server_pin.py)).
Its [API](../../techo/docs/api.md),
[routes](../../techo/src/techo/node-routes.sls),
[store](../../techo/src/techo/node-store.sls) and
[migration schema](../../techo/src/techo/migrations.sls) provide current-node
reads, conditional writes, flat paged lists and transactional change rows.
Slice 8 added `GET /v1/changes` and is merged at the pin. The
[contract record](feed-contract.md) holds what the client relies on. Slice
0k's `make check-e2e` runs a client against the real feed at the pin
([one-note.md](one-note.md#the-feeds-wire-facts-through-http)).

| Boundary | Available now | Work before production use |
|---|---|---|
| Current node | Full JSON, including canonical tags and revision | Validate identity, preserve full JSON and unknown props, project supported kinds |
| Initial discovery | Active flat list, ID order, `items`/`next`, without bodies | Durable list checkpoint and current-node obligations; preserve occupied paths |
| Content writes | Conditional PUT, complete success JSON | Frozen requests, late-callback fencing, reconciliation and incoming/outgoing exclusion |
| Revision history | Some revisions have no snapshot | Recovery always reads the current node |
| Changes | Opaque cursor/sequence/current-head feed, merged in slice 8 | Verify real routes, atomic page ingestion and rollback behavior |
| Links | Ordered edge payloads in the feed; revisions unchanged | Apply deltas independently; refresh legacy/null payloads and first non-create discoveries |
| Org application | Guarded controlled images, real save and SQLite recovery | General projection, save-hook coordination, file failures and resolution application |

M1–M3 below can proceed with an injected transport and the current HTTP API.
M4's real feed adapter and M5's complete cutover require the built server routes.
A list download without verified replay is a staging operation, never a claim
that incremental tracking is established.

## Ownership and module contracts

Use one production SQLite database and one active local worker per configured
server/account scope. Confirm the account ID through `GET /v1/account` before
network work; a replacement key for the same account keeps the scope. A key
for a different account cannot resume its cursor or operations. Keep secrets
in the configured credential provider, outside durable operation payloads and
diagnostics. Persist the server identity and account ID with every database.

An exclusive local ownership lock must reject a second Emacs worker for the
same database. An expired timer or SQLite transaction alone cannot fence an
old process's later file write. Do not automatically take over an ambiguous
live owner. Separate scopes also need exclusive ownership of their managed
files: overlapping trees/capture files must be rejected or explicitly resolved
before either worker can apply changes.

Start with local regular files and Emacs with native SQLite. Emacs 30.1 is
the floor (decision I10, [identity.md](identity.md#the-floor)); 30.2 is the
version tested. Check capabilities on startup.

**SQLite floor, decided 2026-11-29: 3.39.3**, the version the pinned
container's Emacs 30.2 links. Emacs links `libsqlite3` at build time and has
no runtime choice, so a user gets whatever their Emacs was built with; the
client targets that, not the newest release. The store's startup check reads
`(sqlite-version)` and refuses anything older, naming both versions. The
schema and queries use nothing added after 3.39 (JSONB, 3.45, is out). The
container stays on the stock build: a newer SQLite means rebuilding Emacs,
and would let later features in untested against the floor. Evidence on a
newer SQLite, if wanted, is a second manifest run beside the default. Remote file handlers and multiple simultaneous file owners require
separate support. Resolve path aliases when checking shared-file ownership.

| Proposed module | Responsibility and boundary |
|---|---|
| `techo-store.el` | Versioned schema, short transactions, owner/session fencing, restart recovery and rebuild-safe durable state |
| `techo-org.el` | Read a node into a typed local value; prepare/apply guarded projections; report unsupported or invalid content without rewriting it |
| `techo-merge.el` | Pure base/local/remote decisions, including canonical tag sets; no network or file side effects |
| `techo-http.el` | Asynchronous bounded transport, validated response decoding, request identity and cancellation; injectable in tests |
| `techo-worker.el` | Eligible work selection, per-node exclusion, file reservations, retries, recoverable effects and status |
| `techo-feed.el` | Server-specific cursor/page adapter, atomic page acceptance and bootstrap handoff |
| `techo.el` | Configuration, enable/disable, hooks, explicit commands and quiet status |

Production modules must not load `.plans/` fixtures or their synthetic IDs,
database seeds and child-process helpers. Move verified behavior behind these
interfaces with tests against the production entry points. Keep the probes
as independent historical evidence.

Transport callbacks carry `(scope, session, operation, request-token)` and
recheck all four before effects. Stopping/reconfiguring a worker invalidates
its session before canceling timers/requests. Cancellation does not prove a
remote write failed: retain its frozen attempt for current-node recovery.
Restart never recreates an incoming file-write permission from a saved intent.

The supervisor composes the existing per-node machines; it does not replace
them with one account-wide upload state:

| Supervisor state/event | Guard and effect | Next state |
|---|---|---|
| Disabled → enable | Acquire scope/file ownership; open/migrate SQLite; allocate session; recover durable work without recreating apply permission | Recovering |
| Recovering → ready | Establish local recovery disposition; verify account before HTTP dispatch | Running |
| Running → credentials rejected | Retain operations; stop network dispatch; local saves/indexing continue | Awaiting credentials |
| Awaiting credentials → replacement | Verify same account and invalidate old request tokens before resuming network work | Running |
| Any enabled state → disable/reconfigure | Invalidate session first, cancel callbacks/timers, clean up reservations; retain ambiguous requests/intents | Disabled |
| Enable → ownership failure | Open no competing writer; report owner/scope conflict | Not owner, retrying ([identity.md](identity.md)) |

Per-request backoff, deferred files, reviews and a blocked feed are work states
inside Running. They must not suspend unrelated eligible work. Startup without
connectivity still permits local indexing; its pending identity verification
prevents network dispatch until the account can be checked.

## Durable state and transaction boundaries

Use explicit schema migrations and refuse a newer unknown schema. An index
rebuild may replace derived locations/search entries, never sync state.
The table names below define responsibilities, not final SQL DDL.

| Durable record | Required contents |
|---|---|
| Scope/checkpoint | Server/account identity, schema version, session serial/cache epoch, opaque feed cursor and consumed seq, bootstrap mode/start/list position, optional progress target |
| Node base | Full accepted server JSON and revision, canonical tags, supported projection and schema version, lifecycle state |
| Observation/body cache | Current bodyless head with snapshot; body text and supplying GET revision; source provenance when assembling a full target |
| Local node | ID/location, latest saved generation and typed value, raw field presence, observed file identity, missing-local marker |
| Outgoing attempt | Operation identity, frozen request bytes and field presence, precondition, submitted generation, raw/canonical correspondence and recovery state |
| Feed receipt/work | Accepted seq/raw event, node ID, current-head/body requirement, ordered edge delta or refresh obligation, lifecycle/purge/unsupported-projection work |
| Apply intent | Token, pinned base, full remote target, before/after projection, file reservation and origin |
| Resolution | Frozen base/local/remote inputs, reason, reviewed revision, user result and generation guard |
| Retry/status | Work-specific retry deadline/attempt count, deferral or protocol error; no credentials |

A fetched remote observation is not automatically an agreed base. Retain it in
incoming work/intent/resolution until the appropriate acknowledgment or
reconciliation transaction establishes the new base.

Keep these commits separate and explicit:

1. **Local save:** native save completes, then index the saved node and latest
   generation in SQLite. A crash in between is recovered by rescanning the
   configured scope. Malformed metadata preserves the file and blocks only
   that node's upload.
2. **Outgoing dispatch:** freeze the attempt before HTTP. Later saves update
   the latest generation, never that attempt. A matching success advances the
   base without discarding newer saved edits. Timeouts, restart and 412 retain
   the attempt for the [upload recovery protocol](note-upload.md).
3. **Feed acceptance:** validate the page and compare its requested starting
   cursor with the durable checkpoint. In one transaction persist every
   obligation and the new cursor. A stale callback is a no-op. A malformed
   page cannot advance the cursor.
4. **Incoming application:** persist intent first; recheck file/buffer/node
   guards immediately before writing; confirm the complete target on disk;
   then atomically compare-and-swap the base and retire only covered work.
   Applying a node never advances the account cursor.
5. **Reconciliation:** persist all inputs before retiring an intent or
   transferring an obligation. A user-approved result is guarded against newer
   saved/unsaved edits and queued against the reviewed remote revision.

Queue records cannot disappear merely because an exception was logged. Each
is completed, retried, deferred or transferred to a durable resolution record.
Matching body text alone cannot acknowledge a target with different tags,
props, membership or lifecycle state.

## Mixed feed handling

The content-only model's `max(required revision)` cannot settle graph work.
Slice 8 supplies current `node` heads and ordered edge payloads; link changes
still share revisions. Use `node.revision` for metadata freshness, body
snapshot versus supplying GET revision for body freshness, and event `seq`
for edge order/checkpoint coverage. Never compare or parse cursor text.
Catch-up uses each page's last sequence and `latest.seq`, not a required
separately sampled final cursor. See [the corrected contract](feed-contract.md).

| Event meaning | Durable obligation and completion |
|---|---|
| Create/content/restore/tags/Task change | Accept current head; fetch a missing/stale body only; project or reconcile the complete target with provenance |
| Move | Apply newer head/parent/index metadata and refresh derived collections; reuse proven-fresh body |
| Archive/trash/reactivation | Lifecycle reconciliation with newer metadata; preserve local edits and missing-local decisions |
| Link/unlink | Apply non-null payloads in seq order regardless of held revisions; legacy null payloads require outgoing-links refresh |
| Any item with null node | Record epoch-scoped terminal identity, clear remote node/body/incident edges, ignore link payload, retain local edits/copies; a node or links read's 404 means the same (the guide's rule 4), its reads stop and the feed's purge row confirms it ([incoming.md](incoming.md#purges-and-a-reads-404)) |
| Unknown operation | Treat supplied current node as changed data; unknown kind/representation remains an unsupported projection obligation |

A node first met through a non-create event requires an outgoing-links read,
even when its metadata is current. Scan-seeded nodes need their initial links
too. Capture a source work/sequence fence for each complete paged refresh;
do not let it overwrite deltas accepted during the read. Retry or replay newer
work, preserving the previous complete cache on partial failure. Test edges
changing between pages; no graph snapshot is assumed.

Graph refresh changes the derived index. Decision 8 settled who owns the
edges ([body-contract.md](body-contract.md#links-and-the-parent)), re-cut
by the owner on 2026-12-16 and 2026-12-22: `mentions`, `related` and
`blocks` live in properties, a body's `id:` links make no link, and an
edge another client made stays in the cache, shown by the links view and
never written into prose or a property; only an edge into our node is a
backlink. Publishing edges is M3d's
([milestones.md](milestones.md)).

An unknown kind or unsupported content type retains full remote data and a
projection obligation committed with the cursor; it cannot count as applied.
A new operation with a supported current node uses ordinary invalidation.
An undecodable page stays at its previous cursor and reports a protocol error.

## Org projection and file ownership

Define the complete read/write projection before generalizing the controlled
incoming images. Round trips must preserve unknown props and values. Separate
editable content, local presentation and command-only fields: an ordinary PUT
cannot move a node, change lifecycle or set a Task's command-owned status.
Moves and transitions use their own endpoints and successive observed revisions.

Start the production vertical slice with an existing `text/org` Note, including
title, body, direct `TECHO_TAGS`, raw/accepted normalization correspondence and
preserved server props. Then specify Project/Journal files and Task/Contact
headings, dates/planning/status and structured Contact data. Unsupported kinds
must remain recoverable; a Note-only slice cannot claim a complete notebook
download.

Required projection cases include missing versus empty tags; native/inherited
tags; malformed/duplicate drawers and IDs; Unicode JSON; embedded headings;
empty titles; unknown props/enumerations; and non-Org content. The production
normalizer must retain the [verified Unicode limitations](org-tag-boundary.md):
unproven non-ASCII is unverified, successful server responses are authoritative,
and canonicalization recovery needs proof, not a guessed local spelling.

Use a shared file reservation mechanism for incoming writes, canonical metadata
writeback, reconciliation and two-file Task promotion. Reserve multiple files
in deterministic order. Defer all nodes in a modified shared buffer, while
independent files continue. Recheck expected node and whole-file/cache state
inside the final non-yielding check/write step; do not hold a SQLite transaction
across buffer editing, save hooks or network activity.

An origin token tells the save observer which incoming intent owns a save.
It is not a blanket suppression of indexing. Index the actual saved result;
acknowledge only if it equals the intended complete projection. Edits made by
another hook or user remain local pending work/reconciliation, never silently
suppressed. Outstanding outbound attempts must be settled/reconciled before an
incoming target for that node can replace its local working copy.

Missing files, duplicate identities, read-only files, stale buffers, failed
saves and external changes preserve the intent/work and release reservations
through cleanup. Retry or hand off that file while other files continue. An
unmodified but stale visited buffer is refreshed only through an explicit,
tested path; the current conservative handoff remains safe until then.

For remote archive/trash/purge, first retain state and local content; preserve
the agreed trash-with-local-edits resolution choices. Any local relocation or
removal policy needs its own guarded operation. A tombstone alone grants no
permission to erase a locally edited file. Missing-local markers survive
bootstrap, feed refresh and index rebuild.

## Scheduling and editor responsiveness

Use asynchronous HTTP and short event-loop turns. Save hooks record/coalesce
local work and schedule the worker; they do not wait for HTTP or scan the
entire notebook. Process one bounded unit per turn, with round-robin selection
across eligible files and work classes. A dirty buffer, review or per-file
failure cannot block the account cursor or unrelated node work.

Initially bound concurrent requests and allow one mutating operation per node.
Back off network/5xx failures with jitter and honor applicable `Retry-After`;
401 suspends network work for credential repair. Validation failures remain
attached to their node. Empty feed polls use a delay. Every callback releases
transport resources even when its token is stale.

Measure maximum-size body decoding, Org parsing, SQLite page acceptance and
hook latency in a running Emacs. Timers/Lisp threads do not make a long callback
responsive. Record p95 and worst pauses against an explicit budget before
calling this production-ready; use bounded work or a subprocess where measured
cost exceeds that budget. A proposed first target is a 50 ms worker-induced
pause on the recorded test machine, subject to measurement and documented
exceptions for native file saves. Report pending-node counts, deferred files,
reviews, offline availability and feed connectivity separately.
Bound prefetched bodies and accepted-page processing. If durable queue capacity
or disk space is exhausted, stop polling before accepting more work and report
backpressure; never advance the cursor while dropping obligations.

## Server feed acceptance contract

The [decided contract](feed-contract.md) specifies the two routes, opaque
cursor, page `latest.seq`, current head/snapshot, ordered/legacy edge
payloads, null-node semantics and `410 cursor_expired`. Verify those through a
pinned built server before enabling the adapter. Include empty accounts,
exact-limit/empty pages, same-revision edges, first non-create discovery,
unknown operations, authentication and malformed/non-JSON error responses.
Record response-byte and responsiveness measurements separately.

On 410, rebuild the remote cache in a new epoch using the
[corrected bootstrap](bootstrap.md). Preserve local generations and
missing-local records; settle each node holding a base by a current read
before it sends anything, resending a frozen attempt only when the server
still holds its base ([incoming.md](incoming.md#settling-after-a-rebuild)).
Active-only listing is not a full remote inventory. V1 retains every feed row, so full replay is available and legacy
edge payloads can fall back to links reads.

The server documents an undetectable rollback window between a page's checked
high-water and later body/application observations. Do not promise complete
rollback detection from cursor/revision monotonicity. Old callbacks must still
be fenced on a *detected* reset. Stronger lineage is now the guide's restore
mark, at the pin; M1r2 and M1r3 adopt it.

## Implementation milestones and exit checks

Superseded on 2026-12-03 by [milestones.md](milestones.md), the re-cut of
M0 slice 0l. The table and the paragraph after it are kept as history.

| Step | Deliverable | Exit evidence |
|---|---|---|
| M1 — production foundation | Package skeleton; scope/owner/session lifecycle; migrated store with the SQLite 3.39.3 floor check; injected transport; one saved Note value and durable work record | Two-process ownership rejection; account/scope isolation; restart, migration rollback and index-rebuild preservation; an older reported SQLite refused before the database opens; no `.plans/` runtime imports |
| M2 — existing Note round trip | Complete Note projection, save observation, frozen conditional upload, current-node recovery and incoming guarded application | A sent/B saved/A acknowledged; timeout plus late commit; tag-only current revision with no snapshot; no echo upload from incoming save; stale callbacks; disk/SQLite kill matrix against production code |
| M3 — reconciliation and remaining node kinds | Pure merge connected to durable handoff and guarded resolution; per-kind projections; reservations shared with promotion; lifecycle handling | Independent fields merge; competing prose uses review; >50 tags preserved for review; newer local/remote edit guards; Task/Contact siblings survive; missing files/save errors isolated; unknown props retained |
| M4 — durable mixed-feed adapter | Built contract pinned; atomic ingestion; current-head/body provenance; ordered edges, fallback refresh and lifecycle/projection work; signaled reset recovery | Lost/duplicate/stale pages; before/after-commit SIGKILL; equal-revision edges; legacy null links; first non-create discovery; purge clears incident cache while local edits survive; no cursor movement on node ACK |
| M5 — bootstrap and production readiness | Replay or measured scan-plus-replay; page-seq catch-up/live handoff; active notebook availability and graph status | Create/reactivate behind scan; purge before GET; body read ahead; exact-limit/empty pages; 410 and restart with every node settled by a current read ([incoming.md](incoming.md#settling-after-a-rebuild)); occupied destinations; shared files; responsiveness and documented rollback/durability limits |

M1 is the next implementation step and has no feed dependency. Keep M2's
existing-Note scope explicit; creation retains its
[separate collision/recovery machine](note-create.md) and must join the worker
before enabling offline capture publication. Bulk account tag operations stay
behind the accepted [durable-operation design](tags.md), after ordinary node
sync; returned counts never substitute for refresh obligations.

For each step add failing-first behavior tests and replay the relevant existing
models/probes. Use mutation checks for the protocol guards being transferred,
rejecting syntax/import failures as evidence. Retain explicit bounds and test
the production entry points; rerunning the old probe alone cannot validate a
new worker.

Extend the disposable HTTP harness rather than using a personal account:
snapshot committed server code, temporary database/account, loopback port,
credential-free result record and reliable process cleanup. Pages injected
at the normalized feed boundary are labelled synthetic. Slice 8 is merged, so
require the same cases through real HTTP paging at the pin and record both
client/server revisions. Continue actual child-process SIGKILL checks across
SQLite/file boundaries. Interrupted physical writes and power loss are separate
claims requiring a chosen native-save/replacement policy and additional tests.

## Resume checklist

History, like the table above: [milestones.md](milestones.md) and
[progress.md](progress.md) hold the current handoff.

- [ ] Re-read this plan and the accepted sync/tag/Org decisions; inspect current
  client and sibling server status without discarding unrelated work.
- [ ] Begin M1 with schema/interface tests, database ownership and session
  invalidation; keep all fixtures outside production modules.
- [ ] Record the supported Emacs baseline, the SQLite 3.39.3 floor and the
  batch test command (`scripts/guix-env make test`) in the package once the
  skeleton exists.
- [ ] Read [the feed contract](feed-contract.md); run HTTP checks at the
  server pin ([server_pin.py](server_pin.py)) and verify the implementation
  gate above.
- [ ] Track M2–M5 evidence and limitations here; do not mark a gated milestone
  complete on synthetic transport results alone.
