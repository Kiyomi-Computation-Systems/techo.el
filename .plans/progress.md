# Progress ledger

Where Techo.el stands. Read it with the [plan map](README.md) before starting
slice work. When a slice merges, update **Now** and **Next**, and add a
close-out under **Close-outs**, newest first.

## Now

- **No production code exists.** The repository holds designs, executable
  models, prototypes and their verification records, all under `.plans/`.
  The [plan map](README.md) indexes them and states their bounds.
- **The change-feed contract is decided** (2026-11-29) and recorded in
  [feed-contract.md](feed-contract.md). Techo merged slice 8 the same day.
  The server pin is `eec26de` ([server_pin.py](server_pin.py)). Both server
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
  find more: the suites are stronger, not finished. Listed survivors: 18
  in the feed model for slice 0h, 2 in the outgoing models for slice 0c,
  and 1 equivalent. The designs are unchanged.
- **The build scaffolding is merged**, squashed from
  [PR #2](https://github.com/Kiyomi-Computation-Systems/techo.el/pull/2) on
  2026-11-29: a Makefile, and a pinned Guix container sharing Techo's Guix
  revision. `make check-guix` passes; the container gives Emacs 30.2, its
  bundled Org 9.7.11 and SQLite 3.39.3, and Python 3.12.

## Next

- **[M0](m0.md) is proposed, not accepted:** twelve slices covering every
  review gap, ten owner decisions and four asks of the server. Slices 0a
  and 0b are done; 0c, the outgoing protocol, is next and needs no owner
  decision.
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
  show those models are checked, not that the design is current.
- Gap L14, found in 0b: the incoming prototype's guards match a buffer by
  file name and miss one that visits through a symlink
  ([traps.md](traps.md)). Slice 0i owns it.
- Gap L15, found in 0b: a file node whose unterminated property drawer
  follows a comment line reads as absent, where the design says invalid.
  Slice 0i owns it.

## Close-outs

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
