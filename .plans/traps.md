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
