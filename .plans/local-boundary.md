# The local boundary

Status: **accepted**, slice 0i of [M0](m0.md), 2026-12-02; its fix round
2026-12-02. The rules at the boundary between the client, the Org files,
Emacs buffers and the SQLite store. They are fixed in the prototypes and
held by ERT; they are not production code. M1 builds the store and the
worker on them.

The rules live here, once. The prototype is [local-boundary.el](local-boundary.el);
[incoming-write.el](incoming-write.el), [probe-save-recovery.el](probe-save-recovery.el)
and [probe-task-promotion.el](probe-task-promotion.el) are built on it. Each
review experiment for these gaps is an ERT case that was watched failing
on the prototypes as they were and passes now.

## What it closes

The review's gaps ([reviews/2026-11-29](reviews/2026-11-29/README.md), "Local
boundary"), L14 and L15 found in slice 0b, and decision 9. Experiments are
under `reviews/2026-11-29/local/`. A case named `techo-in-` is in
[check-incoming-writes.el](check-incoming-writes.el), `techo-lb-` in
[check-local-boundary.el](check-local-boundary.el), `techo-tags-` in
[check-org-tags.el](check-org-tags.el).

| Gap | Rule | ERT cases | Review experiment |
|---|---|---|---|
| B4, promotion into one file | [Promotion](#promotion-b4-l6): one file under two names is refused; the subtree is kept until the create is acknowledged | `techo-lb-promotion-refuses-one-file-under-two-names`, `techo-lb-promotion-keeps-the-subtree-until-the-create-is-acknowledged` | `exp-promo.el` P1, `variants/samefile.patch` |
| L1, nested transactions | [One transaction wrapper](#l1-one-transaction-wrapper) | `techo-lb-nested-transaction-signals-and-rolls-back`, `techo-lb-failed-begin-runs-nothing`, `techo-lb-failed-commit-signals-and-rolls-back`, `techo-lb-no-file-write-inside-a-transaction`, `techo-lb-no-yield-inside-a-transaction`, `techo-lb-reads-report-a-broken-page`, `techo-lb-exec-only-writes`, `techo-lb-prototypes-use-the-wrapper-the-cursor-and-truenames` | `exp-sql3.el` |
| L2, files not fsynced | [Durable](#l2-durable) | `techo-in-write-is-durable-before-the-ack`, `techo-lb-closed-file-write-is-exact-synced-and-atomic`, `techo-lb-stores-sync-fully-and-wait-briefly`, `techo-lb-a-failed-sync-is-an-error` | `variants/nosync.patch` |
| L3, hooks and prompts inside the write | [The worker's write](#l3-l10-the-workers-write) | `techo-in-worker-write-runs-no-hook-and-no-timer`, `techo-in-failed-write-restores-the-buffer`, `techo-in-unwritable-file-goes-to-review`, `techo-in-live-apply-takes-no-lock-file`, `techo-lb-a-worker-write-is-never-reentered`, `techo-lb-failed-write-restores-the-live-buffer` | `exp-save.el` E3, E4, E5; `exp-save2.el` E4b |
| L4, an untouched file reviewed | [An untouched intent is retired](#l4-an-untouched-intent-is-retired) | `techo-in-untouched-intent-is-retired`, `techo-in-crash-after-intent`, `techo-in-crash-before-save`, `techo-in-ack-rechecks-actual-disk` | `exp-scan.el` K4 |
| L6, a dirty capture buffer destroyed | [Promotion](#promotion-b4-l6) | `techo-lb-promotion-never-destroys-a-dirty-capture-buffer`, `techo-lb-promotion-reviews-a-stale-capture-buffer`, `techo-lb-promotion-follows-the-recorded-capture-target` | `exp-promo-dirty.el` P3 |
| L7, lock files and conflict copies in the scan | [The scan](#l7-l12-l15-the-scan) | `techo-lb-scan-skips-lock-backup-and-conflict-files`, `techo-lb-scan-survives-an-emacs-lock-file`, `techo-lb-scan-blocks-an-id-in-two-files`, `techo-lb-scan-keeps-an-error-with-its-file`, `techo-lb-scan-reads-each-file-once` | `exp-scan.el` K1, K2; `exp-crashlock.el` K5 |
| L8, changes outside Emacs | [Changes made outside Emacs](#l8-changes-made-outside-emacs) | `techo-lb-detect-reads-status-then-hash`, `techo-lb-own-write-is-not-an-external-change`, `techo-in-own-write-is-not-an-external-change`, `techo-lb-unavailable-tree-marks-nothing-missing`, `techo-lb-an-older-base-is-a-rollback`, `techo-lb-many-external-changes-are-held`, `techo-lb-notifications-name-the-changed-file` | none: Reported |
| L9, view and undo | [Live buffers](#l9-l11-l14-live-buffers) | `techo-in-live-apply-keeps-the-view`, `techo-in-live-apply-is-no-undo-step` | `exp-live.el` L2, L3 |
| L10, what the save writes | [The worker's write](#l3-l10-the-workers-write); 0e decided what is written | `techo-in-target-without-final-newline-is-written-exactly`, `techo-in-file-not-in-utf-8-is-not-rewritten`, `techo-lb-decode-agrees-with-the-contract` | `exp-save.el` E1, E2; `exp-save2.el` E2b |
| L11, L14, guards by file name | [Live buffers](#l9-l11-l14-live-buffers) | `techo-in-symlinked-buffer-defers-every-step`, `techo-in-hard-linked-buffer-defers`, `techo-in-recovery-sees-a-stale-buffer-through-a-link`, `techo-in-apply-through-a-link-updates-the-linked-buffer`, `techo-lb-buffers-are-found-under-any-name` | `exp-scan.el` K3 |
| L12, the scan's cost | [The scan](#the-budget-l12) | `techo-lb-scan-2000-notes-in-chunks-with-no-mode-hook`, `techo-lb-org-text-reads-each-file-own-keywords`; [probe-scan-budget.el](probe-scan-budget.el) | `exp-live.el` L1 |
| L15, a drawer after a comment | [The scan](#l7-l12-l15-the-scan) | `techo-tags-file-drawer-after-comment-lines` | found in 0b ([traps.md](traps.md)) |
| Decision 9, two clients on one tree | [Two running clients](#two-running-clients-on-one-synced-tree-decision-9) | `techo-lb-two-running-clients-are-refused`, `techo-lb-own-heartbeat-ahead-is-watched-then-adopted`, `techo-lb-beat-commits-its-counter-before-its-file`, `techo-lb-heartbeats-are-dot-files-the-scan-never-reads` | none |

Not this slice's: **L5** was closed by slice 0e in design
([body-contract.md](body-contract.md), "Links resolve through Org"); no
prototype registers IDs with `org-id` yet. **L13** was closed by slice 0f
([identity.md](identity.md), "Busy timeout" and "When the timeout
expires"; the probe's `busy-store-never-fails-a-save`).

### The review of 0i

A read-only review of this slice (2026-12-02) found two faults that lose
the person's text (S1), nine that write wrongly or loop (S2), and lesser
ones (S3). Its experiments are under `reviews/2026-11-29/work/0i-review/`.
Each is an ERT case now, watched failing on the slice as it was, and
fixed:

| Finding | Rule | ERT cases | Experiment |
|---|---|---|---|
| S1, a coding cookie double-encoded the person's text | [Bytes, never Emacs's decoding](#l3-l10-the-workers-write) | `techo-in-coding-cookie-file-is-not-rewritten`, `techo-in-written-text-comes-from-the-contract-decoder`, `techo-lb-read-text-refuses-a-coding-cookie` | `exp1-coding-cookie.el` |
| S1, a buffer marked saved with a sync tool's time | [The receipt](#l2-durable) | `techo-in-persons-save-after-a-racing-sync-is-questioned`, `techo-lb-write-returns-what-it-wrote` | `exp12-mark-saved-race.el` |
| S2, an outside write before the rename overwritten | [Stat again before the rename](#l2-durable) | `techo-in-outside-write-before-the-rename-is-kept`, `techo-lb-write-refuses-a-file-changed-since-it-was-read` | `exp2-check-to-rename.el` |
| S2, a sync tool's write recorded as the worker's | [The receipt](#l8-changes-made-outside-emacs) | `techo-in-own-write-record-is-what-the-worker-wrote` | `exp3-own-write-absorbs.el` |
| S2, refusals escaping as signals, the fetch looping | [Blocked writes](#l3-l10-the-workers-write) | `techo-in-blocked-writes-are-reviewed-until-their-cause-changes`, `techo-in-file-owned-by-another-user-is-not-written` | `exp4-file-attrs.el`, `exp14-hardlink-apply.el` |
| S2, a TRAMP buffer breaking every guard | [Remote names](#l9-l11-l14-live-buffers) | `techo-in-remote-buffer-is-not-looked-at`, `techo-lb-buffers-unquote-names-and-skip-remote-ones` | `exp17-tramp.el` |
| S2, a buffer of a file renamed outside Emacs | [Moved buffers](#l9-l11-l14-live-buffers) | `techo-in-buffer-of-a-moved-file-is-not-edited` | `exp13-renamed-visited.el` |
| S2, the heartbeat: a permanent refusal, conflict copies dropped | [Two running clients](#two-running-clients-on-one-synced-tree-decision-9) | `techo-lb-own-heartbeat-ahead-is-watched-then-adopted`, `techo-lb-beat-commits-its-counter-before-its-file`, `techo-lb-heartbeats-are-dot-files-the-scan-never-reads`, `techo-lb-two-running-clients-are-refused` | `exp9-peers.el` |
| S2, the source spec matched only `(NAME ` | [One transaction wrapper](#l1-one-transaction-wrapper) | `techo-lb-prototypes-use-the-wrapper-the-cursor-and-truenames`, `techo-lb-exec-only-writes` | `spec_mutants.py` |
| S2, S3, fifteen blind mutants survived | Specs for each rule; the mutants in the runners under their names | see [Verification](#verification) | `blind_mutants.py` |
| S2, named conflict copies skipped silently | [The scan](#l7-l12-l15-the-scan) | `techo-lb-scan-blocks-an-id-in-two-files` | — |
| S3, the budget measured after a forced collection | [The budget](#the-budget-l12) | [probe-scan-budget.el](probe-scan-budget.el) | `exp7-scan-blocks.el` |
| S3, temporary files left by a kill | [Start-up](#l3-l10-the-workers-write) | `techo-lb-leftover-temporary-files-are-removed` | `exp4-file-attrs.el` (e) |
| S3, owner and group | [Blocked writes](#l3-l10-the-workers-write); group under [not claimed](#l2-durable) | `techo-in-file-owned-by-another-user-is-not-written` | `exp4-file-attrs.el` (b) |
| S3, `/:` names and two buffers on one file | [Live buffers](#l9-l11-l14-live-buffers) | `techo-in-buffer-under-a-quoted-name-is-found`, `techo-in-two-buffers-on-one-file-defer`, `techo-in-recovery-checks-every-buffer-on-the-file` | `exp5-aliases.el` |
| S3, promotion published before its files were synced | [Promotion](#promotion-b4-l6) | `techo-lb-promotion-syncs-before-it-commits` | — |

One decision was refined: a buffer visiting an ASCII-only file has the
coding `undecided-unix` (Emacs decides at the first non-ASCII save), not
a UTF-8 one, so a rule "only UTF-8 buffers" would refuse every such
buffer. `undecided` with Unix line ends counts as UTF-8, and the worker
marks the buffer `utf-8-unix` once it has written UTF-8 bytes into the
file.

## L1: one transaction wrapper

Every prototype transaction goes through `techo-lb-transaction`, every
store read through a cursor (`techo-lb-rows`, identity.md's
`reads-signal`), and every write through `techo-lb-exec`.
`techo-lb-prototypes-use-the-wrapper-the-cursor-and-truenames` reads each
prototype form by form and walks every symbol, in any position (called,
quoted, sharp-quoted, through `funcall` or `apply`): `sqlite-select`,
`sqlite-execute`, `sqlite-transaction`, `sqlite-commit`,
`sqlite-rollback`, `sqlite-pragma` and `with-sqlite-transaction` appear
only inside those helpers; `get-file-buffer` and `find-buffer-visiting`
nowhere; `insert-file-contents` nowhere (S1); `find-file-noselect` only in
the probes' stand-ins for the person's own saves. The review's five
bypasses of the first version of this spec (`funcall`, `apply`, a read
through `sqlite-execute`, a raw BEGIN, an alias of the buffer lookup)
each fail it now.

- **Depth is tracked.** A transaction on a store that already has one
  open through the wrapper signals `techo-lb-nested` and runs nothing.
  Emacs's `with-sqlite-transaction` ignored the failed inner BEGIN, and the
  inner COMMIT committed the outer work: rows 1, 2 and 3 survived the
  outer failure.
- **BEGIN and COMMIT are checked.** `sqlite-transaction` and
  `sqlite-commit` return nil, not a signal, when they fail. A failed BEGIN
  runs nothing; a failed COMMIT (a deferred foreign key, a busy store)
  rolls back and signals `techo-lb-transaction-failed`. Emacs's wrapper
  rolled back and returned as though it had committed.
- **One write path.** `techo-lb-exec` runs statements that change rows. A
  read through it, or a transaction statement, signals
  `techo-lb-not-a-write` at run time: `sqlite-execute` answers a query
  with the rows read before a failing step, or a change count when there
  are none.
- **No transaction across a write or a yield.** A worker write inside a
  transaction signals `techo-lb-write-in-transaction`; a scan that would
  yield between chunks with one open signals before it yields. A timer
  run at a yield could start a save hook's transaction inside it.

## L2: durable

The store opens with WAL, `synchronous=FULL` and the 100 ms busy wait,
each read back (`techo-lb-open-store`; `techo-probe-open` is it). The
review's `nosync.patch` passed every probe with `synchronous=OFF`; the
store spec now fails on it.

A worker write is durable before it is acknowledged, and is the worker's
own:

1. The file is read once, its status (inode, size, modification time to
   the nanosecond) taken before its bytes (`techo-lb-read-text`).
2. The new text goes to a temporary dot file beside the file's truename,
   written with `write-region-inhibit-fsync` nil, so `write-region`
   fsyncs it. Batch Emacs's default is t ([traps.md](traps.md)), so no
   probe's `save-buffer` was ever synced. The temporary file takes the
   file's mode bits; its attributes, and the hash of the bytes written,
   are the write's **receipt**.
3. Immediately before the rename the file is taken again. Another inode,
   size or modification time means another program wrote it since the
   read: the write is abandoned, its temporary file removed, and
   `techo-lb-changed-underneath` signalled. The incoming apply starts
   again from the read, once, then defers (`changed-underneath`). Before,
   a sync tool's edit landing in that window was overwritten and apply
   said `applied`.
4. It is renamed over the truename and the directory is synced; the
   acknowledgment syncs the file and its directory again
   (`techo-lb-sync-function`; recovery acknowledges a file written before
   a crash, which only this sync makes durable).
5. A live buffer is marked saved from the receipt: the modification time
   and file number of the worker's own file, never a stat after the
   rename, which can be a sync tool's file. Emacs then asks before the
   person's next save goes over that file; before, it did not ask, and
   the sync tool's edit was lost.
6. Only then does the acknowledgment's transaction commit, recording the
   receipt (L8).

Elisp can fsync only a file it writes; a directory, or a file written
before, is synced through coreutils' `sync NAME...`, which fsyncs each
name. Its failure is an error (`techo-lb-a-failed-sync-is-an-error`), so no
acknowledgment follows.

**What is claimed about power loss.** On a local file system that honours
fsync and an atomic rename, with a disk that does not lie about its cache:
an acknowledged write's text is on disk; a write not yet acknowledged
leaves either the old file or the new one, never a mix, and recovery
acknowledges it, retires it (L4) or sends it to review. **Not claimed:**
no power loss was tested, only process kills; network and FUSE file
systems (sync clients' virtual folders); macOS, where fsync(2) does not
flush the drive's cache and nothing here asks for `F_FULLFSYNC`; the
person's own saves, which are Emacs's (interactive Emacs fsyncs by
default); extended attributes and ACLs, which the rename does not copy;
the file's group, which the new file takes from the worker's user unless
the directory is setgid (its owner is checked: below); the promotion's
two files, each durable alone, with the store's intent covering the gap
between them. And **a window remains** between the last stat and the
rename, with no I/O between them: 1 to 2 microseconds measured in the
container (50 applies, closed file and live buffer); a write in place in
that window, or one that keeps inode, size and modification time to the
nanosecond, is not seen.

## L3, L10: the worker's write

The worker never calls `save-buffer` and never visits a file
(`techo-lb-write-file`, `techo-lb-replace-and-write`):

- **No hook runs**: not `before-save-hook` (whitespace or time-stamp
  hooks change the bytes, and one that yields lets a timer change the
  file mid-write, the review's E4), `write-file-functions` and
  `write-contents-functions` (they may take the write over),
  `after-save-hook` (the client's own save hook records saves; the
  worker records its write with its acknowledgment), `find-file-hook` or
  any mode hook (a closed file is read into a temporary buffer with
  `delay-mode-hooks`). With none run, none can prompt or yield, and no
  timer runs inside the write (`call-process` for the sync runs none).
- **No prompt**: no "write-protected; save anyway?", no coding system
  question, no final newline query, no "changed on disk" (the buffer is
  compared with the disk first; Emacs's own check then finds them equal,
  [traps.md](traps.md)). Every file operation runs with `non-essential`
  t, so a remote name can neither connect nor prompt.
- **Bytes, never Emacs's decoding (S1).** Every byte the worker reads
  comes raw and is decoded as strict UTF-8 by the contract's rules
  (`techo-lb-read-text`), never through `insert-file-contents`, which
  decodes by Emacs's detection and the person's settings. A file whose
  coding cookie (its first line, its second after `#!`, or its Local
  Variables) names anything but UTF-8 with Unix line ends is refused
  (`file-encoding`), and so is a live buffer whose coding is not UTF-8:
  Emacs reads them otherwise, and the person's other text came back
  double-encoded. A file the contract would not read (a BOM, bytes not
  UTF-8, a NUL, CR LF line ends) is not rewritten either.
- **Exactly the bytes meant**: UTF-8 with Unix line ends, no final
  newline added (`require-final-newline` is `save-buffer`'s).
- **No lock file, no backup**: no `.#tasks.org` link in the tree, no `~`
  file; the rename is the only change in the directory.
- **One write at a time**: a write begun inside another (from a timer
  or a sync function) signals `techo-lb-reentered`.
- **A failure restores the buffer.** Before the file is replaced, the
  buffer's text, modified flag and undo list are put back and the error
  is signalled; the intent and the base stay for a later turn. After the
  rename (the sync failed), the disk holds the new text, so the buffer
  keeps it, marked saved from the receipt, and the error is signalled;
  recovery acknowledges once a sync succeeds.

**Blocked writes go to review, and wait for their cause (S2).** Before
writing, apply checks what would refuse the write, and gives each its
own review reason, with the file's state at that moment: `file-encoding`
(above), `file-owner` (a rename would give the file to this user),
`file-unwritable`, `directory-unwritable` (the rename needs the directory,
where the person's own save writes in place), `file-hard-linked` (a rename
would split the file, J3; checked through a symbolic link too),
`buffer-read-only` and `text-read-only` (text another mode made read-only
in the node). Before, each escaped apply as a raw signal: nothing was
reviewed, recovery retired the untouched intent, and the next fetch met
the same refusal again, for ever. Such a review holds while the file's
state (its status, its directory's, and its buffers' read-only flags,
ticks, coding and read-only text) is the same; once it changes, the
review is dropped, the untouched intent retired, and the next target
applies. Two more causes defer instead, with no review: a buffer found
by its file number whose name no longer names the file
(`buffer-file-moved`), and two buffers on one file (`two-buffers`).

**Start-up.** A write killed before its rename leaves its `.techo-write-`
file. At start-up recovery every such file in the tree that no write in
progress owns is removed (`techo-lb-remove-leftover-temporaries`). A sync
tool may have carried one to another device already; that device's own
start-up removes it there.

In production since M5 A3 the sweep after an open walks the Techo directory,
a folder an item, while the session holds its lock. Each folder is judged at
its own turn: no link is followed, and no dot folder is entered, nor one that
holds a `.techo-account` or `.techo-lock`, which is another tree. A file goes
only when its name is `.techo-write-` and exactly six letters or digits, as
Emacs makes them. A person's own file of such a name, `.techo-write-backup`
for one, still goes.

## L4: an untouched intent is retired

An intent whose node on disk is still its before-image was never written:
recovery and acknowledgment retire it (`retired`), not review it. The
incoming work stays, so the next fetch prepares again. This is safe
because the file then equals the base the intent started from. The crash
checkpoints "after intent commit" and "after buffer edit, before save"
now end `retired` and `queued`.

## L9, L11, L14: live buffers

- **Found under any name.** Every guard (prepare, apply, recovery,
  acknowledgment, promotion) finds the buffers visiting a file by
  truename, through a link, and by inode and device, through a hard link
  (`techo-lb-buffers`). The truename is asked as well as the inode
  because a rename leaves a buffer's recorded file number stale. A `/:`
  quoted name is unquoted first: its truename kept the `/:`, and a buffer
  holding the person's unsaved edit went unseen once a rename had made
  its number stale.
- **Remote buffers are not looked at.** A buffer that once visited a
  remote file is skipped (`file-remote-p`, which opens no connection):
  taking its truename made TRAMP try to connect, so every guard signalled.
  A tree on a remote name is not supported: the scope check calls it
  `remote` and asks nothing more.
- **A buffer of a moved file is not edited.** A file renamed outside
  Emacs while a buffer still visits its old name: the buffer is found by
  its file number, but its name no longer names the file, so the apply
  defers (`buffer-file-moved`). Before, it was edited and left modified,
  and the person's save brought the old name back.
- **Two buffers on one file defer** (`two-buffers`): writing one left the
  other stale. Every buffer on the file is compared with the disk at
  recovery and acknowledgment, not the first.
- **The view stays.** The change goes through `replace-region-contents`,
  which edits only what differs: point, the mark, narrowing and folding
  outside the changed lines stay. Before, a Note's point went to its
  start and its folds opened.
- **No undo step.** The edit is recorded only for `atomic-change-group`;
  on success the buffer's undo list is emptied. `undo` then says "No
  further undo information": it cannot put the remote text back as a
  local edit that the next save would upload. The cost: undo of the
  person's earlier, saved edits in that buffer is gone (J1).
- **Marked saved** from the write's receipt (L2).
- **Equivalent now:** the incoming mutant
  `apply-buffer-drops-modified-check` survives. Apply defers first when
  any buffer visiting the file under any name is modified, and the buffer
  it then works in is one of those; its spec reached apply's own check
  only through the file-name gap. Listed in the
  [incoming-write mutation record](incoming-write-mutations.md).

### Production twins (slice M2c1)

Each 0i case for live buffers, and the production specs that are its
twin. The records check (`live-buffer-twins` in
[check-records.py](check-records.py)) fails when this table is missing,
when one of the 0i cases has no row or a row names another, when a
case or twin cell is blank, when a case is not an ERT spec under
`.plans/`, or when a twin is not one under `test/`.

| # | 0i case | Rule | Production twin | How production differs |
|---|---|---|---|---|
| 1 | `techo-in-live-apply-keeps-the-view` | L9 | `techo-note-test-refresh-keeps-point-and-narrowing`, `techo-note-test-refresh-keeps-the-mark-and-the-folds`, `techo-sync-test-an-open-unmodified-buffer-takes-the-remote-change` | |
| 2 | `techo-in-live-apply-is-no-undo-step` | L9 | `techo-note-test-refresh-is-no-undo-step`, `techo-note-test-refresh-marks-the-buffer-saved` | |
| 3 | `techo-in-symlinked-buffer-defers-every-step` | L11, L14 | `techo-note-test-finds-a-buffer-through-a-symlink`, `techo-sync-test-an-edited-buffer-through-a-link-holds-every-step` | Production's steps are the feed's item and a settle take, which hold the Note behind; a merge, which waits (`:apply-held`); an undo, which is refused; and recovery, which keeps the intent it found. None makes an intent. |
| 4 | `techo-in-hard-linked-buffer-defers` | L14 | `techo-note-test-finds-a-buffer-by-the-file-its-name-holds-now`, `techo-sync-test-an-edited-buffer-through-a-hard-link-holds-its-note` | The Note is held behind for the edits; the hard link would hold it too. |
| 5 | `techo-in-recovery-sees-a-stale-buffer-through-a-link` | L14 | `techo-sync-test-recovery-keeps-the-intent-while-a-buffer-is-stale`, `techo-sync-test-recovery-checks-every-buffer-on-the-file`, `techo-sync-test-a-held-write-names-its-buffer-in-every-command`, `techo-sync-test-a-save-from-a-held-buffer-merges-on-the-old-base` | The intent is kept, its words naming the buffer and the fix, till the buffer holds the file's text; a save from that buffer goes on the old base and merges. The prototype sent it to review. |
| 6 | `techo-in-apply-through-a-link-updates-the-linked-buffer` | L14 | `techo-sync-test-a-buffer-through-a-link-takes-the-remote-change` | |
| 7 | `techo-lb-buffers-are-found-under-any-name` | L11, L14 | `techo-note-test-finds-a-buffer-through-a-symlink`, `techo-note-test-finds-a-link-s-buffer-after-a-rename`, `techo-note-test-finds-a-buffer-by-the-file-its-name-holds-now` | |
| 8 | `techo-in-remote-buffer-is-not-looked-at`, `techo-lb-buffers-unquote-names-and-skip-remote-ones` | S2, S3 | `techo-note-test-never-looks-at-a-remote-buffer`, `techo-note-test-finds-a-buffer-under-a-quoted-name`, `techo-sync-test-a-remote-buffer-is-not-looked-at`, `techo-sync-test-a-quoted-buffer-of-a-gone-file-holds-the-undo`, `techo-sync-test-the-save-hook-is-cheap` | TRAMP is asked only whether a buffer's name is remote. A quoted name's buffer is also found by the file number its name holds now; its name, unquoted, finds it when the file is gone. |
| 9 | `techo-in-buffer-of-a-moved-file-is-not-edited` | S2 | `techo-sync-test-the-buffer-of-a-moved-file-is-not-edited` | By design: a buffer is matched by the file its name holds now, so the buffer of a moved file is not found and is left as it was, and the file is written under its new name. The prototype found it by the number it recorded and deferred (`buffer-file-moved`). |
| 10 | `techo-in-buffer-under-a-quoted-name-is-found` | S3 | `techo-note-test-finds-a-buffer-under-a-quoted-name`, `techo-sync-test-an-edited-buffer-under-a-quoted-name-holds-its-note`, `techo-sync-test-a-buffer-under-a-quoted-name-takes-the-remote-change`, `techo-sync-test-a-quoted-buffer-of-a-gone-file-holds-the-undo` | |
| 11 | `techo-in-two-buffers-on-one-file-defer` | S3 | `techo-sync-test-two-buffers-hold-their-note`, `techo-sync-test-buffer-problem-two-buffers` | |
| 12 | `techo-in-recovery-checks-every-buffer-on-the-file` | S3 | `techo-sync-test-recovery-checks-every-buffer-on-the-file`, `techo-sync-test-recovery-buffer-problem-other-text` | Recovery keeps the intent, as in row 5. |
| 13 | `techo-in-persons-save-after-a-racing-sync-is-questioned`, `techo-lb-write-returns-what-it-wrote` | S1 | `techo-note-test-a-save-after-a-racing-write-is-questioned`, `techo-note-test-refresh-marks-the-buffer-saved`, `techo-note-test-writes-exact-bytes-with-no-hook` | |
| 14 | `techo-in-failed-write-restores-the-buffer`, `techo-lb-failed-write-restores-the-live-buffer` | L3 | `techo-sync-test-a-failed-write-leaves-the-buffer-as-it-was`, `techo-sync-test-a-failed-sync-still-refreshes-the-buffer` | |
| 15 | `techo-in-live-apply-takes-no-lock-file` | L3 | `techo-note-test-refresh-takes-no-lock-file` | |
| 16 | `techo-in-worker-write-runs-no-hook-and-no-timer` | L3 | `techo-note-test-refresh-runs-no-save-hook-and-no-timer`, `techo-note-test-writes-exact-bytes-with-no-hook` | |
| 17 | `techo-lb-a-worker-write-is-never-reentered` | L3 | `techo-note-test-a-write-inside-a-write-is-refused` | |

## Promotion (B4, L6)

- **One file under two names is refused**, before anything is
  recorded: the capture target is the Note's own file by truename or by
  inode (`same-file`). Writing both into one file lost the Task. A Task
  heading inside the Note's text would make the Note refused anyway
  (body-contract.md, F5, decided).
- **The person's capture target**: the intent records the target it was
  prepared for, and recovery writes there whatever the setting says by
  then.
- **A dirty buffer is never destroyed.** While a buffer of either file,
  under any name, is modified, promotion waits (`deferred`); a buffer
  that no longer equals the disk sends it to review. A live buffer is
  written in place, as above, and never killed.
- **Durable before published**: both files and their directories are
  synced before the transaction that publishes the create, as an
  acknowledgment's are.
- **The subtree is kept until the create is acknowledged**: the final
  transaction moves it from the intent to a `promoted` record, which the
  create's acknowledgment retires.

## L7, L12, L15: the scan

- **Which files.** The `.org` files under the Techo directory, not
  entering dot directories (`.git`, Syncthing's `.stversions`) or links
  to directories. Skipped by name (`techo-lb-skip-reason`): Emacs lock
  links `.#NAME`, any other dot file (the account marker, the tree lock,
  heartbeats, the write's temporary files), auto-save `#NAME#`, backups
  `NAME~` and `NAME.~N~`, and sync tools' conflict copies: Syncthing
  `NAME.sync-conflict-YYYYMMDD-HHMMSS-DEVICE.EXT`; Dropbox `NAME (WHO's
  conflicted copy DATE).EXT`, `(Case Conflict)`, `(Selective Sync
  Conflict)`, which Nextcloud's `(conflicted copy DATE TIME)` also
  matches; older ownCloud `NAME_conflict-DATE-TIME.EXT` (from the tools'
  documentation, not run here). A file reached by two names is read once.
  Org's archive file `NAME.org_archive` is no longer skipped (M3e0's
  A3): it is listed and read as one more Org file, and an ID in it and in
  `NAME.org` is an identity conflict like any other.
  `techo-lb-archive-source` names its source; nothing here reads the
  file under its source's context, which the production client does
  ([M3e7](one-note.md#archive-in-the-shell-m3e7)): there a heading in both
  files is held, silently till F is saved, for Org saves the archive file
  first. The archive file of a file
  that is not Org is skipped.
- **A named conflict copy is shown, not indexed.** The scan returns the
  copies it skipped (`:conflict-copies`) for the shell to show the
  person: a copy may hold the other device's only edit, and the client
  does not merge it.
- **Git's conflict markers** (`<<<<<<<`, `=======`, `>>>>>>>` at line
  starts, in that order) make the file refused whole until resolved,
  with the reason naming them. Unindented, they refuse the file even
  inside an example or source block, where they may be text.
- **An ID in two files**, or twice in one (a copy no pattern names,
  iCloud's `note 2.org` say) is an identity conflict: neither file is
  indexed or uploaded, the index keeps what it had, and both are named
  for the person. Before, each scan flipped the index between the two
  bodies (J9).
- **An error stays with its file**: a dangling link, bytes the contract
  refuses, a drawer the reader refuses. The others are indexed. Before,
  the lock link stopped the whole scan with `file-missing`.
- **L15**: Org reads a file node's drawer after comment lines, so an
  unterminated one there is invalid, as at the top of the file; it read
  as absent. After a blank line or a keyword Org sees no drawer, and
  neither does the reader.

### The scan in production (M5 A2)

The rules above are the prototype's. `techo-scan.el` is built, 2027-01-01,
and nothing calls it before A4. Where it differs:

- **Which files.** Read: `NAME.org`, `NAME.org_archive`, and
  `NAME.org_trash`, which holds a trashed Note's ID. A file Techo syncs
  already is never skipped by name. Every other file is listed with the
  reason it was skipped.
- **Links.** A link to a folder is entered like a folder, and a link to a
  file is read, outside the tree too: the person put it there. Each
  directory and each file counts once, by inode and device, its own name
  before one through a link. No dot directory is entered, and none more
  than 32 deep.
- **Not looked behind:** a folder that cannot be read or is too deep, and
  a link whose target cannot be looked at. Any node may be there, so each
  holds every node, by name. A dead link holds none: it is listed
  (`:dangling`) for the person.
- **Skipped files are searched.** One of another extension, a conflict
  copy or a backup may hold a person's text, so its bytes are searched for
  node IDs, up to 4 MiB. A node found there, with no place of its own, is
  held (`skipped`); until the search is done, every node with no place is
  (`pending`). A larger or unreadable one is listed (`:unsearched`). Lock
  links, dot files and auto-save files are not searched.
- **The IDs in a file** are read by production's own drawer reading. An
  ID line that reading does not take (after a blank line, twice in a
  drawer, a word after the ID, an example in a block) gives a `line`
  place. Nobody can say what node that text is, so the node is held.
- **A file that is not text** by the contract, or holds git's conflict
  markers, is searched as bytes: only the nodes found there are held. One
  that cannot be read, or has a NUL byte, holds every node, by name.
- **An ID in two places** is held, and each place is named.
- **The result is a fold:** a piece for each file, joined in any order, so
  the scan can be cut anywhere.

### The budget (L12)

Files are read in chunks of 10 with no transaction open, yielding between
chunks (production: a timer), then indexed in one transaction. No mode
hook runs: one hidden Org buffer, made with `delay-mode-hooks`, is reused,
and reads a file's Org options only when the file, or the one before it,
sets them. Bytes are checked against the contract with regexps
(`techo-lb-decode`): the contract's own decoder cost 0.3 ms a Note
([traps.md](traps.md)). A routine pass compares each file's status with
the store and reads only a file whose status moved.

Measured in the pinned container (Emacs 30.2, `-Q`) on 2,000 Notes of
2 KB, by [probe-scan-budget.el](probe-scan-budget.el): five runs each,
with no garbage collection forced before a run (forcing one, as the first
version of the probe did, hid the worst chunk: the review's `exp7`), the
worst run counted, on 2026-12-02:

| What blocks Emacs | Measured | Budget |
|---|---|---|
| The longest chunk of 10 files, one garbage collection (25 to 29 ms) in it | 35 to 37 ms | 40 ms |
| The index transaction ending a cold scan, 2,000 rows | 51 to 53 ms | 60 ms |
| A routine pass, nothing changed, in one block | 55 to 59 ms | 70 ms |
| The hidden Org buffer's setup | 77 to 82 ms, once a session | none: done at enable, before any scan |
| A cold scan in all, not one block | 1.21 to 1.29 s | none |

A chunk of 25 files took 45 ms at worst: a collection alone is 25 to
29 ms here, so only a small chunk stays under 40 ms. The review measured
0.9 s in one go, running `org-mode-hook` 2,000 times. The index
transaction and the routine pass run as one block each, at the cost
above (J11). A person's own configuration makes garbage collection slower
than `-Q` does; no chunk size can hide one collection. So M5's 50 ms
counts Techo's own work, a collection named apart ([P5](milestones.md#the-owners-decisions-for-m5-2027-01-01),
2027-01-01). These are the prototype's blocks: production's scan is not called yet,
and its own are larger ([M5c](milestones.md#m5c-responsiveness)).

**Production, 2027-01-01.** What the production code blocks Emacs for, by
`make probe-responsiveness` ([probe-responsiveness.el](probe-responsiveness.el),
M5 G1), in the pinned container (Emacs 30.2): 2,000 Notes of 2 KB at rest,
the store on disk, five runs each, no collection forced. Least to worst, in
ms, as G1 measured it, after G4, which reads only what is not at rest
([store.md](store.md)), and after G5, which opens a session at once:

| What blocks Emacs | Before G4 | After G4 | After G5 |
|---|---|---|---|
| A poll tick, up to its request | 1,438 to 1,476 | 0.2 | 0.2 to 0.3 |
| The answer to an empty page | 355 to 392 | 0.3 | 0.3 |
| The pump with nothing due | 351 to 383 | 0.1 | 0.1 |
| A save, nothing sent | 109 to 142 | 3.4 to 3.7 | 3.5 to 6.6 |
| A save and its request | 239 to 266 | 4.5 to 4.7 | 4.5 to 4.7 |
| The status list's rows | 639 to 682 | 655 to 669 | 658 to 675 |
| The marks of one Note | 12 to 13 | 12 to 13 | 12 to 13 |
| A restart, a store opened | 3,966 to 4,024 | 3,590 to 3,665 | 5.9 to 7.9 |
| The longest piece of what a restart leaves for later | none | none | 37 to 46 |
| The longest piece of the sweep of every record | none | 30 to 43 | 34 to 46 |

The sweep's pieces stop at 15 ms; one garbage collection, 27 to 30 ms, takes
the longest past it. Before G4, collections were about a third of the poll
tick. Before G5 the restart read the whole enrolled list for each record, so
it took longer the longer the files' names were. Since G5 the open reads no
file: each is checked after it, in the sweep's pieces. Only the status list
is still over 50 ms (M5 slice C1). The probe's store has no heads or edges. No limit is judged yet: that is M5 slice C3's.

## L8: changes made outside Emacs

The status-and-hash pass is the authority; notifications only name a
file to pass over sooner.

- **Status, then hash.** The store keeps each file's status (size,
  modification and status-change times, inode, device) and the SHA-256 of
  its bytes (`techo-lb-record`). A pass compares the status and hashes
  only a file whose status moved: new bytes are `changed`, the same bytes
  `touched` (a write that puts the modification time back still moves the
  status-change time).
- **The worker records what it wrote (S2).** The acknowledgment records
  the write's receipt: the hash of the bytes written and the worker's own
  file's status before the rename, never the disk afterwards. Before, a
  sync tool's edit landing between the rename and the acknowledgment was
  recorded as the worker's own. Now the later file is `changed`, and the
  worker's own reads `touched` at most (the rename moves its
  status-change time).
- **Notifications within a session**, where Emacs has a library:
  `inotify` in the pinned container, tested; one watch per directory the
  scan enters. They are hints: they can be lost or overflow, a renamed
  watched directory stops reporting (the review's `exp8`), and a
  directory made later has no watch. The start's pass and a timed pass
  remain the rule.
- **The scope is checked before anything is missing.** A tree that is
  remote, gone or unmounted, unreadable, has no marker or another
  account's (identity.md's `.techo-account`), or holds no file where the
  store knew some, is `unavailable`: nothing is read or marked missing.
  With the tree there, a file the store knew and the tree lacks is
  `missing`, which is sync.md's missing-locally record.
- **A rollback goes to review.** A node whose saved image equals an older
  agreed image, and not the base, is a backup or git restore putting back
  text the server has moved past (`techo-lb-classify-node`); it is never
  uploaded. The store keeps the hashes of older agreed images (J8).
  Production's `:agreed-hash` cannot serve (noted 2027-01-01): it hashes
  the node's bytes, LOGBOOK and other local-only text among them, so an old
  version with another LOGBOOK would not match. The history hashes the
  value Techo sends (M5 slice G2).
- **The bulk guard.** When more than 20 nodes changed outside Emacs in one
  pass, none is uploaded: all are held until the person says to send
  them (J4). Rollbacks go to review either way. Since 2027-01-01 the
  count runs from the last quiet pass, not over one ([P18](milestones.md#the-owners-decisions-for-m5-2027-01-01)): a
  sync tool bringing 500 files over ten minutes is many small passes.

## Two running clients on one synced tree (decision 9)

Decision 9: one client plus a file-sync tool is supported through the
detection above; two running clients on one synced tree are detected and
refused. Production builds this after 0.1.0 ([P2](milestones.md#the-owners-decisions-for-m5-2027-01-01),
2027-01-01), and changes one rule: the client whose session began later
stops, not both (P19). 0f's `.techo-lock` is a local lock a sync tool does not carry, so
the signal must travel with the files:

1. Each running client counts its next heartbeat in its store, commits,
   then writes `.techo-alive-INSTALLATION` in the Techo directory, every
   5 minutes (J5): its installation, the counter, `running` and its
   clock's time, by rename; `stopped` on a clean exit. Its own heartbeat
   is never ahead of its counter.
2. Each pass reads every heartbeat. Another installation's counter that
   moves while this client watches, by this client's clock, is a live
   client: both stop syncing and say so (`techo-lb-peers-decide`). A
   refused client keeps watching, and syncs again once the other stops
   moving for two periods. It must go on beating too (corrected
   2027-01-01): were it to stop, each would read the other as gone, both
   would start again, and so on every two periods.
3. A running heartbeat seen first, and recent by its writer's clock, is
   watched for two periods before this client syncs (J6); one that does
   not move for two periods is stale (a crash, or a client that stopped
   beating); `stopped` is forgotten at once. A sync tool's conflict copy
   of a heartbeat file is read as the heartbeat of an unnamed other
   installation and judged the same way.
4. Clock skew can only delay: liveness is read on this client's clock;
   the writer's time only drops a heartbeat older than a day.
5. A heartbeat in this client's own name ahead of its counter is watched
   for two periods: if it moves, a copy of this data directory runs
   elsewhere and is refused; if it does not (a data directory restored
   from a backup), its counter is adopted and syncing goes on. Before,
   such a client was refused for ever.

**It cannot detect** a sync tool that is paused, offline, ignores dot
files or carries the heartbeat later than two periods; git, whose
heartbeats move only at commit and pull (the detection of L8 is then the
only guard); a client that writes no heartbeat (an older version,
another program editing the Org files); skew beyond a day at first
sight; and one installation on two machines (a copied data directory)
writing in lockstep, each overwriting the other's file with the same
counter. Two clients started within one period both wait, then both
refuse: neither writes, until one stops.

## The durable record (for M1's store)

Fields, not a schema, beside [incoming.md's](incoming.md#the-durable-record)
and identity.md's records:

| Record | Fields | Retired |
|---|---|---|
| File | path; status (size, both times, inode, device); SHA-256 of the bytes, from the scan or a write's receipt | the file missing and its nodes resolved |
| Older bases | node; revision; SHA-256 of the agreed image | J8 |
| Identity conflict | node ID; the files holding it | the person keeps one |
| Held changes | node IDs the bulk guard held | the person sends or discards them |
| Blocked review | the review's reason; the file's state when refused | the state changes, or the person resolves it |
| Promoted subtree | Task ID; source Note ID; the subtree | the create acknowledged |
| Installation | its ID; its heartbeat counter, committed before each heartbeat file | never |
| Heartbeats seen | per installation, the counter and when this clock saw it | memory only: a restart watches afresh |

tags.md's "send anyway" and "rewrite owed" marks are durable per-node
records of the same store; nothing here changes them. Not in this table:
the prose merge's undo record ([body-contract.md](body-contract.md#prose-merge)),
which M2b adds. The "rewrite owed"
rewrite happens in the person's save hook, never in a worker write.

## Product choices

**Decided 2026-12-03:** the owner took every recommendation, J1 to J12. The
prototype does each but two. J10 is built in production only (M1c2,
`techo-note-newer-auto-save`). J11 is not built
either: the index transaction and the routine pass still run as one block
each ([the budget](#the-budget-l12), `probe-scan-budget.el`), in the
prototype alone. Production builds both in pieces from the start, the scan
in M5 slice A4 and the pass in B1 ([milestones.md](milestones.md)).

| # | Choice | Recommendation | Alternative |
|---|---|---|---|
| J1 | Undo after a remote change in a live buffer | Empty the undo list: `undo` cannot send the remote change back | Keep it as one undo step: `undo` reverts it and the next save uploads the revert (the review's L9) |
| J2 | Promotion whose capture target is the Note's own file | Refuse, and say to pick another target | Both edits in one buffer and one save: the Note then holds a managed heading, refused by F5 |
| J3 | A managed file with a second hard link | Refuse the worker's write: review `file-hard-linked` until the link goes | Write in place: the link holds, but a crash mid-write can tear the file |
| J4 | The bulk guard | Ask above 20 nodes changed outside Emacs in one pass | A share of the scope (10 %); or ask for every outside change |
| J5 | The heartbeat | Every 5 minutes while syncing, stale after two unmoved periods | No file in the tree: two clients go undetected and decision 9 is not met; or a longer period: fewer synced writes, slower detection |
| J6 | A recent running heartbeat seen first | Wait two periods before syncing | Sync at once and refuse only on a seen move: two clients can both write for a period |
| J7 | A file the person cannot write | Review, nothing written, until its state changes | Leave the incoming work queued until the file is writable, unannounced |
| J8 | Older agreed images kept for rollback detection | The hash of every agreed image (32 bytes each) | The last N: a restore from older than N reads as a local edit |
| J9 | An ID in two files whose names no tool documents | Block both until the person keeps one | Index the first by name: the other is ignored and its edits never sync |
| J10 | A closed file with an auto-save file newer than it (a crash's unsaved work) | Defer incoming writes until the person recovers or deletes it; in production since M1c2 | Write anyway: Emacs no longer offers `recover-this-file` (the review's `exp-live.el` L5) |
| J11 | The cold scan's index transaction (51 to 53 ms) and the routine pass (55 to 59 ms), each one block | Split each into pieces of the chunk's budget, yielding between them | Keep each whole: the index is all or nothing, and both are rare (a first scan; a pass with nothing changed) |
| J12 | A sync tool's conflict copy of a heartbeat file | Judge it as another installation (it never moves: stale after two periods), and let the person delete it | Ignore such copies: a second client whose heartbeat lands only as a conflict copy goes unseen |

## Verification

```sh
emacs -Q --batch -l .plans/check-local-boundary.el -f ert-run-tests-batch-and-exit
emacs -Q --batch -l .plans/probe-scan-budget.el -f techo-probe-scan-budget
python3 -B .plans/check-local-boundary-mutations.py
```

[check-local-boundary.el](check-local-boundary.el) holds 50 local-boundary
ERT specifications; the slice's incoming and Org cases are counted with
their suites ([incoming-write-verification.md](incoming-write-verification.md),
[org-tag-boundary.md](org-tag-boundary.md)). Each gap's case was watched
failing on the prototypes as they were: first those at `6d91aaf`, through
a shim that maps the new names onto what they did; then, in the fix
round, the slice as the review found it. Specs added to pin a rule a
mutant showed unpinned (the review's blind mutants among them) were each
watched failing against that mutant instead.

Every mutant ran against the whole suite: the
[local-boundary mutation record](local-boundary-mutations.md): 117 mutants: 114 killed, 3 survived.

The three survivors are equivalent, each with its reason in the record:
the review's B08 (the element cache's reset: Org's after-change function
already drops what a whole-text change touches), a receipt hashed from
the text rather than its bytes (one hash for strict UTF-8 text), and the
remote-buffer skip (the second guard, behind `non-essential`). The
review's blind mutants B01 to B13 and B17 are in this record under their
names, B14 to B16 in the [incoming-write record](incoming-write-mutations.md).

## Not done here

Each item now has a slice in [milestones.md](milestones.md).

- **body-contract.md's other items for 0i**: what a heading in an archive
  file means, and `org-archive-hook`'s mark (built, M3e6 and M3e7; the prototype
  scan reads `NAME.org_archive` since M3e0, the production scan since
  M5 A2), `org-id`
  registration and the `TECHO_ID` lookup hook (built, M4b3), the guarded write
  that restores `TECHO_TAGS`, `TECHO_CONTENT_TYPE` and a Contact block
  (M4a), the read-only source block (M3d), the marks in the buffer (built,
  M4c4: a mark is the status list's row, [body-contract.md](body-contract.md),
  "How the queue shows in a buffer"). The acknowledgment compares the node's decoded
  text, which is its bytes for a file the contract reads.
- **incoming.md's**: the re-key write and its crash recovery, and the
  local-only mark (M3e1, M3e2; the buffer's mark built, M4c4). H2's local trash file is built (M2d1,
  [one-note.md](one-note.md#the-local-trash)).
- **identity.md's**: the first scan of a new or adopted tree runs the
  scan above, but not with the lock and marker steps (the shell takes those
  since M5 A3; A4 joins the scan to them).
- **Promotion** checks a modified or stale buffer, not a moved one, two
  buffers on a file, or a buffer's coding, which the incoming apply
  checks (M3c).
- Detection is a pure decision and a prototype pass; no timer, no
  worker (M5b). The shell's side of a heartbeat decision (adopting a
  counter, refusing) (M5b) is not built. Start-up recovery is in production
  since M1c1 (`techo-sync--recover-intent`): it looks for leftover temporary
  files beside each enrolled Note's file (since M5 G5 in pieces after the
  open, or as a file is first checked), and since M5 A3 through the Techo
  directory too ([start-up](#l3-l10-the-workers-write)), and a write
  that fails before its rename keeps its intent until the next poll.
  Since M2c1 recovery reads the buffers too: a write is not
  acknowledged while a buffer on its file, under any name, has unsaved
  edits or other text, or while an auto-save file newer than the file
  waits; the intent keeps the words, which name the buffer and the fix
  ([the twins](#production-twins-slice-m2c1), rows 5 and 12).
- **Production differs:** since M1c2 the feed checks a hard link, the
  owner, a read-only file and a read-only directory, in that order (the
  prototype's order is owner, file, directory, hard link), and keeps the
  reason, not the file's state: the check is taken afresh at each poll.
  `buffer-read-only`, `text-read-only` and `file-encoding` hold the
  Note back the same way, in words naming the cause, tried again at
  each poll; the owner accepted that as final (2026-12-17), so no
  durable review is built ([one-note.md](one-note.md#production-differs)).
- The live HTTP probe ([check-incoming-http.py](check-incoming-http.py))
  uses the new write path; it needs the host and the server, and passed
  there after slices 0i and 0k (reported at slice 0l).
