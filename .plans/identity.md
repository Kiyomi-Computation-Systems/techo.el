# Identity, credentials and ownership

Status: **accepted**. Slice 0f of [M0](m0.md): who this Emacs is to the
server, where its key lives, and which Emacs may sync. It closes the
[review's](reviews/2026-11-29/README.md) D8 and L13, and the lock question
the [production plan](production-worker-and-feed.md#ownership-and-module-contracts)
leaves open.

**The contract, and this build.** The server's guide, `docs/api.md` in the
Techo repository, is the only contract; it is cited by section ("Log in",
"Authenticate", "`GET /v1/account`", "`GET /v1/keys`", "`POST
/v1/keys/{id}/revoke`", "`POST /v1/keys/{id}/regenerate`", "A key's
fields", "Revoke or regenerate", "Errors"). Those sections are the same at
the pin, `4e3b902` (and at `99c8f03`, `913a884`, `4891289`, `99b1b40`, `d05caf1`, `3a37dba`, `da5e736`, `c2e63f0`, `aab486a`, `fc17c17`, `4b829a3`, `748a236` and `6c2d7a1` before it), as at `eec26de`, where this slice read them, but for
the error table's rows for request IDs and the restore mark and its
`If-None-Match` clause (reworded at `fc17c17`), which nothing
here uses, and the three sentences that answer this slice's
[questions](#questions-for-the-guide) (`76314ad`).
Where the guide is silent the client is built to be right whichever way
a server behaves; the gaps are in [Questions for the
guide](#questions-for-the-guide). What SQLite, Emacs and `auth-source` do
is what Emacs 30.2 and SQLite 3.39.3 do in the pinned container, shown by
the checks below.

The prototypes:

- [identity-machine.el](identity-machine.el): the identity machine, pure.
  `techo-id-step` takes a state and an event and returns the next state
  and its effects, as data. No event or state holds a secret.
- [identity-shell.el](identity-shell.el): the shell's small decisions.
  The account ID's form, the tree's marker, where the data directory may
  be, which trees overlap, the version floor, what a login's answer
  means, and the key in `auth-source`.
- [probe-owner-lock.el](probe-owner-lock.el): the scope lock with its
  session token and guard, the tree lock, the store with its read helper
  and recorded tree, and the save hook, checked against child Emacs
  processes that hold locks and are killed with SIGKILL.

## What it closes

| Gap | How |
|---|---|
| D8, authentication undesigned (Reported) | An explicit login command; the key in `auth-source` under its key ID, never shown in a debug line or kept in a cache; every failure the guide names has a message and a way out; a 401 signs out, keeps the work and drops the key for good; every key a login makes is kept, revoked with itself, or named to the user; a regenerate whose answer is lost is settled by the old secret ([credentials](#credentials)). Scope identity is the account ID; a tree is bound to one account and owned by one Emacs ([scope](#scope)). |
| L13, busy timeout 0 and a save hook's escaping error (Reproduced) | The store waits at most 100 ms; reads go through a cursor that reports every step; the save hook marks the file pending first, writes only while it holds the lock, and lets no signal out, not even a quit ([the store](#the-store)). |
| The lock question | Two locks: the scope's, with a session token checked by reading it back, and the tree's, so two data directories cannot sync one tree. Both are guarded against an open in their own Emacs, which would free them ([the owner locks](#the-owner-locks)). |

**Rule 1 of M0.** The review's evidence was rerun first, in the
container, from copies under the review's untracked `work/0f/`.
`exp-sql2.sh` printed `S3b concurrent-write=(sqlite-locked-error
"database is locked") after 0.000s` (the default busy timeout fails at
once), `S3 second-owner=(sqlite-error ...) after 0.00s` and `S3
after-SIGKILL=((13) (2))`: the lock refused a second process and was free
after the first was killed. `exp-hook.sh` printed `H3-hook-under-lock
(:save (sqlite-locked-error "database is locked") :file-written t
:user-hook-ran nil)`. D8 is an absence: the records named only "the
configured credential provider".

**The read-only review of this slice.** A first version of this slice
was reviewed adversarially (2026-12-02). Its twelve blind mutants, written
without reading the specifications, all survived the first version's 32
specifications and its probe. So did two mutants of this document's
columns. The review found four serious defects, each reproduced here
with its script before any fix:

- An open and close of the lock file in the owning Emacs frees the lock
  (`insert-file-contents`, `copy-file`, `find-file-noselect`): two owners.
- Two Emacs with two data directories could own one tree.
- A login's second answer was dropped, its key neither kept nor revoked.
- `auth-source-debug` printed the key.

It also found thirteen lesser defects. Every one has a rule below and a
check that fails without it. The blind set is in the mutation run, adapted
where the code moved ([verification](#executable-verification)).

## Scope

A **scope** is one account on this machine. Its key is the account's `id`
from `GET /v1/account` (decided in M0). Everything that must never mix
between accounts is keyed by it.

| What | Where | Keyed by |
|---|---|---|
| The store | `DATA/scopes/ACCOUNT/store.db` | account ID |
| The scope lock | `DATA/scopes/ACCOUNT/lock.db` | account ID |
| The tree lock | `.techo-lock` in the Techo directory: empty, never written | the directory |
| The data directory's account | `DATA/account`: the account ID and a newline (P14) | the directory |
| The tree's binding | `.techo-account` in the Techo directory: the same bytes | the directory |
| The key's secret | `auth-source`: host, port, user = the key ID | the server's host and port, the key |
| A 429's wait | `DATA/login-wait`: until when, per server address | the server's address |
| Key ID and its host, pending revokes, rotation record, the tree's truename, capture files, the last email | the store | account ID |

`DATA` is `techo-data-directory` ([location](#location)). The scope's
directory is made with mode 700. Nothing secret is in the store: a key ID
is not a key ("A key's fields").

**An account ID is checked before it is used.** It must have a UUID's
form, as the guide's `GET /v1/account` shows one
(`techo-shell-account-id-p`). Only such a string ever becomes part of a
path. A marker that arrived with a tree and holds anything else,
`../../../org/techo` for one, is `marker-invalid`, never a directory name.

**The tree is bound to one account.** The Techo directory (`techo/` under
`org-directory` by default, [org-format.md](org-format.md#local-files))
holds `.techo-account`. The owner writes it to a temporary file, syncs
it, then links it to its name, which fails if the name exists. A reader
never sees half a marker, and of two binders exactly one wins
(`bind-once`; the probe's `bind-race-has-one-winner`). The write takes no
Emacs file lock, so a stale `.#.techo-account` left by another host
cannot stop it (`techo-id-marker-binds-once`). Any file error is
`bind-failed`, with a way out. The marker travels with the tree, so a
login for another account is refused before anything is read or sent.

**Since 2027-01-01 the marker does not choose the scope**
([P14](milestones.md#the-owners-decisions-for-m5-2027-01-01)):
a data directory holds one account, named in
`DATA/account`, and the tree's `.techo-account` must agree with it. A second
account needs a second data directory and a second tree.

### The tree, as built (M5 A1)

`techo-tree.el`, 2027-01-01. The shell calls it since [A3](#the-tree-in-the-shell-m5-a3).

**The pair of directories** (`techo-tree-pair-refusal`), by true names: a
remote name is refused unseen; so is a data directory that is the tree or
inside it (`in-tree`), or that holds the tree (`holds-tree`).

**The marker is read strictly** (`techo-tree-read-marker`):

| At the marker's name | Read as |
|---|---|
| An account ID and one newline, 37 bytes, and no more | `(account ID)` |
| Nothing, and the tree is there | `no-marker` |
| Nothing, and no directory is at the tree's name, or a link to nothing | `no-tree` |
| A file with any other bytes: empty, torn, CRLF, more text | `(marker-invalid text)` |
| A directory, a device, a link to nothing | `(marker-invalid not-a-file)` |
| What cannot be read or looked for | `(marker-invalid (unreadable PROBLEM))` |

An invalid marker is never taken as none, and never written over.
`no-tree` is kept apart because the tree's volume may be away. By the
marker alone, a mount point left empty cannot be told from a new tree. The
store tells them apart: it records the tree bound (A3).

**The two accounts must agree** (P14, `techo-tree-judge-accounts`):

| `DATA/account` | The tree's marker | Answer |
|---|---|---|
| none | `no-marker` or `no-tree` | `first-login`: a login may bind both |
| none | names T | `login-as` T: a login may bind the data directory, if it answers for T |
| names D | `no-marker` | `bind-tree` D: the scope may open, the tree may be bound |
| names D | `no-tree` | `no-tree` D: ask before making one |
| names D | names D | `open` |
| names D | names T | refused, `other-account` |
| names no account | any | refused, `account-invalid` |
| none, or names D | invalid | refused, `marker-invalid` |

A refusal opens nothing, sends nothing and writes neither file.

### The tree in the shell (M5 A3)

Built 2027-01-01, in `techo-sync.el`. A session holds both locks.

**Before anything is sent or opened** (`techo-sync--tree-ready`): the pair of
directories, the two accounts, the network, a tree that is missing or holds
files, and whether the tree can be written.

**At an open** (`techo-sync--take-scope`, then `techo-sync--opened`):

1. The scope lock.
2. The store. A tree that is not the one it records is refused
   (`tree-conflict`). The one it records, empty and with no marker, is taken
   as not there: its disk may be away.
3. At a first login, the tree is made if it is not there.
4. The tree lock, then the hard-link trial.
5. The directory judged again: a sync tool may have brought a marker.
6. With `DATA/account` there, the marker, if there is none; then the tree is
   recorded in the store.
7. The restart and the recovery of the store.

A lock refused is tried three more times, 20 to 80 ms apart. A refusal lets
go of all that was taken. Both locks are checked at each event, and one lost
ends the session. Every end lets go of the store, the tree lock and the scope
lock, in that order (`techo-sync--let-go`).

**The questions** (`techo-sync--tree-ask`). Only a login a person runs, or
`techo-adopt`, asks. Any other open, `techo-start` too, says what to do and
opens nothing.

| Reason | Found | A yes |
|---|---|---|
| `tree-network` | the tree is on a network file system (P12) | kept |
| `no-tree` | not there, with an account here; or empty with no marker, though the store records it | not kept: the disk may be away again another day |
| `tree-files` | files, and no marker | kept until the marker is made; not kept with no account here yet |

"Files" are names that do not begin with a dot. An answer is kept in
`DATA/tree-answers`, by kind and the tree's true name. Every no is kept, and
then `techo-adopt` asks again, or a person's login when there is no account
here yet. A quit keeps nothing.

**An install from before A3** has an account and mostly no tree: `no-tree`. A
start opens nothing and keeps no save for sending, and says so, until a login
has asked and made the tree.

### The cases

They are the prototype's, corrected for P14 and built in A3 (2027-01-01).

- **First login, no scope yet.** No `DATA/account` and no marker:
  `no-scope`, no lock. Login
  gets a key, asks `GET /v1/account`, then takes that account's scope
  lock, opens its store, makes the tree if it is not there, takes its lock,
  writes `DATA/account`, then the marker, records the
  key ID for revoking, and stores the key, in that order. Before the scope
  lock is held only the data directory is made, before the login is sent
  ([location](#location)), and the scope's in it, and an answer about the
  tree kept. Nothing is put in the tree before its own lock is held. A tree
  that holds files is asked about before the password. When the marker
  cannot be made, `DATA/account` goes again. A refusal this late, a tree
  held by another Emacs or with no hard links for one, revokes the fresh key
  with itself.
- **The address changes, same account.** The marker and the store are the
  account's, so the scope, its cursor and its queue are kept. The stored
  key is for the old host and is never sent to the new one: it is
  dropped and left for the next key to revoke, and the user logs in at the
  new address (decision I6). The new key revokes the old one.
- **Same address, another account.** The tree's marker names account A.
  A login that answers for B is refused, its fresh key revoked with
  itself, and nothing of A's store is read or sent. B's key is never left
  for A's next key to revoke: it would be no key of A's. When `DATA/account`
  already names B, nothing is sent at all (`tree-account`). To use B, point
  `techo-directory` and `techo-data-directory` at other directories (P14).
- **Offline at start.** `DATA/account` names the account and the marker
  agrees, so the locks and the
  store open and local work goes on. The key is read from `auth-source`;
  nothing is sent but `GET /v1/account`, retried with back-off, until it
  answers with the scope's account (`verifying`).
- **The marker is unreadable or not an account ID** (empty, torn, a path,
  edited, a link to nothing). `marker-invalid`, and since A1 for one that
  cannot be read too, where the prototype's machine has `failed`: nothing opens until the user runs
  `techo-repair-marker`, which sets the file aside as
  `.techo-account.invalid-DATE-…`, and then logs in. It never moves a valid
  marker. A tree of files is then asked about, as any with no marker.
- **A second tree for the same account.** The store records its tree by
  truename. A tree that is not the recorded one is refused,
  `tree-conflict`, until the user runs `techo-adopt`, which records this
  tree instead (`second-tree-is-refused`). `techo-adopt` refuses while a
  record's file or an enrolled one is in the recorded tree, and names up to
  five: that tree's lock would not be held.
- **Overlapping trees** of two scopes on this machine are refused, by
  truename, either way round (`tree-overlap`, `techo-id-tree-overlap`).
  Under P14 a data directory has one scope, so this case is gone within
  one. Two data directories whose trees overlap but differ are judged by
  nothing: each tree has its own lock.

## Credentials

### Logging in

`techo-login` is a command; nothing logs in on its own, and a 401 never
starts a login (decided in M0). Since 2027-01-01 one thing signs in at
Emacs's start ([P24](milestones.md#the-owners-decisions-for-m5-2027-01-01),
built in M5 slice G5): `(techo-start)` in the person's init file. That line
is the person asking. It uses the stored key, never a password, and asks for
none; with no key it opens the store only, and says so. It waits for no
answer. Offline it does not try again by itself, unlike `verifying` below:
saves are kept, and the person runs `M-x techo-start`. A login or a logout
ends a start under way. Where a login would ask about the tree, a start opens
nothing, and no save is kept for sending
([the tree in the shell](#the-tree-in-the-shell-m5-a3)).

Before any request of a login, and before a password is asked for, the
[floors](#the-floor) are checked (M5 slice G5): an Emacs or SQLite too old to
keep a store sends nothing, so no key is made that could not be kept.

A login's steps, per the guide's "Log in":

1. Refuse locally when the client is off, another Emacs owns the scope or
   the tree, it is already signed in, or a 429's wait has not passed. The
   wait is read from `DATA/login-wait` at every start, so neither a
   restart nor `no-scope` forgets it. The tree is judged here too, and the
   person asked about it (M5 A3). With no scope yet, another Emacs that
   owns either lock is found only at step 6.
2. When the key would be written unencrypted (`auth-sources` starts with
   `~/.authinfo` by default), say which file and ask first (decision I14;
   `techo-shell-plaintext-target`).
3. Read the email (the last one is offered), the password with
   `read-passwd`, and a key name: `Emacs on HOST, DATE`, cut to 64
   characters. The guide's limits are checked first: a name of 1 to 64
   characters, a password of at most 1,024 bytes.
4. `POST /v1/login` with a fresh token. The body is built when it is sent;
   the password string is cleared after.
5. The answer means one thing (`techo-shell-login-outcome`). A `201` is a
   key. A `500`, a gateway's `502` or `504`, a timeout or no answer may
   have made a key: `lost`, not refused. Only a request that surely never
   reached the server made none: `not-sent`, for three: the transport's own
   refusal, a curl that did not start, and curl's own exit 5, 6 or 7 (the
   proxy or host not resolved, not connected; slice M4c2). Curl is given one
   URL and told neither to retry nor to follow, and reads no `~/.curlrc`. A
   curl killed by a signal is `lost`, whatever its number, and so is every
   failure of url.el's, which can send again by itself. Any other error is
   `lost`. No error's own text is shown: it may quote the password (slice
   M4b7).
6. With the key, ask `GET /v1/account`. With a scope, the account must be
   the scope's, or the fresh key is revoked with itself and the login
   refused. With none, the tree's marker must not name another; then take
   the scope lock, open the store, take the tree lock, write
   `DATA/account`, and bind the tree.
7. Record the key ID in the store for revoking, then store the key and read
   it back. A crash between the two leaves a pending revoke, not an
   orphan. Once stored, the key ID is the scope's key, and any key ID it
   replaces becomes pending.
8. Signed in: a new session, the pending key IDs revoked with the new key,
   the queue resumed.

**Every key a login makes is settled.** An answer carries its request's
token. The awaited answer is taken. Any other, a second answer, a late one
after `lost`, or one arriving after a disable, has its key revoked with
itself. While Techo is off, or when the key is for another address,
nothing is sent: off, the state names no host. The user is told the key's
name, its device and date, to revoke it by hand. A late refusal changes
nothing while a newer login waits (`techo-id-every-login-answer-is-settled`).

### Where the key lives

An `auth-source` entry: `:host` the server URL's host, `:port` its port
as a string (`"443"` or `"80"` when the URL has none), `:user` the key
ID, `:secret` the key. In `~/.authinfo.gpg`:

```
machine techo.example.com login 0193a5c0-8000-7000-8000-000000000001 port 443 password techo_…
```

The user is the key ID (`key-by-id`), because Emacs's netrc backend
cannot replace a secret. Asked to create an entry for a host, port and
user it already has, `auth-source-search :create t` returns the old
entry and saves nothing, and `auth-source-delete` deletes nothing
([trap](traps.md)). With one entry per key, a new key never meets an old
line (`techo-id-key-by-id`). A regenerated secret keeps its key ID, so it
is stored as `KEY-ID/2`, `KEY-ID/3`; the store records the exact user.

A save is believed only when a fresh search returns the same secret
(`key-read-back`, `techo-id-key-read-back`). That catches a declined save
prompt, a read-only file, a backend with no create (`auth-source-pass`),
and an old entry under the same user.

**A server under a base path** (decided 2026-12-24). `techo-sync-server`
may end in a path, `https://example.com/techo`, for a server a reverse
proxy serves there and strips the path from: each request's path goes
after it (`techo-sync-server-base`), and slashes at its end do not
change where requests go. A query, a fragment, a user name or password,
a character outside printable ASCII, a host or port of characters no
host or port holds, a path character RFC 3986 does not let a path hold
as it is, or a `.` or `..` segment is refused at login
(`techo-sync-server-problem`, beside I9). No redirect is followed, by
either transport, and curl never globs a URL: a followed redirect sends
the body again to any host it names. The entry above and
the login wait stay by host and port, not path, and nothing is
migrated: two Techo servers under two paths of one host and port share
their stored keys, so keep one Techo to a host and port. The key stays
bound to the URL as written (I6): a path or a slash added is a new
address, and the next login reads the key stored for that host and
port. The request log shows the path the server sees
(`techo-sync-request-path`); `make check-e2e E2E_PREFIX=/techo` runs the
round trip under one.

**Never logged** (`key-never-logged`). Every `auth-source` call that
carries the key binds four variables:

- `auth-source-debug` to nil: when on, the search's debug line prints its
  whole spec, the secret included ([trap](traps.md)).
- `auth-source-do-cache` to nil: when on, the password cache keeps the
  spec, secret included, as a key, for `auth-source-cache-expiry` (two
  hours by default).
- `debug-on-signal` to nil: a debugger would show the call's arguments.
- `create-lockfiles` to nil.

`auth-source-netrc-cache` keeps file contents obfuscated, and the netrc
saver keeps a hash, not the line; both were read in Emacs 30.2's
`auth-source.el`. With every debug option on, the key reaches no message
and no cache (`techo-id-key-never-logged`). The key and the password go
into no message, error, store row, request log or debug buffer. The
`Authorization` header is built when a request is sent; errors name a key
by its ID; the transport's own logging is 0k's.

### What can go wrong

| What happened | The guide | The user sees | The way out |
|---|---|---|---|
| Wrong email or password | `401` `invalid_credentials`, the same for both | "Wrong email or password." | Log in again. The client never retries: after a password reset, retries would spend the email's 5 tries |
| Too many tries | `429` `rate_limited`, `Retry-After` up to 900 seconds | "Too many login tries: wait, then log in again", with the time | No login is sent until the time passes, across restarts (`login-wait`) |
| The account has 100 keys | `409` `too_many_keys` | "The account has 100 keys: revoke one, then log in." | Revoke a key from a device that still works (`techo-sync-keys` lists and revokes; `last_used` counts writes only, so a reading device looks unused). With no working key, the operator's `techo user password` revokes all |
| The server is busy | `503` `unavailable`, `Retry-After: 5` | "The server is busy: log in again in a few seconds." | Log in again |
| A malformed request | `400`, `413`, `415` | "The server refused the login request." | The local checks make these a client bug |
| The server could not be reached (curl only) | none | that nothing was sent, and that the server could not be reached | Log in again |
| A `500`, `502`, `504`, a timeout, no answer | none promised | "No answer to the login: a key may have been made; it is revoked if it comes." | Log in again; a late answer's key is revoked with itself |
| No answer to `GET /v1/account` after a `201` | none | nothing yet | Asked again with back-off; the key is held in memory. Disabled meanwhile, the key is named to the user |
| A 401 on any other request | `401` `unauthorized` ("Authenticate") | "The server refused the key: log in again. Edits are kept." | Log in. The queue is kept, nothing is sent, the key is dropped from the store and from `auth-source` where the backend can, and revoked by the next key (`401-signs-out`) |
| A password reset | every key revoked (`techo user password`, "Log in") | the 401 above | The same: log in with the new password |
| `auth-source` cannot store the key | none | "The key could not be stored in auth-source." | The fresh key is revoked; fix `auth-sources` (a writable `~/.authinfo.gpg`), then log in (decision I5) |
| The stored key answers for another account | `GET /v1/account` | "That key or login is another account's; nothing was sent." | Log in as the scope's account. The stored key ID is the scope's (it was saved only after its account check), so it is left for the next key to revoke |

### Logout, and a key that is dead

`techo-logout` stops the queue, revokes the key with itself, forgets its
secret, and drops it from the store and from `auth-source`. A netrc file
cannot delete a line: the user is told the truth, "signed out; the key is
still in FILE until the next login revokes it", with the line to remove
(`techo-id-key-drop-is-truthful`). Offline, the revoke fails and the key
ID waits in the store for the next login's key ("Another key of your
account: yes"). The secret is dropped from memory at once either way, but
stays in a netrc file until the user removes the line (decision I4). The
scope and its queue stay.

A key that got a 401, at start or later, is dead for good. It is
forgotten, dropped and left for revoking, so no later start reads it
again (`techo-id-a-refused-key-is-never-sent-again`, decision I12).

### Rotating the key

`techo-sync-rotate-key` records the rotation in the store, then sends `POST
/v1/keys/{id}/regenerate` with the key itself. The answer's new secret is
stored as above. If the answer never arrives, the guide says the old
secret may be dead and the new one lost: "Try the old secret once." The
client asks `GET /v1/account` with the old secret:

- `200`, the scope's account: the regenerate did not land. Signed in, as
  before. A copy still on its way could land later; that is a 401 then,
  and a login.
- `401`: the old secret is dead. Either the regenerate landed and its new
  secret is lost, or the key was revoked meanwhile. Signed out; the key ID
  is pending, revoked by the next login's key ("revoke it from another
  key"), right in both cases.
- No answer: asked again later.

A crash mid-rotation leaves the record. The next start's account check is
the same try, and the record is cleared once the key works or is dropped
(`techo-id-rotation-record-is-cleared`). A 401 on another request while
rotating is expected, not acted on (decision I7).

### After a login: the account check

Before anything queued is sent, the account that answers `GET
/v1/account` with the key in hand must be the scope's
(`account-before-send`). It is asked once per session, after every login,
and after a lost regenerate. Every request names the host it goes to, and
that is always the configured host; nothing is sent on the way into or
out of `disabled` (`techo-id-requests-go-to-the-key-host`).

## The owner locks

One Emacs syncs a scope and its tree: the one holding both locks. The
scope lock keeps one worker per store; the tree lock keeps one per tree,
whatever the data directory. Two Emacs with different `XDG_DATA_HOME`,
a Flatpak's and a shell's, have two scope locks but one tree
(`one-owner-per-tree`, decision I13). The order is scope, then tree;
failing the tree frees the scope.

**The scope lock's open sequence** (`lock-sequence`), every statement
through `sqlite-execute`:

```
mkdir DATA/scopes/ACCOUNT, mode 700
create lock.db if absent (exclusive create, no Emacs file lock)
read lock.db's device and inode
sqlite-open lock.db
PRAGMA busy_timeout=0                read back: 0
PRAGMA locking_mode=EXCLUSIVE        read back: exclusive
BEGIN EXCLUSIVE                      busy: close the connection; refused
CREATE TABLE IF NOT EXISTS owner (token, pid, host, since)
DELETE FROM owner
INSERT INTO owner VALUES (this session's random token, pid, host, now)
COMMIT                               the lock stays: EXCLUSIVE mode never gives it back
read lock.db's device and inode again: different means let go and try again
guard lock.db's names in this Emacs
```

The tree lock is the same but writes nothing. `.techo-lock` is created
empty, the journal is kept in memory, and the lock is taken by `BEGIN
EXCLUSIVE` and kept through a `ROLLBACK`. The file stays 0 bytes with its
time unchanged, so a sync tool has nothing to copy
(`tree-lock-writes-nothing`). A `COMMIT` would write a 4,096-byte header
([trap](traps.md)).

**The tree lock's statements, as built** (M5 A1,
`techo-store-lock-acquire-unwritten`):

```
create .techo-lock if absent, and read its device and inode
sqlite-open .techo-lock
PRAGMA busy_timeout=0
PRAGMA journal_mode=MEMORY           before EXCLUSIVE mode: it reads the file
PRAGMA locking_mode=EXCLUSIVE
BEGIN EXCLUSIVE                      busy: close the connection; refused
ROLLBACK                             the lock stays, and nothing is written
read the device and inode again; guard the names
```

The prototype set `journal_mode` after EXCLUSIVE mode. The SHARED lock of
that read then stayed, and held off every other Emacs before this one had
the lock ([trap](traps.md#setting-journal_mode-in-exclusive-mode-keeps-a-shared-lock)).
Two takes in one instant can still both be refused (3 of 15 pairs started
together), here and for the scope's lock. Neither then holds anything, so
the caller tries again after a short random wait.

- **`BEGIN EXCLUSIVE` comes first.** In EXCLUSIVE mode a read takes a
  SHARED lock and keeps it; another process holding one blocks the lock
  though it owns nothing (`reader-first-blocks-the-lock`).
  `sqlite-select "BEGIN EXCLUSIVE"` begins nothing and signals nothing
  ([trap](traps.md)), hence `sqlite-execute`.
- **Busy means refused, other errors are errors.** A busy refusal is
  `sqlite-locked-error`, or `sqlite-error` with SQLite's code 5 or 6, or
  with the bare message a cursor gives. A lock file that is no database
  is an error, not a refusal (`corrupt-lock-file-is-an-error-not-a-refusal`).
- **The refusal is immediate** (busy timeout 0) and leaves nothing held
  (`refused-attempt-holds-nothing`).
- **A second acquire in the owning Emacs is refused**, and a second
  connection opened and closed there does not free the lock
  (`same-process-second-connection-refused`).
- **A file replaced while it is locked is not owned.** The device and inode
  are read before the open and again after the lock; a difference means
  let go and try again, so the identity checked later is the file
  actually locked (`file-replaced-while-opening-is-not-owned`).

**What holds them:** the connections, kept in variables from enable until
disable or exit, never left to the garbage collector. Closing is the only
release; SIGKILL frees both (`second-owner-refused-then-freed-by-sigkill`).

**An open in the owning Emacs frees the lock.** On Unix a lock belongs to
the process, and closing any descriptor of the file, in that process,
frees it. Visiting `lock.db`, copying it for a backup or inserting it into
a buffer, all in the owning Emacs, made two owners ([trap](traps.md)).
Two defences:

1. **The guard** (`lock-guard`). While it holds them, this Emacs puts a
   file-name handler on each lock file's name and truename. The handler
   refuses every operation that opens, replaces or removes it:
   `insert-file-contents`, `write-region`, `copy-file`, `rename-file`,
   `delete-file`, `add-name-to-file`, `make-symbolic-link`,
   `file-local-copy`, `set-visited-file-modtime`. Others pass. Its error is
   not a `file-error`: `find-file-noselect` takes a `file-error` from
   `insert-file-contents` as an unreadable file and goes on
   (`stray-open-is-refused`).
2. **The token** (`lock-token`). The scope lock's owner row carries this
   session's random token. `techo-own-held-p` checks the file's device and
   inode, then drops SQLite's page cache (`PRAGMA shrink_memory`) and reads
   the token through the held connection. A second owner overwrites it, so
   the first sees a stranger's token and stops. Without the cache drop,
   EXCLUSIVE mode serves the stale page and the check says held
   ([trap](traps.md); `stray-close-is-noticed`).

**What remains:**

- A path the handler never sees: `call-process` with the lock file as its
  INFILE (the handler is asked only to expand the name), or a name through
  another symlink. The scope lock's token catches it at the next check
  (`call-process-infile-is-noticed`). Until that check, two owners can
  write; the check runs before each worker turn and each store write.
- The tree lock has no token: writing one would make a synced file change
  each session. A stray open of `.techo-lock` that the guard does not see
  is noticed by nobody. The scope lock still stops a second worker on the
  same data directory. Since A1 the lock is taken by the tree's name as
  given, so a tree reached through a link is guarded by that name and by
  its true one. `techo-tree-lock-held-p` is nil once the lock is released
  or closed, or its file replaced.
- Another process reading the file (`cat`, a backup tool, `sqlite3`)
  frees nothing: its descriptors are its own
  (`another-process-reading-keeps-the-lock`).

**A replaced lock file is noticed** (`lock-file-replaced`). Deleting
`lock.db`, or the scope's directory, from outside, lets a second process
create a new one and own that. The owner's device-and-inode check fails
and it stops (`lock-file-replaced-is-noticed`). Nothing in the client
deletes a lock file, and the guard refuses it in the owning Emacs
(`lock-never-deleted`).

**The second Emacs** (`non-owner-inert`). Its enable ends in `not-owner`:
no store opened, no key read, nothing sent but the revoke of a stray login
answer.

- Its saves are plain Emacs saves. The save hook reads one variable and
  returns: no SQLite call (`non-owner-save-touches-nothing`).
- Nothing is recorded. The owner sees those edits as files changed outside
  it; telling them apart is 0i's change detection (L8).
- It tries the locks again every 60 seconds and on `techo-retry`. A start
  by the timer reads no key, so it never prompts for an `auth-source`
  passphrase: it says this Emacs syncs now, and the next `techo-retry` or
  login reads the key (decision I2).
- **No takeover.** A live owner's lock cannot be taken: the only ways are
  to delete the file, which makes two owners, or to ask the owner to let
  go, which needs a channel between Emacs processes. The message says to
  disable Techo in the other Emacs or quit it (decision I3).

## The store

### Location

`techo-data-directory`, by default `techo` under `(xdg-data-home)`:
`~/.local/share/techo/`. Per machine, never synced.

- **Data, not state.** The store holds what the server does not: unsent
  edits' frozen requests, merge bases, the cursor (decision I11).
- **Not `user-emacs-directory`:** it is often a git repository synced
  between machines.
- **Refused** (`data-dir-placement`, `techo-shell-data-dir-refusal`), by
  truename, `..` and trailing slashes resolved:
  - inside the Techo directory, or holding it;
  - remote (`file-remote-p`);
  - under a directory holding what a sync tool puts in a folder it syncs:
    `.stfolder`, a directory or a file (Syncthing); `.dropbox`, of any
    kind, or `.dropbox.cache`, a directory (Dropbox). One thing is no
    ground: the **directory** `.dropbox` directly in the home directory,
    Dropbox's own settings (slice M4b7);
  - in a folder that `~/.dropbox/info.json` names, each account's `path`,
    by truename, and its `root_path` if it has one. Dropbox's page shows
    `path`, `host`, `is_team` and `subscription_type`; `root_path` is a
    belief, harmless if absent. A file that is missing, unreadable or of
    another form refuses nothing (slice M4b7);
  - under `Library/CloudStorage/` or `Library/Mobile Documents/`, macOS's
    own places for synced folders, by the path alone (slice M4b7);
  - on a network file system, where SQLite's locks are not to be trusted
    (P12, M5 A3).

  This is believed, not verified against the tools. Dropbox's help pages
  speak of a `.dropbox` file in the Dropbox folder, and also say that
  information `is saved in folders named ".dropbox" in the main Dropbox
  folder, or in a parent shared folder`, so a directory counts; they give
  `info.json` as the way to find its folders. The message names what was
  found. The prototype still counts either marker by its name alone; the
  client is `techo-sync-data-dir-ground`.
- **Made when missing** (slice M4b7): a login with no scope yet makes the
  data directory, with its parents, mode 700, before it asks for or sends
  anything. If it cannot be made, is no directory or cannot be written,
  nothing is sent, and the user is told the directory and why. Not
  detected: a writable data directory with an unwritable `scopes/` inside
  still makes a key and then revokes it (I5).
- **Not grounds:** `org-directory` and a capture file's directory. Org's
  default capture file is `~/.notes` and an `org-directory` of `~` is
  common; either would refuse the default data directory.
- **Not detected:** other sync tools (Nextcloud, rclone mounts; OneDrive,
  iCloud and Google Drive outside macOS's two places above); a Dropbox
  folder with no marker, outside `Library/CloudStorage/`, when `info.json`
  is missing, or a Dropbox folder that is the home directory itself, its
  only marker the directory `~/.dropbox`; a Syncthing folder whose
  `markerName` was changed; a network file system of a type Techo does not
  know (it is used, and the person told once); and a backup that restores an old store. The user is told to keep the
  directory local and unsynced.

### Busy timeout

The lock databases: 0, refuse at once. The store: **100 ms**
(`busy-bounded`).

- The owner is the store's only writer, so busy means another program:
  a `sqlite3` shell, a backup. It will not finish within any wait the
  editor can afford.
- The wait blocks Emacs: a timer due in 20 ms ran only after a 100 ms wait
  ended (`busy-timeout-is-bounded`). Whether `C-g` interrupts it is not
  verified (batch has no keyboard).
- SQLite's default is 0, which fails at once: L13.
- Every pragma is set and read back (`pragma-read-back`): a malformed value
  is no error to SQLite, it becomes 0 ([trap](traps.md)).

### Reads that report every step

Emacs 30 gives three ways to read, and only one reports a step that fails
(`reads-signal`):

- `sqlite-select`, as a list, returns no rows and no error when a step
  finds the database busy.
- `sqlite-execute` signals on a busy first step. A later step that fails
  ends its loop quietly: it returns the rows read so far. On a store with
  a broken page it returned 192 of 200 rows, no error. For a query with
  no rows it returns the last change count ([traps](traps.md)).
- A cursor, `sqlite-select` with `set` then `sqlite-next`, signals on any
  failing step, busy or broken, and returns nil for no rows.

The store reads through a cursor (`techo-own-rows`;
`busy-reads-signal-only-through-the-helper`,
`broken-page-signals-through-the-helper`). The cursor gives a busy step as
`sqlite-error` with a bare message, which the busy test reads too.

### When the timeout expires

- **The save hook never fails a save** (`save-never-fails`). It marks the
  file pending in memory before any SQLite call. It writes the store only
  if `techo-own-held-p` says the locks still hold, so a writer that lost
  its lock writes nothing (`a-lost-lock-writes-nothing`). The bounded
  write runs with `inhibit-quit`, and a handler for every condition keeps
  any signal in the hook, a quit included. A `C-g` pressed meanwhile is
  absorbed (`a-quit-never-leaves-the-save-hook`). On success the file
  leaves the pending list. Uncaught, an error reaches `save-buffer` and the
  user's later hooks never run; the probe shows both
  (`busy-store-never-fails-a-save`).
- **Pending files are retried** by a timer. One that fails again stays
  pending. Emacs killed before the retry: the start's scan indexes the
  file, as for any crash between a save and its index ([production
  plan](production-worker-and-feed.md#durable-state-and-transaction-boundaries)).
- **A worker unit fails whole** (one statement, or a transaction rolled
  back) and runs again next turn. The transaction wrapper is 0i's (L1).

### Journal modes

The store: WAL, NORMAL locking, `synchronous=FULL`, read back. A reader is
never blocked by the writer (`wal-store-reads-past-a-writer`), so a
`sqlite3` shell can look while Emacs runs.

The lock databases: the rollback journal, EXCLUSIVE locking (the tree's
journal in memory). In WAL with EXCLUSIVE locking the first read already
takes an exclusive lock, and no shared-memory file is made
(`wal-read-takes-the-exclusive-lock`). Either mode would hold the lock,
since the sequence takes it with its first statement.

`sqlite-pragma` returns `t`, not the value, so pragmas go through
`sqlite-execute`, which returns a pragma's rows. The locks and the store
are separate connections to separate files, so the store can be closed,
migrated and reopened while the locks are held.

## The floor

| Needs | Floor | Why | Verified |
|---|---|---|---|
| SQLite | 3.39.3 | Decided 2026-11-29 ([production plan](production-worker-and-feed.md#ownership-and-module-contracts)): what the container's Emacs links; Emacs has no runtime choice. EXCLUSIVE locking, WAL, `busy_timeout` and the cursor API all run on it here | Run, 3.39.3 |
| Emacs | **30.1** | Native JSON is always there from 30.1: NEWS, "Native JSON support is now always available; libjansson is no longer used". Before it, `json-available-p` could be nil: JSON needed a build with libjansson, and every answer is JSON. The Org contract is held to the Org that 30.2 bundles, 9.7.11 | Run on 30.2 in the container, and on 30.1 by CI since M1d5 (specs and lint; decision I10) |
| Built-in SQLite | Emacs 29.1 | NEWS.29: "Emacs can be built with built-in support for accessing SQLite databases"; `sqlite-available-p` says whether it was | Below the floor |
| `with-sqlite-transaction` rolls back on error | Emacs 29.2 | NEWS.29, "Incompatible Lisp Changes in Emacs 29.2" | Below the floor |
| Org | 9.7 | The parser the Org contract reads | 9.7.11 run; what 30.1 bundles is not verified |

The startup check refuses, naming both versions
(`techo-shell-floor-refusal`, `techo-id-version-floor`).

## The identity machine

The supervisor for identity. The worker's states (backoff, deferred files,
reviews) live inside `signed-in`, as the production plan has them.

The phase table below is checked by `techo-id-doc-phase-table-matches`.
For each phase, "Sends" lists every request any transition out of it
makes, and "Lock" says whether every world in it holds the locks.

| Phase | What it is | Sends | Lock |
|---|---|---|---|
| `disabled` | Off | nothing | no |
| `starting` | Reading the marker, taking the locks, opening the store, reading the key | `get-account` (a key found), `revoke` (a stray login answer) | either |
| `no-scope` | The tree is bound to no account | `post-login`, `revoke` | no |
| `marker-invalid` | The marker is not an account ID; waits for `techo-repair-marker` | `revoke` | no |
| `failed` | Reading the marker, taking a lock, opening the store or binding failed; waits for `techo-retry` | `revoke` | no |
| `not-owner` | Another process holds the scope's lock or the tree's; saves are plain | `revoke` | no |
| `tree-conflict` | The account syncs another tree on this machine; waits for `techo-adopt` | `revoke` | no |
| `signed-out` | No usable key; saves are recorded, the queue kept | `post-login`, `revoke` | yes |
| `verifying` | A key, its account not yet confirmed this session | `get-account`, `revoke` (logout), `revoke-pending`, `dispatch` | yes |
| `signed-in` | The scope's account, confirmed: the queue runs | `revoke`, `send-regenerate` | yes |
| `logging-in` | A login is out, then its account check, locks, store, binding and key store | `get-account`, `revoke`, `revoke-pending`, `dispatch` | either |
| `rotating` | A regenerate is out, or its lost answer is being settled | `get-account`, `revoke`, `revoke-pending`, `dispatch` | yes |

Events: the commands `enable`, `disable`, `retry`, `login`, `logout`,
`rotate`, `repair` (`techo-repair-marker`) and `adopt` (`techo-adopt`);
the timers `tick` and `wait-over`; a lost lock, `lock-lost`; and results
the shell feeds back: `marker-none`, `marker`, `marker-invalid`,
`marker-failed`, `lock-acquired`, `lock-refused`, `lock-failed`,
`store-opened`, `store-other-tree`, `store-failed`, `key-found`,
`key-missing`, `key-failed`, `login-ok`, `login-refused` (with the code:
`credentials`, `key-cap`, `rate-limited`, `unavailable`, `invalid`, or
`lost`), `account`, `account-401`, `account-lost`, `bound`,
`bind-refused`, `bind-failed`, `key-saved`, `key-save-failed`, `http-401`,
`regenerate-ok`, `regenerate-401`, `regenerate-refused`,
`regenerate-lost`, `revoke-failed`.

The transition table is checked by `techo-id-doc-table-matches`. For every
row and every reachable world of its phase, the next phase is in "Next",
and the effects named in "What happens" are exactly those the machine
emits. A result arrives only for a request the machine made, as the
shell's request tokens fence the rest. Login answers and revokes are never
fenced. "The same" means the phase does not change.

| In | Event | What happens | Next |
|---|---|---|---|
| `disabled` | `enable` | A new session (`new-session`); read the tree's marker (`read-marker`); a 429's wait recorded for this server goes on, with its timer (`retry-later`) | `starting` |
| `disabled` | `retry`, `login`, `logout`, `rotate`, `repair`, `adopt` | Say Techo is off (`tell`) | the same |
| `disabled` | `login-ok` | A late login answer: nothing is sent while off; name the key to the user (`tell`) | the same |
| `disabled`, `no-scope`, `marker-invalid`, `failed`, `not-owner`, `tree-conflict` | `revoke-failed` | Without the lock: name the key the user should revoke (`tell`) | the same |
| `starting`, `signed-out`, `verifying`, `signed-in`, `logging-in`, `rotating` | `revoke-failed` | This scope's key, the lock held: leave it for the next key (`record-pending`); otherwise name it to the user (`tell`) | the same |
| `starting`, `no-scope`, `marker-invalid`, `failed`, `not-owner`, `tree-conflict`, `signed-out`, `verifying`, `signed-in`, `rotating` | `login-ok` | A login answer no step awaits: revoke its key with itself (`revoke`); a key from another address is named to the user instead | the same |
| `starting`, `no-scope`, `marker-invalid`, `failed`, `not-owner`, `tree-conflict`, `signed-out`, `verifying` | `wait-over` | The 429's wait ends: a login may be sent again | the same |
| `no-scope`, `marker-invalid`, `failed`, `not-owner`, `tree-conflict` | `disable` | A new session fences old answers (`new-session`) | `disabled` |
| `starting`, `signed-out` | `disable` | A new session (`new-session`); free the locks (`release-lock`) | `disabled` |
| `verifying`, `rotating` | `disable` | Forget the key's secret (`forget-key`); a new session (`new-session`); free the locks (`release-lock`) | `disabled` |
| `signed-in` | `disable` | Stop the queue (`stop-dispatch`); forget the key (`forget-key`); a new session (`new-session`); free the locks (`release-lock`) | `disabled` |
| `logging-in` | `disable` | A new session (`new-session`); a fresh key this scope knows is left for revoking (`record-pending`), any other named to the user (`tell`); free the locks (`release-lock`). Nothing is sent | `disabled` |
| `starting`, `signed-out`, `logging-in` | `lock-lost` | A new session (`new-session`); close the locks (`release-lock`); say Techo stopped (`tell`); write nothing more | `disabled` |
| `verifying`, `rotating` | `lock-lost` | The same, forgetting the key (`forget-key`, `new-session`, `release-lock`, `tell`) | `disabled` |
| `signed-in` | `lock-lost` | Stop the queue (`stop-dispatch`), then as above (`forget-key`, `new-session`, `release-lock`, `tell`) | `disabled` |
| `starting` | `retry` | Say another step is under way (`tell`) | the same |
| `starting`, `failed`, `not-owner`, `logging-in`, `rotating` | `login`, `logout`, `rotate`, `repair`, `adopt` | Say why not now (`tell`) | the same |
| `starting` | `marker-none` | No binding: say so (`tell`) | `no-scope` |
| `starting` | `marker` | The marker's account is the scope; take its lock and the tree's (`acquire-lock`) | the same |
| `starting` | `marker-invalid` | The marker is not an account ID: say so (`tell`) | `marker-invalid` |
| `starting` | `marker-failed` | The marker could not be read: say so (`tell`) | `failed` |
| `starting` | `lock-acquired` | Open the store, adopting this tree if asked (`open-store`) | the same |
| `starting` | `lock-refused` | Another process holds the scope or the tree: say so (`tell`); try again in 60 s (`retry-later`) | `not-owner` |
| `starting` | `lock-failed` | Not busy, an error: say so (`tell`) | `failed` |
| `starting` | `store-opened` | Read the key (`read-key`); after a timer's start, read nothing yet and say this Emacs syncs now (`tell`) | `signed-out`, or the same |
| `starting` | `store-other-tree` | The account syncs another tree here: free the locks (`release-lock`); say so (`tell`) | `tree-conflict` |
| `starting` | `store-failed` | Free the locks (`release-lock`); say so (`tell`) | `failed` |
| `starting` | `key-found` | For this host: ask the account (`get-account`). For another: never send it; drop it (`drop-key`) with its rotation record (`clear-rotation`), leave it for the next key to revoke (`record-pending`), say log in (`tell`) | `verifying`, `signed-out` |
| `starting` | `key-missing`, `key-failed` | Say signed out, or that the key could not be read (`tell`) | `signed-out` |
| `no-scope`, `marker-invalid`, `failed`, `not-owner`, `tree-conflict` | `retry` | Start again: read the marker (`read-marker`) | `starting` |
| `no-scope`, `signed-out` | `login` | Waiting after a 429: say so (`tell`). Otherwise send the login with a fresh token (`post-login`) | `logging-in`, or the same |
| `no-scope`, `signed-out` | `logout`, `rotate`, `repair`, `adopt` | Say there is nothing to do (`tell`) | the same |
| `marker-invalid` | `repair` | Set the marker aside (`set-marker-aside`); start again (`read-marker`) | `starting` |
| `marker-invalid` | `login`, `logout`, `rotate`, `adopt` | Say the marker needs repair (`tell`) | the same |
| `not-owner` | `tick` | The timer: start again quietly, to read no key (`read-marker`) | `starting` |
| `tree-conflict` | `adopt` | Start again, to adopt this tree (`read-marker`) | `starting` |
| `tree-conflict` | `login`, `logout`, `rotate`, `repair` | Say the account syncs another tree (`tell`) | the same |
| `signed-out` | `retry` | Read the key again (`read-key`) | `starting` |
| `verifying`, `rotating` | `account` | The scope's account: clear a crash's rotation record (`clear-rotation`), a new session (`new-session`), revoke pending keys (`revoke-pending`), resume the queue (`dispatch`), say so (`tell`). Another: the key is dead here (`forget-key`, `drop-key`, `record-pending`); send nothing | `signed-in`, `signed-out` |
| `verifying`, `rotating` | `account-401` | The key is dead: forget (`forget-key`) and drop it (`drop-key`) with its rotation record (`clear-rotation`); leave it for revoking (`record-pending`); say log in (`tell`) | `signed-out` |
| `verifying`, `logging-in`, `rotating` | `account-lost` | Ask again later (`retry-later`) | the same |
| `verifying`, `logging-in`, `rotating` | `tick` | Ask the account again (`get-account`) | the same |
| `verifying` | `retry` | Ask the account again now (`get-account`) | the same |
| `verifying` | `login`, `rotate`, `repair`, `adopt` | Say another step is under way (`tell`) | the same |
| `verifying` | `logout` | Revoke the key with itself (`revoke`); forget and drop it (`forget-key`, `drop-key`, `clear-rotation`); say so (`tell`) | `signed-out` |
| `signed-in` | `logout` | Stop the queue (`stop-dispatch`), then as from verifying (`revoke`, `forget-key`, `drop-key`, `clear-rotation`, `tell`) | `signed-out` |
| `signed-in` | `http-401` | Stop the queue (`stop-dispatch`); the key is dead (`forget-key`, `drop-key`, `clear-rotation`, `record-pending`); say log in (`tell`). The queue is kept | `signed-out` |
| `signed-in` | `rotate` | Stop the queue (`stop-dispatch`); record the rotation (`record-rotation`); send the regenerate (`send-regenerate`) | `rotating` |
| `signed-in` | `login`, `retry`, `repair`, `adopt` | Say already signed in (`tell`) | the same |
| `logging-in`, `rotating` | `retry` | Waiting for an account answer: ask now (`get-account`); otherwise say busy (`tell`) | the same |
| `logging-in` | `login-ok` | The awaited answer: hold the fresh key, ask its account (`get-account`). Any other: revoke that key with itself (`revoke`) | the same |
| `logging-in` | `login-refused` | The awaited answer: back where the login began, saying why (`tell`); a 429 records its wait (`record-wait`) and sets its timer (`retry-later`) | `no-scope`, `signed-out`, or the same |
| `logging-in` | `account` | No scope yet: take that account's locks (`acquire-lock`). The scope's account: leave the key for revoking (`record-pending`), then store it (`save-key`). Another: revoke the fresh key (`revoke`); say so (`tell`) | `signed-out`, or the same |
| `logging-in` | `account-401` | The fresh key is refused: forget it (`forget-key`); go back, saying so (`tell`) | `no-scope`, `signed-out` |
| `logging-in` | `lock-acquired` | Open the account's store (`open-store`) | the same |
| `logging-in` | `lock-refused` | Revoke the fresh key (`revoke`); say another Emacs syncs this account or tree (`tell`) | `no-scope` |
| `logging-in` | `lock-failed` | Revoke the fresh key (`revoke`); say so (`tell`) | `failed` |
| `logging-in` | `store-opened` | Bind the tree (`bind-tree`) | the same |
| `logging-in` | `store-other-tree` | The account syncs another tree here: leave the key for revoking (`record-pending`); free the locks (`release-lock`); say so (`tell`) | `no-scope` |
| `logging-in` | `store-failed` | Free the locks (`release-lock`); revoke the key (`revoke`); say so (`tell`) | `failed` |
| `logging-in` | `bound` | Leave the key for revoking (`record-pending`), then store it (`save-key`) | the same |
| `logging-in` | `bind-refused` | The tree took another account: leave the key for revoking (`record-pending`); free the locks (`release-lock`); say so (`tell`); start again (`read-marker`) | `starting` |
| `logging-in` | `bind-failed` | Leave the key for revoking (`record-pending`); free the locks (`release-lock`); say so (`tell`) | `failed` |
| `logging-in`, `rotating` | `key-saved` | Signed in: clear a rotation record (`clear-rotation`), a new session (`new-session`), revoke pending keys (`revoke-pending`), resume (`dispatch`), say so (`tell`) | `signed-in` |
| `logging-in` | `key-save-failed` | Revoke the fresh key (`revoke`); say it could not be stored (`tell`) | `signed-out` |
| `rotating` | `regenerate-ok` | Store the new secret (`save-key`) | the same |
| `rotating` | `key-save-failed`, `regenerate-refused` | Signed in all the same (`clear-rotation`, `new-session`, `revoke-pending`, `dispatch`), saying the new secret lives only in memory, or that nothing changed (`tell`) | `signed-in` |
| `rotating` | `regenerate-401` | The key was dead already (`forget-key`, `drop-key`, `clear-rotation`, `record-pending`); say log in (`tell`) | `signed-out` |
| `rotating` | `regenerate-lost` | Try the old secret once: ask the account (`get-account`) | the same |

Every other event is ignored where it is listed below: it changes nothing
and does nothing (`techo-id-ignored-events-change-nothing`). A pair in
neither table is an error, which `techo-id-every-pair-handled-or-ignored`
rules out. A row that the exploration never reaches is in neither the
table above nor this one: the shell fences its result. Such rows exist for
safety, `(disabled, wait-over)` for one, and leave the state as it is.

| Phase | Ignored events |
|---|---|
| `disabled` | `disable`, `tick`, `marker-none`, `marker`, `marker-invalid`, `marker-failed`, `lock-acquired`, `lock-refused`, `lock-failed`, `store-opened`, `store-other-tree`, `store-failed`, `key-found`, `key-missing`, `key-failed`, `login-refused`, `account`, `account-401`, `account-lost`, `bound`, `bind-refused`, `bind-failed`, `key-saved`, `key-save-failed`, `regenerate-ok`, `regenerate-401`, `regenerate-refused`, `regenerate-lost`, `lock-lost`, `http-401` |
| `starting` | `enable`, `tick`, `login-refused`, `account`, `account-401`, `account-lost`, `bound`, `bind-refused`, `bind-failed`, `key-saved`, `key-save-failed`, `regenerate-ok`, `regenerate-401`, `regenerate-refused`, `regenerate-lost`, `http-401` |
| `no-scope` | `enable`, `tick`, `marker-none`, `marker`, `marker-invalid`, `marker-failed`, `lock-acquired`, `lock-refused`, `lock-failed`, `store-opened`, `store-other-tree`, `store-failed`, `key-found`, `key-missing`, `key-failed`, `login-refused`, `account`, `account-401`, `account-lost`, `bound`, `bind-refused`, `bind-failed`, `key-saved`, `key-save-failed`, `regenerate-ok`, `regenerate-401`, `regenerate-refused`, `regenerate-lost`, `lock-lost`, `http-401` |
| `marker-invalid` | `enable`, `tick`, `marker-none`, `marker`, `marker-invalid`, `marker-failed`, `lock-acquired`, `lock-refused`, `lock-failed`, `store-opened`, `store-other-tree`, `store-failed`, `key-found`, `key-missing`, `key-failed`, `login-refused`, `account`, `account-401`, `account-lost`, `bound`, `bind-refused`, `bind-failed`, `key-saved`, `key-save-failed`, `regenerate-ok`, `regenerate-401`, `regenerate-refused`, `regenerate-lost`, `lock-lost`, `http-401` |
| `failed` | `enable`, `tick`, `marker-none`, `marker`, `marker-invalid`, `marker-failed`, `lock-acquired`, `lock-refused`, `lock-failed`, `store-opened`, `store-other-tree`, `store-failed`, `key-found`, `key-missing`, `key-failed`, `login-refused`, `account`, `account-401`, `account-lost`, `bound`, `bind-refused`, `bind-failed`, `key-saved`, `key-save-failed`, `regenerate-ok`, `regenerate-401`, `regenerate-refused`, `regenerate-lost`, `lock-lost`, `http-401` |
| `not-owner` | `enable`, `marker-none`, `marker`, `marker-invalid`, `marker-failed`, `lock-acquired`, `lock-refused`, `lock-failed`, `store-opened`, `store-other-tree`, `store-failed`, `key-found`, `key-missing`, `key-failed`, `login-refused`, `account`, `account-401`, `account-lost`, `bound`, `bind-refused`, `bind-failed`, `key-saved`, `key-save-failed`, `regenerate-ok`, `regenerate-401`, `regenerate-refused`, `regenerate-lost`, `lock-lost`, `http-401` |
| `tree-conflict` | `enable`, `tick`, `marker-none`, `marker`, `marker-invalid`, `marker-failed`, `lock-acquired`, `lock-refused`, `lock-failed`, `store-opened`, `store-other-tree`, `store-failed`, `key-found`, `key-missing`, `key-failed`, `login-refused`, `account`, `account-401`, `account-lost`, `bound`, `bind-refused`, `bind-failed`, `key-saved`, `key-save-failed`, `regenerate-ok`, `regenerate-401`, `regenerate-refused`, `regenerate-lost`, `lock-lost`, `http-401` |
| `signed-out` | `enable`, `tick`, `marker-none`, `marker`, `marker-invalid`, `marker-failed`, `lock-acquired`, `lock-refused`, `lock-failed`, `store-opened`, `store-other-tree`, `store-failed`, `key-found`, `key-missing`, `key-failed`, `login-refused`, `account`, `account-401`, `account-lost`, `bound`, `bind-refused`, `bind-failed`, `key-saved`, `key-save-failed`, `regenerate-ok`, `regenerate-401`, `regenerate-refused`, `regenerate-lost`, `http-401` |
| `verifying` | `enable`, `marker-none`, `marker`, `marker-invalid`, `marker-failed`, `lock-acquired`, `lock-refused`, `lock-failed`, `store-opened`, `store-other-tree`, `store-failed`, `key-found`, `key-missing`, `key-failed`, `login-refused`, `bound`, `bind-refused`, `bind-failed`, `key-saved`, `key-save-failed`, `regenerate-ok`, `regenerate-401`, `regenerate-refused`, `regenerate-lost`, `http-401` |
| `signed-in` | `enable`, `tick`, `marker-none`, `marker`, `marker-invalid`, `marker-failed`, `lock-acquired`, `lock-refused`, `lock-failed`, `store-opened`, `store-other-tree`, `store-failed`, `key-found`, `key-missing`, `key-failed`, `login-refused`, `account`, `account-401`, `account-lost`, `bound`, `bind-refused`, `bind-failed`, `key-saved`, `key-save-failed`, `regenerate-ok`, `regenerate-401`, `regenerate-refused`, `regenerate-lost` |
| `logging-in` | `enable`, `marker-none`, `marker`, `marker-invalid`, `marker-failed`, `key-found`, `key-missing`, `key-failed`, `regenerate-ok`, `regenerate-401`, `regenerate-refused`, `regenerate-lost`, `http-401` |
| `rotating` | `enable`, `marker-none`, `marker`, `marker-invalid`, `marker-failed`, `lock-acquired`, `lock-refused`, `lock-failed`, `store-opened`, `store-other-tree`, `store-failed`, `key-found`, `key-missing`, `key-failed`, `login-refused`, `bound`, `bind-refused`, `bind-failed`, `http-401` |

**A way out of every state.** From every reachable world, both `signed-in`
and `disabled` can be reached (`techo-id-every-state-has-a-way-out`). Each
failure rests in a phase that `techo-retry`, `techo-repair-marker` or
`techo-adopt` leaves without a disable (`techo-id-failures-have-a-way-out`).
A phase that waits for an answer always has its request out
(`techo-id-no-wait-without-a-request`), and answers and timers alone take
it to rest (`techo-id-waiting-ends-by-answers-alone`).

**The safety the specifications hold, on every move of the exploration:**

- The queue is dispatched only into `signed-in`, holding the locks, with
  the confirmed account equal to the scope's; every way out of
  `signed-in` stops it first.
- No store, tree or `auth-source` write happens without the lock, nor
  after `release-lock`.
- Every request goes to the configured host, and none on the way into or
  out of `disabled`.
- A login is sent only on the command, never while a 429's wait runs,
  across restarts.
- A key is stored only for the scope's account, after its ID is recorded
  for revoking.
- Every login answer's key is kept, revoked, or named to the user. A key
  the machine lets go of is forgotten. Only a key known to be the scope's
  is left pending.
- A key that got a 401 leaves the store. A lost lock writes nothing more.
  Stepping never changes the state it was given.

How the production plan's supervisor rows map:

| Production plan | Here |
|---|---|
| Disabled → enable | `disabled` → `starting`: marker, locks, store, key, then `verifying` or `signed-out` |
| Recovering → ready | `verifying` → `signed-in`: the account is checked before any other request. Local recovery (0i, M1) runs while `verifying` or `signed-out` |
| Running → credentials rejected | `signed-in`, `http-401` → `signed-out` |
| Awaiting credentials → replacement | `signed-out`, `login` → `logging-in` → the account check → `signed-in`, with a new session |
| Any enabled state → disable | `disable` from every phase |
| Enable → ownership failure | `starting`, `lock-refused` → `not-owner`, which keeps trying, rather than "Disabled with ownership error" |

## Named rules

| Rule | What | Checked by |
|---|---|---|
| `scope-is-account` | Store, locks and queue are keyed by the account ID from `GET /v1/account` | the machine's specifications |
| `account-id-form` | Only a UUID-form account ID is used, and only it becomes a path | `techo-id-account-id-form`, `techo-id-marker-is-read-strictly` |
| `bind-once` | The marker is linked into place once, by the tree's owner; another account is refused | `techo-id-marker-binds-once`, `bind-race-has-one-winner` |
| `tree-overlap` | Overlapping Techo directories of two scopes are refused, by truename | `techo-id-tree-overlap` |
| `one-tree-per-scope` | The store records its tree; another needs `techo-adopt` | `second-tree-is-refused`, `techo-id-tree-conflict-and-adopt` |
| `account-before-send` | Nothing queued is sent until the scope's account answers this session | `techo-id-dispatch-needs-owner-and-account` |
| `key-host` | Every request goes to the configured host; a key stored for another is never sent | `techo-id-requests-go-to-the-key-host`, `techo-id-new-address-keeps-the-scope` |
| `login-explicit` | A login is sent only by `techo-login`; a 401 never starts one | `techo-id-login-only-on-command` |
| `login-wait` | After a 429, no login until `Retry-After` passes, across restarts | `techo-id-a-wait-survives-a-restart` |
| `login-settled` | Every key a login makes is kept, revoked with itself, or named | `techo-id-every-login-answer-is-settled`, `techo-id-abandoned-keys-are-revoked-or-told` |
| `pending-own` | Only a key known to be the scope's is left for the next key to revoke | `techo-id-pending-holds-only-this-accounts-keys` |
| `key-by-id` | `auth-source` user is the key ID (`KEY-ID/N` after a regenerate) | `techo-id-key-by-id` |
| `key-read-back` | A key is stored only when a fresh search returns it | `techo-id-key-read-back` |
| `key-never-logged` | No debug line, cache key or debugger carries the key | `techo-id-key-never-logged` |
| `plaintext-warned` | A key bound for an unencrypted file is not saved without asking | `techo-id-plaintext-target` (the predicate; the prompt is UI) |
| `401-signs-out` | A 401 stops sending, keeps the work, drops the key for good | `techo-id-a-refused-key-is-never-sent-again`, `techo-id-dropped-keys-are-forgotten` |
| `lock-first` | No store, tree or `auth-source` write without the lock | `techo-id-persistent-effects-need-the-lock` |
| `lock-sequence` | The open sequence above, through `sqlite-execute`, pragmas read back | the probe's lock cases |
| `lock-guard` | This Emacs never opens a lock file it holds | `stray-open-is-refused` |
| `lock-token` | The scope lock's token is read back from the file before each worker turn and store write | `stray-close-is-noticed`, `call-process-infile-is-noticed` |
| `lock-file-replaced` | The owner checks its lock files' device and inode, before and after locking and later | `lock-file-replaced-is-noticed`, `file-replaced-while-opening-is-not-owned` |
| `lock-never-deleted` | Nothing deletes a lock file; the guard refuses it | `stray-open-is-refused` |
| `tree-lock` | One owner per tree, whatever the data directory; its file is never written | `one-owner-per-tree`, `tree-lock-writes-nothing` |
| `non-owner-inert` | A non-owner opens nothing, reads no key; its save hook makes no SQLite call | `non-owner-save-touches-nothing`, `techo-id-phases-agree-with-the-lock` |
| `quiet-takeover` | A start by the timer reads no key, so it never prompts | `techo-id-not-owner-retries-quietly` |
| `save-never-fails` | The save hook marks the file pending first, writes only while holding the lock, keeps every signal in | the probe's save-hook cases |
| `busy-bounded` | 100 ms on the store, 0 on the locks | `busy-timeout-is-bounded` |
| `reads-signal` | Store reads go through a cursor, which reports every step | `busy-reads-signal-only-through-the-helper`, `broken-page-signals-through-the-helper` |
| `pragma-read-back` | Every pragma is read back after it is set | `busy-timeout-is-bounded` |
| `data-dir-placement` | The data directory's refusals above | `techo-id-data-dir-placement` |
| `floor` | Emacs 30.1, built-in SQLite 3.39.3, Org 9.7, or refuse | `techo-id-version-floor` (the predicate; Emacs 30.1 itself is not run) |

## Executable verification

```sh
scripts/guix-env sh -c 'make test'            # includes the ERT file below
scripts/guix-env sh -c 'make check-probes'    # includes the probe below
scripts/guix-env python3 -B .plans/check-identity-mutations.py
```

[check-identity.el](check-identity.el) holds 55 identity ERT
specifications on [identity-machine.el](identity-machine.el) and
[identity-shell.el](identity-shell.el). Most run on an exploration of a
world: the machine and what the shell holds for it. The shell answers only
the requests the machine made, keeps login answers and revokes across
sessions, stores the key the machine saved, and remembers a 429's wait
across starts. Commands and a lost lock come at any time. The
specifications check:

- the table: total, ignored events inert, effects named, stepping pure;
- the safety properties above;
- that no wait lacks its request, that waits end by answers alone, and a
  way out of every state;
- this document's two tables, every column;
- the design's paths as named traces;
- the shell's predicates and the key in `auth-source`, on temporary netrc
  files.

The suite takes about ten seconds; it compiles itself in memory.

[probe-owner-lock.el](probe-owner-lock.el) runs 28 cases with child Emacs
processes killed by SIGKILL; each case named above is one, as are
`a-free-store-indexes-at-once` and `a-throw-leaves-the-file-pending`. It
runs in about four seconds.

**Each specification was watched failing.** The mutation run fails when a
named specification is failed by no mutant, and on a kill by an error
rather than an assertion; it passes. Each probe mutant's `AssertionError`
line was read, not only counted, and names the check it was written for.
The reviewer's blind set is in the run, adapted where the code moved. So
are the two mutants of this document's columns. Five probe checks only
record what SQLite and Emacs do, with no line of the prototype to break:

- a refused connection holds nothing;
- the busy wait blocks timers;
- the default busy timeout is 0;
- another process reading a lock file frees nothing;
- `call-process`'s INFILE frees the lock.

One mutant survives, and is listed with its proof: binding
`create-lockfiles` off in the marker's write changes nothing a check can
see, since the marker is made by a link and its temporary file is named
afresh each time. The binding stays, to keep a passing `.#` link out of a
synced tree. The [mutation record](identity-mutations.md): 119 mutants: 118 killed, 1 survived.

`checkdoc` finds nothing in the machine, the shell or the probe, and they
byte-compile with no warning.

## Open

- **0i:** proposed in [local-boundary.md](local-boundary.md): change
  detection (L8); the transaction wrapper (L1), with every prototype store
  read through a cursor; decision 9's two running clients, by heartbeats
  in the tree. The scan of a new or adopted tree runs the scan there, not
  yet with the lock and marker steps (A4).
- **0h:** a new address that is a restored server: the feed's `410` ([incoming.md](incoming.md#after-a-410-starting-again)). A
  database swapped in by hand is outside what the guide promises.
- **0k and M1:** 0k built the transport's logging (`key-never-logged`).
  The rest has a slice in [milestones.md](milestones.md): plain `http:`
  (decision I9), `techo-sync-keys`, the refusal message's details (M1b),
  and a network-filesystem check. Its pure half is built (M5 A1,
  `techo-tree-network-verdict`, P12), from Linux's `/proc/self/mountinfo`
  or macOS's `mount`; the shell asks it since A3.
- **Production differs** still, though less since M1b1: its shell
  revokes or names a fresh key it does not keep (I5), sends the key to
  no other address (I6), refuses plain `http:` off this machine (I9) and
  refuses a login for another account than its store's. Since M1b2 a
  `401` ends the key for good (I12), and it has logout (I4), the keys
  listed and revoked, and rotation (I7), with no rotation record: its
  login waits, so the `401` rule covers a crash mid-rotation. Since
  M1b3a it has the data directory and the login-wait file: one printed
  alist of (`"HOST:PORT"` . until, in seconds since the epoch),
  written beside its name and renamed. Since M1b3b it has the scope
  directory, the scope lock with its guard and token, and a save hook
  that never fails a save. It is plain shell code, not this machine's
  table (the owner, 2026-12-09), and `DATA/account` names the account.
  The tree lock, the marker and `techo-adopt` are in the shell since M5 A3;
  the overlap check is not built
  ([one-note.md](one-note.md#production-differs)). Its floor,
  Emacs 30.1, is in the package headers since slice 0l; the check at
  start-up is M1a's.
- **Capture files across machines:** they carry no marker. A capture file
  synced from a machine of another account is found only when its creates
  are refused (0c's `412` path).
- **Not verified here:** `C-g` during a busy wait; `xdg-data-home` on
  macOS and Windows; the Secret Service and `auth-source-pass` backends
  (the read-back covers them).

## Decisions flagged for the owner

**Decided 2026-12-02: the owner took every recommendation, I1 to I14.**
Each is built as recommended in the machine, the shell or the probe, where
it can be.

| # | Choice | Recommendation, built | The alternative |
|---|---|---|---|
| I1 | What the scope lock covers | One lock per scope: two accounts can sync in two Emacs at once | One lock per data directory: one syncing Emacs per user and machine, whatever the account |
| I2 | A second Emacs when the owner exits | Takes the locks on its next try, every 60 s, quietly: no key read, so no passphrase prompt; it says so | Only on `techo-retry` |
| I3 | Taking over a live owner | No takeover: quit or disable the other Emacs | A release request the owner polls for, and honours by disabling itself |
| I4 | Logout | The secret leaves memory at once; the key is revoked now, or by the next key when offline. On a netrc file the line stays, and the user is told which | Keep the secret until the revoke is confirmed |
| I5 | `auth-source` cannot store the key | Refuse the login and revoke the key | Keep the key for the session in memory and revoke it at exit; a crash leaks a key toward the cap |
| I6 | A new server address | Ask for a login: the stored key is never sent to another host | Offer to send the stored key to the new address after a confirmation |
| I7 | Key rotation | `techo-sync-rotate-key`, by regenerate: no password, no login try, no new key slot | No rotation command: logout and login |
| I8 | Binding a tree to an account | A `.techo-account` file in the Techo directory, which travels with the tree | This machine's store alone: no file in the tree, but a synced, copied or restored tree is not protected |
| I9 | Plain `http:` to a host that is not loopback | Refused for login and every keyed request, unless the user opts in (a rule for the transport; not in the prototypes) | Allowed, with a warning |
| I10 | The Emacs floor | 30.1: what stable distributions ship; nothing used is newer. Untested | 30.2: the version tested; or add a 30.1 run to the container |
| I11 | The data directory | XDG data home: the store holds work the server lacks | XDG state home: by the letter of XDG, "state" is per machine |
| I12 | A key that got a 401 | Dropped for good: only a login resumes | Tried again at the next start, which recovers from a proxy's 401 without a login |
| I13 | Two data directories, one tree | A second lock, `.techo-lock` in the tree: one owner per tree, whatever the data directory | Document two data directories on one tree as unsupported, and add no file to the tree |
| I14 | A key bound for an unencrypted `auth-source` file (Emacs's default `~/.authinfo`) | Say which file, and ask before saving | Refuse, and say how to set up `~/.authinfo.gpg` |

## Questions for the guide

Where the guide is silent; each is in the slice's report to the owner.
The client is right without them; each sentence would let it do better.

**Answered, and contract at the pin since slice M1r1** (`6c2d7a1`, and
`4e3b902` since 2026-12-27; the guide since `76314ad`). The questions stay
below as they were asked.

- 1, in "Authenticate": "A key that gets a `401` does not work again,
  unless the database is restored from a backup made before the key was
  revoked." The client still drops the key for good: after such a restore
  the key would work again, but the client no longer sends it, and the
  next login's key revokes it. The cost is one login.
- 2, in "`GET /v1/account`": "An account's `id` never changes. A restore
  from a backup keeps it, and so does moving the server to another
  address. One exception: an account made after the backup is gone with
  the restore, and made again it has a new `id`." In that one case the
  client sees another account and refuses to send, as today.
- 3, in "Log in": "If a login's answer never arrives, a key may have been
  made. It counts toward the 100, and `GET /v1/keys` lists it under its
  `name`." The client already does what this needs.

1. **A 401 is final.** Add: "A key that gets a `401` `unauthorized` never
   works again." The client drops the key and asks for a login. If a 401
   could pass, a user logs in for nothing and the dropped key waits for the
   next login to revoke it. Today the client treats every 401 as final
   (decision I12).
2. **An account's id is for ever.** Add: "An account's `id` never changes;
   a restore, or a move to another address, keeps it." The client keys its
   store, queue and the tree's binding by it. Today a changed `id` reads as
   another account: the client refuses to send, which is safe but strands
   the queue until the user starts a new tree.
3. **A lost login answer.** Add: "If a login's answer never arrives, a key
   may have been made; `GET /v1/keys` lists it under its name." The
   100-key cap counts keys a client never received. Today the client names
   each key with its device and date, revokes a late answer's key with
   itself, and says a key may have been made.
