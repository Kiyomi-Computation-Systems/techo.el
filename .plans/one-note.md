# One Note, end to end

Status: **proposed**. Slice 0k of [M0](m0.md): the thin slice. An
imperative shell around slice 0j's tables ([machines.md](machines.md)),
run against a real Techo server at the pin (`6c2d7a1` since slice M1r1;
built at `453cf48`; [server_pin.py](server_pin.py)).

## What it is

A Note file goes to the server and back:

- **Log in** once; the key is kept in `auth-source`, and a later session
  uses it instead of logging in again.
- **Enrol** one Org file: it gets a Techo drawer with a new ID.
- **A save creates it**; a later save replaces it.
- **Poll** `/v1/changes`; a newer version is written into the file, if
  the file is closed and has no local edit.
- **Stop with a message** on a 412, a refusal, or anything else this
  slice does not handle.

For each event the shell works out the facts, asks `techo-machine-step`
for the next state and effects, writes the effects into the Note's
record and sends the one request a send effect names. The answer comes
back as the next event. **The tables decide every step.** Around them
the shell keeps a few rules of its own, each named below: it waits
longer between resends of a create that got no answer, blocks an ID found
in two files, decides a remote write again just before it lands, and
refuses to send what url.el would leak.

**A step is taken whole or not at all.** All the events of one save
(body, title, tags) are worked out first and kept together; if any has no
row, none is kept. A stop changes nothing in the record but its own mark.

**A local edit** is the file's projection now against the projection
recorded at the last agreement with the server: one function on both
sides. So a server value that only normalises differently (a body with no
final newline, a title with spaces at its ends) is written into the file
in Org's form and sends nothing back. When the person does edit, the
replace sends the file's projection, as [body-contract.md](body-contract.md#normal-values)
says: the trimmed title and the final newline go with the next content
write.

## Files

| File | What it holds |
|---|---|
| [techo-sync.el](../techo-sync.el) | The shell: facts, effects, steps, the wire, saves, enrolment, login, the feed |
| [techo-http.el](../techo-http.el) | One transport interface; url.el and curl behind it; what may be sent, and redaction |
| [techo-note.el](../techo-note.el) | A Note file to a node value and back; strict UTF-8; the worker's write |
| [techo-store.el](../techo-store.el) | The records, in memory, behind the functions M1's SQLite store will take |
| [techo-sync-test.el](../test/techo-sync-test.el), [techo-http-test.el](../test/techo-http-test.el), [techo-note-test.el](../test/techo-note-test.el) | Unit specs: a fake transport for the shell, url.el against a loopback server written in Emacs; part of `make test` |
| [techo-e2e.el](../test/techo-e2e.el), [check-e2e.py](../test/check-e2e.py) | The round trip in batch Emacs, and the harness that builds and starts the server; `make check-e2e` (host) |
| [check-shell-mutations.py](check-shell-mutations.py), [check-e2e-breakages.py](check-e2e-breakages.py) | Mutants of the unit specs; deliberate breakages of the round trip |

**Ported, not re-derived.** `techo-note.el` takes the Note parts of
[body-contract.el](body-contract.el) (`techo-body-project`,
`techo-body-inject` and the helpers they call) and of
[local-boundary.el](local-boundary.el) (`techo-lb-decode`,
`techo-lb-read-text`, `techo-lb-write-file`, `techo-lb-buffers`). The
login and the key come from [identity-shell.el](identity-shell.el)
(`techo-shell-login-outcome`, `techo-shell-key-save`,
`techo-shell-key-read`, `techo-shell-plaintext-target`). Each function
names its source. A spec holds the Note port to the prototype: same value,
same refusal, or a slice limit the prototype accepts; another holds it on
text in every script, byte for byte.

## The round trip, step by step

What `make check-e2e` sends, in order, with Latin, CJK, an emoji and a
combining sequence in every title and body.

