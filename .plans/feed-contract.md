# Techo slice 8: client contract and corrections

Updated 2026-11-29 from [Techo's corrected comment](https://github.com/Kiyomi-Computation-Systems/techo/issues/21#issuecomment-7262730335)
(updated 21:15:25 UTC) and the [slice 8 plan](https://github.com/Kiyomi-Computation-Systems/techo/blob/5649072919d574ed7b21eea53bfae8a5a97ac156/.plans/2026-11-29-slice-8-change-feed.md)
at `5649072919d574ed7b21eea53bfae8a5a97ac156` (historical: that commit is on
no branch now; the merged plan is in the server checkout at the pin). Its
final decisions/review supersede its earlier examples: **48** hex digits, and
page `latest` contains **seq only**.

Status: **accepted**. Techo decided this contract and merged its implementation
as slice 8 on 2026-11-29. The server pin has moved since, to `453cf48`
([server_pin.py](server_pin.py)): at it a cursor is 64 characters, not the
48 this record states (the guide, "Changes"), and a 48-character cursor from
before gets one `410`. [M0](m0.md) slice 0h takes a cursor as an opaque
string. No client run against the real feed exists yet: that is slice 0k.

These corrections replace our proposed wire requirements. They retain the
[Org safety and merge rules](sync.md) and
[production implementation milestones](production-worker-and-feed.md).

## Wire facts

| Read/field | Meaning |
|---|---|
| `GET /v1/changes/latest` | `{cursor, seq}`; empty account has 48 zero digits and sequence 0 |
| `GET /v1/changes?after=CURSOR&limit=N` | Omit `after` to replay from the beginning; default limit 50, maximum 100 |
| Page `items` | Change `seq` order, with no gaps or later insertion below an observed sequence |
| Page `cursor` | Opaque 48-digit hex resume string, never null; an empty page returns the supplied cursor |
| Page `latest.seq` | That page's high-water sequence; compare sequences, never cursor text |
| Item `revision` | The change's revision, not a write precondition or a general deduplication key |
| Item `node` | Current bodyless node, possibly ahead of the event; `snapshot` is its newest stored body revision |
| Item `node: null` | Now purged, including on earlier events of that node |
| Item `link` | `{type, target}` on link/unlink; null on legacy events before migration 9; absent for other operations |
| `410 cursor_expired` | Rebuild remote state; v1 retains all rows, so expiry concerns rollback rather than routine trimming |

Known operations are create, update, restore, archive, unarchive, trash,
untrash, move, done, wontdo, reopen, tags, link, unlink and purge. Treat an
unknown operation as changed current node data. An unknown node kind or
unsupported representation still needs a durable projection obligation.

After `/latest` answers, later requests see at least its changes. Page items
and high-water use one read snapshot. These are server guarantees to verify
through HTTP, not guarantees established by the client fixtures.

## Ordered observations and graph work

Match request scope/session and starting cursor to the durable checkpoint.
Validate sequence order, then commit every page obligation and its cursor/last
consumed sequence together. A replay before commit is safe; a stale callback
after commit is a no-op. Keep current metadata at the greatest observed
**`node.revision`**, including full metadata learned from current-node GETs.
An old event may carry a newer head; never regress it to the event revision.

Apply link/unlink payloads in order regardless of held node revisions. A null
legacy link payload requires a full outgoing-links refresh. A node first met
through a non-create event also needs one: its links may predate an active-node
scan. Stage all refresh pages before replacing its edge set, and fence the
refresh against feed events accepted while it was in flight.

A null node removes its remote node/body cache, all incident edges and fetch
obligations. Ignore that item's link payload. This is terminal evidence within
the remote-cache epoch; an ordinary GET 404 is not. Preserve local Org content,
unsent edits and resolution inputs. Graph changes update derived backlinks;
they grant no permission to rewrite Org prose links. Observing remote state
does not automatically establish an agreed local merge base.
The server's own rule differs on the GET 404: `docs/api.md:1047` at the pin
says a `404` when you read a node or its links means the same as `node: null`.
The sentence above is the client's earlier, stricter rule. [M0](m0.md) slice 0h
decides which one the client follows.

## Body freshness

Record the **revision of the GET answer supplying each cached body**. Fetch
when no body is held or `node.snapshot` exceeds that answer revision. Comparing
with node revision fetches unnecessarily after tags/moves/state changes;
comparing with the previous snapshot also causes redundant reads.

For example, a body fetched in answer revision 5 is usable for a head at
revision 7 with snapshot 3. Apply its new metadata without another body read.
Snapshot 6 would require a fetch. On callback, recheck the latest head and
retire only covered requirements. Late callbacks cannot revive purged nodes
or superseded cache epochs.

A target assembled from a current head and proven-fresh cached body retains
both sources' provenance; it is not literally a GET response at the head's
revision. Preserve unknown metadata and the complete target through guarded
reconciliation/application. Historical-revision GETs remain unnecessary and
can return 404 for metadata-only revisions.

## Bootstrap and rollback

The [bootstrap plan](bootstrap.md) supports full replay and optional
scan-plus-replay. Select a large-account strategy using measured request/byte
costs and `/latest`'s sequence; no numeric cutoff is settled. Legacy links and
first non-create discoveries mean replay cannot promise zero links requests.

Catch-up ends on an empty page or when its last item sequence reaches **that
page's** `latest.seq`. A separately sampled final cursor is optional. A short
nonempty page alone says nothing. Feed catch-up, active-body availability and
graph completeness are separate statuses.

On 410, invalidate the remote-cache epoch and rebuild by replay or a fresh
scan-plus-replay. Drop stale nodes/edges from that cache. An active-only list
is not an inventory of archived/trashed nodes. Keep local files, missing-local
markers, frozen requests and old merge inputs aside for reconciliation; do
not automatically resend old preconditions against possibly reused revisions.
Fence old callbacks before enabling the new epoch.

**Known v1 limit:** a restore can escape detection when body reads or further
application observe work newer than the page's cursor check. A valid cursor
and matching revision do not prove there was no rollback. Stronger lineage on
node answers or backup stamping is future server work. Signaled-410 recovery
does not close this window.

## Client verification

[feed_model.py](feed_model.py) models an observation cache, not a worker.
[check-feed-contract.py](check-feed-contract.py) passes **24 named cases**.
The first run against no-op transitions failed 23 by assertion. The remaining
late-body-after-purge guard is held by a caught mutation.
[check-feed-mutations.py](check-feed-mutations.py) reports **42 mutants: 24 killed, 18 survived**.
The 18 survivors are the review's, written without reading the tests; they
need the corrected model and wait for [M0](m0.md) slice 0h. See the
[mutation record](feed-contract-mutations.md). Syntax/import errors do not count.

```sh
python3 -B .plans/check-feed-contract.py -v
python3 -B .plans/check-feed-mutations.py
```

This is named-case coverage, not exhaustive exploration. It abstracts one
scope and serialized atomic page commits, two IDs, up to three items per page,
a seeded fourth sequence and metadata revisions through 9. Heads expose only
ID/revision/snapshot/tags. Body-cache and graph obligations are modeled; Org,
SQLite, HTTP, full scanning, request/session fencing, account isolation and
undetectable restores are not. Production callers must fence stale callbacks
before entering these transitions. The refresh fence retries after any accepted page;
production may fence by source sequence instead.

The older [bootstrap checker](check-bootstrap.py) remains historical evidence
for the original two-cursor/content-only proposal. M4/M5 must connect the
corrected decisions to SQLite/page restart checks and pinned slice-8 HTTP
tests before claiming production integration complete.
