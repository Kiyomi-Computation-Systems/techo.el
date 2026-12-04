# Changelog

Each release's changes. Dates are UTC.

## Unreleased

Nothing a user can run yet: the Emacs package is still to be built.

### Added

- `techo-machine.el`: the create, upload and queue sync machines as pure
  transition tables, checked against the models' traces. `make checkdoc`
  and `make machine-traces`.
- The build: a Makefile whose `make help` lists every target, and a pinned
  Guix container (Emacs 30.2, Python 3.12) reached through
  `scripts/guix-env`.
