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
