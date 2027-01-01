# Local storage and sync

Status: **accepted**. The owner agreed the workflow below. A section headed
"Proposed" is a proposal, and the [review](reviews/2026-11-29/README.md) lists
what this document leaves undecided.

## Agreed workflow

Saving writes the Org file locally. A background sync processes changes per node, including individual Task or Contact headings in shared files. Saved edits remain available offline and across Emacs restarts. Users can reconcile a conflict in Emacs and sync the resolved node.

## First sync

A fresh installation downloads every node in the account, active, archived and trashed, including its full content ([bootstrap.md](bootstrap.md)), so the entire notebook is available offline. One exception, decided 2027-01-01 ([P11](milestones.md#the-owners-decisions-for-m5-2027-01-01)): a trashed Task or Contact gets a row and no text on disk until it is untrashed. Before creating local files or headings, match existing managed nodes by ID within the [configured directory and capture files](org-format.md#local-files). If a destination filename is already occupied by unrelated content, choose an unused filename ([the rule](org-format.md#local-files)) and preserve the existing file. On a returning installation, routine pulls respect the missing-local records described below.

The [bootstrap plan](bootstrap.md) covers replay or scan-plus-replay, concurrent
writes and handoff to the incremental feed. What the client relies on from
the guide's "Changes" is [feed-contract.md](feed-contract.md), and what it does
with it [incoming.md](incoming.md); the original two-cursor model remains
historical evidence rather than a complete model of that contract.

## Verification requirement

Model sync state transitions as explicit, verifiable state machines during protocol design. Specify events, guards, effects and invariants. Include failure and restart sequences in verification, such as a lost upload response followed by a newer local save. Acknowledging the earlier upload must leave the newer edit pending.

The [offline Note creation machine](note-create.md) establishes the first agreed server revision. The [existing Note upload machine](note-upload.md) handles subsequent content edits. Each has a transition diagram, an executable model and bounded verification results.

The [first tag model pass](tag-verification.md) extends creation, upload,
incoming sync and bootstrap, and checks pure reconciliation. The [boundary
pass](org-tag-boundary.md) checks direct tag properties, guarded buffer writes,
and local-save/promotion crash recovery. The [incoming-write pass](incoming-write-verification.md)
checks actual file/SQLite acknowledgment boundaries and a live HTTP target.
Full body serialization and resolution application remain pending.
The [production worker and feed integration plan](production-worker-and-feed.md)
sets the implementation sequence, durable ownership boundaries and server
contract gates after those probes.
Bulk tag rename/removal can advance a node's revision without creating a
historical snapshot, so recovery must read the current node.

## Incoming changes

The [incoming machine](incoming.md) decides what each feed page, read and answer owes and how a target meets a node's local state; the [incoming-write prototype](incoming-write-verification.md) covers shared-file deferral and recovery across the SQLite and Org file writes.

Pull remote changes in the background. For a closed file or an unmodified buffer, apply incoming changes to the affected nodes, reconciling any saved local changes against their common base first. In an open buffer, keep point, the mark, narrowing and folding outside the changed lines, and leave no undo step that would send the remote change back. How the worker writes, durably and with no hook or prompt, is the [local boundary's](local-boundary.md) (slice 0i, proposed).

While a buffer has unsaved edits, retain incoming changes for that file in SQLite and defer applying them. This covers every node in a shared file such as `todos.org`, and a buffer visiting the file under another name, through a link or a hard link. After the user saves or discards the buffer edits, reconcile the waiting changes per node against the latest saved file. Other files continue syncing.

### Changes made outside Emacs

Proposed in slice 0i ([local-boundary.md](local-boundary.md#l8-changes-made-outside-emacs)). A file changed by another editor, a sync tool, a backup or git is seen by its status and hash, at start, on a timed pass and through file notifications. A node whose text equals an older agreed version is a rollback and goes to review, never uploaded. Many nodes changed at once are held until the user says to send them. A tree that is unmounted or emptied marks nothing missing. One client plus a file-sync tool on a tree is supported; two running clients on one synced tree are detected by heartbeats and refused (decision 9).

Show a quiet buffer-local indicator such as `Techo ↓2` while incoming changes wait. Count distinct nodes awaiting application in that buffer. Two remote revisions of the same Task count once. Hide the indicator when the queue for that buffer is empty.

## Local removal and server trash

When a managed file or heading disappears, record its node ID as missing locally in SQLite, but only while the Techo directory is there and bound to the account: an unmounted or emptied tree is not every node deleted. Preserve that state across restarts, reindexing and routine pulls. The server copy stays intact. If the same ID reappears after a rename or refile, update its location and resume reconciliation. The user can also retrieve a missing copy explicitly with `techo-restore-local-copy`.

Trashing a node on the server requires an explicit `techo-trash` command. The command can select a missing node by title and queue the operation while offline.

If a remote trash meets local edits, preserve the edits and offer two resolutions. The user may untrash the node and sync the reconciled edits, or accept the remote trash. Defer changes to a modified buffer until the user saves or discards its edits.

## Proposed SQLite responsibilities

- Index node IDs, file locations, titles, kinds, parents and references for local lookup and completion.
- Keep the last agreed server representation and revision per node as a three-way merge base. A server move can advance the revision without creating a retrievable content snapshot at that revision.
- Track pending work durably. Distinguish the saved version sent in a request from later local saves. Acknowledging the request advances the base and leaves any later edit pending. Recover changes by rescanning files if Emacs stops between the file save and the SQLite transaction.
- Retain unresolved conflict inputs across restarts. Rebuilding the lookup index must preserve merge bases, pending operations and conflict records.

### Save recovery probe

The [batch Emacs probe](probe-save-recovery.el) saves a real Org Note, kills its disposable writer process with SIGKILL, and reopens the SQLite database. It runs eight fixtures at three interruption points, including new capture, existing uploads, tag-only saves, omitted-to-empty transitions and normalization acknowledgments. The original body-only fixtures established the baseline below; the [tag extension](org-tag-boundary.md#actual-file-and-sqlite-probes) adds field-presence and tag durability checks.

| Interruption | Local row on reopening SQLite | After rescanning the Org file |
|---|---|---|
| After file save, before indexing | Previous row, or absent for a new capture | B indexed under the saved UUID |
| After the index update, before transaction commit | Previous row, or absent for a new capture | B indexed under the saved UUID |
| Immediately after commit | B already indexed | Same generation of B |

All six cases passed on Emacs 30.2 with SQLite 3.54.1 in WAL mode, on the macOS machine where they were first run; in this repository's pinned container (Emacs 30.2, SQLite 3.39.3) `make check-probes` passes all 24 current cases. Each case rescanned twice. The existing Note kept revision 7, its base content and the original frozen upload. The new Note kept its ID and had an empty server base. An unrelated Org file carrying an ID stayed outside the index.

The extended run passes all 24 cases. SQL NULL and `[]` remain distinct;
a tag-only save advances the local generation. The original base, frozen
request and applicable normalization correspondence survive reopening and
two rescans. A superseded correspondence is retired. The table still describes
the file/SQLite boundaries; some tag fixtures keep the body unchanged.

Run `emacs -Q --batch -l .plans/probe-save-recovery.el -f techo-probe-save-recovery` from the repo root. The fixture uses whole-file Notes, a minimal body reader and four provisional tables. This checks process termination after a successful save. The [Task promotion probe](task-promotion.md) covers recovery between two file saves. No power loss was tested; what the worker's writes claim about one, and what they do not, is in [local-boundary.md](local-boundary.md#l2-durable).

## Reconciling a stale write

On a stale write (HTTP 412), fetch the current node and compare it with the saved base and the local node. If a prior request succeeded but its response was lost, recognize an already-applied change before offering a merge. Other nodes can continue syncing.

Compare each field against the common base. Keep a change made on only one side and accept a value both sides reached independently. Sync compatible changes automatically. For example, keep a remote Project move alongside a local prose edit.

Merge tags by canonical name: remove a base tag removed by either side and
keep additions from either side. Never truncate a result over 50 tags; hand
it to review. Two concurrent renames of one name to different names keep
both additions. A remote tag change and an independent local prose edit
combine. See the [tag design](tags.md#reconciliation) for the exact rule.

When both sides changed the prose to different values, merge the hunks that do not overlap automatically and keep an undo record; only overlapping hunks flag the node for review (decision 4, 2026-12-01, [body-contract.md](body-contract.md#prose-merge); it replaces "even when the text edits touch different lines"). For a review, the user opens a read-only diff of both sides on request and keeps the file or takes the server's version (`techo-sync-show-review`, M4c1; the owner chose it over a three-way Ediff session, decision C2, 2026-12-30). Present competing changes to a structured field, such as project membership or Task status, as field choices. A resolution updates only the affected node in its Org file. Check for newer local edits, including unsaved buffer changes, before applying it.

Queue the accepted resolution against the remote revision just reviewed. Send content through the content endpoint and use the appropriate commands for moves and transitions, using each successful response's revision for the next operation. If the server advances again, preserve the user's result and reconcile against the newer state. A node is clean once its latest saved version agrees with the server.
