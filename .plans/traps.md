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
- **Rule:** find a file's buffer by truename, and by inode for a hard
  link (`techo-lb-buffers` in [local-boundary.el](local-boundary.el)).
  Fixed in slice 0i (L14): `techo-in-symlinked-buffer-defers-every-step`.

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
  purged after the head was read (`node-routes.sls:1087-1092` at the pin).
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

## `sqlite-select` can hide a busy database

- **Expected:** a query on a database another process has locked
  signals, as `sqlite-execute` does with `sqlite-locked-error`.
- **Happened:** `sqlite-select` returned nil, no rows and no error, for a
  table of three rows while another process held `BEGIN EXCLUSIVE`; the
  connection had read the table before, so only the step failed.
  `sqlite-select "BEGIN EXCLUSIVE"` on a locked file returned nil and
  began nothing: the next `COMMIT` said no transaction was active. A
  fresh connection's first `sqlite-select` did signal, but as
  `sqlite-error` with SQLite's code 5 in its data, not
  `sqlite-locked-error`. The review's S3 printed that second form.
- **See it again:** the probe's `busy-reads-signal-only-through-the-helper`
  (`make check-probes`) asserts each of these: the empty select, the
  `BEGIN EXCLUSIVE` that begins nothing (its `COMMIT` signals), and the
  fresh connection's `sqlite-error`. Reproduced 2026-12-02 on Emacs 30.2
  and SQLite 3.39.3.
- **Rule:** on the store and the locks, write through `sqlite-execute` and
  read through a cursor ([identity.md](identity.md), `reads-signal`; the
  trap on partial rows below). Read a busy database as
  `sqlite-locked-error`, or `sqlite-error` with code 5 or 6 or with the
  bare message "database is locked".

## `sqlite-execute` returns a number for a query with no rows

- **Expected:** a query with no rows returns nil.
- **Happened:** after `INSERT INTO t VALUES (1),(2)`,
  `(sqlite-execute db "SELECT x FROM t WHERE x > 9")` returned 2: the
  last change count. A query with rows returns the rows.
- **See it again:** in `scripts/guix-env emacs -Q --batch`, create a
  table, insert two rows, and evaluate that query with `sqlite-execute`.
  The probe asserts it (`busy-reads-signal-only-through-the-helper`), and
  that the cursor helper returns nil. Reproduced 2026-12-02 on Emacs 30.2.
- **Rule:** read through a cursor, which returns nil for no rows.

## A malformed PRAGMA value is no error: it becomes 0

