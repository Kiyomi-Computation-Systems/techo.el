# The change feed: what the client relies on

Status: **accepted** for the guide's facts below: the guide is the
contract. The client's use of them is [incoming.md](incoming.md), proposed
in slice 0h of [M0](m0.md), 2026-12-02.

The guide is `docs/api.md` in the Techo repository, read at the server pin
`4e3b902` ([server_pin.py](server_pin.py)): "Changes" and its "Keeping a
copy", "Request IDs", "The restore mark", "Links", "Putting a node away",
"What can go wrong with a node" and "Paging". Anything read from the server's source, tests or
traces is **what this build does**, labelled so and cited by `file:line` at
the pin; the client is correct whichever way a server does it. This record
replaces the slice-8 record first kept here (48-digit cursors, and a 404
read the client's own way), which the guide has since corrected.

## Wire facts

| Read or member | What the guide says |
|---|---|
| `GET /v1/changes/latest` | `{cursor, seq}`: where the feed ends now; `seq` 0 with no change yet |
| `GET /v1/changes?after=&limit=` | No `after`: from your first change. `limit` as in paging (default 50, over 100 counts as 100) |
| `after` | "A cursor, exactly as an answer gave it. Never build or edit a cursor. Anything that is not one is a `400`" |
| Page `items` | The changes after the cursor, in `seq` order; every change, whatever state its node is in now |
| Page `cursor` | Pass it as the next `after`; never `null` and never empty; an empty page gives your `after` back; at most 255 characters |
| Page `latest.seq` | The newest change's `seq`, read at the same moment as the items; a number, not a cursor |
| Item `seq` | 1, 2, 3 in your account, none skipped |
| Item `op` | `create`, `update`, `restore`, `archive`, `unarchive`, `trash`, `untrash`, `move`, `tags`, `done`, `wontdo`, `reopen`, `link`, `unlink`, `purge`; a word you do not know is "this node changed" |
| Item `revision` | The node's revision at that change; not an `If-Match`. For a link, the source's revision when the link was made or removed ("Request IDs", "What comes back") |
| Item `link` | On `link` and `unlink` only: the one edge, `{type, target}`; `null` on a change written before the feed: read the node's links |
| Item `request` | The request ID of the write that made the change, or `null`; "your own writes are the ones that carry your IDs" |
| Item `node` | The node as it is now, as the list shows it, without its body, with `snapshot`; `null` once deleted |
| Unknown members | May be added; ignore them |
| `node.snapshot` | The revision of the newest kept content: the body changed after R only if `snapshot` is above R |
| `410 cursor_expired` | The database was restored from a backup: every cursor from before gets one, on every account. Once more: a cursor saved before this release (48 characters, not 64) gets one, the first time. An absent `after` never does |
| A hand-swapped file | A cursor expires only if its own change is gone or different; anything read after that page can differ for good; if you know, start again |
| What stays | No change is ever removed; a `DELETE` adds one change of its own, `op` `purge`; a deleted node's earlier items stay, all with `node: null` |
| Errors | `400 invalid_request` for an `after` that is not a cursor; a cursor of another account gets a `410` or your own items |

## Keeping a copy: the guide's rules and the client

| The guide ("Keeping a copy") | The client ([incoming.md](incoming.md)) |
|---|---|
| The first time: `/latest`, read the list, then each node's body and links, then page from the kept cursor; or page from no `after` | [bootstrap.md](bootstrap.md): the replay, from no `after`; the scan of all three states is not built (P4, 2027-01-01) |
| Save a page's cursor only after its items are applied and its reads done | The reads owed commit with the cursor in one transaction: kept across a crash the same way |
| 1. Apply items in order | [Receiving a page](incoming.md#receiving-a-page) |
| 2. Never skip a link item; skip another only when holding `node.revision` or above | [Links](incoming.md#links) |
| 3. Fetch a body when none is held, or `snapshot` is above the answer's revision | [Heads and bodies](incoming.md#heads-and-bodies) |
| 4. `node: null`: drop the node and every link to and from it, ignore its `link`; a `404` when you read a node or its links means the same | [Purges and a read's 404](incoming.md#purges-and-a-reads-404) |
| 5. A node first met by another op than its create: read its links once | [Links](incoming.md#links) |
| 6. Caught up when a page is empty or its last `seq` reaches its `latest.seq`; not by "fewer than `limit`" | [Receiving a page](incoming.md#receiving-a-page) |
| 7. On `410`, start again and replace your copy; keep edits not sent, to send again | [After a 410](incoming.md#after-a-410-starting-again) and settle |

## Request IDs, node reads and links

- **Request IDs** ("Request IDs"): applied once, replayed after; a replay
  and `GET /v1/requests/{id}` answer the feed's item for the change the ID
  made. "After a restore from a backup the IDs are the backup's. A write
  made after the backup is gone, and its ID with it." The lookup is asked
  only after the node is read ("Giving a request up").
- **The restore mark** ("The restore mark"): `Techo-Mark` on answers, and
  optional on writes; "A write without one behaves as it always did." A
  mark that is not the database's is a `412` `restored`, judged after the
  request ID and before the node. "An answer whose mark is not the one you
  last synced to means the database was restored. So does a `412`
  `restored`. Sync again, as after the feed's `410`." The core keeps the
  mark synced to and the marks synced away from, and treats a new one as a
  `410` (M1r2, [restore-mark.md](restore-mark.md)); the shell sends and
  reads it since M1r3.
- **A node read**, `GET /v1/nodes/{id}`: the node with its body and its
  `ETag`. A `404`: no such node, another account's, or deleted ("What can
  go wrong with a node"); after a delete, every route answers `404` for
  that ID, for everyone ("Putting a node away").
- **The list**, `GET /v1/nodes`: active nodes by default, in ID order,
  without bodies; `?state=archived` or `?state=trashed`, one state a call.
- **Links**, `GET /v1/nodes/{id}/links`: `direction=out` (the default) or
  `in`; paged, `next` as `type:id`; `node` is the other end, without its
  body, in any state. The feed shows a link on its source only. Deleting a
  node deletes every link to and from it; the other ends get no item and
  no revision.

## What this build does beyond the guide

Read at the pin. The client relies on none of it unless a question in
[incoming.md](incoming.md#questions-for-the-guide) asks for it.

| Fact | Where | The client either way |
|---|---|---|
| A cursor is 64 hex digits: resume seq, newest seq, the digest of the whole row at the newest seq, the file's restore mark | `feed.sls:34-44`, `node-routes.sls:210-230` | Opaque text, bounded in bytes, never read |
| A 410 when the mark differs, or the row at the cursor's newest seq is gone or changed; a 48-digit cursor is a 410 | `feed.sls:155-168`, `node-routes.sls:1120-1131` | Any 410 starts again; settle decides per node |
| A row's digest covers its request ID when it has one | `feed.sls:138-153` | Not read |
| `updated` changes only with `revision`; a link writes no node | `node-store.sls:507-528`, `node-store.sls:651-654` | The first half is the guide's at the pin (Q1, answered): the fingerprint relies on it |
| A node read's answer has no `snapshot` | `node-routes.sls:326-346` | A head made by a read keeps the feed's snapshot until a page gives it |
| A purge writes a row, op `purge`, at the new revision | `node-store.sls:1334` | The guide lists the op; a read's 404 waits for that row |
| A change row's `created` and its node's `updated` at that revision are one clock reading | `node-store.sls:1240-1251`, `1261-1266`, `1277-1282` | Not relied on; a candidate question in [incoming.md](incoming.md#questions-for-the-guide) |

## Verification

Named specifications, the bounded model and the mutants are in
[incoming.md](incoming.md#verification), with their figures and bounds,
and the [mutation record](feed-contract-mutations.md). `make check-e2e`
runs the client against the real feed since slice 0k.

## Questions for the guide

From M5's plan. Each was reported to the owner 2027-01-01, and is not in the
guide at the pin. None blocks: the client is right either way.

1. **What the list way costs** ("Keeping a copy"). Add: "The first way reads
   each node's links too, so it makes at least two requests a node." The
   guide says only that a small `latest.seq` is quicker to replay, so a
   reader picks the list too early. The client replays always.
2. **Listing all three states** ("Keeping a copy"). Add: "List
   `?state=archived` and `?state=trashed` too, and the first way holds every
   node, as the second does." The guide describes the list for active nodes
   only. The client does not list.
3. **The server's version.** Add: "This guide needs Techo VERSION or later",
   and a route that answers the version. The guide names neither, so the
   client can say "no mark was shown", not "your server is too old".
4. **How long an old revision is kept** (the revisions list). Add: "A kept
   copy is never dropped while its node exists." Needed only if old
   revisions are ever read to judge an adopted file; nothing reads them
   today.
