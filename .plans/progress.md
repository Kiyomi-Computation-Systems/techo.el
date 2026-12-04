# Progress ledger

Where Techo.el stands. Read it with the [plan map](README.md) before starting
slice work. When a slice merges, update **Now** and **Next**, and add a
close-out under **Close-outs**, newest first.

## Now

- **One Note goes round trip** (M0 slices 0j and 0k, 2026-12-03): the
  first production code. `techo-machine.el` holds the create, upload and
  queue machines as generated tables; the shell (`techo-sync.el`,
  `techo-http.el`, `techo-note.el`, an in-memory `techo-store.el`) runs
  one Note against a disposable Techo server at the pin
  (`make check-e2e`, host). [one-note.md](one-note.md).
- **Everything else is still design.** The repository holds designs, executable
  models, prototypes and their verification records, all under `.plans/`.
  The [plan map](README.md) indexes them and states their bounds.
- **The change-feed contract is decided** (2026-11-29) and recorded in
  [feed-contract.md](feed-contract.md). Techo merged slice 8 the same day.
  The server pin is `453cf48` ([server_pin.py](server_pin.py)), moved from
  `eec26de` in M0 slice 0g. Both server
  probes pass there (`make check-server`); neither reads the feed, so no
  client run against the real feed exists yet.
- **The plans were reviewed adversarially** (2026-11-29):
  [reviews/2026-11-29](reviews/2026-11-29/README.md). Four blockers, two of
  them reproduced protocol defects that lose data.
- **The records are repaired** (M0 slice 0a, 2026-11-30): they agree with
  the pin, the container's versions and the models' printed counts, and
  `make check-records` fails when they stop agreeing.
- **The mutation runs are measured, not paired** (M0 slice 0b, 2026-11-30):
  one runner, every mutant against its whole suite, survivors listed. Two
  blind sets were adopted and killed by new specs in the incoming-write,
  Org boundary and tag suites. Of the second set, written after the first
  set's specs existed, 19 of 25 still survived, so a third would likely
  find more: the suites are stronger, not finished. All 18 feed survivors were
  killed in slice 0h; the survivors still listed are equivalents.
- **The outgoing protocol has a second version** (M0 slice 0c, 2026-11-30),
  design and model only: [note-create.md](note-create.md) and
  [note-upload.md](note-upload.md). It rests on a request ID the server
  planned as its slice 10 ([the ask and its history](server-ask-request-id.md)).
  Techo merged that slice on 2026-12-01 (`main` `2cc2c59`); the pin holds
  it since slice 0g. One ID per frozen request;
  recovery is "send it again"; a replay names the revision our write made;
  a 412 with the echo is final. Against a server without the echo the
  client reviews whenever an outcome is uncertain. Our model of the server
  agrees with the server's own protocol traces wherever the two are
  compared (not: a restore from backup, links, moves, two nodes).
  ([check-request-traces.py](check-request-traces.py)).
- **Everything outgoing has one queue** (M0 slice 0d, 2026-12-01), design
  and model only: [operations.md](operations.md). Creates of every kind,
  moves, Task commands, archive and trash, purge, links and bulk tag
  commands are steps of one per-node queue that reuses slice 0c's machine;
  a step waits on another node only through that node's base.
- **The server's trace export and guide moved on** (2026-12-02): Techo
  `main` is `453cf48`, whose code is `f0122af`'s. The 21 trace files are adopted (3,193 traces
  replayed, with end parents and end links compared), and the guide now
  says six of the seven things [operations.md](operations.md) had read
  from the build, and all seven of the Org contract's guide questions.
  The pin moved there in slice 0g.
- **Tags are corrected** (M0 slice 0g, 2026-12-02), design, prototype and
  model only: [tags.md](tags.md). A tag word is proven, provably refused
  or unproven; a tag difference goes to review only when an unproven word
  meets a remote removal; the account-wide rename and removal run on the
  server's routes and the feed's `tags` items.
- **The server's guide is the only contract** (the owner's rule,
  2026-12-01): `docs/api.md` in the Techo repository. What the source, the
  tests or the traces show is "what this build does". Where the guide is
  silent the client is designed to be correct either way; a slice's
  contract questions go to the owner as one list.