- **Expected:** `PRAGMA busy_timeout=abc` signals.
- **Happened:** it returned `((0))` and the busy timeout was 0, which is
  the review's L13 again, silently. `(format "PRAGMA busy_timeout=%s"
  nil)` is such a value.
- **See it again:** the probe's `busy-timeout-is-bounded` asserts it.
  Reproduced 2026-12-02 on Emacs 30.2 and SQLite 3.39.3.
- **Rule:** read every pragma back after setting it, and signal unless
  it took (`pragma-read-back`).
- **Since SQLite 3.54** the malformed value is ignored and the old one
  stays (its `pragma.c`; met on CI's 3.54.0, 2026-12-12). The rule
  holds either way; a spec must not assert the 0.

## `auth-source` keeps an old netrc secret when asked to create a new one

- **Expected:** `auth-source-search :create t` with a new `:secret` for
  a host, port and user that already have an entry stores the new
  secret, and the next search returns it.
- **Happened:** it returned the existing entry with no `:save-function`;
  the file kept its one line, and the next search returned the old
  secret. `auth-source-delete` returned the entry and deleted nothing. On
  a read-only file the save function signalled `permission-denied`.
- **See it again:** with `auth-sources` a temporary file and
  `auth-source-save-behavior` t, create and save an entry for host `h`,
  port `443`, user `u`, secret `s1`; create again with `s2`; call
  `auth-source-forget-all-cached` and search: the secret is `s1`.
  Reproduced 2026-12-02 on Emacs 30.2.
- **Rule:** one `auth-source` entry per key, its user the key ID, and a
  key counts as stored only when a fresh search returns it
  ([identity.md](identity.md), `key-by-id`, `key-read-back`).

## The netrc backend puts a new entry first

- **Expected:** with two entries for one host and port, a search with no
  user returns the older, the first one saved.
- **Happened:** `auth-source-search :max 1` returned the newest. The
  saver writes a new line at the top of the file.
- **See it again:** `.plans/reviews/2026-11-29/work/m1b2/p-read.el`
  (git-ignored scratch): save `u1` then `u2` for one host and port in a
  temporary netrc file; the file lists `u2` first and a search with no
  user returns `u2`. Reproduced 2026-12-09 on Emacs 30.2.
- **Rule:** read a key by the user the store recorded; a read for any
  user is whatever was saved last, another store's key included
  (`techo-sync-test-a-login-reads-the-stores-own-key`).

## Deleting a held lock file lets a second process own it

- **Expected:** a lock database in `locking_mode=EXCLUSIVE` refuses
  every other process while its holder lives.
- **Happened:** with `lock.db` deleted under its holder, another process
  created a new `lock.db` and took it: two owners. The first still holds
  its lock, on a file no name reaches.
- **See it again:** the probe's `lock-file-replaced-is-noticed`, which
  deletes the file past the guard, as a shell's `rm` would. In the owning
  Emacs the guard now refuses the delete itself (the review's
  `t-traps.el` T5 stops there, on `techo-own-guarded`). Reproduced
  2026-12-02 on Emacs 30.2 and SQLite 3.39.3.
- **Rule:** nothing deletes a lock file, and the guard refuses it in the
  owning Emacs; the owner compares the file's device and inode with those
  it locked, before each worker turn and each store write, and stops on a
  change (`lock-file-replaced`).

## `sqlite-execute` returns the rows before a failing step, with no error

- **Expected:** a query whose step fails partway signals.
- **Happened:** on a store with one page overwritten, `(sqlite-execute db
  "SELECT id FROM t")` returned 192 of 200 rows and no error; so did
  `sqlite-select`. Emacs 30 checks the first step only, then collects rows
  `while (sqlite3_step (stmt) == SQLITE_ROW)`, so a later failing step
  reads as the end. A cursor, `sqlite-select` with `set` and then
  `sqlite-next`, signalled `sqlite-error` "database disk image is
  malformed" after the 192nd row; it signals on a busy step too, as
  `sqlite-error` with the bare message "database is locked".
- **See it again:** the probe's `broken-page-signals-through-the-helper`.
  The read-only review's `s3-partial-rows.el` found it. Reproduced
  2026-12-02 on Emacs 30.2 and SQLite 3.39.3.
- **Rule:** read through a cursor ([identity.md](identity.md),
  `reads-signal`).

## Closing any descriptor of a held lock file frees the lock

- **Expected:** a lock database held in EXCLUSIVE mode stays locked while
  its connection is open.
- **Happened:** in the owning Emacs, `insert-file-contents`, `copy-file`
  or `find-file-noselect` of `lock.db` opened and closed the file. On Unix
  a lock belongs to the process, and closing any descriptor of the file
  frees all of the process's locks on it. A second process then took the
  lock: two owners. `call-process` with `lock.db` as its INFILE does the
  same, and a file-name handler is asked only to expand that name.
  Another process reading the file (`cat`) frees nothing.
- **See it again:** the probe's `stray-close-is-noticed` and
  `call-process-infile-is-noticed`; the review's `l2-close-releases.el`.
  Reproduced 2026-12-02 on Emacs 30.2 and SQLite 3.39.3.
- **Rule:** guard the held lock files' names with a file-name handler,
  and read the owner row's session token back from the file before each
  worker turn and each store write ([identity.md](identity.md),
  `lock-guard`, `lock-token`).

## In EXCLUSIVE mode, a read serves the page SQLite already has

- **Expected:** reading the owner row through the held connection shows
  what the file holds now.
- **Happened:** after a stray close freed the lock and a second owner
  wrote its token, the first owner's `SELECT token FROM owner` returned
  its own, stale token; `PRAGMA data_version` did not change. After
  `PRAGMA shrink_memory` the same read returned the second owner's token.
  Holding the lock, SQLite trusts its page cache.
- **See it again:** with `PRAGMA shrink_memory` removed from
  `techo-own-held-p`, the probe's `stray-close-is-noticed` fails (the
  mutant `token-read-from-cache`). Reproduced 2026-12-02 on Emacs 30.2 and
  SQLite 3.39.3.
- **Rule:** drop the cache before reading the token back.

## Locking an empty database file with a COMMIT writes its header

- **Expected:** `BEGIN EXCLUSIVE` then `COMMIT`, with nothing changed,
  writes nothing.
- **Happened:** on an empty file it wrote a 4,096-byte header and changed
  the file's time. `BEGIN EXCLUSIVE` then `ROLLBACK` wrote nothing, made
  no journal with `journal_mode=MEMORY`, and still held the lock in
  EXCLUSIVE mode.
- **See it again:** the probe's `tree-lock-writes-nothing`; with `COMMIT`
  in place of `ROLLBACK` it fails (the mutant `tree-lock-commits`).
  Reproduced 2026-12-02 on Emacs 30.2 and SQLite 3.39.3.
- **Rule:** take a lock on a file that must not change with a rolled-back
  transaction.

## `find-file-noselect` goes on after a `file-error` from reading

- **Expected:** a file-name handler that refuses `insert-file-contents`
  with a `file-error` stops `find-file-noselect`.
- **Happened:** `find-file-noselect` took the `file-error` as an
  unreadable file, carried on, and failed later with
  `(wrong-type-argument arrayp nil)`.
- **See it again:** the probe's `stray-open-is-refused`, with the guard's
  error made a `file-error` (the mutant `guard-is-a-file-error`).
  Reproduced 2026-12-02 on Emacs 30.2.
- **Rule:** a refusal from a file-name handler is a plain `error`.

## `auth-source-debug` prints the secret; its cache keeps it

- **Expected:** `auth-source` keeps a secret out of `*Messages*`.
- **Happened:** with `auth-source-debug` t, a search with `:create t`
  logged its whole spec, `:secret` included, to `*Messages*`. With
  `auth-source-do-cache` t (the default), the password cache kept that
  spec, secret included, as a key, for `auth-source-cache-expiry`.
- **See it again:** `techo-id-key-never-logged`, with either binding
  removed from `techo-shell--quietly` (the mutants `debug-left-on`,
  `cache-left-on`); the review's `a2-debug-leak.el`. Reproduced
  2026-12-02 on Emacs 30.2.
- **Rule:** bind `auth-source-debug` and `auth-source-do-cache` to nil,
  and `debug-on-signal` too, around every call that carries a secret.

## Emacs's default `auth-sources` writes a new secret in the clear

- **Expected:** a key saved with the default settings is encrypted.
- **Happened:** `auth-sources` defaults to `("~/.authinfo"
  "~/.authinfo.gpg" "~/.netrc")`, and a create goes to the first source
  that can create. With an empty home, the key was written to a plain
  `~/.authinfo`.
- **See it again:** the review's `a1-authsource.el`, its "create with the
  default list" line. Reproduced 2026-12-02 on Emacs 30.2.
- **Rule:** before a key is saved, find the file it would go to
  (`techo-shell-plaintext-target`) and ask when it is not encrypted
  ([identity.md](identity.md), decision I14).

## A symbolic tag fixture can prove more than the client can

- **Expected:** the tag model's merge reviews where the real client would,
  since `日本` and other new non-ASCII words are unverified in
  [tag-normalize.el](tag-normalize.el).
- **Happened:** the model's `preview` folded every name but `Server Future`,
  so `日本` counted as proven there. T1, a review whenever a local word is
  unproven, showed only with `Server Future`; and the named spec
  `test_reconcile_unverified_tags_requires_review_with_unchanged_remote_tags`
  asserted the review as wanted.
- **See it again:** `git show 66af3e1:.plans/tag_model.py > old_tag_model.py`
  in a scratch directory, then `preview(('日本',))` gives `('日本',)` and
  `reconcile(Content('o',('work',)), Content('o',('work','日本')),
  Content('p',('work',)))` merges. With `Server Future` in its place it
  reviews. Reproduced 2026-12-02.
- **Rule:** a fixture word is proven in the model only where the real
  classifier proves it: `UNPROVABLE` in [tag_model.py](tag_model.py) holds
  the stand-ins for non-ASCII words.

## A test's docstring hides it from the mutation runner's baseline

- **Expected:** a new `unittest` spec joins a mutation suite's baseline.
- **Happened:** `check-tag-mutations.py` stopped at once: "Baseline
  check-tag-nodes.py: ran 242 tests but named 241". With `-v`, unittest
  prints a test's docstring on a line of its own, so the runner's
  `name (...) ... ok` line never forms.
- **See it again:** give any test in `check-tag-nodes.py` a docstring and
  run `scripts/guix-env python3 -B .plans/check-tag-mutations.py --only
  merge-refuses-fifty`. Reproduced 2026-12-02.
- **Rule:** describe a spec in a comment, not a docstring.

## A tool's string parameter turns `\uFE0F` into the character

- **Expected:** an agent writing `"\uFE0F"` into an Elisp or Python file
  gets the six-character escape, which the language reads.
- **Happened:** the file got U+FE0F itself, invisible: bytes `357 270 217`.
  Code read the same, but nobody reading it could see the character, and a
  mutant written with the escape matched no site. The Write and Edit tools
  did it, and so did a shell here-document passed to Bash: this very entry
  was first written with the character where the escape was meant.
- **See it again:** write `(string-replace "\uFE0F" "" raw)` with the Write
  tool, then `od -c` the file. Reproduced 2026-12-02 in slice 0g.
- **Rule:** write an escape of an invisible character from a script that
  builds the backslash itself (`chr(92) + 'uFE0F'` in Python), then check
  the bytes: `make check-records` fails on a raw U+FE0F, U+FE0E or U+200D in
  any `.el` or `.py` under `.plans/`, and in the container
  `grep -n "$(printf '\357\270\217')" FILE` finds a U+FE0F.

## A model's server that applies every copy of a write

- **Expected:** the bulk model's server applies our write X once.
- **Happened:** its first draft applied each copy that reached it. X's
  second copy landed after the loop had renamed X's node, put the old name
  back, and the exploration found a settled command leaving it there. The
  real server replays a copy of a request that landed (the guide, "Request
  IDs").
- **See it again:** the mutant `server-applies-every-copy` in
  [check-tag-bulk-mutations.py](check-tag-bulk-mutations.py); the spec
  `test_a_retry_while_the_old_copy_is_out_learns_which_landed` and the
  exploration fail on it. Reproduced 2026-12-02.
- **Rule:** a model's server keeps the request ID's promise: a copy of a
  write that landed changes nothing.

## A link row's revision is its source's, not one it made

- **Expected:** a feed item's `revision` is the revision its change made,
  so an item at the revision our write's answer gave, carrying another
  request, proves the server lost our write.
- **Happened:** a `link` or `unlink` row carries its source's revision at
  that moment; a link makes none (the guide, "Request IDs", "What comes
  back"). A peer's link right after our write sits at our write's revision
  with another request, and the first rule called it a rollback.
- **See it again:** `scripts/guix-env python3 -B .plans/check-feed-mutations.py
  --only link-row-judged-as-maker`: `a_link_row_at_our_revision_proves_nothing`
  fails. Reproduced 2026-12-02.
- **Rule:** judge a revision's maker only by an op that makes one
  (`REVISION_OPS` in [feed_model.py](feed_model.py)); never a link, never
  an op the client does not know.

## After a 412 to `If-Match: e`, a read at `e` is no news

- **Expected:** after a 412, a head read whose floor is the head held
  catches a server that went back.
- **Happened:** the client held revision `e` (it had not polled), its
  write got a 412 from a server since restored to `e`, and the head read
  answered `e`. Nothing proved a rollback, nothing moved the base past `e`,
  and the client read the head again for ever: the model's drain found no
  fixpoint.
- **See it again:** `scripts/guix-env python3 -B .plans/check-feed-mutations.py
  --only shell-floor-after-a-412-is-the-base`: `check-feed.py` fails.
  Reproduced 2026-12-02.
- **Rule:** a 412 to `e` says the server held a revision above `e`: the
  next read's floor is `e + 1`, and an answer below it proves a rollback
  ([incoming.md](incoming.md#rollback)).

## A page asked before an answer cannot refute it

- **Expected:** a caught-up page that does not carry our write's row,
  after its applied answer, proves the server lost the write.
- **Happened:** a page can be asked before the answer arrives and served
  before the write lands; taken after the answer, it lacks the row with no
  rollback. The model's first version also let a timed-out page request
  be sent again, so two such pages could pass; a rule counting caught-up
  pages after the answer proved a rollback that never happened.
- **See it again:** `scripts/guix-env python3 -B .plans/check-feed-mutations.py
  --only unconfirmed-landing-judged-by-any-page`:
  `a_caught_up_page_asked_before_the_answer_proves_nothing` fails.
  Reproduced 2026-12-02.
- **Rule:** ask each page with the set of landings already answered, and
  judge only by a page asked after the answer (`since` in
  [feed_model.py](feed_model.py)).

## A write's base takes what the write did not send from the answer

- **Expected:** after our PUT's 200, the base is what we sent.
- **Happened:** a content PUT keeps the node's place (state and parent).
  With a peer's archive in between, the base built from what was sent said
  "active" while the server said "archived"; the save then differed from
  the base, and the client sent the same content again for ever (the
  model's drain found no fixpoint), or ended "clean" against a server that
  disagreed.
- **See it again:** `scripts/guix-env python3 -B .plans/check-feed-mutations.py
  --only shell-answer-place-from-what-was-sent`: `check-feed.py` fails.
  Reproduced 2026-12-02.
- **Rule:** a base takes every field the write does not send (state,
  parent, the stored tags) from the answer's node, when it is at the
  revision the write made.

## A lookup that found nothing is stale once the head moves

- **Expected:** settle asks the lookup once, after a head read, and judges
  "the head is past the request's `If-Match`" with the head it holds.
- **Happened:** the head held when settle decides can be newer than the
  read before the lookup. The frozen request's own copy can land in
  between: the head is then past `If-Match`, the old "not found" retires
  the request, and settle merges our own write as a peer's change (the
  review's `settle_order.py`).
- **See it again:** `scripts/guix-env python3 -B .plans/check-feed-mutations.py
  --only settle-asks-once`: `settle_asks_again_once_the_head_moved_past_its_lookup`
  fails. Reproduced 2026-12-02.
- **Rule:** keep, per lookup, the head read before it; a "not found" counts
  only for that head, and is asked again once the head has moved
  ([incoming.md](incoming.md#settling-after-a-rebuild)).

## A purge that retires our request IDs hides our own write after a restore

- **Expected:** a purged node takes nothing more, so its request IDs can go.
- **Happened:** a restore from before the purge brought the node back, and
  a copy of our write had landed in the restored lineage. With the ID gone,
  settle could not find it, and merged our own landed write as a peer's
  change: a conflict review where nothing of ours was unsent (the review's
  `trace_prose.py`).
- **See it again:** `scripts/guix-env python3 -B .plans/check-feed-mutations.py
  --only shell-dead-retires-ids`: `check-feed.py` fails with "our own
  landed write reviewed as a peer's change". Reproduced 2026-12-02.
- **Rule:** a purge retires no request ID; they stay with the Dead record
  and its tombstone, across a rebuild, and settle looks each one up.

## `file-attributes` describes a symbolic link, not the file it names

- **Expected:** two names of one file, a file and a link to it, have one
  inode, so the scan can list the file once by its inode and device.
- **Happened:** `file-attributes` reads the link itself (`lstat`): its
  type is the link's target as a string, and its inode is the link's. The
  scan listed `alias.org` and `note.org` both, and found the Note's ID in
  two files.
- **See it again:** make `alias.org` a link to `tasks.org`, then compare
  `(file-attribute-file-identifier (file-attributes NAME))` for the two:
  they differ; through `(file-truename "alias.org")` they agree.
  Reproduced 2026-12-02 on Emacs 30.2.
- **Rule:** read a link's attributes through its truename, and only a
  link's, since `file-truename` costs a call per directory
  (`techo-lb-attributes`).

## A `write-region` to a visited file asks the buffer's supersession question

- **Expected:** writing a file from a temporary buffer, as another
  program would, leaves the buffer visiting it alone.
- **Happened:** when the visiting buffer's recorded modification time is
  stale (the file was replaced since), `write-region` to the file's name
  asks "changed on disk; really edit?" on the buffer's behalf, which
  batch Emacs turns into `(error "Cannot resolve conflict in batch mode")`.
  A spec standing in for a sync tool hit it. Renaming a new file over the
  name asks nothing. Emacs skips the question only when the *current*
  buffer's text equals the file (`userlock--check-content-unchanged`); for
  a `write-region` from another buffer that is the writer's buffer, so it
  asks. A change in the visiting buffer itself is compared with its own
  text, so the worker's edit of a buffer equal to the disk asks nothing.
- **See it again:** visit `tasks.org`, replace it by rename from outside,
  then `(write-region "c\n" nil "tasks.org")` from a temporary buffer: the
  error. Reproduced 2026-12-02 on Emacs 30.2.
- **Rule:** in a spec, stand in for another program with a rename
  (`techo-in-replace-externally`). In the worker, edit a live buffer only
  after comparing its text with the disk, as every caller of
  `techo-lb-replace-and-write` does.

## Batch Emacs writes files without fsync

- **Expected:** a save is synced to disk, as the store's commits are with
  `synchronous=FULL`.
- **Happened:** `write-region-inhibit-fsync` is t in batch Emacs, so
  every probe's `save-buffer` wrote without fsync, and nothing failed (the
  review's L2). Interactive Emacs defaults it to nil.
- **See it again:** `scripts/guix-env emacs -Q --batch --eval
  '(princ write-region-inhibit-fsync)'` prints t. The spec
  `techo-in-write-is-durable-before-the-ack` failed with `(t)` on the
  prototype before slice 0i. Reproduced 2026-12-02 on Emacs 30.2.
- **Rule:** a worker write binds it to nil, and syncs the directory after
  its rename ([local-boundary.md](local-boundary.md#l2-durable)).

## The Org contract's decoder costs 0.3 ms a Note

- **Expected:** checking a file's bytes against the Org contract's rules
  (`techo-body-decode`) is cheap next to parsing it.
- **Happened:** it walks every character in Lisp (`cl-some`): 573 to
  670 ms for 2,000 Notes of 2 KB, most of a scan; the same rules as
  regexps took 7 ms.
- **See it again:** time `techo-body-decode` and `techo-lb-decode` over
  2,000 such byte strings in `scripts/guix-env emacs -Q --batch`.
  Reproduced 2026-12-02 on Emacs 30.2.
- **Rule:** check bytes with a regexp (`techo-lb-decode`), held to the
  contract's function by a spec (`techo-lb-decode-agrees-with-the-contract`).

## Emacs decodes a file by its coding cookie; the contract does not

- **Expected:** a UTF-8 file reads the same through `insert-file-contents`
  as through the contract's strict UTF-8 decoding.
- **Happened:** a cookie on the first line (`-*- coding: latin-1 -*-`), the
  second after `#!`, or in a Local Variables list made Emacs read the UTF-8
  bytes as Latin-1. The worker wrote that text back as UTF-8: the person's
  other text double-encoded (`Café` became `CafÃ©`). A buffer visiting the
  file read it the same way.
