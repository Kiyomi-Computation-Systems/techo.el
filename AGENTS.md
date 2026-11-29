# AGENTS.md

## Project guidelines

* This is an Emacs client for https://github.com/Kiyomi-Computation-Systems/techo/
* This is the reference implementation for Techo clients.
* This client interacts with Org mode.

### Architecture & portability

* Use the functional core / imperative shell pattern
* Use idiomatic elisp specifically written for Emacs
* Model state changes as state machines and verify them
* Client can work offline and sync to Techo
* Follow https://github.com/bbatsov/emacs-lisp-style-guide
* Use checkdoc https://github.com/emacs-mirror/emacs/blob/master/lisp/emacs-lisp/checkdoc.el
  for docstrings

### Dependencies

* Emacs built with native SQLite support (`sqlite-available-p` must return non-nil)

### Layout, process & libraries

* Paths below are relative to the repository root.
* Plans live in `.plans/`
* Start with `.plans/README.md` for the plan/test map and session handoff.
* Traps this repo has hit live in `.plans/traps.md`, each reproduced before
  it is recorded.
* The ledger is `.plans/progress.md`: where the project stands, the next
  slice, and a close-out for each merged slice.
* Add entries to `CHANGELOG.md` for each release
* `docs/` is for user facing documentation only.
* Documentation should be very concise, focused, to the point, ELI5 style.
* `Makefile` should have a `help` command which lists all of its commands

### Guix development container

* **On a Guix host, run every build and test through `scripts/guix-env`**,
  e.g. `scripts/guix-env make test`. Batch commands with
  `scripts/guix-env sh -c 'make a && make b'`: each call takes a second or
  more to start.
* Edit, commit and push on the host. The container has no git identity,
  agents or tokens, and no network but loopback.
* Verify it with `make check-guix`, run on the host.
* Anything that needs the network or git runs on the host: fetches, pushes,
  downloads, `make check-pins`, `make site-deps`, and
  `make submodules`, which a fresh clone needs once before `make deps`.
  The container has no git.

### Testing & mutation discipline

* Use TDD / test-driven development
* Use ERT https://www.gnu.org/software/emacs/manual/html_mono/ert.html for Emacs Lisp tests.
* Retain the existing bounded Python protocol models and process-crash probes
  alongside ERT tests.
* We can experiment with https://github.com/Wilfred/propcheck if we need them.
* A test that passes whether the code is right or wrong is worse than no test.
* A test is not finished when it passes. It is finished when you have watched
  it fail.
* Prefer a check to a comment.

## Closing ritual

We run this when we're done and ready to merge the PR.

1. Squash merge the PR.
2. Catch up local `main`.
3. Clean up branches. Delete the merged branch locally and on the remote.
4. Reflect.
