# One Note, end to end

Status: **proposed**. Slice 0k of [M0](m0.md): the thin slice. An
imperative shell around slice 0j's tables ([machines.md](machines.md)),
run against a real Techo server at the pin (`fc17c17` since 2026-12-14, `4b829a3` from 2026-12-13, `748a236` from 2026-12-06,
`6c2d7a1` from slice M1r1; built at `453cf48`; [server_pin.py](server_pin.py)). Since slice M1r3 it
reads and sends the restore mark and runs the shared sync table
([below](#the-restore-mark), [restore-mark.md](restore-mark.md)). Since slice
M1a its records are in SQLite ([store.md](store.md)).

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
- **Wait**, sending nothing, when no row takes an event the client
  raises itself; it is tried again when its facts change ([below](#waiting)).

For each event the shell works out the facts, asks `techo-machine-step`
for the next state and effects, writes the effects into the Note's
record and sends the one request a send effect names. The answer comes
back as the next event. **The tables decide every step.** Around them
the shell keeps a few rules of its own, each named below: it waits
longer between resends of a create that got no answer (the count of
resends is the table's since M1d2), blocks an ID found
in two files, decides a remote write again just before it lands, and
refuses to send what url.el would leak.

**A step is taken whole or not at all.** All the events of one save
(body, title, tags) are worked out first and kept together; if any has no
row, none is kept. A stop, or a wait, changes nothing in the record but
its own mark.

**One request is on the wire at a time.** The pump gives the wire to a
Note owed a request, then to a Note due a send, in the store's order,
then to the feed. A Note whose turn sends nothing (it stalled, stopped
or waits) leaves the wire to the next in the same pump (M1a3). **The flag is the
server's**, one for every Note: one Note's probe can set it while it is
still fresh, and the next Note to freeze sends its create covered, with
no probe of its own (M1a3). A Note still probing, its probe not
settled (a `503`, or an answer set aside for the first mark's sync),
that then finds the flag set and no longer fresh sends its create,
with no second probe (M1a5).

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
| [techo-store.el](../techo-store.el) | The records in SQLite (slice M1a, [store.md](store.md)): the floors, one transaction wrapper, one write path, reads through a cursor |
| [techo-sync-test.el](../test/techo-sync-test.el), [techo-http-test.el](../test/techo-http-test.el), [techo-note-test.el](../test/techo-note-test.el) | Unit specs: a fake transport for the shell, url.el against a loopback server written in Emacs; part of `make test` |
| [techo-store-test.el](../test/techo-store-test.el) | The store's specs, and the shell on it against a fake server, the round trip killed at every commit; part of `make test` |
| [techo-e2e.el](../test/techo-e2e.el), [check-e2e.py](../test/check-e2e.py) | The round trip in batch Emacs, and the harness that builds and starts the server; `make check-e2e` (host); the kill sweep, `make check-e2e-kills` (host) |
| [check-shell-mutations.py](check-shell-mutations.py), [check-store-mutations.py](check-store-mutations.py), [check-e2e-breakages.py](check-e2e-breakages.py) | Mutants of the unit specs; deliberate breakages of the round trip |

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
   all asks for the password. The store keeps the cursor, so the feed's
   end is not read again (M1a).
3. **Enrol.** `M-x techo-sync-enrol` checks the file first; then puts a
   drawer with a new version 7 ID after the comment lines. Nothing is
   sent.
4. **The first save.** `after-save-hook` reads the file's bytes,
   projects them and feeds `capture` (`empty` → `queued`). The flag is
   fresh, so dispatch probes: `GET /v1/requests/{a fresh ID}` →
   `404 unknown_request`. Its `Techo-Mark` is the first the session
   meets: the answer is set aside and a sync falls due, whose own read,
   `GET /v1/changes/latest`, gives the mark synced to. The probe goes
   again and sets the flag. Then the create: `PUT /v1/nodes/{id}` with
   `If-None-Match: *`, its `Techo-Request-Id` and the mark → `201` with
   the echo → `established`. The base, its mark, the save, the
   agreement and the tag acknowledgment go to the upload machine, `idle`.
5. **A later save.** `save` → dispatch → `PUT /v1/nodes/{id}` with
   `If-Match: "1"` (from the base's JSON revision), the base's mark and
   a new request ID → `200` with the echo → `idle` at revision 2.
6. **A remote edit.** The file is closed; another device writes.
   `GET /v1/changes?after=CURSOR&limit=50` → three items, all ours but
   the last. The newest node is past our base and its `snapshot` is too,
   so `GET /v1/nodes/{id}`. Just before the write the shell decides
   again, from the record as it is then: no local edit, no request out,
   the same save as when the item was decided, and the file's bytes those
   last agreed. Then the write intent commits; then the worker's write
   (temporary file, fsync, re-check, rename, directory sync, no hook);
   then the base and the agreement move and the intent is cleared, then
   the cursor.

## The stops

**On a Note** (the record keeps a message; `M-x techo-sync-resume`
carries it on):

| What | Why it stops |
|---|---|
| No row for an answer, a save or a restore learned | `techo-machine-no-transition`; the message names machine, state, event and facts. For an event the client raises itself the Note [waits](#waiting) instead (M1a4) |
| A row whose value the slice cannot work out | a base, an outcome, a tag acknowledgment, given-up IDs or a refusal from any answer but our latest request's own |
| A row asking for a read this slice does not send | a final `412` → `checking` and `send-get`: the step is taken, the read is not sent |
| A state the slice does not carry on from | `stalled` (a `401`, or a budget of 4 requests spent), `dead`, `stopped`, `review`, `handoff`, `merging`, `fetching`; `checking` and `looking` but for the restore mark's reads |
| After a restore, a node not as it was | the merge is M2b's: the step is not taken, nothing is sent ("not as it was") |
| An answer no event names | e.g. `415`, `428`, `502` |
| A `201` or `200` with no revision | not taken |
| A request the transport refuses | a URL or header that is not ASCII, a body that is not UTF-8 bytes; url.el while `url-debug` is on |
| A new Note's probe with no answer, 4 requests | the create table's budget row (M1a2): it stalls in the probe, "no answer after 4 requests; resume to try again", and a resume asks again from a new count. Before M1a2 no row took a lost probe's budget spent, and the Note stopped in `probing`, a stop the store kept across restarts |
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

**On the feed, a Note holds only itself** (M2a1a). A Note that cannot
take its item is behind: its record keeps the highest revision known to
wait and why (`:behind`, [store.md](store.md#the-feeds-commits)), the
person is told once, and the feed goes on to the next item and moves its
cursor. `techo-sync-behind FILE` gives the words.

| What holds the Note | |
|---|---|
| The Note was saved while the server's version was read | its save is then sent, and meets a `412` |
| The Note is open in a buffer | close it, then poll |
| The file changed on disk since its last agreement | 0i's detection and the merge are M5b's and M2b's |
| The file of an enrolled Note is gone, or cannot be read | restore it, make it readable, or forget it |
| A local edit not yet agreed, or a request not settled | 0c's Decide is M2b's |
| The Note is stopped, or its ID is in two files | |
| Archived, trashed or moved | the queue's rebase is M3a's |
| A blocked or deferred write, a value Org cannot hold, a failed write | |
| A node read refused (`400`, `403`, `409`, another `4xx`) | |
| An error judging the Note at a poll | its words name the error |

**Catching up.** At each poll, before the page is asked, each Note
behind is judged again by its record and its file. One whose cause
stands stays behind, in fresh words, and nothing is read for it. The
others are read one at a time, in the store's order, and written as a
feed item is. A Note's own hold is checked again just before its read
and again before the write. A base that reaches the revision that
waits, by a write of the Note's own too, clears `:behind`.

**One read per revision** where only a read shows the cause (archived,
trashed or moved; a value Org cannot hold): the record keeps the
revision read (`:tried`), and the poll reads the Note again only once
a newer revision waits.

**Gone on the server.** A `node: null` item (a purge) or a read's `404`
marks the Note gone (`:gone`): the feed brings it nothing more, a poll
tries it no more, and its own writes go as they would. A later item
that shows the node alive lifts the mark, and the item is taken as any
Note's. Re-keying is M3e's; showing it is M2d's.

**Passed over:** a `link` or `unlink` item, and the read of a Note
forgotten while it was out. The guide's rule 2 says never to skip a
link item; this client keeps no links until M3d, which fills its cache
by one replay from the start
([milestones.md](milestones.md#m2a-the-incoming-core)).

**A page item's read the server did not answer pauses the feed:** no
answer, a `401`, a `429` or a `5xx` ends the feed's turn. The Note is
not behind for it, the cursor is not kept, and the next poll asks the
page again; items already applied are skipped, their base at the
item's revision. After a `401` the person logs in again. A read that
fails at every poll holds the page there: the back-off is M2c's.

**A catch-up read the server did not answer** (none, a `429`, a `5xx`)
leaves that Note as it was, drops the rest of that poll's catch-up
reads and asks the page: a server that is down costs one read a poll,
and one Note's read cannot keep the page from the others. A `401`
pauses the feed.

**Known noise:** a node deleted after its page was read tells the
person gone, back, gone, once for each of its items; the end is right.

**What still stops the whole feed** (the cursor stays; the next
`techo-sync-poll` tries the same page again; one message, no loop):

| What | |
|---|---|
| An op the guide does not list | the guide says "this node changed"; the slice stops instead (M2a1b) |
| `410` | starting again is M2a2's |
| A malformed page, a refused page, a mark left behind, an error in the shell | |

**Not enrolled is not a stop:** items of other nodes are skipped; this
client keeps no copy of them. **A poll during a page** is kept until the
page ends.

**A write that is blocked** holds the Note back before the node is read,
and again just before the intent (M1c2; only the Note since M2a1a): the file has a second hard link
(`file-hard-linked`), belongs to another user (`file-owner`), is read-only
(`file-unwritable`) or sits in a read-only directory
(`directory-unwritable`), in that order. One sentence names the file, the
cause and the fix, with the reason in brackets. Nothing is written and no
intent commits. `techo-note-write` keeps its own hard-link refusal behind
it. **A newer auto-save file** (J10) defers the write the same way, and
keeps nothing: recover it or delete it, then poll again. The auto-save
name is built from the enrolled path, so one made through a symbolic-link
alias is not found.

**A directory sync that fails after the rename** leaves the Note behind
(M1c1; M2a1a): the file holds the server's version, nothing is agreed,
and the write intent stays. The next poll syncs the file and its directory and
acknowledges the write before it asks the page
([store.md](store.md#the-feeds-commits)). A save made meanwhile goes with
the old base, meets a `412` and stops the Note, and the intent is then
dropped. A file set back to exactly its earlier bytes takes the server's
version again, unannounced, as any file equal to its base does.

**No-transition cases met:** in the unit specs, on purpose, a
`409 request_id_reused` to a create (`creating`, `request-id-reused`).
The round trip meets three, each a combination to explore in the
upload model: `restore-learned` in `looking` (no model met a second
restore there), where a Note already stopped there stops again; and,
after a restore, a `401` and a resume's `dispatch` in `waiting` with a
base read before the last sync, where the Note stops at the `401`
instead of stalling to log in again (a known gap the round trip
prints); a resume's `dispatch` there has no row either, so since M1a4
it waits (by the rule; the round trip does not resume it). No row either for `restore-learned` in upload's
`probing`, `refused` and `stopped`, nor create's `probing`, `checking`,
`merging` and `review`: a Note resting there at a restore stops. Nor
for a `dispatch` in `probing` with `fresh` and `flag-set` (M1a3, not
explored): a Note resumed from a stalled probe while another Note's
probe is out waits when that probe sets the flag, still fresh, and
goes on once the other's create clears fresh (M1a4, a spec). Nor
(M1a4) for a create's `restart` in `looking` with `budget-spent`: its
lookup lost on its fourth request during a hold waits; a resume stalls
it, saying its budget is spent, and a second reads its node again.
**Found in M1a4, not explored:** two new Notes in a new store, the first
answer showing the server's first mark. The second Note's probe is set
aside for the sync; the first's probe sets the flag and its create
clears fresh; the second's `dispatch` in `probing` then meets
`flag-set` with neither `fresh` nor `may-have-landed`. It stopped
before M1a4 and waits now, on facts that never change: a resume waits
again (`p-first-mark.el` in M1a4's scratch). Every
row of a state the shell carries on from, or reads in for the mark, for
an event it feeds, reads only facts the shell computes and writes only
effects it handles (a spec checks the tables).

## Waiting

Slice M1a4. The tables stay strict: a row takes only facts a model met.
When no row takes an event the client raises itself (a send falling
due, `dispatch`; a read due again or a lost answer, `recover` and
`restart`, a restart's too; a resume), the Note **waits**:

- **Nothing is sent**, and its record changes only by `:waiting`: the
  event, its context, the facts it was judged on and the words. A lost
  answer's request is no longer out (`:in-flight` clears, as for any
  answer); the mark keeps its event and its token, so the same event is
  taken again.
- **Tried again on new facts only.** Each pump works the facts out
  again, with the server's fields and the sync record as they are then,
  and takes the event only when they differ. No timer. On new facts no
  row takes either, it waits again, quietly.
- **The person** is told once: "n.org waits: … Nothing was sent; it is
  tried again when something changes, and M-x techo-sync-resume tries it
  now". A resume clears the wait and the Note takes its turn, as after a
  stop; with no row still, it waits again and says so. A create that
  waits or stopped is resumed with a new budget (M1d2), as a stalled
  one is: its budget spent, with no row to stall it, met every
  dispatch after and it waited for good.
- **Not busy**, and no hold on other Notes: the turn passes on. A
  waiting Note sends no request it is owed.
- **Kept**: the wait is in the record, so a later session keeps it and
  tries it again once its facts change.
- **Any step ends it.** A waiting Note that another event moves on (a
  restore learned, a save) waits no more: it is in another state, and
  is due, or owes, what that state says.

An answer of the server's with no row still stops the Note, as do a
save and `restore-learned` with no row, and every other stop above.
Neither a stopped nor a waiting Note is listed at sign-in; the sync's
stall alone is.

**Four combinations met and since explored** (M1d2's review met them;
M1d3b2 took each in as a named run of the create model, never a row
by hand; the create table has five rows more, 848). The shell does
there what the model does, each a spec, and none waits now:

- **no mark held, three probes lost, then `unknown_request`:** the
  create stalls at its budget, and a resume sends it;
- **three probes refused (503), then the create refused:** the refusal
  is taken, the create to be sent again; its budget is spent, so the
  next dispatch stalls, and a resume sends it;
- **an uncovered create at its budget when another Note sets the
  flag:** the lost answer is taken, the create still uncovered, and the
  next dispatch stalls. The shell reaches it by its own events: a
  stalled create resumed, and a second Note's create answered between
  its sends (the slice's review; a spec runs that path);
- **a mark held, a probe lost, then an older server's plain 404:** the
  create is sent, uncovered.

Three more steps changed with them, each met by the same runs: a
probe refused at the last request after a lost one goes on to the
create, where it stopped; and two dispatches at a spent budget stall.

**Combinations met and not yet explored** (the review of M1d3b2, each
run through the shell; each is a named run of the create model to
add, never a row by hand). Both stop the Note with the node made on
the server, and both stop on `main` before this slice too; a resume
sends the create again, the server's `412` is read, and the Note stops
at the merge M2b builds:

- a mark held, then a `201` with no echo to an uncovered create (an
  older server's likely answer, and what follows the fourth
  combination above): `creating`, `created` (live holds-frozen own
  parent-intended, with may-have-landed or budget-left);
- a mark held, a second Note's uncovered create answered `201` with
  the echo: `creating`, `created` (live echo holds-frozen budget-left
  own parent-intended).

**A save that only reorders the tags keeps the acknowledgment**
(M1d6; before it such a save stopped the Note, and the stop stuck). A
Note's tags the server stores otherwise (`Work`, `Home` stored `home`,
`work`), then the raw tags reordered and saved: the save is taken,
nothing is sent, and the next write carries the new order. It is
taken at rest, while a PUT is out, while Refused, in a hold's read or
lookup, with the base read before a restore learnt or before the
first mark met, during rule 1's read, and with the flag set after an
uncovered request. Each is a named run of the upload model that
starts as the create's hand-off leaves the record, or from a seed the
explorations start from; no model rule changed. The upload table has
11 rows for an acknowledgment kept, where it had one.

**Still stopping, both reachable** (each run through the shell; each
is a named run to add, never a row by hand): a reorder while the
lookup is out during rule 1's read (a refusal before the first mark, a
peer's change, then the reorder), and a reorder while Refused with the
base read before a restore learnt. Nothing is sent and nothing is
lost; the old order put back, or another set of tags, frees the Note.
The explorations meet no reorder, since no tag label keeps the raw
set: a label that does would cover every combination at once, and is
not built.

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

Since slice M1a the records are in SQLite ([store.md](store.md)), each event
one transaction. A crash or a restart loses what is in memory, and nothing
the store holds. The key is in `auth-source`.

- **Kept:** each Note's record (base, agreement, frozen request, its ID and
  covered mark, given-up IDs, tag acknowledgment, the hold), the flag, the
  cursor, the enrolled files, and the restore mark's sync record.
- **Lost, and made good:** the request on the wire. The next session takes
  it as a lost answer (`restart` or `recover`): the same request goes again,
  with its ID, or is looked up. That counts against the Note's budget of 4,
  so a Note in the middle of a restore's reads can stop saying its budget is
  spent, for the person to resume. The feed's page: its cursor had not
  moved, so the next poll reads it again and skips what was applied. A
  stalled sync is shown again at each sign-in.
- **Named, not sent:** a save cut by the kill after its file was written and
  before its commit. The next session names the file: save it again to send
  it. It is not sent by itself: it looks the same as a change made outside
  Emacs (M5b's scan).
- **Recovered:** a worker's write cut after its intent's commit (M1c1): the
  next session retires it, or syncs the file and acknowledges it.
- **Lost:** the logs; and a save made in a new session before the store
  opens, since the save hook comes back with the store. The next save sends
  it.

`make check-e2e-kills` kills the round trip after each of its commits and file writes; each
run, finished by a new Emacs, ends right. Every write into a file is the
worker's, and a file is never written while it holds a save the server has
not agreed: a save made while the server's version was read stops the
write. When the directory sync fails the server's version is in place and
not agreed until a later sync succeeds.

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

   **And of a login's 401 at the pin, `fc17c17`** (since `76314ad`), in
   "Authenticate": "Every `401` has `WWW-Authenticate: Bearer`, a login's
   too." So [what this build does](#what-this-build-does) no longer lists
   it; this build does it at `src/techo/errors.sls:170-171`.

## Production differs

Where this slice's code differs from an owner decision. Each goes with
the slice named ([milestones.md](milestones.md)).

| Decision | This slice | Slice |
|---|---|---|
| The store's place: under `(xdg-data-home)`, never `user-emacs-directory` ([identity.md](identity.md#location)) | Done (M1b3b): `DATA/scopes/ACCOUNT/store.db` | |
| The scope is the account, as a directory, locks and a marker ([identity.md](identity.md#scope)) | The scope directory and the scope lock (M1b3b). With no Techo directory yet, `DATA/account` names the account where `.techo-account` will: one data directory is one account's. No tree lock, `techo-adopt` or overlap check; a second Emacs is told, and tries again only on a command, not every 60 seconds | M5a, with the tree (the owner, 2026-12-09) |
| The data directory's refusals ([identity.md](identity.md#location)) | `techo-data-directory` holds only the login-wait file (M1b3a). Remote or synced, it is not used and the wait holds for the session. The store is in it since M1b3b, and a refused directory opens nothing. The two grounds that need a Techo directory are not checked | M5a, with the tree |
| A key is dropped from `auth-source` where the backend can ([identity.md](identity.md#logout-and-a-key-that-is-dead)) | Done, and said truthfully when it cannot (M1b2); checked only against a netrc file, which cannot delete | A backend that deletes, when one is in the container |
| Blocked writes go to review ([local-boundary.md](local-boundary.md#l3-l10-the-workers-write)) | A hard link, another owner, a read-only file or a read-only directory holds the Note back with its reason, kept on the Note's record as `:blocked` and shown at the store's open (M1c2). The Note holds only itself and the feed goes on (M2a1a); no snapshot of the file's state is kept, the check is taken afresh at each poll. `buffer-read-only`, `text-read-only` and `file-encoding` are not reviews yet | M2c, with live buffers |
| A write is acknowledged after its directory sync ([local-boundary.md](local-boundary.md#l2-durable)) | Done (M1c1): a write intent, and recovery at the open and at each poll | |
| The restore mark ([restore-mark.md](restore-mark.md)): after a restore the incoming core starts again as on a `410`, and a write lost to it is merged | The feed asks its next page and stops at the `410`; a node not as it was stops the Note | M2a, M2b |

## The restore mark

Slice M1r3 ([restore-mark.md](restore-mark.md)). The tables still
decide each Note's step; around them:

- **One sync for the client** (`techo-machine-sync`), kept in the store
  with the Notes. Every answer to a Note's request, and the feed's, goes
  through it first; a mark neither synced to nor left behind (or any,
  while none is held) brings a sync. While it is due or stalled nothing
  is sent but its own read, and no Note is dispatched. Its read decides:
  the same mark, the first, or a restore, which every Note takes as
  `restore-learned`, stopped ones too (their read waits for the resume).
- **Set aside before the table.** An answer whose mark shows a sync due,
  a mark left behind or another mark is not given to the Note's table,
  as the models' `judge_mark` comes before anything else. Since the
  tables are closed over each event's facts no row would take such an
  answer where no model met it, so this is belt and braces
  ([machines.md](machines.md#what-is-outside-the-tables)).
- **Facts its event's rows name.** A step whose facts include one its
  event's rows never name stops the Note ("no model has met … yet"): no
  row could judge it. Kept for a Note holding a request after a restore:
  an event no hold run met with `held` still stops it.
- **A hold interrupted stays held** (M1r4). A timeout, a `5xx`, a `401`,
  a save, an answer showing a mark left behind, or a second restore meets
  a held Note: it stays held, and its node is read again, then looked
  up: at once, after the backoff for an answer set aside for its mark,
  or on the person's resume after a stall or a stop.
  A save is kept and goes after the hold. The hold spends the request's
  budget, so an interrupted hold may stall, saying its budget is spent,
  for the person to resume.
- **True stops after a restore.** A held write the lookup finds landed
  stops saying so (reading it back is M2b's); a stall whose budget was
  found spent at a step that got its answer, or before any request went,
  says the budget is spent, not "no answer"; and resuming a stalled sync
  leaves a held Note's own stop as it was.
- **The mark's reads.** A request held after a restore, or rule 1's
  read, sends `GET /v1/nodes/{id}` and the lookup; the Note carries on in
  `checking` and `looking` only then. On the node as it was the same
  request goes again, with the mark synced to; otherwise the Note stops.
- **Owed sends.** A step whose request cannot go now (the wire busy, a
  sync due, the Note stopped) owes it; the pump sends owed requests
  first.
- **The words**, where a stopped Note's show: "no answer to the sync's
  read showed the restore mark" (resume, `M-x techo-sync-resume`, reads
  again) and, for its `401`, "log in again".

## What later slices replace

- **The store:** SQLite since M1a ([store.md](store.md)); the scope and the
  locks (M1b, [identity.md](identity.md)); write intents, so a kill between a
  file write and its commit is recovered (M1c1, done).
- **The incoming core** (0h), the part enrolled Notes need (the re-cut
  of 2026-12-13, [milestones.md](milestones.md#m2a-the-incoming-core)):
  a Note holds only itself and purges mark it gone (M2a1a, done); the
  page checks, heads and purges held to the model's specs (M2a1b);
  starting again on a `410` (M2a2). Provisional landings, rollback
  proofs and a cache of heads are not built.
- **The rest of the tables:** the head read and Decide after a `412`, and
  recovery reads (M2b); re-keying (M3e); the queue's order among Notes and
  its other steps (M3a).
- **The rest of the Org contract:** local-only text and its anchors, a
  title after body text, parents, links, `TECHO_ID`, bodies that are not
  Org, props in an upload (M3a to M3d, M4b), the tag preview (M4a).
- **Live buffers** (0i): writing into an open, unmodified buffer (M2c).
- **Polling:** a scheduler with back-off (M2c); the directory sync and the
  1 MiB projection off the main thread (M5c).

## Decisions to revisit

- **Enrol sends nothing**; the next save does.
- **An open buffer holds its Note behind** even when it is unmodified
  (M2c). One stop no longer halts the whole feed (M2a1a).
- **The attempt budget is the model's, 4,** for every write and read,
  a create being sent included (decided by the owner, 2026-12-12, M1d2:
  the shell's own cap of 6 resends is gone). The budget counts every
  request of the frozen create, its probe too; the backoff between
  resends stays (1 s doubling to 60 s). A resume starts a new budget;
  nothing else resumes a stalled create. A stall after lost probes
  says "the create got no answer" though the create itself never went:
  the words name the frozen create's requests.
- **The person's next edit sends Org's form** (trimmed title, final
  newline) over another device's, as body-contract.md says.
- **Login waits in its command** for the server's answers, so the
  `auth-source` calls (a prompt, gpg) happen there, never in a callback.
- **The Bearer registration is global** to url.el in that Emacs.
  Recommended to the owner (M1b1): keep it. It is added only when
  none is registered and gives no credentials; without it url.el
  never calls the callback of a `401` with no key sent.
- **Tags compare as sets, with no preview:** a raw tag the server folds
  costs one needless replace before its acknowledgment. The guide at the
  pin, `fc17c17`, has the server's own fold ("Ask what a tag would be
  stored as", `POST /v1/tags/normalise`); M4a's preview may ask it.
- **The sync's own read is `GET /v1/changes/latest`**, a changes answer
  with the mark. One request is on the wire at a time, so a read goes
  again only after the last one answered or timed out (the models send
  one "still out or not"); between reads, and before a request whose
  answer showed a mark left behind goes again, the create's backoff.

## Verification

- `make test` runs 293 shell ERT specifications: the shell with a fake
  transport, url.el against a loopback server, the Note port against its
  prototype. The store's own are in [store.md](store.md#verification).
- [The mutation record](shell-mutations.md): 555 mutants: 553 killed, 2
  survived (each equivalent: one orders Notes no rule orders; one drops the login's check for a dead key, which since M1b3b
  is never the key the store names). Every spec is failed by some mutant. M1r3 dropped one (the
  list of facts no Note held, gone) and added 52, each breaking one rule
  of the mark: read or sent, the sync's facts, its
  budget, round, stall and resume, the set-aside, the hold, rule 1,
  the node as it was, the owed sends, the feed, the backoffs; and the
  facts per event: `pending` only in `idle`, no echo read on a `401`,
  and a fact its event's rows never name stopping the step; the review's
  eight (every field of the node as it was, the hold on every Note, a
  given-up ID asked first and anew, `unknown_request` final only when
  every copy was marked); and true stops after a restore (a write that
  landed, a budget spent before it, a held Note's stop kept on a resume,
  a stop re-said where nothing can be sent). M1r4 added 7: the held
  upload's read with nothing out going again as `recover`, the budget's
  words after an answer was taken, and five of the regenerated rows a
  held Note stands on (a timeout, a create's timeout, a `5xx`, a save,
  a second restore). M1a2 added 2: a new Note's probes lost until its
  budget is spent, its stall's words and the regenerated row it stands
  on. M1a3 added 4: a turn on the wire that sends nothing, passed on to
  the next Note due and to the feed's page, and the two regenerated rows
  a Note freezing on a flag another Note's probe set stands on. M1a4
  added 15, each killed by one of its five specs (a send and a lost
  answer with no row, the Note resumed in `probing`, an answer with no
  row, a Note behind a waiting one): a wait where it stopped, a stray
  fact's too, and an answer's that waits; the mark, kept after its step
  or by a resume; its words said each time or never; tried again on
  the same facts, never, or with the sync record it was judged with,
  and no turn after; due as before; an owed request sent. One spec's
  check widened: during a stalled sync a Note is neither stopped nor
  waiting (`mark-notes-send-while-stalled` now made it wait). M1a5
  added 1: the regenerated row a Note still probing stands on when
  another Note has set the flag and nothing is in doubt. M1b1
  added 14, each killed by one of its five login specs: plain `http:`
  off this machine, another account's login and stored key, a fresh
  key not kept, and a changed server address.
- `make check-e2e` (host): the round trip with url.el and with curl, 266
  checks each (two more since M1a: the store's files hold no key), three `techo restore`s among them (the first with a hold
  whose node read the proxy fails once, M1r4), and two known gaps
  printed apart, never a pass ([restore-mark.md](restore-mark.md#what-m1r3-implements)).
- `make check-e2e-kills` (host): the round trip killed after each of its 22
  commits and file writes, with each transport, and finished ([store.md](store.md)).
- `make check-e2e-breakages` (host): twenty-five deliberate breakages, each
  of which the round trip fails: a wrong `If-Match`, no body in the
  replace, the cursor never moved, the remote edit written to another
  file, a `412` taken as applied, no request ID on the replace or on the
  create, the probe skipped, the save during the node read not seen, a
  local edit judged against the server's raw value, the stored key
  ignored, Bearer not registered, url.el's headers left multibyte,
  curl reading `~/.curlrc`; no mark on a replace or on a create, no
  mark read, a restore not learnt, a sync that never stalls, the
  stall's words lost, and a held Note's row for a `5xx` gone (M1r4); and
  three the kill sweep alone must fail (M1a): a request out kept at a
  restart, the cursor replaced at login, the cursor kept before its page's
  items.
