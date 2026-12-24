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

The live apply path rechecks the entire file's modified-buffer state, under
any name the file has, reads the file once by the Org contract's rules (its
bytes, never Emacs's decoding), compares the buffer with that read, and
checks unique direct identity and the expected node image. It replaces that node alone and writes the file by
the local boundary's rules ([local-boundary.md](local-boundary.md), slice
0i): no `save-buffer` and no hook; a live buffer changed in place with its
view kept and no undo step; a closed file read without visiting it and
replaced by rename; fsync, then the directory synced. Only a subsequent disk
read confirming the full target permits acknowledgment, which syncs the file
and its directory again first. The SQLite transaction then advances the
base, retires the matching intent, records the file's status and hash, and
removes only incoming work whose required revision is covered. It never
advances the feed cursor. A base revision compare-and-swap also prevents a
late acknowledgment from rolling a newer base backward.

Recovery acknowledges an already saved full target without another file save.
An intent whose node is still its before-image was never written: it is
retired, and the incoming work waits queued (L4). An uncertain intent goes
to a durable reconciliation handoff, retaining the base, target, raw remote
JSON and observed local image. Modified buffers, under any name, defer
application, recovery and acknowledgment (L14). An unmodified cached buffer that disagrees with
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
| `file-unwritable` | The person cannot write the file: nothing is written (slice 0i) |
| `file-encoding` | The Org contract would not read the file (not UTF-8, a BOM, a NUL, CR LF, a coding cookie for another coding), or a live buffer's coding is not UTF-8: it is not rewritten (slice 0i) |
| `file-owner` | The person does not own the file, which a rename would give to this user (slice 0i fix round) |
| `directory-unwritable` | The rename needs the directory, which the person cannot write (slice 0i fix round) |
| `file-hard-linked` | A rename would split a file with a second name (slice 0i fix round) |
| `buffer-read-only` | The buffer visiting the file is read-only (slice 0i fix round) |
| `text-read-only` | Text in the node is read-only (slice 0i fix round) |

The last seven are states of the file or its buffer: such a review holds
while that state stands and is dropped once it changes, and the intent is
tried again ([local-boundary.md](local-boundary.md#l3-l10-the-workers-write)).
Two more causes defer with no review: a buffer of a file renamed outside
Emacs (`buffer-file-moved`) and two buffers on one file (`two-buffers`); a
file another program changed between the read and the rename is read and
tried once more, then deferred (`changed-underneath`).

## Crash matrix

Each disposable Emacs writer kills itself with SIGKILL at its named checkpoint.
The coordinator closes SQLite before launching the writer, then opens a
fresh connection after SIGKILL, recovers and repeats recovery twice. No
other client connection remains alive during the writer's crash.
There are no sleep-based race preconditions.

| Checkpoint | Disk | SQLite before recovery | Recovery |
|---|---|---|---|
| Before intent commit | Old node | Base 7; incoming 8; no intent | Queued, ready for another fetch/prepare |
| After intent commit | Old node | Base 7; intent/incoming 8 | Retire the untouched intent; incoming 8 waits queued (L4) |
| After buffer edit, before save | Old node | Base 7; intent/incoming 8 | Retire the untouched intent; incoming 8 waits queued (L4) |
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

The checked snapshot is the server pin, `4891289fe330bafffed03bb22e7f84c78d0d24ec`,
rerun on 2026-12-14 with the same result. Before it the pin was `4b829a3`,
run on 2026-12-13, `748a236`, run on 2026-12-06, `6c2d7a1`,
run on 2026-12-04 in slice M1r1, `453cf48`, run on 2026-12-02 in slice 0g,
and `eec26de`, run on 2026-11-30; the first run was at `2f0075a`
(historical: on no branch now).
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

- **73 incoming ERT specifications pass**, including six actual process-crash
  checkpoints; 29 of them are slice 0i's and its fix round's, each watched failing on
  the prototype as it was, or against the mutant it was written for
  ([local-boundary.md](local-boundary.md)).
- The mutation run reports **110 mutants: 109 killed, 1 survived**, 45 of them slice 0i's and
  its fix round's (the review's blind mutants B14 to B16 among them); the
  survivor, `apply-buffer-drops-modified-check`, is equivalent since L14 was
  fixed, with its reason in the record. Two blind sets are among them,
  each written without reading the tests: of the first, all 11 survived; of
  the second, written after the first set's specs, 5 of 6 did and the sixth
  was killed only by an Emacs error. A third set would likely find more. See [incoming-write-mutations.md](incoming-write-mutations.md).
- The defect the 0b specs exposed is fixed in slice 0i (L14): a buffer that
  visits the file through a link or a hard link is found by every guard.
- The live HTTP tag-only revision/file-save-crash case passed before slice 0i;
  it runs the new write path and was not rerun (it needs the host and a server).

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
concurrent writers. They kill before or after the write, not inside it; the
rename makes the replacement whole. What is claimed about power loss, and
what is not, is in [local-boundary.md](local-boundary.md#l2-durable): no
power loss was tested. Missing files, multiple scopes or workers, and the
outbound save hook's coordination still need their own checks.

Next: define the complete node/Org projection, connect the reconciliation
handoff to guarded resolution, and integrate the durable worker with those
boundaries. Techo has since [decided the feed contract](feed-contract.md);
ingestion still needs a built-server HTTP gate and the corrected client checks.
The [production integration plan](production-worker-and-feed.md) separates the
work available now from the feed-dependent milestones and their exit checks.
