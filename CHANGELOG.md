# Changelog

Each release's changes. Dates are UTC.

## Unreleased

No release yet, and nothing for a user to install. Developers can run one
Note round trip against a disposable server (`make check-e2e`); its sync
records live in memory only.

### Added

- `techo-machine.el`: the create, upload and queue sync machines as pure
  transition tables, checked against the models' traces. `make checkdoc`
  and `make machine-traces`.
- `techo-machine.el`: a fourth table, the sync that learns the server's
  restore mark, and the restore mark in the other three. The shell does
  not send or read the mark yet.
- `techo-sync.el`, `techo-http.el`, `techo-note.el`, `techo-store.el`: one
  Note goes round trip against a real server (`make check-e2e`). Sync
  state is kept in memory only. Every package file requires Emacs 30.1.
- The build: a Makefile whose `make help` lists every target, and a pinned
  Guix container (Emacs 30.2, Python 3.12) reached through
  `scripts/guix-env`.