- **See it again:** the 0i review's `exp1-coding-cookie.el`;
  `techo-in-coding-cookie-file-is-not-rewritten` failed on slice 0i as it
  was (`work/0i-fix/before/before-incoming.log`). Reproduced 2026-12-02 on
  Emacs 30.2.
- **Rule:** read a file's bytes and decode them by the contract
  (`techo-lb-read-text`); refuse a file whose cookie names another coding,
  and a buffer whose coding is not UTF-8. The source spec forbids
  `insert-file-contents` in the prototypes.

## A buffer visiting an ASCII-only file has no UTF-8 coding

- **Expected:** a buffer visiting a UTF-8 file has a UTF-8
  `buffer-file-coding-system`.
- **Happened:** a file of ASCII only gets `undecided-unix`: Emacs decides
  at the first save that needs it. A rule "the buffer's coding is UTF-8"
  refused every such buffer.
- **See it again:** visit a file holding `* a\nplain\n` and read
  `buffer-file-coding-system`; one holding `Café` gets `utf-8-unix`.
  Reproduced 2026-12-02 on Emacs 30.2 (`work/0i-fix/facts.el`).
- **Rule:** count `undecided` with Unix line ends as UTF-8, and mark the
  buffer `utf-8-unix` once the worker has written UTF-8 bytes into its
  file (`techo-lb-utf-8-coding-p`).

## A stub for the supersession question is replaced when `userlock` loads

- **Expected:** `cl-letf` on `ask-user-about-supersession-threat` records
  the question a spec expects Emacs to ask.
- **Happened:** the function is autoloaded from `userlock.el`; the first
  question loads it, and loading redefines the function over the stub, so
  batch Emacs asked for real and failed with "Cannot resolve conflict".
  `(require 'userlock)` fails: the file provides no feature.
- **See it again:** stub the function, then edit a buffer whose file was
  replaced behind it, in a fresh `emacs --batch`. Reproduced 2026-12-02 on
  Emacs 30.2.
- **Rule:** `(load "userlock" nil t)` before stubbing it.

## A garbage collection forced before a timed run hides the worst chunk

- **Expected:** collecting garbage before each timed scan makes the runs
  comparable without changing what they measure.
- **Happened:** it moved the collection out of the scan: the worst chunk
  of 25 files read 34 ms with it and 45 ms without, a collection alone
  being 25 to 29 ms here. The budget was met only because of it.
- **See it again:** the 0i review's `exp7-scan-blocks.el`, with and without
  `pre-gc`. Reproduced 2026-12-02 with the probe before and after.
- **Rule:** time scans as they run, with no collection forced, over five
  runs at least; choose the chunk so one with a collection in it fits the
  budget (`probe-scan-budget.el`).

## A spec helper named like a prototype function replaces it

- **Expected:** a helper defined in a spec file is the spec's own.
- **Happened:** `techo-in-blocked`, written as a spec helper, had the name
  of the prototype function it was testing. Loading the spec file
  replaced the prototype's: 39 specs failed with `wrong-number-of-arguments`.
- **See it again:** define a function of the prototype's name in a spec
  file and run the suite. Reproduced 2026-12-02 on Emacs 30.2.
- **Rule:** name spec helpers apart (`techo-in-blocked-case`); the
  prototype's names are its own.

## `runpy.run_path` hands back a copy of the module's globals

- **Expected:** replacing a function in the dictionary `run_path` returns
  changes what the module's own functions call.
- **Happened:** it does not. The dictionary is a copy; the module's
  functions still look names up in their own `__globals__`.
- **See it again:** load a module with `f` calling `g`, set `ns["g"]`,
  call `ns["f"]()`: the old `g` runs, and `ns is ns["f"].__globals__` is
  false. Reproduced 2026-12-03 on Python 3.12.
- **Rule:** to wrap a model's function, set it in
  `function.__globals__` (`machine_traces.py`).

## `checkdoc-file` in batch warns and exits 0

- **Expected:** a batch `checkdoc-file` fails the build on a complaint.
- **Happened:** a file with three complaints printed three warnings and
  Emacs exited 0.
- **See it again:** `emacs -Q --batch --eval '(checkdoc-file "bad.el")'`
  on a function whose docstring is `"returns x"`. Reproduced 2026-12-03 on
  Emacs 30.2.
- **Rule:** collect the complaints and exit non-zero yourself
  (`test/techo-lint.el`).

## A timed specification under a loaded machine reads as a kill

- **Expected:** running mutation suites side by side changes how long
  they take, not what they find.
- **Happened:** `receipt-hash-of-the-text`, an equivalent mutant listed as
  an expected survivor, was "killed" by
  `scan-2000-notes-in-chunks-with-no-mode-hook`, which measures a time
  budget. Four other suites were running. Two earlier runs under the same
  load had passed.
- **See it again:** `make check-mutations` with every suite in one
  `run_together.py` list, on 18 cores; it failed one run in three on
  2026-12-03.
- **Rule:** the suites that run ERT go one after another, before the
  model suites load every core (`Makefile`, `check-mutations`).

## url.el never calls back on a 401 whose challenge is Bearer

- **Expected:** `url-retrieve` calls its callback for every answer, a
  `401` included.
- **Happened:** Techo answers every `401` with `WWW-Authenticate: Bearer`
  (`src/techo/errors.sls:170-171` at the pin), the login's too. To a
  request with no `Authorization` header, url.el looks for a registered
  `bearer` scheme, finds none, writes "Sorry, but I do not know how to
  handle bearer authentication" into the buffer and never calls back. A
  wrong password read as "no answer" after the client's timeout.
- **See it again:** `scripts/server-env python3 -B
  .plans/check-e2e-breakages.py --only bearer-not-registered`: the round
  trip fails "a wrong password is told, not lost". Reproduced 2026-12-03
  on Emacs 30.2 against Techo `453cf48`.
- **Rule:** register the scheme with no credentials
  (`techo-http--url-no-bearer`) and bind `url-request-noninteractive`.

## url.el quotes a request it cannot send, key included, when any part is multibyte

- **Expected:** a header that is all ASCII is safe to send with a body of
  UTF-8 bytes.
- **Happened:** `json-parse-string` returns multibyte strings, even all
  ASCII ones, so a key read from the login's answer is multibyte. url.el
  joins method, URL, headers and body into one string; a multibyte part
  turns the body's bytes above 127 into raw-byte characters, and
  `url-http-create-request` signals "Multibyte text in HTTP request:"
  followed by the whole request, `Authorization: Bearer` and key
  included. It signals from the process sentinel: the text goes where
  sentinel errors go, and in batch Emacs exits 255 with no callback.
- **See it again:** take a key from `(json-parse-string
  "{\"key\":\"techo_X\"}")`, put it in an `Authorization` header, and
  `url-retrieve` a PUT with `(encode-coding-string "{\"b\":\"café\"}"
  'utf-8)` as `url-request-data` to a loopback server. Reproduced
  2026-12-03 on Emacs 30.2.
- **Rule:** make the URL and every header unibyte ASCII, refusing one
  that is not, and the body UTF-8 bytes (`techo-http-sendable`;
  `techo-http-test-sendable-is-unibyte-or-refused`,
  `techo-http-test-url-sends-text-that-is-not-ascii`).

