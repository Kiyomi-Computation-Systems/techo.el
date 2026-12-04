# First download and change-feed handoff

Status: **proposed**.

Updated 2026-11-29 for [Techo's decided slice-8 contract](feed-contract.md).
A fresh installation needs every active node's full content offline. The
contract supports replay from the beginning and scan-plus-replay; a separately
sampled final cursor is optional. Production integration is M4/M5 in the
[worker plan](production-worker-and-feed.md).

## Choose a discovery path

**Replay:** start `GET /v1/changes` without `after`. Persist each page's
obligations, resume cursor and consumed sequence atomically. Current heads can
be newer than their events. Use snapshot/body provenance to avoid redundant
body GETs. Ordered edge payloads reconstruct the graph; legacy null link
payloads and first non-create observations still require outgoing-links reads.
This is the simple starting strategy; large histories cost bytes.

**Scan then replay:** read `/v1/changes/latest` **before** the first active-node
list page and durably store its cursor/sequence. Walk the flat list in ID order,
committing each page's obligations and continuation together. Replay from that
starting cursor after the scan. Read outgoing links for scanned nodes; listing
alone does not supply the graph. Select this path for large accounts after
measuring its per-node links cost against replay; no cutoff is settled.

An empty scan still proceeds to replay. Match existing files by UUID within
the configured scope. Preserve occupied paths, unrelated text, unsaved buffers
and missing-local records. A differing local node without a common base goes
to review, as [sync.md](sync.md) requires.

## Cutover and availability

```mermaid
stateDiagram-v2
    [*] --> Replay: From account origin
    [*] --> Listing: Persist starting cursor and sequence
    Listing --> Listing: Commit IDs and list continuation
    Listing --> Replay: Replay from starting cursor
    Replay --> Replay: Commit ordered page and obligations
    Replay --> Live: Empty page or last seq reaches page latest.seq
    Live --> Live: Poll from durable resume cursor
```

No final `/latest` call is required. End catch-up on an empty page or a last
item sequence at least the **same page's** `latest.seq`. The resume cursor is
always a string, never a null end marker. Fewer items than the requested limit
is not a completion condition. Only page consumption advances the cursor.

Report feed catch-up separately from active-body availability and graph
completeness. A newer body can satisfy an older body requirement but cannot
advance the cursor. Deferred writes, unsupported projections and reviews stay
durable; a Note-only slice cannot report the full notebook ready.

## Races and rebuilding

The starting cursor remains essential **when scanning**: a new low ID or a
reactivated node behind the list position is found by replay. Sampling only
after the scan would miss it. Pure replay needs no list cursor.

An event's `node: null` is terminal remote-cache evidence even on an earlier
event of a now-purged node. Drop its cached node/body/incident edges, ignore its
link payload and preserve local edits. A listed ID whose GET returns 404 keeps
an obligation until the feed or explicit reconciliation explains it. The
server says otherwise: `docs/api.md:1047` at the pin reads that 404 as purged.
[M0](m0.md) slice 0h decides which rule the client follows.

On `410 cursor_expired`, rebuild remote state in a new cache epoch and set
unsent operations/old merge inputs aside for reconciliation. Preserve Org
files, identities and missing-local decisions. The
[contract notes](feed-contract.md#bootstrap-and-rollback) distinguish this
recovery from the **undetectable restore window left open in v1**.

## Verification

Run `python3 -B .plans/check-feed-contract.py` for the corrected page completion,
current heads, body provenance, graph/purge and signaled-reset cases; see
[the contract's bounds](feed-contract.md#client-verification). These are named
cases, not a complete bootstrap exploration or HTTP test.

The unchanged `python3 -B .plans/check-bootstrap.py` is historical bounded
evidence for our original two-cursor/content-only protocol: **4,759 states and
9,740 transitions**, depth 16, four ordered IDs, one-item pages, staged replies
and nine fixed writes. It covers low-ID insertion, restart, tag-only current
reads and purge-before-body. Its integer cursor, second fence and historical
event heads do **not** model the decided opaque-cursor/current-head contract.
Keep that distinction when reusing the [earlier tag record](tag-verification.md).
