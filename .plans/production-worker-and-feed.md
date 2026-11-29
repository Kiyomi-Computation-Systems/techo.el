# Production worker and feed integration

Prepared 2026-11-28. This is the implementation sequence after the
[incoming-write verification](incoming-write-verification.md), not a claim
that a production worker exists. Existing product decisions in
[sync.md](sync.md), [org-format.md](org-format.md) and [tags.md](tags.md)
remain the requirements. Module boundaries, storage names and scheduling
choices below are proposed implementation decisions.

## Current evidence and dependency gate

The client starts from commit `1ae9bbb58c346bb6d626bc27715f2d6137b6c56b`.
Its code is still probes under `.plans/`: 27 incoming-write ERT specifications,
29 caught mutants, six process-crash checkpoints and a live tag-only HTTP
write/recovery case. These establish bounded behavior; they do not establish
general serialization, feed ingestion or editor responsiveness.

The sibling Techo checkout was inspected at
`2f0075a4b77ed54deb292384b9704f883aa99d6e`, on `slice-7b-search`.
Its [API](../../techo/docs/api.md),
[routes](../../techo/src/techo/node-routes.sls),
[store](../../techo/src/techo/node-store.sls) and
[migration schema](../../techo/src/techo/migrations.sls) provide current-node
reads, conditional writes, flat paged lists and transactional change rows.
There is **no public change-feed route** at this commit. The
[ledger](../../techo/.plans/progress.md) assigns that contract to slice 8 and
points to [server issue #21](https://github.com/Kiyomi-Computation-Systems/techo/issues/21).
Its search status prose lags the checkout's implemented search commits;
route/source inspection, rather than that prose alone, establishes this gate.

| Boundary | Available now | Work before production use |
|---|---|---|
| Current node | Full JSON, including canonical tags and revision | Validate identity, preserve full JSON and unknown props, project supported kinds |
| Initial discovery | Active flat list, ID order, `items`/`next`, without bodies | Durable list checkpoint and current-node obligations; preserve occupied paths |
| Content writes | Conditional PUT, complete success JSON | Frozen requests, late-callback fencing, reconciliation and incoming/outgoing exclusion |
| Revision history | Some revisions have no snapshot | Recovery always reads the current node |
| Changes | Internal per-owner sequence and change rows | Public high-water, replay, coverage, retention/expiry and tombstone contract |
| Links | Separate paged API; writes do not change node revisions | Independent graph refresh and purge handling |
| Org application | Guarded controlled images, real save and SQLite recovery | General projection, save-hook coordination, file failures and resolution application |

M1–M3 below can proceed with an injected transport and the current HTTP API.
M4's real feed adapter and M5's complete cutover require the server contract.
A list download without that contract is a staging operation, never a claim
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

Start with local regular files and Emacs with native SQLite; Emacs 30.2 is
the verified baseline, not yet a promised minimum. Check capabilities on
startup. Remote file handlers and multiple simultaneous file owners require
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
| Enable → ownership failure | Open no competing writer; report owner/scope conflict | Disabled with ownership error |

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
| Scope/checkpoint | Server/account identity, schema version, session serial, consumed opaque feed cursor, bootstrap phase/start/list position/fence, ingest ordinal |
| Node base | Full accepted server JSON and revision, canonical tags, supported projection and schema version, lifecycle state |
| Local node | ID/location, latest saved generation and typed value, raw field presence, observed file identity, missing-local marker |
| Outgoing attempt | Operation identity, frozen request bytes and field presence, precondition, submitted generation, raw/canonical correspondence and recovery state |
| Feed receipt/work | Accepted event identity or local ingest ordinal, raw validated event, node ID, content requirement, graph requirement, lifecycle/purge/unsupported obligations |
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

The content-only model's `max(required revision)` is safe only for content
obligations. Techo's current store records a link/unlink on its source without
bumping that node's revision or naming the target in the change row. Several
events can therefore share a revision. Purging a node removes its links in
both directions without writing events for the other endpoints.

Do not discard feed rows because their revision is at or below a cached base.
Use a local monotone ingest ordinal (independent of the wire cursor) to fence
graph refresh work. Store cursors opaquely; their lexical/numeric ordering is
not a client assumption. The adapter must provide the server-defined test of
catch-up fence coverage.

| Event meaning | Durable obligation and completion |
|---|---|
| Create/content/restore/tags/Task change | Current-node GET, then project or reconcile full JSON; coalesce content requirements by maximum revision |
| Move | Current-node GET and parent/index refresh, including derived collection views; no dependence on a historical snapshot |
| Archive/trash/reactivation | Lifecycle reconciliation as well as current-node refresh; preserve local edits and missing-local decisions |
| Link/unlink | Refresh the source's complete outgoing edge set through all pages, updating cached backlinks from that set; equal content revisions do not settle this work |
| Purge tombstone | Record terminal identity, invalidate all cached incident edges and affected derived views, retain local edits/copies for resolution; never infer this from an ordinary 404 |
| Unknown event | Preserve raw event plus an explicit unsupported obligation and visible status; do not silently declare convergence |

A graph refresh starts with a captured work ordinal. Commit the refreshed set
only after all pages succeed; clear only requirements covered by that ordinal.
An event accepted during the refresh remains pending and triggers another
read. Partial/failed pagination keeps the previous complete cache. Tests must
cover edges changing between pages; convergence requires a repeat after the
later events, not an assumed snapshot. The adapter contract must say which
node(s) a graph event invalidates if slice 8 chooses a different representation.

Graph refresh initially changes the derived index. The existing native Org
`id:` links remain prose: inventing text from remote edges would be destructive.
The mapping and ownership of server `mentions`/`related`/`blocks` versus local
body links must be specified and tested before automatic edge publication or
remote-driven prose changes. Until then, retain graph work/cache explicitly
and advertise that limitation.

An unknown kind or unsupported content type retains full remote JSON and an
unsupported projection obligation. A valid but unhandled event can be
checkpointed only when that durable obligation is committed with it; neither
offline completeness nor convergence can count it as applied. An undecodable
page stays at its previous cursor and reports a protocol error.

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

Before writing a production wire adapter, record the implemented route and
schema from a pinned server commit. Resolve these against slice 8, rather than
inventing an endpoint or treating internal SQL rows as its API:

- Read an account's committed high-water cursor, including an empty account.
- Replay strictly after a saved cursor in bounded ordered pages; specify page
  continuation versus checkpoint, empty-page behavior and fence coverage.
- Commit mutations and notifications together, and define read visibility:
  list/GET must not lag the starting cursor without an explicit retry contract.
- Include content, tags, Task commands, moves, lifecycle, links and purge
  tombstones; document same-node/same-revision events and graph invalidation.
- Distinguish expiry from transient failure and ordinary empty replay. Define
  cursor scope/validity, retention during a restartable bootstrap, and what a
  restore/reset of the server database does to previously issued cursors.
- Document page limits, response byte bounds and authentication/error behavior.
  Safe body handling is also needed when an error response is not valid JSON.

No numeric cursor arithmetic, fabricated sequence gaps or `404 means no feed
changes` fallback belongs in the adapter. On expiry, restart discovery from a
new initial cursor, preserving local generations, frozen operations, bases,
resolution inputs and missing-local records. Use the
[two-cursor bootstrap](bootstrap.md); do not replace it with a final-cursor-only
scan.

Expiry recovery also needs a rule for known nodes absent from the active list:
they may be archived, trashed or purged. Refresh known identities/lifecycle and
rebuild graph cache under the new discovery epoch. A bare 404 stays unresolved
unless the server's resync contract supplies terminal identity evidence; keep
the local copy and do not report that obligation settled. Specify this with
slice 8's retention/reset behavior, including any inventory or tombstone
mechanism needed after old events are no longer replayable.

## Implementation milestones and exit checks

| Step | Deliverable | Exit evidence |
|---|---|---|
| M1 — production foundation | Package skeleton; scope/owner/session lifecycle; migrated store; injected transport; one saved Note value and durable work record | Two-process ownership rejection; account/scope isolation; restart, migration rollback and index-rebuild preservation; no `.plans/` runtime imports |
| M2 — existing Note round trip | Complete Note projection, save observation, frozen conditional upload, current-node recovery and incoming guarded application | A sent/B saved/A acknowledged; timeout plus late commit; tag-only current revision with no snapshot; no echo upload from incoming save; stale callbacks; disk/SQLite kill matrix against production code |
| M3 — reconciliation and remaining node kinds | Pure merge connected to durable handoff and guarded resolution; per-kind projections; reservations shared with promotion; lifecycle handling | Independent fields merge; competing prose uses review; >50 tags preserved for review; newer local/remote edit guards; Task/Contact siblings survive; missing files/save errors isolated; unknown props retained |
| M4 — durable mixed-feed adapter | Real contract pinned; atomic ingestion; content/graph/lifecycle/unknown obligations; expiry recovery | Lost/duplicate/stale pages; before/after-commit SIGKILL; equal-revision link rows; newer work during apply/graph refresh; purge clears incident cache without losing local edits; no cursor movement on node ACK |
| M5 — bootstrap and production readiness | Resumable two-cursor discovery/catch-up/live handoff; complete active notebook availability and operational status | Create/reactivate behind scan position; purge before GET; body read ahead of feed; empty account; expiry/restart; occupied destinations; configured shared files; responsiveness measurements and documented durability limits |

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
credential-free result record and reliable process cleanup. Before slice 8,
inject pages only at the normalized feed boundary and label them synthetic.
After slice 8, require the same cases through real HTTP paging and record both
client/server revisions. Continue actual child-process SIGKILL checks across
SQLite/file boundaries. Interrupted physical writes and power loss are separate
claims requiring a chosen native-save/replacement policy and additional tests.

## Resume checklist

- [ ] Re-read this plan and the accepted sync/tag/Org decisions; inspect current
  client and sibling server status without discarding unrelated work.
- [ ] Begin M1 with schema/interface tests, database ownership and session
  invalidation; keep all fixtures outside production modules.
- [ ] Record the supported Emacs/SQLite baseline and exact dependency-free
  batch test command in the package once the skeleton exists.
- [ ] Pin the current server API source for each HTTP run; recheck feed routes
  when slice 8 lands, then fill in the wire-contract gate above.
- [ ] Track M2–M5 evidence and limitations here; do not mark a gated milestone
  complete on synthetic transport results alone.