## url-debug writes the key and the password into a buffer

- **Expected:** a debug switch for the HTTP library leaves secrets out.
- **Happened:** with `url-debug` on, url.el writes each request whole into
  `*URL-DEBUG*`: the `Authorization` header with the key, and a login's
  body with the password.
- **See it again:** bind `url-debug` to t and `url-retrieve` a POST with
  an `Authorization` header and a body to a loopback server;
  `*URL-DEBUG*` holds both. Reproduced 2026-12-03 on Emacs 30.2.
- **Rule:** the url.el transport sends nothing while `url-debug` is on,
  and says why (`techo-http-test-url-refuses-while-url-debug-is-on`).

## Closing a url.el connection calls its callback at once, as if answered

- **Expected:** `delete-process` on a connection that has had no answer
  stops it; the caller decides what to report.
- **Happened:** the sentinel runs inside `delete-process` and calls the
  `url-retrieve` callback, with status nil (no error), before
  `delete-process` returns. A timeout that closed the connection first
  had its own "no answer" overtaken by an empty "answer".
- **See it again:** `url-retrieve` a loopback server that never answers,
  then `delete-process` the buffer's process: the callback has already
  run, with status nil, when `delete-process` returns. Reproduced
  2026-12-03 on Emacs 30.2.
- **Rule:** a timeout gives its answer first, then closes; each request
  answers once (`techo-http--url-close`;
  `techo-http-test-url-closes-a-request-with-no-answer`).

## encode-coding-string with NOCOPY can return the multibyte original

- **Expected:** `encode-coding-string` returns encoded bytes, a unibyte
  string.
- **Happened:** with NOCOPY non-nil and nothing to change (an ASCII
  string to `us-ascii`), it returns its argument itself, still
  multibyte; `url.el` then signalled as in the trap above.
- **See it again:** `(multibyte-string-p (encode-coding-string
  (string-to-multibyte "abc") 'us-ascii t))` is t; without NOCOPY, nil.
  Reproduced 2026-12-03 on Emacs 30.2.
- **Rule:** leave NOCOPY off when the result must be unibyte
  (`techo-http--unibyte`).

## The mark just synced to must not join the marks left behind

- **Expected:** after a restore the client syncs to the new mark, keeps
  the old one as left, and drops only answers that show a left mark.
- **Happened:** the sync added the mark it synced *to* to the left set
  when a `restored` refusal showed that same mark again. Every later
  answer was then dropped as late, and recovery never ended.
- **See it again:** in `check-note-upload.py`, make the sync always add
  the synced mark to `left`; restore seed 3, `restore -> crash`, then
  recovery stops with "Recovery exceeded 32 steps". Reproduced
  2026-12-04.
- **Rule:** a mark is left only when another one replaces it
  ([restore-mark.md](restore-mark.md)).

## An outcome from the replaced database must not survive the sync

- **Expected:** a request held back after a restore is settled by the
  lookup, whatever it had been told before.
- **Happened:** a request stalled on a final `412` from the replaced
  database was held but kept that outcome, so it skipped its lookup.
- **See it again:** in `check-note-upload.py`, keep the old outcome when
  a sync holds a stalled request; restore seed 3,
  `restore -> recover -> denied 3`, then recovery fails "rule 5: a
  request held back after a sync is sent again only once the lookup
  settled it". Reproduced 2026-12-04.
- **Rule:** holding a request clears what the replaced database said
  about it.

## A restored refusal that shows the synced mark is not always late

- **Expected:** a `412` `restored` showing the mark already synced to is
  an echo of a restore already handled, and can be dropped.
- **Happened:** a write whose base was read before the sync still carries
  the old mark. Its refusal shows the synced mark too; dropping it sent
  the same write again for ever.
- **See it again:** in `check-note-upload.py`, drop every `restored`
  refusal that shows the synced mark; restore seed 4,
  `save B -> recover -> serve 2 -> restore`, then recovery stops with
  "Recovery exceeded 32 steps". Reproduced 2026-12-04.
- **Rule:** judge a `restored` refusal by the mark the write was sent
  with, not only by the mark the answer shows.

## A restore spec that takes its backup after the write tests nothing

- **Expected:** a spec that backs up, writes, restores and then judges a
  late answer fails when the client lets that answer settle the write.
- **Happened:** the spec took its backup after our write. The backup held
  the write, the resend was replayed, and the spec passed whether or not
  the rule held.
- **See it again:** move the backup after the write in
  `test_upload_answer_of_the_replaced_database_settles_nothing`
  (`check-tag-nodes.py`) and apply the mutant
  `m1r2-upload-wrong-mark-answer-settles`: the spec passes; with the
  backup first it fails. Reproduced 2026-12-04.
- **Rule:** to lose a write to a restore, take the backup before it; and
  watch each restore spec fail under the mutant of its rule.

## The first mark is not the mark of whichever answer comes first

- **Expected:** a client that holds no mark keeps the first one an answer
  shows.
- **Happened:** after a restore, a late answer from the replaced database
  can be the first to arrive. Taking its mark as synced, the client
  called a write landed on a database that had lost it, or dropped every
  answer of the live database as late and never drained.
- **See it again:** `check-feed-mutations.py --only
  m1r2-first-mark-kept-from-the-answer` puts the mistake back in the
  incoming core, and `the_first_mark_is_confirmed_by_the_syncs_read`
  fails; `check-tag-mutations.py --only
  m1r2-create-first-mark-kept-from-the-answer` puts it back in the create
  model, and `fresh_create_waits_for_the_syncs_read_before_its_first_create`
  fails. Reproduced 2026-12-14 (first on 2026-12-05, in the queue's
  model, whose clients now hold a mark from the start).
- **Rule:** a mark is never adopted from the answer that surprised the
  client. That answer is set aside, and the client takes the mark shown
  by a read it sends afterwards. A model must not hand the client the
  server's mark: the client knows only what an answer shows
  ([restore-mark.md](restore-mark.md)).

## A table closed over the facts its rows name still takes what no model met

- **Expected:** once the generator keeps each row to the keys the models
  explored, a key no model met has no row.
- **Happened:** M1r2's closure added literals only for facts that some row
  of the event already named. No `applied` row of upload named `mark-old`,
  so a late answer of the replaced database, which the models set aside
  before the step, matched a row and was applied.
- **See it again:** with M1r2's tables,
  `git show dd8245e:techo-machine.el > old/techo-machine.el`, then in
  the container `emacs -Q --batch -L old --eval "(progn (require
  'techo-machine) (prin1 (techo-machine-step techo-machine-upload 'waiting
  '(applied mark-old flag-set covered base-mark-stale live echo
  holds-attempt own at-revision))))"` prints a row to `idle` with
  `write-base`. With M1r3's tables it signals
  `techo-machine-no-transition`. Reproduced 2026-12-05.
- **Rule:** close a row over every fact a key of its event can hold, and
  check it by turning one fact of every explored key: no row may take the
  result unless a model met it.

## A restart keyed on a flag fires wherever the flag is set

- **Expected:** a fault or a resume during a hold starts the hold again
  from the read of the node.
- **Happened:** the restart asked only whether the request was held. It
  is also held while a given-up write, found landed, has its copy read.
  There the restart skipped the copy, and the decision merged our own
  landed write as a peer's: the person's text was overwritten silently.
- **See it again:** `scripts/guix-env python3 -B
  .plans/check-tag-mutations.py --only
  m1r4-review-held-fault-in-fetching-reads-the-head` puts it back, and
  `test_upload_a_fault_to_a_found_given_up_writes_copy_read_reads_the_copy_again`
  fails. Reproduced 2026-12-06.
- **Rule:** scope a restart to its own phases, never to a flag alone.

## A landing kept in one place is lost when a sync clears that place

- **Expected:** after a restore every given-up request is asked again
  under the new mark.
- **Happened:** a given-up request found landed left the list of given-up
  IDs; only the outcome named it. The sync cleared the outcome and asked
  the list, so that request was never asked, and the write was merged
  from the old base. On `main` since M1r2.
- **See it again:** `scripts/guix-env python3 -B
  .plans/check-tag-mutations.py --only
  m1r4-review-upload-sync-forgets-a-found-given-up` puts it back, and
  `test_upload_a_sync_asks_again_a_given_up_write_found_landed_before_it`
  fails. Reproduced 2026-12-06.
- **Rule:** a sync asks again every given-up ID the record knows of,
  wherever it is kept; and a rule checked before a restore is checked
  after one too.

## A flag set for a hold must be cleared by every way the hold ends

- **Expected:** a held request that is settled is no longer held.
- **Happened:** the request's own `200`, taken after a crash lost the
  hold's release, settled it and left it held; a save made meanwhile was
  then sent while held.
- **See it again:** `scripts/guix-env python3 -B
  .plans/check-tag-mutations.py --only
  m1r4-upload-held-own-answer-keeps-the-hold` puts it back, and
  `test_upload_a_held_requests_own_answer_showing_the_mark_synced_to_settles_it`
  fails. Reproduced 2026-12-06.
- **Rule:** every path that settles a held request clears the hold.

## `format "%s"` of an integer obeys `print-integers-as-characters`

- **Expected:** `(format "%s" 100)` is `"100"` wherever it runs.
- **Happened:** under a binding of `print-integers-as-characters` it is
  `"?d"`, so a pragma built with it would read `busy_timeout=?d`.
- **See it again:** `scripts/guix-env emacs -Q --batch --eval '(message
  "[%s]" (let ((print-integers-as-characters t)) (format "%s" 100)))'`
  prints `[?d]`. Reproduced 2026-12-07.
- **Rule:** format a number for SQL with `%d`, and bind the print
  variables only around the `prin1` that needs them.

## `file-in-directory-p` is nil when the directory does not exist

- **Expected:** a name under a directory's name is in it.
- **Happened:** it answers nil until the directory exists, so a guard
  that keeps test files out of a place passes before the place is made.
- **See it again:** `scripts/guix-env emacs -Q --batch --eval '(message
  "%S" (file-in-directory-p "/no/such/dir/f" "/no/such/dir/"))'` prints
  `nil`. Reproduced 2026-12-07.
- **Rule:** compare expanded names when the directory may not exist yet.

