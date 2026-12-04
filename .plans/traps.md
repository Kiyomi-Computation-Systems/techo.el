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

## Registering a `TECHO_ID` with `org-id` does not make its links resolve

- **Expected:** after `(org-id-add-location V7 FILE)`, a link `[[id:V7]]`
  opens the heading in FILE that carries `:TECHO_ID: V7`.
- **Happened:** `org-id-find` returns nil. It finds the file from the
  locations table, then searches that file for an `ID` property equal to
  V7; a heading enrolled with an Org ID of its own has V7 only in
  `TECHO_ID`. The same heading's own `ID` resolves once registered.
- **See it again:** write a file holding a heading with `:ID:` a v4 UUID
  and `:TECHO_ID:` a v7 one, bind `org-id-locations` to an empty table,
  call `org-id-add-location` for both IDs, then `org-id-find` each: the
  v4 one is found, the v7 one is nil. Reproduced 2026-12-01 on Org 9.7.11.
- **Rule:** resolve a `TECHO_ID` through the client's own index, hooked
  into `org-id`'s lookup; register only Org's `ID`s with `org-id`
  ([body-contract.md](body-contract.md), "Identity").

## Org sees no file drawer after a blank line

- **Expected:** a file whose first line is blank, then `:PROPERTIES:`,
  has a file-level property drawer, as one after a comment line does.
- **Happened:** `org-entry-get` at the start of the buffer returns nil
  for `ID`. Comment lines (`# …`, a bare `#`, indented) may come first;
  a blank line may not. The first prototype accepted blank lines, so it
  read a node Org does not see.
- **See it again:** in an `org-mode` buffer insert `"\n:PROPERTIES:\n:ID:
  x\n:END:\n"`, go to the start and evaluate `(org-entry-get nil "ID")`:
  nil. With `"# c\n"` first it is `"x"`; with `"# c\n\n"` first, nil
  again. Reproduced 2026-12-01 on Org 9.7.11.
- **Rule:** a managed file's head is comment lines only. The contract's
  agreement fixture (`techo-body-agrees-with-org`) holds the prototype to
  what Org reads.

## A clock line is what Org's parser reads, not what `org-clock-line-re` matches

- **Expected:** a line matching `org-clock-line-re`, `"^[ \t]*CLOCK:"`,
  is a clock, and `CLOCK:` is upper case.
- **Happened:** Org's element parser reads a clock only as `CLOCK:`,
  blanks, then an inactive date stamp or `=>` and a duration (`CLOCK:
  =>  1:00`); `CLOCK:[2026-12-01 Tue]` and `CLOCK: x` are paragraphs.
  It reads `clock:` in lower case as a clock. A lower-case `deadline:`
  line is another matter: `org-entry-get` returns its timestamp, but
  Org's parser reads the line as the planning line with no deadline in
  it, and the agenda does not show it. The first prototype followed the
  regexp variable and was case-sensitive, so it disagreed with Org on
  four lines; its second version read the lower-case `deadline:` and sent
  it, which a review caught.
- **See it again:** under a heading, insert each of those lines and map
  `(org-element-parse-buffer)` for `clock` elements, and for the
  `planning` element's `:deadline`. Reproduced 2026-12-01 on Org 9.7.11.
- **Rule:** ask `org-element` what a line is, not a regexp variable or
  `org-entry-get`; the contract's prototype classifies lines with Org's
  own parser. Keep the case-varied forms in the agreement fixture.

## A hex escape takes every hex digit after it: `"\xe2c"` is one character

- **Expected:** `"T\xe2ches"` in Elisp source is the bytes of
  `Tâches` in Latin-1: T, E2, c, h, e, s.
- **Happened:** the reader takes every hex digit after `\x`, so `\xe2c`
  is U+0E2C and the string is `"Tฬhes"`. A test meant to feed invalid
  UTF-8 fed valid text instead and failed for the wrong reason.
- **See it again:** evaluate `(length "T\xe2ches")`: 5, not 6, and its
  second character is U+0E2C. Reproduced 2026-12-01 on Emacs 30.2.
- **Rule:** end a hex escape with `"\ "` or build bytes with
  `unibyte-string`.

## The Write tool turns `\uXXXX` into the character, and `splitlines` hides some

- **Expected:** writing Elisp source with the agent's Write tool keeps
  `"\ufeff"` and `"[\u2028\u2029]"` as escapes, and a Python scan of the
  file's lines for invisible characters finds any that slip in.
- **Happened:** the file held a literal byte-order mark and literal line
  and paragraph separators. The code still ran, but the source carried
  invisible characters. A scan over `str.splitlines()` missed the
  separators, because Python splits lines on them.
- **See it again:** with the Write tool, write a file holding
  `(setq a "\ufeff")` and `(setq b "[\u2028\u2029]")`, then `od -c` it:
  the escapes are bytes `357 273 277` and `342 200 250`. In Python,
  `open(f).read().splitlines()` gives more lines than `split("\n")`.
  `"\N{U+2028}"` is written as it was typed. Reproduced 2026-12-01.
- **Rule:** in source written by the tool, build such characters with
  `(string #x2028)`; scan a file's characters, not its `splitlines()`.
