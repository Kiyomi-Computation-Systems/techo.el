# Progress ledger

Where Techo.el stands. Read it with the [plan map](README.md) before starting
slice work. When a slice merges, update **Now** and **Next**, and add a
close-out under **Close-outs**, newest first.

## Now

- **No production code exists.** The repository holds designs, executable
  models, prototypes and their verification records, all under `.plans/`.
  The [plan map](README.md) indexes them and states their bounds.
- **The change-feed contract is decided** (2026-11-29) and recorded in
  [feed-contract.md](feed-contract.md). Techo merged slice 8 the same day
  (`main` at `eec26de`); no client HTTP run against it exists yet.
- **The plans were reviewed adversarially** (2026-11-29):
  [reviews/2026-11-29](reviews/2026-11-29/README.md). Four blockers, two of
  them reproduced protocol defects that lose data. The plan documents have
  not been corrected yet.
- **The build scaffolding is merged**, squashed from
  [PR #2](https://github.com/Kiyomi-Computation-Systems/techo.el/pull/2) on
  2026-11-29: a Makefile, and a pinned Guix container sharing Techo's Guix
  revision. `make check-guix` passes; the container gives Emacs 30.2, its
  bundled Org 9.7.11 and SQLite 3.39.3, and Python 3.12.

## Next

- **[M0](m0.md) is proposed, not accepted:** twelve slices covering every
  review gap, ten owner decisions and four asks of the server.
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

- [sync.md](sync.md) records the save-recovery probe on SQLite 3.54.1. The
  container's Emacs links 3.39.3, and the probes pass there. The earlier
  record was not produced in this environment.
- M4's feed adapter and M5's cutover wait on a client HTTP run against the
  built slice-8 server.
- The stale statements the review lists are still in the plan documents.

## Close-outs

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