## A record that outlives the session keeps a stop the session forgot

- **Expected:** making the records durable changes nothing a person sees
  but what a crash loses.
- **Happened:** a new Note whose first request met four lost answers
  stopped in `probing` with no row for `restart`, and none for the
  resume's `dispatch`. In memory a restart cleared it; in SQLite it
  stays, and only forget and enrol recovers the Note.
- **See it again:** `scripts/guix-env sh -c 'cd
  .plans/reviews/2026-11-29/work/m1a-review && P_TIMEOUT=1 emacs -Q
  --batch -l p-kills.el -l p-notsent.el -f p-notsent'` prints `after a
  restart and a save: nodes 0 state probing stopped`. Reproduced
  2026-12-07.
- **Rule:** before a state becomes durable, check that every stop it can
  hold has a way out that the person is told.
- **Since:** the probe and the flag left with the guide's rule 7
  (2026-12-14), so this no longer runs; the rule stands.

## A flag the Notes share makes a combination no one-Note model meets

- **Expected:** a table generated from one Note's model has a row for
  whatever one Note's shell computes.
- **Happened:** two new Notes in a new store; the second enrolled is
  saved first, and its probe's answer sets the server's flag while the
  first is still queued. The flag is set and still `fresh`, since only a
  create's dispatch clears `fresh`. The model's other-Note step sets the
  one and clears the other together. The first Note stops: no row for
  `queued` and `dispatch` (`fresh flag-set mark-unheld`).
- **See it again:** `scripts/guix-env sh -c 'cd
  .plans/reviews/2026-11-29/work/m1a2 && emacs -Q --batch -l
  ../../../../../test/techo-sync-test.el -l p-two-notes.el -f
  p-two-notes'` prints the stop. Reproduced 2026-12-07.
- **Rule:** a fact two Notes share needs a spec with two Notes before
  the shell runs two.
- **Since:** the probe and the flag left with the guide's rule 7
  (2026-12-14), so this no longer runs; the rule stands.

## SQLite keeps a pointer to a bound string, and Emacs moves the string

- **Expected:** `(sqlite-select db "... WHERE id = ?" (list id) 'set)`
  and then `sqlite-next` finds the row whose ID is `id`.
- **Happened:** about once in a thousand reads the row was not found,
  and the Note's record read as absent: a Note stopped with "no row for
  state `creating' and event `nil'", or with its state nil. Emacs binds
  the string's bytes without a copy. A garbage collection between
  `sqlite-select` and `sqlite-next` moves or frees them, and SQLite
  compares with whatever is there. A list read (`sqlite-select` with no
  `'set`) and `sqlite-execute` bind and step in one call, with no
  collection between.
- **See it again:** `scripts/guix-env sh -c 'emacs -Q --batch -l
  .plans/reviews/2026-11-29/work/m1a2/p-gc2.el'` prints up to `176 of
  300 missed`. Reproduced 2026-12-07, Emacs 30.2.
- **Rule:** bind no string to a statement that outlives the call that
  made it. The store's read refuses one
  (`techo-store-test-a-read-binds-no-value`).

## A handler for every condition swallows a stub's `ert-fail`

- **Expected:** a stub that calls `ert-fail` when the code under test
  must not call it fails the test.
- **Happened:** the save hook keeps every signal in
  (`condition-case` with `t`), `ert-fail`'s included, so the test
  passed with the stub called.
- **See it again:** `scripts/guix-env sh -c 'emacs -Q --batch -l
  .plans/reviews/2026-11-29/work/m1b3b/swallowed-ert-fail.el -f
  ert-run-tests-batch-and-exit'`: the first test passes though its stub
  ran; the second, which records the call and asserts after, fails.
  Reproduced 2026-12-10.
- **Rule:** under code that catches everything, a stub records its call
  and the test asserts after.

## A mutant goes equivalent while its text still sits at one site

- **Expected:** a mutant whose match text is still found exactly once
  still breaks the rule it was written for.
- **Happened:** M1c1 put the intent's commit after the place where
  `base-before-write` wrote its early base; the intent's commit then
  wrote the record over it, and the mutant survived. The site check
  passed.
- **See it again:** `scripts/guix-env sh -c 'python3 -B
  .plans/reviews/2026-11-29/work/m1c1/p-old-base-mutant.py'` prints
  that the mutant survives. Reproduced 2026-12-10.
- **Rule:** after a change near a mutant's site, run that mutant, not
  only the site check.

## checkdoc wants an imperative of any verb on a docstring's first line

- **Expected:** a first line that starts "Return" is imperative enough.
- **Happened:** "Return t when the file holds BYTES." is refused:
  `Probably "holds" should be imperative "hold"`. The verb need not be
  first.
- **See it again:** `scripts/guix-env sh -c "emacs -Q --batch -L . -l
  test/techo-lint.el -f techo-lint-batch
  .plans/reviews/2026-11-29/work/m1c2/checkdoc-holds.el"`: five of six
  first lines are refused; the one with "has" passes. Reproduced
  2026-12-10, Emacs 30.2.
- **Rule:** keep third-person verbs off a docstring's first line.

## A turn on the wire that sends nothing ended the pump

- **Expected:** when a Note's turn sends nothing (it stalls or stops),
  the next Note due goes.
- **Happened:** the pump gave one Note one turn. The wire stayed idle
  while a Note was due, `techo-sync-busy-p` said t, and nothing ran the
  pump again until a save, a resume or a poll; the poll is off by
  default.
- **See it again:** `scripts/guix-env sh -c 'cd
  .plans/reviews/2026-11-29/work/m1a3 && emacs -Q --batch -L
  ../../../../.. -l techo-sync-main.el -l
  ../../../../../test/techo-sync-test.el -l p-pump.el -f p-pump'` prints
  `n.org stalled, o.org queued, requests on the wire 0, busy t`.
  Reproduced 2026-12-08.
- **Rule:** a pump runs until a request is out or nothing is due.

## A squash merge makes the next PR of a stack conflict with its own base

- **Expected:** after the first PR of a stack is squash-merged, the
  next one, retargeted to `main`, merges.
- **Happened:** GitHub reports it `CONFLICTING`. Its branch still holds
  the first PR's commits, and `main` holds the same changes as one new
  commit, so the two sides touch the same lines with no shared history.
- **See it again:** stack two branches that edit the same file,
  squash-merge the first PR, then `gh pr view N --json mergeable` on
  the second. Met on #29 (2026-12-10); the fix below ran clean on #33
  and #34 (2026-12-11).
- **Rule:** after each squash, check that `origin/main^{tree}` equals
  the merged branch's tip tree. Then, on the next branch, `gh pr edit N
  --base main` and `git merge -s ours origin/main`, which changes no
  file; check its tree is unchanged, push, and squash-merge it.

## A spec added to a model's tests is a named trace

- **Expected:** one more assertion in `check-tag-nodes.py` changes
  nothing but that suite.
- **Happened:** `make test` failed: `machine traces out of date:
  upload.json`. Every run a spec makes through a model's `trace` is
  exported as a named trace.
- **See it again:** add a `UPLOAD["trace"](...)` call to a test in
  `.plans/check-tag-nodes.py` and run `scripts/guix-env make test`.
  Reproduced 2026-12-11.
- **Rule:** after a new run in a model's specs, `make machine-traces`
  (about 18 minutes), then `make machine-tables`; a table that changes
  is a row the shell must be shown to take.

## A buffer keeps a deleted file's number, and ext4 gives it to the next file

- **Expected:** a buffer is found for a file only if it visits that
  file.
- **Happened:** `buffer-file-number` is recorded at the visit and never
  cleared. A test left a buffer on `/:DIR/a.org` (the fixture killed
  buffers by `file-truename`, which keeps the `/:` prefix); the next
  test's file got the deleted file's inode, and the match by number
  found the stale buffer. `techo-note-buffers` had the same match.
- **See it again:** run the ERT suites with `TMPDIR` on ext4, or on
  GitHub's runner, with the fixture's `file-name-unquote` taken out.
  The container's `/tmp` is tmpfs, which does not reuse a number soon,
  so it passed there. Reproduced 2026-12-12.
- **Rule:** match a buffer by the file its name holds now, and make a
  fixture fail the test that leaves a buffer behind.

## `format-message` curls an apostrophe under a UTF-8 locale

- **Expected:** a logged sentence reads the same everywhere.
- **Happened:** `format-message` (and so `error` and `message`) turns
  the `'` of "server's" into a curved one when `text-quoting-style`
  resolves to `curve`. Texts built with `format` kept the straight
  one, so one run showed both, and five specs failed on CI.
- **See it again:** `scripts/guix-env sh -c 'LC_ALL=C.UTF-8 make test'`
  with `techo-sync--log` on `format-message`. Reproduced 2026-12-12.
- **Rule:** build user text with `format`. The container's C locale
  hides this: CI is the check.

## `nreverse` leaves the old variable holding one cell

- **Expected:** `(list :head (nreverse head) ... (length head))` counts
  every line of the head.
- **Happened:** it counted 1. `nreverse` reverses in place and the old
  variable then names the last cell, so a Note file with two comment
  lines above its drawer had the drawer's last line read as body.
- **See it again:** `scripts/guix-env emacs -Q --batch --eval '(let ((h
  (list "a" "b"))) (princ (list (nreverse h) (length h))))'` prints
  `((b a) 1)`. Reproduced 2026-12-12.
- **Rule:** after `nreverse`, use only its value. Where the list is
  read again, use `reverse`. A spec with one item cannot see this:
  give a list two.

## A checker kept in a scratch folder reads the checkout it sits in

- **Expected:** the mutant site checker, run from a worktree's root,
  checks that worktree's mutant lists.
- **Happened:** it printed the main checkout's count. It finds the
  repository from its own path (`parents[5]`), not from where it runs.
- **See it again:** from a worktree with more mutants than `main`,
  `python3 -B /home/kishu/src/techo.el/.plans/reviews/2026-11-29/work/m1d1/sites.py`
  prints `main`'s count. Reproduced 2026-12-12 (613 for a tree of 622).
- **Rule:** a helper finds its tree from the working directory, and
  prints the count it checked, to be read against the tree's own.

## The container passes no environment variable in

