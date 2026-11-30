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
  `make check-records` fails when they stop agreeing. The designs
  themselves are unchanged: every gap the review found is still open.
- **The build scaffolding is merged**, squashed from
  [PR #2](https://github.com/Kiyomi-Computation-Systems/techo.el/pull/2) on
  2026-11-29: a Makefile, and a pinned Guix container sharing Techo's Guix
  revision. `make check-guix` passes; the container gives Emacs 30.2, its
  bundled Org 9.7.11 and SQLite 3.39.3, and Python 3.12.

## Next

- **[M0](m0.md) is proposed, not accepted:** twelve slices covering every
  review gap, ten owner decisions and four asks of the server. Slice 0a is
  done; 0b, honest mutation runners, is next and needs no owner decision.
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
- The mutation logs still count mutants of the two historical models
  (`check-incoming.py`, `check-bootstrap.py`). Slice 0b decides what they
  are worth.

## Close-outs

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
