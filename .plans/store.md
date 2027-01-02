# The store

Status: **proposed**. Slice M1a of [M1](milestones.md#m1a-the-store): SQLite
behind [techo-store.el](../techo-store.el)'s functions, so a restart, or a
crash, loses nothing the shell must remember. The rules are the local
boundary's ([local-boundary.md](local-boundary.md#l1-one-transaction-wrapper),
L1 and L2) and the floor's ([identity.md](identity.md#the-floor)).

## What is kept, and where

One SQLite file for each account: `DATA/scopes/ACCOUNT/store.db`, where `DATA`
is `techo-data-directory` and `ACCOUNT` is read from `DATA/account`
([identity.md](identity.md#scope)). The scope lock, `lock.db`, is beside it.
No store is open before the first login. A nil `techo-data-directory` keeps
the store in memory, for the unit specs only (M1b3b).

| Table | Rows |
|---|---|
| `meta` | `schema`, the schema's version (3); `sync`, the client's one sync record of the restore mark; `replay`, the replay owed: its end and its place (M3d5) |
| `edges` | M3d5: `(source, type, target)`, `present`, and `seq`, the feed item or read that last set it. A removal keeps its row |
| `heads` | M3d5: by node ID, the highest revision's head; `purged`, a tombstone; `read`, the seq of the last read of the node's whole links, which outranks every older item |
| `fields` | the server's fields, by name: the cursor and `:seq`, `:account`, `:key-id`, the enrolled files, `:task-files` (those of them that are Task files, M3c4), `:contact-files` (those of the Task files that are Contact files, M3d8), `:archive-files` (those that are only archive files) and `:archived-to` (by file, where Org archived its headings; both M3e7), `:arrivals` (nodes made elsewhere that wait: a Contact's entry carries `:kind "contact"`, M3d8b), `:trashed-above` (what was told of nodes under a trashed folder). A Task's record adds `:shape heading`, `:context` (the file's context it was last projected under) and the marks `:missing`, `:id-changed`, `:held-context`; in an archive file `:source`, the file it came from, and before that `:archiving` and `:archiving-from`, what Org's copy was made on (`:older` when an earlier copy's mark was kept), then `:old-copy`, from the heading found in the archive file until its text is judged, its review resolved, or its bytes seen to be F's own; `:linked` in it once its links are taken (M3e7) |
| `records` | each Note's record, by node ID: base, agreement, frozen request, request ID, given-up IDs, tag acknowledgment, the hold, what is owed. An edge of `:edges` may carry `:ack-seq` and `:acked`, the links view's stamp, dropped at a start again (M3d6). Since schema 3 two columns beside it: `rest`, 1 when the put said the record is surely at rest, and `file`, its file's truename |
| `files` | schema 3: by truename, the file's status as last taken, and the hash of its bytes |
| `images` | schema 3: `(id, hash)` of each agreed text, with the revision it was last agreed at; kept for ever (J8) |
| `left_out` | schema 3: the IDs of nodes left out on purpose (P8), never owed |

**A client that holds no mark has a sync due.** A new store has no sync
record and reads as `(:synced nil :left nil :suspect :unshown :sends 0
:round 1 :stalled nil)`: synced to none, a sync due with no mark shown to
bring it (`techo-store-fresh-sync`). So no create or write goes before the
sync's own read gives the first mark (restore-mark.md, rule 2). A stored
record that holds no mark and has no sync due is read as due too, a round
after its own (`techo-store-sync-due`).

A value is Lisp: printed with every print variable bound (no cut, floats in
full, newlines and control characters escaped) and read back with `read`,
never evaluated. A value with no read syntax (a buffer, a marker) is refused,
and so is a loop (a list or vector holding itself). Structure shared without
a loop reads back as equal copies.

