# Incoming writes: file and SQLite probe

Status: the combined incoming-write prototype is checked with real Emacs
buffers, Org files and SQLite WAL transactions. A separate live HTTP case
uses Techo's actual server and a disposable account/database. This is not a
production sync worker or a complete Org body serializer.

## Protocol exercised

[incoming-write.el](incoming-write.el) keeps the agreed base, required incoming
revision and frozen write intent in SQLite. An intent includes its old base
revision/image, the target revision/image, canonical tags and complete remote
JSON. A monotonically allocated token belongs to a live apply permission.
Restart retains the intent, but never recreates permission to write blindly.

The live apply path rechecks the entire file's modified-buffer state, the
buffer against disk, unique direct identity and the expected node image.
It replaces that node alone and calls native `save-buffer`. Only a subsequent
disk read confirming the full target permits acknowledgment. The SQLite
transaction then advances the base, retires the matching intent and removes
only incoming work whose required revision is covered. It never advances the
feed cursor. A base revision compare-and-swap also prevents a late acknowledgment
from rolling a newer base backward.

Recovery acknowledges an already saved full target without another file save.
An uncertain intent goes to a durable reconciliation handoff, retaining the
base, target, raw remote JSON and observed local image. Modified buffers defer
both application and recovery. An unmodified cached buffer that disagrees with
disk is conservatively handed off too; the probe does not implement automatic
buffer refresh. Handoff records stay frozen until explicit resolution.

Each handoff records why, for the person who resolves it. The reasons are
part of the prototype's contract and the specs assert them:

| Reason | Recorded when |
|---|---|
| `identity` | The node's ID is missing from the file, or appears more than once |
| `local-diverged` | The saved node no longer equals the base the intent was prepared from |
| `file-changed` | The file on disk differs from the buffer, or from what the cached buffer last read |
| `disk-diverged` | At acknowledgment, the disk does not hold the target |
| `uncertain-write` | Recovery finds an intent and cannot tell whether its write happened |

## Crash matrix

Each disposable Emacs writer kills itself with SIGKILL at its named checkpoint.
The coordinator closes SQLite before launching the writer, then opens a
fresh connection after SIGKILL, recovers and repeats recovery twice. No
other client connection remains alive during the writer's crash.
There are no sleep-based race preconditions.

| Checkpoint | Disk | SQLite before recovery | Recovery |
|---|---|---|---|
| Before intent commit | Old node | Base 7; incoming 8; no intent | Queued, ready for another fetch/prepare |
| After intent commit | Old node | Base 7; intent/incoming 8 | Preserve inputs for reconciliation |
| After buffer edit, before save | Old node | Base 7; intent/incoming 8 | Preserve inputs for reconciliation |
| After file save | Target node | Base 7; intent/incoming 8 | Confirm disk, commit base 8 and retire covered work |
| Inside acknowledgment, before commit | Target node | Transaction rolls back to base 7 with intent/incoming 8 | Confirm disk and finish acknowledgment |
| After acknowledgment commit | Target node | Base 8; intent and covered incoming work gone | Settled; repeat recovery changes nothing |

The observations check full node images, canonical tag columns, remote JSON,
the pending/review rows, unchanged cursor and the absence of recovery saves.
They distinguish a tag-only change despite unchanged prose.

## Other cases

The fixture has two separately versioned Tasks in `tasks.org` and a Note in a
different file. Named cases establish that:

- an unsaved sibling defers the shared file while the Note continues;
- a saved sibling edit survives replacement of the target Task;
- saved local divergence preserves all reconciliation inputs;
- missing/duplicate IDs and detected external file changes preserve files;
- a newer notification survives acknowledgment of an older target;
- a retired token cannot apply or remove a newer intent;
- older or inconsistent targets cannot establish an intent;
- disk content is rechecked before acknowledgment, including tag metadata;
- stale cached sibling content cannot silently become an acknowledged view.

## Live HTTP case