1. **Log in.** `POST /v1/login` (email, password, key name) → `201` and
   the key. `GET /v1/account` with it → the account ID. The key goes to
   `auth-source` (host, port, user = the key's ID), from the command the
   person ran, never from a network callback, and is believed only when
   read back. `GET /v1/changes/latest` → where the feed ends now.
2. **A later session.** The stored key is read and checked with
   `GET /v1/account`: no new key. Only a refused key (`401`) or none at
   all asks for the password.
3. **Enrol.** `M-x techo-sync-enrol` checks the file first; then puts a
   drawer with a new version 7 ID after the comment lines. Nothing is
   sent.
4. **The first save.** `after-save-hook` reads the file's bytes,
   projects them and feeds `capture` (`empty` → `queued`). The flag is
   fresh, so dispatch probes: `GET /v1/requests/{a fresh ID}` →
   `404 unknown_request`, which sets the flag. Then the create:
   `PUT /v1/nodes/{id}` with `If-None-Match: *` and its
   `Techo-Request-Id` → `201` with the echo → `established`. The base,
   the save, the agreement and the tag acknowledgment go to the upload
   machine, `idle`.
5. **A later save.** `save` → dispatch → `PUT /v1/nodes/{id}` with
   `If-Match: "1"` (from the base's JSON revision) and a new request ID →
   `200` with the echo → `idle` at revision 2.
6. **A remote edit.** The file is closed; another device writes.
   `GET /v1/changes?after=CURSOR&limit=50` → three items, all ours but
   the last. The newest node is past our base and its `snapshot` is too,
   so `GET /v1/nodes/{id}`. Just before the write the shell decides
   again, from the record as it is then: no local edit, no request out,
   the same save as when the item was decided, and the file's bytes those
   last agreed. Then the worker's write (temporary file, fsync, re-check,
   rename, directory sync, no hook); then the base and the agreement
   move, then the cursor.

## The stops

**On a Note** (the record keeps a message; `M-x techo-sync-resume`
carries it on):

| What | Why it stops |
|---|---|
| No row for the state and event | `techo-machine-no-transition`; the message names machine, state, event and facts |
| A row whose value the slice cannot work out | a base, an outcome, a tag acknowledgment, given-up IDs or a refusal from any answer but our latest request's own |
| A row asking for a read this slice does not send | a final `412` → `checking` and `send-get`: the step is taken, the read is not sent |
| A state the slice does not carry on from | `stalled` (a `401`, or a budget of 4 requests spent), `dead`, `stopped`, `review`, `handoff`, `merging`, `fetching`, `looking` |
| An answer no event names | e.g. `415`, `428`, `502` |
| A `201` or `200` with no revision | not taken |
| A request the transport refuses | a URL or header that is not ASCII, a body that is not UTF-8 bytes; url.el while `url-debug` is on |
| A create with no answer, 7 sends | the shell's own cap, as before M1r2. Resends wait twice as long each time (1 s, then 2, 4… at most 60). The create stalls there by the create table's budget row (since M1r2): the shell counts that budget, for a create being sent, in its own sends; the cap is a backstop |
| An error in the shell while taking an answer | the request is cleared |
| A change of `TECHO_AT` or the content type after the create | the upload machine sends no props |

An answer that arrives for a stopped Note still goes through its table,
so what the server did is settled; when no row takes it, it is kept in
the record's `:late` for the next start.

**On a save, not a stop:** a refusal (`400`, `409`, `413`) rests the
Note in `refused`, the person is told the code, and the next save that
differs is sent with a new request ID. **An ID in two files** (decision
J9, [local-boundary.md](local-boundary.md)) blocks both, names both
files, and keeps the original's record; once one file no longer holds
the ID, the other syncs again. **A moved file** keeps its record.

**On the feed** (the cursor stays; the next `techo-sync-poll` tries the
same page again; one message, no loop):

| What | |
|---|---|
| The Note was saved while the server's version was read | its save is then sent, and meets a `412` |
| The Note is open in a buffer | close it, then poll |
| The file changed on disk since its last agreement | 0i's detection and the merge are M5b's and M2b's |
| The file of an enrolled Note is gone | restore it, or forget it |
| A local edit not yet agreed, or a request not settled | 0c's Decide is M2b's |
| The node was deleted (`node: null`, a purge) | re-keying is M3e's |
| A `link` or `unlink` item | the edge cache is M2a's |
| An op the guide does not list | the guide says "this node changed"; the slice stops instead |
| Archived, trashed or moved | the queue's rebase is M3a's |
| `410` | starting again is M2a's |
| A malformed page, a refused page, a failed node read, a value Org cannot hold, a failed write, any other error | |

**Not enrolled is not a stop:** items of other nodes are skipped; this
client keeps no copy of them. **A poll during a page** is kept until the
page ends.

**A directory sync that fails after the rename** is no stop: the file
already holds the server's version, so the agreement is recorded and the
person told that durability is not confirmed. The 0i prototype does
otherwise: a failed sync is an error, no acknowledgment follows, and
recovery syncs and acknowledges the file later. This slice keeps no
intent to recover from, so it records the agreement at once and does not
retry the sync.

**No-transition cases met:** one, in the unit specs, on purpose: a
`409 request_id_reused` to a create (`creating`, `request-id-reused`).
The round trip meets none. Every row of a state the shell carries on
from, for an event it feeds, reads only facts the shell computes and
writes only effects it handles (a spec checks the tables).

## The feed's wire facts, through HTTP

Checked on real pages, with both transports:

- **Seqs** start at 1 and skip none; no item is past `latest.seq`.
- **The cursor** is never null; an **empty page** gives the `after` back,
  byte for byte, and the stored cursor stays.
- **Caught up** by `latest.seq`: a page of exactly the limit that reaches
  it asks no more; a full page short of it asks again.
- **`request`** carries our request IDs on our writes, `null` on the
  other device's; `node` is the node as it is now.
- **`snapshot`** is within 1 and `revision`; a tag's rename (op `tags`)
  raises `revision` and leaves `snapshot`, so it costs no node read.
- **An unknown op**: no server sends one, so the harness's proxy renames
  one item's op to `frobnicate`; the client gets it over HTTP and stops.
- **`410`**: a stored cursor of 48 digits, the guide's pre-feed form,
  gets `410 cursor_expired`.

## Transports

Both sit behind `techo-http-send`; both return at once and call back.

| | url.el | curl |
|---|---|---|
| Where | built into Emacs | a program: the host has curl 8.21.0, the container none |
| A request, median, through the proxy | 2.7 to 4.0 ms (keeps the connection) | 8.8 to 10.0 ms (a process each) |
| Worst main-thread pause seen | 46 ms, in an answer handler | 40 ms, in a save hook |
| Headers it adds | `MIME-Version`, `Connection`, `Accept-Encoding`, a long `User-Agent`: 104 bytes more | `Accept`, `User-Agent` |
| What it needs to be safe | every header value, the URL and the body unibyte, or url.el signals an error that quotes the whole request, the key included; no send while `url-debug` is on, which writes every request, key and password included, into `*URL-DEBUG*` (a property of url.el, not of this client); the Bearer scheme registered, or a `401` to a request with no key never calls back; header lines read with LF alone | `-q` first, or a `~/.curlrc` can add a proxy or a header; the key and the body on standard input, never on the command line; curl's own error lines only, since its standard error can echo the request |

The round trip runs with a hostile `~/.curlrc` (a proxy and a header) in
place for both transports; neither reads it.

**Decided 2026-12-03: url.el** (the owner took the recommendation). No new dependency (AGENTS.md: Emacs with
SQLite is the only one), faster on a kept connection, and a worst pause
of the same size, set by garbage collection, not by the transport. Its
four rules are in `techo-http.el`, and each has a spec that runs url.el
against a loopback server. curl stays behind the interface.

## Measurements

Seven runs of `make check-e2e`, 2026-12-03, host, loopback, Emacs 30.2,
with text in every script.

**Request sizes**, request line and headers, with url.el (curl's are 104
bytes fewer): a page 347 to 364 bytes; a node read 318; the probe 321; a
create or replace 437 to 441, plus its JSON body (85 bytes for a short
Note); the login 239 plus 102 to 118. Answers: a node read 241 to 304
bytes; a page of 100 items 36,171.

**Decode and parse**, a node of 1,015,568 bytes in every script: UTF-8
decode 2.7 to 4.1 ms, JSON parse 1.8 to 2.2 ms, JSON serialize 1.0 to
1.8 ms; the Org projection of a 1 MiB Note 45 to 75 ms, an inject into
it 138 to 173 ms. A page of 100 items: parse 0.2 to 0.5 ms, the whole
answer handled in 0.6 to 1.6 ms.

**Worst pause on the main thread.** A timer every 2 ms, while the shell
works: url.el 10 to 36 ms, curl 11 to 14 ms. The longest answer handler:
url.el 11 to 46 ms, curl 11 to 12 ms. The save hook on a small Note:
url.el 3 to 35 ms, curl 4 to 40 ms. Two things make the long ones, and
neither is the transport: garbage collection (10 collections a run with
either, about 13 ms each, landing in whatever runs: with url.el more
often in a handler, with curl in a save), and the remote edit's write
(inject, fsync, and a directory `sync` run as a blocking subprocess),
which varies with the disk. A 1 MiB Note would pause a save for its
projection, 45 to 75 ms.

## What a crash loses

The store is memory only; the key survives in `auth-source`, and a later
session uses it. After a restart:

- **The cursor.** Login reads `/v1/changes/latest` again, so edits made
  elsewhere meanwhile never reach the file.
- **A frozen request, its ID and its covered mark.** A create whose
  answer was lost is sent again under a new ID, meets an echoed `412`,
  and stops: the Note is ours, but nothing remembers.
- **The base, the agreement, the given-up IDs, the tag acknowledgment,
  the flag** and the enrolled files.

Every write into a file is the worker's, and a file is never written
while it holds a save the server has not agreed: a save made while the
server's version was read stops the write. Only when the directory sync
fails is the server's version in place without durability confirmed.
M1's store is what makes a restart safe.

## What this build does

Read at the pin or seen on the wire; relied on only as said.

| Fact | Where | The client either way |
|---|---|---|
| A login answers in about 100 to 170 ms | measured | not relied on |

Everything else the round trip checks is in the guide. The harness builds
`src/` and every vendored git submodule from the pin (`git archive` at
the commit the pin records); the fetched trees under `vendor/akku-trees`
and `vendor/akku`, and the built libraries under `build/`, are not in
git (`make deps` fetches them by the lock's SHA-256 and builds them), so
they come from the live checkout.

## Contract questions

1. **"Every `401` carries `WWW-Authenticate: Bearer`, the login's
   included."** Why: url.el reads that header to decide whether to retry
   a refused login with credentials of its own. Today: the client
   registers Bearer with no credentials, so with the header a refused
   login is told at once; on a server without it, url.el retries once
   with a Basic header and a wrong password costs two tries.

   **Answered 2026-12-03: the guide already says it.** Its errors table,
   on `unauthorized`: "Has `WWW-Authenticate: Bearer`." The login's own
   table does not repeat it. So this is contract, not only what this
   build does; the question was a miss in reading the guide.

   **And of a login's 401 at the pin, `6c2d7a1`** (since `76314ad`), in
   "Authenticate": "Every `401` has `WWW-Authenticate: Bearer`, a login's
   too." So [what this build does](#what-this-build-does) no longer lists
   it; this build does it at `src/techo/errors.sls:170-171`.

## Production differs

Where this slice's code differs from an owner decision. Each goes with
the slice named ([milestones.md](milestones.md)).

| Decision | This slice | Slice |
|---|---|---|
| I10, the Emacs floor is 30.1 ([identity.md](identity.md#the-floor)) | The headers say 30.1 since slice 0l; nothing checks the running Emacs or SQLite at start-up | M1a |
| I5, a key that cannot be stored is revoked, or named to the person | `techo-sync--login-1` answers `not-stored` or `account` and leaves the key live on the server, unnamed | M1b |
| I6, the stored key never goes to another host | The key in memory is not bound to `techo-sync-server`: change the setting and the next request carries the key to the new address | M1b |
| The scope is the account ([identity.md](identity.md#scope)) | A login does not compare the account; the cursor and the records in memory carry over to another account | M1b |
| I9, plain `http:` refused off loopback | Not checked | M1b |
| Blocked writes go to review ([local-boundary.md](local-boundary.md#l3-l10-the-workers-write)) | `techo-note-write` refuses a hard link only; an unwritable file or directory is an error that stops the feed, and a file another user owns is replaced as this user's | M1c |
| A write is acknowledged after its directory sync ([local-boundary.md](local-boundary.md#l2-durable)) | Agreed at once when the sync fails (decided 2026-12-03, while the store is in memory) | M1c |
| The restore mark ([restore-mark.md](restore-mark.md)): kept with every revision, sent on every write, a new one a restore | The shell sends no `Techo-Mark` and reads none: every answer is judged as one that shows none, so the tables' mark facts never hold, and a row that writes a mark effect stops the Note "outside this slice" | M1r3 |

## What later slices replace

- **The store:** SQLite for the records, the flag, the cursor, the
  agreement, the given-up IDs and the enrolled files (M1a); the scope and
  the locks (M1b, [identity.md](identity.md)).
- **The incoming core** (0h), ported whole: provisional landings, heads,
  links, purges, `410` and settle (M2a). This slice has one path.
- **The rest of the tables:** the head read and Decide after a `412`, and
  recovery reads (M2b); re-keying (M3e); the queue's order among Notes and
  its other steps (M3a); the shell's create resend cap, which since M1r2
  also sets where the table's budget row stalls a create (M1d).
- **The rest of the Org contract:** local-only text and its anchors, a
  title after body text, parents, links, `TECHO_ID`, bodies that are not
  Org, props in an upload (M3a to M3d, M4b), the tag preview (M4a).
- **Live buffers** (0i): writing into an open, unmodified buffer (M2c).
- **Polling:** a scheduler with back-off (M2c); the directory sync and the
  1 MiB projection off the main thread (M5c).

## Decisions to revisit

- **Enrol sends nothing**; the next save does.
- **One stop halts the whole feed**, not just that Note's items.
- **An open buffer stops the feed** even when it is unmodified.
- **The attempt budget is the model's, 4,** for the upload and a create's
  reads. A create being sent counts its budget in the shell's resend cap (6
  resends, 1 s doubling to 60 s), as before M1r2: the create table's budget
  row (new in M1r2) stalls a create there, covered or not; the cap is a
  backstop. Whether a create should stall at the model's 4 is open.
- **The person's next edit sends Org's form** (trimmed title, final
  newline) over another device's, as body-contract.md says.
- **Login waits in its command** for the server's answers, so the
  `auth-source` calls (a prompt, gpg) happen there, never in a callback.
- **The Bearer registration is global** to url.el in that Emacs.
- **Tags compare as sets, with no preview:** a raw tag the server folds
  costs one needless replace before its acknowledgment.

## Verification

- `make test` runs 84 shell ERT specifications: the shell with a fake
  transport, url.el against a loopback server, the Note port against its
  prototype.
- [The mutation record](shell-mutations.md): 103 mutants: 101 killed, 2
  survived (each equivalent: one orders Notes no rule orders; the other
  drops the shell's create cap, which the table's budget row now reaches
  first). Every spec is failed by some mutant. M1r2 added three: a mark
  fact the shell leaves out of its computed facts, and a create's budget
  counted against the attempt budget, and in requests in its stall's
  words, rather than in its own sends. Round 5 of its review added one: a
  fact no Note holds in this slice, which a row the shell takes negates
  (`techo-sync-absent-facts`), left off that list.
- `make check-e2e` (host): the round trip with url.el and with curl, 218
  checks each.
- `make check-e2e-breakages` (host): fourteen deliberate breakages, each
  of which the round trip fails: a wrong `If-Match`, no body in the
  replace, the cursor never moved, the remote edit written to another
  file, a `412` taken as applied, no request ID on the replace or on the
  create, the probe skipped, the save during the node read not seen, a
  local edit judged against the server's raw value, the stored key
  ignored, Bearer not registered, url.el's headers left multibyte, and
  curl reading `~/.curlrc`.