- **Expected:** `X=seen scripts/guix-env sh -c 'echo $X'` prints `seen`,
  and a script in a sibling scratch folder can be run by its path.
- **Happened:** it prints nothing: only `TERM`, `COLORTERM` and `LANG`
  pass, and the container sees no folder but the checkout it starts in.
- **See it again:** from a worktree with a scratch folder
  `m1d3c` beside it, `X=seen scripts/guix-env sh -c 'echo "X=[$X]"; ls
  ../m1d3c' < /dev/null` prints `X=[]` and "No such file or directory". Reproduced
  2026-12-13.
- **Rule:** pipe a scratch script in on stdin, or copy it into the
  tree, and put its parameters in what is piped, not the environment.

## A model helper that loads a model builds in its own namespace

- **Expected:** `CREATE["upload_handoff"](c)`, called from a spec, gives
  a client of the spec's own `UPLOAD["Client"]`.
- **Happened:** it is another class. The helper loads the upload model
  with `run_path`, a third namespace, so the trace export neither
  watches steps from its objects nor turns their values into plain
  data.
- **See it again:**
  `scripts/guix-env sh -c 'cd .plans && python3 -B -c "from runpy import run_path; T=run_path(\"check-tag-nodes.py\"); C,U=T[\"CREATE\"],T[\"UPLOAD\"]; c=C[\"trace\"](\"capture\",\"connect\",\"dispatch\",\"serve 1\",\"deliver 1\").client; print(isinstance(C[\"upload_handoff\"](c).client,U[\"Client\"]), isinstance(C[\"upload_handoff\"](c,U).client,U[\"Client\"]))"' < /dev/null`
  prints `False True`. Reproduced 2026-12-13.
- **Rule:** build a named run's start in the namespace the spec drives:
  pass it to the helper.

## checkdoc reads a later verb in a docstring's first line as the first

- **Expected:** a first line that opens with an imperative verb passes
  checkdoc, whatever verbs follow it.
- **Happened:** `"Return why RECORD's Note holds back its item."` is
  refused: "Probably "holds" should be imperative "hold"". With
  `reaches` in the same place it passes.
- **See it again:** give two functions those first lines and run
  `techo-lint-batch` ([techo-lint.el](../test/techo-lint.el)) on the
  file: one complaint, for `holds`. Reproduced 2026-12-13.
- **Rule:** when checkdoc names a verb that is not the first word,
  reword the clause; do not make the later verb imperative.

## A timing spec counts a garbage collection as large as the whole session

- **Expected:** `techo-lb-scan-2000-notes-in-chunks-with-no-mode-hook`
  times the scan's worst chunk, so adding specs to another suite cannot
  fail it.
- **Happened:** it failed three times running on CI once M2a1a added
  1,200 lines of shell specs, and passed in the container. One
  collection fell in a chunk, and a collection costs as the session's
  heap, every suite loaded.
- **See it again:** with every suite of `make test` loaded, time the
  scan as the spec does: worst chunk 64 ms, 42 ms of it one collection;
  with `gc-cons-threshold` at `most-positive-fixnum`, 4 ms. Reproduced
  2026-12-14.
- **Rule:** a spec that bounds a pause binds `gc-cons-threshold` high
  around what it times, or the bound measures the suite's size.

## A mutation suite's scratch copy lacks a file its checks load

- **Expected:** a mutation suite that ran yesterday runs today, when
  no mutant and no file it lists changed.
- **Happened:** the machine suite's baseline failed once the trace
  export began running the feed contract's excused specs: some load
  `check-feed.py`, which the suite's `FILES` did not list, so the
  scratch copy had no such file.
- **See it again:** drop `.plans/check-feed.py` from `FEED` in
  [check-machine-mutations.py](check-machine-mutations.py) and run it
  with `--only negation-ignored`: the baseline fails in
  `feed_export`. Reproduced 2026-12-15.
- **Rule:** a suite's `FILES` lists every file its checks load,
  through every import; a check that starts loading a new file adds
  it there in the same change.

## A mutant loses its site when another slice moves its line

- **Expected:** a slice that runs only the mutation suite of the file
  it changed leaves the other suites able to run.
- **Happened:** M2a2 added a line after `(techo-sync--restore-learned)`
  in `techo-sync.el`. The store suite's mutant `holds-after-the-sync`
  matched that call with its closing parentheses, so it had no site,
  and the store suite would stop at it. Only the shell suite ran for
  M2a2.
- **See it again:** at commit `c5aa60a`,
  `python3 -B .plans/check-store-mutations.py --only holds-after-the-sync`
  stops with "expected one mutation site". Reproduced 2026-12-15 (the
  site counted 0).
- **Rule:** a slice that changes a file runs a quick pass (`--quick`)
  of every mutation suite that mutates that file, not only its own.

## A mutant's output need not be UTF-8

- **Expected:** the mutation runner judges every mutant, whatever its
  check prints.
- **Happened:** a whole shell run died after 8421 s with
  `UnicodeDecodeError: 'utf-8' codec can't decode byte 0xf5`, and wrote
  no record. A mutant made a spec print raw bytes, and the runner read
  the check's output as strict UTF-8. The quick runs passed: they run
  only the specs the record names for each mutant.
- **See it again:** take `errors='replace'` out of `run_check` in
  [mutation_runner.py](mutation_runner.py) and make the whole run.
  Seen once, 2026-12-16; the mutant was not named by the crash.
- **Rule:** a runner that captures another program's output decodes
  it with `errors='replace'`.

## `this-command` is set inside the command that asks

- **Expected:** a test for "a command is under way" lets the
  person's own command write.
- **Happened:** `techo-sync--busy-p` reads `this-command`, which is
  the command itself while it runs, so `C-u M-x techo-sync-resolve`
  on a Note open in a buffer was always held.
- **See it again:**
  `python3 -B .plans/check-shell-mutations.py --only take-busy-by-its-own-command`
  fails `techo-sync-test-take-theirs-writes-the-reviews-version`.
  Reproduced 2026-12-16.
- **Rule:** a check of `this-command` excepts the one command that
  makes it, by name, and nothing else.

## A mutant's site matches a more deeply indented copy of its line

- **Expected:** a new line of code leaves every older mutant with
  its one site.
- **Happened:** a mutant's site is a substring. A new line that
  repeats an older mutant's line at a deeper indent contains that
  site, so the mutant has two and the suite stops at it.
- **See it again:** append the line the mutant
  `resolve-save-not-the-file` replaces to `techo-sync.el`, with more
  leading spaces (a comment will do), and run
  `python3 -B .plans/check-shell-mutations.py --only resolve-save-not-the-file`:
  "expected one mutation site in techo-sync.el, found 2". Reproduced
  2026-12-16.
- **Rule:** after adding code, run the quick pass: it counts every
  mutant's sites.

## A Note that no longer stops joins a later trip's exact wire list

- **Expected:** ending a Note's hold in a review, not a stop,
  changes only the trip that Note is made in.
- **Happened:** a stopped Note sends nothing at a restore; one in
  review is stepped. Its node read landed inside another Note's
  exact wire list, in a later trip of the round trip.
- **See it again:** in `test/techo-e2e.el`, drop the
  `("GET" "/v1/nodes/ID" 404)` of same.org from the `restore-keys`
  trip's wire list and run `make check-e2e` on the host: it fails
  right after "same.org: 404 not_found". Reproduced 2026-12-16.
- **Rule:** when a change ends a stop, look for that Note in the
  later trips' exact wire lists.

## A stopped clock never reaches a command's deadline

- **Expected:** stubbing `float-time` in a spec freezes only the
  arithmetic under test.
- **Happened:** a command that waits for the server loops until
  `float-time` passes a deadline. With the clock stopped and a
  request out on the fake wire it never returns; under a mutant the
  runner times out and calls the run invalid.
- **See it again:** in `test/techo-sync-test.el`, wrap a spec that
  calls `techo-sync-keys` in `techo-sync-test-down` (the stopped
  clock) instead of `techo-sync-test-down-real` and run it alone
  under `timeout 40`: it is killed at 40 s, where the real clock
  passes in 11 s. Reproduced 2026-12-17.
- **Rule:** a spec that runs a command which waits for the server
  keeps the real clock.

## `rename-file` can replace a file that appears at the target

- **Expected:** `(rename-file FROM TO nil)` never replaces a file at
  TO.
- **Happened:** Emacs 30.2 asks `renameat2` with `RENAME_NOREPLACE`,
  which refuses atomically. Where the file system refuses that call
  (NFS, CIFS, FUSE without it), Emacs checks TO and then calls plain
  `rename`, which replaces a file made between the two.
  `add-name-to-file` is one `link` call and refuses.
- **See it again:** on the host, with the container's Emacs first on
  `PATH`, in a new directory: `echo MINE > c`, then `strace -f -o
  /dev/null -e inject=renameat2:error=EINVAL -e
  inject=rename:delay_enter=3000000 emacs -Q --batch --eval
  '(rename-file "c" "d" nil)' &`, then `sleep 1.5; echo OTHER > d;
  sleep 5; cat d`: it prints MINE, and OTHER is lost. With
  `add-name-to-file` and `inject=linkat:delay_enter=3000000`, `d`
  keeps OTHER and Emacs signals `file-already-exists`. Reproduced
  2026-12-17.
- **Rule:** move a person's file by a second name and an unlink,
  never by `rename-file`.

## A fixture made to fit the code hides what the code does to real files

- **Expected:** "a change of state writes the same bytes" holds for
  every Note.
- **Happened:** the write added `:TECHO_TAGS: []` to any file made
  by enrolment, and emptied an open buffer's undo list. The specs
  and the round trip built their Notes with that line already in
  place, "so a change of state only writes the same bytes", and
  passed. A read-only review found it by trashing a Note made the
  way a person makes one. Reported by M2d1's reviewer, 2026-12-17;
  the fix writes nothing, and the fixtures are now made by
  enrolment.
- **Rule:** a fixture is made the way a person makes the thing. One
  shaped so that a claim holds is evidence of nothing.

## `file-attributes` signals where `file-exists-p` answers nil

- **Expected:** asking about a name in a directory that cannot be
  searched answers nil either way.
- **Happened:** on Emacs 30.2 `file-exists-p` answers nil and
  `file-attributes` signals `permission-denied`.