- **The build scaffolding is merged**, squashed from
  [PR #2](https://github.com/Kiyomi-Computation-Systems/techo.el/pull/2) on
  2026-11-29: a Makefile, and a pinned Guix container sharing Techo's Guix
  revision. `make check-guix` passes; the container gives Emacs 30.2, its
  bundled Org 9.7.11 and SQLite 3.39.3, and Python 3.12.

## Next

- **[M0](m0.md) is proposed, not accepted:** twelve slices covering every
  review gap, ten owner decisions and five asks of the server. Decisions 1
  to 9 are made, and 0d stays in M0; none is open. Slices 0a,
  0b, 0c, 0d, 0e, 0f, 0g, 0h and 0i are done. 0j, machines as data, is done for
  create, upload and queue; incoming is left to M1 by the owner's decision.
  0k, one Note end to end, is done; 0l, close M0, is next. The owner
  chose url.el as the transport on 2026-12-03
  ([one-note.md](one-note.md)). The
  owner made decisions 1 to 7 on 2026-12-01, each as recommended. The
  [Org contract](body-contract.md) flags product choices of its own, F1
  to F10, and [identity.md](identity.md) flags I1 to I14. On 2026-12-02
  the owner took every recommendation: F1 to F10, I1 to I14 and
  decision 9.
- **Product choices:** the owner took every recommendation for G1 to G5
  ([tags.md](tags.md)) and H1 to H4 ([incoming.md](incoming.md)) on
  2026-12-02, and for J1 to J12 ([local-boundary.md](local-boundary.md))
  on 2026-12-03.
- **A window the client cannot close** (found in 0h): after a server
  restore, a write of ours can land over another device's version and
  nobody learns. The server plans a fix, its slice 11: a restore mark
  shown on answers and sent back on writes. The client changes only once
  that is in the guide on the server's `main`. The 0g and 0h guide
  sentences are on the server's `main` (`0af1484`, Techo PR #34); the pin
  has not moved to it yet.
- **Act on the review before M1.** Decide the missing design (body contract,
  Task status, delete/archive, IDs, authentication, the operation queue),
  fix the stale merge base and the missing Refused state, and run a thin
  slice against the real server. M1 below is held until then.
- **M1, the production foundation**, from the
  [production plan](production-worker-and-feed.md): package skeleton, scoped
  SQLite store, worker ownership/session lifecycle, an injectable transport,
  one saved Note value and a durable work record. It has no feed dependency.
  The store refuses SQLite older than 3.39.3, the floor decided 2026-11-29.
- **CI** is not set up. It waits until there is production code to check.

## Open

- The first records were made on a macOS machine with SQLite 3.54.1, Python
  3.15.2 and Unicode 17.0.0; the container has 3.39.3, 3.12.12 and 15.0.0.
  Both sets of figures are now recorded. The normalization probe's wider
  first corpus is not reproducible here.
- M4's feed adapter and M5's cutover wait on a client HTTP run against the
  built slice-8 server.
- The tag suite still runs mutants of the two historical models
  (`check-incoming.py`, `check-bootstrap.py`). Its record says so. They
  show those models are checked, not that the design is current. Slice 0h
  kept them: they hold the tag-aware apply and acknowledgment rules the
  tag specs and the incoming-write prototype use.

## Close-outs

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
- **Evidence:** 84 shell ERT specifications; the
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
    (most are stale answers); machines.md lists them by state.
  - The tables are generated from the exported evidence
    (`machine_tables.py`, `make machine-tables`); `make test` checks the
    committed tables are what the generator gives.
- **Found in earlier models:** two changes that the create and queue
  models' own specifications and explorations do not notice (another
  Note's echo no longer clearing `fresh`; `settle` keeping `settled`).
  The machine export now catches both.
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
- **Evidence:** 111 named incoming specifications; nine explorations,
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
    29 named bulk specifications and five explorations run to a fixpoint.
- **The server pin moved** from `eec26de` to `453cf48`: 69 citations
  re-checked, both server probes rerun on the host.
- **Evidence:** 244 named tag specifications; org-tag ERT specifications, 70 at the time (71 since slice 0i);
  mutation records for [the tag models](tag-model-mutations.md),
  [the Org boundary](org-tag-mutations.md) and
  [the bulk command](tag-bulk-mutations.md).
- **Review:** one bounded read-only review found no fault in the review
  rule and 19 findings elsewhere, 8 of them real gaps; one fix round took
  all. Its blind mutants that survived are now in the runners.
- **Not done:** no production code. Not modelled, and listed as bounds in
  tags.md: saves after the rewrite, a server refusing the new name in a
  node write, the record's end. Product choices G1 to G5 and four guide
  questions wait on the owner.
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
- **Not done:** the owner's I1 to I14; three guide questions; Emacs 30.1
  itself is not run (I10); the login UI, the transport's `http:` rule
  (I9) and change detection for a second Emacs's edits (0i).

### M0 slice 0e: the Org contract, PR #8 (2026-12-02)

- **Delivers:** [body-contract.md](body-contract.md), proposed; the pure
  prototype `body-contract.el` (project, inject, merge, steps); 75
  body-contract ERT specifications in `make test`, with a seeded fuzz
  that uses Org's parser as oracle; its own mutation runner
  ([record](body-contract-mutations.md): 158 mutants: 158 killed, 0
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
- **Not done:** the owner's F1 to F10; seven guide questions; the save
  policy, archive-file scan, `org-id` hook, restore writes and read-only
  block (0i); trashed folders above a node (0h); named-zone DST,
  duplicate IDs in a shared file, `org-odd-levels-only` and inline tasks.

### M0 slice 0d: one operation queue, PR #7 (2026-12-01)

- **Delivers:** [operations.md](operations.md); the model
  `check-operations.py`, fifteen explorations each run to a fixpoint; 109
  named operations specifications; its own mutation runner
  ([record](operations-mutations.md): 100 mutants: 100 killed, 0
  survived); the server-trace check extended to moves, links and two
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
  models added ([record](tag-model-mutations.md): 311 mutants: 310
  killed, 1 survived, the equivalent one); two traps.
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
  unanswered.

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
