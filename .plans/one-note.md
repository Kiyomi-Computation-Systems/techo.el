# One Note, end to end

Status: **proposed**. Slice 0k of [M0](m0.md): the thin slice. An
imperative shell around slice 0j's tables ([machines.md](machines.md)),
run against a real Techo server at the pin (`4e3b902` since 2026-12-27, `99c8f03` from 2026-12-26, `913a884` from 2026-12-25, `4891289` from 2026-12-23, `99b1b40` from 2026-12-22, `d05caf1` from 2026-12-19, `3a37dba` from 2026-12-18, `da5e736` from 2026-12-17, `c2e63f0` from 2026-12-16, `aab486a` from 2026-12-15, `fc17c17` from 2026-12-14, `4b829a3` from 2026-12-13, `748a236` from 2026-12-06,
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
- **Merge after a `412`** (M2b3): read the server's version, merge by
  line, send the result as a new request; review when the merge
  cannot decide ([below](#after-a-412)).
- **Stop with a message** on a refusal, or anything else this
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
or waits) leaves the wire to the next in the same pump (M1a3). **The sync
is the client's**, one for every Note: a client that holds no mark has a
sync due, and every Note's first create waits for its one read.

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
| [techo-tags.el](../techo-tags.el) | What a tag's word is, the merge by name (slice M4a1), and the bulk command's core (M4a6); pure |
| [techo-store.el](../techo-store.el) | The records in SQLite (slice M1a, [store.md](store.md)): the floors, one transaction wrapper, one write path, reads through a cursor |
| [techo-sync-test.el](../test/techo-sync-test.el), [techo-http-test.el](../test/techo-http-test.el), [techo-note-test.el](../test/techo-note-test.el), [techo-tags-test.el](../test/techo-tags-test.el) | Unit specs: a fake transport for the shell, url.el against a loopback server written in Emacs; part of `make test`. In every spec, each record marked at rest is put to every pass's predicate (M5 G4) |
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
   read back. `GET /v1/changes/latest` → where the feed ends now. A new
   store holds no mark, so its sync is due: once signed in, the sync's own
   read, `GET /v1/changes/latest` again, gives the first mark.
2. **A later session.** The stored key is read and checked with
   `GET /v1/account`: no new key. Only a refused key (`401`) or none at
   all asks for the password. The store keeps the cursor, so the feed's
   end is not read again (M1a).
3. **Enrol.** `M-x techo-sync-enrol` checks the file first; then puts a
   drawer with a new version 7 ID after the comment lines. A drawer of the
   file's own, org-roam's say, is kept, its `ID` too, and gains `TECHO_ID`
   (M4b2; [body-contract.md](body-contract.md#identity)). Nothing is
   sent.
4. **The first save.** `after-save-hook` reads the file's bytes,
   projects them and feeds `capture` (`empty` → `queued`). The mark is
   held since the sign-in, so the create goes at once: `PUT /v1/nodes/{id}` with
   `If-None-Match: *`, its `Techo-Request-Id` and the mark synced to → `201` with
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
| A create found landed, its head under a third parent | both moved it, and a create has no base to weigh them by. Any other create's final `412` is looked up, then merged or in review `identity` (M3b1) |
| After a `412`, a head at or below the revision sent | the server may have been restored: the Note stops at once; a resume reads again |
| After a `412`, a head read that shows no node, body or title | it cannot be merged; resume reads it again |
| After a `412`, no head read answered within the budget | resume to try again |
| A merge decided before a restore the Note missed | nothing is written or sent; forget and enrol |
| A state the slice does not carry on from | `stalled` (a `401`, or a budget of 4 requests spent), `dead`, `stopped`, `handoff`, `fetching`; a create's `looking`, but for the restore mark's reads |
| After a `412`, a request given up found landed | reading that revision back is beyond M2b: nothing is written or sent; a resume says the same |
| After a `412`, a lookup that fails where no row takes it | the words name the request; one resume looks it up again, with a new budget |
| An answer no event names | e.g. `415`, `428`, a read's `400` |
| A `413` with no request-ID echo | the server's size limit, or a proxy's before it: nothing is given up, nothing is sent again, and the words say so. A resume sends the same request; forget and enrol the Note to send a smaller one |
| A write that would carry no mark | a `PUT` whose base holds no mark, or a create while none is synced to: nothing is sent. No record this build makes meets it; one an earlier build kept can |
| A `201` or `200` with no revision | not taken |
| A request the transport refuses | a URL or header that is not ASCII, a body that is not UTF-8 bytes; url.el while `url-debug` is on |
| An error in the shell while taking an answer | the request is cleared |

An answer that arrives for a stopped Note still goes through its table,
so what the server did is settled; when no row takes it, it is kept in
the record's `:late` for the next start.

**An answer that is not Techo's is a fault, not a stop.** An answer to a
create or a replace that does not carry its request ID back, a `401`
aside, may be a proxy's (the guide, "The echo"): it settles nothing, the
same request goes again within the budget of 4, then the Note stalls, and
since what the server did is not known, the write may have landed. The
stall says how many answers came without the echo. A `413` without it is
not sent again: the Note stops ([above](#the-stops)). A
lookup's `404` whose code is not `unknown_request` is a fault too. A
`401` is `unauthorized`, echo or none.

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
| The Note's buffer has unsaved edits | save or revert them, then poll |
| Two buffers hold the file, or its buffer is read-only, is not text (`find-file-literally`), goes by another name, or holds other text than the file | close it, then poll |
| The buffer will not take the change (an `org-edit-special` session, read-only text, a change hook that fails) | nothing is written; the next poll tries again |
| A command is under way in Emacs when the write comes due, and the file is open | the next poll tries again |
| The file changed on disk since its last agreement | held; a save of an edit merges (M2b). A save of local text alone is no change (M3b2) |
| The file of an enrolled Note is gone, or cannot be read | restore it, make it readable, or forget it |
| A local edit not yet agreed, or a request not settled | it is merged into the file once the edit goes to the server (M2b) |
| The Note is stopped, or its ID is in two files | |
| In a state Techo does not know | nothing says what the state means. A move to another parent is taken (M3b3b) |
| In the server's trash, with an edit not sent | [held](#held-for-the-trash): kept here, nothing sent |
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
Note's. A null item also marks it purged (`:purged`), even after a
read's `404`; a `404` alone never does, and moves nothing. Re-keying
is M3e's; listing it is M2d2's.

<a id="the-local-trash"></a>**The local trash** (M2d1). A Note
trashed or purged on another device leaves the person's notes: its
file is renamed beside it to `NAME_trash` (`todo.org` →
`todo.org_trash`), as Org's `_archive` files are, and an untrash
moves it back, enrolled again. Nothing is sent for any of it.

- **A change of state alone writes nothing,** by an item or by a
  read: one commit moves the base, then the move owed runs. Neither
  the file nor an open buffer is touched.
- **The move owed is worked out each time** (`techo-sync-move-owed`),
  never stored: away on the server (base `trashed`, or `:purged`)
  against where the text is (`:trash`).
- **The move never replaces a file** (`techo-note-move`): the file
  gets a second name, the two names are checked to be one file, the
  old name goes, the directory is synced. Emacs 30's `rename-file`
  is not used: where `renameat2` is refused it checks, then renames
  over what appeared meanwhile ([traps.md](traps.md)).
- **The trash file is never enrolled:** a save there sends nothing.

| The move is held by | The words say |
|---|---|
| the Note itself: an edit not sent, a request out, a review, a stop | kept here; a purged Note's text cannot be sent |
| a buffer on either name | close it, then poll |
| a newer auto-save file, a second hard link, a read-only or absent directory | the cause and the fix |
| both trash names taken (`NAME_trash`, then `BASE-ID.EXT_trash`), on disk or by another record | move one away |
| moving back: another file at the name | never overwritten; whose file it is |
| a file system with no hard links | it stays here; tried again at a person's poll or a sign-in (`:unmoved`) |

A move cut by a crash is decided by which names are there and whether
they are one file, never by their bytes, and never dropped:

| At the two names | Recovery |
|---|---|
| one file under both | finishes: the old name removed, synced, acknowledged |
| the new name only | acknowledges, whatever its bytes; an edit made meanwhile is said, and the next save sends it |
| the old name only | retires the intent; the move is owed again |
| neither, or the directory gone | keeps the intent, saying so |
| two different files | keeps the intent, names both, deletes neither |

An archived Note is taken as any other (M3a4); a move to another
parent is taken too (M3b3b).

<a id="held-for-the-trash"></a>**Held for the trash** (M3a4). An
edit to a Note in the server's trash is kept in the file and not
sent: the queue core judges the step ineligible
(`techo-queue-note-view`, `techo-sync-held`), and the words say so
at each save, at a resume, in `techo-sync-behind` and in
`techo-missing`. Nothing goes while it is there:

| What happens | The edit |
|---|---|
| the feed shows the Note out of the trash | told once; released at once, by itself (M3e8a, D9) |
| a newer revision came unread (the Note was stopped, in review, or in two files) | the words say so; released at the next save, a resume, or a resolve that keeps the file |
| released | sent on its old base: a `412`, the head read, then merged and sent; a head still in the trash holds it again, in words |
| trashed again before it is frozen | held again, told once |
| purged or gone | never sent; the text stays in the file |
| the edit taken back to the agreed bytes | the file moves to its local trash, as M2d1 |

The base does not move under a held edit, so a release costs one
`412` round trip.

<a id="the-missing-list"></a>**The missing list and restore** (M2d2).
`M-x techo-missing` lists each Note whose file is missing here, or
that the server trashed, purged or no longer holds, or that has a
folder in the server's trash above it, and why. It is
worked out from the disk each time: nothing is stored, nothing is
sent, and no timer runs it. Nothing is ever sent for a file deleted
here. A Note is listed by the first kind that fits:

| Kind | When | On its row |
|---|---|---|
| unavailable | its directory is not there, empty (taken as unmounted), remote or unreadable | how to go on |
| held | a move to or from its local trash waits | the hold's words |
| purged | the server deleted it | where its text is; `RET` visits |
| trashed | it is in the server's trash | where its text is; `RET` visits; `u` untrashes it (M3e4) |
| gone | the server does not hold it | where its text is |
| deleted | nothing at its name: deleted, renamed or moved here | `r` restores; `t` trashes it on the server (M3e4); its hold and way out when held |
| folder-trashed | a folder above it, among those synced here, is in the server's trash (M3b5) | the folder's name; `RET` visits |

A directory that still holds other files, emptied of this one, cannot
be told from a deletion.

`M-x techo-restore-local-copy` brings back a file missing here as the
server has it now: one read, labelled a restore, first on the wire,
through the client-wide wait as a command; judged again at the
answer; then a new file (`techo-note-create`: a temporary file given
the name as a second name, so nothing at the name is ever replaced).
The Note rests on that revision. What was never on the server
(comment lines above the drawer, properties Techo does not sync) does
not come back, and the words say so.

| It refuses, sending nothing, when | |
|---|---|
| anything is at the name, a dangling link included | |
| the directory is not there, read-only, remote or unreadable | |
| the directory is empty | a prefix argument restores anyway: an unmounted disk shows an empty directory, and a restore there would move the base under a file that comes back older |
| a buffer visits the name | save it if it holds the Note, else kill it |
| the Note is gone, purged or in the server's trash | |
| the Note holds an edit, a request, a review, a stop, a merge or a write not finished | what holds it, and a way out that needs no file |

A read that shows the node trashed, archived or moved, another
restore mark, a `401` or no answer writes nothing; a `404` marks the
Note gone. A restore still waiting when the session ends or at a
logout is said not done. Its intent, cut by a crash: nothing at the
name, retired and said; the bytes meant, acknowledged once the
buffers allow; anything else, the file kept, the intent dropped and
said.

**Passed over:** the read of a Note forgotten while it was out. A
`link` or `unlink` item is kept since M3d5
([below](#edges-from-the-feed-and-the-replay-m3d5)).

**A page item's read the server did not answer pauses the feed:** no
answer, a `401`, a `429` or a `5xx` ends the feed's turn. The Note is
not behind for it, the cursor is not kept, and the next poll asks the
page again; items already applied are skipped, their base at the
item's revision. After a `401` the person logs in again. A read that
fails at every poll holds the page there, and its failure starts the
client-wide wait.

<a id="the-client-wide-wait"></a>**The client backs off as a whole**
(M2c2). Any `5xx`, a `429` or no answer at all to a request of the
session's own starts one wait for the whole client, kept in memory:

| During the wait | |
|---|---|
| a request to send | stays owed; nothing is sent, nothing is dropped |
| the wait's end | one probe goes, `GET /v1/changes/latest`; it spends no Note's budget, and its mark goes through the sync |
| a failed probe | the wait doubles, from `techo-sync-backoff` (never under 1 s) to `techo-sync-backoff-most` (300 s), with jitter |
| a server's `Retry-After` | a floor on the wait, whole seconds, to 900 s, with jitter |
| an answered probe | the wait is lifted; with nothing real to send it ends and is said; else the next real answer sets the count back |
| poll, push, resume, resolve, a sign-in | one probe at once, unless the server's `Retry-After` still runs: then the words say till when |
| a command's own requests (login, keys) | neither start nor obey the wait |
| a new server address, a `401`, signing out | end the wait, silently |
| an answer the client refused to take | changes nothing; a refused probe waits as long again |

So an outage costs a Note one request of its budget, not all four.
The person is told once when a wait starts (why, and till when) and
once when the server answers again; `techo-sync-down` says the same.
A node read's or a lookup's `5xx` or `429` is a fault, read again
within the budget; a page's pauses the feed. Neither stops anything.

<a id="the-poll"></a>**The poll runs by itself** (M2c3). Signed in, a
timer polls every `techo-sync-poll-interval` seconds (60; never under
0.5), the first a second after the sign-in.

| | |
|---|---|
| the interval set through Customize or `setopt` | re-arms the timer at once; nil disarms it |
| the interval set by `setq` | taken at the next tick, which re-arms or disarms and polls nothing |
| close (a lost lock too), logout | disarm it |
| a `401` | leaves it: ticks send nothing, but still decide Techo's own writes and judge the Notes behind |
| a tick during the client-wide wait | marks the feed wanted and sends nothing; it is no command, so no probe |
| a feed request the server failed | keeps its page wanted, and its loop guard; the page goes once the probe is answered |
| an error in a tick | told once; the timer stays armed |

What comes back the same at each tick is told once: the feed's stop
or pause, the wait's start (per cause), and per Note a write not
decided, a sync that failed again and an unmarked settle read. A
person's poll or a sign-in tells them again. A pause says "Techo
polls again within N s" while the timer runs, and "log in again,
then poll" signed out. `M-x techo-sync-behind` says the Note's
words, the feed's stop and the wait. A person's poll starts a feed
the loop guard stopped.

**A catch-up read the server did not answer** (none, a `429`, a `5xx`)
leaves that Note as it was, drops the rest of that poll's catch-up
reads and asks the page: a server that is down costs one read a poll,
and one Note's read cannot keep the page from the others. A `401`
pauses the feed.

**Known noise:** a node deleted after its page was read tells the
person gone, back, gone, once for each of its items; the end is right.

**What still stops the whole feed** (the cursor stays; the next
poll, the timer's or the person's, tries the same page again; told once, no loop):

| What | |
|---|---|
| A malformed page, a refused page, a mark left behind, an error in the shell | |

**A malformed page** is one the page checks refuse, as the feed model
does: a cursor missing, empty or too long; seqs out of order or past
`latest.seq`; an empty page below the seq it was asked after; an item
whose `node` is neither an object nor `null`, is another node, shows
a `snapshot` outside 1 to its `revision`, or is older than the item
(M2a1b). No server that keeps the guide sends one.

**A `410` starts the feed again** (M2a2), and so does a restore the
sync learns. In one commit the cursor goes and every Note at rest is
marked to settle; a Note with a request out stays with its hold
([restore-mark.md](restore-mark.md)). Then, in this order:
`GET /v1/changes/latest` for a new cursor, one read of each Note to
settle, the page. Until its read decides, a Note to settle sends
nothing. Its read ends one of five ways:

| The read shows | The Note |
|---|---|
| its base as it was | is confirmed: nothing written, the base takes the read's mark, an edit then goes |
| a newer revision under the same mark | takes it as a feed item |
| anything else, no local edit | takes the server's version; the message names the revision lost |
| anything else, a local edit or a file changed on disk | is in review `restored`: nothing sent or written, saves kept, resume repeats the reason |
| `404` | is gone |

A read with no answer, or whose answer shows no mark, settles
nothing and is made again at the next poll. So is the read of a Note
whose take is held (an open buffer), and of a Note whose last write
is not acknowledged. A write recovered under a mark that is not the
synced one marks its Note to settle again.

**Resolve is the way out of a review** (M2b2). A review keeps the
server's version it was decided on, and the mark of the answer that
showed it. `M-x techo-sync-resolve` keeps the file: in one commit
the Note rests on that version, and the file goes as an ordinary
edit, `If-Match` that revision under that mark. With `C-u` it takes
that version into the file, as a feed write does, and sends nothing; the
text the file held is kept (M4c1, [below](#a-review-shown-and-the-texts-kept-at-takes-m4c1)).

| Resolve meets | What happens |
|---|---|
| unsaved edits in a buffer, keeping the file | refused: save first |
| a request out, a stop, a Note not in review | refused, with the reason |
| a file past the title, body or request limit, keeping it | refused: bring it within the limit and save ([pre-checks](#pre-checks)) |
| a version that is not Org, taking it | written as a block (M3d2). Keeping an Org file sends it as `text/org` |
| a review an earlier build kept, with no version | refused: forget and enrol |
| a hold on the write, taking the server's version | the review stays and the words say why |
| a newer revision already waiting | it still waits, and the next poll reads it |
| a restore learnt since the review | the Note still waits for its read: confirmed, the file then goes under the new mark; anything else is a review again, the file kept |
| a file that already holds the version | nothing is sent |

Resume clears a stop on a Note in review and keeps the review. The
given-up request IDs of a resolved Note are dropped without a
lookup: a review follows a start again, and a copy from before it
cannot land (reasoned, not run). **A `410` to the cursor `latest`
just gave,** under the same mark, stops the feed, and stays stopped
at each poll without another start: no loop.

<a id="after-a-412"></a>**After a final `412`** (M2b3) the Note's
head is read. Then (M2b5) the give-up rule (the guide's "Giving a
request up") each request ID given up is looked up in turn; one
found landed stops the Note, and a lookup that fails is asked again
within the budget of 4 requests, which the `PUT`, the head's read
and the lookups share. A stall there says how many requests are
still to look up, or names the one not looked up; a resume goes on.
When every ID is `unknown_request`, a pure Decide
(`techo-sync-decide`) compares the base, the save and the head read
before the lookups, which must be past every request's revision:

| The head shows | The Note |
|---|---|
| a revision not past the one sent | stops at once (M3a4): the server may have been restored; a resume reads again |
| another parent | taken, and the edit merged on it (M3b3b); moved here too, to a third parent: review `parent` (M3b4b) |
| archived | taken: the edit is merged and sent to the archived Note, said once |
| trashed | taken, and the edit [held](#held-for-the-trash) |
| nothing the save changed | rests on the head; the save goes as a new request |
| other lines changed than the save's | merges: the file is written, then the merge goes as a new request |
| the same lines changed, or a merge past 1,000,000 table cells | review `prose` |
| the title changed on both sides | review `title` |
| the tags changed on both sides | merged by name (M4a1); review `tags` only for an unproven word against a removal, or for more than 50 |
| `TECHO_AT` changed on both sides | review `at` (M3a1) |
| a body not Org on either side, the save's body edited | review `content-type` (M3a1, M3d2); never a line merge |

The merge is by line, from the common base
(`techo-note-merge-body`, the prototype's; 0.19 s at the bound,
byte-compiled). It is made again from the file as it is when the
file can take a write, by the open-buffer rules. The write commits
an intent first; one commit then takes the apply, the save, and an
undo record `:merge` (base, local, remote, merged, revision, hunks).
A crash between is finished or retired at the next
session, by the file's hash. `TECHO_AT` merges as one value (M3a1):
changed on one side it is taken, on both it is a review.

**What the server is told it agreed to is the head, never the
merge.** After a keep or an apply the Note rests on the head, and
the save or the merge is an ordinary local edit: a new request ID,
`If-Match` the head's revision, the mark of the answer that showed
it. A second `412` decides again; each round needs the server to
have moved, so the client alone never loops. A proxy answering
`412` falsely while revisions rise is not capped.

A merge is held, and says why once, by unsaved edits, a command
under way, or a file that is not valid Note text or holds another
ID. A review here keeps the
head and its mark, and [resolve](#the-stops) is its way out. A
restore learnt while a Note is in such a review ends the review:
the hold decides afresh.

**A merge can be undone** (M2b4) while the file still holds it.
`M-x techo-sync-undo-merge` writes back the title, body and tags the
file held before the merge, by the open-buffer rules, and puts the
Note in review `undone`: nothing is sent until
[resolve](#the-stops). The review rests on the version the Note
last agreed with the server: the head before the merge is sent, the
merge's revision after its `200`. So keeping the file sends the
earlier text on top of it, and `C-u` takes it back.

| Undo meets | What happens |
|---|---|
| no merge, a stop, a review, a Note to settle or gone | refused, with the reason |
| a request out or not settled | refused: wait for it |
| unsaved edits, or a file that no longer holds the merge | refused |
| a file that cannot take a write | nothing changes; run the undo again |

The undo puts back the file's own `TECHO_AT` (M3a1); keeping the
file then sends it. Any save that changes the
Note drops the undo record. A second merge straight after a first
keeps the first's earlier text, so the undo reaches what the person
saved. The write's intent commits with the review in one commit; at
the next session a file still holding the merge ends the review and
keeps the undo record, a file holding the earlier text is taken as
undone, and any other text keeps the review and drops the record.
No resolve goes while a write is not acknowledged. An undone review
lasts across a start again: confirmed, it moves to the confirmed
version; otherwise it becomes a review `restored`.

**An op the guide does not list** is "this node changed", as the
guide says: the item is taken as an update is (M2a1b). **A node that
shows no `snapshot`,** or `null`, is always read: nothing says its
body is unchanged.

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
The round trip meets one, a combination to explore in the
upload model: `restore-learned` in `looking` (no model met a second
restore there), where a Note already stopped there stops again.
Outside a hold the shell takes a restore learnt in `looking` as
`checking` does (M2b5): the request is held and its node read
again. Two more, in `looking` after a `412`, stop the Note with
words of their own: a fault after a lost lookup answer, within the
budget; and a fault past the budget after a save made while
looking. A
`401` and a resume's `dispatch` in `waiting` with a base read before
the last sync have no row either, and since M2a2 the shell cannot
reach them: a Note at rest sends nothing until its read settles it. No row either for `restore-learned` in upload's
`stopped`, nor create's
`merging` and `review`: a Note resting there at a restore stops. Nor
(M1a4) for a create's `restart` in `looking` with `budget-spent`: its
lookup lost on its fourth request during a hold waits; a resume stalls
it, saying its budget is spent, and a second reads its node again.
**A record an earlier build kept in `probing`** has no row at all: the
pump sends nothing for it; a save stops it with the table's words ("no
row for state `probing`"), a resume with "state `probing` is not in this
slice". Nothing is lost: the file keeps the edit. Forget and enrol it
again to move it on ([store.md](store.md#what-is-kept-and-where)). Every
row of a state the shell carries on from, or reads in for the mark, for
an event it feeds, reads only facts the shell computes and writes only
effects it handles (a spec checks the tables).

## A landed write read back, and a create's `412` (M3b1)

- **A given-up write found landed is read back.** The lookup names
  its revision; `GET /v1/nodes/{id}/revisions/{r}` reads that copy,
  which becomes the base, and Decide works from it. A copy at
  another revision than asked is not taken: the Note stops. A
  copy's `404` reads the node to tell a purge from a server that
  lost the copy.
- **The request budget of 4 is spent by then** (the `PUT`, the
  head, the lookup, the copy), so the Note stalls once and one
  `techo-sync-resume` reads the head again and finishes.
- **For a Note this needs a restore of the server.** A given-up
  replace cannot land later: the server judges the same request
  the same way unless the revision moves. What this build does,
  not the guide's promise.
- **A create's echoed `412`** runs the same lookups. One found:
  revision 1 is read, then the head, then Decide; a merge or a
  review is handed to the upload machine. A head archived or
  trashed is taken as the upload takes it; a head under another
  parent is taken since M3b3b, unless the create meant another.
- **None found is review `identity`:** the ID is another node's,
  as when a Note file was copied. Nothing is sent, and a save is
  kept. `techo-sync-forget` writes a new ID into the file's
  drawer, by the write a merge uses, then forgets the Note; enrolled
  again it is made anew. Forget refuses, changing nothing, when the
  file changed since its last save here, a buffer has unsaved
  edits, or the file cannot be written.
- **Cancel refuses** a Note being read after a `412` (`reading`)
  and one already cancelled and watched (`watched`).
- **A timeout with url.el** sets the request's sentinel aside
  before deleting its process: url.el sent the request again by
  itself, and Emacs then asked whether to kill a running process.
  Only the round trip shows it.

## Projects and Journals as files (M3b2)

- **A file whose drawer says `project` or `journal`** syncs on the
  Note's machines, at the top level: `TECHO_PARENT` is still
  refused. Its create sends its kind and no `props`; its replace
  sends no `props`. Task and Contact files stay refused.
- **`TECHO_AT` in a folder file is local text:** never read,
  checked or sent, and kept by every write.
- **`C-u M-x techo-sync-enrol` asks the kind** of a file with no
  drawer; a drawer already there is taken as it is. Enrolment
  reads and edits the whole file, whatever the narrowing.
- **A kind edited** once the file has a record stops the Note
  (`identity-changed`): the save is not taken, nothing is sent.
  Put the kind back, then `techo-sync-resume`. In a review,
  resolve refuses either way until the kind is back.
- **A save of local text alone moves the agreement.** When the
  saved value is the latest save's, the file before it was the
  agreed bytes, and the Note is at rest (nothing pending, no
  intent, stop, review or merge), the new bytes are the agreed
  ones: the server's next change is written, the local lines
  kept. It was held for good before. Otherwise the hold stands,
  and its words say to save an edit, which merges.

## Parents at create (M3b3a)

- **`TECHO_PARENT` on a new node:** a link with or without a
  title, or a bare ID. The create carries `parent`; a replace
  never does. A write names the parent as `[[id:X][TITLE]]` when
  it is held here, and keeps a line that names the same parent,
  byte for byte.
- **A child waits for its parent's create.** The seam gives the
  record's kind, the create's parent, and the parent's record;
  the child is never due until the parent has a base. The wait
  names the parent. A create queued before its parent was
  trashed waits too, and goes at the untrash.
- **Refused at the save, before anything is queued,** in this
  order: a parent that is the node or leads back to it
  (`parent-loop`); one not synced here (`parent-not-held`); one
  that cannot hold the kind (`parent-kind`); one in the server's
  trash (`parent-trashed`); more than 63 known folders above
  (`parent-too-deep`). The save is held: kept, not sent, judged
  again at each save, released by nothing else.
- **A parent changed before the create is sent** is folded into
  the create. Changed while the create is out, the save is not
  taken; so is a change while a create given up under another
  parent may still land. Once the create is answered, it is a
  move (M3b4a).
- **No write takes a moved parent or an edited kind.** The merge
  after a `412` waits; a file agrees with the server "as it is"
  only when its kind and parent are its node's.
- **An orphan is worked out, not stored.** A create whose parent
  has no record here (`parent-not-held`), or is purged or gone
  (`parent-gone`), is held and never due. A save naming a parent
  that is not lost ends it; so does cancel. The person learns of
  it at the child's next save or in `techo-sync-behind`, not when
  the parent is lost.
- **Enrolment sends at once** when the buffer has no unsaved
  edits and the file has no record (the owner's decision 1).
- **Cancel is refused** for a create another create waits on.

## Parents from the server (M3b3b)

- **A move made elsewhere is taken.** The feed writes
  `TECHO_PARENT` by its guarded write: `[[id:X][TITLE]]` when X is
  held here, `[[id:X]]` when not, no line at the top level. Local
  lines are kept. A move is never state alone: the file is always
  written.
- **After a `412`, a head under another parent is rebased**
  (operations.md D): the edit is merged and sent once on the new
  revision, with no `parent`, and the file's line follows. A save
  already under the head's parent is taken. A save under a third
  parent stops (`life-changed`).
- **A line the person set where the server put the node agrees.**
  The merge takes it; a save naming the parent the server is known
  to hold the node under is taken; the feed writes over a file
  that differs from the agreement by that line alone. The parent
  known is, in order, the node being written, the review's, the
  head read after a `412`, and the newest the feed showed
  (`:behind`'s `:parent`).
- **The person's own parent change stands as in M3b3a:** not
  taken, and no merge, agreement or feed write removes the line.
- **A review on a moved node:** keeping the file is refused until
  the file names the node's parent; taking the server's version
  writes the line. An undone merge keeps the parent it took.
- **A create found landed under another parent** is taken, unless
  the create itself meant another.
- **A hand-off is carried on by `techo-sync-resume`:** the shell
  puts the record back in `checking`, the head is read and
  decided again. The tables have no such row.
- **A parent ID in upper case** is the same node, kept as typed in
  the file and sent in lower case.
- **Known gap:** a Note an earlier build left behind for a move,
  already read at that revision, is not read again until the
  server has a newer one; a save recovers it. No build was
  released.

## A Note's move (M3b4a)

- **A `TECHO_PARENT` change saved on a node the server holds is
  a move:** `POST …/move` with the parent, `If-Match`, a request
  ID and the mark. Only a create frozen and not yet answered
  still refuses a changed parent.
- **Two records, one base.** Content stays on the create and
  upload tables; the move runs on the queue table through a move
  record (`:move`). That record holds no base and no target: each
  send freezes from the upload's base and mark as they are then,
  and the parent is the latest save's, worked out at every
  dispatch and retry. The upload's base takes the move's revision
  and parent only from an applied or replayed answer.
- **Order.** The move is handed over only at rest: the upload
  idle, nothing to send, no ID given up. Content goes first; a
  move waiting for its target's create lets content pass; while a
  move is out, refused or stalled, content waits, with words.
- **One move, toward the latest save.** A line changed again
  before the send re-points it; the model would queue two.
- **Answers.** `200`, or a replay at the revision: the base moves.
  `409`, whatever its code: refused and kept; `techo-sync-retry`
  sends it under a new ID, to the parent the file names now; a
  line put back drops the move and the held edit goes. `404`:
  dead. No answer: the same request again. A `412` or a replay
  past the revision is read at once (M3b4b, below).
- **The save is pre-checked** as a create's parent is: a loop,
  not held here, the kind, the trash, the depth.
- **Cancel of a refused move** (decision 6) is decided first, then
  writes the server's parent into the file by the guarded write.
  It judges the file on disk: a line already put back there is
  taken as the latest save; other changes on disk, or unsaved
  edits, refuse it.
- **A given-up move that lands later** is told when the feed
  shows it, or a `412`'s head read does (M3b4b).
- **A restore learnt while a move is out:** the request is given
  up, and the settle read sends the move again on the settled
  base, or takes it as made.
- **A move behind an upload that holds a given-up ID waits,** and
  says to save an edit, which settles the ID.
- **`:behind` keeps the newest parent the feed showed,** the top
  level as nil; it is compared with the base where it is used.
- **Taking the server's version in a review** drops a move to
  make (M3b4b, below).

## A move's `412`, read at once (M3b4b)

- **A move's `412`, or a replay past its revision, is carried
  on without a stop.** The shell hands the upload to `checking`
  with a stand-in request that was never sent; the head is read
  and decided. The stand-in carries a request ID of its own, so a
  restore learnt during the read looks up a true ID.
- **Three outcomes, each told.** The head under the base's
  parent: the text is merged, and the move goes again on the new
  revision under a new ID. Under the parent the save names: taken
  as made, nothing sent; a given-up move that landed is told so.
  Under a third parent: a review of the parent.
- **The review `parent`** is at rest: it holds sends and the
  feed, keeps saves, and survives a restart. Keeping the file
  reads the head again, merges, and sends our move on it. Taking
  the server's (`C-u`) writes the server's parent line by the
  guarded write and drops the move; the text is merged, not
  replaced. Unsaved edits, or a file changed on disk, refuse.
- **The base stays the true one after either choice.** The choice
  rides on the stand-in request as the set of parents that stand
  for the base's: the server's and the base's own when kept, the
  server's alone when taken. The next decision replaces it.
- **A parent Techo wrote is never read as the person's move.** A
  request made by taking the server's parent is marked `:taken`;
  a restore during its read is always a review `restored`.
- **In any review, taking the server's version drops a move to
  make or a refused one,** and the words say so. It is refused
  only while a move is out or stalled, which no review can be
  opened over: `techo-sync-undo-merge` is refused then.
- **A file with the head's content and its own move pending
  agrees but for its parent,** with no agreed hash until the move
  lands, is cancelled, or a write is acknowledged.
- **Retry of a refused move reads the file on disk,** and is
  refused when it is not the last save's bytes, or when the
  latest save no longer asks for the move.
- **Where the shell goes past the tables:** a move's `read`
  handed to the upload's `checking`; a hand-off on a third parent
  made a review; a resolve of it put back in `checking`; a retry
  refused on disk.
- **Known:** kept, then a restore back to exactly the base: the
  held stand-in is sent as a PUT that changes no text, before the
  move (the upload table's row). A create found landed under a
  third parent still stops. A move behind an upload holding a
  given-up ID still waits (the owner, 2026-12-20).

## A folder in the server's trash (M3b5)

- **A node under a trashed folder is not trashed.** It still
  syncs, its saves are sent, and nothing moves to the local
  trash. It is listed by `techo-missing` as in the trash with the
  nearest such folder (the owner's decision 3: folders synced
  here only). A node in the trash itself keeps its own row.
- **The walk** (`techo-sync-trashed-above`) goes up the base
  parents through the records and reads nothing from the server.
  It ends at the top level, at a folder not held, purged or gone,
  and at a node already met.
- **Told once,** at the end of a page with items, and once when
  the folder is untrashed. The store field `:trashed-above` holds
  the pairs told; a pair leaves when the folder is untrashed, or
  silently when the node moves out, is trashed, purged, gone or
  forgotten. An error there is logged and holds no cursor back.
- **One judgement of "in the trash".** A folder the feed showed
  untrashed, its own edit still held, counts as out of the trash
  for the listing, the pre-check, a waiting child and the words.
  A create or move into it was held before and is now sent; the
  server judges the parent, and a refusal is kept.
- **A refusal's words name the folder.** `parent-trashed`: which
  folder, that only the folder it is filed in counts, untrash it
  or file elsewhere. `parent-gone`: the folder is deleted, file
  elsewhere. `parent-refused`: a `409` `invalid_parent` the
  records cannot explain. The code is read for the words only: a
  `409` is refused whatever its code. One with no code is told by
  its status.
- **Where the row can be stale:** a folder changed since the last
  poll; a folder or node that has not yet taken its item; a
  folder not synced here is never seen.
- **In lists and marks** (body-contract.md D4): `techo-move` does not
  offer such a folder (M4c2). A node at rest under one has no row in
  `techo-status`, so no mark (M4c4).

## Local-only text kept in place (M3c1)

- **What is local:** a CLOCK line; the drawers `LOGBOOK`, the one
  `org-log-into-drawer` or `org-clock-into-drawer` names when a
  string, and the one the node's own `LOG_INTO_DRAWER` or
  `CLOCK_INTO_DRAWER` names; a logged note at a heading's log
  position, under Org's note headings or the person's own; a
  `clocktable` dynamic block (the owner's C1 and C2, 2026-12-20).
  The settings are read by their default values. The file's own
  `#+PROPERTY:` lines and file-level drawer are read for the two
  drawer properties, as Org inherits them (M3c2); a property on
  a heading above the node is not. `org-clock` is loaded first,
  so a customised value is set before it is read.
- **Never sent, never in a value.** A save of local text alone
  sends nothing and moves the agreement, also past a kept undo
  record and while a write is out (the answer agrees the latest
  save's bytes when its value is exactly the one sent). Prose
  cannot be agreed that way: its projection differs.
- **Kept in place by anchors.** A body written from the server or
  a merge puts each run back after the image of the line before
  it, under the same headings; the file is read back and each run
  checked. A run with no place is `local-anchor-lost`; a body
  from the server holding local syntax is `body-local-syntax`.
  Nothing is written either way and the Note waits behind with
  words.
- **The bound** (M3c8d). The lines are matched by Myers' diff
  (`techo-note--diff`, `techo-note--diff-late`): the same two
  alignments the line tables gave, index for index, held by a
  fuzz against them. The bound is on the edit, not the Note:
  1,000 lines removed and added
  (`techo-note-anchor-max-distance`); past it the write is
  refused (`unrepresentable`, `:too-large`) before the work is
  done. A 2,000-line Note with 100 runs whose first and last
  lines both change is written (84 ms); a write at the bound
  costs 0.11 s. **Nothing the tables took is refused** (M3c8e):
  Myers' diff runs first, always; when the edit is past its
  bound and the lines fit `techo-note-merge-cells` cells, the
  line tables do the match. The worst such write, 999 lines
  every one rewritten, costs 0.25 s; a small edit to a long Note
  builds no table. The merge still uses the line table and its
  cell bound.
- **Read again, not kept as tried:** a write refused for a lost
  anchor, the bound, or `unrepresentable` with local text in the
  file (but for a title or a NUL). One `GET` a poll until the
  person moves the text; the cursor moves on.
- **A merge stopped by local text** is a review whose words say
  what is in the way and what each way out does. Resolve does
  not merge again: a command for that is not built.
- **Production differs:** a last line with no newline is read as
  if it had one; a Note with no local text skips the anchors;
  local text before `#+title:` is still refused.
- **Known limits:** a plain item after a CLOCK line (a clock-out
  note under Org's empty heading) is prose and is sent. A
  setting changed between sessions changes what is local: the
  next save sends the drawer or removes it from the server;
  nothing is lost here. A clock can land inside a property
  drawer the server adds around its anchor line.

## A Task heading in Org (M3c2)

Pure code in `techo-note.el`; the shell does not call it yet.

- **A file's context** (`techo-note-file-context`): its TODO
  keywords from its `#+TODO:`, `#+SEQ_TODO:` and `#+TYP_TODO:`
  lines, else the default of `org-todo-keywords`; the won't-do
  set (`techo-wontdo-keywords`, default `CANCELLED`); the drawers
  its settings name. Org's mode hooks do not run. Not read: a
  `#+SETUPFILE:`, a file-local variable. A keyword only those
  define is read as title text, status `TODO`.
- **A file's nodes** (`techo-note-file-nodes`): each heading whose
  drawer has `TECHO_KIND`, with its ID, level and bounds in
  characters. A subtree runs to the next heading with as many
  stars or fewer, blank lines included, as Org's does: two Tasks
  share no character and leave none between them. An ID twice is
  marked on both.
- **Project** (`techo-note-heading-project`): title without the
  keyword, priority or native tags; body with relative levels;
  `status` from the keyword; `deadline` and `scheduled` from the
  planning line, a moment from its property. Local text is in no
  value. A CR ending the heading line is not title text.
- **Inject** (`techo-note-heading-inject`) changes only what the
  value changed: the keyword when the present one does not show
  the status; each timestamp, its repeater, warning and range end
  kept; the title, cookie and tags kept; the body by M3c1's
  anchors. `CLOSED:` is never touched. It returns the hash of the
  bytes it read.
- **Splice** (`techo-note-splice`) puts the subtree back; every
  byte outside it is kept. It refuses bounds that are not one
  whole subtree, a new subtree that leaves its level, and, given
  the hash, a subtree changed since the inject
  (`changed-underneath`).
- **A body that would change how other nodes read is refused**
  (`unrepresentable`, `:keywords` or `:drawers`): a keyword line
  or a drawer setting coming, going or changing. In a new Task's
  body any such line is refused.
- **Enrolment** (`techo-note-heading-enrol-text`) adds the drawer
  after the planning line and returns the ID used: the heading's
  own v7 `ID` when it has one. Any other Org ID stays, `TECHO_ID`
  beside it (M4b2; a promoted TODO's too, M4b5). Refused,
  nothing written: a heading already managed (one that lacks only
  its `TECHO_ID` line gains it), one
  inside a managed heading or holding one, and any heading whose
  projection would be refused.
- **`closed`** (`techo-note-heading-closed`): the `CLOSED:` time in
  the zone given, in milliseconds; none before 1970 or when
  unreadable. The shell sends it only for a finished Task.
- **Production differs from the prototype:** a missing `status`
  is `TODO`; the Task's own heading past 14 stars is
  `heading-too-deep`; a managed heading with no ID is listed.
- **Known limits:** `* TODO [#A]Task`, no blank after the cookie,
  sends the cookie as title text, as Org's heading regexp reads
  it. Native tags before a CR are title text, as Org reads them.
- **Cost,** byte-compiled, 500 Tasks: the nodes 5.5 ms, the
  context 1.2 ms, every projection 292 ms, nearly all of it Org's
  parse. A save must project only the Tasks whose bytes changed
  (M3c4).

## The node seam (M3c3)

A refactor: nothing sent, written, agreed or said changed.

- **One place reaches a node's text.** In `techo-sync.el`, the
  section "The node seam": `techo-sync--node-read`, `-project`,
  `-hash`, `-inject`, `-write`, with `techo-sync--name` and
  `techo-sync--node-at`. Each takes the node's record. A spec
  reads the source and fails on a call of `techo-note-read`,
  `-project`, `-inject`, `-write` or `-replace-and-write` outside
  it (`techo-store-test-only-the-node-seam-reaches-a-nodes-text`).
- **A record's shape** (`techo-sync--node-shape`): `file` when the
  record has no `:shape`. Any other shape signals until M3c4;
  each function chooses by shape exhaustively, so one a later
  slice forgets signals too.
- **The hashes are the node's:** `:hash`, `:agreed-hash` and an
  intent's `:before` and `:after`. For a file node the node is
  the file, so a store from before opens unchanged.
- **The commands find their node at point**
  (`techo-sync--node-at`): forget, cancel, retry, resume,
  resolve, undo-merge, behind. For a file it is the file's
  record.
- **Since M3c4** a record with `:shape heading` reads, projects,
  hashes and is named through the seam; inject, write and create
  for a heading still signal and no path reaches them (M3c5's).
  The rule spec also names the heading, enrolment and restore
  functions and a direct `secure-hash`, and reads the list of
  shell files from the directory.

## Task files (M3c4)

One file, many nodes: each enrolled heading is a Task with its own
record, hash, create and replace.

- **Enrolment** (the owner's C3). `C-u M-x techo-sync-enrol` in a
  file with no Techo drawer offers "tasks": the file becomes a
  Task file and no drawer is written. In a Task file,
  `techo-sync-enrol` in a heading enrols that heading. In a plain
  file not enrolled, with point in a heading, it asks once: a
  Task file with this heading, or a Note. The file's shape is in
  the store (`:task-files`): a Note whose drawer is deleted is
  never read as a Task file, and a Task file that gains a
  file-level drawer is refused.
- **`CANCELLED`** (C7): asked at a Task file's enrolment when no
  done keyword is in `techo-wontdo-keywords`; yes writes the
  `#+TODO:` line as the person's own edit; no enrols anyway.
- **The save** of a Task file is one store event. The file's
  context and nodes are read once; only the Tasks whose subtree
  hash changed are projected, all of them when the context
  changed. A Task's `:hash` and `:agreed-hash` are its subtree's:
  a sibling's save, or text between Tasks, sends nothing for it.
- **The requests.** A create sends `status`, `deadline`,
  `scheduled`, and `closed` only for a finished Task: its
  `CLOSED:` time in this zone, else the save's. A replace sets
  the two dates, leaves `status` and `closed` out, and sends back
  the members it does not know. Kind is data on the create and
  upload tables; M3b3a's parent rules apply.
- **Three stored marks hold a Task; nothing of it is sent.**
  `techo-sync--may-step-p` asks them, and both hand-offs carry
  them (`techo-sync--hand-off-keys`; a spec reads the source and
  fails when a mark that holds a node is not carried).

  | Mark | Set when | Cleared when |
  |---|---|---|
  | `:missing` | the heading is in no enrolled Task file at a save | it is back at a save, or the Task is forgotten |
  | `:id-changed` | a Task went and a heading with another ID and the same value came, in one save | the old ID is put back, or the old Task is forgotten at the heading |
  | `:held-context` | the file's keywords or drawer settings changed how the Task reads, its own bytes the same | the context is back, or the Task's own text is edited |

  A request already out is not recalled; the words say so.
- **Identity in a shared file.** An ID twice in a file blocks
  both (J9). A heading cut into another enrolled Task file keeps
  its record and is judged there in the same event.
- **Forget in a Task file.** At a synced Task: forgotten; its
  `TECHO_KIND` line goes, its `ID` stays. At a managed heading
  with no record: the line goes. In the `identity` review: the
  heading takes a new ID, as a Note does. Outside every Task:
  Tasks no longer in the file are offered by title; with none
  left and no managed heading, the file is un-enrolled. Forgetting
  a heading never un-enrols the file.
- **A buffer edit made for the person** (the drawer, the
  `#+TODO:` line, a forget, a new ID) goes through
  `techo-sync--change-buffer`: widened, the narrowing and point
  kept, and only when the buffer holds exactly the text the
  offsets came from. It is made before the store change that
  depends on it, inside the event.
- **Held for later slices,** each with words and never a write:
  a keyword change that maps to another status (M3c6); restore of
  a Task (M3e). The local trash never moves a Task file. The
  writes into a heading are M3c5's, below.
- **Known limits:** a change made to a Task file outside Emacs is
  seen at its next save; an ID edited together with the body is a
  new Task, the old one held as missing; file-node enrolment
  inserts its drawer after the store event, as M1 decided.
- **Cost,** byte-compiled, a 500-Task file: one Task changed,
  25 ms; the context changed, 574 ms; 500 new Tasks, 768 ms.

## Into a heading (M3c5)

The server's versions are written into a Task's heading: the
feed's write, the merge after a `412`, undo, resolve, recovery,
the settle.

- **The write.** The seam injects into the subtree found by its
  ID and splices it back; the write is the guarded whole-file
  write. The receipt, the agreement and the intent hold the
  subtree's hash. No byte outside the subtree changes, and a
  sibling's unsent edit is no reason to hold. After a write the
  agreed value, both hashes and the latest save describe the
  bytes written: nothing is sent.
- **When a Task is written:** its subtree is the agreed one,
  nothing of it is pending, and no mark holds it. A buffer of the
  file with unsaved edits holds every Task in it (A3).
- **The file's context is judged at every read for a write or a
  send.** The lines that set it are outside the subtree, so its
  hash cannot show them changing on disk (git, another editor).
  When the Task, projected under the context now, reads otherwise
  than under the record's `:context`, nothing is written, merged
  or sent: local text could be read as body. Reading the same,
  the path goes on and the record takes the new context in that
  path's commit. A changed `techo-wontdo-keywords` is such a
  change.
- **One read.** A write is judged on the text it is made from;
  a file changed after that read makes the guarded write give up.
- **A write cut before its acknowledgment.** Recovery finds the
  subtree by ID in its file and judges by its hash. A save never
  takes the intent's own bytes as the person's edit. Under a
  context that reads the Task otherwise the intent waits; the way
  out is the setting put back, or forget. A heading cut into
  another file drops the intent; that file's save then meets a
  `412` and merges to nothing.
- **Status.** The keyword agreeing with the server's status: an
  incoming status is written as the keyword, one that already
  shows it kept. The keyword showing another status than the
  base's is the person's change, sent as a command since M3c6;
  what a write does then is the status rebase, below. The
  comparison is with the base's status, not `:agreed`'s, which
  can hold the person's own. A keyword saved alone while a write
  is out is not agreed by that write's answer.
- **Agreed again** (headings only): a save whose every sent
  field equals the agreed value with the server's status, with
  nothing out, pending or held, agrees its bytes whatever the
  bytes before were. So a keyword put back, with the log line
  Org adds, releases the Task.
- **`closed` is set aside** when two saves are compared; only a
  create sends it.
- **The merge.** `deadline` and `scheduled` each merge as one
  value, with reviews `deadline` and `scheduled`. The status is
  the head's. Undo puts back the person's body and dates and
  keeps the server's status: the old keyword written back would
  read as the person's change.
- **`WONTDO` with no keyword to show it** (C7) is held with words
  that say to add a new keyword after the bar in `#+TODO:`; the
  read is not kept as tried, and such a merge waits.
- **Elsewhere:** a Task trashed or purged on another device stays
  in place, held and listed. A Task made on another device is
  appended to the capture file (M3c8c, below).
- **Not fixed:** an edit on top of a write cut before its
  acknowledgment opens a prose review, as for a Note.
- **Cost,** byte-compiled, one Task's write in a 500-Task file:
  14 ms; the whole answer 46 ms. A file's headings are remembered
  for the last text read.

## Task commands (M3c6)

A keyword change the person saves is sent as `done`, `wontdo` or
`reopen`.

- **One step, on the node's `:move` record** (the owner's C6),
  beside a parent move: handed over at rest and handed back, as
  the move is. No stored key was added. Order: content, a move,
  the status step; a step passes a move waiting on its parent.
- **The op is worked out at dispatch** from the latest save
  against the status the Task will have once any command out is
  made (A7): TODO, DONE, TODO before it goes sends nothing; a
  keyword of the same status (`NEXT`) is no step. A Task created
  finished needs none: its create carries the status.
- **The request:** `POST /v1/nodes/{id}/{op}`, `If-Match`, a new
  request ID at each dispatch, the mark, no body.
- **The answers.** `200`, or a replay at the revision: the base
  takes the revision and the answer's props and keeps its prose
  (the answer has no body); the bytes are agreed only when the
  keyword shows the new status. No answer, `429`, `503`, no echo:
  the same ID again. `404`: dead. A `412`, and a replay past the
  revision, are read at once (M3c7, below).
- **A `409` meets no row** of the queue table for a command, so
  the Task stops with words; nothing is resent. The guide's fixed
  order of checks means a `409` cannot follow a right revision.
  Cancel and retry of a refused command are built and cannot be
  reached in production; a row is model work, not done.
- **The status rebase** (operations.md D, two of its three
  outcomes). B is the base's status, K the keyword's, V that of
  a version about to be written: the feed's, the head after a
  `412`, the merge, a settle's.

  | V | The write | The step |
  |---|---|---|
  | is B: the other side left the status | written with the person's keyword kept; the base takes V's revision | stays, and goes on the new revision |
  | is K: both made the change | written | dropped |
  | a third status | the review `status` (M3c7) | waits for it |

  After a kept write the base is the version, `:save` the bytes
  written, `:agreed` those with the base's status, and no agreed
  hash until the command's `200`. So an edit and DONE saved
  together, meeting a `412`, merge and then send `done`.
- **A command is not sent** while a newer version is known to
  wait (it is written first), nor while a write waits for its
  acknowledgment. When that version cannot be written the Task
  says which command waits and why.
- **The trash.** A command for a Task in the server's trash is
  held and said once. A Task whose only pending work is a command
  takes a trash or untrash into its base, writing nothing, and is
  read like any Task behind once the feed shows it out: the
  command goes after that write.
- **`CLOSED:`** is never touched by an answer. A repeating Task
  Org marks done and back sends its new date and no command.
- **Production differs:** A7, by decision; the base takes the
  answer's whole props; a `409` stops.
- **Tests:** a strict server (`techo-sync-test-strict`) answers
  `412` to a write not on the current revision.

## A command's `412`, and the review `status` (M3c7)

- **Read at once,** M3b4b's way: a command's `412` hands the
  upload a stand-in request and the head is read; a replay past
  the revision reads the copy at `/revisions/{r}` first. The
  status rebase then decides. The other side left the status: the
  head is written with the keyword kept and the command goes
  again on its revision under a new request ID. The head shows
  the keyword's status: taken as made, said once. A third: the
  review. The person's unsent body edit is merged and sent once,
  before the command.
- **A given-up command** goes to the give-up rule's lookups at
  that read: found landed, its copy is read back and the rebase
  decides; not found, it goes again under a new ID.
- **A stand-in never reaches the wire.** It carries `:stand-in`;
  where the table would send one found "as it was" after a
  restore, the shell rests the upload on the base and drops it.
  The strict test server fails on a stand-in's ID. M3b4b's move
  stand-ins are not so marked and still send an empty replace
  there (known).
- **The review `status`:** both sides changed the status to
  different values, met at a command's `412`, a feed write, a
  merge or a settle. Idle, like `parent`. Keep: the server's
  version is written with the keyword kept and the person's op
  goes on the head. `C-u`: the server's keyword is written, no
  command; the request is marked `:taken`, so a restore during
  its read is a review `restored`, never a command.
- **`C-u` in any review takes the server's status** and drops a
  command not yet made, with words, as it drops a move.
- **Keep in any other review rebases the status** as Decide does
  (the review, M3c7: keep had sent a `reopen` nobody made).

  | The file's keyword | The review's version | Keep |
  |---|---|---|
  | the status last agreed | another status | writes the server's keyword first; no command |
  | changed by the person | the status last agreed | keeps it; the command goes after the file |
  | the version's status | | nothing |
  | changed by the person | a third status | the review `status` |
  | any, in a review `restored` | another status | keeps it; the command goes after the file |

  After a restore the base is no history of who changed what, so
  there the file is what the person keeps, status and text alike
  (decided 2026-12-21, told to the owner).
- **Two reviews on one Task** (parent and status) each carry the
  other's choice: each is asked once, then the move and the
  command go once each.
- **No status is left held.** Every triple of base, keyword and
  version over the three statuses ends at rest or in a review.
- **After a review `parent` is kept, keep in a prose review that
  follows is allowed** (M3c8d; M3b4b refused it): the prose goes,
  then the move. Only while the version is under one of the two
  parents the choice was made between and the file still names
  the parent chosen (`techo-sync--parent-kept-p`), and never in a
  review `restored` or `undone`, where F1 stands. A parent named
  since refuses; a third parent on the server is the review
  `parent` again.
- **Known:** a Task with its parent and its status both taken
  holds one `:taken`. A restore learnt then is still a review
  `restored`; its words name only the field taken last.

## Promotion, pure (M3c8a)

Pure code in `techo-note.el`; the shell calls it since M3c8b.

- **The cut** (`techo-note-promote-cut`): a TODO subtree leaves a
  Note, `[[id:ID][TITLE]]` stands where its heading line began,
  and the Task is appended to the capture file's text at level 1
  with its drawer. Keyword, priority, native tags, planning,
  `CLOSED:`, its own properties and local text travel byte for
  byte but for the stars. No `TECHO_PARENT` (C8). The TODO's own
  v7 `ID` is kept, so the Task's ID is the cut's `:task-id`. Any
  other Org ID stays, the new node ID beside it as `TECHO_ID`,
  and the link names the node (M4b5).
- **The Note and the capture file are read under their nodes'
  pairs** (M4b5): `NOTE-CONFIG` and `CAPTURE-CONFIG`, in the cut,
  in recovery and at an arrival. A Note enrolled beside an Org
  ID, or re-keyed, is promoted out of as any other; its own lines
  stay.
- **Refused, by name:** no keyword, done or won't-do; already or
  nested managed; not in a Note; a TODO that has a `TECHO_ID`
  (`outside-slice`), or a drawer Org does not read
  (`drawer-invalid`); an ID of the Task's, its Org ID too, on
  another ID line of the Note, on a second one in the TODO's own
  subtree, or on any of the capture file (`id-taken`); the link line already in the Note
  (`link-taken`); and `unrepresentable` when the Task would
  read otherwise in the capture file (`:capture`), when a line
  is local text in one reading and body in the other
  (`:local-in-task`, `:local-in-note`), when the link would join
  the element above it (`:link-joins`: an affiliated keyword, a
  footnote, a list item), or when the subtree holds a setting
  Org reads file-wide (`:file-setting`).
- **`:made-local`** names what of the TODO stops syncing once it
  is a Task: native tags, the priority, `CLOSED:`, a repeater, a
  range's end, its own properties. In a Note they were body. The
  shell tells the person (M3c8b).
- **The intent** (`techo-note-promote-intent`): both nodes' IDs
  (an Org ID is read from the Task's text), the capture file, the
  Note's hashes before and after, the cut's start, subtree and
  link, the Task's text and value, and the write-start marker.
  The after-text is rebuilt from these, not stored.
- **Recovery** (`techo-note-promote-recover`) decides the next
  step from the two texts as they are: `write-target`,
  `write-source`, `finalise`, `retire` or `review`. The Task is
  found by its own ID: one heading whose subtree is the intent's,
  blank lines at its end aside, whatever else in the file
  changed. Absent before the marker: written. Absent after it,
  twice, or differing: a review.
- **Production differs from [task-promotion.md](task-promotion.md):**
  an edit elsewhere in the Note does not stop a promotion. When
  the subtree's exact bytes still stand at a heading, once, and
  the link is nowhere, only those bytes become the link. A Note
  is taken as already cut only when the link stands once, the
  subtree at no heading, and no line equals its heading line.
  Anything else is a review. A blank line is not added inside an
  open Task; the blank lines after the subtree stay in the Note.
- **Known, safe:** a review where none is needed for twin TODOs
  after the cut, for a subtree at the end of a Note with no final
  newline once a heading follows it, and for a Task refiled to
  another level.

## Promotion in the shell (M3c8b)

`M-x techo-promote` at a TODO in an enrolled Note; the capture
file is `techo-capture-file`, enrolled as a Task file first when
it is not one.

- **Refused before anything is stored:** a buffer of either file
  with unsaved edits, moved, one of two, read-only or not UTF-8;
  the two names one file; an intent open on the Note or a
  promotion on either file; a file blocked or with a newer
  auto-save (`techo-sync--write-blocked`, the check every worker
  write shares); a Note not at rest, but for a create not yet
  answered (A11); a record already holding the Task's ID; its
  Org ID a node's here, or another node's Org ID, or either ID
  the Task's of another open promotion (M4b5); and every refusal
  of the cut.
- **The protocol** ([task-promotion.md](task-promotion.md)): the
  intent on the Note's record (`:promotion`) in one event before
  any write; the marker before the capture file's first write;
  the capture file, then the Note, each by the guarded write
  (the capture file made when missing, never written over); one
  transaction then makes the Task's record and its create, takes
  the Note's save with `:dependency` on the Task, and retires the
  intent.
- **The Note's replace waits for the Task's `201`** (D9). It is
  what takes the TODO off the server, so it never goes while no
  Task is there.
  - **The wait follows the link:** kept while the Note's latest
    save holds an `id:` link to the Task; a save without one
    clears it. Putting the TODO back in place of the link and
    saving is the way out that always works, and every hold's
    words name it.
  - **A Task a Note waits on is not dropped:** forget (at its
    heading, after its heading went, after an edited ID, in its
    `identity` review, at a heading with no record) and cancel
    are refused until its create is answered or the wait is
    cleared.
  - Each state of the Task has its words on the waiting Note:
    not saved yet, twice in its file, gone from its file,
    refused, in review, stopped, its ID edited, read otherwise.
- **The reservation.** While the intent is open no save of the
  Note or of the new Task is taken, no feed write goes into
  either, no step of either is sent; forget, cancel and restore
  of the Note are refused. Other nodes of both files sync.
- **Recovery** runs at the store's open and at each poll, by the
  pure decision on the two files as they are. A file that cannot
  be read as text is held, never taken for missing.
- **`M-x techo-promote-abandon`** drops the attempt and writes
  into neither file. It judges by the exact subtree and by any
  link to the Task, and says what each file holds. A link left
  in the Note keeps the Note waiting. Text standing in neither
  file is first kept in a new file beside the Note,
  `NOTE.promoted-XXXXXXXX.org`, never over a file, and on the
  kill ring; the intent is dropped only after that file is on
  disk, and abandon is refused when it cannot be. Refused too
  while either file cannot be read.
- **Told at promotion:** what of the TODO no longer syncs as a
  Task (`:made-local`); and once, as its record is made, that
  links by an Org ID it kept open here only (B3, M4b5).
- **The TODO's Org ID** (M4b5) is the new record's `:org-id`,
  and goes into Org's table. It is judged again before every step
  of the promotion: another node's by then, the promotion is held
  in review, that step writes neither file, and nothing is sent.
  It goes on by itself once that node is forgotten.
- **Known:** one promotion per Note until its Task's create is
  answered; two devices promoting one TODO make two Tasks; a
  write that fails after the marker is a review; the Task before
  the new one reads "changed" until the capture file's next save
  when a newline was added to it; a dirty or stale capture buffer
  holds recovery, where the probe reviews.
- **For M3c8c:** `techo-sync--capture-append` (the capture file,
  its read, the text, the marker commit) is the guarded append.

## A Task made on another device (M3c8c)

A feed item for a live Org Task this device has no record of is
appended at the end of `techo-capture-file` as a managed heading
(the owner's C5). Any such Task, not only a new one: an older
Task arrives when it next changes.

- **Never when its ID is already here:** any `:ID:` or
  `:TECHO_ID:` line, managed or not, in any enrolled file on
  disk, or the Task of an open promotion. So a forgotten Task
  does not come back as a second copy. Said once, with the ways
  to have it again: `techo-sync-attach` at the heading (M3e9); or
  take the ID line out, or delete the heading, and save, and its
  next change elsewhere appends it.
- **An enrolled file that exists and cannot be read as text**
  (CR LF, a coding, no permission) holds every arrival, and is
  named once a session: its IDs are unknown. A file that is gone
  holds no IDs.
- **Only into an enrolled Task file.** Otherwise the Task waits
  in the store's `:arrivals` (ID, revision, why; at most 100),
  told once a session with a count. Each poll judges the list;
  once the capture file can take them, each is read by one `GET`
  before the page, in feed order. Past 100 this is said, and a
  Task arrives at its next change. Tasks older than this
  device's cursor wait for the bootstrap (M5a). M5 slices A5 and
  A6 end both (planned 2027-01-01): a node with no record here is
  owed until it arrives, and the bound goes.
- **The protocol:** the record and the intent (`:intent (:arrival
  t …)`) in one commit before any write; the marker; the guarded
  append (`techo-sync--capture-append`); the acknowledgment, which
  agrees the bytes written. Nothing is sent.
- **Recovery** (`techo-note-arrival-recover`) decides from the
  file as it is. The heading there as written: acknowledged.
  Absent before the marker: appended. **Absent after the marker:
  never appended again;** the record is held `:missing`, and the
  way out is forget, then `techo-sync-attach` with its ID (M3e9)
  or its next change elsewhere. Edited or
  twice: the intent is dropped, the record agreed on what was
  written, and the next save sends what differs.
- **The marker is taken back** when the write did not replace the
  file: the buffer refused, the file changed underneath, or, after
  any other error, the file read again is byte for byte the text
  the append was made from.
- **Held:** a buffer of the capture file with unsaved edits, a
  newer auto-save, a block, a promotion open, another write
  intent on the file, a body the file would read otherwise, a
  status with no keyword to show it (C7).
- **While it arrives** no save takes the heading and nothing
  steps for it; a later item falls behind and is written after
  the append. Trashed or purged before the append: dropped,
  nothing appended. Archived Tasks arrive.
- **Known:** an enrolled file away for a while (an unmounted
  drive) reads as gone, so a Task forgotten in it can be appended
  again; an ID standing only in an unsaved buffer does not count,
  and the duplicate-ID rule then holds both copies; a refusal the
  capture file caused is kept as tried until the Task changes
  elsewhere.
- **Cost:** per unknown Task, one read and one hash of each
  enrolled file; ID lines are scanned again only when a file's
  text changed. Not timed.

## A body that is not Org, pure (M3d1)

Pure code in `techo-note.el`. The shell takes such a body since
M3d2 (below).

- **Which types are Org** (`techo-note-org-type-p`): the guide's
  rule. The part before any `;`, spaces trimmed, equals `text/org`
  without regard to case. The value keeps the server's string
  exactly, an Org variant's too.
- **A body that is not Org is one source block,** `#+begin_src
  LANG`, escaped as Org escapes source lines; the projection
  unescapes it. The language comes from the type before `;`
  (`text/markdown`: `markdown`), else `text`. A block already
  there keeps its fence lines.
- **Read back exactly:** CR LF, a lone CR, `#+end_src` lines,
  lines starting `*`, `#+`, `,*` and `,,`, an empty body.
  **A body with no final newline is read with one,** as an Org
  body is; the server's copy is kept exact by M3d2, which sends
  the base's body, never the block.
- **Refused** (`unrepresentable`): U+0000 in the body; a type
  with a space at either end. `foreign-body-malformed`: a type
  that is not Org whose text is not exactly one block.
- **The save check** (`techo-note-save-refusal`, base and value):
  `read-only-body` for an edited block, `content-type-changed`
  for an edited type. Two spellings of the Org type are one type
  (M3d2).

## A body that is not Org, in the shell (M3d2)

M3d1's guards are gone. A Note or Task whose type is not Org
syncs: its body is a read-only block, and its title, tags,
parent, keyword and dates sync as any node's.

- **The replace rule** (`techo-sync--request-content`). On a
  base that is not Org the request carries the base's `body` and
  `content_type` byte for byte, never the block read back (which
  has a final newline). On an Org variant's base: the file's body
  with bare `text/org`. A new node: `text/org` only.
- **A replayed or given-up answer** rests the base on the body
  and type that went on the wire (`techo-sync--answer-content`),
  not on the value. It relies on the agreement not moving while
  the request is out.
- **The hold.** A save whose block or type line differs from
  the agreement (`techo-note-save-refusal`, judged against
  `:agreed`) holds the whole node through the pre-check's
  machinery: no replace, move or command goes, and the feed
  writes nothing over it. Judged at a save only. A new node or
  an enrolled heading of a type that is not Org is a held
  record; nothing is sent. A type line taken out reads under
  the agreed type (`techo-note-typed`).
- **`M-x techo-sync-revert-body`** puts the agreed block back by
  the guarded write and takes the file as a save. No intent: cut
  after its write, running it again writes nothing. The text it
  replaces goes to the kill ring. Refused for an Org body,
  unsaved edits, a broken fence, a pending intent.
- **Never merged.** With a body not Org on either side, a save
  whose body is the base's takes the head's body and type and
  merges the fields; an edited body is the review `content-type`.
- **A type changed elsewhere** is taken at rest, both ways, and
  said with the revision that holds the old text. When the
  file's body was not the agreed one, the words say the text is
  not on the server and is gone from the file. Said at recovery
  too.
- **Keep, when the file and the version are both blocks:** the
  version's block is written first (`techo-sync--keep-takes-block`),
  then the person's fields go with the server's exact body. The
  block is judged again on the read the write is made from; a
  block that is neither the agreed one nor the version's, or a
  file made Org since, refuses the keep. Never written when the
  review `status` opens instead.
- **Restore, undo, arrivals, heading enrolment and the new ID at
  forget** take such a node. A TODO inside a block is not a
  heading and is not promoted; a TODO whose own type is not Org
  is refused.
- **The protection** (`techo-note-protect`): a `read-only` text
  property from the `#+begin_src` line to the `#+end_src` line.
  Put on at a visit, a revert, an Org mode start (indirect
  buffers by their base), the session's open, each save and each
  of Techo's own writes. A copy filter keeps it out of killed
  text; Org's export copy has it stripped. Techo's writes yield
  only to its own property, never to a read-only buffer.
  - `delete-trailing-whitespace` at a save skips the block
    (Emacs 30): the save goes and nothing is held.
  - `C-c '` opens; its exit is refused with Techo's words and
    what was typed there is lost. With Org's default
    indentation an unedited exit is refused too.
- **Known:** a subtree holding a block cannot be cut, refiled or
  archived; typing at the very start of the `#+begin_src` line
  is allowed and breaks the fence (the save says so, nothing is
  sent); `ws-butler` is not tested; no kill trip runs the revert
  or an arrival of such a Task.
- **Cost:** a feed write of a 1 MiB Markdown head 178 ms; the
  protection pass on a 1 MiB Org buffer 2.9 ms; M3d1's extra
  read at each write is gone.

## Edges, pure (M3d3)

Pure code; the shell calls the edge core since M3d4 (below).

- **The sets** (`techo-note.el`). `TECHO_MENTIONS`,
  `TECHO_RELATED` and `TECHO_BLOCKS` are owned keys, each read
  into the value as a sorted set of node IDs, present only when
  it lists one. A member that is no node ID, or the node itself:
  `links-invalid`. **Production differs from the prototype:** an
  upper-case member is read in lower case, not refused.
- **Never written.** An injection takes the sets out of what it
  writes and reads back (`techo-note--without-links`): a
  person's line stays byte for byte, in place (138 cases run by
  the review). A set is no content: `techo-sync-pending-p`
  ignores it.
- **The edge core** (`techo-queue.el`, "Edges"): a hand port of
  the operations model's edge record
  ([operations.md](operations.md#links-g)), one record per
  source, type and target. Intents from a save's difference
  (`techo-queue-edge-intents`, `-born`), when a link may go
  (`-condition`, `-next`), the freeze, the answers, rule 5's
  lookup, moot, a feed item (`-item`). Its twins of the model's
  sixteen named link specs are `techo-queue-test-twin-…`.
- **Production differs from the model:**
  - An end with no record here is taken as made (A6). The
    source must be given, or the core stops.
  - A moot link asked for again goes again, unless an end is
    lost here. The model's moot never ends.
  - Feed items, which the model does not cover. An item with the
    ID out is its landing. An ID whose answer made no change
    (`:unchanged`: a `200`, a `404`, a `409`) is a late copy and
    takes the page's end state. Any other ID of ours is no news.
    A peer's item that undoes a wish the server held drops the
    wish; a wish not yet met stands.
  - An item for an edge whose request is out marks it
    `:read-due`: nothing more is frozen until the node's links
    are read (`techo-queue-edge-read-due-p`, `-links-read`), the
    guide's rule 4. M3d5 calls it.
- **A person can see:** a malformed `TECHO_MENTIONS` is
  `links-invalid`; `TECHO_RELATED: [ ]` is no longer refused; a
  few refusals name another rule first.
- **Known:** a new wish on a held edge does not end the hold;
  retry does (M3d4).

## Link steps in the shell (M3d4)

M3d3's guard is gone. A member added to `TECHO_MENTIONS`,
`TECHO_RELATED` or `TECHO_BLOCKS` and saved makes a link; one
taken out removes it; offline too.

- **On the record:** `:edges`, the edge records, and `:links`,
  the baseline: the sets of the last save whose steps were
  taken. Intents are a save's difference from the baseline, in
  the save's transaction (`techo-sync--links-saved`). A save
  held or refused here does not move it. At enrolment, at a
  heading's enrolment, for a promoted Task and for a new ID,
  every member is new. The hand-off keeps both keys.
- **Not content.** The sets ride in the value and
  `techo-sync--same-save-p` leaves them out: a link-only save
  sends no replace, and the next feed write goes.
- **The request:** `PUT` or `DELETE`, `Techo-Request-Id`, the
  mark of the last sync, no `If-Match`, no body. The freeze is
  committed before it leaves; a copy after a timeout or a
  restart carries the same ID.
- **Order.** In a node's turn: its owed request, its due step
  (create, replace, move, command, recovery), then at most one
  link step. A link waits for its source's create. None goes
  while the node is stopped, in review, held, reserved by a
  promotion or backing off.
- **Answers:** `201`, `200` present; `DELETE` `204`, `404`
  absent; `PUT` `404` moot; `409` `wrong_state` held, and sent
  again by itself once an end changes here. An answer no rule
  takes (a `400`, another `409`) rests the link moot with words
  (`techo-queue-edge-refused`); the Note goes on. A `401` decides
  nothing. Four copies or lookups with no answer: stalled, said.
- **Rule 5:** a link out when the mark changes is looked up
  before it goes again; `unknown_request` sends it again
  unchanged.
- **A file written from the server asks to unlink nothing.** A
  restore's acknowledgement makes the baseline the restored
  file's sets (none) and drops every wish not yet met
  (`techo-sync--links-written`); links the server holds stay. **A
  restore is refused while a link of the node is due, waiting or
  out** (`techo-sync--links-unsettled`), as for an unsent edit;
  only held and moot wishes are dropped. A feed write changes
  neither baseline nor wish.
- **A resolve takes the file's link lines,** keep or take, in the
  event that puts the resolved record: the file as it stands is
  a save whose steps are taken.
- **Retry** (`techo-sync-retry`) sends a stalled request again
  under its ID and reopens a held or moot link, unless an end is
  lost here. **Cancel** drops wishes not yet met with nothing
  out; the line in the file stays. **Forget** drops the edges and
  sends nothing.
- **An answer for a Note no longer synced is passed over**
  (`techo-sync--note-answer`): a create's `201` after a forget
  made a ghost record before (older than this slice).
- **Production differs from the model:** retry and cancel
  (`techo-queue-edge-retry`, `-cancel`), the refusal, the budget.
- **Known:** cancel also drops a wish that only waited its turn. A
  member listed at a create and taken out before its `201` sends
  one `DELETE` that finds nothing. Links made or removed elsewhere
  are seen since M3d5 (below).
- **Cost:** a save of a Note listing 500 links 186 ms; each link
  step then about 39 ms, for every event rewrites the record
  that holds every edge (10 links: 4 ms and 2 ms).

## Edges from the feed, and the replay (M3d5)

Links made anywhere are kept in the store
([store.md](store.md#what-is-kept-and-where)): `edges` and
`heads`. `techo-links` shows them (M3d6, below).

- **A page's links commit with its cursor,** in page-done's one
  transaction: every `link` and `unlink` item, every item's head,
  every purge. A malformed `link` stops the feed.
- **A held source's item goes to the edge core too**
  (`techo-queue-edge-item`): the landing of our request, a late
  copy, a peer's item (D4). An item for an edge with no record
  here makes none. A link line in a file is never written.
- **`link: null`, or none:** the source's links are read, every
  page, before the page's items are applied and the cursor kept.
  The read is stamped with the page's `latest.seq`.
- **Order by seq, not by arrival.** An edge keeps the seq that
  last set it and changes only for a later one; a removal keeps
  its row. A read of a source's links outranks every older item
  of that source (`heads.read`). A purged node leaves a tombstone:
  no edge to or from it is kept again until a start again.
- **`node: null`** drops the node and its edges; held edges to it
  go moot.
- **`:read-due`:** a step of the node's link turn reads its links
  (`GET …/links?type=`, paged) and calls
  `techo-queue-edge-links-read`. A read counts one request of the
  edge's budget; the count starts again when a request settles.
- **Only Techo's `not_found` `404` drops a node.** Any other `404`
  is no answer: the feed pauses with its cursor kept. A read whose
  `next` comes round again is refused. A read's answer is judged
  by its mark. A `next` that is neither text nor null is no page.
- **The replay** (D6) reads the feed from no `after`, 100 items a
  page, up to where the live cursor stood, and applies edges and
  heads only: no record, no file, no step, not even an edge's
  `:ack`. Owed after the schema-1 upgrade, at a new store's first
  `latest`, and at every start again, which first forgets edges,
  heads and tombstones. Its place commits with each page; a kill
  re-reads one page. A `410` to one of its own cursors begins it
  again at the next poll, one cycle a poll at most.
- **Beside the live feed:** the pump sends Notes' requests, then
  the live feed, then one replay page. A replay page holds the
  wire through its reads of links; a save waits behind them.
- **`techo-sync-replay-limit`:** the page size; `nil` holds the
  replay back, still owed. The unit specs bind it `nil`.
- **Known:**
  - During a replay the store's links are partial.
  - Removed edges keep a row each until a start again.
  - A record's `:ack` can be stale where only the replay learnt of
    a peer's change; the links view reads `edges` for it (M3d6).
  - No server at the pin writes `link: null`: unit specs only.
- **The guide is silent** (sent to the owner): `link` is on every
  link item; a read made after an answer sees every change up to
  its `latest.seq`; `link: null` items against later ones;
  following `next` ends. The client is safe either way on the
  last two.
- **Cost:** a replay of 10,000 items 0.79 s; a live page of 500
  peers' unlinks on one Note 0.16 s; the upgrade of 10,000
  records 0.8 ms.

## The links view (M3d6)

`techo-links` shows a read-only buffer for the node at point: a
synced file's Note, or the Task heading at point. It writes no
file, changes no record and sends nothing, once a session is open.
`RET` visits a node held here; `g` draws again. It does not refresh
by itself.

- **Three parts:** links out, by type, each with a state; links
  in, from the store, named through `heads`; "linked from the text
  of", the held `text/org` bodies with an `id:` link to the node
  (A9), worked out here with no request.
- **Pure rows:** `techo-sync-links-rows` from the record and the
  facts `techo-sync--links-facts` reads.
- **The states of a link out:** `made`, `elsewhere` (the server
  holds it, the file does not list it), `removed` (listed, removed
  elsewhere), `unasked` (listed, its wish cancelled), `purged`,
  `gone` (this node is deleted on the server), and the edge's own
  `stalled`, `out`, `read`, `due`, `held`, `moot`, `waiting`.
- **The row or the answer, whichever is newer.** An edge whose
  `:ack` an answer or a read of links changed is stamped:
  `:ack-seq`, the store's live `:seq` then, and `:acked`, that
  `:ack` (`techo-sync--edge-put`). The view takes the store's row
  unless a stamp still holds (`:ack` is `:acked`) and the row is
  not after it. No row: the `:ack`. Before this, a link re-made
  after a peer's removal read "removed, take it out".
- **A stamp is of one numbering.** A start again drops every
  stamp, in its one commit; a lookup's "found" takes none and
  drops an old one. Nothing but the view reads a stamp.
- **A body Org cannot parse** counts as no link. A body over
  `techo-sync-links-parse-most` (100,000 characters) is searched
  for `id:` and the ID, not parsed.
- **While a replay is owed** the buffer says its links may be
  incomplete or out of date.
- **Known:**
  - A stamp is the live seq at the answer, not the landing's: a
    peer's change between our last poll and our request can read
    from its row until the next page.
  - Links in and text rows do not show the other node trashed.
  - A node renamed here and not yet sent shows the server's title.
  - Each view reads every record, twice; about a second at 10,000
    records.
  - The large-body search also matches in comments and source
    blocks.

## A Contact, pure (M3d7)

Pure code (`techo-note.el`); the shell syncs a Contact since M3d8
([below](#contact-files-in-the-shell-m3d8)).

- **The heading** is the name. A `:TECHO_CONTACT:` drawer at the
  heading's log position, after any local text there, holds the
  props as JSON, every member, known to the client or not. Only
  the Contact's own heading has a block: a child heading's
  drawer of that name, or a later one, is body.
- **One value.** `:props` is the parsed object; `:keep` when
  there is no block. Values are compared as JSON, members in any
  order (`techo-note--json-equal`). The block's text is rewritten
  only when the value differs, then on one line; member order or
  spacing alone keeps every byte.
- **Exact or refused.** A block Emacs cannot write back as it
  reads is `contact-invalid`, its text kept, nothing sent: not
  JSON, not an object, a member named twice, a number form
  Emacs changes (`1e2`, `-0`, `1.50`, digits past a double),
  nesting too deep to serialize, or any error reading it
  (`:unreadable`). So every accepted value serializes to what the
  text says. Big integers and `1.0` are exact.
- **Checks** (`techo-note-contact-problems`), the prototype's set
  (D7), on members whose JSON value differs from the agreed
  one: `contact-invalid` at the save.
- **A planning line** is `planning-not-task`; a keyword is local
  text.
- **Enrolment text** carries a block of `{}`; a block already
  there is kept byte for byte.
- **A Contact last in a capture file** still takes a promoted or
  arriving Task: two refusals of one rule count as equal there.
- **Production differs from the prototype:** one element per
  block line; members compared as JSON values; the exactness
  refusal; a map that is not an object left to the server.
- **Known:**
  - A `:TECHO_CONTACT:` with no `:END:` is prose to Org: props
    `:keep`.
  - A block of several lines becomes one line when its value
    changes.
  - A body write can move the block above a LOGBOOK that sat
    before it.
  - `CLOSED:` written by `org-log-done` makes a Contact
    `planning-not-task`.

## Contact files in the shell (M3d8)

M3d7's guard is gone. A Contact heading in a Contact file is
created, replaced, merged and recovered as a Task is.

- **A Contact file** is enrolled with `C-u` and the kind
  "contacts"; a heading in it is enrolled as a Contact at point.
  The file is in `:task-files` and in `:contact-files`
  ([store.md](store.md#what-is-kept-and-where)), so the seam,
  the save, the feed, the merge, the missing list and forget are
  the Task file's.
- **The wrong kind for its file** (a Contact in a Task file, a
  Task in a Contact file) is refused at a save and at enrolment
  with words: no record, nothing sent. A Contact file as
  `techo-capture-file` refuses promotion and holds arrivals.
- **Props go whole** (A10): the block's value, never rebuilt from
  members the client knows. A create carries them; a replace
  only when the block is not the base's props
  (`techo-sync--props-at-base-p`). The check base carries
  `:props`, so only members changed here are judged.
- **No block** reads as the props the record holds last
  (`techo-sync--contact-kept`): the agreement's, the base's, a
  create's while it is out; `{}` for a new heading. Taking the
  block out sends no props; the next feed write puts it back. A
  refused create's props are not read back: the heading is taken
  again as a save and goes with `{}`.
- **The acknowledgment** (`:props-ack`, `(SENT . STORED)`): what
  the block sent and the form the server's answer stored. While
  the base holds STORED, a block holding SENT is at the base: no
  props in a replace, no edit seen by a merge, and a write of
  STORED keeps the block's bytes (`techo-sync--props-written`).
  It is never cleared and holds nothing back: a feed write goes
  on. None is made from props that cannot be read.
- **What this build rewrites** (not a promise): it drops
  `"kind":"individual"` and a nested `@type`.
- **Held props** (`:props-held`): the server's props missing,
  null, not an object, too deep to serialize, naming a member
  twice, or holding any float. On a node, a feed item, a `412`'s
  head, a `201`, a `200` and a revision copy. They are never
  written to a file and never sent back: the write is refused
  `props-inexact`, the Contact falls behind with words, the file
  is untouched, other nodes and the feed go on.
- **Review `props-held`:** a `412` whose head is held, with an
  edit unsent. Keep and take are refused with the way on. A
  later version the client can hold, at a poll or a settle read,
  ends the review (`techo-sync--props-held-release`): the edit
  goes on its old base, meets a `412`, and is merged as any.
  Forget is the other way out; enrolled again it stops in review
  `identity`.
- **The merge.** Server's props unchanged since the base: the
  block is kept. Block at the base: the server's are taken. The
  same change both sides: kept. Both changed: review `contact`,
  resolved either way. A base whose props could not be read:
  merged only when the block equals the head's, else review
  `contact` saying it cannot tell which side changed. A create's
  Decide does not count props as `meta-changed`.
- **Task-only readers leave a Contact alone:** `at`, dates,
  `finished`, closed, status and its rebase. A member named
  `status` is no Task status.
- **The empty list and map check** is the guide's ("Nothing is
  ever empty"); it is behind `techo-note--contact-empty-refused`.
- **The round trip:** a Contact made here read there; a member
  Techo does not list refused `400`; nested members the client
  never reads kept; a phone added there written here; both
  changed, resolved each way; the server's rewrite causes no
  second replace. The 0k and merge kill trips each hold a
  Contact phase.
- **Known:**
  - A server `-0` reads as `0`.
  - Promotion out of a Contact file says "Task file".
  - A stopped Contact released from `props-held` waits for its
    resume, and is told so.
  - Undo then keep sends the block from before the merge, as
    for every other field.
- **The guide is silent** (sent to the owner): a member named
  twice; a whole number's form and size; that Techo's stored
  form is stable and means what was sent; that `props` is an
  object in every answer; that a revision copy holds the props.

## Contacts made elsewhere (M3d8b)

A feed item for a live Contact this device has no record of is
appended at the end of `techo-contacts-file` (D8), by
[the Task's arrival](#a-task-made-on-another-device-m3c8c): every
rule there holds, with "Contact file" for "Task file".

- **`techo-contacts-file`:** nil by default, and then Contacts
  wait. It must be an enrolled Contact file. Where it and
  `techo-capture-file` name one file, the kind the file is
  enrolled for arrives and the other waits, with words.
- **Kinds keep to their files.** The item's kind picks the file;
  a read answering another kind, or another node, appends
  nothing and leaves the list.
- **The block holds the server's props whole,** in its form, on
  one line. The record is a Contact's enrolled here and
  acknowledged, with no `:props-ack`: the next save sends
  nothing, a title edit no props, a block edit the props whole.
- **Held props do not arrive** (`props-inexact`): judged at the
  item and at the read, nothing written, tried at that revision;
  a later version the client can hold arrives.
- **Waiting:** an entry of `:arrivals` carries `:kind "contact"`;
  one without is a Task's. Each kind waits 100 at most, on its
  own, and is told once a session apart.
- **The 0k kill trip** holds a Contact's arrival (118 points).
- **Known:**
  - A Contact or Task forgotten together with its file comes
    back as a managed copy at its next feed item, one for a
    change made before the forget too: its ID stands in no
    enrolled file (M3c8c's rule). Nothing is sent; the old file
    keeps a heading of the same ID.
  - A Contact whose name Org reads as a keyword, a priority or
    tags ("TODO Call", "Ada :work:") waits until renamed
    elsewhere; the words give no way on.
  - A waiting entry's why can be stale after an option changes.
  - Contacts older than this device's cursor wait for M5a.
- **The guide is silent** (sent to the owner): that a feed item's
  node carries `props` whole. Safe either way: the read is
  judged again.

## Re-key and keep-local in the shell (M3e2)

A node deleted on the server for good while this device holds what
the server never took is offered the person's choice
(`techo-sync-rekey-offer`, M3e1): `M-x techo-rekey` or `M-x
techo-keep-local` at point, a file node or the Task or Contact heading
at point, or `k` and `l` on its row of `M-x techo-missing`.

- **No write is sent for a node its choice holds**, offered, kept or
  re-keyed (D4, `techo-sync--rekey-held`): a save is taken as the
  latest save and told why; no `PUT`, no retry (`techo-sync-retry`
  says why, its links not retried), no resume, no link step; an owed
  write, a resend of one that was out among them, stays owed and
  unsent, and keeps nothing busy (`techo-sync--owed-held-p`). A node
  only offered still reads: at a start again its settle read, and
  an owed read, go, for a restore can bring it back, and its 200 then
  settles it, offered no more. Once chosen, re-keyed or kept, no
  request of it goes at all, no settle or catch-up read either. Dead
  by a write's echoed 404 `not_found` is no stop: the record is marked
  `:write-not-found`, listed `purged` by `techo-missing`, and the
  person is told the choice. A read's 404 is no such mark.
- **The choice retires the slot:** nothing in flight, owed, waiting
  or in a backoff; an answer that comes later is passed over, a
  move's, a link's and a feed read's too; the request IDs stay, with
  the tombstone, read by nothing yet. A node chosen takes no restore
  and no item.
- **Keep-local:** `:kept-local`, listed `kept`; its saves are taken
  and never sent, across a restart; it can be re-keyed later.
- **A re-key is one event in three commits:**

| Commit | What it holds |
|---|---|
| the intent | N minted; on O's record `:intent (:rekey t :old O :new N :shape S)` and `:rekeyed N`, its slot retired |
| (the write) | `:TECHO_ID: N` after `:ID: O`, every other byte kept, by the guarded write, through the buffer visiting it |
| the acknowledgement | N's create record, born as at a first save from the file as written, read under (O, N): held for a limit, `capture`, its link sets new, `:rekey-of` O; O's intent cleared, its mark and request IDs kept |
| (then) | N's create, by the pump |

- **Recovery** at the open and at each poll, by what the drawer
  shows (`techo-note-rekey-recover`), never by bytes:

| The drawer | Recovery |
|---|---|
| `ID` O and `TECHO_ID` N | synced, then acknowledged: N from the file as it is now |
| `ID` O, no `TECHO_ID` | written again, as the first write is, then acknowledged |
| another `TECHO_ID`, O twice, no heading of O, no file, a drawer refused | held with words, nothing written; a later poll decides again |
| any of those, but a buffer with unsaved edits or other text, or a write blocked | held with words |
| a file that cannot be read as text | held, never taken for one missing |

- **From the intent on, O is its file's record no more**
  (`techo-sync--file-record-p`): a save is N's once N is made, and
  until then nobody's, told, nothing sent, no record touched. A
  forget of the file, or of its heading, waits for that, as does a
  promotion into the file (`techo-sync--rekeying-forget`). Another
  file holding ID O, a copy from before, is never taken: O is neither
  moved nor made again, and the person is told to give it a new ID; a
  re-key waits while O's ID is in two files. An item for O is passed
  over, nothing read or written; O shown alive again, after a restore,
  is told once, a node apart from N. Nothing naming O moves to N
  (D2).
- **The index** (O . N) is the record's (`:rekey-of` on N, `:rekeyed`
  on O): projections, writes, the read-only spans and the file
  lookups take it; a new ID for a re-keyed node is refused.
- **`make check-e2e`:** p.org re-keyed and q.org kept, across a
  restart (`techo-e2e-rekey`). **The trash kill trip** holds kp.org's
  re-key and kq.org's keep (`techo-e2e-kills-rekey-trip`): 84 points,
  from 56, each finished right, the drawer holding N once and one new
  node made once.
- **Known:**
  - `[[id:N]]`, another client's link, opens the file only while a
    session is open (M4b3).
  - N purged in turn is offered keep-local alone (no chains).
  - O alive again after a restore stays apart: its items are passed
    over, so its later changes never reach this device.
  - A file deleted while its re-key is not finished: the intent waits
    for the file to be put back under its name, and nothing abandons
    it; a forget and a keep wait for it too.
  - A re-keyed Note's file renamed was refused, `outside-slice`, till
    it was renamed back. Since M4b2 the record follows the file, as it
    does a re-keyed Task refiled into another Task file.
  - `techo-sync-retry`'s guard on a held node's links has no test of
    its own: no link step goes for a held node anyway
    (`techo-sync--link-due` asks `techo-sync--may-step-p`).

## A node's lifecycle step, pure (M3e3)

Pure code only: no command makes a wish, and nothing sends one, till
M3e4. A1: a wish lives on the record, `:life`, the step the person
asked for last (`archive`, `unarchive`, `trash`, `untrash`, `purge`),
and runs on the node's one queue-table record, the move's.

- **Asked for** (`techo-sync--life-wanted`) while the node, once its
  lifecycle step out is made, is in a state the server takes the step
  from: the guide's pairs, a purge from the trash alone. A wish made
  asks for nothing more. The wish is cleared only at our own step's
  landing, when it shows the wish's target (`techo-sync--move-taken`);
  a base that reaches the target otherwise, by a feed write or a read
  after a `412`, leaves it, and a later change elsewhere could ask for
  it again. M3e4 clears it whenever the base shows its target, and at
  a cancel.
- **Its place:** last in the Note's view (`techo-queue-note-view`),
  after the content slot, the move and the Task command. Nothing passes
  a move waiting on its parent; on a trashed base an untrash, or a
  purge, passes the held steps. A refused step is the one the wish asks
  for now.
- **The request** (`techo-sync-life-request`): `POST .../OP`, or
  `DELETE /v1/nodes/{id}` for a purge, no body, with `If-Match` from
  the base it was frozen on, its request ID and the base's mark.
- **The answers**, decoded as a move's (`techo-sync-move-answer`): a
  POST's 200 gives the base its revision and state, its prose kept; a
  replay past computes the state at the revision the step made (the
  core's `recover`), to be read; a DELETE's 204, its replay and an
  echoed 404 end the record Purged, never Dead; a 404 without the echo
  sends the same DELETE again.
- **The words** (`techo-sync--life-step-words`): made, purged, refused
  with retry and cancel, stalled, gone, a newer version, a client bug.
- **Wired, inert:** the shell's view (`techo-sync--queue-view`) passes
  the wish to the core, so a child waits on its parent's trash wish as
  on a trash queued; with no `:life` set it is as before.
- **Left for M3e4:** the commands and their dispatch, a purge's end in
  the shell (D5), a lifecycle step's read after a 412 or a replay past
  through the upload (`techo-sync--move-reread`), retry and cancel of a
  refused step, and its words logged. Built in M3e4, below.

## Trash, untrash and purge in the shell (M3e4)

`M-x techo-trash`, `techo-untrash` and `techo-purge` at point: a file
node (a Note, a Project, a Journal; a Note in its local trash by either
name) or the Task or Contact heading at point. In `M-x techo-missing`,
`t` trashes a node deleted here and `u` untrashes one in the server's
trash. `techo-trash` in a buffer visiting no file, or with `C-u`,
offers the nodes missing here by title.

| Step | Commits | Then |
|---|---|---|
| the command | the wish, `:life OP` (a purge's also `:life-seen`, the hash of all its base holds but its state, taken before its question), in an event of its own, judged there again (`techo-sync--life-wished`) | nothing is sent in it |
| the pump | when due (`techo-sync--life-due-p`): command and dispatch through the queue table, frozen, owed (`techo-sync--life-dispatch`) | `POST .../OP` or `DELETE`, after that commit (`techo-sync--step-request` builds the request by its op) |
| the answer | the step: a 200 gives the base its revision and state, the wish made goes; a 204, its replay or an echoed 404 ends the record Purged (`techo-sync--life-purged`) | outside the event: a file node's move to or from its local trash (`techo-sync--owed-move`, M2d1's), a purged heading's TECHO_KIND line taken out (`techo-sync--unmanage-owed`) |

- **Due as a Task command is, at least:** the upload at rest, nothing
  given up, no write intent, no newer version waiting, and the
  queue's next step the one the wish asks for
  (`techo-sync--life-next-p`). That step goes alone: an untrash or a
  purge passing an edit held for the trash is sent before it, never
  the edit. A trash never goes ahead of an edit not sent.
- **Refused at the command,** nothing kept, with words: a node not on
  the server yet, gone, chosen by a re-key's choice or purged from
  here; a state the step does not go from (a trash in the trash, an
  untrash out of it); a purge of a node whose base is not in the
  trash, a purge while a lifecycle step of ours is not answered yet (a
  trash or an untrash out), and a purge asked for already (no second
  question: `techo-sync-cancel` drops the first); a purge
  another node's step waits on; an untrash of a node the feed showed
  out of the trash, its edit held (that goes by itself, M3e8a); a
  second step while one is refused. A command that takes back a wish
  not made yet (an untrash after a trash not sent) drops it.
- **A trash answered:** a file node moves to `NAME_trash` (A5); a
  heading stays where it is, held and listed `trashed` (D6), and its
  words say so. **Our untrash answered:** the held edit then goes on
  the revision the untrash made, no 412; a file node moves back.
- **A purge** asks once, `yes-or-no-p` naming the node and that it
  cannot be undone (D5); a no keeps no wish and sends nothing. What
  it is asked of, the base's content and revision, is taken before
  the question; a base that moved while it was shown keeps no wish,
  and the person is told the node was not purged. Its end: the queue-table
  record rests `purged` (`techo-sync--purged-here-p`), the record is
  marked `:purged` and `:gone`, keeps its request IDs, and is no
  file's (`techo-sync--retired-p`), is offered no re-key or
  keep-local, takes no item, answer or restore
  (`techo-sync--rekey-held` `purged`), and is not listed. A file
  node's file, in its local trash or held where it was, stays,
  enrolled no more. A heading's TECHO_KIND line is taken out, its ID
  kept, by the guarded write, through its buffer (`:unmanage`, done at
  the answer and at each poll till it is, never over unsaved edits);
  meanwhile, and after, a heading or file holding the ID is refused in
  words, never made again. An edit held, not sent, is said to stay
  only in the file.
- **A purge wish lives only while the stored base is in the server's
  trash and holds what the person was asked of** (its body and every
  field `techo-sync-state-only-p` compares, `techo-sync--life-content`),
  **and until they say otherwise.** Anything else drops it where the
  base moves (`techo-sync--life-judged` since M3e8a, which every base path goes
  through: a feed write, a read after a `412`, a settle), and the
  commit that keeps that tells the person once that the node was not
  purged, why, and that they may ask again (`techo-sync--put-settled`;
  the pure parts only carry the words, `:life-dropped`, so a record
  thrown away tells nothing). So a peer's untrash drops it, and a later trash
  of theirs purges nothing; and a purge's `412` whose head is out of
  the trash, or changed, sends no second `DELETE`. A purge after a
  `412` is read as a move's is (`techo-sync--move-reread`, a lifecycle
  step's state from its true base). The queue core, which keeps a
  purge whenever the head is still trashed, is not changed.
- **Refused by the server** (a 409): words that name the step, with
  `techo-sync-retry` (a new request ID) and `techo-sync-cancel` (the
  step and its wish dropped, nothing written). A refused step the
  wish no longer asks for is dropped at the next turn. A plain
  purge's `409 has_children`, which no row of the queue table takes,
  rests refused by hand (`techo-sync--life-rested`), its ID given
  up; a folder's purge is M3e5's.
- **The wish goes** when the base shows its target, by our answer, a
  feed write or a read (`techo-sync--life-judged`), and at a
  cancel: a peer's untrash after a peer's trash never sends ours
  again. A cancel also drops a wish whose step is not out: any purge
  wish, asking now or not, and any other that asks for its step. So
  does the node gone on the server (`techo-sync--gone`): a purge on
  another device sends no `DELETE` of ours, and is told as theirs.
- **Also:** `techo-sync--moved-parent` reads a move's step alone; a
  lifecycle step's 404 to a `POST` stops the node in its own words.
- **`make check-e2e`:** w.org trashed, untrashed and purged from
  here, and a Task, Wash, the same at its heading
  (`techo-e2e-put-away-here`). **The trash kill trip** holds kh.org's
  trash, untrash, trash and purge (`techo-e2e-kills-away-trip`).
- **Known:**
  - A heading deleted here is offered by `techo-trash`'s completion
    by title; a file deleted here, trashed, is listed `held` (its
    move has no file), and `u` takes it.

## A folder's purge in the shell (M3e5)

`M-x techo-purge` on a Project or Journal file runs the compound the
model has (operations.md E, D10(a)): untrash first when the folder is
in the server's trash, then `move-children` to its own parent until a
call moves none, then trash, then `DELETE`. Any other node purges as
in M3e4. The wish is `:life purge` with `:life-seen`, and its phase is
the record's too (`:life-folder`).

| Phase (`:phase`) | The base held in (`:state`) | Its step | Its answer commits |
|---|---|---|---|
| `untrash` | trashed, as asked | `POST .../untrash`, its own ID | 200: phase `children`, state active; the file comes back from its local trash |
| `children` | active (or archived, as asked) | `POST .../move-children` `{"parent": P}`, the folder's `If-Match` and mark, no request ID: the table's `folder-purge` compound's first step | any answer: each child held under the folder marked `:recheck`; `moved` 0 and `left` 0: phase `trash`; `left` above 0 with `moved` 0: the review `has_children` |
| `trash` | as above | `POST .../trash`, its own ID | 200: phase `purge`, state trashed; the file to its local trash |
| `purge` | trashed | `DELETE`, its own ID | 204: Purged, as M3e4's; 409 `has_children`: the review |

- **One question, before anything is sent:** it names the folder, where
  its nodes go, and that it cannot be undone; a folder in the trash
  comes out for a moment first. Its content and revision are taken
  before it is asked (`techo-sync--purge-asked`): a base that moved
  meanwhile keeps no wish. A no commits nothing. Restarted after a
  kill, the compound goes on from its phase and asks nothing.
- **The wish lives only on what it was asked of, in the state and at
  the revision our own steps left the folder**
  (`techo-sync--purge-unasked`; `:state`, `:revision`): another
  device's edit, untrash, trash or archive drops the rest at the commit
  that shows it, nothing more goes, and the person is told once what
  the purge did so far and where the folder stands. The revision
  catches a state changed and changed back, seen only in a head read
  after a 412. Purged elsewhere, the same (`techo-sync--gone`).
- **Refused at the command, before any question:** a second purge
  while the compound runs; any other lifecycle command of the folder
  then; a lifecycle step of ours not answered; a folder whose own
  parent cannot take its nodes, in the server's trash, gone, not on
  the server yet or not synced here, for its call would wait for ever
  (`techo-sync--folder-parent-unready`); a node waiting on it. A
  parent that stops being ready after the wish holds the call, and
  `techo-sync-behind` says the purge waits on it; a cancel drops it.
- **No `DELETE` before a call answered `moved` 0 and `left` 0.**
- **The re-check:** whatever a call answers, the core's answer
  re-checks each child under the folder (the shell gives it their
  views); the shell marks each `:recheck`, and the next poll reads it
  before the page (incoming.md). Found as it was, nothing is written.
  A child an edit not sent holds from the read is not told behind: its
  `PUT`, sent on its old revision, meets a 412, the head is read and
  the edit merged and sent once on the new revision, its TECHO_PARENT
  following the server. Nothing of it is lost, nor lands on a stale
  revision.
- **The review `has_children` (D11):** told once and listed by
  `techo-sync-behind`; nothing goes. `techo-sync-resolve` goes on: the
  call again, or after a `DELETE` refused, the untrash first; its words
  promise no more than the record holds (a wish dropped, or a newer
  version to read first). `techo-sync-cancel` drops the rest. A resume
  tells the review again, and stops nothing.
- **Cancel:** whenever its step is not out or stalled: at rest,
  refused (the table's cancel) or in the review (by hand); and with its
  move-children call stalled, which carries no ID: one that landed only
  moved nodes out, and the words say some may have moved. Nothing is
  sent; it never untrashes or trashes the folder; the words say what
  was done and where it stands. While a step is out, or a stalled
  untrash, trash or `DELETE`, refused in words. An answer arriving for
  a step no longer out is passed over.
- **The call's answers.** It carries no echo: a 4xx is taken as
  Techo's word only when it names a code. The table takes a 200 and a
  409; it has no row for a 412 or a 404 on the call, nor the core a
  rule for a 400, so the shell takes those by hand
  (`techo-sync--children-refused`), its record never left out:

  | Answer | Then |
  |---|---|
  | 200, `moved` and `left` both counted | the phase, as above |
  | 409, Techo's code | refused (the table): words, retry, cancel |
  | 412, Techo's code | the record at rest, the folder's head read and decided (`techo-sync--move-reread`); a 200 to that read gives a base that drops the wish, for a write elsewhere moved its revision, told what was done so far (a 404 to it: [the node's end](#the-small-rules-m3e8a)) |
  | 404, Techo's code | never Purged (a server without the route answers so too): refused at rest by hand (`:refused`), the feed not held, and the next poll reads the folder; that read's 404 marks it gone and clears the wish (`techo-sync--gone`), a 200 leaves it refused for retry or cancel |
  | 400, Techo's code, or any other answer the table stops on (a 409 `request_id_reused`, a 412 `restored` no mark set aside) | refused at rest by hand: words naming the answer, retry, cancel |
  | any other, a 4xx with no code, a 5xx, none | the same call again, as the guide makes safe |

  Whatever it answers, the nodes under the folder are read again.
- **`make check-e2e`:** `techo-e2e-folder-purge`, two nodes in a
  folder, one trashed: the review, that node purged, resolve, the
  folder gone. **The trash kill trip** holds kf.org's purge
  (`techo-e2e-kills-folder-trip`), the call's applied answer a point.
  A kill after our trash's answer and before its file's move leaves
  the text where it was: the `DELETE` goes first, and a purged file
  is owed no move (M3e4's rule, in its local trash or where it was).
- **Known:**
  - The folder's own edit not sent goes before its call, and its
    landing drops the purge (its content changed); asked again, the
    purge takes the new content.
  - A node filed into the folder from here while it runs is sent, as
    the folder is active; the next call moves it out, or the
    `DELETE`'s `has_children` is the review.
  - Against a server without the route, every call meets a 404 and the
    folder is found: the purge rests refused till the person cancels;
    a retry meets the 404 again.
  - A folder's parent that leaves its ready state after the wish holds
    the call for as long as it stays so; nothing goes, `techo-sync-behind`
    says why, and a cancel drops it.

## Archive, pure (M3e6)

Pure code only; the [shell](#archive-in-the-shell-m3e7) is M3e7's.
The rules are [body-contract.md's](body-contract.md#delete-and-archive)
(D7, A4).

| Function | From | Gives |
|---|---|---|
| `techo-note-archive-files` | F's text and name, `org-archive-location`'s value | F's archive files, absolute names, F never one |
| `techo-sync--archive-places` | an ID, the texts of F and those files | how often each file holds the ID |
| `techo-sync-archive-step` | the record, F, its archive files, those counts | `archive`, `unarchive`, `take-back`, `held` or nil |
| `techo-sync--archive-held-words` | the record, those counts | the words for `held` |
| `techo-sync--archive-facts` | the record, the archive file's text, F's text or nil | the facts `techo-sync--node-project` reads by, under F's context; or the refusal `archive-source-missing` |

- **The change asks:** the record's `:file` against the one file that
  holds the heading. The same file, another archive file, or no file at
  all: nil.
- **The state** the step must be one the server takes from is the one
  the node will be in once its lifecycle step out is made
  (`techo-sync--life-out`), as for a trash. With none out that is the
  base's, so nothing is asked for that the base shows already.
- **Taken back:** a move undone while its wish waits gives `take-back`,
  whatever the base's state and whatever other step is out: a `done`
  out, or a trash from the feed, would else let the wish go later. Only
  the wish's own step, out or stalled, is past it; the move back then
  asks for the opposite step.
- **A node not made yet** (a create's record, no base) counts as active,
  so its move gives `archive` too.
- **What the core does not look at:** the disk. Names must be truenames
  before they are compared, F's own among them, and an archive file that
  cannot be read must hold its nodes, not count as holding none.
- **What M3e7 did with each item left for it** is the next section.

## Archive in the shell (M3e7)

The [pure parts](#archive-pure-m3e6) wired to Org's hook, to saves, to
the poll and to two commands. F is the Task file, A one of its archive
files.

**The commits, in order**

| The person | Each commit |
|---|---|
| `org-archive-subtree`, then saves F | 1. Org saves A. If A is enrolled: the heading is in both files, so it is held (`:conflict`), silently. 2. The hook: `:archiving` A on each node of the subtree, A kept in the field `:archived-to`. Nothing is asked. 3. F's save: the record's `:file` is A, its `:source` F, A is enrolled, and `archive` is wished; A's text is taken as its save. 4. Each request of its own: a `PUT`, a Task command, then `POST .../archive`; its `200` clears the wish |
| Moves it to A by hand | The same with no hook. F saved first, before the paste: missing till a poll finds it in A. A saved first: held till F's save |
| Moves it back to F | `:file` F, no `:source`, and `unarchive` wished; an `archive` not sent is taken back, and nothing goes |
| `techo-archive`, `techo-unarchive` on a file node | The wish; the send; the answer. The file stays |
| Nothing: another device archives it | The base says archived, the heading stays in F. Nothing is sent back |

- **Enrolling A.** In `:enrolled`, `:task-files` and `:archive-files`,
  once a managed heading of F is found in it or the hook named it. A
  file only F's settings name is not: it may be any file of the
  person's. In
  a file that is only an archive file, a heading with no record is no
  node: told once, never sent. No heading is enrolled there, and no
  promotion or arrival goes into it; the refusal names
  `techo-sync-forget`, the way out. A Task file the person enrolled
  stays one, whatever is archived into it.
- **Which files are F's:** `techo-note-archive-files` on F's text, the
  location Org has set in F's buffer (a `#+SETUPFILE:`'s too), and
  `:archived-to`, where Org archived F's headings. A file of
  `:archived-to` counts for a node only while its `:archiving` names it,
  while the node is in it, or when it is only an archive file: a later
  refile to a Task file once archived into is no archive. `:archiving`
  ends when the record moves, or, the archive undone, at a save of F that
  has the heading while the destination has it no more, on disk or in an
  unsaved buffer. F holding it says nothing: Org runs its hook before the
  cut, and F may be saved between the two. By truename.
  Org's `org-all-archive-files` gives no more than these.
- **Org's copy left in A**, the archive undone or Emacs killed before the
  cut: F saved with the heading in it while `:archiving`'s file has it
  too holds the node as in two files, enrols A, and says once which copy
  to remove. Without it, F's later edits would go, and A's older text
  over them once the heading left F. An undo alone saves nothing (Org
  leaves F unmodified), so this only warns early; the next rule is what
  keeps the text. A save during `org-archive-subtree`
  itself, a hook of the person's say, is held and not told
  (`techo-sync--org-archiving`, set by advice around it).
- **An older copy marked by Org's hook is not sent over a newer version
  unasked.** With no mark there is no rule: see the limits. The hook keeps the
  base's revision R, and the hash of F's text then (`:archiving-from`).
  Archived again while an older copy is still archived, the older mark
  stays (`:older`), and whichever copy is left counts as the older: one
  review too many when it was the newer, holding an edit not sent.
  When the heading is found in A, F's text changed since that hash marks
  the copy `:old-copy`. Once A's text is taken and nothing is out, before
  any of it goes: the base newer than R, and the copy not what the base
  says, opens a review `undone` on the base. An edit of F refused (412)
  just before opens it on the head instead (`old-copy`): no merge takes
  the older copy for an edit. Nothing goes, the `archive`
  neither. Keeping the file sends the copy on the base's revision; taking
  the server's version writes it into A. Then `archive` goes, after the
  next poll when a newer revision waits. The rule asks for no save of F
  between the undo and the cut. The mark ends with the review, or when the
  bytes found are F's own, moved by hand. The copy's link lines are the
  baseline and ask for nothing: a link made in F since stays made. An edit of F answered between the hook and F's
  save is no newer text: the copy holds it.
- **F's context, always:** the seam's `techo-sync--context-of` gives it to
  every function there that reads, writes or compares one. A re-key in A
  reads and makes its new node by it too; that node keeps `:source`, and
  is created, then archived. F saved with
  other keywords judges its archived nodes as its own
  (`techo-sync--source-saved`).
- **Org's own edits** (`techo-note-archive-same-body-p`): blank lines at a
  body's end and the spaces before a sub-heading's tags are no edit, in
  an archive file only. A write from the server leaves them as Org made
  them. The cost: a person's own edit of just those is not sent. They
  travel with the next real edit of that node; an edit of the same lines
  from another device then opens a review where it would have merged.
  Nothing is lost.
  `org-adapt-indentation`'s indenting is an edit, and is sent.
- **Mark-done** is a Task command: `done` goes first, then `archive`.
- **A new Task archived before its create is answered:** the wish waits on
  the create's record and is handed over (`techo-sync--hand-off-keys`).
- **A keyword only A knows** holds the node (`:held-context`) till it has
  one of F's, or F gains it.
- **Held, never guessed:** in two files, twice in one, or an archive file
  that cannot be read. The words come at F's save or a poll, not at A's
  save. The poll looks again for each heading held or missing, and when
  one copy is left it takes that one, an edit made meanwhile too, as do a
  resume and the feed when they end the hold. The other file turned
  unreadable, or a directory, ends no hold: it may have the heading still.
  Mended or deleted, it does; the rest of F's save goes meanwhile. A
  refile to another Task file, known to hold the heading, is followed
  whatever cannot be read.
- **The missing list** has a row `archive`: Org archived it to a file not
  saved or to a Note's, an archive file cannot be read, or F has a setting Techo does not
  follow (`#+SETUPFILE:`, `:ARCHIVE+:`, `org-global-properties`). No trash
  is offered there. `t` and `u` work the row out again first: one no
  longer as shown is refused, and nothing is asked.
- **Another wish:** a trash not sent is replaced, and said. A purge wish is
  never replaced: its node is trashed.
- **An untrash in A** (A6) leaves the node active; the words say where the
  heading is, and that `techo-archive` there archives it.
- **Commands on a heading:** only where its place agrees, `techo-archive`
  in A and `techo-unarchive` in F. Else they say to move it.

**Known limits**

- F renamed with no heading left in it: its archived nodes keep the old
  name as `:source`, and are read under the context they keep.
- A heading moved from A to a third Task file stays archived on the
  server; the words name `techo-unarchive`.
- A is a Note's file: nothing is taken from it, and the heading is
  missing. Its row names that file and offers no trash; moved back to F,
  it syncs again.
- An archive undone in F's buffer, and the heading then refiled by hand,
  F saved first: Org's copy is the one found, so `archive` is asked for,
  and told, wherever the heading was refiled. Nothing is lost.
  Not sent yet, it can be cancelled; moved back to F, it is unarchived.
- Both copies edited, each differently, while the heading is in two files:
  the copy left is taken, as the hold's words say, and nothing says they
  differed.
- A copy of a synced heading put by hand (no hook, no mark) into an
  archive file not enrolled is not seen while F has the heading. If the
  heading later leaves F, that copy is taken as the heading moved, with
  whatever text it has, older than what F sent perhaps: with no mark, no
  rule above judges it. So it is with
  Emacs killed after A's save and before Org's hook. With A enrolled,
  both are held.
- An edit made in F after an undo and not sent yet, waiting behind a
  request out perhaps, goes with the heading the person cuts from F. The
  copy left does not have it, and nothing says so.
- A link made in F after an undo is on the server and not in the older
  copy's lines, whichever way its review is resolved: a version from the
  server writes no link line. Taking it off means listing it there, saving,
  and removing it. A link the person put in the older copy before its text
  was first taken asks for nothing either; taken out, saved and put back,
  it goes.
- A folder's children, `org-archive-to-archive-sibling` and the `ARCHIVE`
  tag archive nothing.

## The small rules (M3e8a)

**An edit brings an archived node out** (D8). A save changes the text of a
node whose stored base is archived, its heading in no archive file (a Note;
a Task archived elsewhere): in that commit its record wishes `unarchive`
(`techo-sync--edit-unarchives-p`), and `:life-edit` says an edit asked.

| `:life-edit` | Means | Leaves when |
|---|---|---|
| `waits` | the wish asks for nothing (`techo-sync--life-wanted`) | one of our replaces lands, by its answer, a replay or a lookup: `landed` |
| `landed` | the step goes, after any other edit not sent | the base is active |

- **It lapses, told once at the commit** (`techo-sync--edit-lapsed`, in
  `techo-sync--put-settled`): the base trashed; the node gone; or, `waits`,
  the record at rest with nothing of the text to send (the server's version
  taken, the edit taken back, or the same text on the server by another
  hand). The base active: it goes with no words.
- **The person's own word wins.** `techo-archive` after the edit drops the
  wish, and the node stays archived; with the `unarchive` out, `archive`
  follows it, a save in between or not. Their wish pending, an edit asks for
  nothing. A cancel drops it.
- **An edit is any save that sends the replace:** a tag, the title or a
  blank line at the end changed alone brings the node out too.
- **No edit:** a keyword, a parent or a link changed alone; a move of the
  heading; an edit in an archive file.
- **Known:** the file kept after `techo-sync-undo-merge`, on a Note known to
  be archived, sends its `PUT` and asks for no `unarchive`: the undo is no save.
- An edit made while the base was active, whose `412` shows the node
  archived, goes to the archived node, as before (M3a4): the person did not
  know. Their next edit brings it out.

**A held edit goes by itself** (D9). The feed shows the node out of the
trash: `:untrashed` is kept, told once, and the queue's view of the node is
active from then on (`techo-sync--shown-base`), so what was held goes at the
pump's next turn: the replace, or a move held alone. The stored base does not
move under an edit, so it goes on the trashed revision: a `412`, the head
read, merged, or the review. A save or a resume meanwhile finds it going.
Shown in the trash again before it went, it is held again. Our own `untrash`,
not sent yet or refused, is dropped, being made; a purge too, told; and the
edit goes (`techo-sync--trash-held-by-wish-p`). One whose answer was lost is
asked again first, and its replay moves the base: one path. The state shown is
the queue's view's alone: the stored base stays in the trash till an answer or
a read moves it, so a purge asked meanwhile is judged on that read.
A node stopped, in two files or in review at that item is still released by
the person's save, resume or resolve (M3a4).

**When a lifecycle wish ends** (`techo-sync--life-judged`, at every commit of
`techo-sync--put-settled`, and nowhere else by the base): judged only at rest,
the upload idle, no step out, stalled or read, and no read owed since the feed
started again (`:settle`). So never on the base a step or an edit ahead of it
was sent on, nor while its `412` is read, nor after a restore learnt while it
was out, till the node is read: the step given up may have landed.

| The wish | Ends at rest when the base is |
|---|---|
| `archive`, `unarchive`, `trash` | archived, active, trashed: no words |
| `untrash` | in any state but the trash: no words |
| `purge` | not what the person was asked of: dropped, told (M3e4) |

A step ahead refused moves nothing, so the wish after it is judged then. The
feed's word that a held edit's node is out of the trash ends an untrash or a
purge too (D9, above).

**Answers that left a node stuck:**

| Answer | Now |
|---|---|
| an untrash or purge behind an edit held for the trash, a newer trashed revision waiting | goes on the old base: its `412` reads that revision and merges the edit; the untrash then goes on it, and the purge is dropped, told, if the content changed |
| the head read after a step's or an edit's `412`: `404 not_found` | the node's end: Dead, nothing sent, its wish gone, listed once the feed shows the purge |
| that read: a `404` with another code or none | a fault, read again within the budget, then a stop that a resume carries on. So is a `5xx` to a move's or a lifecycle step's read, which no row took |
| a coded `400` to a lifecycle step, a folder purge's own among them | refused at rest (`techo-sync--life-rested`): retry with a new request ID, or cancel |
| a `404` to one | the wish or the compound goes too; a cancel says the node is gone |
| a `200` whose node is not as the step leaves it: a lifecycle step's state, a move's parent, a Task command's status (M3e8b; an answer that names none shows none made) | refused at rest, told once, the base as it was. Before, the same step went again at each answer, with no limit |
| a `200` that shows no node at a revision; any to a `DELETE` but a replay (its applied answer is a `204`) | not Techo's word: the same request again, within its budget. One with no request-ID echo was that already |

**A save behind a refused step** is kept, told at that save with both ways
out, and listed by `techo-sync-behind`, as behind a refused move
(`techo-sync--life-refused-words`). It is not sent past the step: the queue
core lets nothing of a node past its refused step, and the step shares the
node's one queue-table record. A cancel sends the save; a retry sends it, then
the step. A refused Task command holds a save back the same way (M3e8b); its
cancel puts the keyword back, and so does saving it back by hand. The words
name the step refused and what waits behind it: an edit, a move
(`TECHO_PARENT` saved alone too), or the command another keyword saved since
asks for, which a retry sends in the refused one's place. While a step rests
refused, a newer version on the server is not said to send the command.

**Known:**

- A `409 request_id_reused` to a step stops the node with the step out, and it
  cannot be cancelled. The guide calls it a client's bug.
- A restore learnt while a Task command's `412` is read: its stand-in is
  dropped by a store write of its own (`techo-sync--stand-in-dropped`), which
  judges no wish. One the base shows made may stay till the next commit.
- A `200` at a revision equal to or older than the one the step was sent on is
  accepted. The guide's server gives none. The next `PUT` would meet a `412`
  and a read: no text is lost.
- While a step is out, a second wish cannot be taken back: the command that
  would, and a cancel, are refused till the first is answered.

**A node's own `409 wrong_state`** rests refused, with retry and cancel, as
before. The guide at the pin (`4e3b902`, "What you may rely on", 3) calls it
final: "a `409` `wrong_state` on a node's own routes, when your `If-Match` was
a revision the server gave you. The node was at that revision in a state that
refuses the request, and a state changes only with the revision. A link's
`wrong_state` is not final". Either way nothing is sent till the person asks,
so nothing was changed: final or not, a retry is safe.

**`make check-e2e`:** an.org archived, then edited: one `PUT`, one
`unarchive`; h.org, h2.org and p2.org held for the trash and untrashed by the
other device: each edit goes at the poll.

## The keys phase (M3e8b)

The last phase of `make check-e2e` (`techo-e2e-keys`), on a Note of its own,
keys.org, through the client's commands. A raw request, sent straight to the
server, says whether a secret works. It makes 19 checks of its own; the run's
count grows by 23, the harness checking its proxy's answer at each of the four
reads of the wire log.

| Step | Shown |
|---|---|
| `techo-sync-keys` | one `GET /v1/keys`; this client's key alone is marked "(this Emacs)"; no secret in the listing or the answer |
| `techo-sync-rotate-key` (I7) | one `regenerate`; the old secret gets a `401`; the new one is held, stored in `auth-source` under the user the store names, and sends the next edit; a later sign-in reads it, with no password |
| the other device revokes this client's key (I12) | the next `PUT` meets a `401`: the key is dropped for good, nothing more reaches the server, the edit is kept; a login goes straight to the password, and the edit goes once |
| `techo-sync-logout` (I4) | one `revoke`; the secret gets a `401` and is gone from the store; an edit saved then is kept, sends nothing, and goes once after a login |

No file under the data directory, the store and the scope's lock among them,
holds a secret: the old and the new of the rotation, the one revoked, the one
logged out, and the two later logins'. A child process reads them, for
opening `lock.db` in this Emacs would free the lock.

**What the real server showed.** No bug in a key command. Its answers were
those the fake transport gives.

**Known:**

- A `401` to a Note's request is told in two lines: the client's, that the key
  was refused, and the Note's, that it stopped for it.
- A netrc file cannot delete a line. The old secret of a rotation, dead on the
  server, stays in it; the person is told which line to remove, as at a logout.
  No login reads it: the store names the new one.
- **A kill inside a rotation costs one login.** Between the server's
  regenerate and the store's record of the new secret, the store still names
  the old one, which is dead. The next session tries it once, meets the
  `401`, drops it for good, says so and asks for the password; the new key
  revokes the old one, and an edit saved meanwhile goes once. No text is lost
  (`techo-sync-test-a-kill-inside-a-rotation-costs-one-login`: the kill before
  the new secret is in `auth-source`, and after).
- The phase is in no kill trip, and adds no kill point. The sweep kills after
  commits and at the answers to writes of nodes and links; that window is
  neither, so it would need a point of its own, and a mark of each step done
  for the second Emacs. The ERT spec holds it.

## A Task fetched again (M3e9)

`techo-sync-attach` syncs a heading again whose Task, or Contact, was
forgotten here (D13). A forget leaves the heading's ID and takes its
`TECHO_KIND` line.

- **One `GET`, and nothing stored before its answer.** The read waits in
  memory (`techo-sync--attaching`), as a restore's does. A kill, a timeout
  or a session's end leaves nothing; the command is given again. No create
  goes from here.
- **What it decides is pure** (`techo-sync-attach-outcome`):
  - *As the server has it*, by the comparison a save uses, status and parent
    too: at rest on the revision read.
  - *Anything differs:* a review `prose` on that revision. Nothing is
    written or sent till `techo-sync-resolve`. Kept: one `PUT` with
    `If-Match`, then the status command or the move the file asks for,
    each named beforehand and at the keep.
    Taken: the guarded write, the keyword and parent with it.
  - *Another kind*, a heading that does not project, or a version this file
    cannot hold: refused, nothing stored.
- **The review is marked `:attached`,** so a restore that confirms the node
  does not lift it (`techo-sync--settled`): only the person ends it.
- **The record first, then the `TECHO_KIND` line,** put into the buffer as
  the person's own edit, for them to save. A managed heading with no record
  would be sent as a new node. Killed between the two, or the buffer closed
  unsaved: the next save finds the heading missing, nothing is sent, and
  `techo-sync-enrol` there puts the line back. In an archive file too, only
  for a heading whose ID has a record there with a server version
  (`techo-sync--enrol-line-back`), so it makes no node. Till then the missing
  list has it as `unmanaged`: the way back is named, and no trash is offered,
  for its text is here.
- **Judged at the command and again at the answer:** no record of the ID;
  the file enrolled for Tasks or Contacts; no unsaved edits in it ("save
  first"); the ID once in the file and in no other enrolled file, all of them
  readable; no managed heading around it or in it. A `TECHO_ID` beside an
  Org ID counts as it does at an enrolment (M4b4;
  [body-contract.md](body-contract.md#identity)).
- **An archived node** attaches; an edit then follows D8. **A trashed one**
  attaches too, its heading left where it is and its edits held till
  `techo-untrash`.
- **In an archive file** the heading reads by the Task file it came from: the
  one its `ARCHIVE_FILE` names, else the only enrolled one that archives
  there. Not known: refused.
- **A heading missing here:** with a prefix argument, or point in no heading
  with an ID, the ID is asked for. A live Task goes the arrival's way
  (M3c8c) unchanged, a Contact into `techo-contacts-file`; so it is appended
  once, or waits with the arrivals. An ID that stands in an enrolled file, on
  disk or in its unsaved buffer (a heading cut and pasted), a trashed node
  and any other kind are refused.
- **Only a coded `404`** says the node is gone, or another account's. A bare
  `404`, a `5xx`, a timeout, and a `200` without its kind, state, title, body,
  props or revision are faults: nothing stored, "again".

**Known:**

- Links are not compared. `GET /v1/nodes/{id}/links` lists them; not reading
  it is this client's choice, of one `GET`. Those the heading lists
  are its baseline and ask for nothing; one the server lacks goes once it is
  taken out, saved, and put back.
- A Note is not attached: a forgotten Note's file is not enrolled.
- While in review, a later version from the server is not shown in it. Keep
  mine then meets a `412`, and the head is read as usual.
- An archive file whose Task file is no longer enrolled is refused. With no
  `ARCHIVE_FILE` and the true Task file gone, the only other one that archives
  there is taken for it: a keyword read otherwise opens a review, where it
  could have rested.
- Keep mine on an archived node sends the `PUT` and no unarchive: D8 follows a
  save's edit, not a resolve. `techo-unarchive` brings it out.

## The tag core (M4a1)

[techo-tags.el](../techo-tags.el) is pure: no buffer, no store, no request.
The rules are [tags.md](tags.md)'s, "Proven, refused, unproven" and "When a
tag difference goes to review".

**What a word is** (`techo-tags-classify`):

| Class | When | What the shell does now |
|---|---|---|
| proven | it is a stored tag the client holds, or ASCII that folds | compares and merges it as stored |
| refused | it holds a character of the server's lists, is blank, or is too long | holds the save, unless the person marks it to go as typed ([M4a3](#a-refused-word-m4a3)) |
| unproven | anything else, `日本` | sends it as typed |

A word over 256 characters never goes: the pre-check holds its save (M3a1).

`techo-tags-strip-fe0f` offers `❤` for `❤️`; `techo-sync-strip-tag` takes it (M4a3).

**No edit.** `Errands` typed over the stored `errands` sends nothing by itself
(`techo-sync--same-tags-p`, in `techo-sync-pending-p`). A tags line taken out
is no edit either, and is put back (M4a2). `É` over `é` is one: a word not
proven is never folded.

**A respelling is the agreed copy.** A save that only types the tags another
way is taken as agreed, value and hash, once the node is at rest
(`techo-sync--respelling-agreed`, in `techo-sync--put-settled` since M4a2).
Nothing is sent and the base keeps its revision. So the server's next version, a Task's
`done` and a trash go on as at any node at rest; that version writes the
server's spelling. With a Task's keyword changed too, the bytes are not agreed
yet: `techo-sync--sent-fields-equal-p` compares tags the same way, so a waiting
version is still written, the keyword kept.

**The merge after a `412`** (`techo-tags-merge`, by `techo-sync--merge-tags`):

1. No tags line: none in the merge, none in the `PUT`; never `[]`.
2. The base's tags not known: review. The shell always knows them.
3. Every word proven: merged by name. A base name either side took off goes;
   every addition stays.
4. A word unproven, and the server took no base name off: proven words as
   stored, the rest as typed, and the server's additions.
5. A word unproven, and the server took one off: review `tags`. The word may
   be that name. Since M4a4 the server is [asked first](#asking-the-server-m4a4),
   and with the word's stored form known rule 3 merges.

More than 50 to send is review `tags`, never cut. The review's words say which
of the two it is: they name the word, or give the count. Resolving is as for
any review.

**What differs from the prototype and the model**

- `reconcile` merges prose and tags in one; here `techo-sync-decide` merges
  each field, and this is the tag half.
- A refused word counts as unproven in the merge. The model has no refused
  words.
- A merge that leaves the file's own words, each typed as stored already, keeps
  the line, its order too. The model writes a sorted list. One word typed
  another way, and the whole line is written as stored and sorted, though only
  prose changed there: `["Zed","fruit","Alpha"]` becomes
  `["alpha","fruit","zed"]`, as in the model. Kept as typed, it would go with
  the merge's `PUT` and leave an acknowledgment.
- The review carries its reason: `(unproven WORD...)` or `(too-many COUNT)`,
  where the model says `normalization` or `tag-cap`.
- The stored tags known are the base's and the head's, and since M4a4 the
  account's as last read, and the words the server was asked about (`forms`).
- The model's unprovable word `Server Future` is ASCII, so the shell proves it.
  The upload's trace test reads it as `Séance`, which the shell cannot. With
  that, the shell merges tags as the model does on every step: the excusals
  `tags-merged` and `tags-raw` are gone.

**Known gaps.** Both of M4a1's are closed by [the metadata
write](#the-metadata-write-m4a2): a respelling saved while the node was not at
rest is agreed when it rests, and an acknowledgment holds nothing back.

**Limits**

- Respelling one tag clears the acknowledgment of the others. A word the server
  had stored, `É` as `é`, is then unproven again, so a tag taken off there can
  open a needless `tags` review, where the server [could not be
  asked](#asking-the-server-m4a4).
- `É` here and `é` there merge to both words. The server stores one tag (rule
  4), but they count as two toward 50 here.

## The metadata write (M4a2)

One owed write, for a node at rest, of named lines and never the body. It sends
nothing.

**What is owed** (`techo-sync--lines-owed`):

| Line | When | What is written |
|---|---|---|
| `TECHO_TAGS` | its tags are the server's, as proven or acknowledged, spelled otherwise | the stored list |
| `TECHO_TAGS` | the person took it out, and the server's list is not empty | the stored list |
| `TECHO_CONTENT_TYPE` | the person took it out | the server's type |
| a Contact's `TECHO_CONTACT` block | the person took it out | the server's props |

A line is put back only on proof that it was there. `:lines-held` lists the
lines the latest save's text holds, and is the one proof: a save's value fills
in the props of a missing block, and the type of a body that is not Org.
`:lines-out` lists the lines taken out: each was in `:lines-held` at the save
before. A record without that key, an earlier build's, proves none and is owed
none.

**An acknowledgment is not an edit.** `:tag-ack` alone no longer makes
`techo-sync-local-edit-p` true, so the server's next version is written. A real
edit behind one is still pending (`techo-sync-pending-p`).

**One rule.** A node that comes to rest with bytes that differ from the agreed
copy only by tag spellings, or by a tags line taken out, has them agreed; and
any line owed is written soon after. Both are judged in
`techo-sync--put-settled`, whenever the save was made, and again for every node
at each poll (`techo-sync--lines-due`), by the same two functions
(`techo-sync--respelling-agreed`, `techo-sync--lines-owed`).

**How it is made** (`techo-sync--lines-write`), as a feed write is:

1. The file is read once. Its node's bytes must be those of the latest save.
2. An unsaved buffer, a command under way, or anything that blocks a write makes
   it wait. The next poll or save tries again; only the log says so.
3. The intent commits: `(:lines OWED :before HASH :after HASH :generation N)`.
4. The write, through an open unmodified buffer or the closed file. The new text
   is projected first and refused unless only the owed lines differ
   (`techo-note-with-lines`).
5. The commit that acknowledges it: the new bytes are the save and the agreed
   copy, the table's `canonical-write` clears the acknowledgment, and the person
   is told each line once.

At start the intent is decided by the bytes: those before, nothing happened and
the write is owed again; those after, step 5; others, the intent goes. While it
is undecided the node sends nothing (`techo-sync--may-step-p`), so a save of the
bytes Techo wrote is never taken for the person's edit.

A node with a pending edit, a request out, a review, a hold, a Task command
asked for or a lifecycle wish is not written. Its line comes back once it rests.

**What differs from the design notes**

- [tags.md](tags.md#canonical-identity-and-acknowledgments) wanted a write whenever
  normalization changes the spelling, order included. The server also sorts.
  [body-contract.md](body-contract.md#tags) forbids rewriting an unchanged line.
  The code follows both: another spelling is written, whole and in the server's
  order; another order alone, or a tag typed twice, is left as typed.
- body-contract.md puts a line back at the next incoming write or the metadata
  write. The metadata write goes first, at rest. An empty server list is no line
  to put back.
- A restored line goes last in the drawer, not to its old place.
- A tags line taken out was a pending edit and sent a `PUT` with no tags. It is
  no edit now.

**Limits**

- `É` retyped by hand as `é` over a file that holds neither proof is an edit: one
  needless `PUT`.
- Props a block cannot hold exactly are never put back.
- An edit saved while a metadata write is not synced waits for the next poll.
- `:lines-held` follows the latest save, not the agreed one. A Contact's block or
  a content-type line that was typed, saved but not sent, and then taken out is
  put back, the block empty, though no agreed bytes ever held it.
- After a server restore, a title or tags edit saved before the Note's read
  settles stops the Note (`base-mark-stale`). `M-x techo-sync-resume` goes on,
  but the stopped save is not in the record, so its edit is not sent until the
  person saves again: resume, then save again. The file keeps the edit. That was
  so before this slice; since the write clears the acknowledgment, tags typed in
  another order in that window meet it too.
- **An edit the server refused, then taken out again, holds the node until
  another device writes it.** Its request ID stays given up, and nothing is
  pending to send that would settle it. Once the feed shows the node past the
  ID's `If-Match`, a poll settles it
  ([below](#the-give-up-rule-from-rest-m4a2b)). A node whose server copy never
  moves stays held: at the `If-Match`, `unknown_request` means only "not so
  far", so nothing is asked, and nothing is sent to cure it. Nothing newer
  waits then, but a line owed is not put back, and a move or a Task command
  waits. Another edit, saved and answered `200`, frees it.
  - *The rule for a tags line:* while an ID is given up, a `TECHO_TAGS` line
    taken out is a pending edit, as before this slice
    (`techo-sync-pending-p`). Its `PUT` names no tags; answered `200`, it clears
    the ID, and then the line is put back. Not so when the agreed copy held no
    tags line either: nothing was taken out.
  - *Held till another device writes:* the old tags typed back, a tag typed
    another way, an Org `TECHO_CONTENT_TYPE` line taken out.
  - *Not the fix:* "a node with nothing pending holds no given-up ID". A copy of
    the refused request can still land (the guide, "Giving a request up";
    [note-upload.md](note-upload.md#given-up-ids), D1, D2 and D6). Probed: a line
    typed, refused `413`, taken out; the copy lands; another line is edited. With
    the ID kept, its lookup finds the write is ours and the line stays out. With
    it dropped, the line is merged back into the file as another device's.

### The give-up rule from rest (M4a2b)

A refused edit taken out again leaves an ID given up and nothing to send. The
poll settles it, in the feed's lane, with no timer or budget of its own.

**When** (`techo-sync--rest-asks-p`, one pure predicate): the upload is at rest,
nothing pending; the feed showed the node past every given-up ID's `If-Match`;
that revision and the base were both shown under the mark synced to. The guide's
"Giving a request up": only then is `unknown_request` final.

**A revision shown is evidence only under the mark it was shown under.** A
restore takes a node back, so `:behind` keeps, beside the highest revision known
to wait, `:marked (MARK . REVISION)`: the highest shown under the last mark that
showed one. A page or a read with no mark, or a record kept before this slice,
has none: no lookup goes till a marked page shows the node past.

**What is sent:** `GET /v1/requests/{id}` for each ID in turn, before the node is
read. One lookup per ID and poll; none while the node is not shown past.

| Answer, under the base's mark | Done |
|---|---|
| `404` `unknown_request` | that ID and its request go. After the last, a line owed is put back, the node is read and its version written |
| `200`, that request's change | it landed: taken as a late replay at rest. It is the base, read back first if others wrote after it; the file stays as saved, and what differs is sent on top |
| the same, at or below the base's revision | the base holds it: the ID goes |
| the same, its node `null` | deleted since: nothing is settled, and the page asked next shows the purge |
| none, `429`, `5xx` | the ID stays. The server is failing: no other node is read in this poll. The page is asked, and the next poll asks again |
| another `404`, any other status, no mark, another request's change | the ID stays, and the next poll asks again. It says nothing of the other nodes: they are read in this poll |
| `401`; another mark | as for any read of the feed |

- An edit saved while a lookup is out voids nothing: it is kept and sent. A node
  that no longer rests as it did takes no answer.
- The lookup's `200` need not carry the echo the table asks for. The shell checks
  that the change names the request, and gives the table that ID.
- **The person sees,** while it waits: "a request the server refused is not
  settled yet: once the server shows the Note changed, a poll asks what
  became of it". A write that landed after
  all is told once, with its revision. An answer that settles nothing is told
  once.
- **Two polls:** the one that shows the newer version only notes it; the next
  asks and writes.
- **After a restore,** a node at rest is read again first. Found as its base, it
  is at the `If-Match`: the ID stays till a page under the new mark shows the
  node past. Found otherwise, it is in review, and the person's resolve ends the
  ID. A node with a write out at the restore is not read so; what waits for it
  loses its number (below).
- **Not covered:** the IDs a move, a link or a create gave up.
- **Low:** after a lost answer, `:may-have-landed` stays set when
  `unknown_request` drops the ID, until the next write is sent.

### What waits, once the feed starts again (M4a2c)

A number or a parent shown before a start again, a restore or a `410`, is never
compared with anything read after it. A node read again first (`:settle`) loses
`:behind`. Any other, a write out, a create, a node chosen, keeps that a version
waits, and why: `(:revision nil :why WHY)`. It keeps `:marked` too, which names
its own mark and counts under that one alone: after a `410` under the same mark
an ID given up can still be asked about; after a restore it proves nothing.

- **Held as before:** a Task command or a lifecycle step waits for that version.
- **Read:** the next poll that may read the node does, and the read gives the
  number and the parent again. At the base, read under the same mark, nothing
  waits. A number that proves nothing, below the base or beside a base of
  another mark, is not kept: the next poll reads again. A base that moves by a
  write of ours settles nothing: only a read, or an item, does.
- **An edit held for the server's trash** is read for too, once, and nothing is
  written: no revision past the base is known, so a save or a resolve sends
  nothing till the read shows one. The words are those of the node read.
- **A move** to the parent the old history showed is sent.
- **An untrash shown before a restore** (`:untrashed`) goes with it: the edit it
  released, not yet sent, is held till the node is shown out of the trash again.
  A `410` under the same mark takes nothing back.
- **Limit, a write already out:** released by an untrash, and held by the restore,
  its request goes again once the node is read as it was, in the trash. The
  upload table sends it, whatever the trash.
- **Limit, an ID given up:** after a restore, a node at rest already past the
  ID's `If-Match` before `latest` was asked is shown by no page. Its lookup and
  its read wait for the node's next change on the server.

## A refused word (M4a3)

A word the server provably refuses holds its node's save, before anything is
sent, so the prose saved with it is not refused too. The rules are
[tags.md](tags.md#proven-refused-unproven)'s; the choice is G1's.

**What holds.** The first word of the tags `techo-tags-classify` calls refused:
blank, over 64 characters once stored (ASCII only), or holding a control
character, a line separator, a noncharacter, an invisible or a private-use one.
The guide names the classes; the code points are what the server's build at the
pin does. A word merely unproven, `日本` or a lone accent, is not held: it goes,
and the server decides.

**What never holds:** a tag of the node's base, one its file last agreed on, one
the acknowledgment covers, raw or stored, and a marked word
(`techo-sync--words-taken`).

**The hold** is the [pre-checks](#pre-checks)' own (`:prechecked`, rule
`tag-refused`, with the word, the reason and the character). It names the word,
its unseen characters as `<U+200B>`, and the ways out.

| Way out | What it does |
|---|---|
| edit the word, save | the save is judged as any is |
| `M-x techo-sync-strip-tag` | takes U+FE0F out of the word, in the buffer only; the person saves. Offered only where the rest is a word not refused |
| `M-x techo-sync-send-tag-as-typed` | marks the word and takes the file as a save; what it may send goes, and the server judges the word |

**The release** is a save. The mark lifts no hold: it asks for the held save to be
taken again (`techo-sync--retake-p`), in its own event, as if just made and
whatever the node's shape: a file, a Task or a Contact, none of whose bytes
changed. Every limit, the parent and the next refused word are judged, the links
are those the file lists now, and a hold that stays is told. Nothing goes that a
fresh save of the same file would not send. A file that cannot be taken then (gone,
or unreadable) is held till its next save, or the command again.

With the word marked already, a `400` answered, the command says so and names
`M-x techo-sync-retry`.

**The mark** is `:tag-marks` on the node's record, a list of words.

- It is honoured by the one judgement every send passes
  (`techo-sync--limit-passed`): at a save, a freeze and a merge's write; and by a
  resolve. So it
  stands at a retry, after a `400` or a `412`, and after a restart.
- It goes in the commit whose latest save no longer holds the word
  (`techo-sync--marks-kept`): a save, a feed write, a merge, an undo, a resolve,
  the metadata write. A spec reads the source: each function that puts `:save`
  calls it, or is named with why not. Typed again, the word is held again.

**A save is held whole.** The upload's table takes a save field by field, and the
hold was judged again after each: body and tags changed in one save, the hold
went at the first and came back only at the freeze, and a link in that save was
taken. The hold of the whole save is now put back after its events, for every
limit.

**With the other rules**

- *The metadata write:* a held or a refused save is pending, so its tags line is
  not touched. Once the server has stored a marked word otherwise, the line is
  written as stored, as for any tag, and the mark goes with the word.
- *The merge by name:* a refused word counts as unproven there, as before. Marked,
  it merges and goes; rule 5's review stands.
- *A write already out* when the held save is made may have landed: its own
  request goes again, under its own ID, till it is answered. Nothing newer or
  older is sent.

**Limits**

- Sent as typed, a file changed on disk outside Emacs goes as it is on disk, not as
  it was when it was held. A buffer's unsaved edits do not go.
- The mark is one node's. A Note re-keyed has a new node, and its word is held
  again.
- A tag the lists refuse that the server stored on another node only is no longer
  refused at a save once an answer about it, or the account's tags as read, show it
  stored ([M4a4](#asking-the-server-m4a4)). A save held already waits for the person.
- A refused word in a create queued by an earlier build is not judged again: it
  goes, and the server's `400` says no, as before.
- A lone accent is in the guide's table of refusals and is not held: the client
  does not judge what comes first once a word is stored
  ([tags.md](tags.md#proven-refused-unproven)).

## Asking the server (M4a4)

Whether an unproven word is the tag another device took off, only the server can
say. So it is asked, and rule 5's case merges by name.

**When.** After a final `412` (a create's too, once its revision 1 is read back),
before the head is read, and only for words of the latest save with no proven
stored form. Never before a write; never after a restore, which is a review
whatever the words are.

**Where in the pump's order.** The head's read is owed (`:owed` `get`, the state
`checking`). Where it would go (`techo-sync--send-owed`), a word left to ask goes
instead, `POST /v1/tags/normalise`, and the read stays owed. So no table changed,
nothing marks a node as asking, and a kill at any point asks again or finds the
form kept. The ask writes nothing on the server.

**A request** holds at most 50 words and 16 KiB as encoded (`techo-tags-batches`);
more go one after the other. A word over 256 characters, or one JSON cannot hold
(half a surrogate pair), is not asked: it would refuse the others too.

**An answer** is taken whole: a `200` whose `stored` has a string or a `null` for
each word. It shows no `Techo-Mark`, so it skips the client's sync.

| Answer | Kept | Then |
|---|---|---|
| a stored form | for good, `:tag-forms`, 1,000 at most, the oldest dropped | the word is proven: rule 3 |
| `null` | in memory, for the session | rule 5 reviews |
| none, `404`, `429`, `5xx`, malformed | nothing | the head is read at once; rule 5 reviews, as before M4a4 |
| `401` | nothing | the key ends, as at any `401`; after a login the head is read |

A failed ask starts no client-wide wait and spends none of the node's budget. It is
not made again for that node till its head is read.

**The account's tags.** `M-x techo-sync-refresh-tags` (the editor calls
`techo-sync--tags-refresh`, and so do the bulk commands' prompts) reads `GET /v1/tags`, every page, in
the pump, after any Note owed or due a request and after the feed's page. Each
`next` must be after the one before, by code point ("Your tags, in order"): else a
faulty server could keep the read going for ever, and the read ends. The last page
keeps them all, `:account-tags`; anything else that ends
the read keeps the old copy. No poll reads them. `techo-sync-tag-candidates` gives
them with the tags of the nodes held here, for completion.

`next` goes back percent-encoded by `url-hexify-string`: `url-build-query-string`
leaves `+` as it is, which reads as a space, and the same page would come for ever.

**What each proves.** That a word is there, not that one is missing:

- *A stored form:* the guide says it is "exactly what a write [...] would store" and
  may be kept "for as long as you like".
- *A listed tag:* the list may be old, and the tag on no node now. It is still a
  stored tag, and the guide says one "sent again, is stored as it is", and that a
  later Techo "never refuses a tag this one takes".

So both prove a word in the merge, and at a save neither is held as a
[refused word](#a-refused-word-m4a3) (`techo-sync--words-accepted`).

**Learning that a held word is stored does not send it; the person saves.** A
refused word's hold ends only by the person's act: a save of the file, though not a
byte changed; `M-x techo-sync-send-tag-as-typed`; or the strip, then a save. An
answer, a store's opening, a base that moved, the feed or a merge takes no save,
lifts no such hold and sends nothing for it (`techo-sync--held-again`).

When an answer or an opening finds a held word stored, the person is told once for
that hold (`techo-sync--held-words-told`, `:told` on the hold), unless the file is
its node's no more: re-keyed, kept here only, purged, or in the local trash.

Whether the word is refused still is worked out wherever the hold is looked at
(`techo-sync--held-word-proven-p`), and marked nowhere. So a save takes a Task whose
own bytes did not change, and the command takes the save, says the tag is stored,
and marks nothing.

**Limits**

- An ask with no answer holds the wire for one timeout before the head is read.
- A word saved while the head's read is out is not asked: rule 5 may review it.
- A review `tags` already open stays till it is resolved.
- A refused word is found stored elsewhere only once the account's tags are read, or
  the server was asked about it.
- Both proofs hold for the same Techo or a later one. The guide does not promise them
  of an earlier one (a downgrade, a restore onto an older build). There a proven word
  is usually refused with a `400`, handled as today. At worst it folds to the name
  another device took off, and that one tag comes back. The sentence wanted in the
  guide: "A stored tag or form holds for any Techo, an earlier one too."

## The tag editor (M4a5)

`M-x techo-set-tags` adds or takes out one tag at a time until an empty answer. It
changes the node's `TECHO_TAGS` line in the buffer, as the person's own edit (A1):
no save, no store write, no write to the server. The save sends it.

- **A tag the node has goes out, any other comes in.** `Work` is `work` where the
  stored form is proven (`techo-tags-toggled`).
- **With no `TECHO_TAGS` line** the editor starts from the server's tags, which such a
  node keeps. A line made from the typed tag alone would take the rest off the
  server. So it starts only from what is known (`techo-sync--tags-not-known`): the
  base of the record that holds the node's ID, whatever file that record names (a
  Task pasted from another file, a renamed Note). A node with no record, or whose
  create never left and named no tags, starts from none. While a write is out or
  owed, a save with other tags waits, or a review or a settle is open, it
  **declines**, says why, and changes nothing.
- **Offered:** `techo-sync-tag-candidates`. Signed in, the editor also asks for the
  account's tags again (`techo-sync--tags-refresh`) and waits for nothing. Offline
  it asks nothing.
- **The line** is written by the metadata write's own writer
  (`techo-sync--node-with-lines`), into the whole buffer by
  `techo-sync--change-buffer`, which refuses a text that changed.
- **After each prompt** the buffer is read again and the node found by its ID. If its
  tags changed meanwhile, nothing is done and the person chooses again.
- **One undo** for each tag changed.
- **Return on the empty prompt ends it,** whatever completion UI is on
  (`techo-sync--tag-prompt-setup`): `fido-mode`'s own return would take its first
  candidate, a tag the node has.
- **The last message** promises a send only when no refused word that is not marked is
  left. Else it says the save will be held, and for which word.
- **A read-only buffer,** a node that does not read (a tags line that is no list), or
  a place in no node: a user error, before anything is asked.

**The keys** (T5). `techo-mode`, buffer-local, is on in the Org buffers of enrolled
files while a session is open, beside M3d2's read-only
(`techo-sync--protect-visited`), and settled as a file is enrolled or forgotten. It
remaps `org-set-tags-command`; `C-c C-c` calls that command by name, so it goes
through `org-ctrl-c-ctrl-c-hook`. The whole buffer is judged, narrowed or not.

| Point | `C-c C-q` | `C-c C-c` |
|---|---|---|
| a Note, a Project or a Journal, before its first heading | Techo | Techo on the `TECHO_TAGS` line, else Org |
| a heading in one, and under it | Org | Org |
| a Task's or a Contact's own heading line | Techo | Techo where Org would set tags |
| under it, before any heading inside it | Techo | Techo on its `TECHO_TAGS` line, else Org |
| a heading inside a Task or a Contact, and under it | Org | Org |
| an unmanaged heading, or above the first in a Task or Contact file | Org | Org |
| anywhere, with a prefix argument | Org (it realigns) | Org |

**A refused word** (T6) is explained: the word, the character, its class. One the node
has is asked of first, each once.

| Offered | When | What it does |
|---|---|---|
| use it without U+FE0F | that mends it | the stripped word, in the buffer |
| keep it as typed | it is at most 256 characters | the word stays in the buffer. If the node's latest save holds it and the buffer is the file, it is marked and that save goes ([M4a3](#a-refused-word-m4a3)) |
| take it out | the node has it | it goes from the buffer |
| change nothing | always | nothing |

**Limits**

- A word kept as typed before any save holds it is not marked: a mark goes with its
  word. Nor is one in a buffer with unsaved changes, or whose file changed on disk:
  the mark takes the file as a save, a text the buffer does not show. Its save is held and says so; "as typed" again, in the editor or by
  `M-x techo-sync-send-tag-as-typed`, sends it.
- Org's speed key `:` and Lisp call `org-set-tags-command` by name, not by a key: they
  set Org's tags.
- A node whose text does not read, a Contact's broken block among them, is mended
  before its tags can be set here.

## A review shown, and the texts kept at takes (M4c1)

`M-x techo-sync-show-review` on a node in review shows both sides, then `k` keeps
the file, `t` takes the server's version and `q` leaves the choice for later. It
is read-only, writes nothing, and asks the server nothing: the server's side is
the version the review stored. Every message that announces a review names it
first (`techo-sync--show-way`).

- **What is shown** (`techo-sync-review-shown`, pure but for a parent's name): a
  line diff of the node's own text in the saved file against that text as a take
  would write it. A version the file cannot hold is shown by its fields, with why.
- **R2, a key acts on what was shown.** It carries the review's kind, revision and
  restore mark, and the hash of the node's bytes in the file. If any is another
  now, nothing is done, the person is told, and the view is drawn again
  (`techo-sync-review-moved`). Then `techo-sync-resolve`'s own refusals apply.
- **A keep sends what was shown.** `k` reads the file again and refuses unless its
  bytes hash as the view's did (`techo-sync--hash-shown`).
- **R1, the text is durable first.** The node's bytes as read, a heading's subtree
  alone, go on its record in the write intent's commit. If that commit fails, no
  buffer or file changes. From `M-x`, `C-u techo-sync-resolve` keeps them too.
- **Rule K: Techo never drops or overwrites a kept text.** Every text the
  file held when a take was about to replace it is kept until the person drops it.
  `:replaced` on the record is a list, newest first, of
  `(:text TEXT :revision N :at TIME)`, N the revision being taken. Only a take's
  commit adds to it (`techo-sync-with-replaced`). No recovery, failed write,
  later take or acknowledgement changes it, so nothing has to judge whether a
  cut take happened.
- **Nothing is added** when the take changes no byte of the node, or when the
  newest kept text is these bytes already, as when a failed take is made again.
  Both are about bytes in hand. A text the person never edited is kept too: a
  server restored from a backup may hold it no more.
- **`M-x techo-sync-show-replaced`** shows every text, newest first, read-only,
  each under "Kept TIME, when the server's revision N was being taken". It claims
  no more: a cut take may not have replaced it. It never writes the file.
- **`M-x techo-sync-drop-replaced`** says how many there are, asks, and removes
  those it asked about. A text kept while the question was open stays.
- **Forget** is the only other thing that removes them. Its message says how many;
  it warns and does not refuse. A re-key moves the whole list to the new
  node's record, in the commit that makes it, so it is never in two; the
  hand-off at its create's 201 carries it (`techo-sync--hand-off-keys`).
- **Nothing sends, hashes or projects** the list.

| Review | Shown as | A take writes over text |
|---|---|---|
| `prose`, `title`, `tags`, `at`, `deadline`, `scheduled`, `contact`, `content-type`, `fields`, `restored`, `undone`, `old-copy` | a diff | yes: the text the file held is kept |
| `parent`, `status` | one line a side | no: one property or keyword is written, then the text is merged, which has its own undo |
| `has_children` | one line a side; `k` goes on with the purge | no version to take |
| `identity` | one line a side; the way out, no key | cannot be taken |
| `props-held` | a diff by field; the way out, no key | cannot be taken |
| kept by an earlier build, no version stored | its words; forget and enrol | cannot be taken |

A review of reason `state` cannot be reached here: only the core's
`techo-queue-rebase` makes one, and the shell never calls it
([Production differs](#production-differs)). A run of the whole shell suite with
that function counted saw no call, and no such review stored.

### Limits (M4c1)

- The list has no bound but the person's: each text is whole, and stays in the
  store until they drop it. Some may be texts they never edited.
- A take that never wrote the file leaves its text in the list too, the same as
  the file's.
- The view shows the saved file. Unsaved edits are not in it; it says so. A keep
  is refused for them, and a take waits.
- A Task whose heading is gone from its file cannot be pointed at, so its review
  cannot be shown until the heading is back. Its kept texts can, by its file, and
  so can a purged node's, by its file's name, that file there or not
  (`techo-sync--replaced-at`). While the Task's file is missing or cannot be read,
  its heading is not known to be gone: its texts are listed, and shown once the
  file can be read.
- The words that a forget drops the texts come with the forget, not before it.
- An edit of more than `techo-note-anchor-max-distance` lines is shown as all of
  the old lines, then all of the new, between the common ends.

## Pre-checks

A save the server would refuse for its size is kept in the file and
not sent (M3a1). `techo-sync-precheck` judges the request as it
would be sent, built once by `techo-sync-request-object`, so the
size checked is the size sent.

| Limit | Counted as | Past it |
|---|---|---|
| title, 1,000 | code points | held |
| body, 1,048,576 | bytes of UTF-8 | held |
| request, 2,097,152 | bytes of the JSON as sent | held |
| props, 4,096 | as Techo stores them, which a client cannot compute | not judged here: the server's `413` `props_too_large` refuses the save, and the words name the limit |
| a tag the server provably refuses | [its characters](#a-refused-word-m4a3) (M4a3) | held; a mark sends it |
| tags, a tag, U+0000, an ID not version 7 | as before | the save is not taken, or the file not enrolled |

- **The hold** (`:prechecked` on the record: rule, limit, size, the
  hash of the bytes judged). It is said once, naming the limit and
  the size; `techo-sync-behind` and a resume say it again.
- **Nothing of a held Note goes:** no older save in its place, no
  retry, and no merge's write into the file. A merge whose result is
  past a limit is written and held, and its words say it is not sent.
- **It is judged again** at a freeze, at the hand-off from the
  create, and whenever the base moves: a request is a few bytes
  larger as a create, or on a base with other props.
- **It ends** when the file takes other bytes: a save within the
  limit, the server's version, an undo. A restore over a held save
  is refused.
- **A save made while a Note is stopped** is the save sent at the
  resume (M3a1). Before, the save before it was sent and the later
  one lost to the next feed write.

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

**A create at its budget** stalls at the next dispatch, whether its last
send was refused (`503`) or got no answer, and a resume sends it again
(each a spec); none waits.

**A save that only reorders the tags keeps the acknowledgment**
(M1d6; before it such a save stopped the Note, and the stop stuck). A
Note's tags the server stores otherwise (`Work`, `Home` stored `home`,
`work`), then the raw tags reordered and saved: the save is taken,
nothing is sent, and the next write carries the new order. It is
taken at rest, while a PUT is out, while Refused, in a hold's read or
lookup, and with the base read before a restore learnt. Each is a
named run of the upload model that
starts as the create's hand-off leaves the record; no model rule
changed. The upload table has
5 rows for an acknowledgment kept, where it had one.

**Still stopping, reachable** (run through the shell; a
named run to add, never a row by hand): a reorder while Refused with the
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
  one item's op to `frobnicate`; the client gets it over HTTP, reads
  the node and writes the edit, and the feed goes on (M2a1b).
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
bytes fewer): a page 347 to 364 bytes; a node read 318; a lookup 321; a
create or replace 437 to 441, plus its JSON body (85 bytes for a short
Note); the login 239 plus 102 to 118. Answers: a node read 241 to 304
bytes; a page of 100 items 36,171.

**Decode and parse**, a node of 1,015,568 bytes in every script: UTF-8
decode 2.7 to 4.1 ms, JSON parse 1.8 to 2.2 ms, JSON serialize 1.0 to
1.8 ms; the Org projection of a 1 MiB Note 45 to 75 ms, an inject into
it 138 to 173 ms. The projection's figure holds for one shape of text only
(corrected 2027-01-01): in one probe run on Emacs 31.1, no disk flush,
1 MiB of prose took 20 to 54 ms and 1 MiB of 21,000 short headings about
1,050 ms. A page of 100 items: parse 0.2 to 0.5 ms, the whole
answer handled in 0.6 to 1.6 ms.

**Worst pause on the main thread,** with the round trip's few Notes. Since M5
G4 (2027-01-01) a poll, an answer and a save read only the records not at
rest and the file's own, so 2,000 Notes at rest add little to these; opening
a session and the status list still read every record
([the figures](local-boundary.md#the-budget-l12)). A
timer every 2 ms, while the shell works: url.el 10 to 36 ms, curl 11 to
14 ms. The longest answer handler:
url.el 11 to 46 ms, curl 11 to 12 ms. The save hook on a small Note:
url.el 3 to 35 ms, curl 4 to 40 ms. Two things make the long ones, and
neither is the transport: garbage collection (10 collections a run with
either, about 13 ms each, landing in whatever runs: with url.el more
often in a handler, with curl in a save), and the remote edit's write
(inject, fsync, and a directory `sync` run as a blocking subprocess),
which varies with the disk. A 1 MiB Note pauses a save for
more than its projection: 172 ms for a later save of prose, 447 ms for the
first (2026-12-31, one run each, Emacs 31.1, no disk flush).

## What a crash loses

Since slice M1a the records are in SQLite ([store.md](store.md)), each event
one transaction. A crash or a restart loses what is in memory, and nothing
the store holds. The key is in `auth-source`.

- **Kept:** each Note's record (base, agreement, frozen request, its ID,
  given-up IDs, tag acknowledgment, the hold), the
  cursor, the enrolled files, and the restore mark's sync record.
- **Lost, and made good:** the request on the wire. The next session takes
  it as a lost answer (`restart` or `recover`): the same request goes again,
  with its ID, or is looked up. That counts against the Note's budget of 4,
  so a Note in the middle of a restore's reads can stop saying its budget is
  spent, for the person to resume. The feed's page: its cursor had not
  moved, so the next poll reads it again and skips what was applied. A
  stalled sync is shown again at each sign-in.
- **Named, not sent:** a save cut by the kill after its file was written and
  before its commit. The next session names the file, soon after its open:
  the files are checked then, in short pieces, and one not yet checked takes
  no write from the server (M5 slice G5). Save it again to send
  it. It is not sent by itself: it looks the same as a change made outside
  Emacs. From M5 slice B1 on both are sent, 20 or fewer
  ([P18](milestones.md#the-owners-decisions-for-m5-2027-01-01), 2027-01-01).
- **Recovered:** a worker's write cut after its intent's commit (M1c1): the
  next session retires it, or syncs the file and acknowledges it. The text
  a take is to replace commits with that intent, so it is there either way (M4c1).
- **Lost:** the logs.
- **Not a crash's alone** (corrected 2027-01-01): a save made in a new
  session before the store opens is not taken, since the save hook comes
  back with the store. With `(techo-start)` in the init file the store opens
  as Emacs starts, so such a save is kept, and sent once signed in (M5 slice
  G5, [P24](milestones.md#the-owners-decisions-for-m5-2027-01-01)).
  Without that line it is so after every restart of Emacs, until a Techo
  command opens the store: the text is in the file, and the next save sends
  it.

`make check-e2e-kills` kills three trips after each of their commits,
file writes and moves, and at each answer to a write the server
applied, before the client takes it; each run, finished by a new
Emacs, ends right. The third trip crosses two merges after a final
`412`, the second after a request given up; a settle read after a
`410` that writes another device's edit; and a real restore, whose
settle read takes the server's version back. A merge cut before its
intent is made again from the file; one cut after its write is
acknowledged by its recovery. Either way it is sent once, on the
head, and its undo still puts back the person's text. A write whose
answer the kill took goes again with its request ID, and the server
replays it. Not crossed: a review after a restore. Every write into a file is the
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

   **And of a login's 401 at the pin, `4e3b902`** (since `76314ad`), in
   "Authenticate": "Every `401` has `WWW-Authenticate: Bearer`, a login's
   too." So [what this build does](#what-this-build-does) no longer lists
   it; this build does it at `src/techo/errors.sls:170-171`.

## Production differs

Where the code differs from an owner decision, a design or a model, as of
M4c. Where the bulk command differs from its model is in
[tags.md](tags.md#the-core-in-elisp-m4a6). Each goes with the slice named ([milestones.md](milestones.md));
"None named" says no slice is to remove it.

| Decision | The code | Slice |
|---|---|---|
| The scope is the account, as a directory, locks and a marker ([identity.md](identity.md#scope)) | The scope directory and the scope lock (M1b3b); the tree lock, the marker and `techo-adopt` (M5 A3). `DATA/account` names the account, and the marker must agree (P14): one data directory is one account's. Two data directories whose trees overlap are not refused. A second Emacs is told, and tries again only on a command, not every 60 seconds | None named |
| The data directory's refusals ([identity.md](identity.md#location)) | `techo-data-directory` holds only the login-wait file (M1b3a). Remote or synced, it is not used and the wait holds for the session. The store is in it since M1b3b, and a refused directory opens nothing. The two grounds that need a Techo directory are checked since M5 A3, and one on a network file system is refused too | Closed (M5 A3) |
| A key is dropped from `auth-source` where the backend can ([identity.md](identity.md#logout-and-a-key-that-is-dead)) | Done, and said truthfully when it cannot (M1b2); checked only against a netrc file, which cannot delete | A backend that deletes, when one is in the container |
| Blocked writes go to review ([local-boundary.md](local-boundary.md#l3-l10-the-workers-write)) | A hard link, another owner, a read-only file or a read-only directory holds the Note back with its reason, kept on the Note's record as `:blocked` and shown at the store's open (M1c2). The Note holds only itself and the feed goes on (M2a1a); no snapshot of the file's state is kept, the check is taken afresh at each poll. A read-only buffer, read-only text or a file in another encoding holds the Note back the same way, in words naming the cause, tried again at each poll: the owner accepted this as final (2026-12-17), and no durable review is built | Closed (M2c1) |
| A purge after a `412` goes again whenever the head is still trashed (the queue core's rebase, [operations.md](operations.md#the-rebase-d)) | The shell drops the wish wherever the base leaves the trash or holds other content than the person was asked of (M3e4); the core is unchanged | None named |
| A plain purge refused `409 has_children` is a step of the queue ([operations.md](operations.md#the-queue-c)) | No row of the queue table takes it: the shell rests it refused by hand, for retry and cancel (M3e4) | None named |
| A folder's purge is one compound of the queue, its `DELETE` refused `has_children` looping by itself ([operations.md](operations.md#dependencies-across-nodes-e)) | Its phase is the record's; that refusal is a review for the person; any write elsewhere drops the rest; a `412`, `404` or `400` to `move-children` is taken by hand (M3e5) | None named |
| A re-key is offered on a Dead node alone, and a finished Task is re-keyed open (the model, D3, [operations.md](operations.md#re-key-and-keep-local-m3e0)) | Offered at the feed's purge too, whatever the upload's state, and only while something is unsent; the new node follows the file, so a finished Task stays done (M3e1, M3e2) | None named |
| An edit to an archived node sends the replace, then `unarchive` (D8) | Only a save's edit does. A file kept at a resolve, after an undone merge or an attach, sends its `PUT` alone (M3e8a, M3e9) | None named |
| A held edit goes by itself at an untrash elsewhere (D9) | Not one of a node stopped, in two files or in review then: the person's save, resume or resolve sends it (M3e8a) | None named |
| A heading's restore (D13) | `techo-restore-local-copy` refuses a Task or a Contact, as before. The way is to forget it, then `techo-sync-attach` with its ID, which appends it to the capture or Contacts file (M3e9) | None named |
| A rotation is recorded in the store first, and the old secret tried once after a crash ([identity.md](identity.md#rotating-the-key)) | No such record: a kill inside a rotation costs one login, and no text (M1b2, tested in M3e8b) | None named |
| Decide asks the queue's rebase (M3a's plan) | Decide has its own rebase of the parent (M3b3b) and of a Task's status (M3c6), and never calls the core's; the seam gates dispatch | None named |
| After a restore, a held write whose node is not as it was is merged, as after a `412` ([restore-mark.md](restore-mark.md)) | It goes to the review `restored`, never a merge (the owner, M2b5) | Closed (M2b5) |
| Keep-local's mark in the buffer (D16) | None before M4c4: a node kept here was listed `kept` by `techo-missing`, and told so at each save. Now its mark says "kept here only" | Closed (M4c4) |
| A re-key's `[[id:N]]` opens its file (D1) | It does while a session is open (M4b3). A promotion out of a re-keyed Note goes as any other (M4b5); its file renamed is followed, as any node's (M4b2) | None named |
| A re-key for every Dead node with unsent text (D1) | Not for one enrolled beside its own Org ID (B8): it is kept here, or forgotten, its `TECHO_ID` line taken out, and enrolled again (M4b4) | None named |
| Native tags on a managed heading are shown in a face that says they are local (F7) | The face `techo-local-tags`, since M4c4 | Closed (M4c4) |
| The editor asks the server for a stored form (T3, [milestones.md](milestones.md#m4a-tags)) | It reads the account's tags again, and asks nothing about a word. An unproven word is asked about after a `412`, and before a bulk command. Accepted by the owner, 2026-12-28 | None named |
| A missing `TECHO_TAGS` is restored ([body-contract.md](body-contract.md#tags)) | Only one the person took out, and only where the server's list is not empty (the owner, T1). While a request is given up, taking it out is an edit (M4a2) | None named |

## What M4b leaves

Every limit of a node that has an Org ID of its own beside its node ID
(M4b1 to M4b5), checked against the code at M4b's exit. The detail is in
[body-contract.md](body-contract.md#identity), at the "Limits" of the
slice named. Four were cured by a later slice and are not here: the
misplaced drawers M4b1 let pass (M4b2); a held original whose drive is
away, taken for gone (M4b2b, but for the mount point below); a forget after
the `TECHO_ID` line is lost, which led to a second node (M4b4, in that order
only, and but for the cases below); a node purged elsewhere, sent to a `techo-rekey` that refused
it (M4b4).

**Lines changed by hand (M4b2)**

- A heading's two lines replaced by one new `ID`, then enrolled: a second
  node, the first listed in `M-x techo-missing`. Way out: put both lines
  back before enrolling.
- A file so changed: held, "Put back ID … and TECHO_ID …", enrolled again
  or not. Way out: put both lines back, save.
- A file with CR LF line ends or a byte order mark: enrolled, then refused
  at the save. Way out: save it as UTF-8 with Unix line ends.

**The original's directory is away (M4b2b)**

- An unmounted mount point with files of its own, the held original
  directly in it: a saved copy takes the node, and the server the copy's
  text. Nothing warns. Way out: none.
- A node not held, its drive away: a saved copy takes it, "moved to". An
  edit Techo never saw stays in the old file, unsent.
- A plain Note stopped for an edited `ID`: its record follows a copy that
  has the old ID, and `techo-sync-resume` there sends the copy's text. Way
  out: put the `ID` back in the original, and do not resume in the copy;
  then give the copy a new `ID`, save it, and save the original.
- A held node whose directory was renamed, or emptied by moving its file
  out: blocked, and the words say why. Way out: make the old directory,
  with any file in it, then save the file where it is now, both its lines
  right.

**Links (M4b3)**

- No session open: a link by the node ID is Org's "Cannot find entry". Way
  out: any Techo command that opens a session.
- An exported HTML link reaches the file, not the heading. Way out:
  `org-html-prefer-user-labels`, for a link by the Org ID.
- No session open: exporting a file with a link by the node ID stops,
  "Unable to resolve link". Way out: open a session, or set
  `org-export-with-broken-links`.
- `org-lint` and completion of stored links do not find a node ID.
- org-roam's database lists a node by its Org ID only: a link by the node
  ID opens, and is no backlink in org-roam (M4b7's check, org-roam 2.3.1).
  Way out: link by the Org ID where backlinks matter.
- A buffer narrowed away from the node: the link stops at the narrowing's
  edge. Way out: widen.
- A file renamed while Emacs was closed: a link by the Org ID does not
  open. Way out: save the file in a session, or let Org scan it.
- With `org-id-track-globally` nil: a link by the Org ID, from another
  file, does not open.
- Two Emacs sessions: one's exit can drop from Org's table an ID the other
  saved, or an open replace its entry. The link does not open, or opens the
  record's file. Way out: the next session puts a dropped ID back; else as
  for a rename.
- A table file Org could not read, made readable by its mode alone: it
  takes no ID until the next session.
- A link by the node ID to a large file the person declines to visit: Org
  scans every file it knows, once.

**Forget and attach (M4b4)**

- Not held, its directory away, its `TECHO_ID` line taken out by another
  program: forgotten with no warning; enrolled later, a second node.
- Renamed outside Techo with its `TECHO_ID` line lost: forgotten under its
  old name with no warning; enrolled under the new one, a second node. Way
  out for both: put the `TECHO_ID` line back before the forget, the
  directory mounted first.
- A heading cut into an enrolled file that cannot be read: not found there,
  so forgotten with no warning.
- A `TECHO_ID` line with no `ID` line: neither enrolled nor attached. Way
  out: put the `ID` back.
- A heading that lost its `TECHO_ID` line, a copy with both lines in the
  same file: forgotten as the node. The copy deleted and the original
  enrolled: a second node, its text kept. Way out: put the original's
  line back before the forget.
- Forgotten with both lines, then the `TECHO_ID` line lost, then enrolled: a
  second node; nothing says so. Way out: put the line back before enrolling.
- A re-keyed node in the review `identity` takes no new ID: the forget says
  "was not given a new ID", and nothing changes (M3e2's rule). Way out: none
  known.
- A file's own Org ID changed, the old one alone in another enrolled file:
  the words say to put both lines in that other file. Done so, the ID is in
  two files: both are blocked and nothing is sent. Way out: take both
  lines out of the file that is not the node's text, save it, then save
  the other. Taken out of the wrong one, the record follows the other and
  its text goes over the node.

**Promotion (M4b5)**

- The link replaced by one by the Org ID, or deleted, before the Task is
  made: told "no longer holds the link", untrue for the first, and the
  Note's cut may go before the Task. Only the order is lost.
- Plain TODOs refused since, nothing written: a drawer Org does not read, a
  second drawer, a v7 `ID` repeated in the TODO's subtree. Way out: mend the
  drawer, or give the TODO another ID.
- A v7 `ID` in upper case that is a node here in lower case: taken as an Org
  ID, so a second node; at an enrolment too. Way out: write it in lower case
  first.
- Abandoned while another node has the TODO's Org ID: the Note's wait says
  the Task goes "at t.org's next save", untrue until that node is gone. Way
  out: forget that node.
- Some drawers are refused in raw words: `drawer-invalid`,
  `property-invalid ID`. Way out: mend the drawer.
- A kill just after the Task's record is made: never told that links by its
  Org ID open here only.
- Another node took the Org ID before either file was written: the
  promotion is held, and an edit of the Note waits. Way out: abandon the
  promotion, or forget that node.
- Held so with both files written, the Task then taken out of the capture
  file: told "nothing was written", though the Note holds the link. Way out:
  abandon, which keeps the text in a file.
- A remote file: another node could take the Org ID between the check and
  the record. Not seen; by reading only.

**Not of one slice (the plan's, 2026-12-29)**

- The same file enrolled on two machines before either syncs: two nodes.
  Each client sees only its own store.
- A file put back to before its enrolment, with the store lost too, is
  enrolled as new.

**Open for M4c, closed in M4c2**

- `TECHO_PARENT` holding an Org ID was refused in raw words
  (`parent-invalid`), where the plan (B6) promised words that give the
  node ID when it is known. M4c2 built those words and `techo-move`; one
  that is itself a version 7 UUID is still read as a node ID
  ([body-contract.md](body-contract.md), "Limits (M4c2)").

## The restore mark

Slice M1r3 ([restore-mark.md](restore-mark.md)). The tables still
decide each Note's step; around them:

- **One sync for the client** (`techo-machine-sync`), kept in the store
  with the Notes. Every answer to a Note's request, and the feed's, goes
  through it first; a mark neither synced to nor left behind (or any,
  while none is held) brings a sync. A client that holds no mark has one
  due from the start (`techo-store-fresh-sync`). While it is due or stalled nothing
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
- **The mark's reads.** A request held after a restore
  sends `GET /v1/nodes/{id}` and the lookup; the Note carries on in
  `checking` and `looking` only then. On the node as it was the same
  request goes again, with the mark synced to. A held write that
  never landed, its node not as it was, goes to review `restored`,
  never a merge (M2b5). The review sits in the table's `review`
  state, so a later start again of the feed cannot end it; a save
  in it is kept and nothing is sent; another restore ends it and
  reads the node again. Its words say when the server's version was
  archived, trashed or moved, and what a resolve then does.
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
  page checks, heads and purges held to the model's specs (M2a1b,
  done: [machines.md](machines.md));
  starting again on a `410` (M2a2, done). Provisional landings, rollback
  proofs and a cache of heads are not built.
- **The rest of the tables:** built: re-keying (M3e1, M3e2); a move as
  a queue step (M3b4a).
- **The rest of the Org contract:** built: local-only text and its
  anchors, parents, links, `TECHO_ID`, bodies that are not Org, props in
  an upload (M3a to M3d, M4b). Not built: a title after body text, still
  refused (`outside-slice`, `title-not-first`).
- **Live buffers** (0i): built. An open, unmodified buffer takes the
  server's version (M2b1), and recovery reads the buffers (M2c1); each
  0i case's production twin is listed in
  [local-boundary.md](local-boundary.md#production-twins-slice-m2c1).
- **Polling:** built: the client-wide back-off (M2c2) and the poll
  timer (M2c3). Not built: the directory sync off the main thread, after
  0.1.0 and only if it measures slow (P23). A 1 MiB Note's projection stays
  at the save ([P22](milestones.md#the-owners-decisions-for-m5-2027-01-01), 2027-01-01).

## Decisions to revisit

- **Enrol sends nothing**; the next save does.
- **One unmodified buffer takes the server's version** (M2b1): the
  buffer changes first, inside a change group, and must then hold
  the new text; then the write intent commits and the file is
  written; then the buffer is marked saved from the write's receipt.
  A refusal cancels the change and writes nothing. The view is kept,
  the undo list emptied, no save runs and nothing is sent. Not
  judged: a clone of the buffer apart from its base, and another
  program changing the file in the instant between the read and the
  change. One stop no longer halts the whole feed (M2a1a).
- **The attempt budget is the model's, 4,** for every write and read,
  a create being sent included (decided by the owner, 2026-12-12, M1d2:
  the shell's own cap of 6 resends is gone). The budget counts every
  request of the frozen create; the backoff between
  resends stays (1 s doubling to 60 s). A resume starts a new budget;
  nothing else resumes a stalled create. If a proxy strips the request-ID
  echo from every answer, each is a fault, and the stall says that the
  answers came without it.
- **The person's next edit sends Org's form** (trimmed title, final
  newline) over another device's, as body-contract.md says.
- **Login waits in its command** for the server's answers, so the
  `auth-source` calls (a prompt, gpg) happen there, never in a callback.
- **The Bearer registration is global** to url.el in that Emacs.
  Recommended to the owner (M1b1): keep it. It is added only when
  none is registered and gives no credentials; without it url.el
  never calls the callback of a `401` with no key sent.
- **Tags compare as sets of stored forms** (M4a1), where the client can
  prove them: ASCII, or a tag of the node's base. Any other raw tag the
  server folds to one it holds costs one needless replace before its
  acknowledgment. The guide at the
  pin, `4e3b902`, has the server's own fold ("Ask what a tag would be
  stored as", `POST /v1/tags/normalise`); since M4a4 it is asked after a `412`, not before a write.
- **The sync's own read is `GET /v1/changes/latest`**, a changes answer
  with the mark. One request is on the wire at a time, so a read goes
  again only after the last one answered or timed out (the models send
  one "still out or not"); between reads, and before a request whose
  answer showed a mark left behind goes again, the create's backoff.

## Verification

- `make test` runs 2,409 shell ERT specifications (M5a3): the shell with a fake
  transport, url.el against a loopback server, the Note port against its
  prototype. The store's own are in [store.md](store.md#verification).
- [The mutation record](shell-mutations.md): 2023 mutants: 2019 killed, 4
  survived; it says why under "Survivors". The first slices' share, as
  history: M1r3 dropped one (the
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
  key not kept, and a changed server address. With the guide's rule 7
  gone (2026-12-14), 59 went, those of the probe, the flag, `covered`,
  the fallback's adopt, rule 1's read, a create sent with no mark and
  the rows they stood on, and 24 came: a write sent with no mark; a `413` without the echo
  sent again or stopped unnamed; a stall that miscounts the answers
  without the echo; an answer that is not Techo's
  taken (a `401` among them), in doubt or not; a lookup's plain `404`
  taken as gone; a fresh store's sync not due; a given-up ID an earlier
  build left `unknown` taken as settled; `unknown_request`'s head
  forgotten; a create dispatched while a sync is due; and the regenerated
  rows a create's lost answer, its `503` and a reorder at rest stand on.
- `make check-e2e` (host): the round trip with url.el and with curl
  (each slice's close-out in [progress.md](progress.md) has its count of
  checks), an edit merged into a Note archived meanwhile, edits held for the server's trash and sent by themselves once out of it, a refused save retried under a new request ID, a create cancelled before it left (M3a4), a Note trashed, untrashed and purged from the other device (M2d1), a file deleted here listed and restored (M2d2), an outage the client waits out (M2c2), a phase on the timer with no poll by hand (M2c3), four `techo restore`s among them (the first with a hold
  whose node read the proxy fails once, M1r4; the last polled first, M2a2),
  a `410` to a 48-character cursor (what this build does, not the
  guide's promise), and one known gap
  printed apart, never a pass ([restore-mark.md](restore-mark.md#what-m1r3-implements)).
- `make check-e2e-kills` (host): four trips, each killed after each of its
  commits, file writes and moves, and at each answer to an applied write
  before it is taken, with each transport, and finished ([store.md](store.md)):
  slice 0k's (137 points, M4b5); the local trash's (56, a held edit and its release among them, and a kill between a move's
  two names among them, and a restore of a file the other device edited
  meanwhile; 84 since M3e2, a re-key's intent, write, acknowledgement
  and new node's create and a keep-local among them); the merge trip's (67, a merge into an archived Note among them; 133 since
  2026-12-23); and the `tags` trip's (43, a folded tag, a line put back and a bulk rename, M4a2
  and M4a8). The merge trip's end works out
  the file's bytes and the server's title and body itself, and wants
  the revision and the feed's items to show no write went twice. Each
  of the person's saves leaves a marker, so a run that finishes the
  trip checks the line is still there and never types it again. From
  the proxy's log of the node's requests, kept across the kill: every
  applied write was conditional on a revision the client had been
  shown; no two applied writes carry the same body; after a `412`
  come a read, a lookup of each request given up, then a merged body;
  a write whose answer the kill took went again with its ID and was
  replayed. The bytes and the revision are the evidence that nothing
  was lost; the log shows the order.
- `make check-e2e-breakages` (host): forty-four deliberate breakages (the
  twenty-eight that were a shell mutant's change byte for byte were cut
  on 2026-12-20; some named below are among them), each
  of which the round trip fails: a wrong `If-Match`, no body in the
  replace, the cursor never moved, the remote edit written to another
  file, a `412` taken as applied, no request ID on the replace or on the
  create, the save during the node read not seen, a
  local edit judged against the server's raw value, the stored key
  ignored, Bearer not registered, url.el's headers left multibyte,
  curl reading `~/.curlrc`; no mark on a replace or on a create, no
  mark read, a new store that holds a mark it never read, a restore not learnt, a sync that never stalls, the
  stall's words lost, and a held Note's row for a `5xx` gone (M1r4); and
  three the kill sweep alone must fail (M1a): a request out kept at a
  restart, the cursor replaced at login, the cursor kept before its page's
  items; and nine the merge trip alone must fail, seven of them only at
  a kill: a merge's intent dropped, its apply acknowledged before the
  file is written, a merge recovered by taking the head, a write resent under a new request ID, the given-up requests
  forgotten at a restart, a settle's intent retired with its read, a
  request out taken as answered.