**Not kept:** the key (it is in `auth-source`, and no byte of it is in the
file: a spec and `make check-e2e` read the file's bytes), the request on the
wire, the feed's page, the counter that hands out callback tokens, the logs.
A record does keep the tokens it last took (`:live`, `:in-flight`); a restart
clears `:in-flight`, and a new session's token is never taken for an old one,
since every send sets `:live` anew.

**An older store is upgraded in place,** in one transaction. From schema 1
(M3d5): the tables `edges` and `heads`, and the replay owed. From schema 2
(M5 G2): the two columns of `records` and the tables `files`, `images` and
`left_out`. A kill mid-way leaves the store at the schema it had, whole, and
the next open upgrades it. The records' own text is not touched.

**`rest` and `file` default to "look at it".** After the upgrade every record
is not at rest and its file is not known, till its next put. A put that does
not say is the same. So a record not judged is never skipped
(`techo-store-ids-not-at-rest`), and is found for any file
(`techo-store-ids-of-file`).

**Every put of the shell says both** (M5 slice G4): one function,
`techo-sync--put-record`, judges from the record alone whether it is surely at
rest, and names its file in one Unicode form, NFC. In the same commit it keeps
the images of the base it replaces and of its own, so a version once agreed is
known for ever; no pass reads them yet. An image that cannot be made is left
out and logged once, and the record is put all the same: that version, put
back later, would read as an edit.

**What reads the mark.** The passes of a poll and the pump read only what is
not at rest, and since M5 slice G5 so do the restart and the look for held
words as a session opens; a save reads its file's records too, at rest or not.
Right after the open, and at every tenth poll, a sweep asks the same predicates
of every record, in short pieces. A mark found wrong is taken off and logged,
and a record an older store left unmarked is marked. A record that fails is
logged once, and the sweep goes on to the next. So an edit wrongly marked at
rest waits until a sweep reaches it: ten polls at most, and the sweep's own
time.

**Not used yet:** `techo-store-owed-ids` works out the nodes owed: a live
head, no record, not left out. Nothing asks it, and no file's status or
left-out node is written.

**Another schema is refused, by name.** A file of a newer or unknown version,
or one holding a table the store did not make, beside ours or not, is refused
with its version and this one's. The check runs before WAL is set, so a
refused file is left as it was: its journal mode, and no log beside it.
SQLite's own tables (`sqlite_stat1`, which `ANALYZE` makes) are not judged.
Fields an earlier build stored that this one does not
read are kept and ignored: a record's `:covered`, `:bare` and `:reading`, the
server's `:fresh` and `:keeps`. A given-up ID an earlier build left
`:landed unknown` is asked again (the give-up rule). A record left in
`probing` takes
no step: a save or a resume stops it, visibly
([one-note.md](one-note.md#the-stops)); the file keeps the edit, and only
forgetting the file and enrolling it again moves it on. An upload record
whose base an earlier build kept with no mark is stopped at its next write,
nothing sent: no write goes without a mark.

## The floors

Before any database opens: Emacs 30.1, Emacs built with SQLite, and SQLite
3.39.3 (`sqlite-version`). Versions compare as versions: 3.4.0 is older than
3.39.3, and 3.100.0 newer. A refusal names the version found and the one
needed: "Techo needs SQLite 3.39.3 or newer; this Emacs has SQLite 3.31.0".
Below Emacs 29 there is no `sqlite.el`: `(require 'sqlite)` fails first, with
Emacs's own error, before this message.

## The rules

- **One wrapper**, `techo-store-transaction`. A transaction inside another
  signals and runs nothing. BEGIN's and COMMIT's results are checked: a failed
  BEGIN runs nothing, a failed COMMIT rolls back and signals.
- **One write path**, `techo-store--exec`. A read or a transaction statement
  through it signals.
- **Reads through a cursor**, `techo-store--rows`: a step that fails partway
  signals, where a list read returns the rows before it. It binds no value:
  SQLite keeps a pointer to a bound string, and Emacs moves the bytes when
  it collects garbage, so a lookup by ID could miss
  ([traps.md](traps.md)). A value is written into the SQL in hexadecimal,
  `techo-store--literal`.
- **Settings read back:** WAL, `synchronous=FULL`, a 100 ms busy wait. A store
  in memory has no WAL (SQLite keeps its journal in memory) and takes the
  other two.
- **SQLite only in those helpers.** A spec reads the package's Elisp form by
  form: `sqlite-select`, `sqlite-execute`, `sqlite-execute-batch`,
  `sqlite-transaction`, `sqlite-commit`, `sqlite-rollback`, `sqlite-pragma`
  and `with-sqlite-transaction` appear nowhere else, in any position.

## One transaction per event

Each event of the shell is one transaction (`techo-sync--event`): a save with
all its events, an answer with its step, a pump (each Note's turn on the wire
until one sends, M1a3), a resume, a forget.
Everything it changes commits together, or none of it: the Note's record, the
server's fields, the sync record.

- **A request goes on the wire after the commit** that records it as out
  (its request ID, `:in-flight`). An event that does not commit sends nothing,
  and leaves the wire free for the next.
- **No transaction is open across a send, a file write or a wait.** The
  worker's file write checks that none is open; so does login's wait.
- **A restore learned:** the sync's read that shows it, the sync record's
  change and every Note's hold commit together.
- **Outside an event**, a single write commits alone: the feed's, enrol's
  `:enrolled`, and the clearing of an ID conflict.

## The feed's commits

A kill anywhere in a page leaves, after a restart, every item applied once
in effect, and the stored cursor never ahead of an item not applied:

1. The page's answer: the sync record, judged by its mark, commits alone.
2. Each item to apply: the node read; then the write intent on the Note's
   record, in a commit of its own; then the worker's write of the file; then
   the record (base, agreement, hashes, the intent cleared) in a commit of
   its own, the write's acknowledgement.
3. After the last item: the cursor and the seq, together.

A kill before 3 leaves the old cursor: the next poll reads the page again,
and an item applied already is skipped, its base at the item's revision.

**A Note that cannot take its item** (M2a1a,
[one-note.md](one-note.md#the-stops)) commits on its record, before 3, in
place of step 2:

- **`:behind (:revision N :why WORDS [:tried M])`**: the highest revision
  known to wait and the words the person was told. `:tried` is the
  revision of a read that showed a cause only a read sees; no catch-up
  read goes while it is at or above `:revision`. Written only when it
  changes. Cleared, in the commit that moves the base, once the base
  reaches `:revision`.
- **`:gone WORDS`**: the node was deleted, or its read answered `404`.
  Lifted, in a commit of its own, when an item shows the node alive.
- **`:purged t`** (M2d1): set with `:gone`, or after it, only by an
  item with no node; cleared with `:gone`.
- **`:prechecked (:rule R :limit N :size M :hash H)`** (M3a1): a save
  held for one of the server's limits, with the hash of the bytes it
  was judged on. A record an earlier build kept has none.
- **`:trash (:from TRUENAME)`** (M2d1): the text is in its local
  trash file; `:file` is that file's truename.
- **`:unmoved (:direction D :from A :words W)`** (M2d1): a move the
  file system refused; tried again at a person's poll or a sign-in.
- **The intent `(:move trash|untrash :from A :to B)`** (M2d1): in a
  commit of its own, the lock checked, before the move; one commit
  acknowledges it, changing `:file`, `:trash` and the enrolment.
  Recovery reads the two names
  ([one-note.md](one-note.md#the-local-trash)).
- **The intent `(:before nil :after H :node N :mark M :restore t)`**
  (M2d2): a restore's, in a commit of its own, the lock checked,
  before the file is made; one commit acknowledges it as a feed
  write's. The missing list stores nothing. The restores asked are
  in memory, kept until their answer is taken
  ([one-note.md](one-note.md#the-missing-list)).

Each is a commit of its own with the scope's lock checked first, but a
`:behind` set while the pump picks the feed's next read, which is part
of the pump's event. So a kill loses nothing: the page is read again,
or the record says the Note is behind and the next poll tries it. A
node read the server did not answer commits nothing, the cursor
neither.

**Differs from the milestone's words**, "a page's decisions and its cursor in
one commit": one transaction across a page would be held across node reads
and file writes. Each item commits as it lands instead, and the cursor last.

**A kill between the intent and the acknowledgement** (M1c1) leaves the
intent, and so does a sync that fails after the rename. It is decided when
the store next opens and at each poll, before the page is asked, by the
file's bytes: those it held before, the write never happened and the intent
is retired; those the write meant, the file and its directory are synced,
then the write is acknowledged; anything else, the intent is dropped and the
file named. While an intent stands the Note is behind at its item, and the
feed goes on (M2a1a).

## Restart

A session opens the store at the first command, or the first read of a
record or a field, that needs it: the login, an enrol, a save of an enrolled
file. A store an earlier session left takes the restart first:

- Nothing is on the wire. Each Note whose request was out takes the event a
  lost answer gives it, through its table: `restart` (create) or `recover`
  (upload). That clears `:in-flight`; the request goes again, or is looked up.
  It counts against the Note's budget of 4 requests, as a timeout does: a
  Note in the middle of a restore's reads can stop saying its budget is spent,
  for the person to resume. A new Note whose fourth create was out stalls at
  the sign-in, "the create got no answer after 4 requests; resume to try
  again".
- **A stalled Note stays stalled**, its words in its record: nothing of it was
  out, so the restart takes nothing for it. A save says it is stopped; a
  resume sends again.
- **A waiting Note stays waiting** (M1a4, [one-note.md](one-note.md#waiting)):
  its wait is in its record, so the restart takes nothing for it, and the
  pump tries its event again once its facts change. A lost answer no row
  takes, at the restart, waits the same way.
- A wait for a backoff, a Note's or the sync's, is over: no timer of the
  earlier session runs.
- Saves of the enrolled files are taken again (the save hook).
- **A save cut by the kill** (the file written, its event not committed) is
  named, soon after the open and not in it (M5 slice G5): the sweep checks
  each file, in short pieces, and one not yet checked takes no write from the
  server. An enrolled file whose bytes are not those its record last took gets
  one line, "n.org changed since Techo last took it: a save may have been cut
  short when the last session ended.  Save it again to send it". It is not
  sent by itself: it looks the same as a change made outside Emacs. From M5
  slice B1 on it is: such changes go by themselves, 20 or fewer
  ([P18](milestones.md#the-owners-decisions-for-m5-2027-01-01),
  2027-01-01). A file whose record holds a write intent is not
  named: its recovery decides it. A file that is gone is left to the
  messages that already name it.
- **A blocked Note is named** (M1c2): a record holding `:blocked`, the
  reason the worker's write was refused, shows the feed's own words. The
  field is written in a commit of its own, only when it changes, the lock
  checked first; a poll that finds the cause gone drops it, and so does an
  acknowledgement. The open does not check afresh.
- **Write intents are decided, and leftover temporary files removed**
  (M1c1), after the steps above; the files since M5 slice G5 by the sweep, or
  as a file beside them is first checked: each regular file named
  `.techo-write-` and six letters or digits, beside an enrolled Note's file,
  the one a symbolic link names, goes. Since M5 A3 so do those in the Techo
  directory.
- Nothing is sent before the login. The login keeps a stored cursor: it does
  not read the feed's end again. A new store's login reads it, and then the
  sync, due since the store holds no mark, reads `GET /v1/changes/latest`
  once more for the first mark.
- **A stalled sync** of the restore mark is shown again at each sign-in, in
  the words `techo-sync-sync-stop` gives.
- The sync's own read, if it was out, goes again; its count goes up by one.

`techo-sync-reset` ends a session: it closes the store and opens nothing.

## Verification

- `make test`: 63 store ERT specifications
  ([techo-store-test.el](../test/techo-store-test.el)): the floors, the
  settings, the wrapper, the write path, the cursor, every kind of value a
  record holds, a sync record with no mark read as due, the schema, SQLite
  only in the helpers; then the shell on a
  fake server: one transaction per event and the send after it, an event that
  does not commit, the restore's one commit, a later session, a stalled sync
  shown at each sign-in, a new Note's creates lost offline stalled across a
  restart, a waiting Note still waiting in a later session till
  a step ends it (M1a4), a cut save named, every backoff ended at a restart,
  and **the round trip killed at each of its 16 commits**, right after and
  just before, each finished by a new session: the worker's write sits
  between two of them. It fails if no commit was covered, or one skipped.
  The upgrade is tested on `test/store-schema-2.sqlite`, a store the last
  build of schema 2 made (`4d621cb`), with an unsent edit and a replay half
  done in it: all of it is there afterwards, and a kill before the commit
  leaves schema 2.
- `make check-probes`: a child Emacs is killed with SIGKILL just before a
  commit and just after one; the reopened file has all of that transaction
  or none of it ([probe-store-kill.el](probe-store-kill.el)).
- `make check-e2e-kills` (host): against a real server at the pin, three
  trips killed with SIGKILL after each of their commits, file writes and
  moves, and at each answer to an applied write before the client takes
  it (28, 56 and 67 points), with url.el and with curl; a new Emacs on
  the same files finishes each ([one-note.md](one-note.md#verification)).
- [store-mutations.md](store-mutations.md): 80 mutants: 80 killed, 0 survived; 5 of them are for schema 3.
  `make check-e2e-breakages` adds fifteen the kill sweep must fail, nine of
  them the merge trip's.

## What is claimed about power loss

Only process kills are tested, never a power loss. With WAL and
`synchronous=FULL`, SQLite syncs the log before COMMIT returns. So on a
local disk that honours fsync, a committed step should survive a power loss,
and a step not committed leaves nothing. **Not claimed:** network and FUSE
file systems, where SQLite's locks are not to be trusted; a file a sync tool
copies; macOS, where nothing asks for `F_FULLFSYNC`.

## Bounds and not done

- **The scope:** the scope directory and its lock are M1b3b's. The tree's
  lock and `.techo-account` are in the shell since M5 A3
  ([identity.md](identity.md#the-tree-in-the-shell-m5-a3)).
- **The place:** identity.md puts the store under `(xdg-data-home)`, never
  `user-emacs-directory`, which is often a synced git repository. Done in
  M1b3b. A store an earlier build left under `user-emacs-directory` is not
  moved: nothing was released.
- **A busy store** (another program holding it past 100 ms) fails the event
  with an error. A save is never failed by it (M1b3b): the file stays pending
  and is taken again every 5 seconds. From a timer or an answer the error
  still escapes, as before.
- **A save before the store opens** in a session is not seen: the hook comes
  back with the store. `(techo-start)` in the init file opens it as Emacs
  starts (M5 slice G5). Without that, the next save sends it; the next session
  names the file only if the store opens after that save.
- **Size:** a record is printed and written whole at each put, and read whole
  at each get; an event does both several times. A Note of 0.56 MiB costs 14
  to 25 ms a put and 18 ms a read (container, tmpfs, 2026-12-07).
- **A multibyte string holding raw bytes** reads back unibyte. No record holds
  one: Note text is strict UTF-8, and JSON strings are Unicode.
- **Known, not done here:**
  - A forget shows its message and drops the save hook before its event
    commits: a failed commit leaves the file enrolled, its hook gone.
  - A quit (`C-g`) inside the transport's call, after the commit that records
    the request as out, leaves it out and the wire held until the session
    ends; one just after BEGIN is not handled either.
  - The restart has no guard per Note: an error in one Note's restart step
    fails the whole open, and the store is closed again.
- **The leftover sweep** takes any writer's file named `.techo-write-` and
  six letters or digits: a person's own of such a name too. In the Techo
  directory the lock keeps other Emacs on this machine out (M5 A3); beside a
  file enrolled outside it, another account's Emacs's may still go.
- **Not in this slice:** the shell's facts held to the models' traces (M1d).