[check-incoming-http.py](check-incoming-http.py) snapshots committed Techo source
with `git archive` into a temporary directory. It reads existing dependency
trees from the sibling checkout and never builds, fetches or edits that checkout.
The server listens on a dynamically selected loopback port and is stopped and
reaped before temporary data is removed.

The checked snapshot is the server pin, `453cf4804d2c7e49e5edf4be7552b0345f45c959`,
rerun on 2026-12-02 in slice 0g with the same result. Before it the pin was
`eec26de`, run on 2026-11-30; the first run was at `2f0075a` (historical: on
no branch now).
The test migrates a new database, creates a temporary account, logs in and
creates one Note tagged `work`. A real rename changes it to `office` at
revision 2, leaving its title, body, content type, props, parent, state and
creation time unchanged. `GET /v1/nodes/{id}/revisions/2` returns 404.

The current-node GET supplies the complete incoming target. A separate Emacs
process applies it and is killed after saving the file. Recovery establishes
base 2, preserving the complete fetched JSON and the new tags. A further
recovery is settled. The durable result is [incoming-http-results.json](incoming-http-results.json).
No change-feed endpoint is assumed: the fetched observation is injected at
the post-ingestion inbox boundary.

## Results and replay

- **44 ERT specifications pass**, including six actual process-crash checkpoints.
- The mutation run reports **65 mutants: 65 killed, 0 survived**. Two blind sets are among them,
  each written without reading the tests: of the first, all 11 survived; of
  the second, written after the first set's specs, 5 of 6 did and the sixth
  was killed only by an Emacs error. A third set would likely find more. See [incoming-write-mutations.md](incoming-write-mutations.md).
- A defect the new specs exposed is open: an unsaved buffer that visits the
  file through a symlink is invisible to prepare, recovery and acknowledgment
  ([traps.md](traps.md)). [M0](m0.md) slice 0i owns it.
- The live HTTP tag-only revision/file-save-crash case passes.

```sh
emacs -Q --batch -l .plans/check-incoming-writes.el -f ert-run-tests-batch-and-exit
python3 -B .plans/check-incoming-write-mutations.py
scripts/server-env python3 -B .plans/check-incoming-http.py
```

The live probe requires the sibling's dependencies already present and its
`make libdirs` target. `--server PATH` selects the checkout; `--revision` pins
the source snapshot, defaulting to the pin in [server_pin.py](server_pin.py). Loopback socket access
is required. On the checked Mac it uses Homebrew's SQLite and libsodium,
unless their library environment variables are already set. On a Guix host,
`scripts/server-env` supplies this repository's pinned Emacs and the server's
pinned Chez and libraries.

The first three specifications failed before the apply/recovery behavior
existed. Two additional failing-first tests exposed acknowledgment of stale
cached buffers and stale sibling content; both are now held by the mutation
replay. Syntax/import errors are rejected as mutation evidence. Scratch
copies include the child scripts, so a crash mutation exercises the changed
code in both processes.

## Bounds and next work

The synthetic target images are controlled fixtures, including one tag-only
revision 8 whose body is unchanged. The live projection covers one Org Note;
it is not a general serializer for all node kinds. The `review` table is a
durable handoff: automatic merge decisions and resolution application are not
connected to it yet.

SQLite operations and the final check/write sequence have one local owner.
The tests detect scheduled external changes before application or acknowledgment;
they do not establish a filesystem-wide compare-and-swap against arbitrary
concurrent writers. They kill before or after successful `save-buffer`, not
inside its physical write. Power-loss durability, interrupted file replacement,
missing files, I/O-error isolation, multiple scopes/workers, point/visibility
refinement and outbound save-hook coordination still need their own checks.

Next: define the complete node/Org projection, connect the reconciliation
handoff to guarded resolution, and integrate the durable worker with those
boundaries. Techo has since [decided the feed contract](feed-contract.md);
ingestion still needs a built-server HTTP gate and the corrected client checks.
The [production integration plan](production-worker-and-feed.md) separates the
work available now from the feed-dependent milestones and their exit checks.