- **See it again:** `d=$(mktemp -d); mkdir $d/u; chmod 000 $d/u;
  emacs -Q --batch --eval '(princ (list (condition-case e
  (file-attributes "'$d'/u/n.org") (error (car e))) (file-exists-p
  "'$d'/u/n.org")))'` prints `(permission-denied nil)`. Reproduced
  2026-12-18.
- **Rule:** judge the directory, searchable and readable, before
  asking about a name in it.

## One timeout voids a whole mutation run

- **Expected:** a whole mutation run that shares the machine with
  other checks only takes longer.
- **Happened:** the runner calls a check that passes its time limit
  invalid, "not evidence", and stops. With the kill sweep's runs on
  the same machine one shell mutant's check passed 300 s, four
  hours in; the run wrote no record, and the suites after it never
  started. Alone, that mutant is killed in under four minutes.
- **See it again:** run `make mutation-records` and `make
  check-e2e-kills` side by side. Seen 2026-12-18.
- **Rule:** a whole mutation run has the machine to itself; start
  nothing else that uses its cores until its exit line.

## A hand-built queue step orphans its node when a record is left out

- **Expected:** a unit step for the queue core needs only the
  record of the node it steps.
- **Happened:** a node with no record is lost, so a step that
  leaves a move into P queued orphans its own node, and the take
  stops: the table goes to `idle`, the core to `review`.
- **See it again:** in a `techo-queue-test` spec, take `resolve`
  on a review holding a queued move into "P", with no record for
  "P" in the context: "their records differ; nothing was changed".
  With P's record it is taken. Reproduced 2026-12-18.
- **Rule:** give a hand-built step the record of every node its
  steps wait on.

## A trace step of an event another step raised shows the world before

- **Expected:** a named step's records are the ones its event is
  judged on.
- **Happened:** the export logs an `orphaned` step from the world
  before the step that raised it, where the node waited on is not
  yet lost or cancelled. On those records each of the four
  orphans stops; on the records the raising step left, each is
  taken.
- **See it again:** in `test/techo-queue-trace-test.el`, give an
  `orphaned` step its own `records` in place of
  `techo-queue-trace-test-records-after`: "No rule of the queue
  for this: orphaned, idle". Reproduced 2026-12-18.
- **Rule:** an event one step raises on another node is replayed
  on the records the raising step left.

## The mutation runner filled /tmp with scratch copies

- **Expected:** a mutation run needs room for a few copies of
  the suite at a time.
- **Happened:** the runner kept every mutant's copy until the run
  ended. A shell copy is 5.7 MB with its traces; 1,207 of them
  make 6.9 GB, more than the container's 6.3 GB `/tmp`, and the
  quick run died of a full disk.
- **See it again:** in `.plans/mutation_runner.py`, drop the
  `shutil.rmtree` at the end of `judge` and judge two mutants of
  a toy suite: both copies are still in the scratch directory.
  Reproduced 2026-12-19.
- **Rule:** a runner removes each scratch copy once its mutant
  is judged.

## An enrolment in a narrowed buffer put a second drawer mid-file

- **Expected:** a command that reads a visited buffer reads the
  file's whole text.
- **Happened:** `buffer-substring` and `goto-char (point-min)`
  worked inside the narrowing. Enrolment saw no drawer, put one
  before the narrowed heading, and the next save sent it as body
  text.
- **See it again:** in `techo-sync-enrol`, drop the
  `save-restriction` and `widen` and run
  `techo-sync-test-enrolment-in-a-narrowed-buffer-takes-the-whole-file`.
  Reproduced 2026-12-19, against M3b1's code.
- **Rule:** a command that reads or edits a visited buffer's
  whole text widens first.

## A cancel judged the latest save, not the file

- **Expected:** a cancel that has nothing to write changes
  nothing.
- **Happened:** a refused move's line was put back on disk by
  another program. Cancel had nothing to write, so it never read
  the file; the latest save still named the refused parent, and
  the move was sent again at once after "cancelled".
- **See it again:** in `techo-sync--cancel-move`, judge the file
  only when a write is needed, and run
  `techo-sync-test-a-cancel-takes-a-line-put-back-on-disk`.
  Reproduced 2026-12-19 by the second review.
- **Rule:** a command that answers for a file reads the file, not
  the record's memory of it.

## A line Techo wrote was sent as the person's move

- **Expected:** a parent line the client writes on the server's
  word is never the person's wish.
- **Happened:** the server's parent was taken in a review and
  written into the file. The server was then restored to the
  base. The request compared the file with that base, found a
  parent change, and sent a move that re-made what the restore
  had erased.
- **See it again:** in `techo-sync--settle-facts`, drop the
  `:taken` test and run
  `techo-sync-test-a-taken-parent-is-not-sent-as-a-move-after-a-restore-erased-it`.
  Reproduced 2026-12-20 by the second review.
- **Rule:** where the client writes the server's value into a
  file, the base it is later compared with must hold that value,
  or the request must say the value was taken.

## A buffer edit from offsets landed in a narrowed buffer, again

- **Expected:** an edit worked out on a file's whole text changes
  those bytes.
- **Happened:** `techo-sync--change-buffer` counted from
  `point-min` in a buffer narrowed to the Task. Forget deleted
  eighteen characters of the body, left the heading managed,
  and the next save sent the cut body. The same fault as the
  enrolment trap above, in new callers.
- **See it again:** in `techo-sync--change-buffer`, drop the
  `widen` and run
  `techo-sync-test-forget-at-a-heading-never-synced-when-narrowed`.
  Reproduced 2026-12-20 by the second review.
- **Rule:** one function edits a buffer from offsets. It widens,
  and checks the buffer holds the text the offsets came from.

## A hand-off rebuilt the record from a list and dropped a new key

- **Expected:** a mark that holds a node survives the create's
  `201`.
- **Happened:** twice in one slice. `:shape` was lost, so a
  Task would have been read as its whole file; then `:missing`,
  so a deleted Task's edit was sent.
- **See it again:** take `:missing` out of
  `techo-sync--hand-off-keys` and run
  `techo-sync-test-a-hand-off-carries-every-mark-that-holds-a-node`.
  Reproduced 2026-12-20 by the second review.
- **Rule:** a record is rebuilt from one named list, and a spec
  derives what must be on it from the code that reads the marks.

## A test's clean-up deleted the working tree

- **Expected:** a spec deletes the temporary directory it made.
- **Happened:** three test macros ran `(delete-directory
  default-directory t)` at unwind. A spec killed its buffer,
  `*scratch*` became current, and its `default-directory` was the
  checkout. Every file in the worktree went; the container shares
  only that directory, so nothing else did.
- **See it again:** in a scratch copy of the tree at `d02920e`, a
  spec in `techo-sync-test-session` that runs `switch-to-buffer`
  on a new buffer and kills it. Reproduced 2026-12-22: sixteen
  entries before, none after.
- **Rule:** clean-up deletes a path it holds in a variable of its
  own, never `default-directory` or a relative name.

## A record read after `techo-sync--acknowledge` had already changed

- **Expected:** words chosen from a record say how it stood
  before the write was agreed.
- **Happened:** `techo-sync--acknowledge` changes the record it
  is given in place, so "was the file at its agreed bytes?" asked
  after it was always yes.
- **See it again:** move the judgment below the acknowledgment in
  the feed write and run
  `techo-sync-test-taking-a-type-over-an-unsent-edit-says-it-is-gone`.
  Seen by the builder, 2026-12-22.
- **Rule:** judge on a record before the call that agrees it.

## Org's export copy carried a read-only property

- **Expected:** `org-export-as` works on a buffer with read-only
  text.
- **Happened:** Org's copy keeps text properties, and Babel's
  rewrite of source blocks in it failed with `text-read-only`.
- **See it again:** take `techo-sync--export-unprotected` off
  `org-export-before-processing-functions` and run
  `techo-sync-test-an-export-of-a-protected-buffer-goes`.
  Reproduced 2026-12-22 by the second review.
- **Rule:** a text property Techo puts on is stripped from every
  copy Org or the kill ring makes.

## Emacs's JSON does not write back all it reads

- **Expected:** `json-serialize` of `json-parse-string` gives the
  same value.
- **Happened:** `{"a":1,"a":2}` is written `{"a":1}`, silently;
  `1e2` reads as `100.0`, `-0` as `0`, `1.50` as `1.5`; arrays
  nested 51 deep parse and then fail "Maximum JSON serialization
  depth exceeded"; a lone surrogate escape raises
  `json-invalid-surrogate-error`.
- **See it again:** Emacs 30.2, `(json-serialize (json-parse-string
  "{\"a\":1,\"a\":2}" :object-type 'alist))`. Reproduced
  2026-12-23.
- **Rule:** JSON a person or another client wrote is sent only
  when its text round-trips; otherwise it is refused and kept
  (`techo-note--contact-read`).

## The kill trip's check read a right request as unmerged

- **Expected:** a `PUT` sent again after a `412` with the same
  body as the refused one means the merge was skipped.
- **Happened:** the head had moved only in a Contact's props.
  The merged `PUT` rightly leaves props out, so its body is the
  refused one's, byte for byte, and `test/check-e2e.py` failed
  the trip: "sent again on the head, unmerged".
- **See it again:** M3d8's merge kill trip with its Contact
  phase changing props alone on the other device. Reproduced
  2026-12-23 by the builder's first run and read in the harness
  by the review.
- **Rule:** a kill trip's merge phase changes a body line on
  both sides; a merge that only takes what the write leaves out
  is checked by a unit spec.

## A search for a name matched a random ID

- **Expected:** `(search-forward "Ada")` in a test finds the
  heading "* Ada".
- **Happened:** `case-fold-search` is t, and the file's new
  UUID held "ada". Point stopped in the ID line, the test
  failed in CI and passed on every run here.
- **See it again:** a buffer of `:ID: 0193ada2-1` and then
  `* Ada`; `(search-forward "Ada")` ends on line 1. Reproduced
  2026-12-23.
- **Rule:** a test searches for text a random ID cannot hold:
  the heading's stars, a space, a line start.

## A breakage's site left the code and no gate said so

- **Expected:** the breakages in `check-e2e-breakages.py` plant
  their faults at every milestone's exit.
