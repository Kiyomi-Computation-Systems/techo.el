# Plans and verification map

Start here when picking up Techo.el in a new session. This directory contains
designs, executable models and prototypes. The production code, at the
repository's root, syncs Notes, Projects, Journals, Tasks and Contacts,
their links and tags, and nodes that have an Org ID of their own; its
records are in SQLite ([store.md](store.md)). Follow [AGENTS.md](../AGENTS.md)
for project rules; each design and verification record states its own scope
and status.

## Where to start

**Read [progress.md](progress.md), then [milestones.md](milestones.md).**
M0 ([m0.md](m0.md)) answered the [adversarial review of
2026-11-29](reviews/2026-11-29/README.md) and is closed; the owner
accepted the re-cut on 2026-12-03. Its coverage table says where each gap
closed and which slice owns what is left. M1 to M4 are built. M5
(bootstrap and readiness) is left: planned 2027-01-01 in groups G, A, B, C
and D ([milestones.md](milestones.md#m5-bootstrap-and-readiness)).

1. Read the contract for what you will change: the
   [Org contract](body-contract.md), [the operation queue](operations.md),
   [identity](identity.md), [tags](tags.md), [incoming](incoming.md) and
   [what the client relies on from the feed](feed-contract.md), and
   [the local boundary](local-boundary.md).
2. Read the slice in [milestones.md](milestones.md), and
   [one-note.md](one-note.md) for the production code that exists and where
   it differs from a decision. The [production worker and feed
   plan](production-worker-and-feed.md) keeps the module, storage and feed
   contracts; its milestone table is superseded.
3. Read the verification record for the boundary you will change, then run its
   existing checks. Preserve the models and crash probes when introducing ERT
   tests against production modules.

Techo merged slice 8, the change feed, on 2026-11-29. The server pin is
`4e3b902` ([server_pin.py](server_pin.py)), moved from `99c8f03` on
2026-12-27 (from `913a884` on 2026-12-26, from `4891289` on 2026-12-25, from `99b1b40` on 2026-12-23, from `d05caf1` on 2026-12-22, from `3a37dba` on 2026-12-19, from `da5e736` on 2026-12-18, from `c2e63f0` on 2026-12-17, from `aab486a` on 2026-12-16, from `fc17c17` on 2026-12-15, from `4b829a3` on 2026-12-14, from `748a236` on 2026-12-13, from `6c2d7a1` on 2026-12-06, from `453cf48` in M1 slice M1r1, and from `eec26de` in M0
slice 0g); the [contract record](feed-contract.md)
holds what the client relies on. The recorded HTTP result below was rerun at
the pin but does not read the feed. A client runs against the real feed in
`make check-e2e` ([one-note.md](one-note.md)).

[progress.md](progress.md) is the ledger: where the project stands and the
next slice. [traps.md](traps.md) records reproduced traps. Use
[milestones.md](milestones.md) for the slices that follow.
This index describes existing files; update it when adding new ones.

## Design documents

| File | What it covers |
|---|---|
| [org-format.md](org-format.md) | Managed files/headings, IDs, references, parents, tags and node kinds |
| [sync.md](sync.md) | Offline saves, merge rules, missing-local records, trash and shared-file deferral |
| [tags.md](tags.md) | Tags: the property, the merge by name, proven, refused and unproven words, when a tag difference goes to review; the bulk rename and removal, its core, its commands and the rewrite of saves here; [where M4a stands](tags.md#where-m4a-stands), every limit still true |
| [note-create.md](note-create.md) | Frozen offline creation, occupied IDs, refusals, and lost-response recovery from revision 1 |
| [note-upload.md](note-upload.md) | Existing Note uploads: refusals, the attempt budget, the true merge base from `/revisions`, lifecycle hand-off |
| [body-contract.md](body-contract.md) | The Org contract: what a node is in an Org file, byte for byte, per kind; local-only text, status, dates, non-Org bodies, prose merge and where each queue step comes from |
| [identity.md](identity.md) | Identity, credentials and ownership: the account scope, explicit login, the key in `auth-source`, the owner locks, the store's place and busy timeout, and the supervisor table |
| [operations.md](operations.md) | The operation queue: every outgoing step class, the per-node order, dependencies across nodes, cancel, links and bulk tag commands |
| [incoming.md](incoming.md) | The incoming machine (slice 0h, accepted): cursor, pages, heads, links fences, the 410 rebuild and settle, rollback proofs, 404 and purge, re-key, applying a node by state, and the durable records |
| [one-note.md](one-note.md) | One Note end to end (slice 0k, proposed): the shell around the tables, the round trip, the stops and the waits, the transports measured, what a crash loses, where production differs from a decision, which later slices replace what |
| [restore-mark.md](restore-mark.md) | The restore mark (slice M1r2, proposed): the guide's five rules as each machine applies them, the node as it was, how a restore is learned and which 0h proofs stay, a server that shows no mark, bounds, the questions for the guide, and what M1r3 implements |
| [store.md](store.md) | The store (slice M1a, proposed): what is kept and where, the floors, the rules, one transaction per event, the feed's commits, restart, what is claimed about power loss, bounds |
| [machines.md](machines.md) | Machines as data (slice 0j, proposed): the create, upload and queue transition tables in `../techo-machine.el`, the first production module; the facts and effects they abstract; trace export and replay; what is not covered; incoming, not tabled (decided 2026-12-03; ported in M2a) |
| [local-boundary.md](local-boundary.md) | The local boundary (slice 0i, accepted): one transaction wrapper, durable worker writes with no hook, live buffers by truename, the scan and its budget, changes made outside Emacs, two clients on one synced tree, product choices J1 to J12 |
| [bootstrap.md](bootstrap.md) | Replay or a scan of all three states plus replay, catch-up and live-feed handoff |
| [feed-contract.md](feed-contract.md) | What the client relies on from the guide's change feed, what this build does beyond it, and the rollback limit |
| [server-ask-request-id.md](server-ask-request-id.md) | Proposed ask of the server: a request ID on writes, so a lost reply needs no guessing |
| [task-promotion.md](task-promotion.md) | Extracting a TODO across two files, reservations and crash recovery |
| [m0.md](m0.md) | M0: twelve slices that answered the review, closed by slice 0l, the re-cut accepted by the owner on 2026-12-03; owner decisions, server asks, and the coverage of every review gap |
| [milestones.md](milestones.md) | M1 to M5, re-cut in slice 0l (accepted by the owner, 2026-12-03): goal, slices and exit of each; where every kind and command lands; what is blocked on the server; what is proposed as decided against |
| [production-worker-and-feed.md](production-worker-and-feed.md) | Production module/storage boundaries and mixed-feed requirements; its M1–M5 table is superseded by milestones.md |
| [../docs/tags.md](../docs/tags.md) | For the user, not a design: setting a node's tags, a tag Techo cannot take, and a tag renamed or removed everywhere |
| [../docs/ids-and-links.md](../docs/ids-and-links.md) | For the user, not a design: a file or heading that has an Org ID, which links open where, a lost `TECHO_ID` line, forget and attach, a copy, promotion |
| [../docs/reviews.md](../docs/reviews.md) | For the user, not a design: what a review is, seeing both sides, the kept texts, moving and linking, the status list and the marks |

## Models, prototypes and tests

`check-*` files are runnable verification entry points. Other files below
supply prototype behavior, helpers or observations; they are not production
modules. All commands in this index run from the **repository root**.

| Files | Role |
|---|---|
| [check-note-create.py](check-note-create.py), [check-note-upload.py](check-note-upload.py) | Bounded creation/upload state exploration and named recovery traces |
| [check-operations.py](check-operations.py), [check-operations-specs.py](check-operations-specs.py) | The operation queue: bounded explorations of two nodes and a parent with every step class, and its named specifications |
| [check-operations-mutations.py](check-operations-mutations.py) | Mutates the operations model in scratch copies; every named spec must be failed by some mutant |
| [body-contract.el](body-contract.el), [check-body-contract.el](check-body-contract.el) | The Org contract's pure prototype (project, inject, merge, steps) and its ERT specifications, held to Org's own parser; part of `make test` |
| [check-body-contract-mutations.py](check-body-contract-mutations.py) | Mutates the contract prototype in scratch copies; every named spec must be failed by some mutant, by an assertion |
| [identity-machine.el](identity-machine.el), [identity-shell.el](identity-shell.el), [check-identity.el](check-identity.el) | The identity state machine, the shell's small decisions as pure functions, and their ERT specifications, which also check the document's tables; part of `make test` |
| [check-identity-mutations.py](check-identity-mutations.py) | Mutates the identity prototypes, the lock probe and the document's tables in scratch copies |
| [check-request-traces.py](check-request-traces.py), [request-traces/](request-traces/) | Server conformance: our create, upload and operations servers against the Techo server's protocol traces at `f0122af` (creates, replaces, moves, links, two nodes, trash and purge, create then replace), 20 of the same 21 files at the pin (not `upgrade.json`, a build from before the request ID); and the pin's six restore files (slice 11), replayed whole since M1r2, every mark compared. The traces are what that build does, not the contract |
| [check-incoming.py](check-incoming.py), [check-bootstrap.py](check-bootstrap.py) | Historical: bounded models of the superseded content-apply/two-cursor design, not the feed contract |
| [feed_model.py](feed_model.py), [check-feed-contract.py](check-feed-contract.py), [check-feed.py](check-feed.py) | The incoming core, its named specifications and its bounded explorations with a drain property |
| [check-feed-mutations.py](check-feed-mutations.py) | Mutation run for the incoming core; a mutant can name the checks it runs against |
| [tag_model.py](tag_model.py), [check-tag-nodes.py](check-tag-nodes.py) | Symbolic tag fixtures, pure merge decisions and named protocol specifications |
| [check-tag-mutations.py](check-tag-mutations.py) | Mutates the Python models in scratch copies and checks named failures/restored passes |
| [org-tags.el](org-tags.el), [check-org-tags.el](check-org-tags.el) | Direct tag-property parser, guarded buffer writer and ERT specifications |
| [tag-normalize.el](tag-normalize.el) | Restricted ASCII preview, known canonical words, the provably-refused lists, the U+FE0F strip, the three-way classifier, and an untrusted Unicode candidate |
| [check-tag-bulk.py](check-tag-bulk.py), [check-tag-bulk-specs.py](check-tag-bulk-specs.py), [check-tag-bulk-mutations.py](check-tag-bulk-mutations.py) | The bulk rename/remove command's model, its named traces and its mutation runner |
| [check-org-tag-mutations.py](check-org-tag-mutations.py) | Scratch mutation replay for the Org tag boundary and its persistence guards |
| [probe-tag-format.el](probe-tag-format.el) | Exploratory printout of native Org tags versus direct JSON tag properties |
| [check-tag-normalization.py](check-tag-normalization.py), [tag-oracle.sps](tag-oracle.sps) | Compare Emacs normalization and the refused lists with Techo's actual Chez tag library (`make check-tag-normalization`, host) |
| [probe-save-recovery.el](probe-save-recovery.el) | SIGKILL after local saves/around SQLite commits, followed by reopened-database rescans |
| [probe-store-kill.el](probe-store-kill.el) | SIGKILL of a child Emacs just before and just after a commit of the production store; the reopened file holds all of the transaction or none; part of `make check-probes` |
| [probe-owner-lock.el](probe-owner-lock.el) | Two-process owner lock: a second owner refused, the lock free after SIGKILL, a busy store never failing a save, one winner of a bind race; part of `make check-probes` |
| [probe-task-promotion.el](probe-task-promotion.el), [probe-promotion-hooks.el](probe-promotion-hooks.el) | Two-file promotion recovery, sibling edits and save-hook reservation checks |
| [incoming-write.el](incoming-write.el), [check-incoming-writes.el](check-incoming-writes.el) | Incoming apply/ack/recovery prototype and ERT, including actual child-process crashes |
| [check-incoming-write-mutations.py](check-incoming-write-mutations.py) | Scratch mutation replay for incoming file/SQLite guards |
| [local-boundary.el](local-boundary.el), [check-local-boundary.el](check-local-boundary.el) | The local boundary's prototype (transactions, worker writes, buffers, scan, detection, heartbeats) and its ERT specifications; part of `make test` |
| [check-local-boundary-mutations.py](check-local-boundary-mutations.py) | Mutates the local boundary, the scan and the promotion fixes in scratch copies |
| [probe-scan-budget.el](probe-scan-budget.el) | Times a scan of 2,000 Notes against the budget; part of `make check-probes` |
| [probe-responsiveness.el](probe-responsiveness.el) | Times what the production code blocks Emacs for, with 200 and 2,000 Notes at rest; since M5 G5 also the longest piece of the work a restart leaves for later (`make probe-responsiveness`, 23 s since M5 G5; part of `make check-probes`, in no gate). It fails on no figure yet; [its figures](local-boundary.md#the-budget-l12) |
| [check-incoming-http.py](check-incoming-http.py) | One tag-only revision applied from a real, temporary Techo server at the pin: the change, a current-node GET and file-save crash recovery |
| [server_pin.py](server_pin.py) | The Techo commit the plans and both server probes are checked against |
| [run_together.py](run_together.py), [model_output.py](model_output.py), [check-run-together.py](check-run-together.py), [check-model-output.py](check-model-output.py) | Run checks side by side; keep each exploration's output so the records check reuses it while the model's own sources (its file and the files it names) are unchanged; their specifications |
| [../techo-queue.el](../techo-queue.el), [../test/techo-queue-test.el](../test/techo-queue-test.el), [../test/techo-queue-trace-test.el](../test/techo-queue-trace-test.el) | The production queue core (M3a2, M3a3), pure: the facts, steps and values of every event of the queue table, and the events a step raises on other nodes, held to the operations model's named traces; part of `make test`. It steps no Note yet. The edge core and its twins of the model's link specs are here too (M3d3) `../test/techo-queue-bench.el` times a step among 10,000 records |
| [../techo-pieces.el](../techo-pieces.el), [../test/techo-pieces-test.el](../test/techo-pieces-test.el) | The piece-runner (M5 G1): long work run from timers in pieces that stop after 15 ms; part of `make test`. The shell's sweep of every record runs on it (M5 G4), and with it the checks of each file after an open (M5 G5) |
| [../test/techo-sync-test.el](../test/techo-sync-test.el) | The specs of the shell, `techo-sync.el`; part of `make test`. Loaded, it also checks the mark "surely at rest" in every spec of the run (M5 G4): a record marked at rest that a pass would want fails the spec. It also runs the work an open leaves for later at once, unless a spec turns that off (M5 G5) |
| [../techo-outside.el](../techo-outside.el), [../test/techo-outside-test.el](../test/techo-outside-test.el) | What a change made outside Emacs is (M5 G2), pure: names a scan skips, conflict copies, git's markers, file status, a changed node's class, the bulk plan; part of `make test`. Nothing in the shell uses it yet |
| [../techo-tree.el](../techo-tree.el), [../test/techo-tree-test.el](../test/techo-tree-test.el) | The Techo directory (M5 A1): the option, the account marker, the tree lock, the mount table, the hard-link trial; part of `make test`. The shell takes the directory with it at each login and open (M5 A3) |
| [../techo-scan.el](../techo-scan.el), [../test/techo-scan-test.el](../test/techo-scan-test.el) | What a tree of Org files already holds (M5 A2): the listing, the IDs in each file, the verdict on an ID, a new file's name; part of `make test`. Nothing in the shell uses it yet |
| [../techo.el](../techo.el) | The package's main file (M5 G3): it loads `techo-sync.el`. `make dist` builds the tarball, `make check-version` and `make check-install` check it (`../scripts/release.el`, `../scripts/check-install`) |
| [check-queue-mutations.py](check-queue-mutations.py) | Mutates the queue core in scratch copies, against its ERT suites |
| [check-shell-mutations.py](check-shell-mutations.py) | Mutates the shell's production Elisp in scratch copies, against its ERT suites |
| [check-store-mutations.py](check-store-mutations.py) | Mutates the store and the shell's rules on it in scratch copies, against the store's ERT suite |
| [check-tree-mutations.py](check-tree-mutations.py) | Mutates the tree's rules, and the lock they take from the store, in scratch copies, against the tree's ERT suite |
| [check-scan-mutations.py](check-scan-mutations.py) | Mutates the scan and the name chooser in scratch copies, against the specs its mutants name |
| [check-e2e-breakages.py](check-e2e-breakages.py) | Breaks the shell on purpose; `make check-e2e` must fail each (`make check-e2e-breakages`, host) |
| [../test/check-e2e.py](../test/check-e2e.py), [../test/techo-e2e.el](../test/techo-e2e.el) | The round trip against a disposable server at the pin (`make check-e2e`, host); the round trip killed after each commit (`make check-e2e-kills`, host) |
| [machine_tables.py](machine_tables.py) | Generates the four tables in `../techo-machine.el` from `../test/traces/` (`make machine-tables`); `make test` checks the committed tables are its output |
| [machine_traces.py](machine_traces.py), [check-machine-mutations.py](check-machine-mutations.py) | Exports the create, upload and queue models' named traces and explored transitions, and the feed model's page calls (M2a1b), to `../test/traces/` (`make machine-traces`). `make test` checks the named traces are current and `make check-models` the explored ones. Since M3a2 each queue step carries its records, the client's sync, the answer and what a read would show. The second mutates the tables, the export and the models |
| [mutation_runner.py](mutation_runner.py), [check-mutation-runner.py](check-mutation-runner.py), [check-runner-mutations.py](check-runner-mutations.py) | The one mutation runner, its toy-suite tests and its own mutants. `--quick RECORD` is a slice's run: each mutant meets first the tests its record names, and the whole suite only when none of them fails an assertion. With `--report` it writes a quick record, its rows marked "(its recorded tests, run alone)"; `make check-slice` does that for each suite it runs |
| [check-records.py](check-records.py), [check-record-rules.py](check-record-rules.py) | Fails when a record contradicts the pin, the container's versions or the models' printed counts, or when a kind or command placed in M0 to M4c has no line in [the exit's coverage table](milestones.md#exit-coverage) (M3e10). The second is that last rule's own specs (`make test`) |

## Build and container scaffolding

| Files | Role |
|---|---|
| [Makefile](../Makefile) | `help` plus the check targets above; `check-help` holds the listing to `.PHONY` |
| [channels.scm](../channels.scm), [manifest.scm](../manifest.scm) | Guix revision (shared with Techo) and the container's packages |
| [scripts/guix-env](../scripts/guix-env), [scripts/guix-env-enter](../scripts/guix-env-enter) | Host launcher and in-container entry exporting `EMACS`/`PYTHON` |
| [scripts/guix-env-selftest](../scripts/guix-env-selftest), [tests/guix-env-launcher.sh](../tests/guix-env-launcher.sh) | In-container toolchain/isolation assertions and host-side launcher tests |
| [scripts/require-tools](../scripts/require-tools) | Names a missing tool and the command to run instead |

## Reviews

| Files | Role |
|---|---|
| [reviews/2026-11-29/README.md](reviews/2026-11-29/README.md) | Consolidated findings against the built server, each marked reproduced, checked or reported |
| [reviews/2026-11-29/run-all.sh](reviews/2026-11-29/run-all.sh) | Reruns 29 of the 36 review scripts in the container (the four outgoing ones ran against the models slice 0c replaced, the three incoming ones against the model slice 0h replaced) and rewrites `output/` |

## Verification records and limits

These are recorded results, not a promise that a new environment passes them.
Read their bounds before extending a claim.

| Record | Evidence |
|---|---|
| [tag-verification.md](tag-verification.md) | 274 named tag specifications and four bounded model explorations |
| [tag-model-mutations.md](tag-model-mutations.md) | 317 mutants: 316 killed, 1 survived (it is equivalent) |
| [tags.md](tags.md), [tag-bulk-mutations.md](tag-bulk-mutations.md) | 33 named bulk specifications and five explorations run to a fixpoint; 41 mutants: 41 killed, 0 survived |
| [operations.md](operations.md), [operations-mutations.md](operations-mutations.md) | 154 named operations specifications and twenty-eight explorations run to a fixpoint; 149 mutants: 149 killed, 0 survived |
| [body-contract.md](body-contract.md), [body-contract-mutations.md](body-contract-mutations.md) | 84 body-contract ERT specifications, a seeded fuzz with Org as oracle; 163 mutants: 163 killed, 0 survived |
| [identity.md](identity.md), [identity-mutations.md](identity-mutations.md) | 55 identity ERT specifications, a 28-case two-process probe; 119 mutants: 118 killed, 1 survived (it is equivalent) |
| [org-tag-boundary.md](org-tag-boundary.md) | 71 org-tag ERT specifications, local-save/promotion probes and normalization findings |
| [org-tag-mutations.md](org-tag-mutations.md) | 107 mutants: 107 killed, 0 survived |
| [tag-normalization-results.json](tag-normalization-results.json) | Corpus/source/runtime hashes and measured Unicode differences |
| [incoming-write-verification.md](incoming-write-verification.md) | 73 incoming ERT specifications, six incoming crash checkpoints and the live HTTP case |
| [incoming-write-mutations.md](incoming-write-mutations.md) | 110 mutants: 109 killed, 1 survived (it is equivalent) |
| [machines.md](machines.md), [machine-mutations.md](machine-mutations.md) | Every named trace of the create, upload and queue models, and of the sync they share, replays through `../techo-machine.el`, and every named and explored transition, no-change ones included, has a row that agrees, and no row takes a combination of facts no model met; 165 mutants: 161 killed, 4 survived |
| [one-note.md](one-note.md), [shell-mutations.md](shell-mutations.md) | 2,409 shell ERT specifications; 2023 mutants: 2019 killed, 4 survived (each equivalent); forty-four breakages the round trip or the kill sweep fails |
| [store.md](store.md), [store-mutations.md](store-mutations.md) | 63 store ERT specifications, the round trip killed at each of its 16 commits in ERT, and at each of its 17 commits and file writes against a real server with both transports, a two-case SIGKILL probe; 80 mutants: 80 killed, 0 survived |
| [operations.md](operations.md#executable-verification), [queue-mutations.md](queue-mutations.md) | 175 queue ERT specifications: all 894 named queue steps replayed through the core, one exception by design (a promotion's counter); 429 mutants: 428 killed, 1 survived (equivalent) |
| [identity.md](identity.md#the-tree-as-built-m5-a1), [tree-mutations.md](tree-mutations.md) | 36 tree ERT specifications; 20 mutants: 20 killed, 0 survived |
| [local-boundary.md](local-boundary.md#the-scan-in-production-m5-a2), [scan-mutations.md](scan-mutations.md) | 49 scan ERT specifications; 36 mutants: 36 killed, 0 survived |
| [local-boundary.md](local-boundary.md), [local-boundary-mutations.md](local-boundary-mutations.md) | 50 local-boundary ERT specifications and the scan's measured budget; 117 mutants: 114 killed, 3 survived (each equivalent) |
| [incoming-http-results.json](incoming-http-results.json) | Server commit and observed tag-only revision/recovery result |
| [incoming.md](incoming.md), [feed-contract-mutations.md](feed-contract-mutations.md) | 128 named incoming specifications and twelve explorations, each state drained; 194 mutants: 194 killed, 0 survived |

Important boundaries to carry into implementation:

- The symbolic tag model is not a Unicode normalizer. The full Emacs Unicode
  candidate disagrees with Techo; use only the documented proof domain and
  authoritative server responses.
- The HTTP probe injects the fetched observation after feed ingestion. It does
  **not** test a public feed endpoint or bootstrap over HTTP.
- The old bootstrap exploration covers the original two-cursor proposal. The
  incoming explorations are bounded (2 nodes, 1 edge, 2 items a page, 3
  messages on the wire) and touch no real wire. After `techo restore` the
  restore mark (M1r2, [restore-mark.md](restore-mark.md)) keeps a write of
  ours off another device's version; a server or proxy that shows no mark,
  and a file put back by hand, are not covered ([incoming.md](incoming.md)
  counts those ends). The shell takes the mark since M1r3.
- Process crashes around successful saves do not establish power-loss safety;
  [local-boundary.md](local-boundary.md) says what the worker's writes claim
  and what they do not. General body projection,
  guarded resolution and production worker coordination remain milestone work.

## What gates a merge

Decided by the owner on 2026-12-19, after a whole run passed six hours
([progress.md](progress.md#the-gates-are-cut-to-an-hour-2026-12-19)).
No run that gates a merge may take longer than an hour. A slice's
gate took seventeen minutes on 18 cores that day.

- **A slice's gate.** `make check-slice`: the production ERT suites,
  the named protocol cases, the lint, the quick mutation run of the
  shell, store, queue, tree and scan suites (the last two since M5 A1
  and A2), and the records check. Since M5 G3
  it runs `check-version` too (0.2 s). On the host:
  `make check-e2e TRANSPORT=url` and `make check-e2e-kills
  KILL_TRIPS=both TRANSPORT=url`. Then one read-only review.
  Since M5 G5 the round trip has the step `techo-e2e-start`: a
  restart, `techo-start`, a save before the sign-in, sent once.
  Since M4a (T9) the two trips run at one point in two
  (`KILL_SAMPLE=2`), and the fourth, `tags`, runs whole beside them
  (`KILL_TRIPS=tags`): 43 points, under four minutes. M4a8's gate
  took 54 minutes, the merge trip at one in three among them.
  Since M4b7 (2026-12-30, the owner) the host also runs `make
  check-login-host`: the login and data-directory specs on the
  host's Emacs, 31 or later, where the container's is 30.2. A few
  seconds.
  Record a slice's new mutants before its gate: each runs the
  whole suite once, and two gates passed the hour for it.
- **A milestone's exit** is the last slice's gate with all four
  kill trips (`KILL_TRIPS=all`), and adds curl for the round trip
  and the two shorter kill trips (`TRANSPORT=curl`,
  `KILL_TRIPS=both`) and `make check-e2e-breakages MERGE_TRIP=0`.
  That no longer fits the hour. M3's exit (2026-12-26, the owner)
  ran the gate on url.el with the two shorter trips at one point
  in two and the merge trip at one in three, 47 minutes; no curl,
  and the breakages after it, not gating. M4a's exit runs the same
  and the `tags` trip whole (T11); after it, not gating, the 0k and
  trash trips whole, the breakages with `BASELINE=0`, and
  `make check-tag-normalization`.
  The merge
  trip runs on url.el alone: it tests recovery from the store.
  The merge kill trip may be sampled at a slice's gate
  (`KILL_SAMPLE=3 KILL_SAMPLED=merge`: every third point from an
  offset chosen at random and printed; `KILL_OFFSET` repeats a
  run): whole it is 133 points and twenty-five minutes (2026-12-23).
  The exit and the canary run it whole.
  A breakage that is a shell mutant's change, byte for byte, is
  not kept. M3b's exit took 88 minutes in six parts, none over
  forty-two (2026-12-20): past the hour in all. The breakages
  were forty-two of them, the eight that need the merge trip's
  sweep most of that. Those eight are the canary's since M3c's
  exit (the owner, 2026-12-20).
- **No gate: the canary.** `make check-canary` runs the M0
  prototypes' specs, the probes, the explorations and the prototypes'
  and models' mutation suites, once a milestone on an idle machine.
  On the host it adds `make check-e2e-breakages`, whole: the eight
  breakages only the merge trip's kill sweep catches. Whole it
  took 70 minutes at M3d's exit, 48 of them its baseline; an
  exit whose own trips just passed on the same tree runs it with
  `BASELINE=0`, 24 minutes.
- **`make check-install`** installs the package into empty homes. It
  runs in CI and at a milestone's exit, not in `check-slice`.
- **`make probe-responsiveness`** is not in the gate: it measures
  time, and jobs that share the machine change that. The canary
  runs it.
- **The breakages' sites** are counted by `make check-slice`
  (`check-e2e-breakages.py --sites`): a breakage whose site a
  slice moved fails that slice's gate. So are the frozen
  suites' (`make check-frozen-sites`, under a second): the
  canary still runs them, the gate only finds their sites.
  A layer that twice finds a defect the gates missed goes back into
  the gate. A model is still run by hand while a slice that changes
  the protocol is designed.
- **Gone.** The whole run of a production mutation suite (`make
  mutation-records` still makes one, in hours); with it, the rule
  that every production test is failed by some mutant. The records
  check no longer holds a count quoted in prose to today's figure.
- **New mutants** are for guards on a person's text only: a write,
  an intent, `If-Match`, a request ID, recovery.

## Replaying checks

Local checks require Python 3.10+ and Emacs with Org and native SQLite support.
The Emacs floor is 30.1 ([identity.md](identity.md#the-floor), I10); the
checks are recorded on 30.2, and CI runs `make check-help`, `make test`,
`make checkdoc`, `make check-version` and `make check-install` on 30.1 for
every pull request and every push to `main`, and the specs, the lint and
`make check-install` on 30.2 and on 31.1, which may fail (Org 9.8)
(`.github/workflows/check.yml`; GitHub's runner, a UTF-8 locale and whatever SQLite its Emacs brings, 3.54.0 on 2026-12-12). Crash probes kill disposable child Emacs
processes and use temporary files/databases.

On a Guix host, run them in the pinned container (Emacs 30.2 with its bundled
Org 9.7.11 and SQLite 3.39.3, Python 3.12, loopback-only network, no git).
`make help` lists the targets; `make check-guix`, run on the host, tests the
launcher and then the toolchain inside the container:

```sh
scripts/guix-env make test             # named protocol cases and the production ERT suites
scripts/guix-env make checkdoc         # checkdoc and the byte-compiler on the production Elisp
scripts/guix-env make check-records    # the records against pin and versions
scripts/guix-env make check-slice      # the gate: the three above and the quick mutation run
scripts/guix-env make check-prototypes # the M0 prototypes' ERT specs
scripts/guix-env make check-models     # bounded state explorations
scripts/guix-env make check-probes     # local-save/promotion crash probes
scripts/guix-env make check-frozen-mutations  # the prototypes' and models' mutants, whole suites
scripts/guix-env make check-canary     # no gate: the four above, and the records' model counts
scripts/guix-env make probe-responsiveness  # what production blocks Emacs for; in check-probes
scripts/guix-env make check-install    # the package installed into empty homes; CI and exits
make check-server                      # (host) both probes against a real Techo server
make check-e2e                         # (host) one Note round trip against a real Techo server
make check-e2e-kills                   # (host) the round trip killed after each commit, then finished; KILL_TRIPS=both runs the two shorter trips
make check-e2e-breakages               # (host) each deliberate breakage must fail check-e2e; MERGE_TRIP=0 leaves out the merge trip's
make check-tag-normalization          # (host) the refused lists and the fold against the server's tag library
```

`check-models` runs its scripts side by side, and so do the model suites of
`check-frozen-mutations`; the suites that run ERT go one after another.
`TECHO_JOBS` sets how many mutants run at once. `make test` took 78 seconds
on 18 cores, measured 2026-12-19.

The container shares only this directory, so the server-dependent probes at
the end of this section run on the host. The targets run the commands below.

Start with named protocol tests and the combined Org/incoming ERT suite:

```sh
python3 -B .plans/check-tag-nodes.py -v
python3 -B .plans/check-feed-contract.py -v
emacs -Q --batch -l .plans/check-org-tags.el -l .plans/check-incoming-writes.el -l .plans/check-local-boundary.el -f ert-run-tests-batch-and-exit
```

Run the bounded state explorations when changing protocol transitions:

```sh
python3 -B .plans/check-note-create.py
python3 -B .plans/check-note-upload.py
python3 -B .plans/check-request-traces.py
python3 -B .plans/check-feed.py
# historical models of the superseded design:
python3 -B .plans/check-incoming.py
python3 -B .plans/check-bootstrap.py
```

Run the affected local-save/promotion probes when changing file boundaries:

```sh
emacs -Q --batch -l .plans/probe-save-recovery.el -f techo-probe-save-recovery
emacs -Q --batch -l .plans/probe-task-promotion.el -f techo-probe-task-promotion
emacs -Q --batch -l .plans/probe-owner-lock.el -f techo-probe-owner-lock
emacs -Q --batch -l .plans/probe-promotion-hooks.el -f techo-probe-promotion-hooks
emacs -Q --batch -l .plans/probe-scan-budget.el -f techo-probe-scan-budget
emacs -Q --batch -l .plans/probe-store-kill.el -f techo-probe-store-kill
```

Run the mutants for the guards changed. Every mutant runs against its whole
suite in its own scratch copy. A survivor fails the run unless the suite lists
it with the slice that will kill it, or the proof that it is equivalent.
`make mutation-records` rewrites the records.

```sh
python3 -B .plans/check-runner-mutations.py
python3 -B .plans/check-tag-mutations.py
python3 -B .plans/check-org-tag-mutations.py
python3 -B .plans/check-incoming-write-mutations.py
python3 -B .plans/check-local-boundary-mutations.py
python3 -B .plans/check-feed-mutations.py
python3 -B .plans/check-store-mutations.py
python3 -B .plans/check-tree-mutations.py
python3 -B .plans/check-scan-mutations.py
```

Server-dependent probes require a sibling `../techo` checkout (or pass
`--server PATH`), Git, loopback socket access and the server's dependencies
already built there. They do not fetch or build missing server dependencies.
On a Guix host, `scripts/server-env` puts this repository's pinned Emacs and
Python and the server's pinned Chez and libraries first on `PATH`;
`make check-server` runs both probes that way. See the linked verification
records for exact scope.

```sh
scripts/server-env python3 -B .plans/check-tag-normalization.py
scripts/server-env python3 -B .plans/check-incoming-http.py
```

Both probes snapshot the server source with `git archive` at the pin in
[server_pin.py](server_pin.py), so an edited checkout cannot leak in;
`--revision` selects another commit. Use `--report PATH` to
save a new comparison, HTTP result or mutation record. Compare source/runtime
and corpus information before replacing the checked-in evidence.

## Session handoff

- Inspect Git status and preserve unrelated edits before starting work.
- Pick a milestone/boundary and read its design, evidence and open limits.
- For behavior changes, observe the intended test fail, implement, and run the
  affected checks. Test production entry points as they are introduced.
- Record what changed, checks and bounds, relevant source/runtime versions,
  remaining dependencies and the next concrete action in the owning plan or
  verification record. Update this map when files or replay commands change.
