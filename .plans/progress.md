# Progress ledger

Where Techo.el stands. Read it with the [plan map](README.md) before starting
slice work. When a slice merges, update **Now** and **Next**, and add a
close-out under **Close-outs**, newest first.

## Now

- **M0 is closed** (slice 0l, 2026-12-03); the owner accepted the
  re-cut, [milestones.md](milestones.md), the same day. Every review
  gap is Closed or names the milestone slice that owns what is left
  ([m0.md's coverage](m0.md#coverage)). The twelve open M0 PRs were
  squash-merged on 2026-12-03.
- **One Note goes round trip** (slices 0j and 0k): `techo-machine.el`
  holds the create, upload and queue machines as generated tables; the
  shell (`techo-sync.el`, `techo-http.el`, `techo-note.el`,
  `techo-store.el`) runs one Note against a disposable Techo server at the
  pin, through the real feed (`make check-e2e`, host;
  [one-note.md](one-note.md)).
- **The records are in SQLite** (M1a, [store.md](store.md)): one
  transaction per event, a request sent only after the commit that
  records it, and a restart that takes each request that was out as
  a timeout. The round trip survives a kill after every commit
  (`make check-e2e-kills`, host).
  Where the shell differs from an owner decision is listed in
  [one-note.md](one-note.md#production-differs).
- **M1 to M4 are built** ([milestones.md](milestones.md)). What is left
  is M5, planned 2027-01-01
  ([its groups](milestones.md#m5-bootstrap-and-readiness)): G groundwork,
  A bootstrap, B outside changes, C responsiveness, D release. Group G
  is done (G1 to G5, 2027-01-01). In group A, A1 (the tree and its locks),
  A2 (the scan, which nothing in the shell calls yet) and A3 (the tree in
  the shell) are done, 2027-01-01. Next: A4, text already here. The design,
  models and
  prototypes are under `.plans/`, indexed by the [plan map](README.md) with
  their bounds.
- **The contracts M0 decided:** one operation queue
  ([operations.md](operations.md)); the Org contract
  ([body-contract.md](body-contract.md)); identity and ownership
  ([identity.md](identity.md)); tags ([tags.md](tags.md)); incoming
  ([incoming.md](incoming.md)); the local boundary
  ([local-boundary.md](local-boundary.md)); the create and upload machines
  on the server's request ID ([note-create.md](note-create.md),
  [note-upload.md](note-upload.md)).
- **The server pin was `d05caf1`** from 2026-12-19; it was `99c8f03` from 2026-12-26 and is `4e3b902`
  since 2026-12-27 ([server_pin.py](server_pin.py)). At `d05caf1`: Techo
  `main` after its slice 13, the OpenAPI description, and its guide
  PRs #42 to #56 (moved from `3a37dba` on 2026-12-19). Both server
  probes, `make check-e2e`, its two shorter kill trips and its
  breakages without the merge trip's pass there, on the host,
  2026-12-19.
- **The models and the tables hold the restore mark** (M1r2,
  [restore-mark.md](restore-mark.md)): a mark kept with every base, a
  sync whose own read gives the mark, nothing settled or sent while it
  is due, the hold, the lookup and the re-send on the node as it was. A
  fourth generated table, `techo-machine-sync`, is shared by the three
  machines. A row takes only combinations of facts a model met, closed
  over the facts of its event (M1r3; M1r2's closure let a late answer
  through); any other stops the Note with
  `techo-machine-no-transition`.
- **The shell reads and sends the mark** (M1r3): `Techo-Mark` on every
  answer and every write, the sync table, the hold, the read and the
  lookup after a `412` `restored`. `make check-e2e` restores the server
  three times with `techo restore`. Three ends stop where they should
  recover; each needs the models (M1r4, proposed).
- **The mutation runs are measured, not paired** (0b): every mutant
  against its whole suite. Blind sets still found survivors when written,
  so the suites are stronger, not finished.
- **The server's guide is the only contract** (the owner's rule,
  2026-12-01): `docs/api.md` in the Techo repository. What the source, the
  tests or the traces show is "what this build does". A slice's contract
  questions go to the owner as one list.
- **The build:** a Makefile and a pinned Guix container (Emacs 30.2, its
  bundled Org 9.7.11, SQLite 3.39.3, Python 3.12); `make check-guix`.
  CI runs the specs and the lint on Emacs 30.1 (M1d5), and the specs
  on 30.2 and 31.1, where 31.1 may fail without failing the run (M5g3).

## Next

- **M5 A4, text already here** ([milestones.md](milestones.md#m5a-bootstrap)):
  the first scan, in pieces, and attach for file nodes. Then A5 to A7, in
  line: all of them edit `techo-sync.el`.
- **The re-cut is accepted** (2026-12-03): [milestones.md](milestones.md),
  with its two "decided against" items and the incoming port moved from
  M1 to M2a.
- **M1's exit ran, 2026-12-13:** `make check-all` whole (with the
  server at `b5dedaf`), then the host's end-to-end checks at the pin,
  and the mutation records
  ([milestones.md](milestones.md#m1d-models-and-evidence)). M1d is
  done: M1d1, M1d2, M1d3a, M1d3b, M1d3b2, M1d3c, M1d4, M1d5 and M1d6.
- **M2a1 is done:** M2a1a (2026-12-14), a Note the feed cannot bring
  up to date holds only itself; M2a1b (2026-12-15), the page checks,
  heads and purges held to the feed model's named specs.
- **M2a is done:** M2a2 (2026-12-15), the feed starts again on a
  `410` and after a restore.
- **M2b's five slices are built**
  ([milestones.md](milestones.md)): M2b1 (2026-12-15), an open,
  unmodified buffer takes the server's version; M2b2 (2026-12-16),
  `techo-sync-resolve`, the way out of every review; M2b3
  (2026-12-16), Decide and the line merge after a final `412`.
  M2b4 (2026-12-16), undoing a merge; M2b5 (2026-12-16), the
  give-up rule's lookups after a `412`, and a hold not as it was.
  M2b's exit, `make check-all`, passed on 2026-12-16.
- **M2c is done,** in three slices
  ([milestones.md](milestones.md#m2c-live-buffers-and-the-poll)):
  M2c1 (2026-12-17), 0i's live-buffer twins, and recovery reads
  the buffers; M2c2 (2026-12-17), the client backs off as a
  whole; M2c3 (2026-12-17), the poll runs by itself. **M2c is
  built.**
- **M2d is built,** in two slices
  ([milestones.md](milestones.md#m2d-local-removal-and-remote-trash-for-notes)):
  M2d1 (2026-12-17), the local trash; M2d2 (2026-12-18), the
  missing list and `techo-restore-local-copy`.
- **M2 is done** (2026-12-18): its exit passed, the close-out
  below.
- **M3a is done,** in four slices
  ([milestones.md](milestones.md#m3a-the-queue-in-production), with
  the owner's nine decisions): M3a1 (2026-12-18), the pre-checks
  and a Note's `at`; M3a2 (2026-12-18), the queue core, part I.
  M3a3 (2026-12-18), the queue core, part II; M3a4 (2026-12-19),
  Notes on the queue, through a seam. **M3a is done** (2026-12-19):
  its exit passed, the last run of `make check-all`
  ([close-out](#the-gates-are-cut-to-an-hour-2026-12-19)).
- **Then M3b,** in five slices, the owner's decisions in
  [milestones.md](milestones.md#m3b-folders-parents-and-moves).
  M3b1 (2026-12-19) gave the queue table the rows it lacked and
  reads a landed write back. M3b2 (2026-12-19): Projects and
  Journals as files, top level only. M3b3a (2026-12-19): parents
  at create; B1 goes round trip. M3b3b (2026-12-19): parents from
  the server. M3b4a (2026-12-19): a Note's move, its plain
  answers. M3b4b (2026-12-20): a move's `412`, and both devices
  moving. M3b5 (2026-12-20): trashed folders shown. **M3b's exit
  passed on 2026-12-20.** M3c, Tasks and promotion: planned and
  decided on 2026-12-20, eleven slices. M3c1 (2026-12-20):
  local-only text kept in place. M3c2 (2026-12-20): a Task
  heading in Org, pure. M3c3 (2026-12-20): the node seam.
  M3c4 (2026-12-20): Task files. M3c5 (2026-12-21): writes into
  a heading. M3c6 (2026-12-21): Task commands. M3c7
  (2026-12-21): a command's `412` and the review `status`.
  M3c8a (2026-12-21): promotion, pure. M3c8b (2026-12-21):
  promotion in the shell. M3c8c (2026-12-21): a Task made
  elsewhere arrives in the capture file. M3c8d (2026-12-21):
  Myers' diff for the anchors. **M3c's exit passed on
  2026-12-21** (M3c9). M3c8e (2026-12-21): the anchors' worst
  write halved. The canary ran on 2026-12-21. M3d is planned and
  decided (2026-12-22,
  [milestones.md](milestones.md#m3d-contacts-bodies-that-are-not-org-links)).
  M3d0 (2026-12-22): the contract re-cut. The server pin was
  `99b1b40` from 2026-12-22. M3d1 (2026-12-22): a body that is
  not Org, pure. M3d2 (2026-12-22): the same in the shell.
  M3d3 (2026-12-23): edges, pure. M3d4 (2026-12-23): link steps
  in the shell. M3d5 (2026-12-23): edges from the feed and the
  replay. M3d6 (2026-12-23): `techo-links`. M3d7 (2026-12-23):
  Contact, pure. M3d8 (2026-12-23): Contact files in the shell.
  M3d8b (2026-12-23): Contacts made elsewhere arrive. **M3d's
  exit passed on 2026-12-23** (M3d9); the canary ran with it.
  The server pin was `4891289` from 2026-12-23. M3e is planned
  and decided (the owner, 2026-12-23;
  [milestones.md](milestones.md#m3e-lifecycle-archive-purge-and-re-key)).
  M3e0 (2026-12-24): the model and the contract. M3e1
  (2026-12-24): re-key and keep-local, pure. M3e2 (2026-12-24):
  the same in the shell. M3e3 (2026-12-24): the lifecycle steps,
  pure. M3e4 (2026-12-24): trash, untrash and purge in the
  shell. A server address with a path (2026-12-24), a small
  slice the owner asked for. M3e5 (2026-12-25): a folder's
  purge in the shell. The server pin was `913a884` from
  2026-12-25. M3e6 (2026-12-25): archive, pure. M3e7 (2026-12-26): archive
  in the shell. The server pin was `99c8f03` from 2026-12-26. M3e8a
  (2026-12-26): the small lifecycle rules. M3e8b
  (2026-12-26): the keys phase in the round trip. M3e9
  (2026-12-26): a Task fetched again. M3e9b (2026-12-26): four
  round-trip steps the exit's table wanted. **M3e's exit, and
  M3's, passed on 2026-12-26** (M3e10). The gate finds the
  frozen mutants' sites since 2026-12-27. M4 began on
  2026-12-27 with M4a's plan, decided by the owner. M4a1
  (2026-12-27): the tag core, and the merge by name. M4a2
  (2026-12-27): the metadata write, and the `tags` kill trip.
  The server pin is `4e3b902` since 2026-12-27. M4a2b
  (2026-12-27): the give-up rule from rest. M4a2c (2026-12-27):
  what waits once the feed starts again. M4a3 (2026-12-28): a
  refused word. M4a4 (2026-12-28): asking the server.
  M4a5 (2026-12-28): the editor and `C-c C-q`. M4a6
  (2026-12-28): the bulk command, pure. M4a7 (2026-12-28): the bulk
  command in the shell. M4a8 (2026-12-28): the rewrite and the
  record's end. M4a9 (2026-12-28): M4a's exit. M4a10 (2026-12-28): a
  node deleted for good is no carrier. **M4a is done.** M4b1 (2026-12-29): the
  pair, pure. M4b2 (2026-12-29): enrolment in the shell. M4b2b
  (2026-12-29): a held original away is not gone. M4b3
  (2026-12-29): links. M4b4 (2026-12-29): the ways out. M4b5
  (2026-12-29): promotion. M4b6 (2026-12-29): M4b's exit. M4b7
  (2026-12-30): the first login on a new machine, and the owner's hand
  check (B4), done. **M4b is done.** M4c0 (2026-12-30): a test
  that failed under load. M4c1 (2026-12-31): the review shown, the
  replaced text kept. M4c2 (2026-12-31): a move by command.
  M4c3 (2026-12-31): the status list and the tags view.
  M4c4 (2026-12-31): the marks. M4c5 (2026-12-31): M4c's exit.
  **M4c is done, and M4 with it.** M5's
  group G, slices G1 to G5 (2027-01-01), is done. **Next:** group A,
  bootstrap: slices A1, the tree, and A2, the scan, which can run side
  by side.
- **M2b's and M2c's guide gaps are the guide's text at the pin**
  (2026-12-17, the close-out below). **For the owner:** after a
  `412` the client still reads a head at or below the revision
  sent again, up to its budget; the guide now says that head means
  a restore, so those reads cannot help. And the client caps a
  `503`'s `Retry-After` at 900 s where the guide gives no ceiling.
- **The mutation records are whole again** (2026-12-18, M2's
  exit). A slice's quick run writes quick records over them; the
  next exit runs them whole.
- **For the owner:** the host's kill sweep takes 36 minutes and
  its breakages 34, most of it the merge trip's real restore. A
  slice could run the two shorter trips, and the merge trip at a
  stack's merge and an exit.
- **For the owner, from M2b3:** a Note that missed a restore has no way
  out but forget and enrol; a head whose content type differs from
  the base's is not decided; a proxy answering `412` falsely while
  revisions rise is not capped.
- **Guide gaps, for the owner** (M2b; the client is safe without
  them): "After a `412` `precondition_failed`, a read of the node
  shows a revision past the one you expected." "`GET /v1/nodes/{id}`
  answers the whole node, `body` included."
- **Renamed 2026-12-16 to "the give-up rule",** the guide's "Giving a request
  up" (the guide has no such number). The table fact `rule-9-due`, the mutant
  names and the close-outs below keep the old name.
- **A slice no longer pays a whole shell run for its record**
  (2026-12-16): `make check-slice` writes each suite's record with
  its quick run. Between whole runs the records in the tree are
  quick records, and say so.
- **The server's guide moved** (its `main`, `dc55c72`): seven of the
  gaps below are now its text, and the 48-character cursor's `410`
  is no longer in it. The pin moved past it, to `c2e63f0`, on
  2026-12-16.
- **For the owner:** a Note gone at its read after a start again
  still sends a waiting edit from its old base: refused, held, then
  dead. No harm, one pointless request.
- **Rule 7's machinery is out** (2026-12-14): no probe, no flag, no
  "uncovered" request, no write without a mark.
- **For the owner:** a read's `404` marks a Note gone until an item
  shows its node alive; the feed model clears such a mark once the
  feed is caught up. A proxy's false `404` so keeps a Note gone with
  nothing to lift it (the re-cut of 2026-12-13; M2d shows gone
  Notes).
- **Guide gaps, for the owner** (the client is safe without them):
  "An item's `node` always carries `snapshot`, a revision from 1 to
  its `revision`." "An item's `node.revision` is its `revision` or
  later." "A page is empty only when your `after` is at
  `latest.seq`." Also: the client takes a cursor of up to 65,536
  bytes where the guide says at most 255 characters.
- **At `aab486a` (2026-12-15) the guide gained four things.**
  The client already does two of its four new things: no write while a
  read shows no mark, and a lookup's other `404` settles nothing. The
  unsent edit read first is M2b's, below. A body's `id:` link is for
  the slice that writes links in bodies: Org follows an `id:` link to
  a file it has not opened only if `org-id-locations` knows the file,
  so that slice registers each Note's file and tests the link. Promotion
  (M3c8b) shipped without it; M4b3 built it, for every node.
- **M3d is re-cut** (the owner, 2026-12-16;
  [milestones.md](milestones.md#m3d-contacts-bodies-that-are-not-org-links)):
  the guide forbids making `mentions` from a body's `id:` links, so
  a body's links stay in the body and send nothing, backlinks for
  them are worked out from the bodies held, and a `mentions` link
  is made only on purpose, from a property. The body contract is
  re-cut when M3d starts.
- **For M2b:** an edit not yet sent when a restore is learnt is sent
  once with the old mark and refused; the guide says to hold it back and
  read first ([restore-mark.md](restore-mark.md#open-for-the-owner)).
- **For M3a** (moved from M2c by the owner, 2026-12-17): while a sync is due a lost answer is set aside with the
  real ones, so "may have landed" is not noted; the same request ID goes
  again, which is safe. The models take the loss at once.
- **For the owner:** a `413` that comes without the request-ID echo (a
  proxy's limit under Techo's) stops the Note, and only forgetting and
  enrolling it again sends a smaller one
  ([one-note.md](one-note.md#the-stops)).
- **For the owner:** a save that only reorders a Note's tags still
  stops the Note in two rare places
  ([one-note.md](one-note.md#waiting)); M1d6 closed the others.
- **For the owner:** after a second restore and a resume the shell
  forgets a landed ID it had given up on
  ([machines.md](machines.md)); rare, and no second node.
- **Done in M2c2** (asked by the owner, 2026-12-13): when the server answers 5xx
  the client should back off exponentially or break the circuit. Before,
  one Note's write waits twice as long before each resend
  (`techo-sync-backoff`) and stops after its budget
  (`techo-sync-attempt-budget`); nothing holds back the client's other
  Notes and its feed reads while the server is failing. The guide at
  the pin says a `503` has `Retry-After`. M2c's poll carries it
  ([milestones.md](milestones.md)).
- **What a slice runs** (the owner, 2026-12-10 and 2026-12-15):
  `make check-slice`, the specs, the lint, the quick mutation run of
  the suites the slice touched and the records check, then the host's
  end-to-end checks. The quick run gives each mutant the tests its
  record names first, and the whole suite to a new mutant or one those
  tests no longer fail; it rewrites the suite's record as a quick
  record. Since 2026-12-19 that is the gate
  ([README.md](README.md#what-gates-a-merge)): no whole run of a
  production suite gates a merge, and `make check-canary` is no
  gate. The records check, with its models,
  reuses an exploration's kept output unless that model's own sources
  changed (its file and the files it names; M1d3a): a slice that edits
  the mutants, the records check or the trace export runs none again
  (about 45 minutes for the seven).
- **Decided by the owner, 2026-12-09:** `DATA/account` names the scope
  until M5a; the tree lock, `.techo-account`, `techo-adopt` and the
  overlap check go to M5a; the Bearer registration stays global; M1b3b
  is plain shell code, checked well.
- **For M2b:** the shell's `techo-sync--given-up` on `restore-learned`
  does not put a found given-up ID back to be asked again, as the
  models do since M1r4. It cannot matter until the shell reads a
  landed write's revision back.
- **Decisions:** all made. M0's ten, F1 to F10, G1 to G5, H1 to H4, I1 to
  I14 and J1 to J12, each as recommended; the transport, url.el; incoming
  left out of 0j; an edit sends Org's form; a failed directory sync agreed
  at once until M1c. The guide questions of 0e, 0f and 0k are contract
  at the pin since M1r1 (the guide's `76314ad`).

## Open

- The first records were made on a macOS machine with SQLite 3.54.1, Python
  3.15.2 and Unicode 17.0.0; the container has 3.39.3, 3.12.12 and 15.0.0.
  Both sets of figures are now recorded. The normalization probe's wider
  first corpus is not reproducible here.
- The tag suite still runs mutants of the two historical models
  (`check-incoming.py`, `check-bootstrap.py`). Its record says so. They
  hold the tag-aware apply and acknowledgment rules the tag specs and the
  incoming-write prototype use; M2a moves those rules into the current
  core ([milestones.md](milestones.md#m2a-the-incoming-core)).

## Close-outs

A count of tests or mutants in a close-out before 2026-12-19 is not
that day's: a records rule, now gone, rewrote each to the figure
current when a later slice merged.

### M5 slice A3: the tree in the shell (2027-01-01)

- **Built:** a session holds the scope lock and the tree's lock. The rules
  are in [identity.md](identity.md#the-tree-in-the-shell-m5-a3).
- **Before anything is sent or opened,** the shell judges:
  - the data directory and the tree as a pair;
  - the two accounts (P14);
  - the network (P12): a data directory on a network file system is refused,
    the tree on one is asked about once.
- **The order at an open:** the scope lock; the store; the tree lock; the
  hard-link trial; the directory judged again under its lock;
  `DATA/account`; the marker. The store opens before the tree lock because
  it records its directory, and so tells that one from a new one.
  `DATA/account` is written at a first login only.
- **A refused lock** is tried three more times, 20 to 80 ms apart: 0.24 s a
  lock and 0.48 s an open at most.
- **Both locks are checked at each event.** Every end of a session goes
  through `techo-sync--let-go`: the store, the tree lock, the scope lock,
  each also when the one before it fails. A logout, a dead key and a changed
  server address keep the session and both locks.
- **The questions.** Only a login a person runs, or `techo-adopt`, asks. A
  start never does: it stops short and says what to do.

  | Found | Asked | When, at a login |
  |---|---|---|
  | The tree is on a network file system | "Use it?" | before the password |
  | `DATA/account` names an account and the tree is not there | "is not there… Make a new one?" | before the password |
  | The store records the tree, and it is empty with no marker | "was this account's… Start it anew?" | once the store is open: before the password, but after the server's answer when `DATA/account` is lost |
  | The tree holds files and no marker | "holds files and names no account. Make it this account's?" | before the password |

  - Answers are kept in `DATA/tree-answers`, by kind and the directory's
    true name. A quit keeps nothing. Every no is kept.
  - After a no, `techo-adopt` asks again. With no account here yet, a
    person's login does.
  - Two yeses are not kept: to a tree that is missing or empty, and to files
    when there is no account here yet.
- **`techo-adopt`** takes `techo-directory` as this account's, in place of
  the one the store records.
  - It refuses with a session open, with no account here, for another
    account's marker or an invalid one, and while a record's file or an
    enrolled one is inside the old tree (it names up to five).
  - It sends nothing, changes no file of the person's, and leaves no session
    open.
- **`techo-repair-marker`** renames an invalid marker to
  `.techo-account.invalid-DATE-…`, under the tree lock, and reads it again
  first. It never replaces a valid marker, and refuses with a session open.
- **Leftovers:** the sweep after an open now walks the tree too, under its
  lock.
  - Each folder is judged at its turn: no link is followed out, no dot
    folder is entered, nor one that holds a `.techo-account` or
    `.techo-lock`.
  - Only `.techo-write-` plus exactly six letters or digits is removed,
    there and beside each enrolled file.
- **What an install from before sees:**
  - A start opens nothing. It says that the directory is not there, that no
    save is kept for sending until this is settled, and that
    `M-x techo-sync-login` asks.
  - The login asks one question, and a yes makes the directory. Files
    enrolled anywhere go on syncing.
  - Edits saved before that login are found and named, not sent: saving
    again sends them (the reviewer ran it: 0 requests, then one).
  - **So P24's promise, that a save after the start is kept and sent, does
    not hold for such an install until that first login.**
- **Tests:** 40 new specs, 23, then 13 in the fix round and 4 after the
  re-check, one with two real
  Emacs processes. 17 new shell mutants, 5 and then 12, each killed alone.
  Seven older mutants re-pointed, four of the shell's and three of the
  store's. The suite: 2,895 tests; the shell's mutants, 2,023.
- **Said plainly:**
  - all 23 first-round specs were seen failing on the old code, some only
    because a function did not exist;
  - written after their code: half of one spec (the marker that arrives
    while the login waits) and one case of an older spec;
  - in the fix round two specs guard code that already existed, and were
    seen failing by breaking it.
- **The review:** one Opus reader, read-only, on a plain copy; one fix round;
  one re-check. It found no way to lose, overwrite or double-send text, and
  nothing sent to the wrong account by this slice alone.
- **Found, by running, and all fixed in the round:**
  1. a tree of account A's files with a torn or missing marker was bound to
     account B with no question, when `DATA/account` did not exist. **A gap
     in the coordinator's brief:** its list of questions named only a bound
     data directory;
  2. a no to the network question at a first login could not be undone: the
     two commands named each other;
  3. the empty mount point of a disk that is away was bound silently, though
     the store recorded the tree, and a poll then called its files gone.
     identity.md and A1 said the two cannot be told apart: true of the
     marker alone;
  4. after `techo-adopt` the session went on syncing files in the old tree
     without that tree's lock;
  5. the start's message did not say that saves were not kept;
  6. a marker that arrived in the last gap of a first login left
     `DATA/account` naming the wrong account;
  7. the sweep could follow a folder turned into a link, and entered a
     nested tree; an error early in a close left both locks held.
- **Held:**
  - two Emacs on one tree, by either name, with one or two data directories;
  - 12 pairs started together: exactly one opened each time;
  - a lock lost mid-session stops the next save before anything is written
    or sent.
- **The re-check:** all seven findings cured, by the reviewer's own
  probes run again; no new way found to lose, overwrite, double or
  misdirect text. The store open before the tree lock held: two Emacs
  with two data directories each open only their own store before one
  is refused, and 12 pairs started together gave one session each
  time. Four things it found were fixed after it, with no further
  review, each held by a spec seen failing first: (A) the fix round's
  sweep never ended where a link in the tree points to the tree itself
  (12,559 folders in 6 s and going on): only the first folder may be
  the tree, every other must be its own true name, and none is entered
  twice; (B) a start run while a login's question was up could ask it:
  leave to ask is an argument now, not a binding a timer can see; (C) a
  quit at a question asked after the login is answered left the new key
  alive: it is revoked as at a no; (D) a login read `DATA/account`
  before it refused a remote data directory. Left: a quit while the
  login waits to hear whose the new key is, or during the revoke
  itself, still leaves that key alive (older than this slice).
- **Limits:**
  - a marker that changes mid-session is not noticed (A4 reads it again
    before a scan);
  - a renamed tree with synced files in it: `techo-adopt` refuses until it is
    put back, until A4 and A5 can move files;
  - an existing empty directory the store does not record is taken without a
    question;
  - the carried limit on leftovers is narrowed, not closed: a person's own
    file is still removed when its name fits, `.techo-write-backup` for one;
  - on a first login, a file system without hard links is found only after
    the key is made (then revoked);
  - a sync tool that replaces `.techo-lock` by a rename ends the session;
  - the wait for a lock uses `sleep-for`;
  - with `techo-data-directory` nil there is no tree.
- **Not run:** macOS, a real network file system or removable disk (the
  types are stubbed).
- **Agents:** the builder, Opus (about 270k tokens in all, 69 minutes and a
  fix round of 47); the reviewer, Opus (about 230k, 9 minutes, before its
  re-check).
- **The gate:** `make check-slice` 4695 s (2,895 tests; shell 2023
  mutants, 2019 killed, the four known equivalents; store 80 of 80;
  queue 428 of 429; tree 20 of 20; scan 36 of 36); the round trip
  178 s, 986 checks; the 0k and trash kill trips at one point in three
  674 s (47 and 54 points); the tags trip 128 s (23 points);
  `check-login-host` 38 of 38. 95 minutes in all: over the hour. The
  shell's quick mutation run took 4001 s, not the 1735 s of the gate
  before: 26 mutants met the whole suite, not 8, as each new mutant
  does until the record names its tests. The record names them now.

### M5 slice A2: the scan, pure (2027-01-01)

- **Built, and nothing calls it yet:** `techo-scan.el`. The rules are in
  [local-boundary.md](local-boundary.md#the-scan-in-production-m5-a2) and
  [org-format.md](org-format.md#local-files).
- **The listing:**
  - `NAME.org`, `NAME.org_archive` and `NAME.org_trash` are read: a
    trashed Note's ID is in its `_trash` file;
  - folders and links to folders are entered: no dot directory, each
    directory once by identity, 32 deep;
  - a link to a file is read, outside the tree too;
  - every skip keeps its reason; an enrolled file is never skipped by
    name.
- **The places of IDs** are production's own drawer reading
  (`techo-note-drawer-ids`). A line that begins as an `ID` or `TECHO_ID`
  property and holds a node ID that reading does not take is a `line`
  place. A file that is not text is searched as bytes. One with NUL bytes
  holds everything, by name.
- **The result is a fold:** a piece for each file, joined (associative;
  nil is empty). `techo-scan-verdict` says of an ID:

  | Verdict | Means |
  |---|---|
  | nil | nowhere here: free to download |
  | `place` | in one place |
  | `twice` | in more than one |
  | `unread` | in a file that cannot be read, or may be |
  | `line` | only on an ID line no drawer reading takes |
  | `skipped` | no place here, but in the bytes of a file the listing skipped: another extension, a conflict copy, a backup |
  | `pending` | no place here, and such files are not searched yet |

  Skipped files are searched up to 4 MiB. Larger ones are named in
  `:unsearched`, dead links in `:dangling`.
- **The name chooser** (P9): the title made safe; then with the last 8
  characters of the ID; then with the whole ID; then the kind with the ID;
  else nil, and the node waits and gets a row.
  - A name is taken by six conditions: m5a.md's five, and a backup.
  - `techo-scan-name-taken-now` asks all six. `techo-scan-name-claim`
    keeps two nodes of one batch apart.
  - `techo-scan-no-file-reason` names why an Org file cannot hold a node.
  - `techo-scan-file-name` owns the join of a directory and a name: a
    folder named `~` is not home.
- **Tests:** 49 specs; its own mutation suite, `check-scan-mutations.py`,
  36 mutants, all killed.
- **Found wrong in the brief or the plan:**
  - Markdown Notes are `.org` files with a source block, so there is no
    `.md` name;
  - auto-save and lock files can be kept in another place;
  - a device's name to Windows with a dot after it (`con.notes`) is not
    rescued by the ID's end: the kind names the file. `con` alone is.
- **Said plainly:** the designer wrote the six stub bodies itself, as a
  reference fill, and the coordinator applied it: no filler ran for A2. A
  Sonnet agent filled A1's four stubs. Both designers wrote built code
  before its specs, then proved each spec by a mutant or a breakage by
  hand.
- **The review, of A1 and A2 as one change:** one Opus reader, read-only,
  on a plain copy; one fix round; one re-check. It found nothing that sends
  text twice, replaces a marker or mixes two accounts.
- **Found, all by running, and all fixed in the round:**
  1. an old backup `shopping.org~`, the person's only copy, was replaced by
     downloaded text at the first save after the chooser picked
     `shopping.org`. **A flaw in the coordinator's brief and in m5a.md:**
     their five conditions left backups out;
  2. a node behind a linked folder, or behind a link not looked behind, was
     called free;
  3. so was a node whose file has another extension, or is only a conflict
     copy or a backup;
  4. so was an ID on a damaged property line;
  5. the tree lock was lost while held, when the tree is reached through a
     link;
  6. `techo-tree-lock-held-p` said yes after the release;
  7. a network directory could look local: a mount hidden under a later
     one, and case on macOS;
  8. a record under another name of the directory did not take its name;
  9. smaller ones: the `~` folder; a missing tree read as unbound; a loop
     of links that signalled; one drawer that names a node twice.
- **Chosen by the coordinator, put to the owner:**
  - a dead link does not hold the download: it is reported;
  - a linked folder is scanned like a folder;
  - skipped files up to 4 MiB are searched for IDs.
- **Limits:**
  - a skipped file that only mentions nodes (an HTML export, an
    `org-roam.db`) holds each of them that has no place here, by that
    file's name;
  - a link to a very large folder is walked whole, in one call;
  - a quoted or commented ID line, and `#+PROPERTY: ID`, give no place;
  - a drawer with `ID` A and `TECHO_ID` B leaves A free;
  - a title of only a zero-width space gives an invisible name;
  - a `:files` entry that a caller forgets to read is not noticed.
- **Not run:** macOS, Windows; disk times.
- **The suite:** 2,855 tests. The shell's mutants are unchanged (2,006).
- **Agents:** A1's designer, Opus (about 284k tokens in all, 17 minutes and
  a fix round of 5); A1's filler, Sonnet (about 64k, under a minute); A2's
  designer, Opus (about 342k in all, 27 minutes and a fix round of 14); the
  reviewer, Opus (about 189k, 6.5 minutes, before its re-check).
- **The re-check:** findings 2 to 9 cured, by the reviewer's own probes
  run again; no new way found to overwrite text. Two things it found
  were fixed after it, with no further review, each held by a spec seen
  failing and a mutant: (a) a backup, auto-save or lock kept elsewhere
  was asked about under one name of the directory only, and with the
  tree reached through a link the person's only copy in the backup
  directory was replaced (run to the end): both names are asked now,
  and a path kept in a file's name is read back; (b) a folder below the
  root that holds a `.techo-account`, reachable since linked folders
  are entered, was taken as this tree's text: it is not entered, and is
  named in `:other-trees`. Left for A4 and A7: a UTF-16 file the
  listing skips is not searched; a skipped file that mentions a node
  holds it until the person says otherwise, so a way to download it
  anyway is owed; a linked folder of copies makes each node in it a
  double. Narrower than the six conditions read: an auto-save or lock
  is asked of the name itself, not of its `_trash` and `_archive`
  names; what is kept elsewhere is not compared in NFC.
- **The gate:** one gate for A1 and A2. `make check-slice` 2266 s (2,855
  tests; shell 2006 mutants, 2002 killed, the four known equivalents;
  store 80 of 80; queue 428 of 429; tree 20 of 20; scan 36 of 36); the
  round trip 179 s, 986 checks; the 0k and trash kill trips, one point
  in three, 648 s (one in two until now: the last gate took 61 minutes,
  and these slices change nothing the shell calls but the store's lock);
  the tags trip, one in two, 115 s; `check-login-host` 29 of 29. Every
  part exit 0; 54 minutes in all.

### M5 slice A1: the tree, pure and locks (2027-01-01)

- **Built, and nothing in `techo-sync.el` calls it yet:** `techo-tree.el`.
  The rules are in [identity.md](identity.md#the-tree-as-built-m5-a1).
- **`techo-directory`:** nil by default, and then `techo-tree-directory`
  answers `techo/` under `org-directory`. It makes nothing. The data
  directory and the tree are judged as a pair: `remote`, `in-tree`,
  `holds-tree`.
- **The marker `.techo-account`:** the account ID and a newline, 37 bytes,
  the same as `DATA/account`.
  - Bound once: a synced temporary file, then a hard link, which fails if
    the name is taken.
  - Anything else at the name is invalid, never absent: CRLF, more text, a
    directory, a device, a link to nothing, a read error.
  - A tree that does not exist is `no-tree`, not `no-marker`.
  - `techo-tree-judge-accounts` (P14) answers `first-login`, `login-as`,
    `bind-tree`, `open`, `no-tree` or a refusal.
- **The tree lock:** SQLite's EXCLUSIVE lock on an empty `.techo-lock`,
  taken by `BEGIN EXCLUSIVE`, then `ROLLBACK`.
  - Nothing is written. The lock is freed when the connection closes or
    Emacs dies. So a kill leaves an empty file that locks nothing, and
    there is no takeover code.
  - It is taken by the tree's name as given, so the guard covers that name
    and the true one.
  - In `techo-store.el`: a take with no token writes nothing; new are
    `techo-store-lock-acquire-unwritten` and `techo-store-lock-in-place-p`,
    which is nil once the lock is released or closed.
- **The mount table:** pure readers of Linux's `/proc/self/mountinfo` and
  of what macOS's `mount` prints.
  - The longest mount above a file counts. One hidden under a later mount
    is passed over (by parent IDs; Linux only). macOS's points are compared
    without case.
  - Network types are a named list. The verdicts (P12): allow, allow an
    unknown type and say so, refuse (the data directory), ask (the tree).
- **The hard-link trial** leaves nothing behind.
- **Tests:** 36 specs; its own mutation suite, `check-tree-mutations.py`,
  20 mutants, all killed.
- **Found wrong in the prototype:**
  - it set `journal_mode` after EXCLUSIVE mode, which keeps a SHARED lock,
    so two Emacs starting together refused each other far more often.
    Production sets it first, held by a spec
    ([trap](traps.md#setting-journal_mode-in-exclusive-mode-keeps-a-shared-lock));
  - it read a link to nothing as no marker.
- **A trap, reproduced by the coordinator:** [Emacs 30.2 reads only the
  first 16,384 bytes of a `/proc`
  file](traps.md#emacs-302-reads-only-the-first-16384-bytes-of-a-proc-file).
  The mount table is now read in parts, to its end.
- **Limits:**
  - the lock is freed unnoticed when its file is opened by another name (a
    hard link) or as a subprocess's input;
  - it covers this machine only;
  - two takes in one instant can both be refused for that moment (the
    reviewer: 3 of 15 pairs), so A3 tries again after a short random wait;
  - a `.techo-lock` that is a dangling link is locked at its target;
  - a mount hidden under another is not seen on macOS;
  - a tree that is an empty mount point looks new;
  - the list of network types is from memory.
- **Not run:** macOS; a real network, FUSE or exFAT mount.
- **The review, the re-check and the gate** are A2's, above: one review and
  one gate for the pair. So are the agents.

### M5 slice G5: opening a session (2027-01-01)

- **Built:** the open returns at once. It reads the enrolled list
  once, not once a record, and no file. `techo-sync--restarted`
  and `techo-sync--held-words-told` read only the awake records:
  both are in the frozen list, with the clauses `restart` and
  `held-word` in `techo-sync--wanted`.
- **One job after the open,** in pieces, no transaction across
  one: it checks each file, removes leftovers, fills Org's ID
  table and judges the marks. So G4's first sweep is at the
  open, not at the first poll (P21 settled); the first poll
  starts one only when the opening one did not end well. The
  timer's first poll waits for the checks; a person's own poll
  does not.
- **The rule: a file not yet checked takes no write from the
  server.**
  - `techo-sync--check-file` checks such a file there and then,
    with one read, even for a file of many Tasks, and refuses
    the write if the check fails.
  - It is asked before an intent commits
    (`techo-sync--judge-buffers`), at the write seam
    (`techo-sync--node-write`, `techo-sync--promote-write`) and
    before a move's intent.
  - "Checked" means looked at, and the person told. It does not
    mean unchanged: what stops an overwrite is still the
    comparison of bytes at the write.
  - A person's save in a file not yet checked is taken at once,
    and is its check.
- **Exempt from it:**
  - `techo-sync--keep-create`: it makes a new file, never over
    one;
  - a restore: it makes a file where there is none;
  - `techo-sync--recover-move`: a move changes no bytes, and is
    decided by what is at its two names;
  - the recovery of a write cut short: it judges the file
    itself, and is its check.
- **`techo-start`** (P24), for the init file: it opens the store
  and signs in with the stored key, never with a password.
  Nothing signals out of it. A save after the start and before
  the sign-in is kept, and sent after it (P26's first fix). It
  never waits for the server: the account, `latest` when there
  is no cursor, and the revoke of each key left are requests
  with handlers. A login or a logout ends a start under way.

  | Case | What the person is told | The store |
  |---|---|---|
  | No account file | Log in first, `M-x techo-sync-login` | not opened |
  | Another Emacs syncs the account | Quit it, then run the command again | not opened |
  | Emacs or SQLite under the floor | Why; nothing was sent | not opened |
  | No key stored | Saves are kept; `M-x techo-sync-login` sends them | open |
  | The key cannot be read | Saves are kept; `M-x techo-start` tries again | open |
  | Offline, or no usable answer | The same | open |
  | The server refuses the key | Log in with the password; that key is never sent again | open |

- **The floors** (P26's third fix): Emacs's and SQLite's are
  checked before any request of a login, and before a password
  is asked for.
- **Figures** (`make probe-responsiveness`: container, Emacs
  30.2, Notes of 2 KB at rest, store on disk; ms):

  | | Before | After |
  |---|---|---|
  | Restart, 2,000 Notes | 3,771 to 3,834 | 5.9 to 7.9 |
  | Restart, 200 Notes | 143 to 172 | 4.5 to 6.5 |
  | The longest later piece, 2,000 Notes | none | 37 to 46 |

  About 31 of that piece is one garbage collection. The 3.8 s
  was, for the most part, the enrolled list read once a record;
  then leftovers, 572; Org's ID table, 176; held words, 124.
  Only the status list is still over 50 ms (C1).
- **Tests:** 22 new specs, 16 and then 6 in the fix round; 2,770
  tests in the suite. One older spec is replaced: a quit during
  Org's table now waits for the piece.
- **Every spec runs the opening sweep at once,** by advice,
  unless it turns that off. The reviewer ran the suite with the
  sweep left undone: 2,010 of 2,027 pass, and the 17 that fail
  assert the sweep's own work.
- **Eight new mutants** (shell 2,006), each run alone and killed:
  `unchecked-file-written`, `seam-writes-an-unchecked-file`,
  `checks-ended-early-mark-every-file`,
  `save-before-the-sign-in-not-kept`, `login-under-a-floor`,
  `logout-leaves-a-start`, `unchecked-file-moved`,
  `unchecked-file-s-intent-commits`.
- **The round trip** gains the step `techo-e2e-start`: restart,
  start, save, sent once.
- **Said plainly:** in the first round the builder wrote most of
  the code before its specs, then watched each spec fail on the
  old code and under ten breakages.
- **Review:** one Opus reader, read-only, on a plain copy; one
  fix round; one re-check. It found no path that loses,
  overwrites or sends text twice. It ran:
  - a file changed while Emacs was closed, and polled before its
    check: kept, nothing sent, the person told;
  - the same, then saved on top: one request, against the agreed
    revision, with the outside text in it.
- **Fixed in the round:**
  - the new round-trip step judged "kept, not sent" after a wait
    in which the sign-in completes, and would have failed the
    gate on url.el. **A flaw in the coordinator's brief:** it
    asked for the step, not for a check that its wait helper
    suits the window;
  - a logout during a start was undone by the late answer;
  - after a restore killed inside its write, a poll before the
    checks was blocked as hard-linked, and the person told to
    remove Techo's own temporary file: a file's check now
    removes the leftovers beside it;
  - three of the four askers of `techo-sync--check-file` were
    held by no test: two now have a spec and a mutant, and the
    restore's call is gone;
  - a start could block Emacs for up to 40 s inside a timer, when
    the store held no cursor and the server went silent. Now it
    sends requests with handlers; for that the login's body
    moved into `techo-sync--login-now`, and
    `techo-sync--signed-in-1` was split;
  - a dropped start said nothing;
  - the comment in the code on what "checked" means.
- **The re-check:** all seven cured; nothing new that loses, overwrites
  or double-sends text, signs in the wrong account, or sends a key where
  it should not go. The password login is unchanged: 15 scripted logins
  on the old and the new file gave the same requests, keys, stored
  fields and log. A save, a poll, a second start, a logout, a login and
  a close were each tried at each of a start's three steps: a save goes
  once, after the last. The round-trip step was read, not run.
- **Limits:**
  - an Emacs started offline does not sign in by itself: saves
    are kept, and the person runs `M-x techo-start`. **Put to
    the owner;**
  - if the opening job fails midway, a later sweep finishes the
    file checks, and Org's table waits for the next session;
  - with `techo-data-directory` nil the store is in memory;
  - a slow file system cannot be interrupted during a piece.
- **Not run:** a real `.gpg` key file, a real init file, a real
  second Emacs holding the lock, macOS.
- **Agents:** the builder, Opus (about 275k tokens, 73 minutes,
  and a fix round of about 92k and 68 minutes); the reviewer,
  Opus (about 288k tokens, 12 minutes, before its re-check).
- **The gate:** `make check-slice` 2403 s (2,770 tests; shell 2006
  mutants, 2002 killed, the four known equivalents; store 80 of 80;
  queue 428 of 429); the round trip 180 s, 986 checks, with the new
  step for `techo-start`; the 0k and trash kill trips, one point in
  two, 977 s; the tags trip 115 s; `check-login-host` 29 of 29.
  `check-slice` stopped at its site check: the round trip's breakage
  `kills-cursor-replaced-at-login` still named the login as it was
  before this slice. It was re-pointed, as the store's mutant had
  been, and the three steps from there were run again alone: the
  sites, the frozen sites and the records. The other parts exit 0.
  61 minutes in all, a minute over, with another program's builds on
  the machine.

### M5 slice G4: nodes at rest are skipped (2027-01-01)

- **Built:** each record carries a mark, "surely at rest". The
  poll tick's and the pump's passes read only what is not at
  rest. A lookup by file asks the store. A Task file's save
  reads the file's records, those of the IDs in it, and those
  not at rest.
- **One way in:** `techo-sync--put-record` is the shell's only
  caller of `techo-store-put-record` (122 sites re-pointed; a
  frozen-site spec holds it). In one commit it writes the
  record, the mark, the file's name in NFC, and the agreed
  images.
- **The mark only skips.** The pure
  `techo-sync--surely-at-rest-p` judges it from a list of keys
  a record at rest may hold (`techo-sync--rest-keys`). Any
  other key that is set, one a later slice adds too, means
  "not at rest".
- **One list of wants:** `techo-sync--wanted` asks every pass's
  predicate. Four pass conditions became predicates of their
  own for it, their logic unchanged.
- **The sweep** judges every record, in pieces
  (`techo-pieces-start`), at a session's first poll and every
  tenth after. A mark found wrong is removed and logged. An
  awake record nothing wants is put again, so it gains its
  mark: this is how an upgraded store gets faster.
- **`techo-sync-busy-p` still reads every record,** on purpose:
  so the tests and the round trip judge the mark and do not
  trust it.
- **The causes,** listed before the code: what could make a
  node at rest wanted.
  - A record at rest holds no edit, step, wait or open link.
    So nothing outside it (the clock, a parent, a link's
    target, the restore mark) has anything in it to release.
  - Whatever changes the record is a put, and each put judges
    the mark again in the same write: a feed item, a command,
    a tag renamed, a restore.
  - A save finds its record by file or ID, mark or no mark.
  - No predicate reads a setting, a buffer or a file to find
    out whether a record is wanted.
  - Two causes make no put, and are the sweep's: a fault of
    the mark, and a newer Techo that wants more than the one
    that marked it.
- **Figures** (`make probe-responsiveness`: container, Emacs
  30.2, 2,000 Notes of 2 KB at rest, store on disk; ms):

  | | Before | After |
  |---|---|---|
  | Poll tick, to its request | 1,401 to 1,483 | 0.2 |
  | Answer to an empty page | 346 to 391 | 0.3 |
  | Pump, nothing due | 350 to 395 | 0.1 |
  | Save, nothing sent | 109 to 144 | 3.4 to 3.7 |
  | Save, and its request | 234 to 266 | 4.5 to 4.7 |
  | Status list's rows (C1) | 641 to 688 | 655 to 669 |
  | Marks of one Note | 12.0 to 12.4 | 12.3 to 12.7 |
  | Restart (G5) | 3,988 to 4,075 | 3,590 to 3,665 |
  | The sweep's longest piece | none | 30 to 43 |

  One garbage collection, 27 to 30 ms, takes that piece past
  its 15 ms. Taken before the fix round; a run on the final code agrees.
- **Tests:** 18 new specs; 2,748 tests in the suite.
- **The suite-wide check** (advice in `test/techo-sync-test.el`):
  every record put marked at rest, and every marked record each
  time a pass asks for the awake ones, is put to
  `techo-sync--wanted`. A fault fails the spec at its end. Seen
  failing: with any key allowed to rest, 678 of 2,006 specs
  failed.
- **Eleven new mutants** (shell 1,998), each run alone and
  killed: `rest-with-a-key-not-known`,
  `rest-with-an-edit-pending`, `rest-with-a-link-owed`,
  `rest-kept-from-the-record-replaced`,
  `lookup-skips-a-file-not-known`,
  `save-skips-its-headings-of-another-file`,
  `sweep-trusts-the-mark`, `sweep-leaves-the-mark`,
  `replaced-base-s-image-not-kept`,
  `sweep-ends-at-a-record-that-fails`,
  `claimer-skips-a-local-trash`.
- **Review:** one Opus reader, read-only, on a plain copy; one
  fix round; one re-check. It found no way for an edit, or a
  step owed for one, to sit in a record marked at rest, and
  nothing lost, overwritten or doubled. It ran:
  - 60,000 random records of allowed keys only: 13,338 at
    rest, none wanted by any predicate;
  - the 23 older mutants re-pointed here, all killed;
  - file names composed, decomposed, in Hangul and with odd
    bytes.
- **Fixed in the round:**
  - one record that failed ended every sweep, so none after it
    was ever judged: now it is logged once and the sweep goes
    on;
  - nothing held `techo-sync--wanted` complete, and the sweep
    and the suite-wide check both rest on it: eleven of its
    twelve clauses could be removed with the suite green. **A
    flaw in the coordinator's brief.** Now a spec has a record
    for each clause, and a frozen list names what reads only
    the awake IDs;
  - the claimer's use of the awake IDs had no test (a Note in
    its local trash keeps its claim on the name it left);
  - a wrong mark made while a sweep ran waited for the next;
  - an image that could not be made failed the whole put
    (props nested about 145 deep, which only another client
    could write). **The coordinator chose** to put the record
    without its images and log it once; told to the owner.
- **The re-check:** all five cured, each run; nothing new that can lose,
  overwrite or double text, or leave an edit unsent. The reviewer's first
  probe for the fourth finding was faulty; mended, it showed the finding
  real and the fix a cure. Not provoked: a real SQLite I/O failure.
- **Limits for B1, the images' first reader:**
  - images leave out links and a Task's `closed` time;
  - a version replaced before this slice has no image;
  - a file whose tags line was removed by hand matches only if
    that form was once agreed;
  - a node whose image failed reads as edited.
- **Other limits:**
  - NFC covers the store's `file` column and the lookups by it
    only: `:file`, `:enrolled` and `:source` are compared raw.
  - Some nodes stay awake though nothing is due: in a trash, or
    holding `:move`, `:merge`, `:lines-out`, `:tag-ack`,
    `:props-ack`, `:tag-marks`, `:rekey-of` or `:prechecked`.
    It costs time only.
  - `techo-sync--dependency-met` still reads every record, once
    for each node created.
  - The first sweep of an upgraded store commits once per
    record; **not timed.**
- **Not run:** a real store left by schema 2; macOS.
- **Plan claims corrected:**
  - an upgraded store does need something: the sweep's second
    put of each record;
  - P21 says a sweep at each session's start; it is built at
    the session's first poll, and G5 may move it to the open;
  - "the agreed base" is two values, the file's projection and
    the server's version: the images of both are kept.
- **Agents:** the builder, Opus (about 261k tokens, 50 minutes
  and a fix round of 23); the reviewer, Opus (about 242k
  tokens, 17 minutes, before its re-check).
- **The gate:** `make check-slice` 2183 s (2,748 tests; shell 1998
  mutants, 1994 killed, the four known equivalents; store 80 of 80;
  queue 428 of 429); the round trip 181 s, 983 checks; the 0k and
  trash kill trips, one point in two, 1043 s; the tags trip 124 s;
  `check-login-host` 28 of 28. Every part exit 0; 59 minutes in all.

### M5 slice G2: schema 3 and the outside rules (2027-01-01)

- **Built, and nothing in the shell calls it yet.** Every put
  of a record still says "not at rest, file unknown".
- **Store schema 3** ([store.md](store.md)), upgraded in place
  from 1 or 2 in one transaction. `records` gain `rest` and
  `file`; new tables: `files` (each file's status), `images`
  (the hashes of agreed texts, kept for ever), `left_out`.
  `techo-store-owed-ids` names the nodes with a live head, no
  record, and not left out. The reviewer killed the upgrade
  after each of its 8 writes: schema 2 was left whole each
  time. `main`'s code refuses the upgraded store, naming the
  tables it does not know. A schema-2 store made by `main`'s
  code is kept as a fixture.
- **`techo-outside.el`, pure:** the names a scan skips, conflict
  copies, git's markers, a file's status compared, a changed
  node classified (`unchanged`, `reset`, rollback, `edited`),
  and the bulk plan: more than 20 since the last quiet pass
  are held, and nodes put back count.
- **Tests:** 63 store specs, 19 outside specs; 80 store
  mutants, 5 of them new.
- **Review of G1, G2 and G3 as one change:** one Opus reader,
  read-only. Nothing loses, overwrites or sends twice today,
  since nothing calls the code.
- **One high, for later, and a flaw in the coordinator's
  brief:** no slice was to record agreed images, so once
  detection is built an old version put back would be taken
  for an edit and sent. G4 has it now, with a mutant and the
  rule: in the commit that replaces a record's agreed base,
  both the outgoing and the incoming base are in `images`.
- **Cured in this round:**
  - the skip rule took a person's own files
    (`Smith (case conflict).org`);
  - a pass that set files aside could be called quiet;
  - a file put back to the agreed text under an unsent edit
    read as unchanged, and the edit was still sent: now the
    class `reset`;
  - a nil ID emptied the owed list;
  - equal values could hash differently;
  - two edge cases of the piece-runner (G1);
  - the tarball shipped stray files (G3).
- **Rules for later callers, in the docstrings:**
  - the bulk window is written in the transaction that takes
    the nodes it sends;
  - when the class is not `unchanged` and an unsent edit was
    taken, that text goes to the kept texts first;
  - the commit that changes the agreed base clears TAKEN;
  - an enrolled file is never skipped by its name, and a
    skipped conflict copy is always listed.
- **Left as built, told to the owner:** after held files are
  all put back and a quiet pass follows, a new change of 20 or
  fewer is sent.
- **Changed from the prototype by the coordinator:** nodes put
  back count toward the 20. The owner accepted "a branch
  switch sends nothing until asked".
- **Agents:** an Opus designer whose reference fill was used,
  so no filler ran (about 324k tokens over three passes); the
  reviewer, Opus (about 278k with its one re-check).
- **The gate:** one gate for M5g3, M5g1 and M5g2, run at the top of
  their stack: `make check-slice` 2202 s (2,730 tests; shell 1987
  mutants, 1983 killed, the four known equivalents; store 80 of 80;
  queue 428 of 429); the round trip 177 s, 983 checks; the 0k and
  trash kill trips, one point in two, 984 s; the tags trip 116 s;
  `check-login-host` 28 of 28. Every part exit 0; 58 minutes in all.

### M5 slice G1: the probe and the piece-runner (2027-01-01)

- **`techo-pieces.el`:** long work runs from timers, in pieces
  that stop after 15 ms. A guard asked at each piece answers go
  on, end, or `later` (asked again after 10 to 250 ms). A job
  ends once, with one END; a request for a job already running
  is kept once. Nothing in the shell uses it yet.
- **Tests:** 27 specs; 43 breakages by hand, each failed by a
  test. No mutants: it guards no person's text yet.
- **`make probe-responsiveness`** times the production code. It
  is in `check-probes`, not the gate, and takes 87 s. It fails
  on no figure yet.
- **Its figures** are in
  [local-boundary.md](local-boundary.md#the-budget-l12). With
  2,000 Notes at rest and the store on disk: a poll tick 1.4 to
  1.5 s, the pump with nothing due about 0.37 s, a restart
  4.0 s. They confirm the planner's one-run figures.
- **Limits:** the probe's store has no heads or edges. A probe
  killed hard can leave one scratch directory, which a run an
  hour later removes. In the piece-runner, a clock set back
  stalls the jobs until the next request.
- **A trap, recorded:** [a timer armed by a timer does not run
  inside one long wait of batch
  Emacs](traps.md#a-timer-armed-by-a-timer-waits-out-a-long-sleep-for).
- **Review:** with G2's, above.
- **Agent:** an Opus designer (about 289k tokens over three
  passes). Its reference implementation was used as the fill, so
  no Sonnet filler ran.
- **The gate:** one gate for M5g3, M5g1 and M5g2, run at the top of
  their stack: `make check-slice` 2202 s (2,730 tests; shell 1987
  mutants, 1983 killed, the four known equivalents; store 80 of 80;
  queue 428 of 429); the round trip 177 s, 983 checks; the 0k and
  trash kill trips, one point in two, 984 s; the tags trip 116 s;
  `check-login-host` 28 of 28. Every part exit 0; 58 minutes in all.

### M5 slice G3: the package (2027-01-01)

- **Built:** `techo.el`, the main file; `.elpaignore`; `make
  dist`, a tarball of a listed set of files. It fails on a
  `techo*.el` that is not listed, takes only `*.md` from
  `docs/`, and blanks the builder's user names and IDs.
- **`make check-version`** (in `check-slice`, 0.2 s): every
  header, `techo-pkg.el` and the tarball's name agree.
- **`make check-install`** (CI and exits only): the tarball, and
  a checkout set up as package-vc does it, each installed into
  an empty home and loaded.
- **CI** runs Emacs 30.2 too, which must pass, and 31.1, which
  may fail: it has Org 9.8, and the Org contract is held to
  9.7.11.
- **Found and confirmed:** without `techo.el`, package-vc picks
  `techo-note.el` as the main file.
- **Two things to know:** at a package-vc install Emacs 30.2
  warns about the `techo-pkg.el` it generates itself, which
  cannot be cured here; and `techo.el` must be linted after
  `techo-sync.el`, or checkdoc raises four complaints
  elsewhere.
- **Not checked:** a real `package-vc-install` over the network,
  MELPA, native compilation, macOS. CI on 31.1 has not been
  seen yet.
- **Review:** with G2's, above.
- **Agent:** one Sonnet (about 135k tokens, 12 minutes).
- **The gate:** one gate for M5g3, M5g1 and M5g2, run at the top of
  their stack: `make check-slice` 2202 s (2,730 tests; shell 1987
  mutants, 1983 killed, the four known equivalents; store 80 of 80;
  queue 428 of 429); the round trip 177 s, 983 checks; the 0k and
  trash kill trips, one point in two, 984 s; the tags trip 116 s;
  `check-login-host` 28 of 28. Every part exit 0; 58 minutes in all.

### M5 slice M5r: the plan in the records (2027-01-01)

- **No code.** milestones.md's M5 is re-cut into five groups
  (G groundwork, A bootstrap, B outside changes,
  C responsiveness, D release) and "After 0.1.0", about 21
  slices before the release.
- **The owner's 27 decisions** (P1 to P27, all as
  recommended, 2027-01-01) are a table there, with what each
  changes of an earlier decision.
- **Three faults in production, named:** a Note made on
  another device never arrives (read in the code); an old
  version put back by git, then edited and saved, is sent
  over the newer text (read, **not run**); every record is
  read to find work, so 2,000 Notes at rest block a poll
  about 1.4 s (one probe run, Emacs 31.1, no disk flush).
- **Stale lines corrected** in nine plan files; four gaps in
  the guide's text recorded in feed-contract.md, reported to
  the owner, not in the guide.
- **Planned in parallel:** four Opus planners, read-only
  (about 1,082k tokens, 4 to 6 minutes each); the records,
  Opus (about 189k).
- **Checks:** `make check-records` and `make check-help`
  exit 0. **The gate was not run:** no file that runs
  changed.

### M4 slice M4c5: M4c's exit (2026-12-31)

- **M4 is built.** M4c's rows are in the coverage table and
  in the rule that holds it (`rule_coverage`, M4a to M4c, 18
  specs named); M4's exit is mapped line by line in
  milestones.md; what M4c leaves is listed there; a user
  page, `docs/reviews.md`.
- **Not "no production code".** One Opus reader read all of
  M4c as one change, read-only. Nothing high; three medium,
  cured here:
  - a list key's take or revert always refused ("in the
    middle of a command"): the list now runs a command as
    the command under way;
  - the review's view offered keys the resolver refuses: it
    now asks the resolver at each drawing and shows only
    keys that work, with why and what to do;
  - the kept texts could not be reached after a purge, a
    re-key or a heading gone: they are found by the file's
    name, and the drop question says "purged from here".
- **A fix that froze, taken back.** The first round had each
  list row ask the resolver too: 100 Tasks in review 2.1 s,
  300 15 s (the reviewer's re-check). Half the parses are
  of distinct texts, so no cache cures it. Rows went back
  to the rule by kind: 0.015 s and 0.046 s. **Limit:** a
  row may offer `techo-sync-resolve` where the resolver
  refuses both sides; the view never does. A test counts
  parses for 3 and 12 Tasks in review.
- **Three mutants** (shell 1,987): `list-key-rereads-a-live-buffer`,
  `list-key-on-a-row-that-changed`,
  `event-takes-a-pass-s-kept-read`.
- **"Done when" is not met to the letter.** Five reviews are
  shown by ERT alone, not the round trip: `tags`, `fields`,
  `old-copy`, `props-held`, `scheduled`. `state` cannot be
  reached. The coverage table says so row by row.
- **Three claims of the plan were wrong,** found while
  bringing the records up to date: a `#+title:` after body
  text is still refused; the holds table is true only of a
  move to another parent; a third parent after a `412` is
  review `parent`.
- **Left open:** a missing Task file's kept texts are listed
  but not shown; `RET` in a list uses `find-file`, so Emacs
  asks its own reread question; the open items of M4c1 to
  M4c4 stand.
- **For M5's plan:** C6's cancel, a tags view over the whole
  account, counts in the mode line, the Contact form and
  `org-capture`.
- **Built in parallel:** records, Opus (about 141k tokens);
  the user page and stale lines, two Sonnet (about 152k);
  the reviewer, Opus (about 431k with its re-check); the
  fixer, Opus (about 233k over three passes). No third
  reviewer pass: the last change put the row code back to
  what the review had read.
- **The exit gate, each part exit 0, 58 minutes:** `make
  check-slice` 1,973 s (2,669 tests; shell 1,983 of 1,987
  mutants killed, store 75 of 75, queue 428 of 429); the
  round trip 181 s, 983 checks; the 0k and trash trips 692 s
  (45 and 54 points); the tags trip one in two 126 s (22
  points); the merge trip one in four 490 s (34 points); the
  login specs on Emacs 31.1, 28 of 28, 7 s. **The 0k and
  trash trips ran one point in three, not one in two:** at
  one in two the whole would have passed the hour. The
  mutants were recorded alone before it, 1,304 s.

### M4 slice M4c4: the marks (2026-12-31)

- **Built:** in a Techo buffer a file node shows its state
  and its link counts in the header line; a Task or
  Contact shows a short mark after its heading; Org's own
  tags on a synced heading have a face of their own.
  `C-c (` opens the review's view, or `techo-status` at
  that node. It runs no command.
- **One source:** a mark is the status list's row. The
  reviewer compared them 21,589 times over the sync suite;
  the one disagreement (a re-key not finished) is cured.
- **A mark never reaches the file** (R8): overlays and the
  header line only. 60 random edit runs with marks on and
  off: the same text, kill ring, modified flag and saved
  bytes.
- **A file is read once a drawing.** 2,000 Tasks: 1.7 s for
  a drawing and for `techo-status` (M4c3 recorded 6.5 s).
  Tasks held in a merge or owed a tag change cost more
  than linearly.
- **Review:** one Opus reader, read-only: nothing high. Two
  medium, both display: the person's header line lost
  after Org's column view; no mark for a re-key not
  finished. Two fix rounds; the second for what the first
  opened (one read a pass broken again, a kill that is
  stopped, any save asking for a drawing).
- **A brief's fact was wrong:** I wrote that Techo's
  `C-c (` wins over RefTeX's; the fixer checked: the one
  loaded last wins. Recorded so.
- **No mutants** (the brief's choice: plain tests hold R8).
  One was re-pointed: the read it guards now goes through
  the one-read function.
- **Not built, of C5:** a mark for a node at rest under a
  trashed folder; it has no row.
- **Not checked:** a graphical display, a real mouse click,
  Emacs other than 30.2. A major-mode change that another
  hook stops may leave a buffer unlisted (not reproduced).
- **Built in parallel:** an Opus designer (about 154k
  tokens); two Sonnet fillers (about 231k); the reviewer
  about 215k; two Sonnet fix rounds (about 304k).
- **The gate, run once at the top of the stack (M4c2, M4c3
  and M4c4 together), each part exit 0, 53 minutes:** `make
  check-slice` 1,904 s (2,658 tests; shell 1,980 of 1,984
  mutants killed, store 75 of 75, queue 428 of 429); the
  round trip 177 s, 983 checks; the 0k and trash trips one
  in two 954 s (68 and 81 points); the tags trip one in two
  113 s (21 points); the login specs on Emacs 31.1, 28 of
  28, 6 s. This tree is the top:
  the gate ran on exactly it.

### M4 slice M4c3: the status list and the tags view (2026-12-31)

- **Built:** `techo-status` lists every node here that needs
  the person or waits, why, and the commands that end it;
  `x` asks which to run, `RET` visits. `techo-tags-view`
  lists the nodes held here with one tag, offline. Both are
  worked out from the records each time: nothing is stored,
  written or sent.
- **One pure function** gives a node's row
  (`techo-sync-status-row`), in four families: act, wait,
  kept, unread. `techo-sync-status-of` is the entry point
  the marks use.
- **Review:** one Opus reader, read-only. **High, cured:**
  `x` could discard unsaved edits through Emacs's reread
  prompt; the live buffer is now used as it is, never
  reread. Mediums: a resume that hid an edited ID,
  commands that led nowhere, wrong words for a hold of
  one's own. Two fix rounds; the second only for what the
  first opened.
- **Found when stacked on M4c1:** a folder purge's row
  named the review's view in its words and did not offer
  it. It does now.
- **No new mutants:** the list writes and sends nothing
  (10,306 rows swept by the reviewer, no side effect). One
  mutant was re-pointed.
- **Limits recorded** (body-contract.md, "Limits (M4c3)"):
  a stale row after a trash is let go, whose resume sends
  nothing; rows that name commands for another place.
- **Built in parallel:** an Opus designer, skeleton, tests
  and the fix round's tests (about 565k tokens); Sonnet
  fillers and fixers (about 790k); the reviewer about 325k.
- **The gate, run once at the top of the stack (M4c2, M4c3
  and M4c4 together), each part exit 0, 53 minutes:** `make
  check-slice` 1,904 s (2,658 tests; shell 1,980 of 1,984
  mutants killed, store 75 of 75, queue 428 of 429); the
  round trip 177 s, 983 checks; the 0k and trash trips one
  in two 954 s (68 and 81 points); the tags trip one in two
  113 s (21 points); the login specs on Emacs 31.1, 28 of
  28, 6 s. **This slice's own tree was not gated alone:** its
  suite and round trip passed before stacking, and the
  mutation record is the stack's.

### M4 slice M4c2: a move by command (2026-12-31)

- **Built:** `techo-move` puts a node under a folder chosen
  by title. It edits the buffer only; the save sends it.
  The node is found again by its ID after the prompt, and
  nothing changes if its line moved meanwhile.
  `techo-copy-link` copies a node's link.
- **Words:** a parent line that names an Org ID, or an
  owner that cannot hold the node, now says why and what
  to do. A save that sent nothing because the server was
  not reached says so (`techo-http-not-reached-p`: curl's
  exits 5, 6 and 7 only).
- **Three mutants:** the node found by point and not by ID,
  a move over a changed line, a move into another node's
  text.
- **Review:** one Opus reader, read-only: nothing high; one
  medium, an unguarded file-node guard (test and mutant
  added). One fix round and a bounded re-check: cured.
- **Limits recorded** (body-contract.md, "Limits (M4c2)"):
  the Org ID of a folder inside a trashed one; an
  enrolment with only an `ID` line; a re-keyed node's way
  out is not built.
- **Built in parallel:** an Opus designer wrote the
  skeleton and 31 failing tests (about 186k tokens);
  three Sonnet fillers the code, the round trip's phases
  and the records (about 347k); the reviewer about 284k;
  the Sonnet fix round about 141k.
- **The gate, run once at the top of the stack (M4c2, M4c3
  and M4c4 together), each part exit 0, 53 minutes:** `make
  check-slice` 1,904 s (2,658 tests; shell 1,980 of 1,984
  mutants killed, store 75 of 75, queue 428 of 429); the
  round trip 177 s, 983 checks; the 0k and trash trips one
  in two 954 s (68 and 81 points); the tags trip one in two
  113 s (21 points); the login specs on Emacs 31.1, 28 of
  28, 6 s. **This slice's own tree was not gated alone:** its
  suite and round trip passed before stacking, and the
  mutation record is the stack's.

### M4 slice M4c1: the review shown, the replaced text kept (2026-12-31)

- **The owner's decisions for M4c (2026-12-30):** C1 every
  review a person can reach gets its view; C2 the view is a
  read-only diff; C3 a take keeps the text it replaces; C4
  the tags view lists nodes held here; C5 marks, no
  mode-line counts; C6 deferred; C7 link counts go in
  M4c4's header line, and the Contact form and
  `org-capture` are not in M4c and are not placed; C8 the
  exit in M4b6's form. No contract questions.
- **Built:** `techo-sync-show-review`, a read-only diff of
  the file's text and the server's, with `k` keep, `t`
  take, `q`, `g`; `techo-sync-show-replaced` and
  `techo-sync-drop-replaced`.
- **The fault cured:** a take wrote the server's version
  over the file's saved, unsent text and kept nothing
  (M4c0's close-out). The text the file held is now kept in
  the same commit as the take's write intent.
- **C3 changed in count, by the review's findings; the
  owner was told and can reverse it.** The plan kept one
  copy a node. The review broke that four ways: a retake
  after a cut take put the server's text in the one copy; a
  re-key lost it at the 201; a failed write and a save
  destroyed an earlier copy; the copy became the server's
  text. One rule replaced the cases: **Techo never drops or
  overwrites a kept text; every take that changes a byte
  appends what the node held, unless the newest copy holds
  exactly those bytes; only the person removes** (the drop
  command, which asks, and a forget).
- **A second guard was taken out, not added to.** The first
  fix round skipped the append when the file matched the
  agreed text. The re-check found that loses text after a
  server restore. The skip is gone: the list may hold a
  text the person never edited, and the words say "the text
  the file held".
- **A key acts on what was shown:** a key of the view
  carries the review, its revision, the restore mark and
  the node text's hash; if any moved, it does nothing and
  shows the new state. Each of the five reads behind a keep
  has its test, seen failing with its guard removed.
- **A re-key moves the list** in the commit that makes the
  new record; cut at three instants, the whole list is in
  exactly one record.
- **C1's `state` review cannot be reached:**
  `techo-queue-rebase` is called by nothing in the shell
  (0 calls in 1,820 specs), and blocked writes were closed
  in M2c1. No view was built for it.
- **Eleven mutants**, on the append, the commit it rides
  in, the hand-off, the re-key, the drop's question and the
  view's keys.
- **Review:** one Opus reader, read-only: one high, three
  medium, all in the one-copy rule. One fix round, a
  bounded re-check (the restore hole), a second bounded
  round, no third pass.
- **Not done:** a re-keyed node in review `identity` still
  has no way out (M4b's limit); the list has no bound but
  the person's.
- **Agents:** the builder, Opus, about 800k tokens over
  three rounds, 2 h 16 min; the reviewer, Opus, about 314k
  over two passes.
- **The gate, each part exit 0, 55 minutes:** `make
  check-slice` 2,047 s (2,520 tests; shell 1,977 of 1,981
  mutants killed, store 75 of 75, queue 428 of 429); the
  round trip 177 s, 931 checks; the 0k and trash trips one
  in two 967 s (68 and 80 points); the tags trip one in two
  115 s (21 points); the login specs on Emacs 31.1, 27 of
  27, 6 s. Other agents ran single tests beside it. At the
  55-minute line: if the next gate passes it, the 0k and
  trash trips go to one point in three.

### M4 slice M4c0: a test that failed under load (2026-12-30)

- **M4c is planned,** and the owner answered its eight
  decisions (2026-12-30). The plan is not in the repository;
  M4c1's close-out will carry the decisions.
- **The test:**
  `techo-sync-test-links-writes-no-file-changes-no-record-sends-nothing`
  failed twice in a mutation recording run beside other
  work (M4b4, M4b5), and passed alone.
- **Cause, reproduced** ([traps.md](traps.md)): a backoff's
  pump timer outlives its session. One armed for 30 s by an
  earlier spec came due in this spec's `sleep-for` and sent
  the replay page due there. 28 of 200 runs failed with the
  timer forced near its mark; only the requests sent and the
  wire differed, never a file or a record.
- **The test was at fault, not the view.** A pump that
  sends what is due is right.
- **Rule:** `techo-sync-test-session` cancels every pump
  timer as it starts. 0 of 200 after. No test body changed.
- **Still strict:** the view broken on purpose in a copy,
  to write the file, to change a record, to send: the test
  failed each time.
- **Not shown:** that the two first failures had this
  cause; their text was not kept. Timers other than the
  pump's were not looked for.
- **No review by a second reader:** four lines of a test
  macro, read by me.
- **Found while planning, reproduced, not cured here:**
  `C-u M-x techo-sync-resolve` writes the server's version
  over the file's saved, unsent text, and keeps no copy;
  the buffer's undo list is emptied. M4c1 cures it (the
  review shown first, the replaced text kept).
- **The gate, each part exit 0, 53 minutes:** `make
  check-slice` 1,855 s (2,485 tests; shell 1,966 of 1,970
  mutants killed, store 75 of 75, queue 428 of 429); the
  round trip 177 s, 927 checks; the 0k and trash trips one
  in two 999 s (68 and 81 points); the tags trip one in two
  118 s (21 points); the login specs on Emacs 31.1, 27 of
  27, 6 s.

### M4 slice M4b7: the first login on a new machine (2026-12-30)

- **The owner's hand check is done** (B4), on macOS, Emacs
  30.2, against their own server, with a plain Org file
  that had an Org ID: enrolled, created at revision 1, and
  both links, by the Org ID and by the Techo ID, opened.
  The owner does not use org-roam.
- **org-roam, checked here instead** (Emacs 31.1, org-roam
  2.3.1, the test harness's server, not a real one): the
  drawer keeps org-roam's lines; org-roam's database finds
  the node by its Org ID after a sync and after an edit and
  save; both links open. Its database lists the Org ID
  only, so a link by the Techo ID is no backlink there
  ([one-note.md](one-note.md), "What M4b leaves"). One
  version tried.
- **Two faults the hand check met, the first cured:**
  - "`techo-data-directory' is under a synced folder", with
    the directory nowhere near one. The ground was
    `~/.dropbox`, Dropbox's own settings, which most
    Dropbox users have. Now the directory `.dropbox`
    directly in the home directory is no ground; the
    folders `~/.dropbox/info.json` names are; so are
    macOS's two places for cloud storage, by path. The
    message names what it found
    ([identity.md](identity.md#location)).
  - "No answer to the login: a key may have been made", on
    the first try only. **Cause not found.** No key was
    made (the server's list showed one, from the second
    try). Most likely macOS asking leave for the local
    network; not confirmed.
- **Also in:** a login makes the data directory when it is
  missing, and sends nothing if it cannot be used; an
  outcome `not-sent` for a login that surely never started
  (the transport's own refusal, or a curl that did not
  start), all else still `lost`; no error's own text is
  shown at login, since it may quote the password.
- **A trap, reproduced** ([traps.md](traps.md)): Emacs 31
  does not make a missing `auth-source` file, so a first
  login there saved no key. Fixed, for the saving search
  only. On this machine's Emacs 31.1 the login tests went
  from 9 of 17 failing to all passing.
- **Two errors in the brief, caught by the builder and the
  review:** "a `.dropbox` directory is never a marker" was
  unsafe (Dropbox's help page speaks of such folders inside
  a Dropbox folder); and the missing data directory was not
  what caused "No answer to the login".
- **The review** found four more: the new message could
  print the password; "nothing was sent" could be untrue;
  and the two above. One fix round. The re-check found two
  faults the fixes opened (`info.json` read as Latin-1; a
  crafted path in it reaching a remote file handler), so a
  second, bounded round, with a test each. No third review.
- **Not detected, recorded** (identity.md): a Dropbox
  folder with no marker and no `info.json`, outside macOS's
  place; the home directory itself a Dropbox folder; a
  Syncthing marker renamed; an unwritable `scopes/` still
  makes a key and then revokes it.
- **No new mutant;** five re-pointed. 14 new tests.
- **Open:**
  - The gate ran Emacs 30.2 only, so it could not have
    caught the Emacs 31 fault. **Cured** (the owner,
    2026-12-30): `make check-login-host` runs the login
    and data-directory specs on the host's Emacs 31, and
    is in a slice's gate from here on.
  - A connection refused or never made should say the
    server could not be reached. It needs `techo-http.el`:
    for M4c.
  - The test that fails under load (M4b5) is not fixed.
- **The gate, each part exit 0, 52 minutes:** `make
  check-slice` 1,843 s (2,485 tests; shell 1,966 of 1,970
  mutants killed, store 75 of 75, queue 428 of 429); the
  round trip 178 s, 927 checks; the 0k and trash trips one
  in two 972 s (69 and 80 points); the tags trip one in two
  122 s (21 points). The login tests on Emacs 31.1, 27 of
  27.

### M4 slice M4b6: M4b's exit (2026-12-29)

- **No production code.** Records, and one user page,
  [ids-and-links.md](../docs/ids-and-links.md).
- **Coverage, by hand** ([milestones.md](milestones.md)):
  four lines in the enrol row and one in "Promote a TODO",
  each naming a test read for what it asserts.
- **Every limit of M4b is in one list**
  ([one-note.md](one-note.md), "What M4b leaves"), each
  with what the person sees and the way out.
- **Found wrong in M4b's own records, and corrected:**
  - "Both lines replaced by one new `ID`, then enrolled: a
    second node" holds for a heading only; a file so
    changed stays held.
  - A file with CR LF line ends or a byte order mark is
    enrolled and refused only at the save. M4b2's close-out
    said this was recorded; it was not.
  - Two limits the plan named were in no record: the same
    file enrolled on two machines, and a file put back to
    before its enrolment with the store lost.
- **A limit found at the exit, probed:** forgotten with
  both lines there, then the `TECHO_ID` line lost, then
  enrolled: a second node, and nothing says so. B9's "the
  same N comes back" holds only while the record is there.
- **The review of the user page, by reading, found two
  sentences a person could lose text by:** "enrol again:
  the same line comes back" with no condition, and "if it
  differs, `M-x techo-sync-resolve`", which sends the
  person's text over the server's. Both corrected; two ways
  out in the list reworded.
- **Section 8's fixes are in.** Stale passages in
  incoming.md, local-boundary.md and one-note.md corrected.
- **Open, for M4c:** `TECHO_PARENT` holding an Org ID is
  refused in raw words, where B6 promised words that give
  the node ID.
- **Not done: the owner's hand check** in their own
  org-roam (B4): enrol one note, open it by both links.
- **A test that fails under load** (M4b5's close-out) is
  not fixed.
- **The exit gate, each part exit 0, 55 minutes,** run on
  M4b5's code before the last record edits: `make
  check-slice` 1,694 s (2,471 tests; shell 1,966 of 1,970
  mutants killed, store 75 of 75, queue 428 of 429); the
  round trip 175 s, 927 checks; the 0k and trash trips one in
  two 953 s (69 and 81 points); the tags trip one in two
  118 s (22 points); the merge trip one in four 370 s (33 of
  133 points), as the plan allows past 55 minutes.
- **After the exit, not gating, each exit 0:** the 0k and
  trash trips whole, 1,875 s (137 and 161 points); the tags
  trip whole, 219 s (43 points); the breakages with
  `BASELINE=0`, 1,552 s, 44 of 44 killed.

### M4 slice M4b5: promotion (2026-12-29)

- **A TODO promotes out of a Note with a pair,** and a TODO
  with its own Org `ID` keeps it and gains `TECHO_ID: N` as
  the new Task (B5). Same states, intent and recovery as a
  plain promotion ([task-promotion.md](task-promotion.md)).
  The link left behind names N.
- **N is minted once,** into the intent before either file
  is written. Where the capture file must be enrolled first
  the cut is made again; the first N was written nowhere.
- **Refused before anything is written:** O a node here or
  another record's Org ID; O or N another open promotion's;
  O or N on another ID line of the Note, or anywhere in the
  capture file.
- **O is judged again at the top of every promotion step.**
  Taken meanwhile, the promotion is held in review, that
  step writes neither file, and it goes on by itself once
  the other node is gone.
- **Every projection of a recorded node now takes its
  config** (M4b2's rule): the promotion's source, state, law
  and the capture file's last Task had none. One exception
  left, `techo-sync--file-drawer-p`, which asks only whether
  a Techo drawer is there.
- **Plain TODOs change too:** a blank `ID` line is filled; a
  drawer Org does not read, and a v7 ID repeated in the
  TODO's own subtree, are refused with words.
- **Kill trip:** the 0k trip's `kpromo.org` has a pair and
  its TODO an Org ID; 137 points, as before. **Round trip:**
  a TODO with an Org ID promoted out of an org-roam Note.
  927 checks; one breakage more: forty-four.
- **Four mutants,** all killed.
- **Review, one fix round, one re-check.** No high or
  medium finding: at every state and kill point run, one
  node, one N, O kept, the text once. Fixed: recovery wrote
  both files for a promotion it then held; one test gap.
- **Limits, in body-contract.md, "Limits (M4b5)":** the
  link replaced by one by O, or deleted, before the Task's
  create is answered (order only); a v7 `ID` in upper case
  taken as an Org ID; a promotion once dropped by itself is
  now held until abandoned; one review message untrue after
  the Task is deleted while held; O not judged in the
  record's own transaction (a remote file only); B3 untold
  after a kill.
- **A test that fails under load, not fixed:**
  `techo-sync-test-links-writes-no-file-changes-no-record-sends-nothing`
  failed under the equivalent mutant
  `dead-stored-key-sent-again` in two quick recordings run
  beside other work. The mutant alone, twice: survived. The
  gate's own run is the record.
- **Not run to the end by the review:** a create or replace
  that landed with its answer lost; the kill trips cover it.
- **The gate, each part exit 0, 51 minutes** (`make
  check-slice` five minutes over the last slices', not
  traced)**:** `make check-slice` 1,835 s (2,471 tests; shell 1,966 of 1,970
  mutants killed, store 75 of 75, queue 428 of 429); the
  round trip 178 s, 927 checks; the 0k and trash trips one in
  two 957 s (68 and 81 points); the tags trip one in two
  112 s (21 points).

### M4 slice M4b4: the ways out (2026-12-29)

- **Forget waits for the pair.** A node with both IDs is
  forgotten only where one drawer holds both, in the file as
  saved and in every buffer of it, read whole; `C-u` does not
  pass it. N on a line outside the node's drawer does not
  count. Other enrolled files and the archives are searched,
  saved and in their buffers, for the node's text with its
  line lost. A blank text is no node's text, so a node whose
  file is gone is forgotten from its own buffer
  ([body-contract.md](body-contract.md), "Identity").
- **The refusal's advice** says to put the lines back and
  save only where the Org `ID` still stands in the text, and
  says that the save sends the text. Otherwise: move the
  text aside, then forget.
- **Attach takes any pair enrolment takes.** One read; any
  difference goes to a review, nothing sent. It does not get
  round the stale-copy rule.
- **The identity review writes the new ID into `TECHO_ID`,**
  and `techo-rekey` is not offered for a pair.
- **Purged elsewhere (B8):** forget, take the `TECHO_ID`
  line out, enrol, save; an archived Task goes back to its
  Task file first. One new node.
- **A copy (R5)** is told to take `TECHO_ID` out and change
  its `ID` value.
- **Round trip:** a Task heading with a pair forgotten and
  attached again. 919 checks; one breakage more:
  forty-three.
- **Eleven mutants,** each a guard on which text is the
  node's; all killed.
- **Review, two fix rounds, one re-check.** No text lost at
  any point. The review found forget allowed with N on any
  line of the file (a second node followed) and advice that
  could put another text over N. The re-check found one
  more in this slice: a pair whose file was gone could not
  be forgotten with `M-x`, and the advice there would have
  sent an empty body. The last round had no reviewer pass:
  one guard, two tests, one mutant.
- **Limits, in body-contract.md, "Limits (M4b4)":** a file
  renamed outside Techo that also lost its `TECHO_ID` line
  is forgotten under its old name, and enrolling the new
  name makes a second node; a copy with both lines beside an
  original that lost `TECHO_ID` is forgotten as the node,
  and with the copy then deleted, enrolling the original
  makes a second node (its text is kept); O changed beside N
  while O alone stands in another file: the advice puts N in
  two files, both blocked, nothing sent.
- **Wrong in the brief:** R5's remedy (take `TECHO_ID` out)
  left O in the file twice.
- **Recording:** the quick record once showed one of the four
  equivalent survivors "killed only by an error"; the
  gate's own run, alone on the machine, shows four
  survivors as before. Taken as a timeout under load.
- **The gate, each part exit 0, 46 minutes:** `make
  check-slice` 1,506 s (2,457 tests; shell 1,962 of 1,966
  mutants killed, store 75 of 75, queue 428 of 429); the
  round trip 177 s, 919 checks; the 0k and trash trips one in
  two 976 s (69 and 81 points); the tags trip one in two
  117 s (22 points).

### M4 slice M4b3: links (2026-12-29)

- **A link by either ID opens** an enrolled file and an
  enrolled Task heading ([body-contract.md](body-contract.md),
  "Links resolve through Org"). By N only while a session
  is open (B1).
- **Registration** is `org-id-add-location` alone (B2), with
  the ID line's value, at the ten places a record is made or
  its file changes. A promoted Task's link now opens with no
  scan (the gap M2's close-out left).
- **The lookup** is one advice on `org-id-find`, before
  Org's own, on and off with the session. It reads one row
  on the session's own connection: no open, no lock, no
  send, no write. Any error falls through to Org.
- **At session open, wider than B2's words** (the lead's
  choice on the reviewer's advice, told to the owner): each
  live record's Org ID that Org's table lacks, or holds
  under a file that is gone, is put in. Without it a link
  by O to a node enrolled before this slice, or after a
  kill, never opened. An entry naming a file that exists is
  not replaced.
- **Org's table is loaded for real only when an ID is
  lacking;** a table file Org cannot read gets no ID.
- **No test writes a developer's own table:** every suite
  and the round trip bind `org-id-locations-file`.
- **`techo-links` counts links to O.**
- **Round trip:** both links to a file and a heading opened
  in a fresh Emacs, with no scan by Org. 916 checks; one
  breakage more: forty-two.
- **Review, two fix rounds, three re-checks.** No path to a
  person's text at any point. The lead went past one round
  for two faults the first round's fixes opened: every
  session open made Org rewrite the person's table at exit,
  and `C-g` did nothing through the whole loop.
- **Limits, in body-contract.md, "Limits (M4b3)":** a file
  renamed while Emacs was closed; two Emacs sessions; an
  exported link reaches the file, not the heading; export
  with no session stops on a link by N; a narrowed buffer;
  a refused visit of a large file costs one Org scan.
- **Wrong in the plan:** A3 said export was not covered;
  Org's exporter does ask `org-id-find`.
- **No mutant:** nothing here guards a person's text.
- **The gate, each part exit 0, 46 minutes:** `make
  check-slice` 1,479 s (2,429 tests; shell 1,951 of 1,955
  mutants killed, store 75 of 75, queue 428 of 429); the
  round trip 176 s, 916 checks; the 0k and trash trips one in
  two 994 s (69 and 81 points); the tags trip one in two
  124 s (22 points).

### M4 slice M4b2b: a held original away is not gone (2026-12-29)

- **The fault** (M4b2's re-check, R1): a held original whose
  drive was away counted as gone. A copy saved or enrolled
  then took the node, and the server took the copy's text.
- **The rule** ([body-contract.md](body-contract.md),
  "Identity"): a node held for its IDs follows no copy, and
  gets its N back nowhere else, unless its own file's
  directory is there and the file is gone or has neither
  ID. An empty directory counts as away, as an unmounted
  mount point looks. A node not held is as it was, so a
  renamed directory is still followed.
- **The block says why and the ways out,** with full paths,
  at a save, at enrolment and in the missing list.
- **Review, one fix round** (words only, so no re-check; the
  lead reran the tests). The rule cured R1 in eight probed
  cases; five wrong forms of it each fail a test.
- **The cost:** a held node whose own directory is renamed,
  or left empty by moving its file out, stays blocked till
  the old directory exists with something in it. No rule by
  path tells a move from a copy.
- **Limits, in body-contract.md:**
  - A mount point with files of its own, the original
    directly in it, reads as there: R1 is open there.
  - A node not held, its drive away, still counts as moved;
    an edit Techo never saw stays in the old file, unsent.
  - A plain Note stopped for an edited `ID`: its record
    follows a copy, and `techo-sync-resume` there sends the
    copy's text. Older than M4b.
- **Open, low:** `techo-restore-local-copy`'s refusal and the
  "file is gone" words still say that making the directory
  again is enough; a held Task whose copy is in its archive
  file gets the archive words.
- **The gate, each part exit 0, 46 minutes:** `make
  check-slice` 1,470 s (2,402 tests; shell 1,951 of 1,955
  mutants killed, store 75 of 75, queue 428 of 429); the
  round trip 175 s, 915 checks; the 0k and trash trips one in
  two 969 s (68 and 80 points); the tags trip one in two
  168 s (22 points). The new mutant's tests were recorded
  before it, 882 s.

### M4 slice M4b2: enrolment in the shell (2026-12-29)

- **A file or heading with its own Org `ID` can be
  enrolled, and keeps it** ([body-contract.md](body-contract.md),
  "Identity"). N is made once, into the text; the record
  takes N, and O as `:org-id`, from the text at the first
  save. No new intent, no new worker write.
- **N goes back:** enrolment asks the store first. A node
  here that has O, its N standing nowhere, gets the same N.
- **A lost or changed ID line holds the node:** nothing is
  sent, created or trashed by Techo, and no server version
  is written into the text. A save showing both lines again
  ends the hold.
- **The same O a second time is refused,** naming the other
  file (B7). The person is told once that links by the Org
  ID open here only (B3).
- **The shell takes M4b1's functions:** a drawer below its
  place is refused, M4b1's three shapes too; a file's
  enrolment no longer inserts one span.
- **Round trip:** `techo-e2e-org-ids`, a file with an
  org-roam drawer and a Task heading with a v4 `ID`. 915
  checks; two breakages more: forty-one. The 0k kill trip's
  `kill.org` starts with an org-roam drawer.
- **Review, one fix round, one re-check.** Found (probed):
  - A stale copy took a node whose original was still there,
    and the copy's text went to the server over it: by
    enrolment, by a save, and with N still in the original.
    Now a node goes to another place only when its own file,
    read now, has neither ID. This covers plain nodes too.
  - An archived Task with a pair, its keyword from the
    archive file's own list, was sent with the keyword in
    its title. Every projection of a record's node now takes
    its config; promotion's do not yet (M4b5), and promotion
    of a pair is still refused.
  - One unreadable enrolled file barred the original, with
    words that told the person to give it a new ID.
  - A held heading was listed as deleted, and could be
    trashed with its unsent text here.
  - Twelve of seventeen guards removed in memory passed the
    first shell tests, which were written after the code.
    Each guard on text has a test now.
- **Changed for re-keyed nodes:** a lost or changed ID line
  holds and ends by itself, where it stopped; a renamed
  re-keyed file follows its node. The M3e close-out below
  says otherwise and is history.
- **With O twice in one Task file, neither heading is
  enrolled.** The first was, before.
- **Limits, in body-contract.md:**
  - A held original on an absent drive loses its node to a
    copy, and the server takes the copy's text. **M4b2b
    fixes it** (the owner's word, 2026-12-29).
  - Both lines replaced by one new `ID`, saved, then
    enrolled: a second node.
  - N put back for a node purged elsewhere ends at
    `techo-rekey`, which refuses a pair (M4b4).
  - Forget leaves both lines; forget after the `TECHO_ID`
    line is lost, then enrol, makes a second node (M4b4).
  - CRLF or a byte order mark is refused at the save, not at
    enrolment.
- **The gate, each part exit 0, 46 minutes:** `make
  check-slice` 1,515 s (2,398 tests; shell 1,950 of 1,954
  mutants killed, store 75 of 75, queue 428 of 429); the
  round trip 176 s, 915 checks; the 0k and trash trips one in
  two 958 s (68 and 80 points); the tags trip one in two
  117 s (22 points). The new mutants' tests were recorded
  before it, 1,229 s.

### M4 slice M4b1: the pair, pure (2026-12-29)

- **M4b's plan** is the owner's, 2026-12-29: B1 to B10 as
  recommended, six slices, no new model, no new kill trip.
  O is a node's own Org `ID`, N its Techo ID; the pair is
  `ID: O` with `TECHO_ID: N`.
- **One rule for the ID's line,** a file's and a heading's
  alike ([body-contract.md](body-contract.md), "Identity"):
  no `ID` or a blank one is filled with N; a v7 `ID` is the
  node's; any other stays and gains `TECHO_ID` after it; a
  pair there is kept.
- **A file's own drawer is taken** by a new function,
  `techo-note-file-enrol-text`, every other byte kept. A
  drawer Org does not read as the node's is refused.
- **No command reaches any of it yet.** The shell refuses
  what it refused. The reviewer ran the old and the new
  `techo-note.el` on 3,024 inputs: no answer differs.
- **Review, one fix round, one re-check.** Found (probed): a
  drawer below two planning lines, a logbook or a clock, or
  in raw CRLF text, was enrolled as no ID, and the person's
  `ID` left in the body. Now refused.
- **Limits, in body-contract.md:** three malformed shapes
  still pass that check (a second drawer below the node's
  own, one below a drawer with no end, one below a stray
  `:END:`). M4b2 closes them.
- **Found on `main`, older than M4b:** enrolment of a file
  or heading whose drawer sits below its place (after a
  blank line, `#+title:`, a logbook) puts a second drawer
  above; a file's old drawer is then sent as text. No byte
  is lost. M4b2 closes it when the shell takes the new
  functions.
- **For M4b2, from the review:** the shell's file enrolment
  inserts one span and would corrupt a taken drawer; "N goes
  back" needs an argument when O is itself v7; an index must
  be passed even when empty; a file's own kind must be
  passed.
- **The gate, each part exit 0, 45 minutes:** `make
  check-slice` 1,461 s (2,360 tests; shell 1,938 of 1,942
  mutants killed, store 75 of 75, queue 428 of 429); the
  round trip 175 s, 906 checks; the 0k and trash trips one in
  two 975 s (69 and 81 points); the tags trip one in two
  118 s (22 points, B10). The new mutants' tests were
  recorded before it, 925 s.

### M4 slice M4a10: a node deleted for good is no carrier (2026-12-28)

- **The fault** (found at M4a's exit): a given-up write of a
  node the server had deleted for good, its tag unproven,
  was watched for ever. A bulk command said done, its record
  stayed, and every later command waited.
- **The rule** ([tags.md](tags.md), "A node deleted for good
  is no carrier"): no command watches a write of a record
  whose node is deleted for good, and a command already
  watching one is told it never lands. Deleted for good is
  `:purged`, or Dead with a write's echoed `404`
  (`techo-sync--deleted-for-good-p`). A node in the server's
  trash, or gone only by a read's `404`, stays watched.
- **After `techo restore`** a purged node read or shown alive
  is watched again. A review's end clears the write's `404`
  (`:write-not-found`), so what the node sends then is
  watched.
- **Round trip:** after the re-key phase a tag command makes
  one call and is over (`techo-e2e-tags-after-a-rekey`). 906
  checks; one breakage more: thirty-nine.
- **Review, one fix round, one re-check.** No fault in the
  code. Three wrong forms of the rule passed the first
  tests; each now fails one, and two more mutants hold the
  two that could miss a live carrier.
- **Limits, in tags.md:**
  - A write that landed unseen, its node then purged, comes
    back with a server restored to a backup between the two,
    and nothing sweeps the old name.
  - Only `techo restore` promises that copies sent before it
    are refused. A database file put back by hand keeps its
    mark ([restore-mark.md](restore-mark.md)).
- **Open, low:**
  - `techo-sync--keep-meets-status` can set a Dead record
    idle without clearing `:write-not-found`. No normal route
    reaches it.
  - A store from before this slice may hold a re-opened
    record with `:write-not-found` still set; a later read's
    `404` then counts as final.
  - One rule would close both: a step that enters `dead`
    sets `:write-not-found` afresh. Not built.
- **M4a's exit, the runs after it:** the 0k and trash trips
  whole, exit 0, 2,119 s; `make check-tag-normalization`,
  exit 0. `make check-e2e-breakages BASELINE=0` timed out on one breakage beside another run; rerun alone on this slice's tree: 39 of 39 killed, 1,534 s.
- **The gate, each part exit 0, 46 minutes:** `make
  check-slice` 1,415 s (2,348 tests; shell 1,933 of 1,937
  mutants killed, store 75 of 75, queue 428 of 429); the
  round trip 176 s, 906 checks; the 0k and trash trips one in
  two 953 s (69 and 81 points); the tags trip whole 218 s (43
  points). The new mutants' tests were recorded before it,
  1,510 s beside another run.

### M4 slice M4a9: M4a's exit (2026-12-28)

- **No production code.** Records, one rule and one round-trip
  step.
- **`techo-tags-resume` had no round-trip phase.** Now
  `techo-e2e-tags-resume`: a key revoked on the server stops a
  rename with a real `401`; a login alone does not start it;
  `techo-tags-resume` does, with one rename; the record ends.
  903 checks; one breakage more: thirty-eight.
- **Coverage** ([milestones.md](milestones.md#exit-coverage)):
  M4a's commands have rows, and the rule that holds them
  takes M4a (T10). Only the editor is driven by its key; the
  other commands are called as functions.
- **T3's editor ask was never built** (strip or send as
  typed, asked in the editor). The owner accepted it as
  recorded, 2026-12-28.
- **F7 in body-contract.md** named T6; it is T5, and
  `C-c C-c` goes through `org-ctrl-c-ctrl-c-hook`.
- **Every limit and open item of M4a still true is in one
  place:** [tags.md](tags.md#where-m4a-stands), 53 items in
  five groups. Close-outs below keep their own lists as
  history.
- **Found by the new step, confirmed at review, not fixed
  here:** a node the server has deleted for good, a re-keyed
  one too, whose given-up write has an unproven tag, leaves a
  request that never settles. A bulk command then says done
  but its record stays, and every later command waits. The
  step runs before the re-key phase for this reason. **M4a10
  fixes it** (the owner's word, 2026-12-28).
- **Six questions on the guide for the owner,** none
  blocking: what `left` 0 means; a refused name with no
  carrier; paging of `GET /v1/tags`; the invisible
  characters' list; a server put back on an earlier Techo; a
  late rename after a later one was answered.
- **Review:** the step is sound and no text is at risk; its
  record corrections are applied.
- **The exit's run, each part exit 0, 60 minutes:** `make check-slice` 1,543 s (2,341 tests; shell 1,930 of 1,934 mutants killed, store 75 of 75, queue 428 of 429); the round trip 178 s, 903 checks; the 0k and trash trips one in two 1,072 s (68 and 80 points); the tags trip whole 242 s (43 points); the merge trip one in three 542 s (44 points). 3,577 s in all: at the hour's edge, 340 s over M4a8's run with one round-trip step added and no product code changed. Not traced.
- **After it, not gating:** the 0k and trash trips whole,
  `make check-e2e-breakages BASELINE=0` and
  `make check-tag-normalization`. Their results go in
  M4a10's close-out.

### M4 slice M4a8: the rewrite, and the record's end (2026-12-28)

- **The rewrite** ([tags.md](tags.md), "The rewrite (M4a8)").
  A command's first live `200` marks, in its commit, each
  node whose pending save adds a word proven to be the old
  name (`:tag-rewrites` on the node's record). A marked node
  freezes no new create or PUT until its file holds the new
  name. With no unsaved buffer the `TECHO_TAGS` line alone is
  written, guarded by the hash of the last save's bytes; with
  one, the person is told, and the line changes after their
  next save. A request already frozen is left alone: a
  carrier.
- **Not a save of the person's:** the rewrite changes the
  tags the pending save carries and nothing else a save
  would cause. tags.md has the table.
- **M4a7's refusal of a rename is gone:** the save that adds
  the old name follows the rename.
- **The tags kill trip crosses a command:** issue, call,
  applied answer, marks, file write, feed; 43 kill points,
  21 before. After every kill the server must hold exactly
  two kept copies of the renamed note, which a doubled write
  breaks.
- **Round trip:** an offline edit adding the old name lands
  with the new one; a carrier landing late brings the sweep.
  890 checks; three breakages more: thirty-seven.
- **Review, two fix rounds, two re-checks.** The lead went
  past one round for two faults the first round's fixes
  opened, each under one rule. Found (probed):
  - A file deleted while its node was marked stranded the
    edit, and no command got it out. Now, where the directory
    is there and the file deleted, the marks go into the
    save itself.
  - After a rename and its reverse both marks stayed, and one
    took a word the person typed later. Now a node's marks
    are spent together, once, on one save.
  - The rewrite, taken as a save, dropped a merge's undo and
    asked to unarchive an archived node.
  - Opened by the fixes: a save held for the old name itself
    stayed held once the name was gone (now judged again);
    an absent drive counted as a deleted file, and the old
    file's return undid the rename unsaid (now the node
    waits).
- **Closed from M4a7:** the words for a create waiting on its
  parent name the parent; an ended record left in the store
  is dropped.
- **Limits, in tags.md:**
  - A word that only may be the old name goes as typed.
  - The old name typed anew while the command still calls, on
    a node with no mark, may be renamed by a later call.
  - A command cancelled while its first call is out, whose
    `200` then comes, marks nothing.
  - A file deleted at the `200` and put back with its old
    bytes counts as agreed; its next save sends the old name.
  - A merge undone puts the old name back.
  - With `a→b` and `b→c` both waiting on an unsaved buffer, a
    `b` the person types becomes `c`.
  - A re-key or a kept file of a node whose server version
    had the old name carries it; a Task being promoted at the
    `200` gets no mark; forgetting a node loses its mark.
- **Open, low, found at the last re-check:**
  - A held save that adds a link, its file deleted, the hold
    ended by a rename: the save goes without the link,
    unsaid.
  - In an unreadable directory the rewrite raises an error
    the person is not told of.
  - `techo-sync-behind` offers a restore that an empty
    directory refuses.
  - `techo-sync-test-links-writes-no-file-changes-no-record-sends-nothing`
    fails in one ad hoc selection with the tag tests; it
    passes alone and whole. Not traced.
- **The gate, each part exit 0, 54 minutes:** `make check-slice` 1,391 s (2,341 tests; shell 1,930 of 1,934 killed, store 75 of 75, queue 428 of 429); round trip 174 s, 890 checks; 0k and trash one in two 943 s (68 and 80 points); tags trip whole 226 s (43 points); merge trip one in three 503 s (44 points). The new mutants were recorded before the gate (1,197 s, not gating).

### M4 slice M4a7: the bulk command in the shell (2026-12-28)

- **`techo-tags-rename`, `techo-tags-remove`,
  `techo-tags-resume` and `techo-tags-cancel`**
  ([tags.md](tags.md), "The command in the shell (M4a7)";
  `docs/tags.md`, new). The record is in the store's field
  `:tag-commands`, with no schema change; one command at a
  time, a later one queues, and a place in the queue is
  never used twice. The record and its call commit together,
  and the send follows the commit. A call carries the last
  sync's mark, no `If-Match` and no request ID.
- **The core changed twice:** `dispatch` requires `:syncing`
  and holds on it, so no call goes while a sync is due; and
  "waits to learn if an edit was saved" is said only of a
  finished command. The test M4a6 owed, a carrier landing
  while stalled, is in.
- **Each answer goes through the transport in a test:** a
  `200` with and without nodes left, `400`, `401`, `404`,
  a `412` `restored`, `429`, a `5xx` and a lost reply.
- **Round trip:** a rename over one node held here and two
  not, two names of one tag, a cancel after a `503`, a
  removal behind a save. Five breakages more: thirty-four.
- **A given-up create keeps its tags** on its entry, so a
  carrier is known; an entry of an older store, with none,
  counts as one. The model has no such field, and the create
  trace's comparison leaves it out.
- **Review, one fix round, a bounded re-check.** Found
  (probed):
  - A call overtook an edit made before it, when the node was
    only paused: the feed starting again, or a merge waiting
    for its file. The removal finished and the edit's write
    put the tag back. Now a node noted at the issue holds the
    first call unless its state is one only a person ends,
    and those are a named list
    (`techo-sync--tag-person-only`); a state nobody named
    holds.
  - A finished command threw away the poll's list of notes
    to read.
  - The rename's guard passed a word not proven to be the old
    name (`Ｏｌｄ` for `old`).
  - An error while watched requests were settled stopped the
    pump.
  - A cancel did not check the store after its prompt.
- **Until M4a8** a rename is refused, with words, while an
  unsent save adds the old name or a word that may be it.
  `(rewrite)` has no body yet.
- **Limits, in tags.md:**
  - A node that waits for the person does not hold the
    command; saved or resolved after the call, its edit can
    bring the name back. So does an edit held for the
    server's trash, when another device untrashes the node.
  - A save made after the issue that adds a tag being removed
    brings it back; a removal is not refused for one.
  - Offline, a save adding any word not proven another tag
    refuses a rename; with the old name unproven, any new
    word does.
  - A create waiting on a parent that is refused or in the
    trash holds the command till someone acts on the parent,
    and the words do not name the parent.
  - A request whose fate is never learnt keeps its command,
    and those behind it, waiting till cancelled.
  - No kill trip crosses a tag command yet: M4a8's.
- **For M4a's contract list:** "Once a later rename or
  removal has been answered, an earlier copy whose answer was
  lost does not run any more", or its opposite, said plainly.
- **The gate, each part exit 0, 62 minutes:** `make check-slice` 2,516 s (2,317 tests; shell 1,916 of 1,920 killed, store 75 of 75, queue 428 of 429); round trip 172 s, 879 checks; 0k and trash one in two 945 s; tags trip 109 s. Two minutes over the hour: each of the 15 new mutants ran the whole suite once, before its tests were recorded, and the lead had not run that step first. Run again with them recorded, `make check-slice` took 1,490 s, which makes the gate 45 minutes.

### M4 slice M4a6: the bulk command, pure (2026-12-28)

- **The account-wide rename and removal's core, in
  `techo-tags.el`** ([tags.md](tags.md), "The core in Elisp
  (M4a6)"): the record, a plist; one step function over
  issue, dispatch, answer, restart, resume, cancel, settled
  and feed; the barrier; which requests are carriers; the
  budget; when the record ends. No request, store, buffer or
  file: those are M4a7's and M4a8's. No model or table
  changed.
- **Twins:** 30 of the 33 bulk specs and the six of
  operations', each an ERT test; the other three say only
  what the server does. The answer rows start from raw HTTP
  bytes in the guide's shape: no exported trace holds a tag
  command.
- **Run against the model, not reasoned:** the reviewer drove
  `check-tag-bulk.py`'s own functions and the step over the
  same events, to five calls on a budget of three: 2,169,786
  steps each for a rename and a removal, no difference.
- **Review, one fix round, a bounded re-check.** Found
  (probed), outside what the model explores:
  - An answer was judged by the mark its call went with, not
    the one synced to when it is taken, so a slow reply from
    a database since replaced finished the command.
  - Each record numbered its calls from 1, so a late answer
    to a dropped command settled the next.
  - A finished command still watching a carrier, then the
    reverse rename or a chain: the carrier's sweep undid it.
    Now in the core: no command makes a call while an earlier
    one has not ended (`:earlier`, required).
  - The barrier let a call go on an incomplete work entry.
- **The lead's rulings on rows the phase table left open:**
  - A `4xx` with no code is not Techo's: stalled, to resume.
  - Any `5xx` and a `429` go again after the wait, within the
    budget, as the rest of the client does.
  - A `200` without its counts is a lost reply.
  - A `412` `restored` goes to ready and asks for a sync.
- **Carried into M4a7:**
  - `dispatch` to require `:syncing` and hold on it: today no
    call while a sync is due is only the shell's duty.
  - A test for a carrier landing while stalled: a mutant of
    it survives, the code being right.
  - A command's `:seq` is given once and never used again.
- **A limit no client rule closes:** a call timed out or
  cancelled can still run late; after the reverse command,
  up to 500 nodes are renamed back and nothing here learns
  why.
- **For M4a's contract list:** "A rename or a removal may
  carry a `Techo-Request-Id`; a copy of one already answered,
  or given up, changes nothing." Q1 and Q2 hold either way.
- **Seen:** the budget is 50 in practice, as `GET /v1/tags`
  stops counting at 1,000; a tag on more than about 25,000
  nodes stalls once in 50 calls till resumed.
- **The gate, each part exit 0, 79 minutes:** `make check-slice` 3,529 s (2,286 tests; shell 1,901 of 1,905 killed, store 75 of 75, queue 428 of 429); round trip 172 s, 862 checks; 0k and trash one in two 955 s; tags trip 107 s. Over the hour: each of the 58 new mutants ran the whole suite once, before its tests were recorded. Run again with them recorded, `make check-slice` took 1,334 s, which makes the gate 43 minutes.

### M4 slice M4a5: the editor and `C-c C-q` (2026-12-28)

- **`techo-set-tags` adds or takes out one tag at a time,**
  with completion from the account's tags and the nodes held
  here (T4), until an empty answer
  ([one-note.md](one-note.md), [tags.md](tags.md)). It changes
  the buffer only, as the person's edit (A1): one undo for
  each change, and the save sends it. The line is written by
  the existing writer.
- **`techo-mode`,** buffer-local, on in enrolled files while a
  session is open. `C-c C-q` and `C-c C-c` go to the editor
  before a Note's first heading and on a Task's or Contact's
  own heading; to Org on a heading inside a Note, an inner
  heading, an unmanaged heading, and with a prefix argument
  (T5).
- **Narrowed or indirect,** the node point is in is edited,
  its line in sight or not. Read-only is an error before any
  prompt.
- **With no `TECHO_TAGS` line** the editor starts from the
  base of the record that holds the node's ID, whatever file
  that record names, and only at rest; with a write out or a
  save waiting it declines and says why.
- **A refused word** is explained in the editor (T6): the
  strip only on a yes; "as typed" marks and sends only when
  the buffer is unmodified and the latest save holds the
  word, else the word stays for the save.
- **Review, one fix round, a bounded re-check.** Found
  (probed): with no tags line, a node moved to another file
  started from nothing, and one with a write out from a list
  short of it, so the save took another device's tags off
  the server with no review; under `fido-mode` a bare RET took
  a tag out; "as typed" sent the file's older text under
  unsaved changes. Each fixed, with tests. Placement, undo
  and the dispatch were probed sound.
- **RET was run in a real terminal** under default
  completion, `fido-mode`, `fido-vertical-mode` and
  `icomplete-mode`. Vertico, Ivy and Helm were not tried.
- **Limits:**
  - Under fido, a candidate moved to without typing is not
    taken: RET ends the editor, and nothing is changed.
  - With a tags acknowledgment pending for a word stored in
    another form (`É` as `é`) and the line taken out unsaved,
    the editor declines with words that are not true; saving
    the file ends it.
  - A Task forgotten and enrolled again has no record till
    its save, so the editor starts from nothing; the save's
    create meets a `412` and an `identity` review, and no tag
    leaves the server.
  - Org's speed key `:` and Lisp callers of
    `org-set-tags-command` set Org's tags.
  - A node that does not read cannot be edited till mended.
  - The new round-trip step joins no kill trip: the editor
    writes a buffer only.
- **For the owner:** `body-contract.md`'s F7 row still has
  the wording from before T5.
- **The gate, each part exit 0, 47 minutes:** `make check-slice`
  1,577 s (2,232 tests; shell 1,843 of 1,847, store 75 of 75,
  queue 428 of 429); the round trip by url 169 s, 862 checks
  against Techo `4e3b902`; the 0k and trash kill trips at one
  point in two 970 s (69, 81); the `tags` trip whole 108 s
  (21).

### M4 slice M4a4: asking the server (2026-12-28)

- **After a final `412` to a save holding an unproven word,
  the client asks `POST /v1/tags/normalise` before the head
  is read** (T3; [tags.md](tags.md),
  [one-note.md](one-note.md)). Batches stay within 50 words
  and 16 KiB. A stored form proves the word, so rule 5's
  case, an unproven word against a peer's removal, merges by
  name with no review. No machine, table or model changed.
- **A fault changes nothing:** no answer, `400`, `404`,
  `429`, `5xx`, a malformed or short answer keep nothing, the
  head is read at once, and rule 5 reviews as before. A
  `null` reviews, and is kept for the session only. The
  answer skips the mark check, as the guide says it shows no
  `Techo-Mark`.
- **Kept:** stored forms in the store's `:tag-forms`, 1,000
  at most, oldest dropped (A5); the account's tags in
  `:account-tags`, replaced whole when the last page is in.
- **`GET /v1/tags`** (T4) is read by
  `M-x techo-sync-refresh-tags`, never by a poll, after every
  owed Note and the feed's page. Each `next` must be after the
  last, else the read ends and the old copy stays.
  `techo-sync-tag-candidates` is M4a5's accessor.
- **A word shown stored is no longer refused at a save,** on a
  normalise answer or on its presence in the tags copy
  (M4a3's limit).
- **A refused word's hold ends only by a person's act:** a
  save of the file, unchanged bytes included,
  `techo-sync-send-tag-as-typed`, or the strip then a save.
  An answer or a start that finds the held word stored tells
  the person once. A moved base no longer lifts this hold:
  the tag half of M4a3's open item is closed, the size-limit
  half stays open.
- **Review, a fix round, a removal, two bounded re-checks.**
  - The first form released a held save from an answer's
    callback by taking the file: bytes nobody saved were sent
    (probed), and a sibling Task's too.
  - Its fix, a byte check, still stood in for the person in
    four more states (an edit held for the server's trash was
    sent; a heading deleted and saved, then back, was taken).
  - The lead took the automatic release out. This went past
    the one fix round, as a removal under one rule.
  - Also fixed: a tags read with no bound that went before
    every Note; a hold the command denied after a kill.
- **Found by the lint, not by a test:** two dynamic variables
  bound before their `defvar` would not have bound in
  compiled code. The ERT suite runs interpreted; the
  byte-compiler in `make checkdoc` is what guards this.
- **Open, small, older than this slice:** `techo-sync--url`
  leaves `+` unencoded in the feed's cursor and the links'
  `after`. Harmless at the pin (hex, and `<type>:<uuid>`); a
  cursor holding `+` would stop the feed on a `400`.
- **Limits:**
  - Proof by the tags copy holds for the same or a later
    Techo, not an earlier one; at worst one tag a peer
    removed comes back.
  - Three older paths that take a file by design (an archive
    poll, a refused create's answer, a promotion's end) can
    still end a hold whose word is proven; reasoned, not
    probed.
  - A hold whose word the base comes to hold is told only at
    the next tags answer or start.
  - "Save it to send it" is said also when another hold
    stands (stopped, in review, the server's trash).
  - An ask with no answer holds the wire for one timeout.
  - A word saved while the head's read is out is not asked.
  - The new round-trip step joins no kill trip: the stored
    form's commit is covered by ERT on a disk store only.
- **The gate failed once:** `make check-slice` exit 2. The
  store mutant `feed-answer-unchecked` met two sites, the new
  tags read beginning as the feed's answer does. Its anchor
  was widened; no shipped code changed, and `check-slice` was
  run again whole. No check before the gate looks for the
  store's and the queue's sites: the lead runs both `--sites`
  at each hand-back from now.
- **For M4a's contract list:** "A stored tag or form holds for
  any Techo, an earlier one too." Q3 stands.
- **The gate, each part exit 0, 41 minutes:** `make check-slice`
  1,244 s on its second run (2,198 tests; shell 1,835 of
  1,839, store 75 of 75, queue 428 of 429); the round trip by
  url 168 s, 860 checks against Techo `4e3b902`; the 0k and
  trash kill trips at one point in two 928 s (69, 81); the
  `tags` trip whole 104 s (21). The trips ran before the
  anchor was widened, on the same shipped code.

### M4 slice M4a3: a refused word (2026-12-28)

- **A tag word the guide lists as a `400` holds the save
  before anything is sent** (T6; [tags.md](tags.md),
  [one-note.md](one-note.md)): blank, too long once stored
  (ASCII only), a control character, a line break, a
  noncharacter, an invisible character, a private-use
  character. The hold names the word, the character and its
  class, on the existing `:prechecked` hold. The guide names
  the classes; their code points are what this build does.
- **Never held:** a tag of the base, of the file's agreement,
  an acknowledged word, a marked word, and a word only
  unproven (a lone U+0301 goes, and the server decides).
- **The ways out:** edit the word; `M-x techo-sync-strip-tag`
  (the buffer only); `M-x techo-sync-send-tag-as-typed`, a
  durable mark on that word of that node (`:tag-marks`), gone
  in the commit whose latest save lacks the word. The editor's
  prompts are M4a5's.
- **A release takes the held save again whole,** whatever the
  node's shape: the mark flags the hold (`:retake`) and the
  file is taken as a save, so limits, the parent and the next
  refused word are judged, links are compared with the file,
  and a hold that remains is told.
- **An older bug fixed on the way:** a save's hold was judged
  again after each field and dropped at the first, so a link
  of a held save was already taken. The whole save's hold now
  stands after its events.
- **The fixture is a lone U+0301.** Not held, so each use
  still meets its `400` on the wire. A new phase,
  `techo-e2e-refused-word`: held, sent as typed and refused,
  stripped and accepted.
- **Review, one fix round, a bounded re-check.** Found
  (probed): on a Task or Contact heading the release did not
  take the save again, so a link the file no longer listed
  was sent, a link of the held save was never sent, a new
  Task was created under a Journal, and a second hold was not
  told. Fixed by the rule above, with tests watched failing.
  No title, body or tag text was at risk.
- **Open (probed, older than this slice):** a hold lifted
  because the base moved, or at a create's hand-off
  (`techo-sync--held-again`), takes no save. On a Task or
  Contact a link of the held save is then never sent, with no
  word, or a link taken out is sent. Reached on the base code
  with a size-limit hold; by a tag only when the server has
  stored a word these lists refuse. The rule wanted: a hold
  is lifted only by taking the held save whole.
- **Limits:** when the file cannot be read, or a Task file's
  context changed on disk, the command says the tag is sent
  while the save waits for its next save or the command
  again; a file changed outside Emacs goes as it is on disk,
  and unsaved buffer edits do not go; a re-keyed Note's word
  is held again; a listed word the server stored only on
  another node is held until M4a4; a create queued by an
  older build is not judged again; a write already out when
  the held save is made goes again under its own request ID;
  the source-reading test of the mark's drop sees only
  literal `plist-put` sites.
- **For M4a's contract list:** the code points of the refused
  classes, or that the classes are exactly those
  ([tags.md](tags.md), question 2). The client is safe
  without it: the mark always gets a word out.
- **The gate, each part exit 0, 54 minutes:** `make check-slice`
  1,577 s (2,161 tests; shell 1,820 of 1,824, store 75 of 75,
  queue 428 of 429); the round trip by url 166 s, 853 checks
  against Techo `4e3b902`; the 0k and trash kill trips at one
  point in two 922 s (68, 81); the `tags` trip whole 103 s
  (21); the merge trip at one point in three 472 s (44), its
  first run on the new fixture.

### M4 slice M4a2c: what waits, once the feed starts again (2026-12-27)

- **A number from before a restore is compared with nothing
  after it** (the owner asked for it, 2026-12-27;
  [one-note.md](one-note.md)). M4a2b's open item: five readers
  of `:behind` took a revision, a parent or a `:tried` from
  before the feed started again, on a record with a write out.
  All five were reproduced through real paths before the fix.
- **One was worse than reasoned:** an edit held for the
  server's trash was released by the stale number, and a
  `PUT` went to the trashed node. No text was lost in the
  tests; what the server does with that request was not
  checked.
- **The rule:** at a start again a record at rest loses
  `:behind`, as before; any other keeps "something waits,
  number unknown" and `:marked`, which counts only under its
  own mark. A command waits while the number is unknown; a
  poll reads the node, and the read gives the number back,
  or shows nothing waits. An edit held for the trash is read
  once for its number, and nothing is written.
- **`:untrashed` goes at a restore learnt** (not at a `410`
  under the same mark): an untrash shown before a restore
  releases no edit not yet sent.
- **Review, one fix round, a bounded re-check.** Found: after
  a `410` under the same mark, a given-up ID at rest was
  never asked about, where `main` asked (the first form
  dropped `:marked`); the words after a read were the old
  reason's; a revision of 0 could be written. Each fixed,
  each with a test watched failing. The re-check found no
  write or command released earlier.
- **Open (probed, the same on `main`):** a `PUT` freed by an
  untrash and already out at a restore is sent again after
  `unknown_request`, to the node in the trash. The text is in
  the request and in the file. The rule wanted: a request
  freed by an untrash is sent again only if the node was
  shown out of the trash under the current mark. It needs a
  hold on the upload table's resend.
- **Limits:** after a real restore, a given-up ID at rest
  whose node was already past its `If-Match` before `latest`
  is not asked about till the node changes (`main` too); a
  held edit whose read proves nothing is read at each poll
  (reached only by hand); a stopped Note to settle can hold
  `:behind` at revision 0 (older, harmless: it is read at
  each poll); a store kept by an older build keeps its stale
  numbers till the next start again; the build before this
  one signals on a number unknown, so no downgrade over a
  store this build wrote.
- **The gate, each part exit 0, 41 minutes:** `make check-slice`
  1,288 s (2,130 tests; shell 1,807 of 1,811, store 75 of 75,
  queue 428 of 429); the round trip by url 166 s, 849 checks
  against Techo `4e3b902`; the 0k and trash kill trips at one
  point in two 922 s (69, 80); the `tags` trip whole 103 s
  (21).

### M4 slice M4a2b: the give-up rule from rest (2026-12-27)

- **A given-up ID with nothing pending no longer holds a node
  for ever** (the owner, 2026-12-27;
  [one-note.md](one-note.md)). At a poll, a node at idle with
  nothing pending asks about each given-up ID, once the feed
  has shown the node past every such ID's `If-Match`.
- **The answers:** `unknown_request` under the base's mark
  drops that ID, and the newer version is then written; a
  `200` is our write landed after all, taken through the
  upload table's `replayed` rows, the file kept and sent on
  top; no answer, `429` or `5xx` ends the poll's catch-up;
  any other answer passes over that node alone.
- **A revision shown counts only under the mark it was shown
  under** (the review's finding, text at risk): `:behind`
  keeps `:marked`, and a number from before a restore proves
  nothing. Without it a late copy of the refused write came
  back into the file as another device's edit.
- **Two stops the builder met are ended:** a purged node on a
  landed answer; a lost answer, then a refusal, of a write
  that had landed, with a tag still respelled.
- **Limits (the owner accepted the first):** a node whose
  server copy never moves stays held; it takes two polls; a
  node already behind when this build is installed waits for
  its next change on the server; `:may-have-landed` stays
  set after an `unknown_request` drop until the next
  dispatch; `:attempt` and `:in-flight` in the rule have no
  mutant.
- **Open, older than this slice, not made worse by it:** five
  other readers of `:behind`'s revision take a number from
  before a restore (`techo-sync-behind-settled`,
  `techo-sync-catch-up-p`, `techo-sync--newer-waits-p`,
  `techo-sync--newer-parent`, `techo-sync--unread-past-trash`).
  Reasoned, not probed: no text is lost; a node or a command
  waits, and a move to exactly the parent the old history
  showed is not sent, with no word.
- **Seen once, not explained:** the builder's first round trip
  timed out in the harness's own restore under a load
  average of 23, and passed twice after on the same tree.
- **The gate, each part exit 0, 42 minutes:** `make check-slice`
  1,279 s (2,121 tests; shell mutants 1,803 of 1,807 killed,
  the four survivors recorded equivalents; store 75 of 75;
  queue 428 of 429); the round trip on url.el 167 s, 849
  checks against Techo `4e3b902`; the 0k and trash trips at
  one point in two 945 s (68 and 80 points); the `tags` trip
  whole 106 s (21 points).

### The server pin moves to `4e3b902` (2026-12-27)

- **One PR on the server's `main` (#64): the guide, and one
  integration test.** No server code. It answers the two gaps
  sent 2026-12-27 (M3e8b's and M3e9b's). The guide now says:
  - "Revoked keys stay in the list, with `revoked` set";
  - under "List a node's links": "A node's own read does not
    show them: a node without links and one with many read the
    same."
- **The client is unchanged:** it was safe either way on both.
- **The traces stand.** The export's script and every library
  it loads are those of `99c8f03` (`git diff`, reasoned; the
  export was not run again). The 26 files held are the export
  taken at `99c8f03`, byte for byte, and all replay (run).
- 37 citations renumbered, none by hand.
- **Checked at the pin:** both server probes; the trace
  replay; the round trip, 200 s (843 checks); the 0k and
  trash kill trips at one point in two, 1,356 s (69 and 80
  points); the `tags` trip whole, 147 s (21 points); `make
  check-slice`, 2,014 s, on its second run.
- **The first `make check-slice` failed, under load** (load
  average 7 to 9, two other runs going): the mutant
  `theirs-taken-over-a-move`, recorded equivalent, was
  "killed only by an error" in
  `http-test-curl-neither-globs-nor-follows`, a curl test it
  does not touch. The run alone passed. Not looked into: a
  test that errors under load.

### M4 slice M4a2: the metadata write (2026-12-27)

- **An acknowledgment alone is no local edit** (T12): a folded
  tag no longer holds a newer version, a trash or a restore. A
  real edit behind one still holds.
- **One owed write for a node at rest,** of named lines and
  never the body ([one-note.md](one-note.md)): the server's
  spelling of a tag in place of the typed one (T2; never for
  order alone, nor a tag typed twice), and a line the person
  took out (T1): `TECHO_TAGS` where the server's list is not
  empty, `TECHO_CONTENT_TYPE`, a Contact's block.
- **A line is owed only on proof:** the record's `:lines-held`
  says the save before held it. A record from an earlier build
  proves nothing until its next save.
- **Made as a feed write is made:** an intent, a guarded write
  that waits for an unsaved buffer or newer bytes, a commit
  that agrees the bytes, recovery. It sends nothing, and is
  told once for each removal.
- **M4a1's two gaps are closed** by one rule where a node
  comes to rest (`techo-sync--put-settled`), looked at again
  at each poll.
- **A `TECHO_TAGS` line taken out is no edit,** but while a
  request is given up it is one, as before (the owner,
  2026-12-27): its write settles that request. Dropping the
  given-up ID when nothing is pending was probed and is
  unsafe: a late copy of the refused write came back into the
  file as another device's edit.
- **The fourth kill trip, `tags`** (T9): 21 points, about two
  minutes, in `KILL_TRIPS=all`; a slice's gate runs it whole.
- **Open, the next slice's:** a given-up ID with nothing
  pending holds a node (old tags typed back, a tag respelled,
  an Org type line taken out), as before this slice. The
  designed end is the give-up lookup sent from rest
  ([incoming.md](incoming.md), row "Unsettled").
- **Limits:** after a restore's `base-mark-stale` stop and a
  resume, the stopped save is sent only once saved again
  (older; a tag reorder can now meet it). A Contact's block
  typed, saved unsent, then taken out is put back empty. A
  restored line goes last in its drawer. Contact properties a
  block cannot hold exactly are not put back.
- **Seen, not looked into:** some restart tests fail when run
  alone, on `main` too, and pass in the whole suite.
- **The gate, each part exit 0, 43 minutes:** `make check-slice`
  1,316 s (2,100 tests; shell mutants 1,788 of 1,792 killed,
  the four survivors recorded equivalents; store 75 of 75;
  queue 428 of 429); the round trip on url.el 169 s, 843
  checks; the 0k and trash trips at one point in two 988 s
  (69 and 80 points); the `tags` trip whole 120 s (21 points).

### M4 slice M4a1: the tag core, and the merge by name (2026-12-27)

- **M4a is planned and decided** (the owner, 2026-12-27: T1 to
  T12 and A1 to A5 as recommended;
  [milestones.md](milestones.md#m4a-tags)). Nine slices.
- **`techo-tags.el`,** pure: the classifier (proven, refused,
  unproven), the refused lists held to the server library's
  record, the U+FE0F strip, the ASCII preview, and the merge
  by rules 1 to 5 ([one-note.md](one-note.md#the-tag-core-m4a1)).
- **A spelling of a stored tag is no edit:** `Errands` over
  `errands` sends nothing. An unproven word is never folded:
  `É` over `é` is an edit.
- **Tags changed on both sides merge by name.** The review
  `tags` stays for an unproven word against a removal, and for
  a result over 50; it says which.
- **A respelling at rest becomes the agreed copy** (the
  review's finding, one rule): else a newer version, a Task's
  DONE and a trash waited behind "changed on disk".
- **Known gaps, M4a2's:** a respelling saved while the node is
  not at rest (a write out, or a settle owed) is not agreed
  when it comes to rest, and a Note's newer version then waits
  for the next sent edit; tags sent as typed leave an
  acknowledgment that holds a newer version. No text is lost
  in either.
- **Limits:** a merge may rewrite the tag line in stored
  spellings, sorted; `É` here and `é` there merge to both
  words; of the rule's "at rest", only "nothing pending" has a
  mutant.
- **The model's unprovable word is ASCII,** which the shell
  proves: the upload trace test reads `Server Future` as
  `Séance`. The excusals `tags-merged` and `tags-raw` are gone.
- **The reviews:** nothing lost, overwritten or sent twice, no
  removed tag back. One guard had no failing test (an unproven
  word folded in the compare); it has one, and a mutant.
- 35 new ERT tests (2,072); the shell's mutants are 1,770,
  1,766 killed. The round trip has 835 checks: `日本` added
  offline beside a peer's tag merges with no review.
- **The gate** (T9): `check-slice` 1,220 s; the round trip
  167 s; the 0k and trash kill trips at one point in two,
  1,211 s (69 and 80 points); the merge trip at one in three,
  551 s (44 points). 3,149 s, 52 minutes, on a loaded machine.

### The gate finds the frozen mutants' sites (2026-12-27)

- **Why:** M3e's canary stopped at five model mutants whose
  rows M3e3 had changed, six slices before
  ([traps.md](traps.md#a-frozen-mutants-site-left-the-code-and-no-gate-said-so)).
  The breakages went stale the same way at M3d.
- **`make check-frozen-sites`** runs each of the ten frozen
  suites with `--sites`: every mutant has one site, and none
  is run. 1,482 mutants, under a second. `check-slice` runs
  it.
- **One list of suites** in the Makefile serves it and
  `make check-frozen-mutations`, so a new suite is in both.
- **Watched failing:** a condition added to a queue-table row
  failed it, naming `queue-effects-swapped`.
- **It does not say a mutant is still killed;** the canary
  does.
- **The gate here** was `make check-slice` alone: only the
  Makefile and records change, and no test or production
  file. No round trip and no kill trip ran.

### M3 slice M3e10: M3e's exit, and M3's (2026-12-26)

- **M3e is done, and M3 with it:** lifecycle, archive, purge
  and re-key, M3e0 to M3e10, from 2026-12-23
  ([milestones.md](milestones.md#m3e-lifecycle-archive-purge-and-re-key)).
  No production code changed in this slice.
- **The coverage table** (D14,
  [milestones.md](milestones.md#exit-coverage)): a line for each
  kind and command placed in M0 to M3, naming the round trip's
  phase that drives it. `check-records` fails on a row with no
  line, a phase not there or not reached, and a call its phase
  never makes. It does not read what a phase checks.
- **It found three rows in no phase;** M3e9b added them. It
  also found two command names the records had wrong:
  `techo-sync-keys` and `techo-sync-rotate-key`.
- **The replay clause says less than it did:** 138 of the 154
  named specs have a queue trace. A link's own steps are in
  none; the 16 specs with none are eight on links, six on the
  restore mark, a purge and a Task command.
- **"Production differs"** is brought up to M3e9
  ([one-note.md](one-note.md#production-differs)).
- **The exit, each part passing** (the owner's run B, on this
  tree): `make check-slice` 1,195 s; the round trip on url.el
  166 s (827 checks); the 0k and trash kill trips, one point
  in two, 963 s (69 and 80 points); the merge kill trip, one
  point in three, 487 s (44 points). 2,811 s in all, 47
  minutes.
- **Given up at the exit:** curl; half the points of the 0k
  and trash trips; two in three of the merge trip's. Option 2,
  as planned, no longer fits the hour: M3e7's gate with the
  merge trip took 3,706 s.
- **After the exit, not gating, on the same tree:** `make
  check-e2e-breakages BASELINE=0` passed, 1,621 s (29 of 29
  caught). `make check-canary` failed at its frozen suites,
  3,232 s: five model mutants pointed at rows of the queue
  table that M3e3 had changed
  ([traps.md](traps.md#a-frozen-mutants-site-left-the-code-and-no-gate-said-so)).
  Re-pointed, `make check-frozen-mutations` passed, 2,288 s,
  and `make check-records MODELS=1` after it. The canary was
  not run whole again.
- **A read-only review of the table** found every line true,
  two of them weak (a Journal's text is not replaced from here;
  a move is not a buffer's save), and the rule blind to a step
  that is a plain save. Such a line now names the round trip's
  own function, and an open line fails.
- **Commands in no row and in no phase:** a key's revoke from
  here, the missing list's keys other than `t`, and
  `techo-promote-abandon` (a kill trip calls it).

### M3 slice M3e9b: steps the exit's table wanted (2026-12-26)

- **Why:** M3e10's coverage table (D14) found three rows of
  M0 to M3 in no phase of the round trip. The owner had them
  added before the exit, with D13's restore of a heading.
- **`reopen` sent from here:** DONE to TODO, saved: one
  `POST .../reopen` on `done`'s revision; the server has no
  `closed`.
- **Links by hand:** a `TECHO_BLOCKS` line and a
  `TECHO_MENTIONS` line, each added (one PUT, 201) and taken
  out (one DELETE, 204); the server's links route agrees.
- **The missing list's `t`:** a file deleted here, the key on
  its row: one `POST .../trash`. The row is `held` after, as
  no file is here to move; `t` again sends nothing.
- **A heading's restore is forget, then attach by ID** (the
  owner's reading of D13): one `GET`, the heading appended
  once as it was, at rest; a later edit is one PUT.
- **No production code changed, and nothing was found.** Each
  of the 28 new checks was watched failing. The round trip has
  827 checks. The steps are in no kill trip.
- **The gate:** `check-slice` and the round trip here; the kill
  trips ran in M3e10's exit run, on the tree stacked on this.

### M3 slice M3e9: a Task fetched again (2026-12-26)

- **`techo-sync-attach`** (D13) syncs again a heading whose
  record was forgotten: one `GET`, and nothing stored before
  its answer. It never makes a node.
- **As the server has it:** a record at rest. **It differs**
  (text, status, parent, tags, title, dates): a review, and
  nothing written or sent till it is resolved. Keeping sends
  the `PUT`, then the move or the command, and says so.
- **A heading missing here** (an ID asked for, in no enrolled
  file) is appended once by the arrival's guarded append. An ID
  in an enrolled file's unsaved buffer is refused: save first.
- **Contacts too; Notes not.** A trashed node attaches, its
  edits held till `techo-untrash`. An archived one attaches;
  a kept review there sends no `unarchive`.
- **Links are not compared:** the client reads one `GET`, not
  the node's links route. The heading's links are the baseline
  and are not sent, said once.
- **The record first, then the `TECHO_KIND` line** in the
  buffer. A kill between leaves the heading listed as here
  without its line: no trash is offered, and
  `techo-sync-enrol` puts the line back, in an archive file
  too, only where the ID has a record there.
- **The shell was written before its tests** (the builder's
  word). The review broke the guards by hand: all held but two
  refusals with no test, which have one each now.
- **The review:** no lost or overwritten text, no create, no
  double send. One medium, in older code the attach reaches:
  keeping said "nothing is sent" and sent a move. Fixed, with
  six smaller ones.
- **Gaps:** enrol's line-back guard in an archive file has one
  mutant for the whole guard, none for its three conditions.
  The gate took 3,847 s (1,462 + 179 + 2,206), over the hour,
  on a machine another session was loading.
- 32 new ERT tests (2,037); the shell's mutants are 1,756,
  1,752 killed. The round trip has 780 checks; the attach
  phase is in no kill trip.

### M3 slice M3e8b: the keys phase (2026-12-26)

- **The key commands meet a real server** (D14), in a last
  phase of the round trip, `techo-e2e-keys`: the listing shows
  no secret and marks this client's key; a rotation leaves the
  old secret refused and the new one used; a key revoked
  elsewhere is dropped for good at its `401`, the edit kept,
  and sent once after a login; logout revokes, and an edit
  saved while logged out goes once after a login. 19 checks,
  on both transports.
- **The real server showed no bug** in a key command.
- **In no kill trip.** A kill between the server's regenerate
  and the store's record costs one password login and no text
  (an ERT test, with the kill before and after the secret is
  saved).
- **A Task command answered `200` and not made rests refused
  after one request,** as M3e8a's steps and moves do; so does
  one answered with no status. A save behind it, a keyword
  alone or a parent alone, is told and names the step that is
  refused.
- **After a rotation the person is told** which login line to
  remove where the secret's store cannot delete it.
- **The review:** nothing blocking; two mediums on words (a
  parent saved behind a refused command was told its "move is
  refused"; a keyword-only save there was silent), fixed.
- **One guide gap, for the owner:** "Revoked keys stay in the
  list, with `revoked` set." The client is right either way.
- **Known,** in [one-note.md](one-note.md): a `200` at a
  revision not above the one sent on is accepted; a coded
  `400` to a Task command stops the Note.
- 9 new ERT tests (2,005); the shell's mutants are 1,725,
  1,721 killed. The round trip has 772 checks.

### M3 slice M3e8a: the small lifecycle rules (2026-12-26)

- **M3e8 is cut in two:** the lifecycle rules here; the keys
  phase (D14) is M3e8b's; the coverage table stays the
  exit's.
- **D8: an edit brings an archived node out.** Any save that
  sends the replace on a node archived on the server, outside
  an archive file, sends the replace and then one `unarchive`.
  The person's own later `techo-archive` wins. An edit in an
  archive file stays archived, as in M3e7.
- **D9: a held edit goes by itself.** An edit held because the
  node is trashed is sent, on its old base, when the feed shows
  the node out of the trash. The stored base does not move
  until an answer or a read moves it.
- **One rule for when a wish ends,** in one place
  (`techo-sync--life-judged`, from `techo-sync--put-settled`):
  a wish is judged only at rest (nothing out, no head read
  under way, no read owed after a restore) and ends when the
  base shows what it asks; `untrash` ends in any state but
  trashed. It came from the reviews: three older cases where a
  step asked for was dropped at another's `412`, or kept and
  sent later.
- **Answers that are not Techo's rest, never loop:** a step or
  a move answered `200` and not made rests refused after one
  request; a `200` with no revision is not taken; a `DELETE`
  answered `200` is a timeout. A coded `400` rests refused,
  with cancel. A save behind a refused step is held, told and
  listed.
- **Three reviews.** The first: four mediums and no lost text.
  The second found nothing broken and the three older cases.
  The third found the rule's own regression (a restore learnt
  while a step is out), fixed and tested.
- **For M3e8b:** a Task command answered `200` with the old
  status repeats without limit. **Known,** in
  [one-note.md](one-note.md): a second wish cannot be taken
  back while a step is out; a `409 request_id_reused` to a
  step stops with no cancel.
- 29 new ERT tests (1,996); the shell's mutants are 1,723,
  1,719 killed. The round trip has 749 checks.

### The server pin moves to `99c8f03` (2026-12-26)

- **One PR on the server's `main` (#63): the guide, and the
  export's reference client.** It answers the three gaps sent
  2026-12-25. The guide now says:
  - a `409 wrong_state` on a node's own routes is final when
    the `If-Match` was a revision the server gave. A link's is
    not: an end can come back from the trash. That is narrower
    than asked, and it is what the client does: a link refused
    `wrong_state` is held, not dropped;
  - a node deleted after the backup is a node again after a
    restore, under the same id;
  - every refusal of Techo's has a `code`, on `move-children`
    and a tag's `rename` and `remove` too. A `4xx` without one
    is not Techo's. A `code` alone does not prove the answer
    is Techo's: one direction only.
- **The client is unchanged.** What a node's final
  `wrong_state` lets it drop is M3e8's to weigh.
- **One trace file changed, the first since `6c2d7a1`.** The
  reference client takes a node's `wrong_state` as final, so
  `depth-trash-purge.json` differs in the end of five traces,
  in that client's belief alone (`unknown` to `never`). It was
  exported at the pin and is held; the other 25 held are the
  same byte for byte. All 26 replay: every right trace agrees.
  Run, not reasoned.
- 10 citations renumbered, none by hand.
- **Checked at the pin:** both server probes; the trace
  replay; `make check-slice`, 1,123 s; the round trip, 162 s
  (748 checks); the two shorter kill trips, 1,887 s (137 and
  160 points). Not run: the merge kill trip and the breakages.

### M3 slice M3e7: archive in the shell (2026-12-26)

- **`org-archive-subtree` archives the Task on the server** once
  the file it left is saved. An edit in the archive file syncs
  and the node stays archived; the heading moved back
  unarchives it. `techo-archive` and `techo-unarchive` do the
  same for a Note, whose file stays where it is.
- **An archive file is read under its source file's context**,
  a re-key in it included: a `CANCELLED` Task re-keyed there is
  created closed, under its own title, and then archived.
- **Org's own whitespace is no edit.** A person's change of
  only trailing blank lines or tag spacing in an archive file
  is not sent either; it travels with the next real edit.
- **Four reviews and five fix rounds, nearly all on one thing:
  an archive undone, which leaves Org's copy in the archive
  file.** The rules that came of it: the mark `:archiving` ends
  only when the destination no longer holds the heading; F
  saved with the heading in both files holds the node and says
  what to do; a copy made at one revision is not sent over a
  newer one but goes to a review (`:archiving-from`,
  `:old-copy`); a second archive keeps the older copy's mark;
  an old copy's link lines ask for nothing.
- **Known limits of an undone archive**, in
  [one-note.md](one-note.md): a copy with no mark (pasted by
  hand into a file not enrolled, or a kill before Org's hook);
  an edit in F never sent when the heading is cut; a link made
  after the undo missing from the older copy's lines; one
  needless review.
- **A fix broke something twice** (round 1's `:archived-to`
  rule lost real archives; round 3's check ran only at a save
  an undo never makes). Each was caught by the next review on
  the fix alone: a fix that changes what is sent is reviewed
  again, narrowly.
- **For M3e8:** a lifecycle step answered `200` with the node
  left in its old state is asked again at once, with no limit
  (a server breaking the contract; M3e4's path).
- **Two traps** in [traps.md](traps.md): the mutation runner
  took a kill under `ert-info` for an error (fixed, with its
  own test); a test helper that answers until nothing is out
  ran for 14 hours under one mutant (it now stops after a
  fixed number of answers).
- 63 new ERT tests (1,967); 29 mutants, all killed. The 0k
  kill trip has 137 points.

### M3 slice M3e6: archive, pure (2026-12-25)

- **Pure code only: no hook, save or command calls it yet.**
  Five functions for M3e7: a file's archive files
  (`techo-note-archive-files`), where a heading is now, the
  step that means (`techo-sync-archive-step`), the words for a
  heading held, and an archived heading read under its source
  file's context.
- **The change, not the place.** A heading that left F for one
  of F's archive files wishes `archive`; one back in F wishes
  `unarchive`. One that only sits in an archive file, is
  edited there, or was archived from the server wishes
  nothing. Found in more than one place, it is held.
- **`take-back`, from the review:** a wish not yet sent is
  taken back when the heading is found once where it started,
  whatever the server's state and whatever other step is out.
  Before, the archive went later with the heading back in F.
- **An archive file is read under F's context**, so a
  `CANCELLED` Task is closed where the archive file has no
  `#+TODO:`. `ARCHIVE_*` in the node's own drawer stays local.
- **The lookup was held to real Org on about forty locations**
  (the review's run). Three settings it does not see fail
  safe: `#+SETUPFILE:`, `org-global-properties`, `:ARCHIVE+:`.
- **Left for M3e7, in [one-note.md](one-note.md):** Org's own
  edits that would send a `PUT` nobody made (blank lines, tag
  realignment, indentation, `org-archive-mark-done`); a wish
  made before the create is answered; a keyword changed in the
  archive buffer read as title text; the record's file moved
  in the same commit as a step of nothing; never an offer to
  trash a heading the lookup cannot see.
- 14 new ERT tests (1,904); 17 mutants, all killed.
- **Seen once, not explained:** in the builder's quick mutation
  run the test Emacs for one older mutant stopped after 15
  specs, at the first transport spec. It ran whole three times
  after, and the gate's run did not meet it.
- **Checked:** `make check-slice`, 1,030 s; the round
  trip, 160 s (738 checks); both kill trips, 1,653 s (118 and 160 points).
  **Not run:** the merge kill trip, `make check-models`, the
  breakages whole.
- **Agents (Opus):** the builder, 307k tokens over two rounds;
  the review, on forty Org cases. The fix round was read by
  the session, not reviewed again.

### The server pin moves to `913a884` (2026-12-25)

- **Four PRs on the server's `main` (#59 to #62), no server
  code.** #61 and #62 are the server's CI and its image. #59 and
  #60 answer the nine guide gaps on props sent 2026-12-23. The
  guide now says:
  - `props` is always an object, `{}` when a node has none,
    whole on a node, in the list, in a feed item's `node` and
    on a revision;
  - only three things differ between sent and stored: the order
    of members and of a map's entries, a member left out at its
    default, and `"@type"`;
  - `props` sent back exactly as an answer gave them are stored
    unchanged;
  - a name given twice is a `400`, at any depth;
  - a number is whole, in digits alone, and below 2^53: 2^53
    itself is refused, where our sentence had said "at most";
  - a Task's `status` and `closed` are set at its create and
    after that only by `done`, `wontdo` and `reopen`; an answer
    shows `status` always and `closed` while the Task is closed.
- **The client is unchanged.** It holds no number range of its
  own, and a create's answer is trusted as it comes
  ([note-create.md](note-create.md), "Agreement").
- **Still gaps, sent to the server session 2026-12-25** (the
  owner's word): a `409 wrong_state` with the echo is final; a
  node deleted after the backup is there again after a restore;
  an answer to `move-children` or a tag's rename or removal
  with a JSON `code` is Techo's. None is in the guide at the
  pin.
- 14 citations renumbered; one read by hand (`api.md:614-623`,
  its text extended, still what is cited).
- **Checked at the pin:** both server probes; `make
  check-slice`, 1,102 s; the round trip, 160 s (738
  checks); the two shorter kill trips, 1,683 s (118 and 160 points). Not run:
  the merge kill trip and the breakages (no server code
  changed).

### M3 slice M3e5: a folder's purge in the shell (2026-12-25)

- **`techo-purge` on a Project or Journal asks once and runs
  the compound:** untrash if it is trashed, `move-children` to
  its parent until none moves, trash, `DELETE`. The phase is on
  the record (`:life-folder`); a restart goes on from it and
  never asks again.
- **The rule for an irreversible wish was in the brief this
  time:** the wish lives only while the folder's base holds
  what was asked, in the state and at the revision our own
  steps left. Anything else drops the rest, sends no `DELETE`
  and tells the person once what was done so far. Neither
  review found a delete or a move nobody asked for.
- **No `DELETE` unless the last call answered `moved` 0 and
  `left` 0.** Nodes left over, or a `DELETE` refused
  `has_children`, are the review `has_children`: resolve goes
  on, cancel drops the rest and sends nothing.
- **`move-children` carries no request ID**, so a lost answer
  is assumed neither way: the call goes again, and each child
  held here is read again.
- **A child's unsent edit** meets a `412`, is merged on the
  head under the new parent and sent once.
- **The first review found the folder stuck for good** on a
  `412`, `404` or `400` to the call: the tests decoded those
  answers and never sent one through the transport. Now the
  shell takes them by hand: a `412` reads the head, which
  drops the wish; a `404` is never taken as purged, the
  folder is read; anything else rests refused, with retry or
  cancel. A stalled call can be cancelled.
- **Refused before the question:** a folder whose parent is in
  the trash, gone, or not synced here.
- **Known, for M3e8, in [one-note.md](one-note.md):** a head
  read after a `412` that answers `404` stops the node in
  generic words; a coded `400` to a trash, untrash or `DELETE`
  stops with the step out and no cancel; a `404` to the
  compound's untrash or trash leaves false cancel words. All
  three are older than this slice.
- **A guide gap, for the owner:** "An answer to
  `move-children`, or to a tag's rename or removal, that
  carries a JSON `code` is Techo's; a 4xx without one is not."
  These routes take no request ID, so there is no echo to tell
  by. Today a 4xx with a code is Techo's and any other is sent
  again.
- 31 new ERT tests (1,890); 8 mutants, all killed; 10
  re-pointed.
- **Checked:** `make check-slice`, 1,078 s; the round
  trip, 166 s (738 checks); both kill trips, 1,708 s
  (118 and 160 points). **Not run:** the merge kill trip,
  `make check-models` (no model or table changed), the
  breakages whole.
- **Agents (Opus):** the builder, 894k tokens over three
  rounds; the first review, 327k and 18 minutes; the second,
  228k and 10 minutes. The last, small fix round was read by
  the session, not reviewed again.

### A server address with a path (2026-12-24)

- **`techo-sync-server` may carry a base path**, such as
  `https://kishu.lan/techo`, for a reverse proxy that strips
  it. The owner asked for it 2026-12-24; it is no M3e slice.
- **A path mostly worked before:** one function builds every
  request URL. Two or more slashes at the end built a broken
  URL; that is fixed. A slash at the end does not change where
  requests go, but any change to the address needs a login
  (I6).
- **Refused at login now**, in words that do not repeat the
  address: a user name or password, a query, a fragment, a
  character a path cannot hold, a `.` or `..` segment.
- **Keys stay stored by host, port and user:** one Techo per
  host and port. Recorded in [identity.md](identity.md).
- **`Location` is never read.** In the prefixed round trip 74
  answers named `/v1/nodes/ID` without the prefix and no
  request left the prefix: the proxy strips and forwards, no
  more.
- **The review found two older faults, fixed here.** url.el
  followed a `301`, `307` or `308` and sent the body again, a
  login's password or a Note's text, to the host `Location`
  named. And curl took `{a,b}` in the address as two requests,
  each with the key. The client now follows no redirect and
  curl runs with `--globoff`.
- **The round trip runs under a prefix:** `make check-e2e
  E2E_PREFIX=/techo`. Its proxy answers `404` outside the
  prefix and the run fails on any such request. The kill trips
  do not take a prefix. The gate does not run the prefixed trip.
- 8 new ERT tests (1,859); 4 mutants, all killed. None for the
  address refusals: they guard no text.
- **Checked:** `make check-slice`, 1,096 s; the round trip,
  164 s (727 checks), again under `/techo`, 162 s,
  and by curl, 174 s; both kill trips, 1,613 s.
  **Not run:** the merge kill trip, `make check-models`, the
  breakages whole.
- **Agents (Opus):** the builder, 345k tokens over two rounds;
  the review, 128k and 8 minutes. The fix round was read by the
  session, not reviewed again.

### M3 slice M3e4: trash, untrash and purge in the shell (2026-12-24)

- **Three commands:** `techo-trash`, `techo-untrash` and
  `techo-purge`, and `t` and `u` in the missing list. A command
  commits a wish and sends nothing; the pump freezes the step
  with its request ID, commits, and only then sends the `POST`
  or the `DELETE` with `If-Match`.
- **A trashed file node's file moves to `NAME_trash` and
  back**, by M2d1's move. A trashed heading stays where it is.
  An edit made in the trash is held; after our untrash it goes
  on the untrash's revision, never before its answer.
- **Our purge ends the record Purged and keeps the text.** The
  file leaves the enrolled list; a heading loses its
  `TECHO_KIND` line by the guarded write. A purged record is
  never offered a re-key, takes no feed item, and a file still
  holding its ID is refused in words.
- **The first review found three purges nobody asked for**
  (no local text lost; the server's copy deleted): a "no" after
  an earlier "yes" left the first wish; a wish outlived the
  node leaving the trash and fired at the next trash; the
  content was hashed after the question, so text that arrived
  while it was open was deleted.
- **The rule since (the owner's question of 2026-12-24,
  answered by it):** a purge wish lives only while the stored
  base is trashed and holds what the question was asked of,
  and until the person cancels. Anything else drops it at the
  commit, and the person is told once that nothing was
  deleted. A second purge is refused before any question; a
  purge is refused while a trash or untrash of ours is
  unanswered; a node purged elsewhere drops the wish.
- **The second review tried to break the rule and could not:**
  every write of a stored base passes the settle before the
  next send. It found two smaller faults, fixed: a `DELETE`
  sent for a node already purged elsewhere, and the "not
  purged" words said two or three times.
- **Known, in [one-note.md](one-note.md):** an untrash or a
  purge that must pass an edit held for the trash, while a
  newer trashed revision waits, waits for ever (for M3e8); a
  purge's `409 has_children` is set refused by hand, with no
  queue row; the purged record stays in the store.
- 31 new ERT tests (1,851); 18 mutants, all killed.
- **Checked:** `make check-slice`, 1,121 s; the round
  trip, 164 s (727 checks); both kill trips, 1,599 s
  (118 and 124 points). **Not run:** the merge kill trip,
  `make check-models` (no model or table changed), the
  breakages whole.
- **Agents (Opus):** the builder, 939k tokens over three
  rounds; the first review, 224k and 10 minutes; the second,
  289k and 17 minutes. The last, small fix round was read by
  the session, not reviewed again.

### M3 slice M3e3: the lifecycle steps, pure (2026-12-24)

- **Pure code only: no command sets a wish yet.** Trash, untrash,
  archive, unarchive and purge are queue steps: the wish
  (`:life`) rides the Note's view after the content slot, the
  move and the Task command; `techo-sync-life-request` builds
  the `POST` or the `DELETE` with `If-Match`, the request ID and
  the mark. A `DELETE`'s `204`, its replay and an echoed `404`
  all end Purged.
- **The queue table is regenerated, 516 to 521 rows:** five
  added, eight changed in guard only, none removed, no next
  state or effect changed (the review checked it row by row).
  Five `not-found` rows now refuse keys they took and three take
  keys they refused; none is reachable, and
  [operations.md](operations.md) says why.
- **One new tabled exploration** (a Task command racing a peer's
  edit, trash and purge: 2,603 states), and the re-key
  exploration is now walked. The nine keys M3e0 found have rows;
  the gaps list and its check are gone, since no run is untabled.
- **A save on a Dead node has its queue row**; the export's
  excuse is deleted. Production gives the queue no save.
- **A move request refuses a step that is not a move**, so a
  lifecycle step cannot go out as a move to the top level.
- **The review found nothing reachable today.** What M3e4 must
  do when it connects the commands is listed on its line in
  [milestones.md](milestones.md#m3e-lifecycle-archive-purge-and-re-key).
- **For the owner, asked 2026-12-24:** after a `412`, a purge
  goes again whenever the head is still trashed, whatever its
  content, so it can delete a peer's edit made in between.
  Recommended: ask again when the content changed.
- 26 new ERT tests (1,820); 16 mutants, all killed.
- **Checked:** `make check-models`, 1,306 s, and the whole
  operations suite, 149 of 149 (the builder's runs). `make
  check-slice`, 1,075 s; the round trip, 162 s (716 checks); the
  two shorter kill trips, 1,273 s (118 and 84 points). Not run:
  the merge kill trip, the breakages. One review, one fix round;
  the fix round was not reviewed again.

### M3 slice M3e2: re-key and keep-local in the shell (2026-12-24)

- **The commands:** `techo-rekey` and `techo-keep-local` at point
  (a file node, a Task or Contact heading), and `k` and `l` on a
  purged row of `techo-missing`
  ([one-note.md](one-note.md)).
- **The hold (D4):** no write goes for a node offered the choice,
  a resend and a retry among them. Once chosen, re-keyed or kept,
  no request at all, and a late answer is passed over. A node
  only offered is still read at a start again: a restore can
  bring it back.
- **A re-key is three steps:** the intent with O's mark and its
  slot retired; the guarded write of `TECHO_ID: N`; the
  acknowledgement, which makes N's create from the file as
  written. Recovery goes by the drawer. A save in the window is
  nobody's, and reaches N.
- **A write's echoed `404 not_found`** sets `:write-not-found`;
  that Dead is no stop, the person is told the choice, and it is
  a row in `techo-missing`.
- **Refused, with words:** a forget while a re-key is unfinished;
  a second file holding a re-keyed ID; a promotion into a file
  mid-re-key; a re-key while the ID is in two files.
- **Two reviews.** The first found no text lost or overwritten,
  and three sends against the choice, each reproduced: a retry
  sent a kept node; a forget mid-re-key still made N; an old
  copy of the file sent a create under O. The fix held every
  request of a held node; the second review showed that also
  stopped the read that notices a restored node, and the read is
  back for a node only offered. The second fix round was not
  reviewed again.
- **Known, recorded in one-note.md:** a file deleted mid-re-key
  leaves an intent nothing abandons until the file is back; a
  re-keyed Note file renamed is refused until renamed back;
  `[[id:N]]` does not resolve and a promotion out of a re-keyed
  Note is refused (M4b); O's retired record stays in the store.
- **Trap:** eleven assertions passed on a count of zero
  ([traps.md](traps.md#a-test-asserted-a-count-and-zero-is-true)).
- 28 new ERT tests (1,794); 29 shell mutants added, all killed;
  the round trip has 716 checks (from 693), the trash kill trip
  84 points (from 56).
- **Checked:** `make check-slice`, 1,073 s, on its second run:
  the first failed on a store mutant whose site the forget
  refusal had moved (`forget-not-one-event`, re-pointed and
  killed alone). The round trip, 166 s (716 checks); the kill
  trips, 1,836 s: 118 and 84 points, and the merge trip sampled,
  45 of 133. Not run: the breakages.

### M3 slice M3e1: re-key and keep-local, pure (2026-12-24)

- **Pure code only; the shell still refuses every `TECHO_ID`.** No
  production caller passes `:index` or calls the new functions.
- **The projection** takes a `TECHO_ID` only for the pair a re-key
  index names (`:index` config); with no index nothing changes
  (the review compared 108 inputs before and after).
- **The write** (`techo-note-rekey-text`) adds the one
  `:TECHO_ID: N` line after `:ID: O`, every other byte kept, for a
  file node or a heading, and reads its own result back.
- **Recovery** (`techo-note-rekey-recover`) decides by the drawer:
  N there, acknowledge; no line, write again; another ID, or O
  twice, stop and name it. It honours the intent's shape.
- **The offer** (`techo-sync-rekey-offer`): on `:purged`, or Dead
  with `:write-not-found`; never on `:gone` alone or Dead by a
  read; only while something is unsent; keep-local alone for a
  re-key's own N (no chains) and for a node that is not Org.
- **A finished Task stays done at a re-key:** N's status is the
  file's keyword, not the last agreed version.
- **The review found no way to lose, overwrite or send text
  twice.** Fixed from it: a clean purged node was offered; a
  re-key's N was offered a re-key the write refuses; recovery
  guessed file or heading from the text; one check no test could
  fail; three guards with no mutant.
- 9 new ERT tests (1,766); 15 shell mutants, all killed.
- **Left for M3e2:** set `:write-not-found`, `:rekey-of` and
  `:kept-local`; thread `:index` through inject, new-id and the
  read-only spans; retire O's slot and any request out at the
  choice. **For M3e4:** our own purge is never offered a re-key.
- **Checked:** `make check-slice`, 996 s; the round trip, 159 s
  (693 checks); the two shorter kill trips, 1,008 s (118 and 56
  points). Not run: the merge kill trip (no shell code changed).
  One review, one fix round; the fix round was not reviewed again.

### M3 slice M3e0: the model and the contract (2026-12-24)

- **M3e is planned and decided** (the owner, 2026-12-23): eleven
  slices, D1 to D16 as recommended, A1 to A7 as assumed
  ([milestones.md](milestones.md#m3e-lifecycle-archive-purge-and-re-key)).
- **No production code.** `techo-machine.el` is not regenerated.
- **Re-key and keep-local are in the operations model**
  ([operations.md](operations.md#re-key-and-keep-local-m3e0)): two
  events, four named specs, one exploration (3,626 states, 8,302
  transitions, under a second), not tabled. A save on a Dead node
  is taken and sends nothing; a re-key carries the latest one.
- **The records are re-cut to the decisions:**
  [incoming.md](incoming.md#purged-with-unsent-edits-re-key-or-keep-local)
  (D1, D2, D4), [body-contract.md](body-contract.md#delete-and-archive)
  (D7), and the scan prototype no longer skips `_archive` files.
- **Nine queue keys the tables have no row for** are met by the
  re-key exploration alone; `make test` holds the list
  (`QUEUE_UNTABLED_GAPS`), watched failing with one dropped.
  Production cannot reach them today: one request is on the wire
  and is answered once. M3e3 gives them rows.
- **One key is excused by name** (`QUEUE_UPLOAD_SAVE`): a save on a
  Dead node, which the upload table has a row for. The excuse was
  watched not taking a key with one more effect. M3e3 decides
  whether the queue table gets the row.
- **The review found one way to lose text in the model's own
  rule:** its "latest save" was the save at death, and a spec
  asserted the stale text. Fixed in the model, the spec, and the
  end check, which now reads the script's last save. Also fixed:
  the offer's feed clause was unmodelled, a check had no mutant,
  and six record contradictions.
- **Checked:** `make test` 1,757; the lint; 154 specs; the whole
  operations mutation suite, 149 of 149 killed (1,096 s); `make
  check-models` (1,217 s); `make machine-traces` (942 s); `make
  check-slice` (996 s). Not run: the host's round trip and kill trips (no
  production code changed).
- **For M3e1, asked of the owner:** a finished Task re-keyed takes
  its status from the file's keyword, not the last agreed version.
- **Guide gaps for the owner, from the plan:** a `409 wrong_state`
  as final; a restore that brings back a deleted node.

### The server pin moves to `4891289` (2026-12-23)

- **One guide PR on the server's `main` (#58), no server code.**
  The guide now says:
  - a link's `PUT` answered `404` is final once both ends were
    seen, and a `400` is final for every copy of a request;
  - a `404` is Techo's only with the code `not_found` or
    `unknown_request`; another's does not say a node is gone;
  - a deleted node's ID stays in use, a `412` to a create;
  - a read sent after a changes answer sees every change up to
    its `latest.seq`, under the same mark;
  - a `link` member is on every `link` and `unlink` item and no
    other, and every `null` one comes before the first that names
    its edge; following a links list's `next` always ends;
  - a content type is stored character for character, and a body
    sent back unedited keeps the type string that was read.
- **The client is unchanged.** Nothing above is relied on yet;
  where a rule lets the client do less (a link's `404` and a
  `400` as final, a proxy's `404`), M3e's plan weighs it.
- 16 citations renumbered; one read by hand (`api.md:171`, its
  text extended, still what is cited).
- **Checked at the pin:** both server probes; `make
  check-slice`, 1,007 s; the round trip, 160 s (693 checks); the
  two shorter kill trips, 1,018 s (118 and 56 points). Not run:
  the merge kill trip and the breakages (no server code changed).
- **Past the pin already:** the server's branch
  `guide-props-forms` answers the Contact props gaps; not on its
  `main` yet.

### M3 slice M3d9: M3d's exit (2026-12-23)

- **M3d is done:** bodies that are not Org, links, and Contacts,
  also those made elsewhere, in eleven slices over two days
  ([milestones.md](milestones.md#m3d-contacts-bodies-that-are-not-org-links)).
  No production code changed in this slice; the breakage harness
  did.
- **The exit, each part passing** (the owner's option 2, on
  M3d8b's tree): `make check-slice` 1,027 s; the round trip
  159 s on url.el and 172 s on curl (693 checks); the 0k and
  trash kill trips 1,010 s (118 and 56 points); the merge kill
  trip, one point in three, 506 s. 2,874 s in all, 48 minutes.
- **The canary's, each passing:** `make check-canary` 3,702 s;
  `make check-e2e-breakages`, whole, 4,201 s (29 of 29 caught).
- **Four breakages had gone stale,** and the harness stopped in
  two seconds: their sites left `techo-sync.el` at M3d2 and
  M3d5, and no slice's gate runs the harness
  ([traps.md](traps.md#a-breakages-site-left-the-code-and-no-gate-said-so)).
  Each is re-pointed to plant its old fault at one site, and was
  judged alone before the whole run.
- **One was caught for the wrong reason.**
  `kills-merge-acknowledged-before-the-write` acknowledged with
  the file's hash, which is wrong for a heading: it failed the
  Task's merge at point 1, before any kill it is about. It now
  uses the node's hash and fails after a kill at point 15, for
  its comment's reason. `kills-merge-recovery-takes-the-head` uses the file's hash too; judged alone, it is caught for its own reason (the person's line lost, point 15).
- **The merge sweep's limit in the harness is an hour,** from
  twenty minutes: the merge trip is 133 points, and its
  baseline timed out. No breakage is easier to catch for it.
- **The breakages run without their baseline at an exit**
  (the owner, 2026-12-23): `make check-e2e-breakages BASELINE=0`,
  1,425 s, 29 of 29 caught, against 70 minutes with it. The
  baseline is the exit's own round trips and kill trips, just
  passed on the same tree; without them a kill is no evidence,
  and the run says so. The canary is 62 minutes, left alone.
- **`make check-slice` counts the breakages' sites** (the owner,
  2026-12-23): a second, and it fails in the slice that moves
  one. Watched failing with a site reworded.
- **Left:** `kills-cursor-before-the-items` is the store suite's
  `cursor-before-the-items` but for a comment line; a timed-out
  check leaves its Techo server running (seen once).
- **A flaky spec met CI at M3d8b**
  ([traps.md](traps.md#a-search-for-a-name-matched-a-random-id)).
- **The empty list and map check on props stays.** The guide
  refuses both ("Nothing is ever empty", a `400`); M3d7's
  "stricter than the guide" was wrong.
- **Sent to the server session** (the owner, 2026-12-23): the
  nine guide gaps on Contact props. **Next for the pin:** a
  slice of its own.
- **Under the gate:** the repair and its two baselines, one
  agent, 126 minutes.

### M3 slice M3d8b: Contacts made elsewhere arrive (2026-12-23)

- **Delivers:** a Contact made on another device is appended to
  `techo-contacts-file`, by the Task's arrival given a kind
  ([one-note.md](one-note.md#contacts-made-elsewhere-m3d8b)).
  The round trip makes one there, reads it here with members
  this client never reads, and edits it back. The 0k kill trip
  holds the arrival. No model, table or trace changed.
- **Reviewed once. No text lost and no kind in the other's file; found that 100 waiting Contacts dropped a Task that had to wait (each kind now bounded on its own), an older unpinned guard on a read's ID, and a round-trip check loosened too far. Fixed; the fix read, not reviewed again.**
- **Decided on the way** (told to the owner): one file named by
  both options takes the kind it is enrolled for; each kind
  waits 100 at most on its own; held props wait, unwritten.
- **Known and left:** a node forgotten with its file comes back
  at its next feed item (M3c8c's rule, seen in the round trip).
- **The gate:** `make check-slice` 1027 s; the round trip 159 s
  (693 checks); the two shorter kill trips 1010 s.
- **Under the gate:** build 65 minutes, its gate runs in them;
  fixes 18; review 16.
- **Evidence:** 1,757 ERT tests; six new shell mutants, each
  killed by name.

### M3 slice M3d8: Contact files in the shell (2026-12-23)

- **Delivers:** a Contact heading in a Contact file syncs: made,
  changed, merged, reviewed, undone and recovered as a Task is
  ([one-note.md](one-note.md#contact-files-in-the-shell-m3d8)).
  Props go whole and only when the block changed; the server's
  own form of them is acknowledged; props Emacs cannot write
  back hold the Contact. The round trip makes a Contact here,
  changes it there and resolves a review each way; two kill
  trips hold a Contact phase. M3d7's guard is gone. No model,
  table or trace changed.
- **Reviewed twice. The first review found a held Contact with an unsent edit stuck for good, three guards on props with no spec, a revision copy read unjudged, and empty props sent for a block taken out. The second found a refused create's props read back and a false review from an unreadable base. All fixed; the last round read, not reviewed again.**
- **Decided on the way** (told to the owner): a Contact file is
  also a Task file in the store; the wrong kind for its file is
  refused; no block keeps the props held last; the
  acknowledgment `(SENT . STORED)`; any float in the server's
  props holds the Contact; a `props-held` review ends by itself
  at a later version the client can hold.
- **Not as briefed:** a member Techo does not list is a `400` by
  the guide, so no `x-…` member makes the round trip; nested
  members the client never reads do.
- **Guide gaps on props,** M3d7's three and this slice's, went to
  the owner as one list.
- **A trap recorded:** the kill trip's check read a right request
  as unmerged.
- **Open with the owner:** the empty list and map check, now one
  line to drop.
- **The gate:** `make check-slice` 1288 s; the round trip 159 s
  (689 checks); the three kill trips, merge sampled, 1423 s.
- **Under the gate:** build 102 minutes, its gate runs in them;
  fixes 17 and 14; reviews 13 and 17.
- **Evidence:** 1,742 ERT tests; the new shell mutants each
  killed by name; M3d7's seven guard mutants removed.

### M3 slice M3d7: a Contact, pure (2026-12-23)

- **Delivers:** the pure core reads and writes a Contact heading,
  its props whole in a `:TECHO_CONTACT:` drawer
  ([one-note.md](one-note.md#a-contact-pure-m3d7)). Nothing a
  person can use yet: a guard keeps the shell refusing a Contact.
  No model, table or trace changed.
- **One review, two rounds. No text lost or sent. Two shell paths differed from main: JSON very large or very deep made the core signal, so a neighbouring Task lost its read-only span and an arrival failed; a Contact last in a capture file refused a promoted Task. One guard had no spec: a child heading's drawer read as the parent's props. Fixed, each with a spec; the new shell specs pass on main's code too. The fix round was not reviewed again.**
- **Decided on the way** (told to the owner): a block Emacs cannot
  write back exactly is refused and kept, not sent; the guard, as
  in M3d1 and M3d3.
- **Asked of the owner:** whether the empty list and map check,
  stricter than the guide, stays for M3d8.
- **Three guide gaps on props** go to the owner with M3d8's.
- **A trap recorded:** Emacs's JSON does not write back all it
  reads ([traps.md](traps.md)).
- **The gate:** `make check-slice` 1008 s; the round trip 159 s
  (671 checks); the two shorter kill trips 852 s.
- **Under the gate:** build 51 minutes, its gate run after; review
  33; fixes 14.
- **Evidence:** 1709 ERT tests; eighteen new shell-record
  mutants, each killed by name.

### M3 slice M3d6: the links view (2026-12-23)

- **Delivers:** `techo-links`, a read-only buffer of a node's
  links out, links in and links from held text
  ([one-note.md](one-note.md#the-links-view-m3d6)). The round trip
  shows a link made on the other device and a body `id:` link,
  with no request made for either. No model, table, trace or
  mutant changed.
- **Two reviews, three rounds. Neither found the view writing or sending. The first: a link re-made after a peer's removal still read "removed, take it out", and taking it out sent its `DELETE`; a node deleted on the server read as linked; a body Org cannot parse failed the command; the no-write spec could not fail. The second, on the fixes: a stamp outlived a restore's new numbering, and a memo in the record reader let a handler write stale records back. The stamp is dropped at a start again; the memo is gone. The last round was read by the lead, not reviewed again.**
- **Outside the view:** an edge's stamp, set where the shell puts
  an edge back and dropped at a start again.
- **Decided on the way** (told to the owner): the stamp, over
  asking for the feed after each link answer; no memo in
  `techo-sync-record`, the extra scan accepted.
- **The gate:** `make check-slice` 956 s; the round trip 158 s
  (671 checks); the three kill trips, merge sampled, 1258 s.
- **Under the gate:** build 25 minutes; fixes 21 and 9; reviews 17
  and 18.
- **Evidence:** 1690 ERT tests, 23 of them new; no mutants, by
  the rule: the view guards no text.

### M3 slice M3d5: edges from the feed, and the replay (2026-12-23)

- **Delivers:** links made or removed on any device are kept in
  the store, read from the feed and filled once by a replay from
  its start
  ([one-note.md](one-note.md#edges-from-the-feed-and-the-replay-m3d5)).
  The store's schema is 2, a schema-1 store upgraded in place.
  The round trip links each way and purges; every kill trip ends
  with the store's links equal to the server's. Nothing shows
  them yet. No model, table or trace changed.
- **Two reviews, three rounds. Neither found a way to lose text. The first: a proxy's bare `404` to a links read hid a live node for good; a replay page's `410` retried for ever; an old replayed item could outlive a newer read; a read stalled unsent; about ten guards had no spec. The second: the `410` fix looped with no poll between. All fixed, each with a spec. The last round was not reviewed again.**
- **Decided on the way** (told to the owner): the option
  `techo-sync-replay-limit`; a page's edges commit with its
  cursor; order by each edge's seq, not 0h's fence; the replay
  changes no record; removed edges keep a row.
- **Five guide gaps** went to the owner.
- **An older test leak fixed:** an M3a4 spec left the missing
  list open, and a restore spec failed when run after it.
- **The gate:** `make check-slice` 953 s; the round trip 157 s
  (664 checks); the three kill trips, merge sampled, 1242 s.
- **Under the gate:** build 122 minutes, its gate runs in them;
  fixes 16 and 12; reviews 25 and 17.
- **Evidence:** 1667 ERT tests; fourteen new shell mutants and
  five new store mutants, each killed by name.

### M3 slice M3d4: link steps in the shell (2026-12-23)

- **Delivers:** a member added to or taken out of
  `TECHO_MENTIONS`, `TECHO_RELATED` or `TECHO_BLOCKS` makes or
  removes a link at the save, offline and crash-safe
  ([one-note.md](one-note.md#link-steps-in-the-shell-m3d4)).
  **The done-when's "here to there" half runs** against a real
  server, with a link to a node trashed there held, then made at
  a retry. The 0k kill trip makes and removes a link (85
  points). M3d3's guard is gone. No model, table or trace
  changed.
- **Two reviews, three rounds. Neither found a way to lose a person's text. The first found a Note stopped for good by a link the server refused, links missed at a resolve, a link no file lists sent after a restore, and four guards no spec pinned; the second found a waiting link dropped unsaid by a restore, now refused as an unsent edit is, and a refused removal never told.**
- **An older fault fixed here:** forgetting a Note while its
  create was on the wire left a ghost record at the `201`, and
  the file never synced again.
- **Decided on the way** (told to the owner): a restored file
  asks to unlink nothing and drops wishes not yet met; a resolve
  takes the file's link lines; a refused link rests, the Note
  goes on; four tries with no answer, then stalled.
- **Until M3d5** links made or removed elsewhere are not seen.
- **The gate:** `make check-slice` 944 s; the round trip 158 s
  (651 checks); the two shorter kill trips 766 s.
- **Under the gate:** build 85 minutes, its gate runs in them;
  fixes 46 and 13; reviews 29 and 12.
- **Evidence:** 1,633 ERT tests; the new shell and queue mutants
  each killed by name; M3d3's nine guard mutants removed.

### M3 slice M3d3: edges, pure (2026-12-23)

- **Delivers:** the three link properties read as sets, and the
  edge core, a hand port of the model's edge record
  ([one-note.md](one-note.md#edges-pure-m3d3)). Nothing a person
  can use yet: a guard keeps the shell refusing a node that lists
  a link. No model, table or trace changed.
- **One review, two rounds.** The guard held on every path, old
  against new over 484 cases. In the core, not yet called: our
  own change seen in the feed after its answer was taken for a
  late copy, so a peer's undo in the same page would have been
  undone; a moot link was never asked for again; three guards
  had no spec (an unlink sent twice survived). Fixed, each with a
  spec and a mutant. The fix round touched the core only and was
  not reviewed again: M3d4's review reads it in use.
- **Decided on the way** (told to the owner): the guard, as in
  M3d1; upper-case members folded; the core asks for a read of
  the node's links when an item meets a request that is out.
- **Five guide gaps for links** went to the owner.
- **The gate:** `make check-slice` 903 s; the round trip 158 s
  (639 checks); the two shorter kill trips 731 s.
- **Under the gate:** build 62 minutes, its gate run in them;
  review 22; fixes 24.
- **Evidence:** 1,605 ERT tests; thirty-one new queue mutants
  and sixteen new shell mutants, each killed by name.

### M3 slice M3d2: a body that is not Org, in the shell (2026-12-22)

- **Delivers:** a Note or Task whose body is not Org syncs
  ([one-note.md](one-note.md#a-body-that-is-not-org-in-the-shell-m3d2)):
  a read-only block, never changed on the server, its fields
  syncing; `M-x techo-sync-revert-body`. **The done-when's
  Markdown half runs** against a real server, byte for byte, no
  final newline and trailing spaces kept. M3d1's guards are
  gone. No model, table or trace changed.
- **Three reviews, four rounds. The first found a replayed answer resting on the block read back, so the next save added a newline to the other app's body; the second and third found the keep's new block write resting on an earlier read, over an edited block and then over a file made Org. Each is fixed with a spec and a mutant. No other path sent anything but the server's exact body.**
- **The protection was settled by running:** a `read-only` text
  property. `delete-trailing-whitespace` skips it, so a save with
  it on the hook is not held. `C-c '` cannot write back.
- **Decided on the way** (told to the owner): the save is judged
  against `:agreed`, not `:base`; two spellings of the Org type
  are one; taking the server's version over an unsent edit
  discards it, as for Org, and says so; the revert keeps what it
  replaces on the kill ring.
- **A test deleted the builder's worktree** part way; restored
  from the branch, the macros fixed ([traps.md](traps.md)).
- **Four guide gaps** went to the owner: a body sent back unread
  may keep its stored type string; the type is kept character
  for character; the reading rule for any two types; a replayed
  answer has no body.
- **The gate:** `make check-slice` 925 s; the round trip 157 s
  (639 checks); the kill trips, the merge trip sampled,
  1160 s.
- **Under the gate:** build 130 minutes, its gate runs in them;
  fixes about 60, 43 and 7; reviews 24, 17 and 13.
- **Evidence:** 1,561 ERT tests; nineteen new shell mutants, each
  killed by name; M3d1's nine guard mutants removed.

### M3 slice M3d1: a body that is not Org, pure (2026-12-22)

- **Delivers:** the pure core reads and writes a body that is not
  Org as one read-only source block, and reads a content type by
  the guide's rule
  ([one-note.md](one-note.md#a-body-that-is-not-org-pure-m3d1)).
  Nothing a person can see yet: the shell refuses such a node as
  before. No model, table or trace changed.
- **The builder stopped on its own finding:** with the core alone
  merged, the shell would write a Markdown Note into a file and
  send its body back with a newline added. So this slice carries
  guards in the shell that M3d2 lifts.
- **Two reviews, three rounds.** No text lost, overwritten or
  sent, on about 2,300 calls for Org Notes against `main` and
  4,000 round trips of other bodies. The first found three shell
  paths the guards missed (promotion of a TODO with its own type
  line wrote both files, then stuck in review) and an error on a
  node with no type. The second found the fixes sound.
- **Decided on the way** (told to the owner): a body with no
  final newline is read with one; every merged slice is safe by
  itself, so the guards.
- **The gate:** `make check-slice` 896 s; the round trip 158 s
  (622 checks); the kill trips, the merge trip sampled,
  1,146 s.
- **Under the gate:** build 63 minutes, its mutation run in them;
  fixes 34 and 48; reviews 20 and 9.
- **Evidence:** 1,521 ERT tests; fourteen new shell mutants, each
  killed by name; the prototype's 84 specs and 163 mutants.

### The server pin moves to `99b1b40` (2026-12-22)

- **One guide PR on the server's `main` (#57), no server code:**
  the four gaps M3d's plan reported. An archived node links like
  any other; a replace may change `content_type`; clients write
  the bare type (`text/org`, `text/markdown`) and, reading,
  compare it before any `;` without regard to case.
- **The client is unchanged, and differs from the guide in one
  place:** it compares a content type exactly, so `Text/Org;
  charset=utf-8` from another client is not taken as Org. M3d1
  builds the guide's rule; the body contract's question 5 is
  re-cut there.
- 28 citations renumbered; one read by hand (`api.md:171`, its
  text extended, still what is cited).
- **Checked at the pin:** both server probes; the round trip, 157
  s (622 checks); the two shorter kill trips, 792 s; `make
  check-slice`, 859 s. Not run: the merge kill trip and the
  breakages (no server code changed).

### M3 slice M3d0: the contract re-cut (2026-12-22)

- **Delivers:** the body contract and its prototype no longer make
  a link from a body's `id:` links
  ([body-contract.md](body-contract.md#links-and-the-parent)).
  `mentions` comes from `TECHO_MENTIONS`. No production file,
  model, table or trace changed.
- **The review found the prototype's inject deleting a person's
  link property** when the value it was given carried no links.
  Production has no such code yet; M3d3 ports it, so it is fixed
  here with a spec and a mutant. Also fixed: a duplicate member
  gave two steps; a link to the node itself was accepted.
- **Decided on the way** (told to the owner): link steps are the
  difference from the last save whose steps were taken, not from
  the server's value. M3d3 pins it with a spec.
- **The operations model still makes `mentions` from the body.**
  Marked as superseded in [operations.md](operations.md#links-g),
  not changed.
- **The guide moved past the pin** the same day (the server's
  `99b1b40`): a content type is compared before any `;` and
  without regard to case. The plan assumed an exact match. The
  pin moves before M3d1.
- **The gate:** `make check-slice` 861 s, and `make
  check-prototypes` by hand. No round trip or kill trip: no
  production file changed.
- **Under the gate:** build 13 minutes; review 9; fixes 7.
- **Evidence:** the prototype's 83 specs; its 162 mutants, all
  killed.

### The canary after M3b and M3c (2026-12-21)

- **`make check-canary` failed** (60 minutes) in two frozen
  mutation suites, both since M3b, neither in production code.
  The prototypes, probes and explorations passed.
  - The operations model's spec of a move into a trashed folder
    (M3b1) had no mutant: `precheck-parent-trash-ignored` added.
  - `generator-event-facts-unnamed` survived: its split never
    runs on today's tables. Listed as equivalent, with the reason.
- **After the two fixes:** the two suites pass (20 and 8
  minutes), their records rewritten; `make check-records
  MODELS=1` passes. The other eight suites were not run again.
- **`make check-e2e-breakages`, whole, on the host:** 29 mutants,
  29 killed, 57 minutes.

### M3 slice M3c8e: the anchors' worst write (2026-12-21)

- **Delivers:** the worst write M3c8d allowed, 999 lines every
  one rewritten with local text among them, from 0.50 s to
  0.25 s (the owner asked, 2026-12-21). Placements unchanged.
  After the exit, with a slice's gate of its own.
- **The first design was wrong, and the review found it:** the
  tables whenever the lines fit their bound made the ordinary
  case, a long Note changed at both ends, nine hundred times
  slower (0.0002 s to 0.19 s for the match). Now Myers' diff
  runs first and the tables only when it gives up. The review
  found both matchers writing the same text on 4,000 Notes.
- **Not better:** a rewrite just past the distance pays for both
  (the 333-section fixture, 0.36 s).
- **The gate:** `make check-slice` 1,028 s; the round trip 157 s
  (622 checks); the kill trips, the merge trip sampled, 1,148 s.
- **Under the gate:** builds 11 and 11 minutes; review 4.
- **Evidence:** 1,499 ERT tests; no new mutant, no new guard.

### M3 slice M3c9: M3c's exit (2026-12-21)

- **M3c is done:** Tasks as headings, their commands, promotion,
  and Tasks made elsewhere, in twelve slices over two days.
  Items 21, 24 and 31 are built
  ([milestones.md](milestones.md#m3c-tasks-and-promotion)). No code
  changed in this slice.
- **The eight merge-sweep breakages are the canary's** (the
  owner, 2026-12-20): the exit runs `make check-e2e-breakages
  MERGE_TRIP=0`; the canary, on the host, runs them whole.
- **The exit, each part passing:** `make check-slice` 874 s; the
  round trip 156 s on url.el and 169 s on curl (622 checks); the
  kill trips, whole, 1,953 s on url.el (79, 56 and 112 points)
  and 989 s on curl; the breakages 1,854 s (21 of 21 caught).
  5,995 s in all, 100 minutes; no part over thirty-three.
- **Still past the hour in all.** The parts that grew are the
  kill trips: 247 points on url.el against 150-odd at M3b's exit.
  For M3d's plan: sample the 0k trip at the exit too, or cut the
  curl kill trips to a sample.
- **`make check-slice` is fifteen minutes,** from eleven at M3b's
  exit: left alone.
- **Decided by the owner on the way** (2026-12-21): a forgotten
  Task's words stay (take the ID line out, or delete the
  heading); a command that syncs a forgotten Task again is a
  candidate for M3e's plan.
- **Not run:** `make check-canary`; run after M3c8e (below).

### M3 slice M3c8d: Myers' diff for the anchors (2026-12-21)

- **Delivers:** a long Note with local text is written whatever
  lines changed, up to 1,000 lines removed and added
  ([one-note.md](one-note.md#local-only-text-m3c1), "The bound");
  and keep works in a prose review after a parent review was
  kept (M3b4b's known fault). No model, table or trace changed.
- **The new match is the old one, not a like one:** the two
  alignments equal the line tables' index for index over 86,000
  fuzzed cases, so no refusal was added or dropped inside the
  bound. The tables stay in the file as the tests' reference.
- **One review, two rounds. It found the new matcher equal to the old on 26,495 more cases, and two things: keep let through in a review restored, where F1 says it is refused; and rewrites the cell bound took refused by the distance bound. Both mended; no second review, since one fix only refuses more and the other widens a limit where the tables already wrote.**
- **Not done:** the merge keeps its line table; sharing the
  matcher would give the same merges and needs the bound's words
  and three mutants re-pointed.
- **The gate:** `make check-slice` 907 s; the round trip 157 s
  (622 checks); the kill trips, the merge trip sampled,
  1,145 s.
- **Under the gate:** build 42 minutes, its mutation run in them;
  review 11; fixes 14.
- **Evidence:** 1,497 ERT tests; three new shell mutants, each
  killed by name.

### M3 slice M3c8c: a Task from another device (2026-12-21)

- **Delivers:** a Task made on another device is appended to the
  capture file, once, crash-safe, and nothing is sent for it
  ([one-note.md](one-note.md#a-task-made-on-another-device-m3c8c)).
  Tasks the feed passes before a Task file is enrolled are
  remembered (100) and arrive at enrolment. No model, table or
  trace changed.
- **Three reviews, three rounds. The first found a forgotten Task coming back as a second copy when the enrolled file holding its ID could not be read as text, and a failed write that stranded a Task. The second found the same second copy by another road: a resumed append never asked whether the ID stood here. It also found no spec holding the lost-lock clause. The third found nothing.**
- **Decided on the way** (told to the owner): any unknown Task
  arrives, not only a new one; a forgotten Task does not come
  back, and its words say to take the ID line out (enrolling it
  again makes a new Task: tested); a kill between the marker and
  the append leaves the Task held, not appended.
- **The builder ran the whole quick mutation step** before
  handing back; the gate passed first time.
- **Seen, not reproduced:** a fixed node ID in a kill trip
  collides across its points, which share one server.
- **The gate:** `make check-slice` 1,098 s; the round trip 157 s
  (622 checks); the kill trips, the merge trip sampled,
  1,144 s.
- **Under the gate:** build 83 minutes, its mutation and kill
  runs in them; reviews 12, 11 and 5; fixes 13 and 19.
- **Evidence:** 1,487 ERT tests; twelve new shell mutants, each
  killed by name; the 0k trip at 79 points.

### M3 slice M3c8b: promotion in the shell (2026-12-21)

- **Delivers:** `M-x techo-promote`, its crash recovery, and
  `M-x techo-promote-abandon`
  ([one-note.md](one-note.md#promotion-in-the-shell-m3c8b)).
  **The done-when's second half runs:** a TODO promoted across
  two files against a real server, the Task's create before the
  Note's replace, and a kill after each of the promotion's
  commits and writes. No model, table or trace changed.
- **Three reviews, four rounds.** The promotion, its recovery and
  the order on the wire held in all three. The faults were at
  the edges of an attempt gone wrong: **text lost at abandon**
  (a twin heading line taken for the TODO, the only copy
  dropped); a Note stuck for good once its Task was forgotten;
  and, three times in three forms, **the link sent ahead of its
  Task** after an abandon (no wait set; a retitled link not
  recognised; an unreadable Note taken for missing).
- **Decided on the way** (told to the owner): a Task a Note waits
  on cannot be forgotten, and the way out is to put the TODO
  back; text abandon gives back goes to a new file beside the
  Note.
- **The merge kill trip was sampled** in this gate for the first
  time (every third point).
- **The gate failed twice before it passed,** both times in the
  whole quick mutation run. An older mutant showed promotion's
  recovery running on a store a lost lock had closed; the fix
  then masked two other lost-lock guards by checking the lock at
  every poll. It checks only when a promotion is open.
- **The gate:** `make check-slice` 1485 s; the round trip 158 s
  (615 checks); the kill trips 1108 s.
- **Under the gate:** build 92 minutes, its kill runs in them;
  reviews 15, 12 and 5; fixes 40, 38, 23, 8 and 7.
- **Evidence:** 1,455 ERT tests; thirty-eight new shell mutants,
  each killed by name; the 0k trip at 69 points.

### M3 slice M3c8a: promotion, pure (2026-12-21)

- **Delivers:** the cut, the intent and the recovery decision as
  pure functions
  ([one-note.md](one-note.md#promotion-pure-m3c8a)); a twin for
  every row of the probe's interruption table. The shell does
  not call them yet. No model, table or trace changed.
- **The review found one way to end with the TODO in both
  files:** a link to the TODO already in the Note was taken for
  promotion's own, so an uncut Note read as cut. It also found
  prose that would stop syncing (a drawer local in the Task and
  body in the Note), a link that Org could later delete, and
  file-wide settings carried into the capture file. Each is
  refused now.
- **Kept, against the document's row:** an edit elsewhere in the
  Note does not stop a promotion (told to the owner; the review
  agreed once tightened).
- **For M3c8b:** tell the person what `:made-local` names; a Task
  with blank lines after it projects them into its body at
  finalise.
- **The gate:** `make check-slice` 1155 s; the round trip 154 s
  (600 checks); the two shorter kill trips 549 s.
- **Under the gate:** build 40 minutes; review 16; fixes 18.
- **Evidence:** 1,405 ERT tests; twenty new shell mutants, each
  killed by name.

### M3 slice M3c7: a command's `412`, the review `status` (2026-12-21)

- **Delivers:** a command that meets a newer version is read and
  decided at once; different status changes on two devices are a
  review
  ([one-note.md](one-note.md#a-commands-412-and-the-review-status-m3c7)).
  Eleven more checks against a real server; the merge trip at 112
  points. No model, table or trace changed.
- **Two reviews, three rounds.** The first found the slice sound
  on every status triple and **a wrong command from M3c6:** keep
  in a prose review took the file's untouched keyword as the
  person's choice and sent a `reopen` over the other device's
  done. Keep now rebases the status. The second found that fix
  writing over a status the person had synced, after a restore,
  and two reviews alternating forever (older).
- **Decided on the way** (told to the owner): `C-u` in any review
  takes the server's status; after a restore keep sends the
  file's status.
- **The merge kill trip can be sampled:** whole 1,196 s, every
  third point 403 s. This gate ran it whole.
- **For a later slice:** keep refused after a kept parent review
  (M3b4b's); M3b4b's move stand-ins.
- **The gate:** `make check-slice` 1059 s; the round trip 153 s
  (600 checks); all three kill trips, whole, 1741 s.
- **Under the gate:** build 85 minutes, its kill runs in them;
  reviews 16 and 14; fixes 32 and 40.
- **Evidence:** 1,366 ERT tests; twenty-two new shell mutants,
  each killed by name.

### M3 slice M3c6: Task commands (2026-12-21)

- **Delivers:** a keyword change is sent as `done`, `wontdo` or
  `reopen` ([one-note.md](one-note.md#task-commands-m3c6)). **The
  done-when's first half runs against a real server:** a Task
  marked DONE while writes are held; on release one `done` goes
  and the other device reads it. No model, table or trace
  changed.
- **Two reviews, three rounds.** Neither found a wrong, doubled
  or misplaced command, a keyword written over, or lost text.
  The first found two ways a status was never sent: an edit's
  `412` with a status pending waited on the command, which waited
  on the merge; a command held for the trash never went when the
  untrash came with another change. The fix is the status rebase,
  pulled forward from M3c7. The second found the rebase sound and
  three stuck or silent cases around it.
- **A command's `409` meets no table row** and stops; the plan
  had it refused and kept. Reported, no row edited.
- **No third review:** round 3 only makes the client wait or
  speak in more cases.
- **The gate:** `make check-slice` 871 s; the round trip 154 s
  (589 checks); all three kill trips 1624 s.
- **Under the gate:** build 49 minutes; reviews 14 and 16; fixes
  29 and 28.
- **Evidence:** 1,329 ERT tests; sixteen new shell mutants, each
  killed by name; the 0k trip at 48 points.

### M3 slice M3c5: into a heading (2026-12-21)

- **Delivers:** a change from another device shows in the Task's
  heading; a `412` merges into it; undo, resolve and recovery
  work per Task
  ([one-note.md](one-note.md#into-a-heading-m3c5)). Ten more
  checks against a real server; the kill trips at 43, 56 and 102
  points. No model, table or trace changed.
- **Three reviews, three rounds. The first found text lost:** the
  file's context lines are outside a Task's subtree, so a drawer
  setting or `#+TODO:` line changed on disk without a save was
  never seen. A feed write then deleted a log drawer, stripped a
  keyword, and a merge sent a private log as body. **The second,
  on the fix,** found the new hold itself sending a log: a save
  took a cut write's own bytes as the person's edit under the
  changed context. It found the two loosened guards sound.
- **The third,** on the narrowed hold, found its argument sound
  and a gap older than it: the write was judged on one read of
  the file and made from a second. A write now reads once.
- **Decided on the way** (told to the owner): undo keeps the
  server's status; a Task with the same status on both sides is
  written; the context hold applies only when the Task reads
  otherwise.
- **The gate:** `make check-slice` 972 s; the round trip 151 s
  (576 checks); all three kill trips 1598 s. The merge
  trip grew to 102 points: to be sampled by the exit at the
  latest.
- **Under the gate:** build 105 minutes, its own kill run in
  them; reviews 18, 16 and 8; fixes 24, 22 and 18.
- **Evidence:** 1,300 ERT tests; twenty-one new shell mutants,
  each killed by name.

### M3 slice M3c4: Task files (2026-12-20)

- **Delivers:** a file whose enrolled headings are each a Task,
  created and replaced on its own
  ([one-note.md](one-note.md#task-files-m3c4)). One more phase
  against a real server; nine more kill points. No model, table
  or trace changed.
- **Two reviews, three rounds.** The first found no lost text and
  seven faults: a forget at a heading not yet saved un-enrolled
  the whole file; a deleted Task was sent after "nothing is
  sent"; an `identity` review with no way out; an edited ID sent
  as a second node; a `#+TODO:` change renaming Tasks on the
  server. The second, on the fixes, **found text lost:** a forget
  in a narrowed buffer deleted eighteen characters of a Task's
  body, and the Task was then sent. It also found the create's
  `201` dropping the new marks. Both are [traps](traps.md) now.
- **Decided on the way** (told to the owner): an edited ID is
  held, not created; a change of the file's context alone is
  held; forget outside every Task offers the Tasks no longer in
  the file.
- **No third review** of round 3; M3c5's review reads the same
  code.
- **The gate:** `make check-slice` 918 s; the round trip 152 s
  (566 checks); the two shorter kill trips 492 s.
- **Under the gate:** build 64 minutes; reviews 15 and 15; fixes
  28 and 26.
- **Evidence:** 1,252 ERT tests; eighteen new shell mutants, each
  killed by name.

### M3 slice M3c3: the node seam (2026-12-20)

- **Delivers:** about sixty sites that read, project, hash,
  inject or write a node's file go through one seam
  ([one-note.md](one-note.md#the-node-seam-m3c3)). No behaviour
  changed; no existing test was edited; no model, table or trace
  changed.
- **One new spec** holds the rule by reading the source.
- **Re-pointed:** twenty-two shell mutants and one breakage whose
  lines moved; each mutant run by name and killed by its recorded
  tests.
- **The review found no behaviour change.** It traced every
  request, store write, file write and logged line of the 833
  shell specs under the file before and after: the same. For
  M3c4: the rule does not yet name the trash's raw hash,
  enrolment or restore; two re-pointed trash mutants remove two
  guards where they removed one.
- **The gate:** `make check-slice` 659 s; the round trip 152 s
  (559 checks); all three kill trips 1355 s.
- **Under the gate:** build 34 minutes; review 22, run beside
  the gate.
- **Evidence:** 1,211 ERT tests.

### M3 slice M3c2: a Task heading in Org (2026-12-20)

- **Delivers:** pure functions that list a file's Task headings,
  read one, write one and splice it back
  ([one-note.md](one-note.md#a-task-heading-in-org-m3c2)). The
  shell does not call them yet. No model, table or trace changed.
- **The review found no way for inject and splice to lose a
  byte.** It reproduced four faults beside them: a new Task's
  body could change the file's keywords, so another Task read as
  another title and status; a heading enrolled over an Org ID
  that is not v7 was left managed and stuck; a CR sent as title
  text; a When of no form signalled.
- **C2 narrowed** (told to the owner): the file's own drawer
  settings are read, as Org inherits them.
- **For M3c4:** project only the Tasks whose bytes changed; send
  `closed` only for a finished Task; check a heading with
  enrolment's refusals before writing.
- **The gate:** `make check-slice` 839 s; the round trip 152 s
  (559 checks); the two shorter kill trips 444 s.
- **Under the gate:** build 52 minutes; review 17; fixes 22.
- **Evidence:** 1,210 ERT tests; fifteen new shell mutants, each
  killed by name.

### M3 slice M3c1: local-only text kept in place (2026-12-20)

- **Delivers:** clocks, log and clock drawers, logged notes and
  clocktables stay in a Note's file through every write, merge
  and undo, and are never sent
  ([one-note.md](one-note.md#local-only-text-kept-in-place-m3c1)).
  One more phase against a real server. No model, table or trace
  changed.
- **Two reviews; neither found a way to lose text in the write.**
  The first reproduced local text sent (the clock drawer, a note
  with two blanks after its bullet), a Note only clocked on that
  stopped taking versions, and words that offered two ways out of
  a review when moving a drawer was the fix. The second, run
  because the fix moved the agreement in two more cases, found
  that guard sound and one fault in the clock drawer: read before
  `org-clock` loaded, a customised drawer was body, and a version
  could replace its lines.
- **The bound is met sooner than planned:** see the section. The
  owner: ship, and Myers' diff as a slice before the exit.
- **For the owner, not built:** a command that merges again after
  the person moved local text; a setting changed between sessions.
- **The gate:** `make check-slice` 700 s; the round trip 151 s
  (559 checks); all three kill trips 1330 s.
- **Under the gate:** build 43 minutes; reviews 17 and 15; fixes
  24 and 11.
- **Evidence:** 1,172 ERT tests; six new shell mutants, each
  killed by name.

### M3 slice M3b5: trashed folders shown, and M3b's exit (2026-12-20)

- **Delivers:** a node under a folder in the server's trash is
  listed and told once, and stays active; refusals name the
  folder
  ([one-note.md](one-note.md#a-folder-in-the-servers-trash-m3b5)).
  One more phase against a real server. No model, table or trace
  changed.
- **The review found no way to lose text.** It reproduced two
  cases of false words: "untrash it" for a folder deleted on the
  server, and a folder told "on the server again" then held as in
  the trash. The second came from two judgements of "in the
  trash"; there is one now, and a create into such a folder is
  sent where it was held.
- **Breakages:** five had lost their sites to earlier slices and
  point again. Twenty-eight of the fifty-seven were a shell
  mutant's change byte for byte, checked by a script, and are
  cut: twenty-nine are left. Eight more share a guard with a
  shell mutant at another site or with another fault; kept.
- **M3b's exit, as the plan map now says:** the slice's gate with
  all three kill trips, curl for the round trip and the two
  shorter trips, and the breakages. The merge trip no longer runs
  on curl.
  `make check-slice` 675 s; the round trip 150 s on url.el and
  160 s on curl; the kill trips 1324 s on url.el and 471 s
  on curl; the breakages 2505 s. 5285 s in all, 88 minutes.
- **Past the hour in all,** though no one run was: the breakages
  took forty-two minutes with half of them cut, most of it the
  eight that run the merge trip's sweep. For the owner: cut or
  sample those before M3c's exit.
- **Not run:** `make check-canary`, owed once a milestone on an
  idle machine.
- **Under the gate:** build 41 minutes; review 14; fixes 8.
- **Evidence:** the exit, each part passing; 1,141 ERT tests; six
  new shell mutants, each killed by name.

### M3 slice M3b4b: a move's `412` (2026-12-20)

- **Delivers:** a move that meets a newer version is read and
  sent again with no stop; both devices moving a Note gives a
  review resolved either way
  ([one-note.md](one-note.md#a-moves-412-read-at-once-m3b4b)).
  Three more phases against a real server; the merge kill trip
  crosses a move's `412` (85 kill points). No model, table or
  trace changed.
- **Two reviews, neither finding a way to lose text.** The first
  reproduced a review whose two offered ways out both refused,
  and a question asked twice. The fix loosened a guard (taking
  the server's version over a move to make), so it was reviewed
  too.
- **The second review found a wrong request the fix had made:**
  the server's parent taken, then the server restored to the
  base, and the line Techo itself wrote was sent as the person's
  move. Fixed: such a request is marked, and a restore during its
  read is always a review. It also showed that "nothing reaches
  this" was false for a guard: an undone merge opened a review
  over a move still out. The undo is refused there now.
- **An M3b4a fault fixed:** the stand-in request had no ID, so a
  restore during the head read looked up an empty one.
- **Decided by the owner (2026-12-20):** a move behind an upload
  holding a given-up ID keeps waiting; no model change.
- **Left:** the no-op PUT after keep and a restore to the base; a
  create found landed under a third parent; five end-to-end
  breakages whose sites earlier slices moved (`make
  check-e2e-breakages` refuses until M3b5 re-points or cuts
  them).
- **Under the gate:** build 85 minutes; review 10; fixes 43;
  second review 14; fixes 22; the gate: `make check-slice`
  790 s, the round trip 150 s, the three kill trips on
  url.el 1320 s.
- **Evidence:** the gate, each part passing; 1,130 ERT tests;
  sixteen new shell mutants, each killed by name.

### M3 slice M3b4a: a Note's move (2026-12-19)

- **Delivers:** a parent change saved on a synced node is sent as
  a move; retry and cancel of a refused one
  ([one-note.md](one-note.md#a-notes-move-m3b4a)). Six phases
  against a real server. No model, table or trace changed.
- **The design changed in review.** The first build gave the move
  record a base and a stored target, and inferred the hand-back
  from "idle on another revision". A review reproduced seven
  faults from that: a retry after a restore put the Note back on
  its old revision and mark, and a write went on it; a cancel
  wrote the file and then said nothing was changed; a retry sent
  a parent the file no longer named. No body, title or tags could
  be lost. The move record now holds neither base nor target.
- **A second review of the redesign** found it sound, and
  reproduced a cancelled move sent again at once when the line
  had been put back outside Emacs. Fixed: cancel judges the file
  on disk.
- **The parent the feed last showed took four tries** across two
  slices. The rule that holds: always keep the newest shown, and
  compare with the base where it is used.
- **Where the shell goes past the tables:** the hand-over and the
  hand-back; a refused move dropped or re-pointed; a move put
  back at rest at a restore; a move's `read` handed to the
  upload's `checking`.
- **Left for M3b4b:** a move behind a given-up upload ID waits,
  with words; a late landing seen only by a head read is not
  told; a cancel whose event fails after its write is untested.
- **Under the gate:** build 45 minutes; review 18; fixes 22;
  second review 35; fixes 13; the gate on the last code: `make
  check-slice` 600 s, the round trip 149 s, the three kill
  trips on url.el 1125 s.
- **Evidence:** the gate, each part passing; 1,098 ERT tests;
  fourteen new shell mutants, each killed by name.

### M3 slice M3b3b: parents from the server (2026-12-19)

- **Delivers:** a move made on another device is written into the
  file; after a `412` a moved head is rebased and the edit sent
  once; upper-case parent IDs
  ([one-note.md](one-note.md#parents-from-the-server-m3b3b)). No
  model, table or trace changed. The upload trace test's `rebase`
  exception grew by two steps, where the model hands a moved head
  off and the shell now takes it.
- **Two reviews, neither finding a way to lose text.** The first
  reproduced four dead ends or false words: the person and the
  server choosing the same parent was refused as a move, at the
  merge and at the feed; a hand-off had no way out but forget; a
  review named the wrong parent. The fixes loosened two guards
  on what a write may take, so the fix round was reviewed too.
  That found the parent the feed last showed going stale after a
  move back, so a save was sent that could only meet a `412`.
  Fixed, with its test.
- **A killer lost and found:** a deleted test was the only killer
  of two older mutants. The builder now runs every mutant whose
  recorded killer it deleted or renamed.
- **From M3b1:** the operations suite's `precheck-kind-ignored`
  had no site; it points again. Every mutant in the fourteen
  suites has one site.
- **Left:** the gap for records of an earlier build, above.
- **Under the gate:** build 36 minutes; review 10; fixes 35;
  second review 7; the gate on the last code: `make check-slice`
  540 s, the round trip 118 s. The three kill trips on
  url.el, 1124 s, ran before the last one-line fix.
- **Evidence:** the gate, each part passing; 1,061 ERT tests;
  twelve new shell mutants, each killed by name.

### M3 slice M3b3a: parents at create (2026-12-19)

- **Delivers:** a new node filed under a Project or Journal: the
  create carries `parent` and waits for its parent's; five
  refusals at the save; the orphan; enrolment that sends at once
  ([one-note.md](one-note.md#parents-at-create-m3b3a)). B1, the
  done-when, passes against a real server, and so does a create
  found landed by lookup, owed since M3b1. No model, table or
  trace changed; the create trace exceptions `maker-parent` and
  `parent-save` are gone.
- **The review reproduced a way past the slice's own guard:** a
  save that moved the parent, told "not sent", was merged and
  sent by the next poll after a `412`, and a later feed write
  then took the parent line out. No body text was lost. The
  guard stood at the save and at resolve, not where a merge reads
  the file again. Fixed at the merge and at the agreement, for an
  edited kind too (M3b2's gap); thirteen places that read a file
  again were listed and judged.
- **Also fixed:** a parent changed after a refused create, then
  that create found landed, stopped the Note with no way out; a
  file naming itself, or two folders naming each other, waited
  for good with cancel refused; the orphan's words; two tests
  that could not fail; four that leaned on an answer no server
  gives.
- **Where production differs from the model:** a refused parent
  holds the save, where the model makes no record; the orphan is
  no review; a parent change while a given-up create may land is
  refused, where the model folds it.
- **Left:** nothing is said when a parent is lost, until the
  child's next save; an upper-case parent ID is refused.
- **Under the gate:** build 35 minutes; review 7; fixes 17; the
  gate `make check-slice` 647 s, the round trip 117 s, the three
  kill trips on url.el 1128 s.
- **Evidence:** the gate, each part passing; 1,041 ERT tests; ten
  new shell mutants, each killed by name.

### M3 slice M3b2: Projects and Journals as files (2026-12-19)

- **Delivers:** `project` and `journal` files on the Note's
  machines, top level; `C-u M-x techo-sync-enrol` asks the kind
  ([one-note.md](one-note.md#projects-and-journals-as-files-m3b2)).
  No model, table or trace changed: kind is data.
- **The review found no way for the kind or props code to lose
  text.** It reproduced an older fault: enrolling in a narrowed
  buffer put a second drawer mid-file, and the next save sent it
  as body text. Fixed.
- **An older limit, fixed:** a save of local text alone (a
  property of the person's; now a folder's `TECHO_AT`) left the
  agreed bytes stale, and the server's next change was held for
  good. Such a save now moves the agreement, when the Note is at
  rest. A settle after a restore, and an owed move to the local
  trash, take such a file as agreed too.
- **Words:** a held change says what to do; a kind edited names
  the resume; resolve no longer advises a forget there.
- **From M3b1:** two machine-suite mutants had lost their sites;
  both point again, and are killed. The gate does not run that
  suite.
- **Under the gate:** build 33 minutes; review 10; fixes 20; the
  gate `make check-slice` 579 s, the round trip 86 s, the three
  kill trips on url.el 1125 s.
- **Evidence:** the gate, each part passing; 1,014 ERT tests;
  four new shell mutants, each killed by name; 41 older ones
  near the change run by name.

### M3 slice M3b1: the missing rows, and a landed write read back (2026-12-19)

- **Delivers:** the queue table's missing rows, from two new
  explorations; a given-up write found landed read back and
  decided from; a create's echoed `412`, its lookups and review
  `identity` ([one-note.md](one-note.md#a-landed-write-read-back-and-a-creates-412-m3b1));
  the owner's decision 2 in the model and the core.
- **The first slice under the new gate.** Build 1 h 35; review
  9 minutes, before the gate; fixes 17 minutes; the gate, as it
  passed:
  `make check-slice` 572 s, the round trip 86 s, the three
  kill trips on url.el 1125 s.
- **The review found no way to lose text,** and reproduced two
  dead ends, both fixed: the `identity` review's way out gave the
  same ID again; a create found landed whose head was archived or
  trashed stopped for good. The tests answered a revision read
  with more fields than the server sends; a fixture in the
  server's shape replaced them.
- **The gate's first run failed on four older mutants** that had
  come to survive. Two guards had lost their tests to rewrites;
  one, on which request a recovered save is frozen under, had
  moved into a branch nothing watched, where breaking it loses a
  save; one is equivalent now and listed so. Ten minutes; the
  second run passed.
- **The plan's merge-trip phase cannot happen** against a server
  that keeps the guide: a given-up replace of a Note never lands
  later. The round trip holds the reachable case, an own write
  landed and its answer lost.
- **Found by the round trip:** url.el sent a timed-out request
  again by itself, and Emacs then asked a question. Fixed in
  `techo-http.el`; no ERT spec reproduces it, so no trap is
  recorded.
- **Left:** a read-back always stalls once, the budget being
  spent (for the owner); the 13 new model specs have no model
  mutant, by the new strategy, so the canary's whole run of the
  operations suite will name them; a copy's `404` with the node
  still there stops the Note.
- **Evidence:** the gate above, each part passing; 998 ERT
  tests; eight new mutants, each killed by name.

### The gates are cut to an hour (2026-12-19)

- **Why.** M3a's exit run of the shell mutation suite passed six
  hours: each mutant ran the whole shell ERT suite, 107 s, six at
  a time. The owner set a limit of an hour on any gating run.
- **A read-only review of the tests** (Opus) found: every defect
  in the ledger that lost or overwrote text was found by a review,
  none by a mutation suite, an exploration, a kill sweep or a
  breakage; in 16 days shell code grew 3.7 times, shell tests 9
  times and shell mutants 12 times; a quarter of `make test`, five
  of six probes and five mutation suites checked the M0
  prototypes, not production.
- **Decided by the owner:** the review's strategy B
  ([README.md](README.md#what-gates-a-merge)). The gate keeps the
  production tests, the quick mutation run, the real server's
  round trip with two kill trips, and one review. The prototypes,
  probes, explorations and their mutants are a canary, no gate.
- **Delivers:** `make check-slice` as the gate; `make
  check-canary`, `make check-prototypes` and `make
  check-frozen-mutations`; `check-all` and `check-mutations` are
  gone; `TRANSPORT=` on the host's round trip and kill sweep; the
  records check holds no count quoted in prose.
- **One slow test.** A login spec's set-up was one scripted answer
  short, so each of its five logouts waited 11 s for a revoke no
  one answered: 58 s of the shell suite's 107 s. It takes 3 s now.
- **M3a's exit passed first,** at pin `d05caf1`, by the old
  measure: `make check-all` whole (the shell suite alone 22,038 s),
  no new survivor; the three kill trips on both transports (28, 56
  and 67 points); 57 of 57 breakages. Its first try stopped at the
  scan-budget probe, 40.3 ms against a budget of 40; the second
  measured 39.3.
- **Left:** the breakages that change the same code as a shell
  mutant (the review counted 37 of 57; not recounted); exact wire
  lists in the round trip; a first slice under the new gate, to
  measure it.
- **The gate, measured on 18 cores:** `make check-slice`, 517 s
  (the tests 75 s; the quick runs 334 s for the shell, 34 s for
  the store and 55 s for the queue); the round trip on url.el,
  53 s; its two shorter kill trips, 440 s. Seventeen minutes in
  all, each passing.

### The pin moves to d05caf1 (2026-12-19)

- **What moved:** the server's guide PR #56, four sentences this
  client asked for while planning M3b, and no server code: `git
  diff 3a37dba d05caf1` touches `docs/api.md` only.
- **The guide now says:** a replace, a restore or a move of a
  trashed node is a `409` `wrong_state`; an archived node "can be
  moved, and an archived folder can be a parent: archiving changes
  neither"; "A move changes the node's parent, its revision and
  `updated`, and nothing else"; `move-children` shows "one `move`
  item for each child it moved, and none for the folder".
- **What this build does, not the guide:** `move-children`
  refuses a request ID, so those items carry no request (the
  server session's word).
- **The client is unchanged.** M3b builds on these.
- **Evidence:** citations renumbered by `make renumber-citations`;
  both server probes; the records check; on the host the round
  trip, the two shorter kill trips and the breakages without the
  merge trip's, at the pin.

### M3 slice M3a4: Notes meet the queue core (2026-12-19)

- **Delivers:** a Note's dispatch is gated by the queue core
  through a seam; an archived head is taken and the edit sent; an
  edit to a trashed Note is held and released by the person
  ([one-note.md](one-note.md#held-for-the-trash));
  `techo-sync-retry`, `techo-sync-cancel`, the warning of
  `techo-sync-forget`; a head not past the revision sent stops at
  once. No model, table or trace changed; one trace exception
  added (`rebase`, a trashed head).
- **Against the plan:**
  - The base never moves under a held edit: a release goes on the
    old base and meets a `412`.
  - A `409` `wrong_state` for a held save cannot happen (the
    guide: the `412` comes first), so its branch is gone and
    retry is shown on a real `400`.
  - Decide does not ask the rebase: a Note's one step sets no
    field.
- **Two rounds.** A read-only review found no loss and no wrong
  send, and reproduced: a held Note that missed its untrash
  (stopped, in review, in two files) held for good under words
  that promised to tell; a released edit trashed again held in
  silence; "goes to the server now" said of a purged Note; a
  spent mark hiding a later trash from the missing list; two
  feed pages no server sends. All fixed.
- **The runner** removes each mutant's scratch copy once judged
  ([traps.md](traps.md)). The merge sweep's undo check skips the
  markers of later saves.
- **Left:** a held Note whose file is deleted after an untrash
  gets the restore refusal "untrash it there"; a stopped Note
  whose late head read settles tells no adoption words.
- **Evidence:** 1303 ERT tests; 763 shell ERT specifications; the
  [shell record](shell-mutations.md), a quick record, 1229
  mutants: 1227 killed, 2 survived; quick runs of the store and
  queue suites; the records check; on the host the round trip
  (453 checks a transport), the three kill trips (28, 56 and 67
  points) and 57 breakages. The whole suites, `make
  check-models` and `make check-all` were not run.

### M3 slice M3a3: the queue core, part II (2026-12-18)

- **Delivers:** the other eleven events in
  [techo-queue.el](../techo-queue.el): make, save, promote,
  command with its pre-check, cancel, retry, resolve, the re-check,
  and the three another node raises. All 751 named steps replay,
  one exception by design
  ([machines.md](machines.md#what-is-outside-the-tables)). A step
  names the events it raises on other nodes.
- **The export changed,** against the brief: a step lacked the
  person's command, a resolution's head, a re-check's folder and a
  carrier's old tag. `queue-explored.json` is byte for byte
  unchanged. No model or table change.
- **Two rounds.** A read-only review reproduced: a scan quadratic
  in the records, which the first benchmark's shapes missed (0.6 s
  a save among 10,000 records; 14 ms since); a command missing a
  datum taken as nil, a save with none erasing unsent text; one
  answer that both re-checks and orphans a child naming only the
  re-check; a late orphan taken; six breaks by hand no spec saw.
  All fixed.
- **For the owner:** the table has no row for everyday actions in
  some states, and one review has no way out
  ([operations.md](operations.md#executable-verification)): model
  work, before M3b runs a node on the queue. The model's
  `precheck` holds a test that is always true.
- **Evidence:** 1264 ERT tests; its queue ERT specifications; the
  [queue record](queue-mutations.md), made again; a quick run of the machine suite, its
  four survivors the listed equivalents; the records check; on the
  host the round trip, the shell being untouched. The whole
  suites, `make check-models` and `make check-all` were not run.

### M3 slice M3a2: the queue core, part I (2026-12-18)

- **Delivers:** [techo-queue.el](../techo-queue.el), pure; the
  export with each queue step's records, sync, answer and reads;
  the replay ([machines.md](machines.md#what-is-outside-the-tables)).
  No model, table or shell change: the core steps no Note yet.
- **Two rounds.** A read-only review reproduced: a queued re-check
  sent as a write; a replayed answer's node, which has no body,
  taken whole, queuing an edit nobody made; facts returned as the
  core's own lists; a write frozen with no request ID. It also
  broke by hand some twenty rules with a table row and no spec.
  All fixed; one has no row and stops
  ([operations.md](operations.md#executable-verification)).
- **The builder's own find:** a read took an answer showing
  another mark.
- **Where the plan was wrong:** a dispatch needs what may go, so
  eligibility and the content slot are here, not in M3a3.
- **Left for M3a4:** props and the content type in the core's
  node; `:queue-seq` in the store; a head not known purged.
- **Evidence:** 1224 ERT tests; its queue ERT specifications; the
  [queue record](queue-mutations.md), made again; the models check once, the explored keys unchanged;
  the records check.
- **The export's mutants:** a quick run of the machine suite,
  its four survivors the listed equivalents.
- **Host:** the shell
  is untouched, so of the host checks only the round trip ran.
  The whole suites and `make check-all` were not run.

### The pin moves to 3a37dba (2026-12-18)

- **What moved:** the server's guide PRs #54 and #55, the
  sentences this client asked for in M3a1, and no server code:
  `git diff da5e736 3a37dba` touches `docs/api.md` only.
- **The guide now says:** a limit in characters counts Unicode code
  points, and a limit in bytes says so; the request's body may be
  2 MiB "in bytes as sent; headers do not count"; a `413`
  `payload_too_large` or `props_too_large` "is Techo's answer and
  has the echo"; a `400` for what is wrong comes before a `413` for
  what is too big, but for a request body over 2 MiB.
- **Wider than asked:** the server session checked every limit and
  put the code-point rule on all of them; the `400` also wins
  over a `body` over 1 MiB.
- **The client is unchanged.** Its words for a `413` now rest on
  the guide, not on this build.
- **Evidence:** citations renumbered by `make renumber-citations`;
  both server probes; the records check; on the host the round
  trip, the two shorter kill trips and the breakages without the
  merge trip's, at the pin.

### M3 slice M3a1: local pre-checks and a Note's props (2026-12-18)

- **Delivers:** a save past the title, body or request limit is
  held, not sent ([one-note.md](one-note.md#pre-checks)); a Note's
  `TECHO_AT` is sent and merged; reviews `at` and `content-type`;
  the cheaper host checks (`KILL_TRIPS`, `MERGE_TRIP`). No machine
  table, model or trace exception changed.
- **Decided by the owner:** props are the server's to judge. The
  guide limits them "as Techo stores it", which a client cannot
  compute, so a local check could hold a save the server takes.
- **A loss older than the slice, fixed here.** The review
  reproduced on `main`: a save made while a Note was stopped kept
  the save before it with the new hash; the resume sent the older
  save, agreed it under the newer hash, and the next feed write
  replaced the newer edit. A stopped Note's save now goes through
  the table's save rows.
- **Two rounds.** The review also reproduced: a hold judged on one
  save and pinned to another's hash; a hold not judged again when
  the base moved; four messages that said something untrue; three
  guards no mutant broke. All fixed.
- **Run, not reasoned:** one past each limit the server answers as
  the guide says, with both transports; at each limit it takes the
  write.
- **Two guide gaps, the guide's text since** (the close-out
  above): the order of a `400` and a `413`, and the echo on a
  `413`. The client was safe either way on both.
- **Left:** the create table's `established replayed` row would
  freeze a save without a pre-check; nothing reaches it, the
  hand-off being in the event that makes a create `established`. A
  held Note in `merging` waits for a smaller save.
- **Evidence:** 1152 ERT tests; 763 shell ERT specifications; the
  [shell record](shell-mutations.md), made again; a quick run of the store suite; the records check; the
  host's round trip (418 checks a transport), the two shorter kill
  trips (28 and 43 points) and the breakages without the merge
  trip's (45). The merge trip, the whole suites and `make
  check-all` were not run.

### M2's exit (2026-12-18)

- **The exit's clauses** ([milestones.md](milestones.md)): two
  devices editing one Note end merged or resolved (the round
  trip's merge, given-up, race and restore phases); a `410` and a
  restart leave every Note confirmed, taken or in review, with
  Notes gone or stopped for a later milestone's case accepted by
  the owner; the kill matrix covers incoming writes, below.
- **The kill sweep crosses a merge.** A third trip, 58 points a
  transport: two merges after a final `412`, the second after a
  request given up; a settle read after a `410`; a real restore,
  whose settle read takes the server's version back. Kills also
  fall at the answer to an applied write, before the client takes
  it, in all three trips: the write goes again with its request ID
  and is replayed. No kill point ended wrong. Tests and harness
  only ([one-note.md](one-note.md#verification)).
- **Two rounds on the trip.** A read-only review found no defect
  of the client that passes it, and three holes in what it showed:
  the harness typed a lost line again on resume; its `If-Match`
  rule could not see a lost update (the bytes and the revision
  do); no kill fell with an answer on its way. All closed, each
  with a breakage only a kill can kill.
- **Whole runs.** Every mutation suite ran whole and its record is
  whole again, the first whole shell run since 2026-12-16: no
  test that no mutant fails, no new survivor. The probes, the
  models and the records check pass.
- **What went wrong:** the first whole run shared the machine with
  the kill sweep's work; after four hours one shell mutant's check
  passed its 300 s limit, and the run ended with no record
  ([traps.md](traps.md)). The limit is 900 s now, and the second
  run had the machine to itself.
- **Left, accepted:** a review across a kill after a restore; the
  lookup's `found` answer in the round trip (ERT holds it); the
  host's kill sweep and breakages take 36 and 34 minutes.
- **Evidence:** 1115 ERT tests; the lint; thirteen mutation suites
  whole, the [shell record](shell-mutations.md), made again since,
  among them; the runner's own suite; the
  probes; the models; the records check; on the host the round
  trip (360 checks a transport), three kill trips (28, 43 and 58
  points) and 52 breakages.

### M2 slice M2d2: the missing list and restore (2026-12-18)

- **Delivers:** `techo-missing` and `techo-restore-local-copy`
  ([one-note.md](one-note.md#the-missing-list)). Nothing is sent
  for a file deleted here. No machine table changed.
- **Two rounds.** A read-only review found one serious defect and
  reproduced it: a restore under an unmounted disk's empty mount
  point moved the base, so the older file that came back with the
  disk was then saved over another device's edit with no `412`.
  This session had passed that case to the owner as losing
  nothing. Also: a deleted file of a Note in a merge or a review
  was a dead end; the kill trip could not tell a finished restore
  from a dropped one; three guards with no spec; a restore that
  could stick for the session. All fixed but two listed below.
- **Run, not reasoned:** `techo-note-write` renames over a file at
  its target, so the restore has its own writer; on Emacs 30.2
  `file-attributes` signals for a name in a directory that cannot
  be searched, where `file-exists-p` answers nil.
- **Decided here, for the owner to overrule:** an empty directory
  needs the prefix; no prompt before a restore; a restored
  untagged Note gets no tags line; the order of the list's kinds;
  enrolment refuses only a file that is a record's trash.
- **Left:** a file renamed here is listed as missing and not
  found by its ID (M5a's scan); a restored file's mode comes from
  the umask; a directory or FIFO appearing at the name inside the
  link's window is said wrongly once and heals at a poll; the
  host's kill sweep and breakages now take 13 and 15 minutes.
- **Evidence:** 1115 ERT tests; 763 shell ERT specifications; the
  [shell record](shell-mutations.md), made again, a quick record; `make check-slice`; the host's round
  trip (360 checks a transport), both kill trips (26 and 41
  points) and 43 breakages. `make check-all` was not run.

### M2 slice M2d1: the local trash (2026-12-17)

- **Delivers:** a Note trashed or purged on another device moves
  to `NAME_trash` beside it, and back at an untrash
  ([one-note.md](one-note.md#the-local-trash)). Nothing is sent,
  and a change of state alone writes nothing into the file or a
  buffer. No machine table changed.
- **Two rounds.** A read-only review found two serious defects,
  neither deleting text, and reproduced both: a move cut by a
  crash was decided by bytes and could be dropped, leaving the
  Note's later saves untaken with no word; and the "same bytes"
  write before a move added a tags line to a file the server never
  wrote, rewrote an open buffer and emptied its undo list, which
  the fixtures hid by adding the line first. Also: a save refused
  for a trashed Note told to "save again"; forget by the Note's
  own name forgetting nothing; internal names in the words. All
  fixed.
- **Run, not reasoned:** Emacs 30.2's `rename-file` replaces a
  file made at the target where `renameat2` is refused;
  `add-name-to-file` refuses there. Org's agenda asks about a file
  listed by name once it moves. `delete-file` does not use the
  system trash.
- **Decided here, for the owner to overrule:** the move is a
  second hard link then an unlink, with no fallback, so a file
  system without hard links keeps the file where it is; a Note
  reached through a symbolic link has its target moved, the link
  dangling till an untrash; a move back whose directory sync keeps
  failing is not acknowledged, so a save there waits for the poll
  that acknowledges it, then is said; a catch-up read showing only
  a change of state writes nothing either.
- **Left:** the settle read after a `410` still writes a file
  whose state alone changed; slice 0k's kill trip counts 26 points
  where it counted 25, each an existing commit, the added one not
  pinned down; the kill sweep takes about ten minutes.
- **Evidence:** 1046 ERT tests; 763 shell ERT specifications; the
  [shell record](shell-mutations.md), made again; `make check-slice`; the host's round
  trip (348 checks a transport), both kill trips (26 and 31
  points) and 40 breakages. `make check-all` was not run.

### The pin moves to da5e736 (2026-12-17)

- **What moved:** the server's guide PRs #52 and #53, the
  sentences this client asked for in M2b and M2c, and no server
  code: `git diff c2e63f0 da5e736` touches `docs/api.md` only.
- **The guide now says,** from M2b: the read after a `412` shows a
  revision past the one sent, or a `404`, and one at or below it
  means a restore; a node read answers the whole node, `body`
  included; what the give-up rule's first read showed stays true
  however long the lookups take; a write lost to a restore may be
  merged, "or stop and ask a person: both are safe".
- **And from M2c,** under "When Techo is busy": a `503`'s
  `Retry-After` is a whole number of seconds; a `503` may be about
  one kind of request, "but waiting that long on every route is
  always safe"; only a login is answered `429`; to learn whether
  Techo answers again, read `GET /v1/changes/latest`, for
  `/health` does not ask the database; a client that polls
  unattended needs no more than one page a minute.
- **Two sentences this client offered were false of the build** and
  were not taken: that a `503` is the server's state, not one
  route's, and that `/health` shows the database answers.
- **The client:** nothing changed. Each sentence promises what it
  already does or is safe without.
- **Evidence:** both server probes, `make check-e2e`, the kill
  sweep and the breakages at the pin, on the host; the records
  check. `make check-all` was not run.

### M2 slice M2c3: the poll runs by itself (2026-12-17)

- **Delivers:** signed in, a timer polls every
  `techo-sync-poll-interval` seconds, 60 by default
  ([one-note.md](one-note.md#the-poll)). A tick is no command: in
  the client-wide wait it sends nothing, and a feed request the
  server failed keeps its page wanted till the probe is answered.
  What repeats at each tick is told once. The buffer refresh
  compares only the differing middle of the text, with a 0.5 s
  limit past which it is replaced outright. No machine table
  changed.
- **Two rounds.** A read-only review found nothing unsafe, and
  reproduced: a plain `setq` of the interval turned every pause
  into an error and left the timer running; a one-character change
  of a Japanese Note past 200 KB hit the limit and lost its folds;
  a failed write past the limit left point at 1; the wait's line
  said at every cycle; an error in a tick repeating each minute; a
  stopped feed shown nowhere after its one line; a loop guard no
  poll could lift. All fixed.
- **Measured:** every line of a 1 MB Note changed, 40 min before,
  0.5 s now; one character of a 1 MB Japanese Note, 0.74 s and the
  view lost before the trim, 0.011 s and kept now. One line in ten
  of a large Japanese Note still falls back.
- **Run, not reasoned:** batch Emacs runs a timer inside
  `accept-process-output` and `sit-for`, never in a busy loop; from
  a timer a pending prefix key shows in `this-command-keys-vector`
  and an isearch in `isearch-mode`, so both now count as busy.
- **Decided here, for the owner to overrule:** the first tick 1 s
  after a sign-in; a hand poll or a sign-in tells a stop again;
  `techo-sync-behind` is a command; read-only text a change does
  not touch no longer holds the Note; narrowing is not kept past
  the limit.
- **Left:** `C-u` and menus on a transient map are not seen by the
  busy check; the e2e harness's failure tail can cut off the
  failed check's line.
- **Evidence:** 957 ERT tests; 763 shell ERT specifications; the
  [shell record](shell-mutations.md), made again; `make check-slice`; the host's round
  trip (331 checks a transport, the unattended phase about 6 s),
  kill sweep (25 points) and 36 breakages. `make check-all` was
  not run.

### M2 slice M2c2: the client backs off as a whole (2026-12-17)

- **Delivers:** any `5xx`, a `429` or no answer starts a
  client-wide wait, held in memory
  ([one-note.md](one-note.md#the-client-wide-wait)). Nothing is
  sent and owed requests stay owed; at its end one probe goes,
  spending no budget. Failures double the wait from 1 s to 300 s,
  with jitter; `Retry-After` is a floor, to 900 s. Commands and a
  sign-in probe at once unless that floor runs. A read's or a
  lookup's `5xx` or `429` is a fault and a page's pauses the feed.
  No machine table changed.
- **Two rounds.** A read-only review found nothing unsafe, and
  reproduced: an option set to 0 made probes loop for ever; a new
  server address kept the old server's wait, and a sign-in waited
  in silence; no spec pinned when the wait's timer fires; the
  count never set back after an outage with nothing to send; "the
  server answers again" said after a `401`; no jitter under a
  `Retry-After`. All fixed.
- **Decided here, for the owner to overrule:** a sign-in tries the
  server at once, as a command does; an answered probe with
  nothing real to send ends the wait and sets the count back; the
  jitter goes before the cap, so no wait passes 300 s.
- **Run, not reasoned:** a probe's `200` while a sync is due
  changes nothing.
- **Left:** a page whose failure paused the feed is asked again
  only at the next poll (M2c3's timer); one page failure says two
  lines (M2c3's said-once words); the most set to nil during a
  wait, which only Techo's tests do.
- **Evidence:** 928 ERT tests; 763 shell ERT specifications; the
  [shell record](shell-mutations.md), made again; `make check-slice`; the host's round
  trip (318 checks a transport), kill sweep (25 points) and 33
  breakages. `make check-all` was not run.

### M2 slice M2c1: live buffers, 0i's twins, and recovery reads the buffers (2026-12-17)

- **Delivers:** recovery does not acknowledge a written intent (the
  server's version, a merge, an undo) while a buffer visiting the
  file under any name has unsaved edits or other text, or while the
  file's auto-save file is newer. The intent stays, its words kept
  on it (`:held`): they name the buffer and the fix. `techo-sync-behind`,
  `-resume`, `-resolve` and `-undo-merge` say them, and the poll's
  judge leaves such a Note to them, so one line is told. A save from
  the held buffer goes on the old base, meets a `412` and merges. No
  machine table changed.
- **0i's live-buffer cases have production twins,** listed in
  [local-boundary.md](local-boundary.md#production-twins-slice-m2c1);
  the records check's `live-buffer-twins` pins the 20 cases and
  keeps the names real. Case 9 differs by design.
- **Two rounds.** A read-only review found no loss of data, and
  reproduced: a held merge or undo sent the person round the
  commands; two sets of words at each poll; the remote skip and the
  lookup's unquote taken for equivalent, though a live TRAMP
  connection and a quoted buffer of a deleted file each tell them
  apart; "revert" promised where it cannot help; the slice's own
  safety argument without a spec; weak twins; a records rule that
  did not pin the cases; a newer auto-save file at recovery. All
  fixed.
- **Run, not reasoned:** a refused change or a failed write leaves
  no lock file; a one-line change keeps the view at 1 MB (0.68 s).
- **Left:** the large-Note refresh above; a feed item for a held
  Note still says the write path's buffer words; the write path
  still says "revert" to a buffer read in another coding.
- **Evidence:** 897 ERT tests; 763 shell ERT specifications; the
  [shell record](shell-mutations.md), made again; `make check-slice`; the host's round
  trip (304 checks a transport), kill sweep (25 points) and
  breakages. `make check-all` was not run.

### The quick run writes the record (2026-12-16)

- **Why:** the records check fails when a record's count is not
  its suite's, so every slice that added a shell mutant paid a
  whole shell run, about 1 h 45, for one line.
- **Delivers:** `--quick RECORD --report OUT` in
  [mutation_runner.py](mutation_runner.py); OUT may be RECORD. A
  mutant its recorded tests killed gets a row naming those that
  failed now, marked "(its recorded tests, run alone)"; one that
  met the whole suite gets a whole run's row. The record counts
  which met which. `make check-slice` writes each suite's record.
- **What a quick record does not give:** that every test is failed
  by some mutant, and each mutant's full list of failing tests.
  Both stay with the whole run, at a stack's merge and a
  milestone's exit; the record says so.
- **Measured:** the shell's quick run with its record, 397 s at 6
  jobs (731 met their recorded tests only, 5 the whole suite);
  the store's, 34 s.
- **Left:** a fresh worktree has no kept model output, so its first
  records check with the models runs four of them again, about
  half an hour; `--no-models` skips them.
- **Evidence:** 45 runner tests; the runner's own suite, every
  mutant killed; `make check-slice`; the records
  check. One builder, no separate review: the runner's diff is 60
  lines and was read whole. `make check-all` was not run.

### The pin moves to c2e63f0 (2026-12-16)

- **What moved:** the server's guide PRs #50 and #51 and no server
  code: `git diff aab486a c2e63f0` touches `docs/api.md`,
  `docs/openapi.yaml` and `tests/openapi.sls` only.
- **The guide now says:** a page of changes is empty only when
  `after` is at `latest.seq`; an item's `node` is at the item's
  revision or later and always has a `snapshot`; `latest`'s cursor
  and `seq` are read at one moment; a cursor expires only at a
  restore; `Techo-Mark` is on a `410`; an archived or trashed node
  answers a read `200`; an unknown key is refused after the path
  and headers are checked. The paragraph on the 48-character
  cursor is gone.
- **The client:** nothing changed. It already refuses a page that
  breaks the first two; they were "what this build does" and are
  now promised.
- **Citations:** `make renumber-citations FROM=aab486a APPLY=1`
  moved 3. One, the link routes' lines in
  [server-ask-request-id.md](server-ask-request-id.md), was read by
  hand: its text changed and its lines did not.
- **Evidence:** both server probes, `make check-e2e`, the kill
  sweep and the breakages at the pin, on the host; the records
  check. `make check-all` was not run.

### M2 slice M2b5: rule 9's lookups, and a hold not as it was (2026-12-16)

- **Delivers:** after a final `412` every request given up is
  looked up before Decide; a held write on a node not as it was
  goes to review `restored`; the shell's `undecided` is gone
  ([one-note.md](one-note.md#after-a-412)). No machine table
  changed.
- **Two rounds.** A read-only review found no loss of data and
  reproduced: a restore learnt during the lookups left the Note
  stuck for good; a save during the new review stopped the Note
  and resolve then refused; stall words that named the wrong
  cause; a resume needed twice; a guard with no mutant. All fixed.
- **Where the shell goes past the table,** for the upload model:
  no row for `restore-learned` in `looking` outside a hold (taken
  as `checking`'s); none for a save in a held request's review
  (kept outside the table); none for two faults in `looking` (a
  named stop). The trace replay excuses five held steps where the
  models merge and the shell reviews, by the owner's decision.
- **Left:** reading back a given-up write found landed; a
  create's `412`; `head-not-past`, which nothing reaches, would be
  a dead end; three or more requests given up need a resume to
  finish their lookups, the budget being shared.
- **Guide gaps, for the owner:** rule 5 does not say a client may
  ask a person instead of merging; rule 9 does not say the read
  of step 1 stays good however long the lookups take.
- **Evidence:** 867 ERT tests; 763 shell ERT specifications; the
  [shell record](shell-mutations.md), made again; a quick run of the store suite; the records check; the
  host's round trip (304 checks a transport), kill sweep (25
  points) and breakages. `make check-all` was not run.

### M2 slice M2b4: undoing a merge (2026-12-16)

- **Delivers:** `techo-sync-undo-merge` writes back what the file
  held before a merge and puts the Note in review `undone`
  ([one-note.md](one-note.md#the-stops)). No machine table changed.
- **Two rounds.** A read-only review found nothing serious and
  reproduced: a resolve allowed while the undo's write was not
  acknowledged; a Note gone on the server undone, then "taking" a
  version the server no longer holds; an undo record a title-only
  save kept but could not use; after two merges in a row, an undo
  that reached only the first merge; and two claims no spec held
  (the server's `TECHO_AT` kept, a blocked write). All fixed.
- **Decided here, approved by the owner 2026-12-16:** after two merges in
  a row the undo goes back to the text the person saved, not one
  merge at a time; the undo keeps the server's `TECHO_AT`.
- **Left:** a feed write after the merge landed leaves the undo
  record on the Note until the next save; the undo then refuses.
  A blocked undo still records the block, as a blocked take does.
- **Evidence:** 849 ERT tests; 763 shell ERT specifications; the
  [shell record](shell-mutations.md), made again; a quick run of the store suite; the records check; the
  host's round trip (297 checks a transport), kill sweep (25
  points) and breakages. `make check-all` was not run.

### M2 slice M2b3: Decide and merge after a 412 (2026-12-16)

- **Delivers:** after a final `412` the head is read and decided:
  kept, merged by line, reviewed or handed off
  ([one-note.md](one-note.md#after-a-412)). No machine table
  changed; the shell now computes Decide's facts. The trace replay
  holds 35 head Decide steps and 16 applies with no excuse; tags
  merged as sets and stored tag forms stay excused until M4a.
- **Two rounds.** A read-only review reproduced: a `412`'s review
  outlived a restore, so taking the server's version wrote text the
  restored server never held and the record agreed to it; a Note
  that missed a restore sent its merge under a mark its revision
  was not read in; the server's `TECHO_AT` never reached the file
  after a merge; two guards no spec held; a head with no revision
  raised an error. All fixed, each with a spec and a mutant. The
  review ran 20,000 random merges against the prototype: no
  difference.
- **Measured:** a merge at the bound of 1,000,000 cells takes
  0.19 s byte-compiled, 1.4 s interpreted.
- **Left:** see "For the owner, from M2b3" above. A file changed
  between a merge's read and its write makes the merge again at
  the next poll, not at once.
- **Evidence:** 835 ERT tests; 763 shell ERT specifications; the
  [shell record](shell-mutations.md), made again; a quick run of the store suite; the records check; the
  host's round trip (295 checks a transport), kill sweep (25
  points) and breakages. `make check-all` was not run.

### M2 slice M2b2: resolve, the way out of a review (2026-12-16)

- **Delivers:** `techo-sync-resolve` keeps the file or, with `C-u`,
  takes the server's version, for every review
  ([one-note.md](one-note.md#the-stops)). A review now keeps the
  node and the mark it was decided on. No machine table changed:
  resolve is outside the upload table (the owner, 2026-12-15).
- **Two rounds.** A read-only review reproduced: keeping a file that
  already held the version dropped a newer revision waiting, never
  read again; keeping a file counted a `TECHO_AT` changed outside
  Emacs as agreed, and the next feed write erased it unsaid; a Note
  stopped while in review could not leave it; after a later restore
  the file went under the review's old mark (recovered, at three
  wasted requests); a take could write inside another command. All
  fixed, each with a spec and a mutant.
- **Left:** a review an earlier build kept has no node and is
  resolved only by forget and enrol. Whether a write refused live
  can land later is reasoned, not a guide promise: resolve drops
  given-up IDs without a lookup.
- **Evidence:** 788 ERT tests; 763 shell ERT specifications; the
  [shell record](shell-mutations.md), made again; a quick run of the store suite; the records check; the
  host's round trip (286 checks a transport), kill sweep (25
  points) and breakages. `make check-all` was not run.

### M2 slice M2b1: an open buffer takes the server's version (2026-12-15)

- **Delivers:** a Note open in one unmodified buffer that holds the
  file's text takes the server's version into the buffer and the
  file, for a feed item and for a take after a restore
  ([one-note.md](one-note.md#the-stops)). Every other buffer holds
  its Note as before, with words that name the cause.
- **Two rounds.** The first wrote the file, then changed the buffer.
  A read-only review reproduced: a buffer that refuses the change
  (an `org-edit-special` session, read-only text, a failing hook)
  was left stale and unmodified over a new file, so the next save
  could undo the server's change for every device; a unibyte buffer
  took raw bytes; a command waiting for input went on over moved
  text; auto-save could be switched off by a shrunken Note; two undo
  checks could not fail. Now the buffer changes first and the file
  is written only once it holds the new text.
- **Measured:** a timer sees `this-command` set inside a command and
  nil between commands, so it tells a command under way; the
  minibuffer could not be opened in batch and is judged by its depth,
  unmeasured.
- **Also fixed:** the mutation runner died on a mutant's output that
  was not UTF-8, two hours into the whole run
  ([traps.md](traps.md)); it now replaces such bytes.
- **Also fixed:** the store suite's mutant `holds-after-the-sync` had
  no site since M2a2 moved its line; only the shell suite ran for
  M2a2, so nothing showed it.
- **Evidence:** 771 ERT tests; 763 shell ERT specifications; the
  [shell record](shell-mutations.md), made again; a quick run of the store suite; the records check; the
  host's round trip (284 checks a transport), kill sweep (25
  points) and breakages. `make check-all` was not run.

### M2 slice M2a2: the feed starts again (2026-12-15)

- **Delivers:** on a `410`, and when the sync learns a restore, one
  commit drops the cursor and marks every Note at rest to settle;
  then `latest`, one read of each such Note, the page. A read
  confirms, takes, puts in review `restored` or marks gone
  ([one-note.md](one-note.md#the-stops)). No machine table changed.
- **Closes a gap older than the slice:** a Note at rest was never
  read again after a restore, and revisions are reused after one, so
  the feed could skip an item as held and keep other text for good.
- **The owner decided** (2026-12-15): start from `latest` plus one
  read of each Note, not a replay from no `after`; review `restored`
  waits for M2b for its way out.
- **Two rounds.** A read-only review reproduced: a write not yet
  acknowledged at the read let recovery put back a base of the
  replaced history, unseen; the loop guard was lost at its own stop,
  so every poll started again; a save could be sent before the read,
  onto text just read as different under an unchanged mark; a read
  showing no mark was confirmed under the synced one; three branches
  no spec held. All fixed, each with a spec and a mutant.
- **Changed on the way:** a Note to settle sends nothing until its
  read decides, so the round trip's restores read where they used to
  refuse and look up, and the known gap of a stale base's `401` can
  no longer be reached.
- **Left:** the feed model's named specs do not hold this slice (none
  of its excused specs became replayable); ERT specs and the round
  trip do. The loop guard is in memory: a restart costs one more
  start. The pin move to the guide's new text.
- **Evidence:** 749 ERT tests; 763 shell ERT specifications; the
  [shell record](shell-mutations.md), made
  again, 32 of its mutants new and 17 re-pointed; the records check;
  the host's round trip (279 checks a transport), kill sweep
  (25 points) and breakages. `make check-all` was not run.

### M2 slice M2a1b: the feed model's specs replayed (2026-12-15)

- **Delivers:** the feed model's named specs for pages, heads and
  purges run against the shell's pure feed functions, from calls the
  model exports: 37 specs in 56 calls, 91 excused by name, no
  exception ([machines.md](machines.md)). A new pure
  `techo-sync-page-position` says which cursor and seq a page leaves.
- **Three gaps the replay showed, fixed:** an op the guide does not
  list stopped the whole feed, and is now "this node changed"; a node
  with no `snapshot` skipped its body read and agreed the old body at
  the new revision, a lost update, and is now always read; an empty
  page below its `latest.seq` was taken as caught up, and is now
  refused. A page whose node contradicts its item or itself is
  refused, and so is an item with no node object, which before
  marked the Note gone ([one-note.md](one-note.md#the-stops)).
- **Two rounds.** A read-only review found no lost update. It found
  18 specs excused that replay cleanly, now replayed, and the export
  now fails on an excuse that excuses nothing; one read compared
  with the shell's own answer; a cursor write no spec held; the item
  with no node.
- **Left:** the replay holds the pure functions only; the 13
  explorations of `check-feed.py` are not replayed; the gone mark
  kept after a false `404` (for the owner, above).
- **Evidence:** 721 ERT tests; 763 shell ERT specifications, each new
  one seen to fail first; the [shell record](shell-mutations.md),
  made again; the machine and feed-contract records, their
  counts unchanged; the records check; the host's round trip (267
  checks a transport), kill sweep and breakages. `make check-all`
  was not run.

### The quick mutation run (2026-12-15)

- **Why:** the shell suite's whole run had grown to about two hours,
  and a slice and its builder each waited on it (the owner: "the two -
  five hour runs are significantly slowing down this project").
- **Delivers:** `--quick RECORD` in
  [mutation_runner.py](mutation_runner.py). A mutant meets first the
  tests its record names as failing for it, run alone; one failing an
  assertion is a kill. A mutant the record does not name, or whose
  named tests pass, only error or are gone, meets the whole suite as
  before, so the quick run gives no verdict a whole run would not.
  `make check-slice` uses it.
- **Measured:** the shell suite at `main`, ten at once: 291 seconds,
  with the verdicts of its [record](shell-mutations.md); all but
  three met only their recorded tests.
- **What it does not give:** a record, or the check that every test
  is failed by some mutant. Both stay with the whole run.
- **Evidence:** the runner's 37 toy-suite tests; its own suite, where each of
  its 43 mutations is killed; `make test`; the records check.

### The pin moves to aab486a (2026-12-15)

- **What moved:** two guide PRs on the server's `main` (#48, #49) and
  no server code: `git diff fc17c17 aab486a` touches `docs/api.md`
  only.
- **The guide now:** describes `main` until the first release; a first
  read that shows no mark means a proxy is stripping it, "send no
  write"; a lookup's `404` with any other code "settles nothing"; an
  unsent edit held back across a restore has no ID to look up, so its
  node is read and the edit sent with the new mark or merged; a link
  in a `text/org` body is Org's `id:` link with a lower-case id, makes
  no link on the server, and is shown as broken when its node cannot
  be opened.
- **The client:** nothing changed. It does the first two since the
  rule 7 removal; the unsent edit is M2b's; body links have no slice
  yet.
- **Citations:** `make renumber-citations FROM=fc17c17 APPLY=1` moved
  37; none needed a person.
- **Evidence:** both server probes, `make check-e2e`, the kill sweep
  and the breakages at the pin, on the host; the records check.
  `make check-all` was not run.

### Rule 7's machinery removed (2026-12-14)

- **Why:** the guide at the pin describes no Techo older than its first
  release, so nothing asks for the probe, the flag or "uncovered".
- **Out:** the probe and the state `probing`; the server's flag and the
  events `flag-set` and, in create and upload, `recheck`; `covered`;
  the fallback for an answer without the echo (the head read, the
  adopt); the older-server worlds, the upgrade and
  `request-traces/upgrade.json`; a create or `PUT` sent with no mark;
  rule 1's read of a base from before the mark; a review that learns
  from a late answer in create and upload (none can come now). The
  generated tables went from 2,933 rows to 1,722.
- **In:** a client that holds no mark has a sync due, and no create or
  `PUT` goes before the sync's read gives one; the models check it on
  every transition and the shell stops a write that would carry none.
  A new store reads the mark at sign-in, so a first save is one `PUT`.
  In the shell an answer without the request-ID echo is a fault, sent
  again within the budget, and the stall counts such answers; a `413`
  without it stops the Note; a lookup's `404` with another code is a
  fault.
- **Not migrated:** a store an earlier build made keeps its old fields,
  unread; a Note it left in `probing` stops at its next save
  ([store.md](store.md#what-is-kept-and-where)). No release exists.
- **Left as it is:** the unsent edit across a restore (M2b); the queue
  model's learn and re-check, fed by three hand-made seeds
  ([operations.md](operations.md)); two guards for a client with no
  mark that no upload or queue run reaches
  ([restore-mark.md](restore-mark.md)); two reads of
  `/v1/changes/latest` at a new store's sign-in.
- **Evidence:** 709 ERT tests; 763 shell ERT specifications, each new
  one seen to fail first; every model, and the explored keys
  (`make check-models`); the tag, queue, machine, feed, shell, store and
  local-boundary mutation suites on the final files, each in its
  record; `make check-e2e`, the kill sweep and the breakages at the pin,
  on the host. A read-only review found no path from a new store by
  which a write leaves with no mark; its five findings are fixed or
  listed above. `make check-all` was not run whole.

### The pin moves to fc17c17 (2026-12-14)

- **What moved:** five guide PRs on the server's `main` (#43 to #47)
  and no server code: `git diff 4b829a3 fc17c17` touches the guide,
  the OpenAPI file and its tests.
- **The guide now:** describes no Techo older than its first release,
  so request IDs' rule 7 is gone (the flag, the probe, "uncovered");
  a cursor is "never `null` and never empty" (this client's sentence,
  2026-12-13); before a first write a client reads a mark; an unsent
  edit is held back across a restore as a request is; a `412`
  `precondition_failed` is final to a create too; a link's `PUT`
  answered `200` and `DELETE` answered `404` settle the request.
- **The client:** nothing changed. It is still right against this
  build and does more than the guide asks; the removal is planned.
- **Citations:** `make renumber-citations FROM=4b829a3 APPLY=1` moved
  34; four whose text changed were cited by hand.
- **Evidence:** both server probes, `make check-e2e`, the kill sweep
  and the breakages at the pin, on the host; the records check.
  `make check-all` was not run.

### M2 slice M2a1a: a Note holds only itself on the feed (2026-12-14)

- **Delivers:** a Note that cannot take its feed item is marked behind
  on its record (`:behind`, the revision that waits and why) and the
  feed goes on, its cursor too. Each poll judges the Notes behind
  again and reads those that can catch up, before it asks the page. A
  deleted node, or a read's `404`, marks the Note gone (`:gone`); a
  later item showing the node alive lifts it (the owner, 2026-12-13).
  `link` and `unlink` items are passed over. `techo-sync-behind FILE`
  says why. No model, table or trace changed: this is shell code
  ([one-note.md](one-note.md#the-stops), [store.md](store.md#the-feeds-commits)).
- **What still stops the whole feed:** a page the client cannot read, a
  `410`, an op the guide does not list, a mark left behind, an error in
  the shell. A page item's read the server did not answer pauses it.
- **Three rounds.** Two read-only reviews followed the first build.
  The first found a `404` that marked a Note gone for good, a read at
  every poll for a cause only a read shows, one unreadable file
  stopping the feed, a `401` mid-page blamed on the Notes, and four
  guards no spec held. The second found one Note's failing catch-up
  read keeping the page from every other Note, a store write at the
  poll with no lock check, a double read, and three more guards.
  Neither found a lost update.
- **Left:** a page item whose read fails at every poll holds the page
  (M2c's back-off); a delete racing a page tells the person gone,
  back, gone; `:gone` is not carried through a create's hand-off, which
  no path was found to reach.
- **For M2a1b**, found by its plan: a missing `snapshot` skips the body
  read; an empty page below `latest.seq` is taken as caught up; an
  unknown op stops the feed where the guide says "this node changed".
- **Evidence:** 763 shell ERT specifications, each new one seen to
  fail first; the [shell record](shell-mutations.md), 58 of its
  mutants this slice's; the records check; the host's round trip (269
  checks a transport, a second Note in it), kill sweep and breakages.
  `make check-all` was not run.
- **CI failed on a spec the slice did not touch:** the scan's timing
  spec counted a garbage collection that grew with the specs added. It
  now keeps collection out of what it times; the local-boundary suite
  kills as before, its counts unchanged
  ([record](local-boundary-mutations.md)).
- **Traps:** two, reproduced ([traps.md](traps.md)): checkdoc and a
  later verb; a timing spec and the collector. Not recorded, seen once: a shell mutant timed out while
  the host's breakages ran beside the suite.

### A pin move renumbers its citations by `make` (2026-12-13)

- **Delivers:** `make renumber-citations FROM=<old pin>` (host;
  [renumber-citations.py](renumber-citations.py)). Each `file:line`
  citation of the server is found again at the pin and rewritten where
  the text under it is unchanged. One whose text changed, or whose name
  fits two server files, is printed and left for a person. Nothing is
  written without `APPLY=1`. This ledger's close-outs are history and
  are not renumbered.
- **Evidence:** its self-test, on a server and a record made for it,
  runs before every use. Replayed on the records as they were before
  today's pin move, from `748a236` to `4b829a3`, it gives the citations
  now held and names the one cited by hand, the `412` sentence.
- **Not done:** a bare range after a citation and a citation into
  `vendor/circuit` are not renumbered; a submodule that moved is named.

### The pin moves to 4b829a3 (2026-12-13)

- **Delivers:** the pin at Techo `4b829a3`, moved from `748a236`. The
  guide there:
  - names `openapi.yaml` and says the guide stays the contract;
  - lists four error codes it had left out (`not_a_task`,
    `wrong_status`, `status_fixed`, `props_too_large`);
  - says a `503` has `Retry-After`, and adds "query" to the `400`s that
    show no mark;
  - takes four sentences this client asked for (Techo PR #42): rule 7
    keeps what rule 5 holds back; a `DELETE` adds a `purge` change of
    its own; a revision read's `404` is told apart by reading the node;
    a merge after a `412` is from the revision expected;
  - and rules the other way on the fifth: "A write settled under the
    old mark is not held back", and is not sent again.
- **The shell agrees with the fifth, by reading, not by a run:** after a
  restore it holds back only writes still waiting; a settled Note's
  next write finds its base read before the sync and reads the node
  first. [incoming.md](incoming.md)'s design looks up the request that
  made a base; it confirms and never sends again, and the M2 re-cut
  does not build it.
- **Citations:** renumbered in two steps (42 at `b5dedaf`, 30 more at
  `4b829a3`), the text under each unchanged but one: `api.md:186-190`,
  the `412` sentence, which gained "from the revision you expected".
- **What this build does, not the guide:** nothing the probes or the
  models rely on changed. The trace export's script and every library
  it loads are unchanged (`git diff`, not a run), so the 27 trace files
  stand. `vendor/circuit` moved to `45697ce`; only its router changed.
- **Evidence:** on the host, `make check-server` (the probes' records
  differ only in the revision), `make check-e2e` and
  `make check-e2e-breakages`, at `4b829a3`; in the container the
  records check. `make check-all` ran whole at `b5dedaf`, with M1d6;
  only the guide changed after it.
- **Fixed on the way:** in a git worktree `make check-server` looked
  for the server beside the worktree and ignored `TECHO_SERVER`. Both
  probes now take it, as `make check-e2e` does.

### M1 slice M1d6: a tag reorder keeps the acknowledgment (2026-12-13)

- **The bug** (found by M1d3c's review, on `main` since the tags'
  acknowledgment was kept): a save that only reordered a Note's tags
  stopped the Note, and the stop stuck.
- **Delivers:** the shell keeps the acknowledgment the record holds on
  such a save, only when the fact `ack-kept` says so. 14 named upload
  runs start as the create's hand-off leaves the record (or from a
  seed the explorations start from) and reorder at rest, while a PUT
  is out, while Refused, in a hold's read and lookup, after a restore
  learnt, after the first mark met, during rule 1's read, and with the
  flag set after an uncovered request. The upload table gained 10
  rows and 3 lost `covered` from their guard; no model rule, label,
  bound or exploration changed. The reorder step goes through the
  model's own `check`.
- **Three rounds.** The builder's first closed the reorder at rest;
  its second, the states with a request out; an independent review
  then reached the stops after a restore and after the first mark,
  and showed the model already had a start for them.
- **The upload's `ack-kept` finding is gone** from the replay; the
  replays agree on every new step with no new exception.
- **Still stopping, both reachable and rare:** the lookup during rule
  1's read, and Refused with the base read before a restore learnt
  ([one-note.md](one-note.md#waiting)). One row (a PUT out, the flag
  set elsewhere) no shell path reaches: one request is on the wire at
  a time; the replay alone holds it.
- **Evidence:** 763 shell ERT specifications, each new one seen to
  fail first; the model broken once and all 14 runs seen to fail; the
  shell, machine, store, operations and tag suites; the records
  check; the host's round trip, kill sweep and breakages. `make
  check-all` was not run. [Shell record](shell-mutations.md).
- **Traps:** one, reproduced ([traps.md](traps.md)).

### M1 slice M1d3a: the sync's facts and values held to the traces (2026-12-12)

- **The design** (the owner, 2026-12-12): each named step carries the
  model's record before and after it and the event's data; an ERT file
  takes each step from the model's own record through the shell's pure
  functions and compares. Driving the whole shell from a trace was put
  aside as out of proportion.
- **Delivers:** the export's `values` (defaults left out; the five keys
  the tables read are as they were); the sync's 1,409 steps, the queue
  model's among them, held in
  [techo-sync-trace-test.el](../test/techo-sync-trace-test.el): facts,
  state and six values. `techo-sync-sync-dispatch-facts` taken out of
  the send, unchanged.
- **The shell and the models agree on every step:** no exception.
- **One review:** no wrong result, and the claim cut to size. The
  replay holds named steps; 13 of the 33 sync keys the explorations
  reach have none ([machines.md](machines.md#what-is-outside-the-tables)).
  Two changes on such keys survived the whole shell suite (a stall
  keeping its first reason, so a 401 said "resume"; the mark the sync
  is due on read as left behind): a direct spec and two mutants now.
  The kept-output rule also read `import a, b` as one name; fixed, and
  its guard now refuses the ways a model could find a source unseen.
- **Evidence:** each comparison broken by hand once and seen to fail;
  six mutants, one of them killed by the trace test alone; `make
  check-slice`, the explorations and the three end-to-end checks on
  the host; `make check-all` not run. `sync.json` grew from 255 kB to
  410 kB; the tables and the explored keys are byte for byte the same.
  [Shell record](shell-mutations.md).
- **Also:** a model's kept output now depends on that model's own
  sources only, so the records check stops running the seven
  explorations whenever the trace export or the records check changes,
  as this slice and the next two do.
- **Not done, and where it goes:** the create (M1d3b), the upload
  (M1d3c); the unmarked `412`'s judgement, inline in the answer's
  handler, goes with them.
### M1 slice M1d3c: the upload held to the traces (2026-12-13)

- **Delivers:** each named upload step carries the model's record
  before and after it and its answer; `techo-upload-trace-test.el`
  (9 specs) holds the shell to all 1,206, as the create's replay
  does. `upload.json` grew from 426 kB to 1.6 MB; the tables and the
  explored keys are byte for byte the same. M1d3 is done; the queue
  waits for its shell (M3a).
- **One fix in the shell:** a given-up request's record now goes with
  its ID. It stayed, whole, so a Note's record grew with each refused
  save.
- **The review** found two exceptions still wider than their reasons
  (a broken guard on a landing survived every shell spec); both are
  narrowed, and the two mutants killed. Three guards no spec held
  have direct specs.
- **Findings** ([machines.md](machines.md)): one a person reaches
  today, the tag reorder that stops a Note
  ([one-note.md](one-note.md#waiting)); three nothing observes yet.
- **Evidence:** 763 shell ERT specifications; the shell and store
  suites; the records check; the host's round trip, kill sweep and
  breakages. `make check-all` was not run.

### M1 slice M1d3b2: the four waiting create combinations (2026-12-13)

- **Delivers:** five named runs of the create model: the four
  combinations M1d2's review met ([one-note.md](one-note.md#waiting))
  and a held lookup that finds a landed ID on a purged node. The create
  table has five rows more (848); the upload's, the queue's and the
  sync's are unchanged, as are the explored keys.
- **The shell's code is unchanged; what it does there is not.** Where
  it waited or stopped it now stalls, or sends, as the model does: four
  specs, each seen to fail on the old table. The replays agree on every
  new step, with no new exception.
- **The review** ran the third combination through the shell's own
  events, which the builder had said could not be done; that path is
  a spec now. It met two more combinations with no row, both stops
  after an uncovered create's `201` with a mark held, both on `main`
  too ([one-note.md](one-note.md#waiting)).
- **One spec changed:** a resume giving a waiting create a new budget
  ran on these combinations; it now runs on a table with the rows
  taken out.
- **Evidence:** 763 shell ERT specifications; the shell, machine,
  store, operations and tag suites; the records check; the host's
  round trip, kill sweep and breakages. `make check-all` was not run.

### M1 slice M1d3b: the create held to the traces (2026-12-13)

- **Delivers:** each named create step carries the model's record
  before and after it and its answer; `techo-create-trace-test.el`
  (9 specs) holds the shell to all 1,167: event, the unmarked `412`,
  the set-aside, facts, the whole step and its record, 22 values. Two
  judgements taken out of the answer's handler as pure functions,
  unchanged: `techo-sync-unmarked-restored-p`, `techo-sync-set-aside-p`.
  Two named runs give the 13 sync keys that had none a named step.
- **The review** found the first exceptions excused any difference at
  a matching step: the shell's guard before a merge could be removed
  and nothing failed. Each now tests the difference its reason names.
  It also found the adoption check all but unheld; a spec and four
  mutants hold it.
- **Fifteen exceptions and four findings**
  ([machines.md](machines.md)): one finding is reached today, rarely.
- **Not done:** the four waiting combinations change the create table
  and are the next slice.
- **Evidence:** 763 shell ERT specifications; the shell suite and its
  record rewritten; the tag suite for the two model specs; the records check;
  the host's round trip, kill sweep and breakages. `create.json` grew
  from 352 kB to 1.3 MB; the tables and the explored keys are byte for
  byte the same. `make check-all` was not run.

### M1 slice M1d4b: the third blind mutant set (2026-12-12)

- **The set:** 40 single changes to the store, the Note port, the transport and
  the shell, written by an agent that saw the product files and no test.
  31 were killed, one more is killed when run alone, and 8 survived.
- **Each survivor was a real gap,** now a spec and a mutant in the
  runners: a lock file overwritten in place; a sync program that exits
  non-zero; an inject whose result is not read back; a kind other than
  a Note taken; a file's comment lines enrolled in reverse; a key in a
  failure's body, and a bare one; the request log left to grow.
- **A bug in the product, found while closing one:** a file whose head
  held two or more comment lines had its drawer's last lines read as
  body, and sent. The head was counted after `nreverse` had cut it to
  one cell ([traps.md](traps.md)). `techo-note--parse` and the
  prototype use `reverse`; a spec and a mutant hold each.
- **Evidence:** 212 shell, 40 store and 76 body-contract ERT
  specifications; the shell, store and body-contract suites with their
  records rewritten; the records check; the host's round trip, kill
  sweep and breakages. `make check-all` was not run.

### M1 slice M1d4a: status words agree with the decisions (2026-12-12)

- **The rule** (`status-agrees` in `check-records.py`, S4): a document
  that put choices to the owner says "proposed" nowhere once the owner
  took every one, and "accepted" nowhere before; the plan map's word
  for a document is the document's own. Four more documents join the
  form rule: machines, one-note, store, restore-mark.
- **It failed on five documents** whose choices were all decided on
  2026-12-02 and 2026-12-03 and which still said "proposed": tags (its
  0g sections), incoming, body-contract, identity, local-boundary. They
  say "accepted" now, and the plan map with them.
- **Evidence:** the rule seen to fail each way (a "proposed" left, the
  map's word, an "accepted" with the sentence taken out), then
  `make check-records` with the explorations.

### M1 slice M1d5: CI on Emacs 30.1 (2026-12-12)

- **Delivers:** a GitHub Actions job, on every pull request and every
  push to `main`: Emacs 30.1 with SQLite, `make check-help`,
  `make test`, `make checkdoc`. The actions are pinned by commit. The
  mutation suites, the explorations and the end-to-end checks stay
  local.
- **Its first run failed eight specs** that pass in the container, of
  three causes ([traps.md](traps.md)):
  - the log followed the locale's quoting style, so one run showed
    "server's" both ways: `techo-sync--log` now uses `format`;
  - SQLite 3.54 keeps the old value where earlier ones made a
    malformed `busy_timeout` 0: the error is signalled either way, and
    two specs no longer assert the 0;
  - a fixture left a buffer on a quoted name, and ext4 gave its file's
    number to the next test's file.
- **A product bug of the same kind:** `techo-note-buffers` matched a
  hard link's buffer by the number the buffer recorded, so a buffer on
  a deleted file could count as visiting a new Note, and stop the feed
  for it. It matches by the file the name holds now. The prototype's
  twin is left as it was.
- **Evidence:** CI green on Emacs 30.1 with SQLite 3.54.0; here,
  `make check-slice` with the local-boundary suite added, and the three
  end-to-end checks on the host; `make check-guix`.
  [Shell record](shell-mutations.md).
- **Not done:** `make check-all`.

### M1 slice M1d2: a create stalls at the model's budget (2026-12-12)

- **Decided by the owner:** a create being sent stalls after the
  model's 4 requests, its probe counted, like every other write. The
  shell's own cap (`techo-sync-create-resends`, 6 resends) is gone, and
  with it the only budget no model explored.
- **Delivers:** the cap, its counter and its backstop removed; the
  backoff counts the table's requests; a stall after answered requests
  says the budget is spent, not that no answer came.
- **Found on the way:** with the cap gone, two paths met facts no
  exploration had (three refused probes then a lost create; three lost
  probes then an older server's 404). The table had no row, so the
  Note waited for good, a resume or not. The model stalls in both:
  each is now a named run of the create model, the table has the rows,
  and one shell spec holds both.
- **One review** found the change worse than `main` on three more
  paths: the Note waited at a spent budget where the table has no row,
  and a resume kept the count, so it waited again for good. A resume
  now gives a waiting or stopped create a new budget; spec and mutant
  added. The paths still wait where the model stalls, and a fourth
  waits on `main` too: all four are listed in
  [one-note.md](one-note.md#waiting) for model runs.
- **Evidence:** `make test` (621 ERT), the lint, the shell, store and
  machine suites, the seven explorations, the records check, and the
  three end-to-end checks on the host; `make check-all` not run.
  [Shell record](shell-mutations.md).
- **Nothing resumes a stalled create but the person** (or a login,
  after a refused key): read from the code, not changed.
- **Not done, and where it goes:** the stall's words after lost
  probes ([one-note.md](one-note.md#decisions-to-revisit)).

### M1 slice M1d1: the models' own specs and two named traces (2026-12-11)

- **Delivers:**
  - **`settle` keeping `settled` fails the queue's own specs:**
    `Recheck.test_a_settled_review_is_re_checked_with_no_user_event`
    now holds that nothing settled is left after the re-check.
  - **Another Note's echo leaving `fresh` fails the tag suite:** for
    the create since M1a5
    (`test_create_a_probe_not_settled_meets_a_flag_another_note_set`);
    for the upload now
    (`test_upload_fresh_client_probes_before_its_first_write`), a twin
    no mutant named.
  - **Two named traces** for the mutants no trace reached: a cancelled
    create answered while the person's own trash is queued
    (`Cancel.test_a_create_with_a_copy_out_runs_to_its_answer_then_trashes`,
    run 2), and revision 1 of a node a given-up create made while the
    server folded the tags (`check-note-create.py scenarios #10`). Both
    mutants are killed.
- **Evidence:** `make test`; the machine and tag mutation suites; the
  seven explorations and the records check. The new traces add no key,
  so `techo-machine.el` is unchanged; the create model prints the
  counts it did. [Machine record](machine-mutations.md).
- **Each failure seen by hand:** the change applied to the model, its
  own suite run, the change taken back. The machine suite's mutants for
  these still name the export's comparison as their killer, since that
  suite runs it first.
- **Not done, and where it goes:** the resend cap, M1d2.

### M1 slice M1c2: blocked writes and the auto-save guard (2026-12-10)

- **Delivers:**
  - **A blocked write stops the feed with its reason:**
    `file-hard-linked`, `file-owner`, `file-unwritable`,
    `directory-unwritable`, checked before the node is read and again
    before the intent. Nothing is written. A file another user owns is
    no longer replaced as this user's.
  - **The reason is kept** on the Note's record and shown at the store's
    open, until a poll finds the cause gone.
  - **J10:** an auto-save file newer than the Note's file defers the
    write, and keeps nothing.
- **Evidence:** `make check-slice` (shell and store suites) and the
  three end-to-end checks on the host; `make check-all` not run. The
  kill sweep stays at 22 points: the normal path gains no commit. Only
  the owner's case is stubbed; the rest use real files.
  [Shell record](shell-mutations.md).
- **One review:** no wrong result; one rule without a spec, the lock
  checked before a block is dropped. Spec and mutant added.
- **Not done, and where it goes:**
  - A blocked Note still holds the whole feed: moving past it needs the
    incoming queue (M2a).
  - `buffer-read-only` and `text-read-only` cannot be reached while a
    file open in a buffer is refused (M2c). `file-encoding` is not a
    review: such a file reads as "changed on disk".
  - No snapshot of the file's state: the check is taken afresh at each
    poll. The open shows the kept reason without checking again.
  - An auto-save file made through a symbolic-link alias is not found.
- **Trap:** checkdoc takes a verb ending in "s" on a docstring's first
  line for its first word ([traps.md](traps.md)).

### M1 slice M1c1: the write intent and its recovery (2026-12-10)

- **Delivers:**
  - **A write intent:** before the worker writes a server version into a
    Note file, a commit of its own records the file's hash before, the
    hash of the bytes to be written, the node and the mark it was read
    under. The acknowledgement clears it.
  - **Acknowledged only after the sync:** a directory sync that fails
    after the rename agrees nothing and stops the feed (the owner,
    2026-12-03).
  - **Recovery,** at the store's open and at each poll: an untouched
    intent retired (L4), a written one synced and acknowledged, any
    other dropped and the file named. The lock is checked first; one
    Note's failure leaves the others.
  - **Leftover `.techo-write-` files removed at the open,** beside each
    enrolled Note's file: regular files only, never through a link,
    never in a remote directory.
  - **`make check-slice`.**
- **Evidence:** `make check-slice` (shell and store suites) and the
  three end-to-end checks on the host; `make check-all` was not run, by
  the rule above. The kill sweep has the point between the file write
  and its acknowledgement: 21 commits in ERT, 22 points against the
  server. [Shell](shell-mutations.md) and [store](store-mutations.md)
  records.
- **One review:** a path that became a symbolic link had the link's
  directory synced and searched, not the file's. Fixed, with a spec and
  two mutants. The intent's mark was the builder's own flagged edge,
  fixed the same way.
- **Not done, and where it goes:**
  - A cut save with no intent stays named, not sent: it looks like a
    change made outside Emacs (M5b's scan).
  - A save while an intent stands ends in the Note's `412` stop. A file
    set back to exactly its earlier bytes takes the server's version
    again, unannounced (L4's rule).
  - The leftover sweep can take another account's Emacs's temporary
    file in the same directory (no tree lock until M5a).
  - Recovery runs twice when a poll opens the store.
- **Trap:** a mutant can go equivalent while its text still sits at one
  site ([traps.md](traps.md)).
- **Lost time:** the builder sat idle for six hours after its checks
  ended, and nobody looked. A quiet agent is now checked, not awaited.

### M1 slice M1b3b: the scope on disk (2026-12-10)

- **Delivers:**
  - **The store has a place:** `DATA/scopes/ACCOUNT/store.db`, its
    directory the user's alone. `techo-sync-store-file` is gone.
  - **`DATA/account` names the account,** written once by a link and read
    strictly: only a UUID and a newline, and only that becomes a path.
    It stands in for `.techo-account` until M5a.
  - **No store before the first login.** A command then sends nothing,
    makes no file and says to log in. A first login takes the account,
    then the lock, the store and the binding, then keeps the key.
  - **The scope lock,** ported from the probe's prototype into
    [techo-store.el](../techo-store.el): the open sequence, busy as a
    refusal, the guard on the file's names, the token read back past
    SQLite's cache, the device and inode. A second Emacs opens nothing
    and is told.
  - **The lock is checked before every event,** before a feed answer is
    applied and before a Note's file is written. A writer that lost it
    closes, says so once and writes nothing.
  - **A busy store never fails a save.** The file is pending first, the
    hook lets no signal out, a quit included, and a timer takes it again.
  - **Every key a login makes is settled.** It is left for revoking
    before it is stored and taken back when it signs in; if the store
    cannot record it, it is revoked with itself or named.
- **Evidence:** `make check-all`; the three end-to-end checks on the
  host, the kill sweep now at 20 commits; the lock's cases run with
  child Emacs processes, one killed with SIGKILL.
  [Shell](shell-mutations.md) and [store](store-mutations.md) records.
- **Two reviews, then stopped.** The first found four wrong results: a
  feed answer and an enrol written after the lock was lost; a login
  that read any key for the host when the store named none (also in
  M1b2); a first login's key stored before it was left for revoking.
  The second found that fix round's own gap, a new key unsettled when
  the store could not record it, and an enrol of a read-only buffer.
  All fixed, each with a test and a mutant; the last round was checked
  with the reviewer's scripts, not a third review.
- **Not done, and where it goes:**
  - The tree lock, `.techo-account`, `techo-adopt`, the overlap check
    (M5a). The identity machine as a table (decided against). A second
    Emacs tries again on a command, not every 60 seconds; no
    `techo-repair-marker` for a bad `DATA/account`: the message names
    the file.
  - A `401` and a lost lock together during a key command: the command
    waits out its timeout, then says both. Reasoned, not run.
  - A busy store's error still escapes a timer or an answer, as before
    this slice.
  - `techo-data-directory` nil is for the specs: its store is in
    memory, so a later session cannot find or revoke an earlier one's
    key. The option no longer offers it.
  - The probe's `call-process` INFILE and other-reader cases are not
    run against production; the token check they rest on is.
- **Trap:** a hook that catches every condition swallows `ert-fail`
  from a stub ([traps.md](traps.md)).

### M1 slice M1b3a: the data directory and the login's wait (2026-12-09)

- **Delivers:**
  - **`techo-data-directory`,** by default `techo` under the XDG data
    home. A remote one, or one under a Syncthing or Dropbox folder, is
    not used (`techo-sync-data-dir-refusal`).
  - **Rule `login-wait`.** A login's `429` keeps its `Retry-After` in
    `DATA/login-wait`, by the server's address. Until it passes a
    login sends nothing, in this session or a later one, and says how
    many seconds are left.
  - **Safe whatever the file holds.** A wait that has passed, one
    further off than the guide's 900 seconds (a clock set back, an
    edited file) and text of any other form hold no login back: the
    server refuses one sent too soon. A `Retry-After` above 900 is 900.
  - **When the file cannot be written** the wait holds for the
    session and the person is told it is not kept.
- **Evidence:** `make check-all`; seven specifications, each watched
  failing by an assertion ([record](shell-mutations.md)); the three
  end-to-end checks on the host.
- **Not done:** the store is not in the data directory yet (M1b3b).
  The refusals that need a Techo directory (`in-tree`, `holds-tree`)
  go with the tree. A wait is not synced to disk before the rename: a
  crash loses it, and the server refuses the login.

### M1 slice M1b2: the key's life (2026-12-09)

- **Delivers,** in the shell:
  - **I12: a `401` ends the key for good.** A `401` to a request sent
    with the session's key forgets the key, drops it from the store and
    leaves it for the next key to revoke. The store keeps its
    `auth-source` login as dead, so no login reads it again, revoked or
    not: a netrc file cannot delete the line.
  - **The next login** reads only the store's own key, revokes each key
    left (a `200` or a `404` clears it; the store's own key ID is never
    revoked), and resumes the sync and every Note a `401` stalled.
  - **A login while signed in is refused,** as identity.md's step 1 says.
  - **I4: `techo-sync-logout`** revokes the key with itself, forgets it
    and keeps the work. It says when the revoke got no answer and when
    the key's line is still in `auth-source`.
  - **`techo-sync-keys` and `techo-sync-revoke-key`:** the account's
    keys, every page; another key revoked by its ID.
  - **I7: `techo-sync-rotate-key`.** The new secret is held at once and
    stored as `KEY-ID/2`, `/3`. With no answer the old secret is tried
    once; a `401` to it ends the key.
  - **A command's request** waits for the request out and holds the pump
    and any owed request; if the wire stays taken or the key was refused
    meanwhile, nothing is sent and the person is told.
- **Simpler than identity.md, and why:**
  - **No rotation record.** One request is on the wire at a time and the
    rotation waits, so no other request can meet a `401` during it. A
    crash mid-rotation leaves the old secret stored; the next login's
    account check is the guide's one try, and a `401` there ends the key.
  - **A late login answer has no path.** Both transports end a request
    at `techo-http-timeout`, before the login stops waiting. A login
    whose answer is lost still says a key may have been made;
    `techo-sync-keys` lists it.
- **Not done:** the login-wait file (M1b3: its place is the data
  directory). A backend that can delete an entry is not in the
  container, so the delete itself is unchecked; what the person is told
  is checked both ways. Two stores on one server: a login reads the
  newest `auth-source` line while its store has no key, which can be
  the other account's, and is then refused as another account's without
  asking for the password (M1b3, where the store is the account's).
- **Evidence:** `make check-all` in the container; on the host
  `make check-e2e`, `make check-e2e-kills` and
  `make check-e2e-breakages`. The tests were written with the code;
  the [mutation record](shell-mutations.md) shows each can fail.
- **One review round,** read-only, on Opus (212k tokens, 14 minutes).
  Four wrong results, all fixed and pinned: a wrong password at a login
  while signed in ended the live key; a logout then a login sent the
  revoked secret again; an owed request went past a command's hold, so
  a rotation reported a try it never made; a command sent with no key
  after a `401` during its wait.
- **Trap:** the netrc backend puts a new entry first, so a read for any
  login returns the newest key ([traps.md](traps.md)).

### M1 slice M1b1: the login's checks (2026-12-09)

- **Delivers,** in the shell's login, four of the rows where production
  differed from the owner's decisions
  ([one-note.md](one-note.md#production-differs)):
  - **I9:** a login to plain `http:` is refused unless the server is this
    machine or `techo-sync-allow-plain-http` is set. Nothing is sent.
  - **The store is one account's.** A login, or a stored key, that
    answers for another account is refused; the cursor and the records
    are neither sent nor changed.
  - **I5:** a fresh key that is not kept (auth-source cannot store it,
    the server does not say whose it is, or it is another account's) is
    revoked with itself. If the revoke does not answer `200`, the person
    is told the key's name and ID.
  - **I6:** the key is bound to the `techo-sync-server` it signed in to.
    On another address nothing is sent, the key leaves memory, and the
    person is told to log in; the work is kept.
- **Not done:** the scope directory, the locks and the marker (M1b3,
  M5a); a `401` dropping the key, logout, `techo-keys`, rotation, the
  login-wait file, a late login answer (M1b2). The identity machine is
  not ported: the login is still one command that waits.
- **Evidence:** `make check-all` in the container; on the host
  `make check-e2e`, `make check-e2e-kills` and
  `make check-e2e-breakages`.
- **No agents, no review round.**

### M1 slice M1a5: a probe not settled meets a flag another Note set (2026-12-08)

- **The fault:** a new store, two Notes saved while the first one's
  probe is out, a server whose first answer shows its mark. The first
  Note's probe was set aside for the sync; the second Note was created
  and cleared fresh; the first then met `dispatch` in `probing` with the
  mark held, the flag set, not fresh and nothing in doubt. No model met
  that, so it waited for good (it stopped before M1a4). The same facts
  follow a probe answered `503`.
- **Delivers:** a named model spec of the `503` path
  (`test_create_a_probe_not_settled_meets_a_flag_another_note_set`); the
  create model already sent the create there, so only the table moved:
  one row no longer asks for a send in doubt (843 rows still). A shell
  spec of both paths, watched failing first. One tag mutant and one
  shell mutant.
- **A difference left as it is:** after an answer set aside, the model
  keeps the request out until a timeout; the shell sends it again once
  the sync is done. Both end at the same row here.
- **Evidence:** `make check-all` in the container; on the host
  `make check-e2e`, `make check-e2e-kills` and
  `make check-e2e-breakages`.
- **No review round:** one row widened, no shell code changed.

### M1 slice M1a4: wait instead of stop (2026-12-08)

- **The decision** (the owner, 2026-12-08): the tables stay strict.
  What changed is what the shell does with no row.
- **Delivers:** when no row takes an event the client raises itself (a
  send falling due, a read due again, a lost answer, a resume), the Note
  waits ([one-note.md](one-note.md#waiting)): nothing is sent, the
  record gains only `:waiting`, and each pump works its facts out again
  and takes the event once they differ. No timer. The person is told
  once; a resume tries it now. A waiting Note is not busy, holds up no
  other Note, and waits still in a later session. An answer with no row
  stops, as before; so do a save and `restore-learned`.
- **Two choices in the build:** a timeout in a session waits as a
  restart does, since the tables cannot tell them apart. A resume
  clears the wait and gives the Note its turn, and does not replay the
  stored event: a spent budget never changes by itself.
- **What it clears:** a Note resumed in `probing` while another Note's
  probe has set the flag is now created with nobody involved. A
  create's lookup lost on its fourth request during a hold, reproduced
  in this slice, waits where it stopped; two resumes carry it on, as
  before.
- **One review, two wrong results, one cause, fixed:** the wait ended
  only at the step of its own event. A waiting Note that a second
  restore moved on kept its wait: a read it owed was never sent, and a
  stall was never said. Any step now ends the wait. Two specs on the
  tables as they are, from the reviewer's probes, each watched failing.
- **Evidence:** `make check-all` in the container; on the host
  `make check-e2e`, `make check-e2e-kills` and
  `make check-e2e-breakages`. The records:
  [shell](shell-mutations.md), [store](store-mutations.md).
- **Not done:** the dead end under **Next**. Neither a stopped nor a
  waiting Note is listed at sign-in; there is no status command yet.
  The resume's neighbour of the round trip's second known gap now
  waits by the rule and is not run end to end.

### M1 slice M1a3: two new Notes share the flag (2026-12-08)

- **The fault:** two new Notes in a new store. One Note's probe set the
  server's flag while the other was still queued; the flag was set and
  still fresh, and the queued Note stopped with "no row". A resume
  stopped again until the other Note's create was answered.
- **The cause:** the model's only step for another Note was its write
  answered, which sets the flag and clears fresh together. Another
  Note's probe sets the flag alone. The shell was right to compute the
  pair.
- **Delivers:** the create model sends no probe on a flag already set:
  the Note goes straight to its create. One new row and one row
  widened (create 842 to 843). A named model spec and a shell spec with
  two Notes: both created, one node each, no stop.
- **A second fault, in the pump:** a Note's turn that sent nothing (a
  stall or a stop) ended the pump, and a Note due behind it waited for
  the next save, resume or poll; the poll is off by default. The pump
  now gives each Note a turn until a request is out, then the feed's
  page. A shell spec; a [trap](traps.md).
- **Evidence:** in the container `make test`, `make checkdoc`,
  `make check-models` and `make check-records`, and the tag and shell
  mutation records regenerated ([tag](tag-model-mutations.md),
  [shell](shell-mutations.md)); on the host `make check-e2e` and
  `make check-e2e-kills`. Six mutants added, each killed by a new spec.
- **No review agent was run:** one model line, two rows, one loop.
- **Not done:** a Note resumed in `probing` while the flag is set and
  still fresh stops with "no row" (reproduced; M1a4's first case). The
  model's skip for a Note already probing still asks only "not fresh";
  no spec reaches it.

### M1 slice M1a2: a lost probe stalls and resumes (2026-12-07)

- **The fault:** a new Note whose first request, the probe, got no
  answer four times stopped with "no row"; a resume stopped again; only
  forget and enrol carried it on. An offline first save did it.
- **The cause:** the create model already stalls there and resumes. No
  trace or exploration went that deep, so the strict table had no row.
  The shell's facts and events matched the model's.
- **Delivers:** a named spec in the create model, and from it three
  rows (create 839 to 842): the lost probe with the budget spent, and
  the dispatch that stalls it. The stall says "no answer after 4
  requests; resume to try again". A shell spec and a store spec: the
  stall, the resume to one node, and the same in a later session.
- **Evidence:** in the container, `make check-all` up to the store's
  mutants, then `make check-mutations` and `make check-records` once a
  mutant was added (the models were not run again); on the host
  `make check-e2e` and `make check-e2e-kills`. Three mutants, each
  killed by a new spec ([tag](tag-model-mutations.md),
  [shell](shell-mutations.md)). The M1a review's probe now ends with one
  node.
- **A second fault, in M1a's store, found by a check that failed:** a
  record read by its ID could come back as absent, about once in a
  thousand reads. The store read through an SQLite cursor with the ID
  bound; SQLite keeps a pointer to a bound string, and Emacs moves the
  bytes when it collects garbage between the cursor's opening and its
  step. A Note then stopped with "no row", or its state read as nil.
  `make check-all` failed on it twice, at
  `techo-sync-test-a-copy-of-a-note-blocks-both`. The store's read now
  binds no value and refuses one; an ID goes into the SQL in
  hexadecimal. Two store specs (one in a child Emacs, where the old
  read misses 2 lookups in 100, every run) and three mutants, killed
  ([store](store-mutations.md)). A [trap](traps.md).
- **No review agent was run:** one rule, three rows; checked by the
  M1a reviewer's probe and by hand.
- **The inventory, for the strict-tables question.** For each state and
  each event a restart or a resume raises, the fact combinations the
  shell can compute that have no row, filtered by what the code, one
  Note and the contract allow (`inventory.el`, in the slice's scratch).
  Under the contract with one Note, what is left that a person can
  reach:
  - **Reproduced:** two new Notes sharing the flag (under **Next**).
  - **Known:** a write whose base's mark is stale at `waiting`, the
    round trip's printed gap, and its neighbour at a resume.
  - **Likely, not reproduced:** a create's lookup lost on its fourth
    request during a hold.
  - **Not judged:** the upload's `looking` on `recover` (91
    combinations) and most resumes of a stalled upload (299).
  - Every other pair needs a server from before request IDs or the
    mark, or cannot be reached.

### M1 slice M1a: the store (2026-12-07)

- **Delivers:** [store.md](store.md).
  - **`techo-store.el` on SQLite,** behind the same functions; in memory
    when no file is named, which the unit tests use. 0i's wrapper: no
    nested transaction, BEGIN and COMMIT checked, reads through a cursor,
    one write path, WAL, `synchronous=FULL` and the 100 ms wait each read
    back. Records are stored whole, as printed Lisp, under a schema
    version; an unknown database is refused by name and left as it was.
  - **The floors:** Emacs 30.1 and SQLite 3.39.3, refused by name before
    the database opens.
  - **One transaction per event in the shell.** A request goes on the
    wire only after the commit that records it as out. A restore's sync
    record and every Note's hold commit together.
  - **Restart:** each request that was out is taken as a timeout; the
    cursor is kept; a stalled sync and a file changed since it was last
    taken are shown at sign-in.
  - **The feed:** an item's acknowledgement commits after its write, the
    cursor after the last item. Not the milestone's one commit a page;
    [milestones.md](milestones.md#m1a-the-store) says why.
- **Evidence:** `make check-all` in the container; on the host
  `make check-e2e`, `make check-e2e-kills` (19 kill points with each
  transport; 20 since M1b3b) and `make check-e2e-breakages`. In ERT the round trip is
  cut just before and right after each of its 19 commits (20 since M1b3b). A child Emacs
  killed around a commit leaves all of it or none
  (`probe-store-kill.el`). [store-mutations.md](store-mutations.md).
- **One build, one review, one fix round.** The review found three
  wrong results. Fixed: a stalled sync not shown again after a restart;
  a save cut before its commit never noticed (now named to the person,
  not sent: M1c decides). Not fixed here: the `probing` stop, fixed in
  M1a2.
- **Not done, and where it goes:**
  - A kill between a file write and its acknowledgement (M1c).
  - The store's place, the scope and locks, a busy store in a save
    (M1b).
  - A restart counts the lost request against a Note's budget of 4, so
    a Note cut during a restore can stop and need a resume.
  - A failed commit on forget; a quit inside a transport's call or just
    after BEGIN ([store.md](store.md#bounds-and-not-done)).
  - Only process kills are tested, not power loss.
- **Questions for the guide:** none.
- **Traps:** three, each reproduced ([traps.md](traps.md)).

### M1 slice M1r4: an interrupted hold stays held (2026-12-06)

- **Scope:** reduced on purpose. The owner judged that modelling server
  restores had reached diminishing returns: one general rule, one build,
  one review, and only a wrong result fixed after it.
- **Delivers:**
  - **The rule,** in the create and upload models, the tables and the
    shell: whatever meets a hold but its own answers (a timeout, a 5xx, a
    `401`, a save, a late answer, a second restore, a crash, a resume)
    leaves the Note held and starts the hold again from the read of its
    node, within the request's budget of 4, then stalls for a resume. A
    held upload could not be resumed before.
  - **A second restore in the models,** only while a request is held, and
    with it the specs for the guide's "Every read of one sync shows the
    same mark. If two differ, start the sync again."
  - **A model fault the new run found:** a held request's own `200`,
    taken after a crash lost the release, left it held, and a later save
    was sent while held. Fixed.
  - **`make check-e2e`** answers a hold's read with a `503` after a real
    restore, and resumes.
  - Rows: 839 create, 1,488 upload; the queue and the sync unchanged.
- **Review:** one, read-only, for wrong results only. It found two, both
  in the upload model, both ending with the person's text overwritten by
  an older text of their own and no review. The shell reaches neither:
  it stops before reading a landed write's revision back (M2b).
  - **The new restart also fired while a given-up write's copy was being
    read,** skipped that read, and merged our own landed write as a
    peer's. Introduced by this slice; the restart is now kept to the
    hold's own two steps.
  - **A given-up request found landed before a sync was never asked
    again after it.** Older than this slice, and on `main` with one
    restore; five reviews of M1r2 missed it. Fixed in upload and create.
  - **Why the checks missed both:** the rule "our own landed write is the
    base, never merged as a peer's" was not checked after a restore. It
    is now, and fails on all four traces with the fixes taken out. No
    exploration reaches them; three named specs and the check hold them.
- **Evidence:** `make check-all` in the container; on the host
  `make check-e2e` and `make check-e2e-breakages`. The records:
  [tag](tag-model-mutations.md), [machine](machine-mutations.md),
  [shell](shell-mutations.md).
- **Not done:**
  - **The `401` to a write from a base read before the last sync** did
    not fall out of the rule; `make check-e2e` still prints it as a
    known gap.
  - **A create the replaced database established** ends dead in upload,
    its text kept: a known limit of a restore, printed as a known gap.
  - The queue. `restore-learned` in the states with no row.
  - One interruption during the hold of a request already sent once ends
    in a budget stall the person resumes: the hold spends the request's
    own budget.
- **Traps:** three, each reproduced ([traps.md](traps.md)).

### The pin moves to 748a236 (2026-12-06)

- **Delivers:** the pin at Techo `748a236`: the tags' normalise route
  ("Ask what a tag would be stored as") and three restore-mark sentences
  M1r2 asked for (its questions 3, 4 and 7) are contract. 47 citations
  renumbered: 10 of the guide, moved 50 lines with their text unchanged,
  and 37 of the server's source. Every quoted span of the guide found
  again in it. The client does not ask the normalise route yet (M4a).
- **What this build does, not the guide:** nothing the probes or the
  models rely on changed; the trace export loads no changed file, so the
  27 trace files stand.
- **Evidence:** on the host, `make check-server`,
  `make check-tag-normalization` (its record re-taken: the hash of
  `tags.sls` changed, its tag rules did not), `make check-e2e` and
  `make check-e2e-breakages`; in the container `make test`,
  `make checkdoc`, `make check-models` and `make check-records`. The
  mutation suites were not rerun: no model, table or shell line changed
  but three docstrings.
- **Not done:** a named spec for "Every read of one sync shows the same
  mark. If two differ, start the sync again." Run in the upload model
  and in the shell, the sync does start again and nothing settles; the
  Note then stops at the second restore, with no row. M1r4 carries it.

### M1 slice M1r3: the restore mark in the shell (2026-12-06)

- **Delivers:**
  - **`techo-http.el`** reads `Techo-Mark` (16 lower-case hex digits, else
    none), sends it on a write, and knows a `412` `restored`, on both
    transports.
  - **`techo-store.el`** (still in memory) keeps the client's one sync
    record, the mark with each base, and with each waiting write its mark
    and the node as it was.
  - **`techo-sync.el`** runs `techo-machine-sync`: every answer goes
    through it first, the feed's too; while a sync is due or stalled only
    its read, `GET /v1/changes/latest`, goes out; a restore steps every
    Note. Rule 1's read and rule 5's hold, read, lookup and re-send on the
    node as it was. M1r2's stubs are gone.
  - **The tables are closed over each event's facts.** M1r2's closure
    named only facts some row of the event already named, so a table took
    a late answer of the replaced database that no model let through. The
    generator now asserts that no row takes an explored key with one fact
    turned. Rows: 793 create, 1,384 upload, 565 queue, 21 sync.
  - **A guard in the shell:** a step whose facts include one no key of its
    event holds stops the Note. It is load-bearing: the export and the
    shell compute `held` for every event.
  - **Two shell faults the stricter tables found:** `pending` computed
    outside `idle`; and the request ID read from the echo on a `401`,
    which the guide says to read nothing from.
- **Evidence:** `make check-all` in the container; on the host
  `make check-e2e` (three real `techo restore`s: four Notes sharing one
  sync; a proxy that strips the mark, the stall and a resume; a restore
  from before any key) and `make check-e2e-breakages`. The records:
  [shell](shell-mutations.md), [machine](machine-mutations.md).
- **Review:** one read-only review found no wrong result. It found the
  first gap below, seven specs that no mutant of their rule failed (each
  now has one), and three stop messages that were false (now true).
- **Not done; each stops a Note where it should recover, and is the
  models' (M1r4, proposed):**
  - **A hold met by anything but its own answers:** a timeout, a 5xx, a
    save, a late answer or a second restore during the hold's read or
    lookup. No model met it, so the Note stops; a held upload's resume
    stops it again.
  - **A `401` to a write from a base read before the last sync:** the Note
    stops; it should stall to log in again. `make check-e2e` prints it as
    a known gap, not a pass.
  - **A create the replaced database established** ends dead in upload.
    Also printed as a known gap.
  - `restore-learned` has no row in upload's `refused`, `probing`,
    `looking` and `stopped`, nor create's `probing`, `checking`, `merging`
    and `review`.
- **Also not done:** a held write the backup kept stops, saying it landed:
  reading its revision back is M2b's. The sync record and each Note's
  hold need one transaction (M1a).
- **Guide:** M1r2's eight questions were answered; three are contract on
  Techo `main` at `748a236`, past the pin
  ([restore-mark.md](restore-mark.md#questions-for-the-guide)). One of
  them misread the server's wrong-client traces as its reference client;
  corrected there.
- **Trap:** one, reproduced ([traps.md](traps.md)): a closure over the
  facts a row names is not a closure over the facts a key holds.

### M1 slice M1r2: the restore mark in the models (2026-12-05)

- **Delivers:** [restore-mark.md](restore-mark.md), and the mark in the
  create, upload, queue, incoming and bulk tag models by the guide's five
  rules:
  - **A mark with every base;** a write that names a revision carries the
    mark its base was read in, any other the mark synced to. An install
    from before the mark reads a base again before writing it (rule 1).
  - **The sync's own read gives the mark.** An answer that shows another
    mark, or a first one, is set aside and a sync falls due; the mark
    synced to is the one shown by a read sent after it. While the sync is
    due no answer settles anything and nothing else is sent; a resume
    asked meanwhile is kept. A read that shows no mark stalls the sync,
    visibly, after its budget.
  - **After a restore:** every request sent with the old mark is held, its
    node read again and its ID looked up; it goes again unchanged only on
    the node as it was, else it is decided as after a `412`.
  - **The tables regenerated,** with a fourth, `techo-machine-sync`, shared
    by the three machines. A restore reaches a node as one event,
    `restore-learned`. A row now takes only combinations of facts a model
    met: the generator closes each row over the explored keys, and any
    other combination has no row.
  - **The server's six restore trace files replay whole,** every mark
    compared; `MARKED` in
    [check-request-traces.py](check-request-traces.py) is empty and the
    check keeps it so.
  - **The shell is not taught the mark** (M1r3): no mark fact holds in it
    and a mark effect stops the Note. One row not about the mark is new to
    it: a create whose budget is spent stalls, at the same 7 sends as
    before.
- **Evidence:** `make check-all` in the container; on the host
  `make check-e2e` and `make check-e2e-breakages` against the stricter
  tables. The incoming core's three `techo restore` runs end with no write
  of ours landed over another device's version (6, 170 and 0 in 0h); the
  170 remains only on a server that shows no mark, the 8 only after a
  file swapped in by hand. The mutation records:
  [tag](tag-model-mutations.md), [operations](operations-mutations.md),
  [feed](feed-contract-mutations.md), [bulk](tag-bulk-mutations.md),
  [machine](machine-mutations.md), [shell](shell-mutations.md).
- **Five review rounds.** A read-only review after the build and after
  each of four fix rounds. The first four each found a wrong result,
  fewer and narrower each time: a merge and a queue lookup keeping a head
  of the replaced database; a mark handed to the client by the model, that
  no client could know; a late answer settling a write while a sync was
  due; a queue create under recovery ending dead. The fifth found none.
  From round four the queue's restore runs were widened until the model's
  own checks found the fault first, and the queue model prints which
  phases and kinds of step a restore's sync met and fails if a required
  one is missing.
- **Not done, and where it goes:**
  - **One end is not yet right:** a create established by the replaced
    database before any sign of the restore ends dead in upload, not
    reviewed. No single-machine model can show it; it is M1r3's first
    end-to-end target.
  - The shell (M1r3). A second restore, and a mark that comes back. The
    kinds no restore run has: purge, move-children, trash, untrash,
    unarchive, wontdo, reopen, link and unlink edges, the tag command, and
    the review and watch phases
    ([restore-mark.md](restore-mark.md#bounds)).
  - A reached coverage cell shows a sync met such a record under every
    check, not that each line of its handling there is needed.
- **Decisions waiting on the owner**
  ([restore-mark.md](restore-mark.md#open-for-the-owner)): a merge from a
  base the restore may have lost (proposed: settle decides first, M2a);
  whether a create should stall sooner than 7 sends; a fresh client's
  first mark; the sync's stall and its words.
- **Questions for the guide:** eight, one list
  ([restore-mark.md](restore-mark.md#questions-for-the-guide)).
- **Traps:** five, each reproduced ([traps.md](traps.md)): the mark synced
  to joining the marks left; an outcome of the replaced database surviving
  the sync; a `restored` refusal showing the synced mark dropped as late;
  a restore spec whose backup comes after the write; a first mark taken
  from whichever answer came first.

### M1 slice M1r1: the pin moves to 6c2d7a1, PR #18 (2026-12-04)

- **Delivers:** the server pin moved from `453cf48` to `6c2d7a1`, Techo
  `main` after its slice 11 (the restore mark) and the guide sentences of
  `0af1484` and `76314ad`:
  - **Citations:** every `file:line` of the server re-checked at the new
    pin. Only five source files and the guide changed between the pins;
    68 citations into them renumbered, 4 unmoved. Six cited spans changed
    text, none against the sentence relying on it: the order of checks
    gained the mark (`node-routes.sls:79-121`, `99-118`, `111-112`), the
    feed's job takes the mark from its wrapper (`node-routes.sls:1096-1107`),
    the cursor's comment grew (`feed.sls:34-44`), and the guide's `id` row
    now says "wherever an id is sent" (`api.md:157`). Every guide sentence
    the plans quote is still in the guide, word for word.
  - **The guide's new sentences, marked as contract** in the plans that
    asked for them: [tags.md](tags.md#questions-for-the-guide) 1, 3 and 4,
    and 2's "never refuses"; [incoming.md](incoming.md#questions-for-the-guide)
    Q1, the cursor's 255 characters, and Q3 by the mark;
    [body-contract.md](body-contract.md#questions-for-the-guide) id case and
    "kept as sent"; [identity.md](identity.md#questions-for-the-guide)'s
    three; [one-note.md](one-note.md#contract-questions)'s 401 challenge.
  - **The restore mark** is the guide's at the pin; ours sends none, so
    every write is judged as before. Where a plan said the restore window
    could not be closed, it now says the mark closes it, in M1r2 and M1r3.
  - **The server's traces:** its export at the pin, 27 files, from a `git
    archive`: the 21 held are byte for byte the same, and the six restore
    files are added to [request-traces/](request-traces/).
    [check-request-traces.py](check-request-traces.py) replays them up to
    each trace's first restore, where the mark starts to matter, and fails
    once a listed file replays past it (M1r2 empties `MARKED`).
- **Evidence:** at the new pin, on the host: `make check-tag-normalization`,
  `make check-server`, `make check-e2e` and `make check-e2e-breakages`
  (the fourteen breakages each fail the round trip). Both results files
  differ from 0g's only in `server_revision`. In the container:
  `make check-help`, `make test`, `make checkdoc`, `make check-records`.
- **Not done:** the mark in the models (M1r2) and in the shell (M1r3); the
  six restore traces past their restore; `make check-models` and
  `make check-mutations` at this commit are the coordinator's.
- **Traps:** none new.

### M0 slice 0l: close M0, PR #17 (2026-12-03)

- **Delivers:** the re-cut, [milestones.md](milestones.md), accepted by
  the owner on 2026-12-03: M1 to M5 on the queue and the contracts, every kind
  and command placed, and every item M0 carried forward in one milestone
  slice, blocked on the server, or decided against.
  [m0.md's coverage](m0.md#coverage) rewritten: one row per gap with its
  status, the check that holds it, and the slice that owns what is left.
  The contradictions between records fixed, later decision first. The
  production headers raised to Emacs 30.1 (I10). Where production differs
  from an owner decision: [one-note.md](one-note.md#production-differs).
- **Review:** one read-only adversarial review of M0's output, which
  opened each check. Of the 60 gaps: 31 Closed, 12 Prototype, 13 Partly,
  4 Designed, none open. It found:
  - 0l's own "Done when" could not be checked: the coverage table had no
    status column.
  - D3: the archive scan is designed, but the scan prototype's test holds
    the opposite (it skips `_archive` files). Now M3e's.
  - Work handed to 0i that 0i did not take, with no owner: the archive
    scan, `org-id` registration, the metadata restore write, the re-key
    write, the local trash file, the merge's undo record. Each now has a
    slice.
  - Production differs from four owner decisions (the Emacs floor, I5,
    I6, the account scope) and from 0i's blocked writes. The floor is
    fixed in the headers; the rest are M1b and M1c's.
  - The two changes the models miss (another Note's echo no longer
    clearing `fresh`; `settle` keeping `settled`) are caught only by the
    export's comparison, which `make machine-traces` overwrites. M1d.
  - Seventeen contradictions between documents, and status words that
    disagreed with decisions.
- **Spot checks:** ten close-out claims checked, all but one by running
  them in the container. Nine held: the spec counts of every suite, the
  review's five incoming traces, the runner's refusals, the batch-fsync
  trap, a mutated table row failing the replay, and fourteen breakages
  listed for `make check-e2e-breakages` (read, not run). The scan budget probe failed 3 of 4 runs for the reviewer
  under load (worst chunk 40.9 to 41.9 ms against 40) and passed 6 of 6
  for the coordinator: its margin is thin (M5c).
- **Merged:** the twelve open M0 PRs, squashed on 2026-12-03.
- **Not done:** the owner's acceptance of the re-cut, and of its two
  "decided against" items and the incoming port's move to M2a.
- **After the re-cut was accepted:** the server's guide gained the restore
  mark and the six guide items on its `main`. Both wait on a pin move;
  [milestones.md](milestones.md#blocked-on-the-server) says so.

### M0 slice 0k: one Note end to end, PR #16 (2026-12-03)

- **Delivers:** the shell around 0j's tables, [one-note.md](one-note.md):
  - **Round trip:** log in, with the key in `auth-source` and reused by a
    later session; enrol; a save probes, then creates; a later save
    replaces; the feed is paged and a newer version is written into a
    closed, clean file by the worker's write.
  - **Stops:** anything the slice does not handle stops that Note, or
    the feed, once, with a message; a stop is atomic and resumable. An
    ID in two files blocks both.
  - **Local edit** means the file's projection against the projection
    last agreed, so a server value that only normalises differently
    sends nothing.
  - **Transports:** url.el and curl behind one interface, measured with
    text in every script.
  - **Tables:** 0j's generator now gives a row to every named and
    explored transition, so a quick second save or a stale answer no
    longer stops a Note.
- **Evidence:** 763 shell ERT specifications (84 at the time); the
  [mutation record](shell-mutations.md); fourteen deliberate breakages
  each fail `make check-e2e`.
- **Review:** one read-only review found four faults that lose text,
  send a write nobody made or expose the key (a save during the node
  read overwritten; url.el unable to send text that is not ASCII, and
  printing the key; `url-debug` logging the key; a normalised remote
  value uploaded back) and six real gaps. One fix round took all.
- **Not done:**
  - The records are in memory: a crash loses the cursor, any frozen
    request and the agreement. The key survives.
  - The incoming core, the merge after a `412`, recovery reads,
    re-keying and live buffers are M1's.
  - A failed directory sync after the rename is agreed at once and not
    retried, unlike 0i's prototype.
  - The cap on a create's resends is the shell's own rule, not the
    model's.
- **Decided 2026-12-03:** the person's next edit sends Org's form (a
  trimmed title, a final newline) over another device's, as the body
  contract says. A failed directory sync is agreed at once while the
  store is in memory; M1's first slice puts SQLite behind the store and
  takes 0i's rule with it (acknowledge only after the sync succeeds). The transport is decided: url.el. The guide
  questions of 0e, 0f and 0k went to the server session on 2026-12-03.
- **Traps:** five, in [traps.md](traps.md).

### M0 slice 0j: machines as data, PR #15 (2026-12-03)

- **Delivers:** `techo-machine.el`, the first production module: the
  create, upload and queue machines as pure transition tables, read by
  one step function. [machines.md](machines.md) is the design note.
  - **The link to the models (V5):** the Python models export every named
    specification that moves a machine, and every transition their
    explorations take. ERT replays the first and checks the tables agree
    with the second. A stale export fails `make test` or
    `make check-models`.
  - **Guards and effects:** every guard condition is shown needed; an
    effect names one durable field and whether it is set or cleared.
  - **Build:** `make checkdoc` (checkdoc and the byte-compiler, warnings
    as errors) and `make machine-traces`.
- **Evidence:** the [mutation record](machine-mutations.md), which
  mutates the tables, the export and the models themselves.
- **Review:** one read-only review found the first claim only narrowly
  true: specifications that call the model directly were not exported,
  most guard conditions were unchecked, and effects hid which value was
  written. One fix round took all.
- **Not done:**
  - **Incoming.** The 0h core is pure functions over one record, with no
    control state and no event traces. The owner decided on 2026-12-03 to
    leave it out: the core is ported in M1 and checked against its named
    specifications.
  - Explored transitions that no named specification reaches have no row
    (most are stale answers); machines.md lists them by state. (Note,
    2026-12-03: since slice 0k every explored transition has a row;
    machines.md, "What is outside the tables".)
  - The tables are generated from the exported evidence
    (`machine_tables.py`, `make machine-tables`); `make test` checks the
    committed tables are what the generator gives.
- **Found in earlier models:** two changes that the create and queue
  models' own specifications and explorations do not notice (another
  Note's echo no longer clearing `fresh`; `settle` keeping `settled`).
  The machine export now catches both. (Note, 2026-12-03, slice 0l: only
  until `make machine-traces` regenerates the export; M1d adds specs to
  the models.)
- **Traps:** two, in [traps.md](traps.md).

### M0 slice 0i: the local boundary, PR #13 (2026-12-02)

- **Delivers:** [local-boundary.md](local-boundary.md) and its prototype
  [local-boundary.el](local-boundary.el); the incoming-write, Org-tag and
  promotion prototypes now follow it:
  - **Transactions:** one wrapper; nesting signals; reads through a
    cursor (L1).
  - **The worker's write:** raw bytes read as strict UTF-8, a temporary
    file, fsync, a re-check of the target, rename, directory sync; no
    save hook; refusals become reviews with named reasons (L2, L3, L10).
  - **Buffers:** found by truename and inode; view kept; the remote
    change is not an undo step (L9, L11, L14).
  - **Scan:** lock, backup and conflict files skipped, an ID in two files
    blocks both, chunks of 10 files measured against a budget (L7, L12,
    L15).
  - **Changes outside Emacs:** status then hash, an older base is a
    rollback, a bulk guard (L8). **Two running clients** on one synced
    tree are detected by heartbeat files and refused (decision 9).
  - **Promotion:** dirty capture buffers kept, the subtree kept until the
    create is acknowledged (L6, B4). An untouched intent is retired (L4).
- **Evidence:** 50 local-boundary ERT specifications, 73 incoming ERT
  specifications, 71 org-tag ERT specifications; three mutation records
  ([local boundary](local-boundary-mutations.md),
  [incoming writes](incoming-write-mutations.md),
  [Org tags](org-tag-mutations.md)); the scan probe in
  `make check-probes`.
- **Review:** one bounded read-only review found two faults that lose
  the person's text (a coding cookie double-encoding it; a racing sync
  tool's edit overwritten without a question) and nine real gaps. One
  fix round took all.
- **Not done:** no production code and no shell wiring (nothing calls
  the heartbeat, start-up recovery or the conflict-copy display yet).
  Promotion does not yet check moved buffers, two buffers on one file or
  buffer coding. The index transaction and the routine pass each block
  for more than 50 ms on 2,000 Notes (J11). No power loss was tested.
- **Traps:** nine, in [traps.md](traps.md).

### M0 slice 0h: incoming, corrected, PR #12 (2026-12-02)

- **Delivers:** [incoming.md](incoming.md), [feed-contract.md](feed-contract.md)
  and [bootstrap.md](bootstrap.md) rewritten, each proposed:
  - **Cursor:** opaque text up to 65,536 bytes, never parsed (I2).
  - **410:** a rebuild, then each node is settled by reads and request-ID
    lookups; a new cursor format sends no pending edit to review (I1).
  - **404:** a plain 404 on any read pauses that node's reads; only the
    feed's purge row, an echoed answer or a replay makes it Dead (I3).
  - **Rollback:** six proofs, the `(revision, updated)` fingerprint among
    them; an own write is provisional until its row arrives (I4).
  - **Purged with unsent edits:** a re-key operation, or keep local only
    (I5, O3; the owner's choice, H1 and H3).
  - **Heads, epoch, links fence, scan** (I6 to I9) and the durable
    records for slice 0i (I10).
- **Evidence:** named incoming specifications, 111 at the time (128
  since M1r2); nine explorations,
  every state drained; the [mutation record](feed-contract-mutations.md).
  The review's five traces are named regression cases, and every mutant
  the review wrote is killed.
- **Review:** one bounded read-only review found three faults that lose
  data or stop a node (a wrong "confirmed" after a restore, our own write
  taken for a peer's, a proxy's 404 killing a live node) and twelve blind
  changes the suite missed. One fix round took all.
- **Not done:** no production code. After a restore, a write of ours can
  land over another device's version unnoticed; the explorations count
  those ends, and Q3 asks the guide to close it. Re-key is not modelled.
- **Traps:** six, in [traps.md](traps.md).

### M0 slice 0g: tags, corrected, PR #11 (2026-12-02)

- **Delivers:** three sections of [tags.md](tags.md), each proposed:
  - **Proven, refused, unproven.** `techo-tag-classify` in
    [tag-normalize.el](tag-normalize.el). The server's refused lists are
    ported and held to the server's own, code point by code point, by the
    host probe and by an ERT against its record. The U+FE0F strip is
    offered, never silent.
  - **When a tag difference goes to review.** Five rules. `日本` added
    offline with the remote's tags unchanged syncs without review (T1).
  - **The bulk command.** Names frozen as typed, the rewrite at the first
    accepted answer, a step budget only the person resets, and a model:
    named bulk specifications, 29 at the time (33 since M1r2), and five
    explorations run to a fixpoint.
- **The server pin moved** from `eec26de` to `453cf48`: 69 citations
  re-checked, both server probes rerun on the host.
- **Evidence:** named tag specifications, 244 at the time (326 since
  M1r2); org-tag ERT specifications, 70 at the time (71 since slice 0i);
  mutation records for [the tag models](tag-model-mutations.md),
  [the Org boundary](org-tag-mutations.md) and
  [the bulk command](tag-bulk-mutations.md).
- **Review:** one bounded read-only review found no fault in the review
  rule and 19 findings elsewhere, 8 of them real gaps; one fix round took
  all. Its blind mutants that survived are now in the runners.
- **Not done:** no production code. Not modelled, and listed as bounds in
  tags.md: saves after the rewrite, a server refusing the new name in a
  node write, the record's end. Product choices G1 to G5 and four guide
  questions wait on the owner. (Note, 2026-12-03: G1 to G5 were decided
  on 2026-12-02, [tags.md](tags.md#product-choices).)
- **Traps:** four, in [traps.md](traps.md).

### M0 slice 0f: identity, credentials and ownership, PR #9 (2026-12-02)

- **Delivers:** [identity.md](identity.md), proposed; the state machine
  `identity-machine.el` and the shell's decisions `identity-shell.el`; 55
  identity ERT specifications in `make test`, which also check the
  document's tables column by column; a 28-case two-process probe
  `probe-owner-lock.el` in `make check-probes`; its own mutation runner
  ([record](identity-mutations.md): 119 mutants: 118 killed, 1 survived,
  which is equivalent); twelve traps, each reproduced.
- **Closes:** D8, L13 and the production plan's lock question, in design,
  prototype and probe.
- **Checked:** `make check-all` in the container.
- **Two locks, not one.** A scope lock in the data directory and a tree
  lock, `.techo-lock`, in the Org tree: two Emacs with different data
  directories could otherwise both own one tree (I13).
- **Reviewed once, read-only, bounded.** Four serious defects, each
  reproduced and repaired: reading the lock file from Lisp inside the
  owner freed the lock; the lock did not cover the tree; a login answer
  nobody awaited left a live key unrevoked; `auth-source-debug` printed
  the secret. Thirteen lesser ones repaired too. The reviewer's blind
  set of twelve mutants all survived the first 32 specifications; all
  are in the runner now, adapted, and killed.
- **What remains of the lock's weakness, stated in the design:** a
  `call-process` given the lock file as input frees the scope lock, and
  the owner notices only at its next check, by its session token; the
  tree lock has no token.
- **For 0i:** Emacs 30's `sqlite-execute` and `sqlite-select` return a
  partial result with no error under a busy or corrupt database. The
  store must read through a cursor; the earlier prototypes
  (`incoming-write.el` among them) did not, until slice 0i.
- **Not done:** the owner's I1 to I14 (decided 2026-12-02; note of
  2026-12-03, [identity.md](identity.md#decisions-flagged-for-the-owner));
  three guide questions; Emacs 30.1
  itself is not run (I10); the login UI, the transport's `http:` rule
  (I9) and change detection for a second Emacs's edits (0i).

### M0 slice 0e: the Org contract, PR #8 (2026-12-02)

- **Delivers:** [body-contract.md](body-contract.md), proposed; the pure
  prototype `body-contract.el` (project, inject, merge, steps); 76
  body-contract ERT specifications in `make test`, with a seeded fuzz
  that uses Org's parser as oracle; its own mutation runner
  ([record](body-contract-mutations.md): 159 mutants: 159 killed, 0
  survived); five traps, each reproduced.
- **Closes:** D1, D2, D3, D5, D7, D10, T2, T6, L5, L10 and the Org halves
  of D4 and D6, in design and prototype.
- **Checked:** `make check-all` in the container.
- **Local text is what Org's parser says it is.** The first prototype
  used its own line rules and disagreed with Org; a clock, a LOGBOOK, a
  logged note, a title and a Contact block are now asked of Org in a
  temporary buffer.
- **Reviewed once, read-only, bounded.** Five serious defects, each
  reproduced and repaired: a logged note's second paragraph sent as body;
  a deleted content-type line converting a Markdown node; clock data
  re-homed under a twin heading; an incoming planning line written where
  Org does not read it; two clock spellings sent as body. Eleven lesser
  ones repaired too. The reviewer's blind set of twelve mutants all
  survived the first 56 specifications; ten are in the runner now and
  killed, two mutated rules that no longer exist.
- **Consequences of the repairs:** `TECHO_CONTENT_TYPE` is written on
  every node (F10); a heading renamed or removed above clocked text
  sends the next incoming body change to review; local text between a
  heading and its planning line moves after it on the next body write.
- **Refines accepted tags.md:** an empty `TECHO_TAGS` value clears. The
  tag prototype `org-tags.el` still reads it as invalid; production
  follows the contract.
- **Not done:** the owner's F1 to F10 (decided 2026-12-02; note of
  2026-12-03, [body-contract.md](body-contract.md#decisions-flagged-for-the-owner));
  seven guide questions; the save
  policy, archive-file scan, `org-id` hook, restore writes and read-only
  block (0i); trashed folders above a node (0h); named-zone DST,
  duplicate IDs in a shared file, `org-odd-levels-only` and inline tasks.

### M0 slice 0d: one operation queue, PR #7 (2026-12-01)

- **Delivers:** [operations.md](operations.md); the model
  `check-operations.py`, fifteen explorations each run to a fixpoint; named
  operations specifications, 109 at the time (137 now); its own
  mutation runner ([record](operations-mutations.md): every mutant
  killed at the time; 137 mutants: 137 killed, 0 survived now); the server-trace check extended to moves, links and two
  nodes (2,706 traces replayed in all).
- **Closes:** B1, D9, T3, the outgoing half of D6 and the dispatch half of
  T4, in design and model.
- **Checked:** `make check-all` in the container.
- **The model corrected the design four times** before any review: a bulk
  rename's sweep is owed while a call is out too; an untrash passes a
  held step; a folder's children are re-checked after every
  move-children answer; a parent is not ready while our own trash of it
  is queued or out.
- **Reviewed once, read-only, bounded.** Three reproduced traces, none
  losing what the server held: a child queued into a folder we then
  purged waited for ever; a purge passed a held step and skipped its own
  emptying loop; a create cancelled from an `unresolved` or `settled`
  review was forgotten though it had landed. All three are repaired and
  are named specs. The review did not reach links, bulk rename or crash
  atomicity, and ran no mutants of its own.
- **Rebuilt on the guide alone.** Seven things the build does and the
  guide does not say are labelled so; the model's server can behave the
  other way for each, and the client is checked against both. The folder
  purge was reordered (untrash, empty, trash, DELETE) so it no longer
  needs move-children to work on a trashed folder.
- **Not done:** the uncovered fallback, faulted reads and the upgrade are
  0c's models' and are not repeated here; props beyond a Task's status;
  the depth cap; the resolution UI for each review reason. 0e owns where
  each step comes from in Org, 0g the bulk machine, 0h the feed's part
  (edge IDs, a given-up carrier, a watched create, a dead parent's
  children).

### M0 slice 0c: outgoing protocol, second version, PR #6 (2026-11-30)

- **Delivers:** the create and upload designs and models rewritten; 167
  more named specs in `check-tag-nodes.py` (64 to 231); the
  two survivors listed for this slice killed and new mutants of both
  models added ([record](tag-model-mutations.md): 310 of 311
  killed at the time, the survivor equivalent; 317 mutants: 316 killed,
  1 survived now); two traps.
- **Closes:** B2, B3, O1, O2, O4, V2, T5, and the model half of O3.
- **Checked:** `make check-all` in the container. The review's stale-base,
  refusal and oracle scripts were rerun against the old models first and
  matched their recorded output. Server facts were read at the pin,
  the vendored `circuit` worker included. One run of the third round's design at deeper bounds than
  the routine ones (three peer actions to depth 6, two to depth 7, one
  with every fault to depth 7; 13 minutes) found nothing.
- **Reviewed nine times in all, read-only.** The first three, on the
  design before the request ID: Each review found data-losing
  defects in the round before it. First: a peer's tag change deleted when
  tags are omitted, the stale base returning after a merge or hand-off,
  title unmodelled, an oracle sharing the machine's rule. Second: Review
  keeping the stale base, a write refused with 412 taken as landed, a
  create base the server never held. Third: a refused create landing
  later from a copy in flight and not recognised, and a crash hiding a
  send. Each ran eight fresh mutants; three, five and three survived. All
  were fixed or adopted.
- **What the reviews showed.** The defects share one cause: after a lost
  reply the client can only guess from content whether its write landed.
  The [ask for a request ID](server-ask-request-id.md) came from this.
  The server planned it as its slice 10 and modelled it; its model found
  two more client rules (settle a given-up ID before a merge, head first;
  no refusal is final without the echo).
- **Rebuilt on the request ID** (the owner's decision, with a simple
  fallback). The probe, the confirming read, the candidate base and the
  list of unproven creates are gone. The models hold the server plan's
  properties (at most once; a final belief is true; no blind write; mine
  is mine; the echo is the promise). With the ID no review comes from
  uncertainty; without it the fallback never merges wrongly and counts
  its needless reviews. The server's 1,472 traces replay against our
  server model with no disagreement in what is compared. This rebuild had its
  first adversarial review on 2026-12-01: a server upgraded between two
  copies of one request broke it, and the oracle read the client's own
  tag acknowledgment. Both are fixed: a durable per-server flag, a probe
  before the first write, and a request "covered" only if every send of it
  went out with the flag set; an uncovered request's refusals are never
  final. A refused replace's ID is now given up and settled by rule 9.
- **Fifth review (2026-12-01), fixed in a ninth round.** The covered rule and the
  probe held. The upload's new given-up IDs did not: a tag
  acknowledgment taken from a given-up request's copy, a base that moves
  back when a given-up ID outlives it, a clean node whose refused copy
  can still land after an upgrade, and a late answer while asking the
  lookup. The model's own checks catch each once a seed reaches it; the
  seeds and depths did not, and most of its fresh code changes went
  uncaught. The fix: a refused request's ID is always given up; no
  given-up ID outlives a base advance (settled first, else Review); a
  node reverted after a refusal is "unsettled", not clean, until the next
  write or the feed settles it.
- **Sixth review (2026-12-01), fixed in a tenth round.** That rule held: no path
  was found where the base advances past an unsettled ID. What failed is
  narrower, all of it answers that arrive late: an applied answer for
  the current request dropped because an older copy carried it, then a
  refusal believed; a late replay on an unsettled node that leaves the
  revert unsent; a late replay while a create asks the lookup. The fix
  is one rule: an applied answer or replay for any ID still recorded is
  taken, whichever copy carried it, and no node rests holding an ID known
  to have landed.
- **Seventh review (2026-12-01), fixed in an eleventh round.** That rule held. Found:
  a regression (a live 200 no longer sets or clears the server flag, so
  later writes stay uncovered and review needlessly); an identity review
  that learns the node is ours and still says identity; a late 201 and a
  late replay for the same facts ending differently when the parent
  changed; refused content sent again after an older request's late 200;
  an oracle exception that lets one wrong hand-off pass the model. The
  server session's four-ID trace (an edit merged in twice by its
  reference client) is a named spec here and passes: this client merges
  whole content from the true base.
- **Eighth review (2026-12-01): no data-losing trace found.** Within the
  contract and the stated assumptions it found no trace where the client
  loses an edit, overwrites a peer's, duplicates a Note or rests with a
  false belief about a landing. Left, not yet fixed: a review re-judged
  in place can say `settled` where the true decision is a conflict or a
  hand-off (a label; a review never writes); a node Refused although
  its content has landed; re-judged reviews and the Refused rule have no
  model property, only specs. A twelfth round fixed these by removing
  the in-place re-judging: a review that learns the truth says `settled`
  and stays, and a re-check takes it through the one ordinary decision.
  Who issues the re-check is 0d's.
- **Ninth review (2026-12-01), of the twelfth round only: no data-losing
  trace.** Left: the "Refused is moot" property claims more than the
  client can prove when tags were omitted; three guards no run reaches;
  and the designs wrongly say an oversized body's 413 carries no echo
  (the built server echoes it; only a request refused before any route
  does not). A thirteenth round fixed these; it changed no decision
  and was not reviewed again.
- **Changed from the plan:**
  - The plan's "read `/revisions/{expected+1}` to find the merge base" was
    built, reviewed three times and then replaced by the request ID. It
    could not be made sound by content alone: a 404 there is also a purge
    ([trap](traps.md)), a peer can write the same content, and a refused
    create can land later.
  - Added: title as a merged field, an apply step out of Merging, 401
    (stall), faults on reads, an explicit retry out of Refused. The budget
    counts every request, 4 per attempt between resumes.
  - `refusals.py`, `stale_base.py` and `base_oracle.py` do not run against
    the new models. Their traces are named specs, and `run-all.sh` reruns
    32 of the review's 36 scripts.
- **Not done:** props and a peer's content-type change (0e);
  authentication after a 401 (0f); tags the client cannot prove still
  review when the remote changed (T1, 0g); re-keying after a 404 (0h);
  what the queue does with a hand-off (0d). An archived head hands off.
  A create's identity past revision 1 rests on a copy, which shows no
  parent. Routine depths are 5, 4 and 3 (upload) and 7, 6, 5 and 4 (create);
  each model takes a little over four minutes and the full tag mutation
  run about twenty. Unmodelled and stated as assumptions: a server
  downgrade, validation that tightens, and an intermediary that
  duplicates a PUT on a server without the echo. Who issues a settled
  review's re-check, and a child create held by a parent in review, are
  0d's.

### M0 slice 0b: honest mutation runners, PR #5 (2026-11-30)

- **Merged:** `mutation_runner.py`, its toy-suite tests and its own
  mutants; the four suites converted to it; two blind mutant sets adopted;
  new specs (incoming-write 27 to 44, Org boundary 37 to 56, tag model 59
  to 64); ten logic mutants of the merge in place of eight that
  special-cased a truth-table row; regenerated mutation records;
  `make mutation-records`; a records rule tying every quoted count to its
  suite; four traps.
- **Checked:** `make check-all` in the container. Every new spec was
  watched failing against its mutant. A read-only review then ran 31
  fresh mutants: 21 survived or were killed only by an error or by
  nothing in the runner's own tests. All were adopted and killed, and the
  runner now refuses timeouts and error-only kills and fails when a test
  is failed by no mutant.
- **Changed from the plan:** the "Done when" count was corrected from 22
  survivors to 20. The 22 had included the two outgoing survivors that
  slice 0c owns.
- **Not done:** the 18 feed survivors (0h) and 2 outgoing survivors (0c)
  stay listed. Two prototype defects found on the way are recorded, not
  fixed: L14 and L15, both for 0i. No third blind set was run.

### M0 slice 0a: repair the records, PR #4 (2026-11-30)

- **Merged:** the records corrected against the server pin `eec26de`, the
  container's versions and the models' printed counts; `server_pin.py`;
  both server probes pinned and rerun; `scripts/server-env`;
  `make check-records` and `make check-server`; two traps.
- **Checked:** `make check-all` in the container and `make check-server`
  on the host. `check-records` was watched failing on every stale
  statement before the documents were fixed. The review's 36 scripts
  still exit 0.
- **Not done:** no design changed. The generated mutation logs still
  count mutants of the two historical models (slice 0b). The first
  normalization corpus, built from Unicode 17, is not reproducible in the
  container. `make check-guix` was not rerun.

### Adversarial review and the M0 proposal, PR #3 (2026-11-30)

- **Merged:** [the review](reviews/2026-11-29/README.md) with its
  scripts and captured output, and [m0.md](m0.md): twelve slices, ten
  owner decisions, four asks of the server.
- **Checked:** `run-all.sh` reruns the review's 36 scripts in the
  container; all exit 0. Every finding marked Reproduced was rerun from
  the committed layout.
- **Not done:** M0 is proposed, not accepted. The ten owner decisions are
  unanswered. (Note, 2026-12-03: all ten were decided by 2026-12-02,
  [m0.md](m0.md#decisions-the-owner-must-make).)

### Build scaffolding, PR #2 (2026-11-29)

- **Merged:** the pinned Guix container, the Makefile, `CHANGELOG.md`, this
  ledger and [traps.md](traps.md); `AGENTS.md` trimmed to this repository's
  targets; the SQLite 3.39.3 floor recorded for M1.
- **Checked:** `make check-guix` (61 host launcher checks, the in-container
  self-test and `make test`), then `check-models`, `check-probes` and
  `check-mutations` in the container. Eight host-side mutants and a mutated
  self-test each failed by name.
- **Not done:** CI; Makefile targets for the two server-dependent probes;
  the SQLite 3.54.1 line in [sync.md](sync.md), listed under Open.