- **Happened:** M3d2 and M3d5 reworded four sites. A slice's
  gate never loads the harness, so it stopped at M3d's exit, in
  two seconds: "expected one mutation site in techo-sync.el,
  found 0". One of the four had also planted a wrong hash
  since M3c5, and was caught at the first point for that.
- **See it again:** at `cf71db5`, `make check-e2e-breakages`.
  Reproduced 2026-12-23.
- **Rule:** a breakage is re-pointed in the slice that moves
  its site, and read for where it is caught, not only that it
  is.

## A test asserted a count, and zero is true

- **Expected:** `(should (techo-sync-test-told "..."))` fails
  when the person was told nothing.
- **Happened:** the helper returns how many lines matched, and
  0 is non-nil in Elisp. Ten new assertions in M3e2 and one
  from an earlier slice passed whatever the code did; a mutant
  that survived the quick run showed it.
- **See it again:** `(ert-deftest z () (should 0))` passes.
  Reproduced 2026-12-24.
- **Rule:** assert a count with a comparison, `(< 0 ...)` or
  the told-once helper; a surviving mutant is read before it is
  called equivalent.

## A `let` around `url-retrieve` did not stop a redirect

- **Expected:** binding `url-max-redirections` to 0 around
  `url-retrieve` stops url.el following a redirect.
- **Happened:** url.el reads the variable in the request's
  buffer when the answer comes, after the `let` has ended. On a
  `307` it sent the `POST` again, body and all, to the host
  `Location` named. Setting it buffer-locally after
  `url-retrieve` returns stops that, but not an answer taken
  while a large body is still being written on a reused
  connection: that one reads the `let`. Both are needed.
- **See it again:** `.plans/check-shell-mutations.py --only
  url-redirect-followed`, and `url-redirect-followed-mid-body`:
  each mutant removes one and its own test fails. Reproduced
  2026-12-24.
- **Rule:** a variable a library reads in a callback is set in
  the buffer the callback runs in; a mutant holds each window.

## A mutant killed under `ert-info` was called an error

- **Expected:** a mutant whose one failing test fails an
  assertion is `killed`.
- **Happened:** ERT prints `Info:` lines between `condition:`
  and the condition when the test is inside `ert-info`. The
  runner read the condition only on the next line, found none,
  and said "killed only by an error, not an assertion": the
  whole gate failed, twice, after eighteen minutes each. The
  first fix was a guess at the cause.
- **See it again:** `test_ert_info_lines_hide_no_condition` in
  `.plans/check-mutation-runner.py`, run against the runner of
  `2f594a5`. Reproduced 2026-12-25.
- **Rule:** the runner skips `Info:` lines now. A gate's failure
  is reproduced with the runner's own parser before the gate is
  run again.

## A test helper that answers until nothing is out never ended

- **Expected:** a mutant's test run ends, killed or not.
- **Happened:** a helper answered every request out with the
  same state until none was left. Under the mutant
  `archive-asked-before-f-is-saved` that answer never satisfied
  the wish, so the client asked again, for ever. An ad hoc
  mutation run with no timeout held one Emacs at full CPU for
  fourteen hours, and the builder waiting on it.
- **See it again:** take the bound out of the helper `take` in
  `techo-sync-test-an-undone-archive-s-copy-holds-the-heading`
  and run it under that mutant. Seen 2026-12-25 to 26.
- **Rule:** a helper that loops on what is out stops after a
  fixed number of answers and fails. An ad hoc run gives every
  subprocess a timeout. An agent past its expected time is
  looked at, not waited for.

## A frozen mutant's site left the code, and no gate said so

- **Seen at M3e's exit (2026-12-26):** the canary stopped at
  `queue-effects-swapped: expected one mutation site in
  techo-machine.el, found 0`. M3e3 had added `(not took-landing)`
  to the queue table's rows for a `not-found` answering a request
  that is out; five mutants of `check-machine-mutations.py` still
  held the old text.
- **Why nothing said so:** the frozen suites are the canary's, and
  the canary runs once a milestone. The runner stops at the first
  stale site, so one run names one of five.
- **The same shape as**
  [a breakage's site](#a-breakages-site-left-the-code-and-no-gate-said-so),
  which `check-slice` checks by its sites alone.
- **Since 2026-12-27** `check-slice` runs `make check-frozen-sites`:
  each frozen mutant's one site, and no mutant. A slice that
  changes a row a mutant holds fails its own gate, and names it.

## Emacs 31 does not make a missing `auth-source` file

- **Expected:** `auth-source-search :create t` returns an entry whose
  `:save-function` makes the file `auth-sources` names, as on Emacs 30.2.
- **Happened:** on Emacs 31.1 the entry has no `:save-function`, and
  nothing is saved. The new option `auth-source-ignore-non-existing-file`,
  default t, leaves out a file that is not there. A first login with no
  such file said "The key could not be stored in auth-source" and revoked
  its key. The pinned container has 30.2, so no gate met it.
- **See it again:** on 31.1, with `auth-sources` a file that does not
  exist, call `(auth-source-search :max 1 :create t :host "h" :port "80"
  :user "u" :secret "s")` and look for `:save-function`. With the option
  nil it is there. Reproduced 2026-12-30.
- **Rule:** `techo-sync--key-save` binds the option to nil around its
  `:create` search. Emacs 30 has no such variable, so it is declared
  special with a bare `defvar` first.

## A backoff's timer outlives its test and pumps in a later one

- **Expected:** a spec's session ends with the spec, so a later spec sees
  only its own requests.
- **Happened:** a backoff arms a one-shot `techo-sync--pump-timer` that
  `techo-sync--close` does not cancel. One armed for 30 s by
  `techo-sync-test-backoffs-of-the-mark` came due, on a busy machine, in
  the `sleep-for` of
  `techo-sync-test-links-writes-no-file-changes-no-record-sends-nothing`,
  and sent the replay page that was due there. Alone, or on a quiet
  machine, it passed.
- **See it again:** take the `cancel-function-timers` line out of
  `techo-sync-test-session`. In one Emacs run the first spec, spin
  without waiting until just under 30 s have passed, then run the second:
  28 of 200 failed, with starts spread over the 0.8 s around that mark.
  Reproduced 2026-12-30 on Emacs 30.2.
- **Rule:** `techo-sync-test-session` cancels every pump timer as it
  starts. When a spec fails only in the suite or under load, look at
  `timer-list` for timers an earlier spec armed.

## A timer armed by a timer waits out a long `sleep-for`

- **Expected:** a script that starts work run in pieces, each piece a
  timer that arms the next (`techo-pieces.el`), can wait for it with one
  `(sleep-for 2)`.
- **Happened:** in batch Emacs 30.2, one piece of 20 ran in the 2.00 s. A
  timer armed from inside a timer does not run during the same long
  `sleep-for`, nor during one long `accept-process-output`. 200 sleeps of
  0.01 s ran all 20.
- **See it again:** put this in a file and load it with
  `scripts/guix-env emacs -Q --batch -l FILE`, FILE inside the repository.
  It prints 1, then 1, then 20:

  ```elisp
  (defvar ran 0)
  (defun piece ()
    (setq ran (1+ ran))
    (when (< ran 20) (run-at-time 0.005 nil #'piece)))
  (dolist (wait (list (lambda () (sleep-for 2))
                      (lambda () (accept-process-output nil 2))
                      (lambda () (dotimes (_ 200) (sleep-for 0.01)))))
    (setq ran 0)
    (run-at-time 0.005 nil #'piece)
    (funcall wait)
    (message "%d of 20 ran" ran)
    (cancel-function-timers #'piece))
  ```

  Reproduced 2027-01-01 in the container.
- **Rule:** a script that waits for timer-driven pieces waits in a loop of
  short sleeps, with a limit on the loop.

## Emacs 30.2 reads only the first 16,384 bytes of a `/proc` file

- **Expected:** `insert-file-contents` of `/proc/self/mountinfo` inserts
  the whole table, or signals.
- **Happened:** on Emacs 30.2 it returned the first 16,384 bytes and said
  nothing. A network mount past that point would have been missed, and the
  directory taken for a local one. Emacs 31.1 read the same file whole.
- **See it again:** of `/proc/self/smaps`, the first prints 16384, the
  second more (20211):

  ```sh
  scripts/guix-env sh -c 'emacs -Q --batch --eval "(with-temp-buffer (insert-file-contents-literally \"/proc/self/smaps\") (princ (buffer-size)))"; cat /proc/self/smaps | wc -c'
  ```

  Reproduced 2027-01-01 in the container, Emacs 30.2.
- **Rule:** read a `/proc` file in parts, by offset, until a part is empty
  (`techo-tree--read-whole`).

## Setting `journal_mode` in EXCLUSIVE mode keeps a SHARED lock

- **Expected:** setting pragmas before `BEGIN EXCLUSIVE` locks nothing.
- **Happened:** `PRAGMA journal_mode=MEMORY` reads the file. After
  `PRAGMA locking_mode=EXCLUSIVE` the SHARED lock of that read stays, and a
  second Emacs's `BEGIN EXCLUSIVE` failed with "database is locked", though
  nobody had begun anything. In the other order it was free.
- **See it again:** put this in a file and load it with
  `scripts/guix-env emacs -Q --batch -l FILE`, FILE inside the repository.
  It prints `locked`, then `free`:

  ```elisp
  (dolist (pragmas '(("locking_mode=exclusive" "journal_mode=memory")
                     ("journal_mode=memory" "locking_mode=exclusive")))
    (let* ((file (make-temp-file "lock")) (db (sqlite-open file)))
      (dolist (pragma pragmas) (sqlite-execute db (concat "PRAGMA " pragma)))
      (with-temp-buffer
        (call-process
         (expand-file-name invocation-name invocation-directory) nil t nil
         "-Q" "--batch" "--eval"
         (prin1-to-string
          `(let ((db (sqlite-open ,file)))
             (sqlite-execute db "PRAGMA busy_timeout=0")
             (princ (condition-case nil
                        (progn (sqlite-execute db "BEGIN EXCLUSIVE") "free")
                      (error "locked"))))))
        (message "%s" (buffer-string)))
      (sqlite-close db)))
  ```

  Reproduced 2027-01-01 on Emacs 30.2 and SQLite 3.39.3.
- **Rule:** set `journal_mode` before EXCLUSIVE mode
  ([identity.md](identity.md#the-owner-locks)).
