# First download and starting again

Status: **proposed**, rewritten in slice 0h of [M0](m0.md), 2026-12-02. A
fresh installation, and every rebuild after a 410 or a proven rollback,
reads the account through the guide's "Keeping a copy"
([feed-contract.md](feed-contract.md)). What the client does with each page
and read is [incoming.md](incoming.md). In production the replay runs at
every new store since M3d5, and keeps a head for every node; writing the
nodes as Org files is M5a's ([milestones.md](milestones.md#m5a-bootstrap)).
**Since 2027-01-01 the client bootstraps by replay only** ([P4](milestones.md#the-owners-decisions-for-m5-2027-01-01)):
the scan below is not built.

## Two ways in

**Replay:** page `GET /v1/changes` from no `after`. Every node of the
account is met, in any state: a node's first item is its create. Each
page commits with its obligations and cursor. Bodies are read only where
a head's snapshot is past the body held; links only for a legacy null
`link` item and a node first met by another op (rule 5). The simple path;
a long history costs bytes.

**Scan, then replay** (I8): read `GET /v1/changes/latest` first and keep
its cursor and seq as where the replay starts (`begin_scan`). Then list
**all three states**, `GET /v1/nodes?state=active`, `?state=archived` and
`?state=trashed`, each paged by ID, each page committed with its list
position. Every listed node owes its body (a node read) and its outgoing
links. Then replay from the kept cursor. The guide's own first way lists
active nodes only and so "holds an archived or trashed node only once it
changes"; listing the other two states holds every node, trashed folders
above an active node included (body-contract.md's D4).

`direction=in` is not needed: every edge has a source, and every source is
in one of the three lists, or was made after the scan began, so its row is
in the replay. A node that changes state during the scan is in no list or
two; either way its change is after the kept cursor, so the replay meets
it (a non-create item: rule 5 reads its links). What matters is not the
account's size but its changes for each node: the scan reads every node's
links, one request or more a node, which the replay brings along. So the
scan makes fewer requests only past about 100 changes a node (calculated
2027-01-01, not measured; M5 slice A7 records the real figures).

An empty scan still replays. Existing files are matched by node ID within
the configured scope; occupied paths, unrelated text, unsaved buffers and
missing-local records are kept. A local node with no common base goes to
review ([sync.md](sync.md)).

## Cutover and availability

```mermaid
stateDiagram-v2
    [*] --> Replay: From the account's first change
    [*] --> Listing: Keep /latest's cursor and seq
    Listing --> Listing: Commit a list page, its reads owed and position
    Listing --> Replay: Replay from the kept cursor
    Replay --> Replay: Commit a page and its obligations
    Replay --> Live: Empty page, or last seq reaches that page's latest.seq
    Live --> Live: Poll from the stored cursor
    Live --> Replay: 410 or a proven rollback: a new epoch, settle
```

Catch-up is a page that is empty, or whose last seq reaches that page's
`latest.seq`; no final `/latest` read is needed, and fewer items than the
limit says nothing. Only an accepted page moves the cursor. Feed catch-up,
bodies held and links read are reported apart; a Note-only slice cannot
call the whole notebook ready.

## Purges, 404s and rebuilds

A `node: null` drops that node's cached head, body and edges, ignores its
`link` and keeps local edits. A listed node whose read answers 404 is
purged, as the guide says: its reads stop, and the replay's purge row
confirms it ([incoming.md](incoming.md#purges-and-a-reads-404)).

A 410, or a rollback the client proves, starts again in a new epoch by
either way in, and settles every node holding a base before it sends
anything ([incoming.md](incoming.md#after-a-410-starting-again)). Org
files, saves and missing-local records are untouched.

## Verification

The model in [check-feed.py](check-feed.py) bootstraps by replay from an
empty client, and rebuilds by replay after each 410; the scan is held by
named specifications in [check-feed-contract.py](check-feed-contract.py)
(`Scan`). Bounds and figures: [incoming.md](incoming.md#bounds).

[check-bootstrap.py](check-bootstrap.py) is historical: a bounded model of
the original two-cursor, content-only proposal, with integer cursors and
event-time heads, which the decided feed replaced. Its figures are not
evidence for this design.
