# Milestones M1 to M5

Status: **accepted** by the owner, 2026-12-03. Re-cut in [M0](m0.md) slice 0l,
2026-12-03, on the operation queue and the contracts M0 decided. It
replaces the milestone table of
[production-worker-and-feed.md](production-worker-and-feed.md#implementation-milestones-and-exit-checks),
whose module, storage and feed contracts still stand.

Each slice has an ID (M1a, M2b…). [m0.md's coverage table](m0.md#coverage)
names the slice that owns whatever a review gap left open; the numbered
items below are the 0l review's carried-forward list
([placed](#the-carried-forward-list-placed)).

## Rules for every slice

M0's rules hold: reproduce first, model before code, independent mutants,
one PR per slice with a close-out in [progress.md](progress.md), the
server pin in [server_pin.py](server_pin.py). And:

- **Production entry points are tested.** A rule a prototype holds gets a
  production twin of its ERT case, watched failing first. Production never
  loads `.plans/`.
- **The owner's decisions are the spec.** Where production differs from
  one, [one-note.md](one-note.md#production-differs) lists it until a slice
  removes it.

## Where each kind and command lands

| Kind | Slice |
|---|---|
| Note | 0k (one Note, in memory); durable in M1a; incoming and merge in M2 |
| Project and Journal (folders, parents) | M3b |
| Task, including promotion | M3c |
| Contact | M3d |
| A body that is not Org | M3d |
| Links (`mentions`, `related`, `blocks`) | M3d |

| Command or action | Slice |
|---|---|
| `techo-sync-login`, `techo-sync-enrol`, save (create, replace) | 0k; durable in M1a; enrolling a file or heading that has an Org ID in M4b |
| `techo-sync-logout`, `techo-sync-keys`, `techo-sync-rotate-key` | M1b |
| Poll | 0k by hand; scheduled in M2c |
| `techo-sync-resume`, `techo-sync-retry`, `techo-sync-cancel` | resume 0k; retry and cancel in M3a |
| Resolve a review | `prose` in M2b; most other reasons with what ends in them, M2b to M3e; shown before the choice, and the rest driven, in M4c |
| `techo-restore-local-copy` | M2d |
| Move (a `TECHO_PARENT` change) | M3b; the `techo-move` command in M4c |
| `done`, `wontdo`, `reopen` (a keyword change) | M3c |
| Promote a TODO | M3c; one that has an Org ID, or out of a Note with one, in M4b |
| Link and unlink (`TECHO_MENTIONS`, `TECHO_RELATED`, `TECHO_BLOCKS`) | M3d |
| Archive and unarchive (`org-archive-subtree`) | M3e |
| `techo-trash`, `techo-untrash`, `techo-purge`, a folder's purge, the missing list's one-key trash (`techo-missing-trash`) | M3e |
| Re-key or keep local after a purge (`techo-rekey`, `techo-keep-local`) | M3e |
| The tag editor (`techo-set-tags`, `C-c C-q`) | M4a |
| `techo-sync-refresh-tags` | M4a |
| A refused tag's ways out (`techo-sync-strip-tag`, `techo-sync-send-tag-as-typed`) | M4a |
| `techo-tags-rename`, `techo-tags-remove`, `techo-tags-resume`, `techo-tags-cancel` | M4a |
| `techo-status`, `techo-tags-view`, the marks in a buffer | M4c |

## M1, the durable foundation

**Goal:** the 0k round trip keeps everything across a crash or a restart,
under the identity and write rules the owner decided.
**Depends on:** M0.

### M1r. The restore mark, before the store

Placed first in M1 by the owner on 2026-12-04, so the store's schema is
designed once, with the mark in it. The guide on Techo `main` has the
mark since `6c2d7a1` ("The restore mark").

- **M1r1, the pin.** The pin moves to `6c2d7a1`. Every source citation is
  re-checked there; both server probes, the tag probe and
  `make check-e2e` run at the new pin; the server's 27 exported request
  traces are taken; the six guide items of `76314ad` are marked as
  contract in the plans that asked for them.
  **Done when:** every check passes at the new pin and no record cites
  the old one as current. **Met, 2026-12-04** (PR #18): both probes, the
  tag probe, `make check-e2e` and its breakages pass at `6c2d7a1`; the 27
  traces are in [request-traces/](request-traces/), the six restore files
  replayed up to their restore until M1r2;
  [progress.md](progress.md#m1-slice-m1r1-the-pin-moves-to-6c2d7a1-pr-18-2026-12-04).
- **M1r2, the mark in the models.** The create, upload, queue and
  incoming models keep a mark with every revision, send it, and settle
  after a restore by the guide's five rules: the hold-back, the lookup,
  and the re-send only when the node is as it was. The server's six
  restore traces replay. The tables are regenerated. Bounds stated: one
  backup and one restore in a run; no lookup answered before a restore
  and read after it.
  **Done when:** the restore explorations end with no write of ours
  landed on a version it never saw, where the mark was sent; the count
  that 0h recorded is gone or explained. **Met, 2026-12-05:** the three
  `techo restore` runs of the incoming core count none (6, 170 and 0
  before); the 170 stays only on a server that shows no mark and the 8
  only after a file swapped in by hand, both the guide's "not covered".
  The bound "no lookup answered before a restore and read after it"
  was dropped: the models explore it. One end is not yet right and is
  M1r3's first target
  ([restore-mark.md](restore-mark.md#what-the-mark-closes-and-what-it-does-not));
  [progress.md](progress.md#m1-slice-m1r2-the-restore-mark-in-the-models-2026-12-05).
- **M1r3, the mark in the shell.** The in-memory store keeps the mark
  with each revision and the node as it was with each waiting write; the
  shell sends `Techo-Mark`, takes a `412` `restored`, and settles as the
  tables say, the shared sync table included (`techo-machine-sync`: the
  sync's own read, sent after the answer that showed another mark, gives
  the mark; nothing settles and nothing else is sent while it is due).
  Its end-to-end check takes the targets M1r2's reviews listed
  ([restore-mark.md](restore-mark.md#what-m1r3s-end-to-end-check-must-target)).
  **Done when:** `make check-e2e` restores the server with `techo restore`
  mid-run and the Note ends right on both sides. **Met, 2026-12-06,**
  with three ends that stop where they should recover, each the
  models' to fix (M1r4):
  [progress.md](progress.md#m1-slice-m1r3-the-restore-mark-in-the-shell-2026-12-06).
- **M1r4, an interrupted hold stays held** (the owner accepted this
  reduced form on 2026-12-06, over exploring more of what a restore can
  meet: a restore is rare, and the returns were diminishing). One
  general rule in the models: whatever meets a hold but its own answers
  (a timeout, a 5xx, a save, a late answer, a second restore) leaves
  the Note held, and a resume or the timer starts the hold again from
  its first step, the read of the node. The hold is idempotent by
  design. With it, the named spec for the guide's "Every read of one
  sync shows the same mark. If two differ, start the sync again": the
  sync already starts again, and the Note then stops at the second
  restore, which this rule carries. The `401` to a write from a base
  read before the last sync only if it falls out of the same rule.
  **Not in it:** a create the replaced database established ends dead
  in upload, its text kept: a known limit of a restore, recorded, not
  modelled. `restore-learned` in the states with no row stays a
  visible stop. **Timebox:** one build and one review; only a wrong
  result is fixed after it. **Done when:** a held Note interrupted
  each of those ways carries on. **Met, 2026-12-06,** for create and
  upload: it carries on, or stalls on its budget for a resume. The
  review found two wrong results in the upload model, both fixed. Not
  in it: the queue (the shell runs none until M3a) and the `401`, which
  did not fall out of the rule and stays a printed known gap;
  [progress.md](progress.md#m1-slice-m1r4-an-interrupted-hold-stays-held-2026-12-06).
- **To revisit after M1a (the owner, 2026-12-06):** whether the tables
  should stay strict for everything. Since M1r3 a row takes only what
  a model met, so every bound of a model is a Note that stops. That
  found two shell faults and it made the interrupted hold. Look at how
  often it bites outside restores, and whether to keep it for writes
  only. **Evidence so far:** M1a2 fixed one such stop and counted the
  rest
  ([progress.md](progress.md#m1-slice-m1a2-a-lost-probe-stalls-and-resumes-2026-12-07)).
  **Decided (the owner, 2026-12-08):** the tables stay strict; where an
  event the client raises itself has no row, the Note waits and is
  tried again, instead of stopping (M1a4,
  [progress.md](progress.md#next)). M1a3 fixed a second such stop.
- Items 44, 45 (the mark and the pin). Closes I4's window.

### M1a. The store

- **Delivers:** SQLite behind `techo-store.el`'s functions, with 0i's
  transaction wrapper, reads through a cursor, WAL, `synchronous=FULL` and
  the 100 ms busy wait ([local-boundary.md](local-boundary.md#l1-one-transaction-wrapper)).
  One transaction per step: a Note's record and the server's fields
  together. A page's decisions and its cursor in one commit. The
  records 0k keeps in memory: base, agreement, frozen request, request ID,
  given-up IDs, the cursor, the enrolled
  files. The SQLite 3.39.3 and Emacs 30.1 floors checked before the
  database opens ([identity.md](identity.md#the-floor)).
- **Done when:** the 0k round trip survives a SIGKILL after every durable
  step, and an older SQLite or Emacs is refused by name. **Met,
  2026-12-07:** `make check-e2e-kills` kills Emacs after each of the
  round trip's 19 commits, with url.el and with curl, against the
  server at the pin; the floors are checked when the store opens.
  **Differs from the words above:** a page is not one commit. The 0k
  feed reads a node and writes a file between items, and no
  transaction stays open over either; each item's acknowledgement
  commits after its write, the cursor and seq together after the last
  item, and a page read again skips what it applied
  ([store.md](store.md)). A kill between a file write and its
  acknowledgement stops the feed (M1c);
  [progress.md](progress.md#m1-slice-m1a-the-store-2026-12-07).
- Items 4, 10.

### M1b. Scope, owner and keys

- **Delivers:** the account ID as the scope; the scope lock and the tree
  lock; `.techo-account`. Every login checks the account; another account
  never resumes this one's cursor or records. The key and the store are
  bound to the server's address (I6). Plain `http:` to a host that is not
  loopback is refused (I9). A key that cannot be stored is revoked, or
  named to the person (I5). Logout (I4), `techo-sync-keys`, `techo-sync-rotate-key`
  (I7), the login-wait file. Whether url.el's Bearer registration stays
  global ([one-note.md](one-note.md#decisions-to-revisit)). The store's
  place moves from `user-emacs-directory` (M1a) to identity.md's; a
  busy store must not fail a save.
- **Done when:** identity.md's rules hold on the production entry points,
  checked the way `check-identity.el` checks the prototypes, and
  `probe-owner-lock.el` runs against the production store.
- Items 5, 6, 7, 26 (the login-wait file), 36 (the Bearer registration).
- **Cut in three (2026-12-09, proposed to the owner):**
  - **M1b1, the login's checks. Done.** Plain `http:` off this machine
    refused (I9); a login for another account than the store's refused;
    a fresh key not kept revoked with itself, or named (I5); the key
    sent to no other address (I6).
  - **M1b2, the key's life. Done,** but for the login-wait file, moved
    to M1b3 with the data directory
    ([progress.md](progress.md#m1-slice-m1b2-the-keys-life-2026-12-09)).
    A `401` drops the key for good (I12);
    logout (I4); `techo-sync-keys`; `techo-sync-rotate-key` (I7); the login-wait
    file; a late login answer's key revoked.
  - **M1b3a, the data directory and the login's wait. Done**
    ([progress.md](progress.md#m1-slice-m1b3a-the-data-directory-and-the-logins-wait-2026-12-09)).
    `techo-data-directory`, its refusals, the login-wait file.
  - **M1b3b, the scope on disk. Done**
    ([progress.md](progress.md#m1-slice-m1b3b-the-scope-on-disk-2026-12-10)).
    The store at `DATA/scopes/ACCOUNT/`; the scope lock; a busy store
    never fails a save; the move from `user-emacs-directory`.
    `DATA/account` names the scope until there is a Techo directory
    (the owner, 2026-12-09).
  - **Decided by the owner, 2026-12-09:** the tree lock,
    `.techo-account`, `techo-adopt` and the overlap check go with the
    tree, in M5a. url.el's Bearer registration stays global. The
    identity rules are plain shell code, each with a test and a
    mutant, not a ported table.

### M1c. The worker's write, as 0i decided

- **Delivers:** a blocked write becomes a review with its reason:
  `file-owner`, `file-unwritable`, `directory-unwritable`,
  `file-hard-linked`, read-only text ([local-boundary.md](local-boundary.md#l3-l10-the-workers-write)).
  J10: a newer auto-save file defers incoming writes. Leftover
  `.techo-write-` files are removed at start-up. A write is acknowledged
  only after its directory sync succeeds (the owner, 2026-12-03).
  Start-up recovery: an untouched intent retired (L4), a written one
  acknowledged.
- **Done when:** each of these rules has a production twin of its 0i ERT
  case, watched failing.
- **In two slices:** M1c1 (done, 2026-12-10): the write intent, the
  acknowledgement only after the sync, start-up recovery, the leftover
  files. M1c2 (done, 2026-12-10): the blocked writes and J10. `buffer-read-only` and
  `text-read-only` cannot be reached while production refuses a file open
  in a buffer; they go with the live buffers (M2c).
- Items 8, 22, 25 (start-up recovery).
- **Moved from M5:** J10. It guards the closed-file write that production
  already does, so it cannot wait for M5.

### M1d. Models and evidence

- **Delivers:** the shell's facts and effect values (base, outcome,
  given-up IDs, tag acknowledgment, request count) held to the models'
  named traces, not only state and effect names
  ([machines.md](machines.md#what-is-outside-the-tables)). Specs in the
  models themselves for the two changes they miss: another Note's echo no
  longer clearing `fresh`, and `settle` keeping `settled`. Today only the
  export's comparison catches them, and `make machine-traces` overwrites
  that comparison. Named traces for the two mutants no trace reaches
  ([machine-mutations.md](machine-mutations.md)). The create's resend cap
  moved from the shell into the create model. An Emacs 30.1 run in the
  container; `make check-guix` rerun; CI. A third blind mutant set on the
  suites M1 touches. A records rule that status words agree with the
  decisions (S4).
- **Done when:** a changed fact or value in the shell fails a model trace,
  and the two model changes fail the models' own suites.
- **Cut in five** (2026-12-11): **M1d1, done:** the model specs and the
  named traces (items 38, 39). **M1d2, done:** the shell's own resend
  cap removed, so a create stalls at the model's budget of 4 (11; the
  owner chose the model's number over a model of the shell's). M1d3: the
  shell's facts and values held to the traces (40), per step through
  the shell's pure functions (the owner, 2026-12-12), in three:
  **M1d3a, done:** the export's values and the sync; **M1d3b, done:**
  the create (fifteen named exceptions for slices not built), and
  the four waiting combinations as named runs (M1d3b2);
  **M1d3c, done:** the upload. The queue waits for its shell (M3a). **M1d4, done:**
  the blind mutant set (41: eight gaps closed, one bug fixed) and the
  status-word rule (S4). **M1d6, done:** a save that only reorders
  the tags keeps the acknowledgment. **M1d5,
  done:** CI runs the specs and the lint on Emacs 30.1, which is the
  30.1 run; `make check-guix` rerun (43).
- Items 11, 38, 39, 40, 41, 43.

**M1 exit:** `make check-e2e` with a kill at every step; the two-process
lock probe against production; mutation records for every new module; CI
runs `make test` and `make checkdoc`.

## M2, incoming and merge for Notes

**Goal:** a Note edited on two devices ends merged, or in a review the
person can leave, never lost; the feed runs by itself.
**Depends on:** M1, for the store that incoming's records need.

### M2a. The incoming core

Re-cut on 2026-12-13 (the owner): the core is not ported as it is. M2
syncs enrolled Notes only, so it takes the part of
[feed_model.py](feed_model.py) those need and leaves the rest where it
is first used.

- **Delivers, in two slices:**
  - **M2a1, the feed stops halting.** A Note that cannot take a remote
    change (a blocked file, an open buffer, a local edit, a stopped Note,
    an archive or a move) holds only itself: its record keeps that a
    newer revision waits, and the cursor moves on. A `node: null` item
    and a read's `404` mark the Note as gone on the server (M2d shows
    it). `link` and `unlink` items are passed over. The page checks, the
    opaque cursor, heads against snapshots and purges are held to the
    model's named specs for them, replayed from exported calls as M1d3
    did. **In two parts: M2a1a, done 2026-12-13,** the Note holds only
    itself, gone, links passed over
    ([one-note.md](one-note.md#the-stops)); **M2a1b, done 2026-12-15,** the model's named
    specs replayed: 25 of the 39 for pages, heads and purges, the
    other 14 excused by name ([machines.md](machines.md)).
  - **M2a2, starting again, done 2026-12-15.** On a `410`, and after a
    restore's sync, the feed takes a new cursor from
    `/v1/changes/latest` (the owner, 2026-12-15: not a replay from no
    `after`) and each Note is read again: as it was,
    its base stands; changed with no local edit, the read is taken;
    changed with a local edit, review `restored`. A Note with a request
    out stays with the hold M1r built.
  - The tag-aware apply and acknowledgment rules, held today only by the
    historical models `check-incoming.py` and `check-bootstrap.py`,
    become named specs of the current core.
- **Not built, by the owner's decisions of 2026-12-13:**
  - **No cache of heads and bodies.** A Note's record holds its base; a
    second schema for every node of the account waits for the slice that
    shows nodes with no file.
  - **No rollback proofs and no provisional landings.** They find a
    database file swapped in by hand, which the guide says it does not
    cover ("What a restore can still hide"); the restore mark covers
    `techo restore`. A hand-swapped database goes unseen.
  - **No edge cache.** Links are M3d's, which fills its cache by one
    replay from the start.
  - **No merge after a restore.** Settle's lookups, copy reads and its
    `merge` and `landed` outcomes are not built: a restore is the
    operator's rare event.
  - The mark functions are already production's (the sync table); the
    scan is M5a's.
- **Done when:** the model's named specs for pages, heads and purges run
  against production; in `make check-e2e` a blocked Note no longer stops
  another Note's change, and a `410` leaves every Note confirmed, taken
  or in review.
- Items 34, 35, 36 (one stop halts the feed).
- **Moved from M1:** the owner decided on 2026-12-03 that M1 ports the
  core. It needs M1's store first, so it is M2's first slice. The owner
  approved the move on 2026-12-03, and narrowed the port on 2026-12-13.

### M2b. Decide and merge after a 412

- **In five slices** (the owner, 2026-12-15): **M2b1, done 2026-12-15,** an
  open, unmodified buffer takes the server's version, with the whole live-buffer
  write M2c held (view kept, undo list emptied, marked saved); **M2b2, done
  2026-12-16,** one resolve command for every review, `restored` included;
  **M2b3, done 2026-12-16,** Decide and the line merge after a final `412`;
  **M2b4, done 2026-12-16,** undoing a merge; **M2b5, done 2026-12-16,** the
  give-up rule's lookups after a `412`. **Decided with the cut:** resolve stays
  outside the upload table; after a restore a hold "not as it was" goes to
  review `restored`, not a merge; the line merge is the prototype's, with a size
  bound, and Myers only if a measured case needs it; tags changed on both sides
  go to review until M4a; the undo record is the Note's record; the Ediff
  session is M4c's (not built: the owner chose a read-only diff view,
  decision C2, 2026-12-30, and an Ediff merge is not placed); a Note archived or moved during a conflict stays a stop
  until M3a.
- **Delivers:** first, a remote change written into an open, unmodified
  buffer (moved from M2c on 2026-12-13: a `412` mostly follows a save,
  when the file is open, and a merge that cannot be written waits). Then
  the head read, recovery reads and the give-up rule's lookups the
  tables already name; Decide; the three-way prose merge with its durable
  undo record, and Myers' diff with a size bound
  ([body-contract.md](body-contract.md#prose-merge)). A review `prose` can
  be resolved ([sync.md](sync.md#reconciling-a-stale-write)), so no Note
  rests where it cannot leave.
- **Done when:** in `make check-e2e`, edits on separate lines merge with
  no review, overlapping ones review and resolve, and undoing a merge puts
  the local body back.
- Item 16.
- **Moved from M4:** resolving a `prose` review. Without it a Note in
  conflict would wait for M4.

### M2c. Live buffers and the poll

- **In three slices** (the owner, 2026-12-17): **M2c1, done
  2026-12-17,** 0i's live-buffer cases as production twins, and
  recovery reading the buffers; **M2c2, done 2026-12-17,** the
  client backs off as a whole; **M2c3, done 2026-12-17,** the poll
  runs by itself.
- **Decided with the cut:** polling is on by default, every 60 s; a
  5xx, a `429` or no answer makes the whole client wait, at most
  300 s between probes, a server's `Retry-After` honoured to 900 s;
  a command run during the wait sends one probe at once, unless a
  `Retry-After` still runs; a Note already stalled stays so until
  resumed; a read-only buffer or another encoding holds its Note
  behind, with no durable review; "unattended" is two phases of the
  round trip on the timer, the rest polled by hand.
- **Delivers:** the rest of the live buffers
  ([local-boundary.md](local-boundary.md#l9-l11-l14-live-buffers); the
  write into an open, unmodified buffer, view kept, undo list emptied
  and marked saved, was done in M2b1). A poll scheduler
  with back-off and `Retry-After`. While the server answers 5xx the
  client as a whole backs off, not each Note by itself (the owner,
  2026-12-13).
- **Done when:** 0i's live-buffer cases have production twins, and the
  poll runs unattended through `make check-e2e`.
- Items 36 (an open buffer stops the feed), 37 (the scheduler, live
  buffers).

### M2d. Local removal and remote trash, for Notes

- **In two slices** (the owner, 2026-12-17): **M2d1, done
  2026-12-17,** the local trash for an incoming trash, untrash and
  purge; **M2d2, done 2026-12-18,** the missing list and
  `techo-restore-local-copy`.
- **Decided with the cut:** the trash file is `NAME_trash` beside
  the Note; an open buffer holds the move, and Techo does nothing
  to it; the restore command refuses while the Note holds an
  unsent save or a review; M2's exit accepts Notes gone or stopped
  for a later milestone's case; the kill sweep crosses a merge
  before M2's exit.
- **Delivers:** the missing-nodes list and `techo-restore-local-copy`
  (decision 2). An incoming trash or purge of a Note with no local edits
  moves its text into the local trash file; an untrash moves it back (F8,
  H2). A Note purged elsewhere with unsent edits shows as purged, its text
  kept; re-keying it is M3e's.
- **Done when:** `make check-e2e` trashes, untrashes and purges a Note
  from the other device, and a deleted file is listed, not trashed.
- Items 18, 27.

**M2 exit, passed 2026-12-18** ([progress.md](progress.md)): two devices editing one Note in `make check-e2e` end merged
or resolved; a 410 and a restart leave every Note confirmed, taken or in
review; the kill matrix
covers incoming writes.

## M3, the queue and every kind

**Goal:** everything Emacs sends goes through the per-node queue, for
every kind and every command.
**Depends on:** M2: Decide and the rebase's reads, and incoming for each
kind.

### M3a. The queue in production

- **Delivers:** the queue table, which techo-machine.el already holds,
  wired in: the content slot, dependencies across nodes, cancel, retry, the
  re-check of a settled review, coalescing. The local pre-checks before a
  freeze: v7 ID, sizes, title length, U+0000, tag count and length. Props
  in the models before any kind with props ships: a Note's `at` and a
  content type change in the upload model; a Task's dates, a Contact's
  props and the depth cap in the operations model.
- **Done when:** the 137 named operations specifications replay through
  the production queue, as 0j's traces do, and each pre-check refuses
  locally what the server would refuse.
- Items 9, 29, 30.
- **The owner's decisions (2026-12-18).** Four slices, M3a1 to M3a4.
  1. No model work: the tables stand as they are.
  2. A generic queue core, and a seam through which Notes run on it.
  3. No new coalescing.
  4. After a `412`, an archived head is adopted and the edit sent,
     said once in words that do not promise an un-archive. The
     owner expects an edit to bring a Note out of the archive: a
     separate request, M3e's. A moved head stops until M3b.
  5. A save to a Note in the server's trash is held. At the untrash
     the person is told, and it goes at the next save or resume;
     sending it by itself is M3e's.
  6. `techo-sync-cancel` for a create that never left;
     `techo-sync-forget` warns when a create may have landed.
  7. A save past a limit is kept, not sent, with words (M3a1).
  8. Reading back a landed given-up write, and a create's `412`,
     are M3b's first slice.
  9. A head at or below the revision sent stops at once with
     words; `412` rounds have no cap.
- **M3a1, done 2026-12-18:** the pre-checks, a Note's `at`, the
  `at` and `content-type` reviews.
- **M3a2, done 2026-12-18:** the queue core, part I, and its replay.
- **M3a3, done 2026-12-18:** the queue core, part II: every event
  of the table.
- **M3a4, done 2026-12-19:** Notes meet the queue core through a
  seam; decisions 4, 5, 6 and 9 built.
- **M3a's exit passed, 2026-12-19.**
- **Host checks per slice** (the owner, 2026-12-19, in place of
  2026-12-18's): `make check-e2e TRANSPORT=url` and `make
  check-e2e-kills KILL_TRIPS=both TRANSPORT=url`. Both transports,
  the merge trip and the breakages run at a milestone's exit
  ([README.md](README.md#what-gates-a-merge)).

### M3b. Folders, parents and moves

- **Delivers:** Project and Journal files; creates by kind, one machine
  ([operations.md](operations.md#creates-by-kind)); `TECHO_PARENT` and the
  move step. A node under a trashed folder is shown in the trash with its
  folder, and a move or create into it is refused. Whether enrolment
  sends at once.
- **Done when:** B1's trace runs through `make check-e2e`: a Note filed
  into a new local Project is created after it.
- Items 19, 36 (enrol sends nothing).
- **The owner's decisions (2026-12-19).** Five slices, M3b1 to M3b5.
  1. Enrolment sends at once, from the file on disk.
  2. A create or move into a folder in the server's trash is
     refused at the command, with words; nothing goes by itself
     at the untrash. Model work, M3b1's.
  3. "In the trash with its folder" is a row of `techo-missing`,
     said once, for folders held here.
  4. A `TECHO_PARENT` naming a node not held here is refused at
     the command.
  5. The queue table runs a Note's move; content stays on the
     create and upload tables, handed over at rest.
  6. `techo-sync-cancel` also takes a refused move: the step is
     dropped and the server's parent written back. A create that
     may have landed stays M3e's.
  7. A parent change on a create not yet sent is folded into the
     create; a save naming a parent not lost ends an orphaned
     review.
  8. `C-u M-x techo-sync-enrol` asks the kind.
  9. The queue table's missing rows are M3b1's, with M3a's
     decision 8.
- **M3b1, done 2026-12-19:** the rows; a landed write read back; a
  create's `412`; decision 2 in the model and the core. The
  round trip of a given-up write found by lookup needs a parent to
  refuse a create: M3b3's.
- **M3b2, done 2026-12-19:** Project and Journal files, top level;
  decision 8 (enrol asks the kind).
- **M3b3 is two slices** (2026-12-19). **M3b3a, done
  2026-12-19:** parents at create, the wait, the pre-checks, the
  orphan, decisions 1 and 7, B1 end to end. **M3b3b, done
  2026-12-19:** parents from the feed, and a moved head taken.
- **M3b4 is two slices** (2026-12-19). **M3b4a, done
  2026-12-19:** the move step, its plain answers, retry and
  cancel (decisions 5 and 6). **M3b4b, done 2026-12-20:** a
  move's `412` read at once, the review of the parent, a
  given-up move found landed. A move behind a given-up upload
  ID keeps its wait.
- **M3b5, done 2026-12-20:** trashed folders shown (decision 3),
  the refusal words, and M3b's exit.

### M3c. Tasks and promotion

- **Delivers:** Task headings in shared files; keyword to status (decision
  5); `done`, `wontdo` and `reopen` as commands; planning lines, repeaters
  and moments; a finished Task's `closed` from its `CLOSED:` line at
  create; `CANCELLED` added at enrolment with consent (F9). Promotion
  with 0i's rules and the buffer checks it still lacks: a moved buffer,
  two buffers on one file, a buffer's coding. The Org questions
  [body-contract.md](body-contract.md#open) left undecided, each decided by
  the owner here.
- **Done when:** `make check-e2e` finishes a Task offline and promotes a
  TODO across two files with a kill between them.
- Items 21, 24, 31.
- **Eleven slices and a Myers slice** (the owner, 2026-12-20):
  local-only text; the Task heading; the node seam; Task files;
  writes into a heading; Task commands; their `412`; promotion in
  two; a Task made elsewhere appended to the capture file; the
  exit. A Task trashed elsewhere stays in place until M3e.
- **M3c1, done 2026-12-20:** local-only text kept in place, for
  file nodes.
- **M3c2, done 2026-12-20:** a Task heading read, written and
  spliced, pure.
- **M3c3, done 2026-12-20:** the node seam; no behaviour changed.
- **M3c4, done 2026-12-20:** Task files: enrol, save, create,
  replace. Feed writes, the `412` and status are held.
- **M3c5, done 2026-12-21:** the feed, the merge, undo, resolve
  and recovery write into a heading. Status is still not sent.
- **M3c6, done 2026-12-21:** `done`, `wontdo`, `reopen` sent from
  the keyword; the status rebase for two of its three outcomes;
  the done-when's first half.
- **M3c7, done 2026-12-21:** a command's `412` read at once, the
  review `status`, keep's status rebase; the merge kill trip can
  be sampled.
- **M3c8a, done 2026-12-21:** promotion's cut, intent and recovery
  decision, pure.
- **M3c8b, done 2026-12-21:** `techo-promote`, its recovery and
  `techo-promote-abandon`; the done-when's second half.
- **M3c8c, done 2026-12-21:** a Task made on another device is
  appended to the capture file.
- **M3c8d, done 2026-12-21:** Myers' diff matches the anchors;
  keep after a kept parent review.
- **M3c9, done 2026-12-21:** M3c's exit. Items 21, 24 and 31 are
  built: `closed` at a finished Task's create (M3c4); promotion's
  buffer checks (M3c8b); the Org questions decided and built
  (M3c1, M3c2). The eight merge-sweep breakages are the canary's.
  **M3c's exit passed on 2026-12-21.**

### M3d. Contacts, bodies that are not Org, links

- **Delivers:** the Contact block and its JSContact checks; a body that is
  not Org shown read-only in a source block (decision 7); `mentions`,
  `related` and `blocks` from properties, sent as link steps (decision
  8); edges into a node shown from the store; backlinks for a body's
  `id:` links worked out from the bodies held.
- **Re-cut 2026-12-16, by the owner:** a body's `id:` links make no
  link on the server, as the guide says ("Do not make or remove
  `mentions`, `related` or `blocks` from what a body says"). A
  `mentions` link is made only on purpose: a `TECHO_MENTIONS`
  property beside `TECHO_RELATED` and `TECHO_BLOCKS`, unless M3d's
  own design finds a better explicit act. The body contract is
  re-cut ([body-contract.md](body-contract.md#links-and-the-parent),
  M3d0).
- **Decided by the owner, 2026-12-22:**
  - `mentions` is made from `TECHO_MENTIONS`, a list beside the
    other two.
  - The three properties are the person's lists: a link made or
    removed elsewhere is never written into them.
  - Edges and backlinks are shown by `techo-links`; no file is
    written.
  - A body that is not Org is read-only; an edit made anyway holds
    the whole Note, and a command puts the block back. No
    conversion to Org.
  - A link whose other end is unknown here is sent; the server
    judges.
  - The store's edges are filled by one replay of the feed from
    its start.
  - A Contact is a heading in a Contact file; a drawer holds all
    its JSContact props as JSON, merged as one value. Contacts
    made elsewhere are appended, as Tasks are.
  - The done-when's Markdown Note is a Note held here that another
    client makes Markdown.
  - The edge core is a hand port of the operations model's edge
    record; the model is left as it is.
  - **The exit** runs the gate, the merge kill trip sampled, and
    curl's round trip. Curl's kill trips, the merge trip whole and
    the breakages are the canary's, run at each milestone's exit.
- **Slices:** M3d0 the contract re-cut; M3d1, M3d2 a body that is
  not Org, pure then shell; M3d3 edges, pure; M3d4 link steps;
  M3d5 edges from the feed and the replay; M3d6 `techo-links`;
  M3d7, M3d8 Contacts, pure then shell; M3d8b Contacts made
  elsewhere; M3d9 the exit.
- **M3d0, done 2026-12-22:** the contract and its prototype re-cut.
- **M3d1, done 2026-12-22:** a body that is not Org, pure; which
  types are Org is the guide's rule at `99b1b40`, not an exact
  match. The shell is guarded until M3d2.
- **M3d2, done 2026-12-22:** a body that is not Org, in the shell;
  the done-when's Markdown half runs.
- **M3d3, done 2026-12-23:** the link sets and the edge core,
  pure. The shell is guarded until M3d4.
- **M3d4, done 2026-12-23:** links made and removed at a save; the
  done-when's "here to there" half runs.
- **M3d5, done 2026-12-23:** links from the feed kept in the store,
  filled by one replay; store schema 2. The done-when's "there to
  here" half runs.
- **M3d6, done 2026-12-23:** `techo-links` shows links out, links
  in and links from text.
- **M3d7, done 2026-12-23:** a Contact heading, pure. The shell is
  guarded until M3d8.
- **M3d8, done 2026-12-23:** Contact files in the shell: made,
  changed, merged and recovered as a Task is.
- **M3d8b, done 2026-12-23:** Contacts made elsewhere arrive in
  `techo-contacts-file`.
- **M3d9, done 2026-12-23:** the exit passed, and the canary
  with it. M3d is done.
- **Done when:** `make check-e2e` adds and removes a link both ways, and a
  Markdown Note made by another client stays read-only and unchanged.

### M3e. Lifecycle, archive, purge and re-key

- **A candidate for its plan** (the owner, 2026-12-21): a command
  that syncs a forgotten Task again, fetching it and attaching it
  to the heading already here. Today the way is to take the ID
  line out and wait for its next change elsewhere (M3c8c).
- **Delivers:** archive, unarchive, trash, untrash, purge, and a folder's
  purge with its move-children loop; `techo-trash`, `techo-untrash`,
  `techo-purge` and the missing list's one-key trash. Archive files:
  each managed file's `_archive` file is read as its own, and a heading
  that leaves for it archives at the file's save
  ([body-contract.md](body-contract.md#delete-and-archive)); the scan
  prototype's test that skipped `_archive` files is changed (M3e0).
  Re-key and keep-local for a node purged with unsent edits (H1, H3):
  modelled first (M3e0), then the guarded write, its crash recovery and
  the re-key row.
- **Done when:** `org-archive-subtree` archives on the server, and a node
  purged elsewhere with an unsent edit is re-keyed or kept local, as the
  person chooses, across a kill.
- Items 12, 17.
- **Moved from M2:** re-key and keep-local. A re-key is a queue operation:
  its create waits on a parent. Children and edges naming the old ID are
  lost, not moved to the new one (D2,
  [incoming.md](incoming.md#purged-with-unsent-edits-re-key-or-keep-local)).
- **Decided by the owner, 2026-12-23:** every decision as recommended.
  - D1: a re-key keeps `ID: O` and adds `TECHO_ID: N`, allowed only for
    the pair its row names ([incoming.md](incoming.md#purged-with-unsent-edits-re-key-or-keep-local)).
  - D2: what names O after a re-key is lost, orphaned or moot; nothing
    is re-targeted (the same).
  - D3: re-key in the operations model, two events and four specs, not
    tabled ([operations.md](operations.md#re-key-and-keep-local-m3e0)).
  - D4: offered on a feed purge or an echoed `not_found` alone; saves
    send nothing until the person chooses; kept here, it can be
    re-keyed later.
  - D5: our own purge asks once, then keeps the local text, not
    enrolled; a heading loses its `TECHO_KIND` line.
  - D6: a trashed Task or Contact heading stays in place, held and
    listed; its move to `F_trash` is M5's or dropped.
  - D7: a heading leaving F for F's archive file archives, judged at F's
    save; the hook only marks; `techo-archive` for file nodes
    ([body-contract.md](body-contract.md#delete-and-archive)).
  - D8: an edit to an archived node outside an archive file sends the
    replace, then `unarchive`.
  - D9: a held edit goes by itself at an untrash elsewhere, said once.
  - D10: a trashed folder's purge untrashes it first, as the model has
    it.
  - D11: review `has_children`: resolve continues the purge, cancel
    drops the rest of it.
  - D12: cancelling a create that may have landed is M4c's; today's
    words stay. Deferred by the owner to M5 (C6 of M4c's plan):
    [what M4c leaves](#what-m4c-leaves).
  - D13: a Task fetched again, and a heading's restore, are M3e9.
  - D14: the M3 exit runs every row placed in M0 to M3 in `make
    check-e2e`: a keys phase, and a coverage table here that
    `check-records` holds.
  - D15: the exit's run is the gate, the merge trip sampled and curl's
    round trip; without curl's round trip if the last slice's gate takes
    over 45 minutes.
  - D16: D6's move to M5; D12, the other `has_children` resolutions
    and keep-local's buffer mark to M4c.
  - A1 to A7 as assumed: a lifecycle wish on the record, run on its
    `:move` queue record; no schema change; the production scan stays
    M5a's; `ARCHIVE_*` properties are local-only; our own trash moves a
    file by M2d1's move; an untrash in an archive file sends nothing
    more; the pin at `4891289` first.
- **Slices:**
  - M3e0, done 2026-12-24: the model and the contract.
  - M3e1, done 2026-12-24: re-key and keep-local, pure. It offers at `:purged`, while O
    holds something unsent, whatever O's upload state (idle with a slot,
    held, a `PUT` out): the model,
    which holds no feed, has no such offer. Keep-local's mark is a
    value here; it retires nothing.
  - M3e2, done 2026-12-24: re-key and keep-local in the shell, the same offer end to
    end, and it retires O's slot and any request out at the choice.
  - M3e3, done 2026-12-24: the lifecycle steps, pure. It regenerates the queue table
    anyway, so it adds a tabled exploration, "a Task command racing a
    peer's edit, trash and purge, one loss, one crash, resends", then
    walks the re-key exploration in the export (`QUEUE_UNTABLED` still
    skipping the two events) and deletes the model's `UNTABLED`: the
    nine queue keys M3e0 found get rows. The queue table gets the `dead
    save` row, or the export's excuse (`QUEUE_UPLOAD_SAVE`) stays with
    its reason: decide there.
  - M3e4, done 2026-12-24: trash, untrash and purge in the shell
    (`techo-trash`, `techo-untrash`, `techo-purge`; `t` and `u` in the
    missing list). Our own purge is never offered a re-key (D5). A purge
    wish lives only while the stored base is trashed and holds what the
    question was asked of. Departures: a purge's `409 has_children` is
    set refused by hand, with no queue row; a Task gone from its file
    may still send its lifecycle step, which carries no text. Left for
    M3e8: an untrash or purge that must pass an edit held for the trash
    while a newer trashed revision waits, waits for ever.
  - M3e5, done 2026-12-25: a folder's purge. Departures: the phase is
    on the record; a `DELETE` refused `has_children` is the review by
    hand, not the core's loop; the review's cancel, and a `412`, `404`
    or `400` to `move-children`, are taken by hand; the re-check is a
    feed read; the wish is held to the revision too. Left for M3e8: a
    head read's `404` after a `412`, a coded `400` to a lifecycle
    step, and the cancel's words after a `404` to the compound's
    untrash or trash.
  - M3e6, done 2026-12-25: archive, pure. `techo-sync-archive-step`
    answers `archive`, `unarchive`, `held`, `take-back` or nothing. M3e7
    clears the wish on `take-back`, commits only through
    `techo-sync--life-wished`, and takes the list "Left for M3e7" in
    one-note.md.
  - M3e7, done 2026-12-26: archive in the shell. Org's archive of a
    Task archives it on the server, an edit in the archive file
    syncs, the heading moved back unarchives it
    (`techo-e2e-archive-here`). An undone archive's copy is held,
    or reviewed, never sent over newer text; its limits are in
    one-note.md. M3e8 takes a step answered `200` with the state
    unchanged.
  - M3e8a, done 2026-12-26: the small rules. D8, an edit brings an
    archived node out; D9, a held edit goes by itself at an untrash
    elsewhere; one rule for when a lifecycle wish ends. M3e8b takes a
    Task command answered `200` and not made.
  - M3e8b, done 2026-12-26: the keys phase in the round trip (D14):
    `techo-sync-keys`, a rotation, a key revoked elsewhere and logout
    against a real server, on both transports; in no kill trip. A
    Task command answered `200` and not made rests refused.
  - M3e9, done 2026-12-26: a Task fetched again (D13).
    `techo-sync-attach`: one `GET`, never a create; the same rests,
    what differs is a review; a heading missing here is appended
    once (`techo-e2e-attaches`).
  - M3e9b, done 2026-12-26: round-trip steps for the three rows the
    coverage table found open (`reopen` from here; a blocks link and
    a mention unlinked here; the missing list's `t`), and a heading's
    restore by forget, then attach (D13, the owner's reading).
  - M3e10, done 2026-12-26: the exit, M3's. It passed. No production
    code: the
    [coverage table](#exit-coverage) (D14), the rule of `check-records`
    that holds it, and "Production differs" brought up to date
    ([one-note.md](one-note.md#production-differs)). Its run
    (the owner, 2026-12-26): D15's without curl, the 0k and trash kill
    trips at one point in two.

**M3 exit** (passed 2026-12-26, M3e10), in two parts:

- **Every kind and every command** in [the tables
  above](#where-each-kind-and-command-lands) placed in M0 to M3 runs
  through `make check-e2e`: [the coverage table](#exit-coverage) names
  the phase of each (D14). No line there is open, since M3e9b.
- **The operations specs replay against production:** `make test`
  replays the model's named traces of the queue through the queue core
  ([techo-queue-trace-test.el](../test/techo-queue-trace-test.el)). The
  two re-key events, `rekey` and `keep`, are excused (D3). A link's own
  steps and the tag command's are in no trace either: ERT holds the
  edge core ([one-note.md](one-note.md#edges-pure-m3d3)). 138 of the
  154 named specs have a trace (2026-12-26). The 16 with none: eight
  on links, six on the restore mark, a purge and a Task command.
  Where ERT holds the six was not checked at the exit. What the shell takes by hand, past
  the queue table, is held by ERT and the round trip
  ([one-note.md](one-note.md#production-differs)).

### Exit coverage

One line or more for each row placed in M0 to M3 (D14), and in M4a to M4c
(T10).
M4b has no row of its own: its lines are in the enrol and promotion rows,
put in by hand at its exit (M4b6), with the ERT specs that hold each.
`make check-records` does not see one of them missing. M4c's joined at
its own exit (M4c5). The phase is a
function of [techo-e2e.el](../test/techo-e2e.el) that the round trip
reaches; the calls are what it calls to drive the row: a command, or
the round trip's own function for a step that is a plain save. `make
check-records` fails on a row with no line, a name in the row's own cell
with no line, an open line, a phase that is not there or not reached, and
a call its phase never makes. A part no phase drives says `ERT:` and its
specs in the phase's place: the check fails on one that is not under
`test/`, and still asks each row, and each name in its own cell, for a
line with a phase (M4c5).

Its limits:

- It does not read what a phase checks. A call in a branch never taken,
  and a quoted list's head, count as calls.
- A command is driven on the kinds its line names, not on every kind:
  no Contact or folder is trashed from here outside a purge, no Task or
  Contact is re-keyed, and no Journal's text is replaced from here.
- A move typed in the file is driven by writing it and calling the save's
  handler, not by a buffer's save; the merge kill trip saves one in a
  buffer, and `techo-move`'s phase does.
- A `prose` review is resolved here by keeping the file only.
- A review `scheduled` is resolved by no phase; one ERT spec resolves it
  both ways (M4c5):
  `techo-sync-test-a-task-s-scheduled-date-changed-on-both-sides-is-resolved`.
- The reviews `tags`, `fields`, `old-copy` and `props-held`, and the
  marks, are held by ERT alone. The check sees no reason missing here.
- The tag editor is driven on a Task's heading alone. The phase answers its
  prompt itself, so no key typed there is tried, nor is `C-c C-c`.
- Only the editor is driven by its key. The other tag commands are
  called as functions: a rename and a removal get their names as
  arguments, so their prompts never run, and their one question is
  answered by a stub.
- The rule counts a line's Part and Calls cells together, so
  `techo-set-tags` passes by being named in its Part cell.

| Row | Part | Calls | Phase |
|---|---|---|---|
| Note | made here, and changed | `techo-sync-enrol`, `save-buffer` | `techo-e2e-create-and-replace` |
| Note | changed elsewhere | `techo-sync-poll` | `techo-e2e-remote-edit` |
| Note | changed on both sides, merged | `save-buffer` | `techo-e2e-merge` |
| Project and Journal (folders, parents) | both made here; the Project changed here; both changed, trashed and untrashed elsewhere | `techo-sync-enrol`, `save-buffer`, `techo-sync-poll` | `techo-e2e-folders` |
| Project and Journal (folders, parents) | a Note made in a Project | `techo-sync-enrol` | `techo-e2e-parents` |
| Task, including promotion | made and changed here, changed elsewhere | `techo-sync-enrol`, `save-buffer`, `techo-sync-poll` | `techo-e2e-tasks` |
| Task, including promotion | made elsewhere | `techo-sync-poll` | `techo-e2e-arrivals` |
| Task, including promotion | promoted | `techo-promote` | `techo-e2e-promotion` |
| Contact | made and changed here, changed elsewhere | `techo-sync-enrol`, `save-buffer`, `techo-sync-poll` | `techo-e2e-contacts` |
| Contact | made elsewhere | `techo-sync-poll` | `techo-e2e-contact-arrivals` |
| A body that is not Org | Markdown from elsewhere, read-only here | `techo-sync-poll`, `techo-sync-revert-body` | `techo-e2e-markdown` |
| Links (`mentions`, `related`, `blocks`) | `mentions` and `related` out of a Note here; `blocks` into it, made elsewhere | `save-buffer`, `techo-sync-poll`, `techo-links` | `techo-e2e-links` |
| `techo-sync-login`, `techo-sync-enrol`, save (create, replace) | login | `techo-sync-login` | `techo-e2e-login` |
| `techo-sync-login`, `techo-sync-enrol`, save (create, replace) | enrol, create, replace | `techo-sync-enrol`, `save-buffer` | `techo-e2e-create-and-replace` |
| `techo-sync-login`, `techo-sync-enrol`, save (create, replace) | a file with an Org ID, in org-roam's drawer, enrolled (M4b); ERT: `techo-sync-test-an-org-roam-file-enrols-under-its-own-id` | `techo-sync-enrol`, `save-buffer` | `techo-e2e-org-ids` |
| `techo-sync-login`, `techo-sync-enrol`, save (create, replace) | a Task heading with an Org ID, enrolled (M4b); ERT: `techo-sync-test-an-org-id-heading-enrols-under-its-own-id` | `techo-sync-enrol`, `save-buffer` | `techo-e2e-org-ids` |
| `techo-sync-login`, `techo-sync-enrol`, save (create, replace) | a link by the Org ID opens the file and the heading, in a fresh Emacs (M4b; the fresh Emacs is the round trip's); ERT: `techo-sync-test-a-link-by-either-id-opens`, `techo-sync-test-each-org-id-is-in-org-s-table-as-its-record-is-made` | `techo-e2e-links-opened` | `techo-e2e-org-ids` |
| `techo-sync-login`, `techo-sync-enrol`, save (create, replace) | a link by the node ID opens them, a session open, with no scan by Org (M4b); ERT: `techo-sync-test-a-link-by-either-id-opens` | `techo-e2e-links-opened` | `techo-e2e-org-ids` |
| `techo-sync-logout`, `techo-sync-keys`, `techo-sync-rotate-key` |  | `techo-sync-logout`, `techo-sync-keys`, `techo-sync-rotate-key` | `techo-e2e-keys` |
| Poll | by hand | `techo-sync-poll` | `techo-e2e-remote-edit` |
| Poll | by the timer, armed by its option | `customize-set-variable` | `techo-e2e-unattended` |
| `techo-sync-resume`, `techo-sync-retry`, `techo-sync-cancel` | a resume after a stall | `techo-sync-resume` | `techo-e2e-restore-stripped` |
| `techo-sync-resume`, `techo-sync-retry`, `techo-sync-cancel` | a retry of a refused save, a cancel of a create never sent | `techo-sync-retry`, `techo-sync-cancel` | `techo-e2e-retry-and-cancel` |
| Resolve a review | `prose`, the file kept | `techo-sync-resolve` | `techo-e2e-race` |
| Resolve a review | `title`, shown as a diff, the server's taken from the view; the text replaced, shown (M4c1) | `techo-sync-show-review`, `call-interactively`, `techo-sync-show-replaced` | `techo-e2e-review-shown` |
| Resolve a review | `parent`, both ways | `techo-sync-resolve` | `techo-e2e-move-met` |
| Resolve a review | `status`, both ways | `techo-sync-resolve` | `techo-e2e-command-met` |
| Resolve a review | `deadline`, the server's taken | `techo-sync-resolve` | `techo-e2e-into-tasks` |
| Resolve a review | `contact`, both ways | `techo-sync-resolve` | `techo-e2e-contacts` |
| Resolve a review | `at`, the file kept | `techo-sync-resolve` | `techo-e2e-techo-at` |
| Resolve a review | `content-type`, both ways | `techo-sync-resolve` | `techo-e2e-content-type` |
| Resolve a review | `undone`, a merge undone here, the file kept | `techo-sync-undo-merge`, `techo-sync-resolve` | `techo-e2e-merge` |
| Resolve a review | `restored`, the file kept | `techo-sync-resolve` | `techo-e2e-restore` |
| Resolve a review | `restored`, the server's taken | `techo-sync-resolve` | `techo-e2e-restore-polled` |
| Resolve a review | `identity`, a file: forgotten, then enrolled anew | `techo-sync-forget` | `techo-e2e-identity` |
| Resolve a review | `has_children`, the purge carried on | `techo-sync-resolve` | `techo-e2e-folder-purge` |
| Resolve a review | `has_children`, the purge cancelled from the list; an orphan given another parent, and one cancelled (M4c3) | `techo-status-act` | `techo-e2e-status-list` |
| Resolve a review | `prose`, the server's taken |  | ERT: `techo-sync-test-the-view-keeps-or-takes-as-the-command-does` |
| Resolve a review | `tags`, the file kept |  | ERT: `techo-sync-test-tags-only-a-person-can-merge-are-kept` |
| Resolve a review | `fields`, both ways |  | ERT: `techo-sync-test-a-fields-review-is-resolved-both-ways` |
| Resolve a review | `old-copy`, both ways |  | ERT: `techo-sync-test-an-old-copy-is-never-sent-over-the-server-s-newer-text` |
| Resolve a review | `props-held`, ended by a version the file can hold; its words |  | ERT: `techo-sync-test-a-props-held-review-is-decided-again-by-a-version-it-can-hold`, `techo-sync-test-a-review-neither-key-resolves-says-the-way-out` |
| `techo-restore-local-copy` |  | `techo-restore-local-copy` | `techo-e2e-missing` |
| Move (a `TECHO_PARENT` change) | `TECHO_PARENT` changed in the file, and saved | `techo-sync-saved` | `techo-e2e-moves` |
| Move (a `TECHO_PARENT` change) | by `techo-move`, a folder chosen by title, and saved (M4c2) | `techo-move`, `save-buffer` | `techo-e2e-move-by-command` |
| `done`, `wontdo`, `reopen` (a keyword change) | `done`, `wontdo` | `save-buffer` | `techo-e2e-task-commands` |
| `done`, `wontdo`, `reopen` (a keyword change) | `reopen`, sent from here (M3e9b) | `techo-e2e-reopen-here` | `techo-e2e-task-commands` |
| Promote a TODO |  | `techo-promote` | `techo-e2e-promotion` |
| Promote a TODO | a TODO with an Org ID, out of a Note with one (M4b); ERT: `techo-sync-test-a-promoted-pair-is-one-node-from-then-on`, `techo-sync-test-promotion-of-a-pair-sends-what-a-plain-one-does` | `techo-promote` | `techo-e2e-org-ids` |
| Link and unlink (`TECHO_MENTIONS`, `TECHO_RELATED`, `TECHO_BLOCKS`) | `TECHO_MENTIONS` linked; `TECHO_RELATED` linked and unlinked | `save-buffer` | `techo-e2e-links` |
| Link and unlink (`TECHO_MENTIONS`, `TECHO_RELATED`, `TECHO_BLOCKS`) | `TECHO_BLOCKS` linked and unlinked; `TECHO_MENTIONS` unlinked (M3e9b) | `techo-e2e-links-by-hand` | `techo-e2e-links` |
| Archive and unarchive (`org-archive-subtree`) | a Task, by Org; its heading moved back | `org-archive-subtree`, `save-buffer` | `techo-e2e-archive-here` |
| Archive and unarchive (`org-archive-subtree`) | a Note, by command | `techo-archive`, `techo-unarchive` | `techo-e2e-archive-here` |
| `techo-trash`, `techo-untrash`, `techo-purge`, a folder's purge, the missing list's one-key trash (`techo-missing-trash`) | a Note and a Task | `techo-trash`, `techo-untrash`, `techo-purge` | `techo-e2e-put-away-here` |
| `techo-trash`, `techo-untrash`, `techo-purge`, a folder's purge, the missing list's one-key trash (`techo-missing-trash`) | a folder's purge | `techo-purge`, `techo-sync-resolve` | `techo-e2e-folder-purge` |
| `techo-trash`, `techo-untrash`, `techo-purge`, a folder's purge, the missing list's one-key trash (`techo-missing-trash`) | the missing list's `t` (M3e9b) | `techo-missing-trash` | `techo-e2e-missing-trash` |
| Re-key or keep local after a purge (`techo-rekey`, `techo-keep-local`) |  | `techo-rekey`, `techo-keep-local` | `techo-e2e-rekey` |
| The tag editor (`techo-set-tags`, `C-c C-q`) | the key `C-c C-q` on a Task's heading, which runs `techo-set-tags`; then saved | `call-interactively`, `save-buffer` | `techo-e2e-task-tagged` |
| `techo-sync-refresh-tags` |  | `techo-sync-refresh-tags` | `techo-e2e-merge-tag-taken-off` |
| A refused tag's ways out (`techo-sync-strip-tag`, `techo-sync-send-tag-as-typed`) | sent as typed, a `400`; stripped, and accepted | `techo-sync-send-tag-as-typed`, `techo-sync-strip-tag`, `save-buffer` | `techo-e2e-refused-word` |
| `techo-tags-rename`, `techo-tags-remove`, `techo-tags-resume`, `techo-tags-cancel` | a rename and a removal, on nodes held here and not; a cancel after a `503` | `techo-tags-rename`, `techo-tags-remove`, `techo-tags-cancel` | `techo-e2e-bulk-tags` |
| `techo-tags-rename`, `techo-tags-remove`, `techo-tags-resume`, `techo-tags-cancel` | a rename that a save not sent yet follows | `techo-tags-rename`, `save-buffer` | `techo-e2e-rewrite` |
| `techo-tags-rename`, `techo-tags-remove`, `techo-tags-resume`, `techo-tags-cancel` | a rename a `401` stopped, resumed after a login (M4a9) | `techo-tags-rename`, `techo-tags-resume` | `techo-e2e-tags-resume` |
| `techo-status`, `techo-tags-view`, the marks in a buffer | both lists; a write the file blocked, listed, freed and written | `techo-status`, `techo-tags-view`, `techo-sync-poll` | `techo-e2e-status-list` |
| `techo-status`, `techo-tags-view`, the marks in a buffer | the marks: on a Note, a Task and a node kept here, the list's own rows, never in the file |  | ERT: `techo-sync-test-marks-a-file-node-in-its-header-line`, `techo-sync-test-marks-each-task-with-a-row-at-its-heading`, `techo-sync-test-marks-a-node-kept-here`, `techo-sync-test-marks-are-the-list-s-rows`, `techo-sync-test-marks-never-reach-the-file` |

## M4, tags and Org tooling

**Goal:** the person's own Org commands do what they look like they do,
for tags, IDs, moves and reviews.
**Depends on:** M3, for the queue the bulk command sits in.

### M4a. Tags

- **Delivered,** in a user's words ([docs/tags.md](../docs/tags.md)):
  - **Tags set without touching JSON.** `C-c C-q` on a node's own tags
    opens the Techo tag editor, with completion from the account's tags.
    It works offline, and changes the buffer only.
  - **Told early about a tag Techo cannot take.** The save is held, the
    words name the character, and `❤` is offered for `❤️`, never silently.
  - **The tag as Techo keeps it.** `Work` becomes `work` in the file once
    the server has stored it.
  - **Fewer questions.** Tags changed on two devices merge by name. The
    person is asked only when neither the client nor the server's answer
    can tell what a word is, or the result passes 50.
  - **No line lost by accident.** A `TECHO_TAGS` or `TECHO_CONTENT_TYPE`
    line, or a Contact's block, taken out comes back. `[]` clears the tags.
  - **A tag renamed or removed everywhere,** `techo-tags-rename` and
    `techo-tags-remove`: issued offline too, through a kill, cancelled or
    resumed. A save not sent yet that adds the old name follows.
- **Done when,** and what shows it:
  - `日本` added offline while the other device adds another tag: both on
    the server and in the file, no review (`techo-e2e-merge-tags`). With
    the server's tags unchanged it synced without review before M4a, so
    that alone proved nothing.
  - A tag set with `C-c C-q` and saved reaches the server
    (`techo-e2e-task-tagged`).
  - A bulk rename killed at each commit, file write and applied answer
    ends with the old name on neither the server nor the file: the `tags`
    kill trip.
- **A folded tag cost more than a needless replace:** its acknowledgment
  also kept the server's newer versions out of the file, till M4a2 (T12).
- **The bulk command's unmodelled bounds** (item 32): saves after the
  rewrite and the record's end are held by ERT and the kill trip, not by a
  model. The third, a server refusing the new name in a node write, is
  excluded by the guide: a stored form is "exactly what a write, or a
  rename's `to`, would store".
- Items 14, 15 (the remap, the tag editor), 32, 36 (tags with no preview).
- **Planned and decided** (the owner, 2026-12-27), nine slices:
  - T1: only a line the person took out comes back.
  - T2: the server's spelling is written into the file; a difference
    in order alone is left.
  - T3: the client asks for a stored form after a `412` with an
    unproven word, in the editor, and before a bulk command. The editor's
    ask was not built, accepted by the owner on 2026-12-28
    ([one-note.md](one-note.md#production-differs)).
  - T4: completion from `GET /v1/tags`, kept.
  - T5: on a heading inside a Note, `C-c C-q` stays Org's (this
    narrows F7).
  - T6: a refused word holds the save; the ways out are in the editor.
  - T7: a bulk rename marks its nodes at the first `200`; each sends
    nothing new until its file holds the new name.
  - T8: a bulk command asks once, and may be issued offline.
  - T9: a fourth kill trip, `tags`, whole; the 0k and trash trips at
    one point in two at a slice's gate, whole after the exit.
  - T10, T11: M4a's rows join the coverage table at M4a's exit, whose
    run adds the merge trip at one in three.
  - T12: an acknowledgment holding the feed is fixed in M4a2.
  - M4a1, done 2026-12-27: the tag core (`techo-tags.el`) and the
    merge by name; `日本` added offline beside a peer's tag merges
    with no review (`techo-e2e-merge-tags`).
  - M4a2, done 2026-12-27: the metadata write (T1, T2, T12) and the
    fourth kill trip, `tags`: 21 points, about two minutes (43, under
    four, since M4a8), part of `KILL_TRIPS=all`. A tags line taken out
    while a request is given up is still an edit (the owner, 2026-12-27).
  - M4a2b, done 2026-12-27 (the owner asked for it): the give-up
    lookup sent from rest. A given-up ID with nothing pending no
    longer holds a node once the server shows it changed; a node
    whose server copy never moves stays held (accepted).
  - M4a2c, done 2026-12-27 (the owner asked for it): a revision
    from before the feed started again is compared with nothing
    after it. Open: a `PUT` freed by an untrash, out at a restore,
    is sent again to the trashed node.
  - M4a3, done 2026-12-28: a refused word holds the save, with
    three ways out. Open: a hold lifted by a moved base takes no
    save.
  - M4a4, done 2026-12-28: the server is asked for a stored form
    after a `412` with an unproven word; `GET /v1/tags` is read on
    request. A refused word's hold ends only by a person's act.
  - M4a5, done 2026-12-28: `techo-set-tags` and `techo-mode`;
    `C-c C-q` is Techo's on a node's own tags and Org's elsewhere.
  - M4a6, done 2026-12-28: the bulk command's pure core, run
    against the model with no difference.
  - M4a7, done 2026-12-28: the four commands, the call in the
    pump.
  - M4a8, done 2026-12-28: the rewrite of the saves here, and the
    tags kill trip across a command.
  - M4a9, the exit, done 2026-12-28: no production code. A round-trip step for
    `techo-tags-resume`, which no phase ran. M4a's rows in the
    [coverage table](#exit-coverage) with the rule that holds them (T10),
    the records brought up to date, and every limit still true in one
    place ([tags.md](tags.md#where-m4a-stands)). Its run is a slice's gate
    with the merge trip at one in three (T11). After it, not gating: the 0k
    and trash trips whole, `make check-e2e-breakages BASELINE=0` and
    `make check-tag-normalization`.
  - M4a10, done 2026-12-28: a node deleted for good is no carrier of a
    tag command.

### M4b. IDs and links through Org

- **Delivers:** Org `ID`s registered with `org-id`; a `TECHO_ID` resolved
  through the index by a lookup hook ([traps.md](traps.md)); enrolling a
  file or heading that already has an Org ID (decision 1). In a user's
  words: [docs/ids-and-links.md](../docs/ids-and-links.md).
- **Done when:** an `id:` link to an enrolled org-roam file, and to an
  enrolled Task heading, opens it, by either ID: by the node ID while a
  session is open (B1).
- Item 13.
- **Slices** (the owner's plan, 2026-12-29: B1 to B10 as recommended):
  - M4b1, done 2026-12-29: the pair, pure.
  - M4b2, done 2026-12-29: enrolment in the shell.
  - M4b2b, done 2026-12-29: a held original away is not gone.
  - M4b3, done 2026-12-29: links.
  - M4b4, done 2026-12-29: the ways out.
  - M4b5, done 2026-12-29: promotion.
  - M4b6, the exit, done 2026-12-29: no production code. M4b's lines in
    the coverage table, the records brought up to date, every limit still
    true in one place ([one-note.md](one-note.md), "What M4b leaves"), and
    a user page, `docs/ids-and-links.md`.
  - M4b7, done 2026-12-30: the first login on a new machine. `~/.dropbox`
    is no ground to refuse the data directory; a login makes the data
    directory; Emacs 31 saves the key. The owner's hand check (B4) is
    done, with a plain Org file; org-roam 2.3.1 was checked against the
    test harness's server.

### M4c. Commands, views and reviews

- **Delivers:** `techo-move` with title completion; `techo-status`;
  `techo-tags-view`; the marks in a buffer
  ([body-contract.md](body-contract.md#where-each-queue-step-comes-from)). A
  resolution for every review reason but `prose` (M2b): state, parent,
  status, identity, `has_children`, orphaned, restored, and the blocked
  writes.
  Most were built with what ends in them, M2b to M3e; M4c shows each
  review before the choice, and drives more of them. The blocked writes
  were closed in M2c1 (the owner, 2026-12-17): each ends by itself once
  its cause is gone.
- **Done when:** every reason the models can end in has a resolution that
  `make check-e2e` drives.
- **Where that stands** (M4c5, the [coverage table](#exit-coverage)): not
  met to the letter.
  - Driven by the round trip: `prose`, `title`, `parent`, `status`,
    `deadline`, `contact`, `at`, `content-type`, `undone`, `restored`,
    `identity` (a file's), `has_children`, an orphan, and a blocked write.
  - Held by ERT alone: `tags`, `fields`, `old-copy`, `props-held`,
    `scheduled`.
  - Not reachable: `state`. Only the queue core's rebase makes it, and the
    shell never calls that.
- Items 15 (commands, views, marks), 28.
- **Slices:**
  - M4c0, done 2026-12-30: a test that failed under load. A backoff's
    pump timer outlived its spec; a test session now starts with none.
  - M4c1, done 2026-12-31: the review shown as a diff before a choice,
    and every text a take replaces kept until the person drops it.
  - M4c2, done 2026-12-31: `techo-move`, a folder chosen by title, and
    words that say why a parent line is refused.
  - M4c3, done 2026-12-31: `techo-status` and `techo-tags-view`, worked
    out from the records, writing and sending nothing.
  - M4c4, done 2026-12-31: marks in the buffer, the status list's own
    rows, never in the file; link counts in the header line.
  - M4c5, the exit, done 2026-12-31: three faults its review found, cured
    (a list key's command, the view's keys, kept texts after a purge).
    M4c's rows in the
    coverage table and in the rule that holds it, M4's exit mapped below,
    the records brought up to date, [what M4c leaves](#what-m4c-leaves),
    and a user page, `docs/reviews.md`.

**M4 exit:** the tag and Org commands of body-contract.md's table each
send what the table says, through `make check-e2e`.

### What shows M4's exit

Each row of [the table](body-contract.md#where-each-queue-step-comes-from),
and the phase of `make check-e2e` that drives it; "ERT" where no phase
does. Mapped by reading (M4c5). `make check-records` does not read this
table.

| In Org | Shown by |
|---|---|
| a new managed file or heading | `techo-e2e-create-and-replace`; enrolled with an Org ID, `techo-e2e-org-ids`; promoted, `techo-e2e-promotion` |
| title, body, tags, `at`, a planning timestamp, the Contact block | title and body, `techo-e2e-create-and-replace`; tags, `techo-e2e-task-tagged`, `techo-e2e-merge-tags`; `at`, `techo-e2e-techo-at`; planning, `techo-e2e-tasks`; the Contact block, `techo-e2e-contacts` |
| `TECHO_PARENT` | `techo-e2e-moves`, `techo-e2e-move-by-command` |
| a keyword that maps to another status | `techo-e2e-task-commands`, `techo-e2e-reopen-here` |
| the three link properties | `techo-e2e-links`, `techo-e2e-links-by-hand` |
| an `id:` link in the body | added: `techo-e2e-promotion` holds every `PUT` sent to the Task's create and the Note's replace, so a link's would fail it. Removed: ERT on the prototype alone, `techo-body-id-links-in-a-body-make-no-step` |
| a heading moved to the archive file, or back; `techo-archive`, `techo-unarchive` | `techo-e2e-archive-here` |
| a killed heading or deleted file | a heading, `techo-e2e-contacts`; a file, `techo-e2e-missing`; the one-key trash, `techo-e2e-missing-trash` |
| `techo-trash`, `techo-untrash`, `techo-purge` | `techo-e2e-put-away-here` |
| what sends nothing | a keyword within one status, the priority, native tags, a refile: `techo-e2e-saves-that-send-nothing`; a LOGBOOK, a clock: `techo-e2e-local-text`; other properties: `techo-e2e-org-ids`. ERT: `CLOSED:` and a repeater, `techo-note-test-planning-line-to-props`; a note, `techo-note-test-local-only-text-in-every-position`; an unknown props member, `techo-sync-test-a-contact-s-replace-sends-its-props-whole-when-its-block-changed` (a title change sends no props) |
| a missing `TECHO_TAGS`, `TECHO_CONTENT_TYPE` or Contact block | the tags, `techo-e2e-metadata`; the others, ERT: `techo-sync-test-a-line-taken-out-comes-back-and-nothing-is-sent` |
| an edited `TECHO_KIND`, `ID` or `TECHO_ID` | the kind, `techo-e2e-saves-that-send-nothing`; the IDs, ERT: `techo-sync-test-a-changed-pair-sends-nothing`, `techo-sync-test-a-task-s-id-edited-in-place-is-not-sent-as-a-new-task` |
| an edited `TECHO_CONTENT_TYPE`, or a new node of another type | edited, `techo-e2e-saves-that-send-nothing`; new, ERT: `techo-sync-test-a-new-note-not-org-is-held` |
| an edited body that is not Org | `techo-e2e-markdown` |

### What M4c leaves

**To M5,** placed 2027-01-01:

- Cancelling a create that may have landed (D12, C6): closed by a rule,
  not a watch (P8). Once [M5a](#m5a-bootstrap) downloads the account, a
  create that did land comes down as an ordinary node, and `techo-trash`
  removes it. Slice A4 keeps the forgotten IDs and says so at the forget.
  Until then `techo-sync-forget` stops syncing it, and says the node may
  be on the server.
- `techo-tags-view` over the whole account (C4): slice A7. Today it lists
  the nodes synced here.
- Counts in the mode line (C5): slice C2, the nodes that need the person
  (P23). The marks alone were built.

**After 0.1.0** (P27): the Contact form and summary, and capture through
`org-capture` (C7). C7's link counts were built in M4c4.

**Not placed;** the owner may never want it:

- An Ediff merge of a review (C2). A review is shown as a diff, and one
  side is chosen.
**Open limits:**

- A re-keyed node in the review `identity` has no way out
  ([body-contract.md](body-contract.md), "Limits (M4c2)").
- A node at rest under a folder in the server's trash has no row, so no
  mark; `techo-missing` lists it ("Limits (M4c4)" there).
- The list of texts kept at takes has no bound
  ([one-note.md](one-note.md#a-review-shown-and-the-texts-kept-at-takes-m4c1)).
- The review `state` cannot be reached, so its words are never seen.
- Of M4a: the words that mislead, and a `PUT` out at a restore that goes
  again to a node back in the trash
  ([tags.md](tags.md#where-m4a-stands)).
- Of M4b: raw words for `drawer-invalid` and `property-invalid`
  ([one-note.md](one-note.md#what-m4b-leaves)).

## M5, bootstrap and readiness

**Goal:** a fresh install downloads the whole account, and the client is
safe and quick enough to release.
**Depends on:** M4.
**Planned** 2027-01-01 at `main` = `4d621cb`: the owner took
[P1 to P27](#the-owners-decisions-for-m5-2027-01-01) as recommended.

Five groups, in this order: G, A, B, C, D. Each ends with its own exit, so
a group can be dropped or moved without undoing another. A slice is named
by its group: "M5 slice A5". Groups A to D are M5a to M5d. New code goes in
new files where it can: slices that edit `techo-sync.el` go one at a time.

**Three faults in production** the plan found:

- An old version put back by git, then edited and saved in Emacs, is sent
  over the newer text under a matching `If-Match`. By reading, not run: B1
  begins with a test that shows it.
- A Note, Project or Journal made on another device never arrives here;
  only Tasks and Contacts do, and at most 100 of each wait (by reading).
  A5 and A6 cure it.
- The shell read and parsed every record at each poll, pump and save, so
  Emacs blocked for longer the more nodes there were ([M5c](#m5c-responsiveness)).
  Cured by G4, 2027-01-01.

No new model: each guard is a decision over values and files, which ERT
holds.

### M5g. Groundwork

- **Delivers:** what A, B and C all stand on.
- **Done when:** with 2,000 Notes at rest, a poll, a pump and a save read
  only the records that are not at rest; the package installs into an empty
  home; and an edit saved after a restart is taken with no Techo command
  given. **Met 2027-01-01:** at 2,000 Notes, store on disk, a poll tick
  takes 0.2 ms, a save from 3.5 ms and a restart 6 to 8 ms; the edit is
  taken with `(techo-start)` in the init file.
- **Slices:**
  - G1, the probe and the piece-runner, **done 2027-01-01:** a probe over
    production at 2,000 Notes (poll, pump, save, restart, list, drawing),
    and work cut into pieces that stop by time, not by count.
  - G2, schema 3 and the rules, pure, **done 2027-01-01:** the store's
    tables (the at-rest mark and the file beside each record, file
    statuses, image hashes, nodes left out) and `techo-outside.el` (names
    to skip, conflict markers, classify, the bulk plan). The store can hold
    image hashes (P17); G4 records them. The installation ID waits for the
    heartbeat, after 0.1.0.
  - G3, the package, **done 2027-01-01:** `techo.el`, `.elpaignore`, `make
    dist`, a version check, an install check, and CI on Emacs 30.1, 30.2
    and 31.1.
  - G4, nodes at rest are skipped, **done 2027-01-01:** the tick, the pump
    and the save ask the store for what is not at rest; lookup by file; the
    full sweep (P21), at a session's first poll (since G5, at its open) and
    every tenth after.
    And what G1 and G2 left to it, done:
    - agreed images are recorded: in the commit that replaces a record's
      agreed base, both the outgoing and the incoming base are in `images`.
      A mutant holds it. Without it, an old version put back is taken for
      an edit and sent;
    - file names are looked up in one Unicode form (NFC);
    - a guard may answer `later`, and the piece-runner asks it again: the
      sweep's does, while a transaction is open.
  - G5, opening a session, **done 2027-01-01:** the enrolled list read
    once; the file checks in pieces after the open, and a file not yet
    checked takes no write from the server; `techo-start` (P24); the version
    floors checked before a login is sent (P26). The session's first sweep
    moved from the first poll to the open (P21).

### M5a. Bootstrap

- **Delivers:** the whole account as Org files on a new machine, and every
  node made elsewhere afterwards. The reading half is built: since M3d5
  each new store replays the feed and keeps a head for every node, in every
  state. Missing is the writing half. The Techo directory itself, its
  option, marker and lock, is in production since A3 (2027-01-01); the scan
  is built (A2), and the shell does not call it yet.
- **Done when:**
  - a new data directory and an empty tree, after one login, hold every
    node of the server as a file, a heading, or a row that says why not,
    compared node by node;
  - the same login on a tree copied from another machine makes no second
    copy, sends nothing, and changes no byte of a file whose text differs;
  - a file already at a chosen name keeps its bytes, and so does one that
    appears between the choice and the write, or across a kill;
  - a Note made on another device after the download arrives by itself.
- **Slices:**
  - A1, the tree, pure, and its locks, **done 2027-01-01:** `techo-tree.el`
    with `techo-directory`, the marker, the tree lock, the mount table
    (network file systems) and the hard-link test. The shell calls it since A3.
  - A2, the scan, pure, **done 2027-01-01:** `techo-scan.el` with the
    listing and its filters, the IDs in each file, a raw-byte search, and
    the file-name chooser. A conflict copy that is read is caught by its ID
    standing in two files; one skipped by name is searched for IDs, and
    holds a node that has no other place. Built with A1, one pull request.
  - A3, the tree in the shell, **done 2027-01-01:** a session holds the
    tree's lock beside the scope's, and its marker agrees with
    `DATA/account`; `techo-adopt` and `techo-repair-marker`; the questions
    about the tree (P12, one not there, one that holds files and no marker);
    leftovers removed through the tree. P10's and P13's questions come with
    the download (A4, A5).
  - A4, text already here: the first scan in pieces, capture files among
    it; attach for file nodes; IDs the server does not know, listed;
    forget's list. Each drop of a record says in its own transaction
    whether the node is left out; a node with a head, no record and its ID
    already in a local file is never written. `techo-sync--item-head` keeps
    `tags` and `parent`, and the replay is started again once.
  - A5, file nodes downloaded: Notes, Projects and Journals, archived and
    trashed ones too; intent, create, recovery; later arrivals by the same
    path.
  - A6, Tasks and Contacts in bulk: many appends in one guarded write; the
    bound of 100 goes.
  - A7, what the person sees, and the exit: `techo-tags-view` over the
    account, "N of M", a row for each node refused, the round trip's fresh
    client and adopted tree, and the replay's real figures (item 20).
- Items 20, 26 (all but the login-wait file).

### M5b. Outside changes and two clients

- **Delivers:** a change made by git, a sync tool or another editor is
  found and sent; an old version put back is asked about. The heartbeat,
  two clients and conflict copies come [after 0.1.0](#after-010) (P2).
- **Done when:**
  - an outside edit of an enrolled file is sent with no save in Emacs;
  - a file or a heading put back to an older agreed version goes to review,
    also when the person opens it before the timer's pass, and nothing is
    sent;
  - more than 20 changed nodes are held until the person says;
  - an outside change never destroys a saved edit that was not sent.
- **Slices:**
  - B1, the pass: detection at start, at each poll, and at a visit or a
    revert; the guard before a merge; the kept text; the review `rollback`.
    It holds everything above 20 from its first day, and its window is
    stored durably: the guard ships with the sending, never after. The
    rules G2 left to this caller, each in a docstring:
    - the bulk window is written in the transaction that takes the nodes it
      sends;
    - whenever the class is not `unchanged` and an unsent edit was taken,
      that text goes to the kept texts first;
    - the commit that changes the agreed base clears TAKEN, the hash of the
      text last taken from the file;
    - an enrolled file is never skipped by its name, and a skipped conflict
      copy is always listed.

    And the limits of the images G4 keeps, for B1 to weigh:
    - they leave out links and a Task's `closed` time; a version replaced
      before G4 has none; a file whose tags line was removed by hand matches
      only if that form was once agreed; and a node whose image could not be
      made reads as edited.
  - B2, many at once: the bulk hold's row and its command.
  - B3, the exit: the round trip and the user's page.
- Item 25's heartbeat and conflict copies: after 0.1.0.

### M5c. Responsiveness

- **Delivers:** Emacs does not freeze while Techo works. J11's two blocks
  (51 to 59 ms) are the prototype's. Production's are larger. With 2,000
  Notes of 2 KB at rest: a poll tick 1.4 s, the pump after any answer 0.36
  s, opening the store 3.8 s, a small save 0.1 s (one probe run,
  2026-12-31, Emacs 31.1 on the host, the store in memory, no disk flush;
  G1 ran it again in the container). G4 took away the poll's, the pump's
  and the save's ([figures](local-boundary.md#the-budget-l12)); G5 took the
  opening's; the scan's and the pass's pieces are built inside A4 and B1.
- **Done when** (P5):
  - in the probe, in the pinned container, with 2,000 Notes of 2 KB at
    rest, no block of Techo's own work passes 50 ms of wall time on an idle
    machine;
  - under load, no piece passes 20 ms of CPU time, collections left out
    (pieces stop at 15 ms);
  - what is outside the limit has a figure of its own: the save of a very
    large Note, a command that lists every node, one fsync, one garbage
    collection.
- **Slices:**
  - C1, drawings and lists: a file's facts worked out once a pass, which
    ends a cost of N times N for Tasks in a merge or owed a tag change;
    drawings and the list in pieces.
  - C2, the count in the mode line.
  - C3, the exit: the probe alone and under load, its figures recorded.
- Items 23, 37 (work off the main thread).

### M5d. Release

- **Delivers:** the small fixes, the user's pages and release 0.1.0. What a
  release also lacked, and G built: a main file, an install that was ever
  tried, and a start-up entry (after an Emacs restart nothing syncs until a
  Techo command).
- **Done when:** a person who did not write Techo installs the package on a
  clean machine and syncs a notebook by following `docs/` alone, on Linux
  and on macOS; and Techo runs again after Emacs restarts.
- **Slices:**
  - D1, the small fixes (P26): `C-c '` refused at opening on a body that is
    not Org; the raw words; `sync` with file names on macOS, if its check
    fails. P26's other two, the early save and the floors, are G5's, done.
  - D2, the docs: install, start, everyday, trouble and limits, and a check
    that every public command is named.
  - D3, the exit: the walks, a 0.1.0 store kept as a fixture (P25), the
    changelog's entry, and the tag, which is the owner's.

**M5 exit:** the exits of G, A, B and C done, D's walk done on Linux and
macOS, the exit gate green; then the owner tags the first release, 0.1.0.

### After 0.1.0

In no slice yet (P2, P23, P27):

- The heartbeat (`techo-peers.el`) and two running clients on one synced
  tree: the later session stops (P19). It needs A1's tree.
- A sync tool's conflict copies shown.
- File notifications, as hints to the pass.
- The directory sync off the main thread, if its median on a real disk
  passes 10 ms.
- The server's older revisions asked about an adopted file that differs, if
  real trees show many reviews.
- The Contact form and summary; `org-capture`.

### The owner's decisions for M5 (2027-01-01)

All as recommended. **Text** marks one that decides whether text can be
lost, overwritten or sent twice. None is built until its slice is; P21, P24 and two
of P26's four fixes are marked so.

| # | Decided | Changes |
|---|---|---|
| P1 | Groundwork first: the probe, the piece-runner and the store's index before bootstrap | The listed order |
| P2 | 0.1.0 holds G, all of A, B's text guards, C and D. The heartbeat, conflict copies, notifications and the directory sync come after; until then `docs/` says one Emacs at a time | M5b's old "Done when" |
| P3 | The merge kill trip runs for a slice that touches the merge, and at each group's exit. New files get their own small mutation suites. A `bootstrap` kill trip replaces the arrival stages of the 0k trip. Timing probes stay out of the gate | M5's gates ([README.md](README.md#what-gates-a-merge)) |
| P4 | Replay only; the three-state scan is dropped. The replay runs at every new store anyway, and by calculation the scan makes fewer requests only past about 100 changes a node | I8; closes item 20 by argument |
| P5 | "50 ms" is Techo's own work in the probe, 2,000 Notes, idle machine; pieces of 15 ms under load; named exceptions with their own figures | M5c's flat limit |
| P6 | **Text.** A file here whose node is on the server, with no record of it: the same text syncs silently, different text is a review each, nothing written or sent | — |
| P7 | **Text.** A file here with a Techo ID the server does not know is never sent by itself: listed, with a command to send those chosen | — |
| P8 | **Text.** Forget keeps the ID on a list of nodes left out on purpose; only attach or a command takes it off. No watch for a create that may have landed | C6 |
| P9 | A file is named from its title, flat in the Techo directory; if the name is taken, with the last 8 characters of the ID. Never renamed later, never over a file ([org-format.md](org-format.md#local-files)) | — |
| P10 | Where Tasks and Contacts go is asked at the first download, `tasks.org` and `contacts.org` in the Techo directory offered | — |
| P11 | Archived Notes are ordinary files; archived Tasks go into the Org archive file; trashed Notes to `NAME.org_trash`; trashed Tasks and Contacts get a row and no text on disk | [sync.md](sync.md#first-sync), "downloads every node, including its full content" |
| P12 | **Text,** indirectly. The data directory on a network file system is refused; the Techo directory on one is asked about once. **Built** (A3) | — |
| P13 | The first download is asked about once, with counts; where the tree already holds Techo IDs, also whether the folder has finished syncing | — |
| P14 | One account to a data directory: `DATA/account` stays, and the tree's `.techo-account` must agree. **Built** (A3) | [identity.md](identity.md#scope), where the marker chooses the scope |
| P15 | **Text.** An old version is caught by the pass, when Emacs visits or reverts a synced file, and before a merge reads the file. Left open: one put back, edited and saved while no session is open | — |
| P16 | **Text.** When a file changes under a saved edit not yet sent, the new file is the latest save, and the edit is first added to the kept texts | — |
| P17 | **Text.** Old versions are known from the day this installation first agreed one. An older backup is taken for an edit | J8, which now hashes the value sent, not the bytes |
| P18 | **Text.** Outside changes are sent by themselves, 20 or fewer since the last quiet pass; more are held under one row, with *send them* and *look first* | [store.md](store.md) and [one-note.md](one-note.md#what-a-crash-loses), "not sent by itself"; J4, which counted one pass |
| P19 | Of two running clients, the one whose session began later stops | Decision 9's prototype, where both stop |
| P20 | The heartbeat file lives in the Techo directory only; a conflict copy is shown and never holds its note | — |
| P21 | **Text,** a delay only. A full sweep every tenth poll and at each session's start, so a wrong at-rest mark delays an edit by about ten minutes at worst. **Built** (G4; G5 put the first one at the open) | — |
| P22 | A very large Note's work stays at the save, its figure in `docs/` | Item 37's projection off the main thread |
| P23 | The directory sync is measured on a real disk first, and moved off the main thread only past a median of 10 ms. The mode line counts the nodes that need the person (` Techo:3`) | Item 37 |
| P24 | `(techo-start)` in the init file opens the store and signs in with the stored key, never with a password; with no key it opens the store only, and says so. **Built** (G5). An install from before A3 opens nothing at a start until its next login | M0's "nothing logs in on its own" ([identity.md](identity.md#logging-in)) |
| P25 | **Text.** From 0.1.0 every release opens the store of every release before it, held by a test on a kept 0.1.0 store | — |
| P26 | **Text,** one of four. Fixed before the release: a save before the store opens (P24), **built** (G5); `C-c '` on a body that is not Org, which loses what was typed; the floors checked before a login is sent, **built** (G5); `sync` on macOS, if its check fails. Other limits go in `docs/limits.md` | — |
| P27 | Git and a tarball first, MELPA after some weeks. Version 0.1.0, naming the server it needs; one short changelog entry. Linux supported, macOS once the walk passes there, Windows not. The Contact form and `org-capture` after the release | — |

## Blocked on the server

Each is placed in a slice when the guide on Techo `main` says it.

**Placed 2026-12-04:** the restore mark, the pin move and the six guide
items are [M1r](#m1r-the-restore-mark-before-the-store)'s. The rows for
them stay below as the record of what was asked.

| Ask | The client then | Closes |
|---|---|---|
| A restore mark on answers and in `If-Match` (the server's slice 11; [incoming.md](incoming.md#questions-for-the-guide) Q3) | sends the mark; a write over a reused revision is a `412` | I4's window |
| The pin moved to a commit with the 0g and 0h guide sentences, `0af1484` or later | re-check citations; rerun both server probes and `make check-e2e` at the new pin | — |
| The pin moved to `748a236` or later: the three restore-mark sentences of Techo PR #38 (M1r2's questions 3, 4 and 7) and the normalise route. **Moved 2026-12-06** | citations re-checked and the host checks rerun; the named spec for "if two reads of one sync differ, start the sync again" is M1r4's | — |
| A `closed` argument on `done` and `wontdo` (issue 31) | sends the offline time (decision 6) | — |
| A pure normalise route for tags (issue 33). **In the guide on Techo `main` at `9066a81`, 2026-12-05** ("Ask what a tag would be stored as", `POST /v1/tags/normalise`); contract at the pin since 2026-12-06 | M4a's preview asks the server | — |
| The six guide items of Techo PR #35 (the questions of 0e, 0f and 0k) | relies on each once it is contract | — |

Items 44, 45.

## Decided against

The owner approved both on 2026-12-03, and the three moves marked
"Moved from" above.

- **0c's three unmodelled cases stay assumptions:** a server downgrade,
  validation that tightens, an intermediary that duplicates a PUT to a
  server without the request ID. The guide promises none. Without the
  echo no refusal or `412` is final, so each ends in a review, not a loss;
  modelling them grows every exploration. Item 33.
- **A modified buffer still defers every node in its file** (the second
  half of the review's D10; [sync.md](sync.md#incoming-changes)). Writing
  into a buffer with unsaved edits risks the person's text, and M2b's
  merge makes the reconcile after the save cheap.

## Done since the review

- Item 42: both server probes and `make check-e2e` passed on the host
  after slices 0i and 0k (the coordinator's run, reported at 0l).

## The carried-forward list, placed

The 0l review's items, by number. Items 1 to 3 were 0l's own and are done.

| Item | What | Slice |
|---|---|---|
| 4 | The Emacs 30.1 and SQLite floors checked | M1a |
| 5 | Revoke or name an unstored key; logout, `techo-sync-keys`, rotate | M1b |
| 6 | Key and store bound to the host; the account checked at login | M1b |
| 7 | Plain `http:` refused | M1b |
| 8 | Blocked writes as reviews; leftover temporary files removed | M1c |
| 9 | Local pre-checks | M3a |
| 10 | A transaction per step; a page and its cursor in one commit | M1a |
| 11 | The create's resend cap in the model | M1d |
| 12 | The archive scan and hook; the scan test changed | M3e |
| 13 | `org-id` registration; the `TECHO_ID` lookup | M4b |
| 14 | The guarded metadata write | M4a |
| 15 | `C-c C-q` and the tag editor; `techo-move`, `techo-status`, `techo-tags-view`, marks | M4a, M4c |
| 16 | The prose merge's undo record; Myers' diff | M2b |
| 17 | Re-key and keep-local, modelled first | M3e (moved from M2) |
| 18 | The local trash file (F8, H2) | M2d |
| 19 | A trashed folder above a node | M3b |
| 20 | The three-state scan checked; the cutoff measured | Closed by argument: replay only ([P4](#the-owners-decisions-for-m5-2027-01-01)); its real figures owed at M5 A7 |
| 21 | A Task's `closed` at create | M3c |
| 22 | J10 | M1c (moved from M5) |
| 23 | J11; the scan budget's margin | M5 G1 (pieces that stop by time); A4 (the scan's), B1 (the pass's); measured at C3 |
| 24 | Promotion's buffer checks | M3c |
| 25 | Start-up recovery; the heartbeat's shell side; conflict copies | M1c; [after 0.1.0](#after-010) (P2) |
| 26 | The login-wait file; the first scan of a tree, capture files, network file systems | M1b; M5 A2 to A4 (the scan, capture files), A1 and A3 (network file systems) |
| 27 | The missing-nodes list, `techo-restore-local-copy` | M2d |
| 28 | A resolution UI per review reason | M4c (`prose` in M2b) |
| 29 | Coalescing | M3a |
| 30 | Props in the models | M3a |
| 31 | The Org questions left undecided | M3c |
| 32 | The bulk command's unmodelled bounds | M4a |
| 33 | 0c's unmodelled cases | [Decided against](#decided-against) |
| 34 | The incoming core ported | M2a |
| 35 | Tag-aware apply out of the historical models | M2a |
| 36 | 0k's decisions to revisit | M1b (Bearer); M2a (one stop); M2c (open buffer); M3b (enrol); M4a (preview) |
| 37 | The poll scheduler, live buffers; work off the main thread | M2c; M5 G4 and G5 (every record read), C1 (drawings); a large Note's save stays (P22); the directory sync [after 0.1.0](#after-010), if measured slow (P23) |
| 38 | Model specs for the two changes the models miss | M1d |
| 39 | Named traces for the two unreached mutants | M1d |
| 40 | The shell's facts and values held to the models | M1d |
| 41 | A third blind mutant set | M1d |
| 42 | Both server probes rerun after 0i | [Done](#done-since-the-review) |
| 43 | An Emacs 30.1 run; `make check-guix`; CI | M1d |
| 44 | The pin move | [Blocked on the server](#blocked-on-the-server) |
| 45 | The restore mark; issues 31 and 33; the guide items | [Blocked on the server](#blocked-on-the-server) |
