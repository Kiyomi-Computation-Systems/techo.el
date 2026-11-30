# Incremental incoming content changes

Status: **proposed**.

Application protocol for existing, locally present nodes after first
sync. Its content-only model predates Techo's now-decided
[slice-8 feed contract](feed-contract.md). Keep its file/SQLite guards; use the
new contract for wire cursors, current heads, graph work and body freshness.

The [production integration plan](production-worker-and-feed.md#mixed-feed-handling)
extends the work boundary to graph/lifecycle events. In particular, a content
base revision cannot acknowledge equal-revision link notifications.

## Receiving a page

Poll from the durable cursor for this server and account. Accept a page only if its starting cursor matches the current cursor and it represents the next ordered segment. In one SQLite transaction record each changed node and its required revision, then advance the cursor to the end of that segment. A crash before commit allows the page to replay. A crash after commit leaves every obligation recoverable. A stale page is a no-op. A failed fetch keeps the inbox entry for retry.

For content, retain the highest observed `node.revision` and complete bodyless
head, not the item's historical revision. Fetch the current node only when its
body is missing or `node.snapshot` exceeds the revision of the answer supplying
the cached body. Otherwise combine proven-fresh body content with the newer
metadata, retaining provenance. Tag-only changes still require local metadata
application even when no body GET is needed. The application prototype below
always receives a full target; this observation-cache optimization is pending.

Keep edge deltas ordered independently of content revisions. Null legacy link
payloads and first non-create observations require outgoing-links reads. A
null node removes its remote cache and incident edges without applying its
link payload; retain local content for resolution. Unknown operations mean
changed current data. Only page ingestion advances the account cursor. See
[feed-contract.md](feed-contract.md) for the new checks and restore limit.

## Applying an inbox entry

```mermaid
stateDiagram-v2
    direction TB
    [*] --> Queued: Commit feed page
    Queued --> Queued: Buffer modified
    Queued --> Prepared: Fetch current node and persist intent
    Queued --> Reconcile: Saved local divergence
    Prepared --> Prepared: Buffer modified
    Prepared --> Written: Recheck file and update node
    Written --> Applied: Confirm target and advance base
    Written --> Reconcile: Local node changed again
    Prepared --> Reconcile: Uncertain write after restart
    Applied --> Queued: Newer revision waiting
```

A modified buffer gates application for every node in its file. Other files remain eligible. The buffer indicator counts distinct queued nodes including prepared writes. Before changing the file, check the current buffer modification state, file version and expected node content again. Locate the node by ID and preserve sibling headings and unrelated Org text. A saved divergence is handed to the agreed reconciliation rules, which can merge independent fields or request review for competing prose edits.

SQLite and an Org file have separate commit boundaries. First persist the full intended target, including tags and its pinned base. After writing the node, confirm its prose and tags on disk and atomically advance the base and retire only work covered by that revision. Matching prose alone never acknowledges a tag-only target. A newer notification arriving during the write stays queued. The diagram's Written state is observed from disk on recovery. If the target is already present, finish the acknowledgment. If a restart leaves a prepared intent and different disk content, this design hands the ambiguity to reconciliation with the base, full target and local content. A saved tag-only divergence also takes that handoff. This conservative choice can flag an interrupted write even when the old file was untouched.

## Verification

Historical model: [check-incoming.py](check-incoming.py) checks this content-only design, not the feed contract. Run `python3 -B .plans/check-incoming.py` from the repo root with Python 3.10 or later. It explores four content notifications for three nodes in two files, two page sizes, one unsaved editing session at a time, stale pages, and sync-worker restarts. The two nodes in the shared file are independently versioned. The third can apply while its neighbors' file is modified.

The tag-aware checker explored **37,863 states and 160,853 transitions** through depth ten. Every consumed notification stayed covered by durable inbox work, an applied base, or a reconciliation handoff. Once further faults and edits stopped and the current draft was saved, all explored states drained under the modeled scheduler. Targets and bases hold full prose/tag content independently of snapshot numbers. Named traces cover tag-only writes, bases pinned until acknowledgment, complete review inputs and restarts. See the [verification and mutation record](tag-verification.md); the earlier bounds remain in the [baseline](tags.md#baseline-run).

The model represents content with tokens. It assumes atomic SQLite transactions, whole-file replacement, and a serialized final file check and write. Org serialization, buffer reload, concurrent external filesystem writers, and actual power-loss durability require integration tests. The [bootstrap machine](bootstrap.md) covers initial discovery and passes its consumed cursor to incremental sync.

The [combined file/SQLite probe](incoming-write-verification.md) now checks
six SIGKILL boundaries, dirty/shared files, identity changes, newer pending
work and stale acknowledgments. It also applies a current node fetched from
a real Techo server after a tag-only revision with no historical snapshot.
An unmodified cached buffer that disagrees with disk goes to the reconciliation
handoff conservatively; automatic reload is not implemented. The record states
the prototype's projection, concurrency and physical-write limits.
