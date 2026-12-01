# Traps

Ways this project has gone wrong, each reproduced before it was written down.
A trap has: what was expected, what happened, how to see it again, and the
rule that avoids it.

## `json-serialize` output corrupts a multibyte buffer

- **Expected:** inserting `(json-serialize ["日本"])` into an Org buffer
  writes a JSON array that parses back to the same strings.
- **Happened:** `json-serialize` returns UTF-8 bytes in a unibyte string.
  Inserted into a multibyte buffer, each byte becomes a raw-byte character,
  and the next `json-parse-string` signals `json-utf8-decode-error`.
- **See it again:** in `scripts/guix-env emacs -Q --batch`, evaluate
  `(multibyte-string-p (json-serialize ["日本"]))`: it is nil. Insert that
  string into a temp buffer, take `buffer-string` and parse it: it signals.
  Parsing `(decode-coding-string s 'utf-8)` instead returns `["日本"]`.
  Reproduced 2026-11-29 on Emacs 30.2.
- **Rule:** decode `json-serialize` output as UTF-8 before it enters a
  buffer. [tags.md](tags.md) requires it for `TECHO_TAGS`.

## A first `scripts/guix-env` can hang on a stalled download

- **Expected:** the first container start downloads its packages and runs.
- **Happened:** twice in a row on 2026-11-29, the command sat silent, for
  ten and then eight minutes. The substitute for `emacs-no-x` (75 MB) had
  started and received nothing: an empty `guix-directory-*` under
  `/gnu/store`, and seconds of CPU time. A third try downloaded it in under
  a minute. The substitute servers answered at once throughout.
- **See it again:** not on demand; it depends on the connection. While it
  is happening, `guix time-machine -C channels.scm -- shell -m manifest.scm
  -n` lists what is still to download.
- **Rule:** when a first container start is silent for minutes, stop it
  and run it again. Do not hide Guix's progress behind `tail` on a first
  run: the stall and a long build look the same.

## The normalization corpus changes with Python's Unicode tables

- **Expected:** `check-tag-normalization.py` builds one deterministic
  corpus, so two runs compare the same strings.
- **Happened:** the corpus picks code points by `unicodedata.category`, so
  its size follows the Python that runs it: 32,428 strings on 3.10.12
  (Unicode 13.0.0), 33,010 on 3.12.12 (15.0.0). The first record, made on
  another machine with Unicode 17.0.0, has 33,445, and counts 1,094
  differences where the pinned run counts 837.
- **See it again:** import the probe and print `len(corpus())` under the
  host's `python3` and under `scripts/guix-env`. Reproduced 2026-11-30.
- **Rule:** run the probe through `scripts/server-env`, and compare
  `generator_unicode` and `corpus_sha256` before comparing counts.

## A server probe on the bare host fails with "library not found"

- **Expected:** `python3 -B .plans/check-incoming-http.py` starts the
  sibling server with the host's Chez.
- **Happened:** `migrate` exits 255 with `Exception: library (chez-sodium)
  not found`. The library's source is there; the host has no `libsodium`
  for it to load, and the probe hides the message behind a
  `CalledProcessError`.
- **See it again:** run that command on a host whose profile lacks
  libsodium. Reproduced 2026-11-30.
- **Rule:** run server probes with `make check-server`, which uses
  `scripts/server-env`: the server's pinned Chez and libraries, and this
  repository's pinned Emacs and Python.

## ERT's progress line puts a counter where the test name is expected

- **Expected:** a batch ERT failure prints `FAILED  name`, so a script can
  read failing test names from lines that start with `FAILED`.
- **Happened:** Emacs 30 prints each failure twice: a progress line,
  `FAILED  25/43  name`, and a summary line, `FAILED  name`. The first
  mutation runner read `25/43` as a test name, so every kill listed a
  counter and the failing names were counted twice.
- **See it again:** fail any spec and run the suite with
  `ert-run-tests-batch-and-exit`; both lines appear. Reproduced 2026-11-30.
  `check-mutation-runner.py` holds the two shapes as a fixture.
- **Rule:** read names with the counter optional, and once each. The
  summary is not the last line either: probe children print after it, so
  find it with `^Ran`, not `tail -1`.

## A guard by file name misses a buffer that visits through a symlink

- **Expected:** `get-file-buffer FILE` finds the buffer editing FILE, so a
  modified buffer defers an incoming write.
- **Happened:** it matches the visited name only. With an unsaved edit in
  a buffer opened through a symlink to `tasks.org`, `techo-in-prepare`
  returns a plan and creates an intent; through the real name it returns
  `deferred`. Recovery and acknowledgment have the same blind spot. Apply
  is safe, because `find-file-noselect` finds the buffer by truename.
- **See it again:** in the incoming fixture, notify revision 8, symlink
  `alias.org` to `tasks.org`, insert text in a buffer visiting the alias,
  and call `techo-in-prepare`. Reproduced 2026-11-30.
- **Rule:** find a file's buffer by truename (`find-buffer-visiting`).
  The prototype is not fixed yet: gap L14, [M0](m0.md) slice 0i.

## In batch mode, an edit after an external write is an error, not a test result

- **Expected:** a spec that writes a file behind a visiting buffer and
  then runs the code under test sees that code's own answer.
- **Happened:** once the file's modification time changes, the buffer's
  first edit asks "changed on disk; really edit?", and batch Emacs turns
  the question into `(error "Cannot resolve conflict in batch mode")`. A
  mutant that skipped the prototype's own content check was "killed" by
  that error alone. Interactively the user is asked, and "yes" overwrites
  the external change.
- **See it again:** visit a file, write new text to it from outside the
  buffer, then `(insert "x")` in the buffer, all with `--batch`.
  Reproduced 2026-11-30.
- **Rule:** a kill by an error is not evidence; the mutation runner
  refuses it. To test a content check, make the difference one Emacs
  cannot see by time: edit the buffer and clear its modified flag, or
  write the same size and restore the time (`techo-in-write-unseen`).

## A 404 from `/revisions/{n}` does not say the write did not land

- **Expected:** after a lost reply, a 404 for revision `expected + 1`
  means our write is not in the history, so the head can be merged against
  the old base.
- **Happened:** the server answers the same 404 for a revision that kept
  no copy (a state change, a move, a tag rename or removal) and for a node
  purged after the head was read (`node-routes.sls:846-851` at the pin).
  The two-peer exploration found the trace: our PUT lands, a peer writes,
  the head is read, a peer purges, the revision read answers 404, and the
  client reviews a node that no longer exists.
- **See it again:** `scripts/guix-env python3 -B .plans/check-tag-mutations.py
  --only upload-probe-404-skips-confirm`. The mutant drops the second head
  read and two named cases fail. Reproduced 2026-11-30.
- **Rule:** a revision 404 decides nothing alone. Read the head again:
  any head means the node lives, so no copy was kept; a 404 means purged
  ([note-upload.md](note-upload.md), the `confirming` phase).

## Editing a suite's files during a mutation run spoils the run

- **Expected:** a mutation run judges the files as they were when it
  started.
- **Happened:** the runner copies the suite's files from the working tree
  for each mutant, when it reaches that mutant. An edit made while the run
  is going lands in every later mutant's copy.
- **See it again:** start `check-runner-mutations.py --jobs 1` on a copy
  of the three runner files, and append a line to
  `check-mutation-runner.py` a few seconds in. The second mutant stops the
  run with that line's error. Reproduced 2026-11-30.
- **Rule:** do not edit a suite's files while its mutants run. Run long
  suites from a copy when the work must go on.
