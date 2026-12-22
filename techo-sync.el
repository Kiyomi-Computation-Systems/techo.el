;;; techo-sync.el --- Sync Techo Notes: the imperative shell -*- lexical-binding: t; -*-

;; Copyright (c) 2026, Kiyomi Computation Systems LLC

;; Author: Kiyomi Computation Systems LLC
;; Version: 0.0.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: outlines, hypermedia
;; URL: https://github.com/Kiyomi-Computation-Systems/techo.el
;; SPDX-License-Identifier: BSD-3-Clause

;; This file is not part of GNU Emacs.

;;; Commentary:

;; Slice 0k's imperative shell around slice 0j's functional core,
;; `techo-machine.el'.  `.plans/one-note.md' is its design note.
;;
;; The cycle is always the same.  A save, an answer or a dispatch is an
;; event; the shell works out the facts that hold for it
;; (`techo-sync-facts'), asks `techo-machine-step' for the next state
;; and its effects from the create or the upload table, writes the
;; effects into the Note's record (`techo-sync-apply-effects') and makes
;; the one request a send effect names.  The answer comes back as the
;; next event (`techo-sync-answer-event').
;;
;; A step is taken whole or not at all.  When the tables have no row
;; for an answer, or a row asks for a value this slice cannot work out,
;; the Note stops with a message and its record is as it was.  When a
;; row asks for a read this slice does not send (a recovery's copy, a
;; create's lookup outside a hold), the step is taken, the read is not
;; sent, and the Note stops with a message.  `techo-sync-resume'
;; carries a stopped Note on.
;;
;; The give-up rule is the guide's section "Giving a request up": read the
;; node, then look up each request ID given up, then merge or stop.
;;
;; Decide (slice M2b3).  After a final 412 the head is read, then each
;; request ID given up is looked up (the give-up rule, slice M2b5): one
;; found landed stops the Note, reading it back being beyond M2b.  When
;; none did, the head is judged against the latest save from the revision
;; the request expected (`techo-sync-decide'): a head no further on
;; stops the Note, for a resume to read again (slice M3a4); another
;; parent is a hand-off, which stops, and another state is taken (the
;; queue's rebase, M3a4); the same lines, the title or the tags changed on both sides
;; put the Note in review, for `techo-sync-resolve'; a save the merge
;; keeps goes on top of the head; else the merge, its body merged
;; line by line (`techo-note-merge-body'), goes into the file, outside
;; any event, as a feed write does, its write intent first
;; (`techo-sync--apply-merge').
;; The Note then rests on the head: its agreement is the head's, never
;; what was sent nor the merge, which the next dispatch sends as a new
;; request, with a new ID, `If-Match' the head's revision.
;;
;; Waiting (slice M1a4).  When no row takes an event the client raises
;; itself (a send falling due, a read due again, a lost answer, a
;; resume), the Note waits instead: nothing is sent, and its record
;; keeps only a mark of the wait, with the event and the facts it was
;; judged on (`techo-sync--wait').  Each pump works those facts out
;; again and takes the event once they differ; a resume tries it now.
;;
;; A Note is "locally edited" when its file's projection differs from
;; the projection recorded at the last agreement with the server: the
;; same function on both sides, so normalising a server's value never
;; makes a write by itself.
;;
;; The feed: `techo-sync-poll' pages `/v1/changes' from the stored
;; cursor and applies the one case this slice has, a newer revision of
;; an enrolled Note that is not locally edited: read the node, decide
;; again just before the write, write the file by the worker's write.
;; Its file may be open in one buffer, unmodified and holding the
;; file's text (slice M2b1, `techo-sync-buffer-problem'): that buffer
;; takes the text first, its view kept, nothing to undo, then the file,
;; and the buffer is marked saved (`techo-note-replace-and-write').  Any
;; other buffer holds the Note, and so does a buffer that will not take
;; the change, or one met while Emacs is in the middle of a command.
;;
;; A Note that cannot take its item holds only itself (slice M2a1a):
;; its record keeps the highest revision known to wait and why
;; (`:behind'), committed before the page's cursor, and the feed goes
;; on.  At each poll, before the page is asked, each Note behind is
;; judged again, and read and written if it can take it now
;; (`techo-sync--judge-behind').  A node deleted on the server, or read
;; as a 404, marks its Note gone (`:gone'); `link' and `unlink' items
;; are passed over.  An op the guide does not list is "this node
;; changed", as the guide says (slice M2a1b).  Only an answer the feed
;; cannot read stops the whole feed, with a message, and the cursor
;; stays where it was: a refused or malformed page, a 410, a mark left
;; behind, an error in the shell.
;;
;; Write intents (slice M1c1, `.plans/local-boundary.md', L2 to L4).
;; Before the worker's write a commit of its own puts the intent on the
;; Note's record: the hash of the node's bytes before, the hash of those
;; to be written, the node (a file node's bytes are its file's, slice
;; M3c3's node seam).  The acknowledgement, once the file and its
;; directory are synced, clears it.  An intent left by a kill or a
;; failed sync is decided when the store opens and at each poll
;; (`techo-sync--recover-intents'): retired, acknowledged or dropped.
;;
;; Blocked writes (slice M1c2, `.plans/local-boundary.md', L3, J10).
;; Before the node is read, and again before the intent, a hard link,
;; another owner, a read-only file or a read-only directory holds the
;; Note back, naming the cause; nothing is written.  The cause is kept on
;; the Note's record (`:blocked') and named when the store opens, until
;; a poll finds it gone (`techo-sync--write-problem').  An auto-save
;; file newer than the Note's defers the write, and keeps nothing.
;;
;; The restore mark (slice M1r3, `.plans/restore-mark.md').  Every
;; answer's `Techo-Mark' goes through the client's one sync, the table
;; `techo-machine-sync', before the Note's own table takes the answer:
;; a mark that is neither the one synced to nor one left behind brings
;; a sync, and the answer settles nothing.  A client that holds no mark
;; has a sync due from the start (`techo-store-fresh-sync'), so its
;; first write waits for that sync.  While a sync is due or stalled no
;; answer settles anything and nothing is sent but the sync's own read,
;; `GET /v1/changes/latest', whose mark decides: the same (the answer
;; was late), the first, or another, a restore, which every Note's table
;; takes as `restore-learned'.  A write carries a mark: a create the
;; mark synced to, a replace its base's.  An answer to a write that does
;; not carry its request ID back is not Techo's word, and counts as a
;; fault (`techo-sync-answer-event').  After a restore a request out is held,
;; its node read again and its ID looked up; it goes again unchanged
;; only on the node as it was.  On a node not as it was the Note is in
;; review, `restored', for a resolve: never merged (slice M2b5).  A
;; recovery's copy after a restore stops the Note, as before.
;;
;; The client backs off as a whole (slice M2c2).  Any 5xx, a 429 or no
;; answer at all to a request of the session's own, a command's aside,
;; starts the client-wide wait (`techo-sync--down', in memory only):
;; nothing is sent till it ends, a request owed stays owed, and then one
;; request, the probe (`GET /v1/changes/latest'), tries the server.  A
;; failed probe doubles the wait, from `techo-sync-backoff' to
;; `techo-sync-backoff-most', with jitter; a server's `Retry-After' is a
;; floor on it.  An answered probe ends the wait, and the next real
;; request answered sets its count back.  So an outage costs a Note one
;; request of its budget, not all of them.  The person is told once when
;; a wait starts and once when it ends; a command run during it tries
;; the server at once, unless the server's `Retry-After' still runs.  A
;; node read's or a lookup's 5xx or 429 is a fault, and a page's pauses
;; the feed: neither stops anything.
;;
;; The poll runs by itself (slice M2c3).  Signed in, a timer polls every
;; `techo-sync-poll-interval' seconds, a minute unless the person sets
;; it, the first a second after the sign-in; an interval set as
;; Customize does arms it again, or nil disarms it, and closing the
;; session or logging out disarms it.  A tick is no command: during the
;; client-wide wait it marks the feed wanted and sends nothing, and a
;; feed's request the server failed leaves the page wanted, to go once
;; the probe is answered, with the wait's line the only one said.
;; After a 401 the ticks send nothing, but still decide the worker's
;; writes and judge the Notes behind.  The feed's stop or pause that
;; comes back the same at every poll is told once
;; (`techo-sync--say-once').
;;
;; Local pre-checks and a Note's props (slice M3a1).  Every save is
;; judged against the server's limits before anything of it is sent
;; (`techo-sync-precheck'): a title of more than 1,000 code points, a
;; body of more than 1 MiB of UTF-8, a whole request, as sent, past 2
;; MiB.  Props past 4,096 bytes are the server's to judge, as it stores
;; them, which a client cannot compute: its `413' refuses the save, the
;; file kept and the person told.  A save past one is taken and kept,
;; held (`techo-sync-precheck-hold'): the person is told, once a save,
;; `techo-sync-behind' says so, and nothing of the Note is sent till a
;; save within the limit; nothing older goes in its place.  A dispatch
;; that would freeze a save, a merge's among them, judges it again
;; first.  The request is built once (`techo-sync-request-object'), so
;; the size checked is the size sent.  A replace sends the Note's
;; TECHO_AT as its props when it is not the base's, every member the
;; client does not know sent back (`techo-sync--note-props'); Decide
;; merges it as one value, and a head whose content type is not the
;; base's goes to review.
;;
;; Notes meet the queue core through a seam (slice M3a4).  The queue
;; table steps no Note: each runs on its create and upload tables as
;; before, and the core sees it through `techo-queue-note-view'.  A
;; dispatch goes only when the core's `techo-queue-eligible' lets the
;; Note's step go (`techo-sync-held'): a save to a Note in the server's
;; trash is taken and kept, never sent.  Decide takes the head's state
;; as it is, as the core's `techo-queue-rebase' keeps a step that sets
;; no state: an archived head is taken, and the edit goes to the
;; archived Note; a trashed one too, the edit then held; a moved one
;; still stops (M3b).  When the feed shows a held Note out of the trash,
;; the person is told, and the edit goes at their next save of it or
;; `techo-sync-resume', never by itself (`:untrashed').  So it does when
;; the server holds a revision past the trashed base that no item showed
;; in the trash, read or not: the person's save, resume or resolve sends
;; the edit, which a 412 then merges or holds again
;; (`techo-sync--unread-past-trash').  `techo-sync-retry' sends a refused save
;; again with a new request ID, `techo-sync-cancel' takes back a create
;; that never left, and `techo-sync-forget' warns before forgetting a
;; create that may have landed unseen.
;;
;; Projects and Journals as files, at the top level (slice M3b2).  A
;; file whose drawer says `project' or `journal' syncs as a Note's does,
;; on the same create and upload machines, the feed, the local trash
;; and the missing list: its create sends its kind
;; (`techo-sync-request-object') and no props, for a folder has none;
;; its TECHO_AT is a property of the file's own, never read nor sent.
;; `C-u M-x techo-sync-enrol' asks the kind of a file with no drawer.  A
;; save whose kind is not its node's is refused, `identity-changed'
;; (`techo-sync--kind-edited').
;;
;; Parents at create (slice M3b3).  A file's TECHO_PARENT is its
;; node's parent, and its create carries it (`techo-sync-request-object').
;; The create waits till its parent's is answered: the queue judges it
;; with the parent's record (`techo-sync--queue-context'), and the
;; person is told it waits, naming the parent (`techo-sync--wait-words').
;; A parent judged at the command, at each save of a create not yet
;; frozen, holds the save when it is not a folder held here, cannot hold
;; the kind, is in the server's trash or is too deep
;; (`techo-sync-parent-refusal'); nothing goes by itself.  A parent
;; changed before the create is frozen is folded into it; after, it is a
;; move, not built yet, and the save is not taken
;; (`techo-sync--parent-moved').  A create whose parent is lost is
;; orphaned: nothing is stored for it, nothing goes, and a save naming a
;; parent not lost, or a cancel, ends it.  Enrolment sends a file whose
;; drawer is there at once (`techo-sync--enrol').
;;
;; Parents from the server (slice M3b3b).  A move made elsewhere is
;; taken wherever no parent change of the Note's own is pending: the
;; feed writes the file's TECHO_PARENT as any change, by the guarded
;; write (`techo-sync-state-takeable-p', `techo-sync--write-target'),
;; and after a 412 the rebase takes the head's parent, the edit merged
;; and sent on the moved node (`techo-sync--rebased-parent').  The line
;; names a parent held here by its title, else by its ID.  A parent the
;; person saved is never taken from them: the save is not taken
;; (`techo-sync--parent-moved'), so the file is not the agreed bytes,
;; which hold every write, a merge's too; a review is kept only on a
;; file naming its node's parent (`techo-sync--keep-parent-problem').
;;
;; A folder in the server's trash above a node (slice M3b5).  Trashing a
;; folder trashes nothing in it: a node under one stays active, syncs,
;; and keeps its file where it is.  `techo-missing' lists it, naming the
;; nearest folder above it in the trash, worked out from the records of
;; the folders synced here at the time of asking, never read from the
;; server (`techo-sync-trashed-above'); a node in the trash itself shows
;; its own row only.  After each page with items the person is told
;; once of a node newly under such a folder, and of one out of it again;
;; what was told is kept in the store, so a restart tells nothing again
;; (`techo-sync--say-trashed-above').  A create or a move into a folder
;; in the trash says which folder, that only that one counts, and what
;; to do (`techo-sync-refusal-words').
;;
;; The store (slice M1a, `techo-store.el', `.plans/store.md') keeps the
;; records, the server's fields and the sync record in SQLite.  Each
;; event is one transaction (`techo-sync--event'): everything it
;; changes commits together, and a request it sends goes on the wire
;; only after the commit that records it as out.  A session that opens
;; a store an earlier one left takes the restart: nothing is on the
;; wire, and a request that was out meets the event a lost answer gives
;; it (`techo-sync--restarted').  The request on the wire, the feed's
;; page, the key and the logs are in memory only.  The key is in
;; `auth-source', never in the store.
;;
;; The scope (slice M1b3b, `.plans/identity.md', "Scope").  The store
;; is one account's: `DATA/scopes/ACCOUNT/store.db', DATA being
;; `techo-data-directory' and ACCOUNT the ID the file `DATA/account'
;; names, which the first login writes, once.  It opens only under the
;; scope's lock, `lock.db' beside it, which one Emacs holds; the lock is
;; checked before each event, and a writer that lost it writes nothing.
;; When no store can open, `techo-sync-not-open' says why, and every
;; command, timer, network callback and hook takes it.  A save the
;; store cannot take now is pending, and tried again by a timer: no
;; signal leaves the save hook.  With `techo-data-directory' nil the
;; store is in memory, with no lock.

;;; Code:

(require 'auth-source)
(require 'cl-lib)
(require 'seq)
(require 'subr-x)
(require 'tabulated-list)
(require 'url-parse)
(require 'url-util)
(require 'xdg)
(require 'techo-http)
(require 'techo-machine)
(require 'techo-note)
(require 'techo-queue)
(require 'techo-store)

;;;; Settings

(defcustom techo-sync-server nil
  "The Techo server's URL, such as \"https://techo.example.com\", with no path."
  :type '(choice (const :tag "None" nil) string)
  :group 'techo)

(defcustom techo-sync-allow-plain-http nil
  "Non-nil lets a login go to a plain http: server that is not this machine.
The password and the key then cross the network unencrypted.  A server
on this machine (localhost, 127.x.x.x, ::1) needs no leave."
  :type 'boolean
  :group 'techo)

(defcustom techo-data-directory (expand-file-name "techo" (xdg-data-home))
  "The directory for what Techo keeps on this machine alone.
Each account's store is in it, under `scopes/', and the file `account'
names the account this directory syncs.  Keep it on a local disk that
no tool syncs to another machine.  A remote directory, or one under a
folder Syncthing or Dropbox syncs, is not used.  Nil is for Techo's
own tests: the store is then in memory, and a key a login makes is
not found or revoked by a later session."
  :type 'directory
  :group 'techo)

(defcustom techo-sync-page-limit 50
  "How many feed items a page asks for."
  :type 'natnum
  :group 'techo)

(defcustom techo-sync-attempt-budget 4
  "Requests for one frozen write between resumes, as the models count them.
A create's reads count too, as its sends do."
  :type 'natnum
  :group 'techo)

(defcustom techo-sync-poll-interval 60
  "Seconds between polls of the feed while signed in; nil polls only when asked.
The first poll comes `techo-sync-poll-first' seconds after the sign-in.
Set with `customize-set-variable' or `setopt', a new interval applies
at once to a session signed in (`techo-sync--arm-poll'); nil stops the
polls."
  :type '(choice (const :tag "Only when asked" nil)
                 (restricted-sexp :tag "Seconds between polls, above 0"
                                  :match-alternatives
                                  ((lambda (value) (and (numberp value) (> value 0))))))
  :initialize #'custom-initialize-default
  :set #'techo-sync--poll-interval-set
  :group 'techo)

(defcustom techo-sync-backoff 1.0
  "Seconds before the first resend of a create; each next waits twice as long.
At most a minute.  The waits count the requests of the create's budget
\(`techo-sync-attempt-budget').  It is also the client-wide wait's
first (`techo-sync-backoff-most'), where one not above 0 counts as 1 s."
  :type '(restricted-sexp :tag "Seconds, above 0"
                          :match-alternatives ((lambda (value) (and (numberp value) (> value 0)))))
  :group 'techo)

(defcustom techo-sync-backoff-most 300
  "The longest client-wide wait, in seconds, while the server fails.
When the server answers a 5xx or a 429, or does not answer, nothing is
sent until the wait ends; then one request, the probe, tries the
server again.  The first wait is `techo-sync-backoff', and each failure
after it doubles it, up to this.  A server's `Retry-After' is a floor
on it, honoured up to 900 seconds.  One not above 0 counts as the
first wait.  Nil means no client-wide wait: for Techo's own tests only."
  :type '(choice (const :tag "No client-wide wait (Techo's own tests)" nil)
                 (restricted-sexp :tag "Seconds, above 0"
                                  :match-alternatives
                                  ((lambda (value) (and (numberp value) (> value 0))))))
  :group 'techo)

(defcustom techo-sync-log-size 500
  "How many entries each of `techo-sync-log' and `techo-sync-requests' keeps."
  :type 'natnum
  :group 'techo)

(defcustom techo-capture-file nil
  "The Task file `techo-promote' puts a promoted TODO in: a file name, or nil.
Nil, nothing is promoted until it is set.  A file not enrolled yet is
enrolled as a Task file at the first promotion, which asks whether to
add CANCELLED to its #+TODO line (decision C7); one missing is made.
An open promotion keeps the file it was made for, whatever this says
by the time it is finished (slice M3c8b)."
  :type '(choice (const :tag "None" nil) file)
  :group 'techo)

(defconst techo-sync-cursor-bound 65536
  "The longest cursor, in bytes, a page may carry: the client's own bound.")

(defconst techo-sync--continues
  '((create empty queued creating refused established looking fetching checking merging review)
    (upload idle waiting refused checking fetching looking merging review))
  "For each machine, the states this slice carries a Note on from.
An upload's `checking' reads the head after a final 412 (M2b3), its
`looking' asks the give-up rule's lookups after it (M2b5), its
`fetching' reads a write of ours found landed back (M3b1), its
`merging' is due `apply' once the file can take the merge
\(`techo-sync--apply-due'), and its `review' waits for a resolve.  A
create's `looking' asks the give-up rule's lookups after its echoed
412, its `fetching' reads revision 1 back, its `checking' the head,
its `merging' is due `apply', and its `review' waits for the person
\(slice M3b1).")

(defconst techo-sync--mark-reads
  '((create))
  "For each machine, the states of the restore mark's reads it carries on from.
Since slice M3b1 a create carries on from all of them, held or not
\(`techo-sync--continues').")

(defconst techo-sync--client-events '(dispatch recover restart resume)
  "The events the client raises itself, not an answer of the server's.
A send falling due (`dispatch'), an upload's read due again or its lost
answer (`recover'), a create's lost answer (`restart'), each also at a
restart of the session, and a resume.  No row for one of these makes
the Note wait (`techo-sync--wait'); no row for any other stops it.")

(defconst techo-sync-login-wait-most 900
  "The longest wait, in seconds, a login's 429 gives: the guide's.
A `Retry-After' longer than this is this long, for a login's wait and
for the client-wide wait (`techo-sync-retry-after').")

(defconst techo-sync-pending-retry 5
  "Seconds before the saves the store could not take are tried again.")

(defconst techo-sync-poll-first 1
  "Seconds from a sign-in, or a new interval, to the poll timer's first poll.
Soon, but not inside the sign-in: its own requests go first.")

(defconst techo-sync-poll-least 0.5
  "The fewest seconds between two polls of the timer, whatever the option says.")

(define-error 'techo-sync-outside-slice "Not in slice 0k")

;; Its data: (REASON DETAIL).  REASON is `data-dir', `no-scope',
;; `account-invalid', `not-owner' or `lock-lost'.
(define-error 'techo-sync-not-open "Techo has no store open")

;;;; The session

(defvar techo-sync--store nil
  "The open store, or nil until the session opens it (`techo-sync--open').")

(defvar techo-sync--lock nil
  "The scope lock while the session holds it; nil for a store in memory.")

(defvar techo-sync--scope nil
  "The account ID of the open store's scope; nil for a store in memory.")

(defvar techo-sync--pending nil
  "Saved files whose save the store has not taken yet, newest first.")

(defvar techo-sync--pending-timer nil
  "The timer that tries the pending saves again, while one waits.")

(defvar techo-sync--key-server nil
  "The `techo-sync-server' the session's key signed in to.
The key goes to no other address (`techo-sync--session-key').")

(defvar techo-sync--hold nil
  "Non-nil while a command waits for the server: the pump sends nothing.")

(defvar techo-sync--key nil
  "The API key while signed in.  Never logged, never in the store.")

(defvar techo-sync--out nil
  "The request on the wire: (:token N :label TEXT :id ID), or nil.")

(defvar techo-sync--tokens 0
  "The last callback token handed out.")

(defvar techo-sync--arrivals-told nil
  "What this session told the person once of Tasks made elsewhere that wait.
`none' for a capture file that is no enrolled Task file, and the
truename of each enrolled file not read as text that holds them: each
is told once a session (`techo-sync--arrival-wait', slice M3c8c).")

(defvar techo-sync--feed nil
  "The feed: a plist of :wanted, :stop, :page, :items, :again, :generation.
And :catch-up, the Notes behind to read before the next page; :fresh,
the cursor `latest' gave when the feed started again, till a page is
applied.")

(defvar techo-sync--timer nil
  "The poll timer, while one is armed (`techo-sync--arm-poll').")

(defvar techo-sync--said nil
  "What a poll told the person, for a cause that may stand at every poll.
An alist of (KEY . WORDS), kept by `techo-sync--say-once'.  In memory
only, and only for the session.")

(defvar techo-sync--down nil
  "The client-wide wait while the server fails, or nil.
\(:fails N :until TIME :floor TIME :why WORDS), as
`techo-sync-down-after' gives it, and :asked when a command tried the
server before its end (`techo-sync--ask-now').  :until is nil once a
probe was answered: the failures stay counted till a real request is
answered.  In memory only: a new session starts with none.")

(defvar techo-sync--down-timer nil
  "The timer that pumps when the client-wide wait ends, while one is armed.")

(defvar techo-sync-log nil
  "What the shell did, newest first: each (TIME LEVEL TEXT).")

(defvar techo-sync-requests nil
  "Every request answered, newest first: a plist with no header in it.")

(defvar techo-sync--in-event nil
  "Non-nil while an event's transaction is open (`techo-sync--event').")

(defvar techo-sync--login-waits nil
  "This session's login waits: an alist of (ADDRESS . UNTIL).
ADDRESS is \"HOST:PORT\"; UNTIL is a whole number of seconds since the
epoch.  `techo-sync--login-wait' joins it with the data directory's file.")

(defvar techo-sync--moves-tried nil
  "The Notes whose move the file system refused, tried again this session.
Such a move goes again only at a person's poll or a sign-in, or once
the file it moves changes (`techo-sync--owed-move'), not at each tick
of the poll timer.  In memory only (slice M2d1).")

(defvar techo-sync--position nil
  "The position a command that takes a file was given, in the current buffer.
Bound for the command's extent (`techo-sync--command'): in a Task file
its node is the Task whose heading holds it (`techo-sync--node-at',
slice M3c4).  Nil outside such a command, or with none given.")

(defvar techo-sync--event-sends nil
  "The requests the open event sends once it commits, newest first.")

(defvar techo-sync--restoring nil
  "The restores the person asked for: an alist of (ID . PLIST), oldest first.
PLIST holds `:anyway', non-nil when the person said to restore into a
directory found empty (`techo-restore-local-copy').  An entry stays
till its read's answer is taken, so a read an event put on the wire
and then rolled back goes again (`techo-sync--send-restore').  In
memory only: a restore not answered when the session ends, or at a
logout, is said not done (`techo-sync--restores-dropped'), and the
person asks again (slice M2d2).")

(defun techo-sync--close ()
  "Close the session's store, then let go of its lock.
The key, the request out, the feed and what its polls told, the poll
timer, the client-wide wait and its timer, the pending saves and the
restores asked for go from memory; the save hook goes.  The logs stay."
  (let ((store techo-sync--store) (lock techo-sync--lock))
    ;; So also when the lock is lost (slice M2c3).
    (techo-sync--disarm-poll)
    (when techo-sync--pending-timer (cancel-timer techo-sync--pending-timer))
    ;; A new session starts with no wait (slice M2c2).
    (techo-sync--down-clear)
    (remove-hook 'after-save-hook #'techo-sync--after-save)
    ;; A restore asked and not done is said (slice M2d2).
    (techo-sync--restores-dropped "the session ended")
    (setq techo-sync--store nil techo-sync--lock nil techo-sync--scope nil
          techo-sync--key nil techo-sync--key-server nil
          techo-sync--hold nil techo-sync--out nil techo-sync--feed nil
          techo-sync--said nil techo-sync--pending nil
          techo-sync--pending-timer nil techo-sync--moves-tried nil
          techo-sync--restoring nil techo-sync--arrivals-told nil)
    (unwind-protect
        (when store (techo-store-close store))
      (when lock (techo-store-lock-release lock)))))

(defun techo-sync--poll-seconds ()
  "Return the seconds between the poll timer's polls, or nil for no timer.
`techo-sync-poll-interval' when it is a number above 0, but never under
`techo-sync-poll-least'; nil, or a number not above 0, is none."
  (let ((interval techo-sync-poll-interval))
    (and (numberp interval) (> interval 0) (max interval techo-sync-poll-least))))

(defun techo-sync--arm-poll ()
  "Arm the poll timer for the session; cancel the one armed before.
Its first poll comes `techo-sync-poll-first' seconds after, then one
every `techo-sync--poll-seconds' (`techo-sync--poll-timer').  With
none, the person polls.  In memory only: a sign-in arms it again
after a restart."
  (techo-sync--disarm-poll)
  (let ((interval (techo-sync--poll-seconds)))
    (when interval
      (setq techo-sync--timer
            (run-at-time techo-sync-poll-first interval #'techo-sync--poll-timer)))))

(defun techo-sync--disarm-poll ()
  "Cancel the poll timer, when one is armed."
  (when techo-sync--timer
    (cancel-timer techo-sync--timer)
    (setq techo-sync--timer nil)))

(defun techo-sync--poll-interval-set (symbol value)
  "Set SYMBOL, `techo-sync-poll-interval', to VALUE, as Customize does.
While the session is signed in, or a poll timer is armed (a 401 leaves
it so), the timer is armed again at the new interval, or disarmed by
nil (`techo-sync--arm-poll')."
  (set-default symbol value)
  (when (or techo-sync--key techo-sync--timer)
    (techo-sync--arm-poll)))

(defun techo-sync-reset ()
  "End the session: forget what is in memory, and close the store.
The key, the request out, the feed, the pending saves and the logs go.
The store's file keeps the records, the fields and the sync record for
the next session, and its lock is let go; a store in memory goes too.
Nothing is opened."
  (techo-sync--close)
  (setq techo-sync--login-waits nil techo-sync-log nil techo-sync-requests nil))

(defun techo-sync--open ()
  "Return the session's store, opening it if none is open.
With `techo-data-directory' nil the store is in memory, with no lock.
Else it is the store of the scope that DATA/account names, under that
scope's lock (`techo-sync--open-scope').  When none can open, signal
`techo-sync-not-open' with why: `data-dir' for a data directory that
may not be used, `no-scope' with no account file (no login yet), and
`account-invalid' for one that holds no account ID, with its name."
  (or techo-sync--store
      (if (null techo-data-directory)
          (techo-sync--opened (techo-store-open nil) nil nil)
        (let ((refusal (techo-sync-data-dir-refusal techo-data-directory)))
          (when refusal
            (signal 'techo-sync-not-open (list 'data-dir refusal)))
          (pcase (techo-sync--read-account)
            (`(account ,account) (techo-sync--open-scope account))
            (why (signal 'techo-sync-not-open
                         (list why (techo-sync--account-file)))))))))

(defun techo-sync--open-scope (account)
  "Take the scope lock of ACCOUNT, then open its store; return the store.
When another Emacs holds the lock, signal `techo-sync-not-open' with
`not-owner'.  A later step that fails lets go of what the earlier ones
took."
  (let* ((dir (techo-sync--scope-directory account))
         (lock (or (techo-store-lock-acquire dir)
                   (signal 'techo-sync-not-open (list 'not-owner dir))))
         (store nil))
    (unwind-protect
        (setq store (techo-store-open (expand-file-name "store.db" dir)))
      (unless store (techo-store-lock-release lock)))
    (techo-sync--opened store lock account)))

(defun techo-sync--opened (store lock account)
  "Hold STORE, LOCK and ACCOUNT for the session; return STORE.
A store an earlier session left takes its restart first
\(`techo-sync--restarted'), then the worker's writes it left are
decided (`techo-sync--recover-intents') and their temporary files
removed (`techo-sync--remove-leftovers'), outside any transaction.  If
that fails, the store is closed again and the lock let go."
  (setq techo-sync--store store techo-sync--lock lock techo-sync--scope account)
  (let ((done nil))
    (unwind-protect
        (progn (techo-sync--restarted)
               (techo-sync--recover-intents)
               (techo-sync--remove-leftovers)
               (setq done t)
               store)
      ;; A lock lost meanwhile closed them already.
      (when (and (not done) (eq techo-sync--store store))
        (setq techo-sync--store nil techo-sync--lock nil techo-sync--scope nil)
        (unwind-protect (techo-store-close store)
          (when lock (techo-store-lock-release lock)))))))

(defun techo-sync--not-open-message (why)
  "Return what the person is told for WHY, a `techo-sync-not-open''s data."
  (pcase (car why)
    ('data-dir (format "Nothing opens: `techo-data-directory' is %s; keep it on a \
local disk that no tool syncs."
                       (if (eq (cadr why) 'remote) "remote" "under a synced folder")))
    ('no-scope "Not logged in: log in first (M-x techo-sync-login).")
    ('account-invalid (format "Nothing opens: %s holds no account ID." (cadr why)))
    ('not-owner "Another Emacs syncs this account: quit it, then run the command \
again.")
    ('lock-lost "This Emacs lost the lock of this account's store, so it stopped \
syncing.  Edits are kept.")
    (_ (format "No store opens: %S." why))))

(defun techo-sync--command (function &optional position)
  "Call FUNCTION for a command and return its value.
When no store can open (`techo-sync-not-open'), tell the person why,
in one sentence, and return the reason instead: `data-dir', `no-scope',
`account-invalid', `not-owner' or `lock-lost'.  A lost lock was told
when it was found.  POSITION is the one the command was given, in the
current buffer, for the node it takes in a Task file
\(`techo-sync--position', slice M3c4)."
  (condition-case why (let ((techo-sync--position position)) (funcall function))
    (techo-sync-not-open
     (unless (eq (cadr why) 'lock-lost)
       (techo-sync--log 'user "%s" (techo-sync--not-open-message (cdr why))))
     (cadr why))))

(defun techo-sync--background (function)
  "Call FUNCTION for a timer, a network callback or a hook; return its value.
When no store can open (`techo-sync-not-open'), log why and return
nil: nothing signals out of it for that."
  (condition-case why (funcall function)
    (techo-sync-not-open
     (techo-sync--log 'step "%s" (techo-sync--not-open-message (cdr why)))
     nil)))

(defun techo-sync--check-lock ()
  "Go on only while the session's scope lock is still this Emacs's.
Identity.md, `lock-file-replaced': before each event, each store write
outside one, and each write of a Note file.  A lock no longer held
ends the session (`techo-sync--lock-lost'), so nothing more is written.
A store in memory has no lock to check."
  (when (and techo-sync--lock (not (techo-store-lock-held-p techo-sync--lock)))
    (techo-sync--lock-lost)))

(defun techo-sync--lock-lost ()
  "Stop the session: the scope's lock is no longer this Emacs's.
Another may write the store now, so nothing more is written here: the
store is closed and the lock let go.  The key is forgotten in memory,
not left for revoking, since it still works.  The person is told,
once.  Signal `techo-sync-not-open' with `lock-lost'."
  (techo-sync--close)
  (techo-sync--log 'user "%s" (techo-sync--not-open-message '(lock-lost)))
  (signal 'techo-sync-not-open (list 'lock-lost)))

(defun techo-sync--changed-since-taken-p (record)
  "Return non-nil when the bytes of RECORD's enrolled file are not those it took.
Its record's `:hash' is that of the last save taken, or of the worker's
last write.  A file that is gone is not judged here, nor one whose
record holds a write intent: its recovery decides it
\(`techo-sync--recover-intent')."
  (let ((file (plist-get record :file)))
    (and file (plist-get record :hash)
         (not (plist-get record :intent))
         ;; A promotion's writes: its recovery decides them (slice M3c8b).
         (not (plist-get record :promotion))
         (member file (techo-store-field techo-sync--store :enrolled))
         (file-exists-p file)
         (not (equal (plist-get (techo-sync--node-read record) :hash) (plist-get record :hash))))))

(defun techo-sync--event (function)
  "Call FUNCTION as one event of the shell; return its value.
Everything the event changes in the store commits together, or none of
it does: a save's events, an answer's step, a dispatch, the sync's
decision with every Note's hold.  Inside an event FUNCTION is part of
it.  A request the event sends goes on the wire only after the commit
that records it as out; an event that does not commit sends nothing.
Before it begins, the scope's lock must still be this Emacs's
\(identity.md, `lock-file-replaced'): if not, nothing is written
\(`techo-sync--lock-lost')."
  (if techo-sync--in-event
      (funcall function)
    (let ((store (techo-sync--open)) (out techo-sync--out)
          (sends nil) (committed nil) (result nil))
      (techo-sync--check-lock)
      (unwind-protect
          (let ((techo-sync--in-event t) (techo-sync--event-sends nil))
            (setq result (techo-store-transaction store
                           (prog1 (funcall function)
                             (setq sends (reverse techo-sync--event-sends)))))
            (setq committed t))
        (unless committed
          ;; What the event would have sent never goes: the wire is as it was.
          (setq techo-sync--out out)))
      (mapc #'funcall sends)
      result)))

(defun techo-sync--restarted ()
  "Take the restart of a store just opened: nothing of it is on the wire.
Each Note whose request was out takes the event a lost answer gives
it, `restart' for the create machine and `recover' for the upload
machine, through its table, as an answer would
\(`techo-sync--note-answer'); that clears its `:in-flight'.  If no row
takes that event, the Note waits on it
\(`techo-sync--wait'), as does a Note an earlier session left waiting:
the pump takes the event again once its facts change.  A wait for a
backoff is over, since no timer of the earlier session runs.  Saves of
the enrolled files are taken again.  An enrolled file whose bytes are
not those its record last took is named to the person, to save again:
a kill may have cut its save before the save's commit.  It is not sent
by itself.  A file whose record holds a write intent is not named: a
worker's write cut before its acknowledgement looks the same, and the
recovery after the restart decides it (`techo-sync--recover-intents').
A Note whose record keeps a cause that blocks the worker's write
\(`:blocked') is named, in the words it was held back with.  One
event."
  (techo-sync--event
   (lambda ()
     (let ((sync (techo-store-sync techo-sync--store)))
       (when (plist-get sync :retry-at)
         (techo-store-put-sync techo-sync--store (plist-put sync :retry-at nil))))
     (dolist (id (techo-store-ids techo-sync--store))
       (let ((record (techo-store-record techo-sync--store id)))
         (when (plist-get record :retry-at)
           (techo-store-put-record techo-sync--store id (plist-put record :retry-at nil)))
         (when (techo-sync--changed-since-taken-p record)
           (techo-sync--log 'user "%s changed since Techo last took it: a save may have \
been cut short when the last session ended.  Save it again to send it"
                            (techo-sync--name record)))
         (when (plist-get record :blocked)
           (techo-sync--log 'user "%s" (techo-sync--blocked-words
                                        (plist-get record :file)
                                        (plist-get record :blocked))))
         (when (plist-get record :in-flight)
           (techo-sync--log 'step "%s: its request was out when the last session \
ended" (techo-sync--name record))
           (if (techo-sync--move-busy-p record)
               ;; A move's lost answer is the queue's timeout (slice M3b4a).
               (techo-sync--move-answer id nil '(:error restart) (plist-get record :in-flight))
             (techo-sync--note-answer id nil nil '(:error restart)
                                      (plist-get record :in-flight))))))
     (when (techo-store-field techo-sync--store :enrolled)
       (add-hook 'after-save-hook #'techo-sync--after-save)))))

(defun techo-sync--bounded (list)
  "Return LIST cut to `techo-sync-log-size' entries."
  (if (> (length list) techo-sync-log-size)
      (seq-take list techo-sync-log-size)
    list))

(defun techo-sync--log (level format-string &rest args)
  "Log FORMAT-STRING with ARGS at LEVEL; show it when LEVEL is for the user.
The levels shown are `stop', `wait', `refused' and `user'.  Return the
text, made by `format': `format-message' would curl the apostrophe
of \"server's\" under a UTF-8 locale, unlike the texts the shell builds
with `format' and logs through \"%s\"."
  (let ((text (apply #'format format-string args)))
    (setq techo-sync-log
          (techo-sync--bounded (cons (list (float-time) level text)
                                     techo-sync-log)))
    (when (memq level '(stop wait refused user))
      (message "Techo: %s" text))
    text))

(defun techo-sync-record (id)
  "Return a copy of node ID's sync record, or nil."
  (techo-store-record (techo-sync--open) id))

(defun techo-sync-field (name)
  "Return the server field NAME, such as `:cursor' or `:seq'."
  (techo-store-field (techo-sync--open) name))

;;;; Small pure parts

(defun techo-sync--random-bytes (n)
  "Return N random bytes, from /dev/urandom when it can be read."
  (or (ignore-errors
        (with-temp-buffer
          (set-buffer-multibyte nil)
          (insert-file-contents-literally "/dev/urandom" nil nil n)
          (and (= (buffer-size) n) (buffer-string))))
      (apply #'unibyte-string (cl-loop repeat n collect (random 256)))))

(defun techo-sync-uuid (&optional milliseconds)
  "Return a new lower-case UUID: version 7 at MILLISECONDS, else version 4."
  (let ((bytes (append (techo-sync--random-bytes 16) nil)))
    (when milliseconds
      (dotimes (i 6)
        (setf (nth i bytes)
              (logand (ash milliseconds (* -8 (- 5 i))) 255))))
    (setf (nth 6 bytes) (logior (if milliseconds #x70 #x40)
                                (logand (nth 6 bytes) #x0f)))
    (setf (nth 8 bytes) (logior #x80 (logand (nth 8 bytes) #x3f)))
    (let ((hex (mapconcat (lambda (byte) (format "%02x" byte)) bytes "")))
      (format "%s-%s-%s-%s-%s" (substring hex 0 8) (substring hex 8 12)
              (substring hex 12 16) (substring hex 16 20) (substring hex 20)))))

(defun techo-sync--same-raw (a b)
  "Return non-nil when the raw tag lists A and B are one set, or both :keep."
  (if (or (eq a :keep) (eq b :keep))
      (eq a b)
    (equal (sort (delete-dups (append a nil)) #'string<)
           (sort (delete-dups (append b nil)) #'string<))))

(defun techo-sync--json (answer)
  "Return ANSWER's JSON body as an alist, or nil when it has none."
  (let ((json (and answer (not (plist-get answer :error))
                   (techo-http-json answer))))
    (and (consp json) json)))

(defun techo-sync--null (value)
  "Return VALUE, or nil for JSON's null."
  (if (eq value :null) nil value))

(defun techo-sync--node (json)
  "Return JSON, a node object of the guide's, as a plist; nil for null."
  (when (consp json)
    (cl-flet ((get (key) (techo-sync--null (alist-get key json))))
      (list :id (get 'id) :kind (get 'kind) :state (get 'state)
            :parent (get 'parent) :title (get 'title) :body (get 'body)
            :content-type (get 'content_type) :props (get 'props)
            :tags (or (get 'tags) []) :revision (get 'revision)
            :snapshot (get 'snapshot) :updated (get 'updated)))))

(defun techo-sync--node-value (node)
  "Return NODE as a value to write into its file.
A Note's, a Project's, a Journal's or a Task's: of NODE's own kind,
which never changes (slice M3b2).  Props the contract does not own
stay the store's: a Note owns `at', which is its TECHO_AT; a Project
and a Journal own none; a Task owns `status', TODO when the node has
none, `deadline' and `scheduled', in that order (slice M3c4), and its
`closed' is the store's.  Its parent last, when it has one, as a
file's projection has it (slice M3b3)."
  (let* ((at (and (equal (plist-get node :kind) "note")
                  (alist-get 'at (plist-get node :props))))
         (props (if (equal (plist-get node :kind) "task")
                    (techo-sync--task-owned (plist-get node :props))
                  (and at (list (cons 'at at))))))
    (append (list :id (plist-get node :id) :kind (plist-get node :kind)
                  :title (plist-get node :title)
                  :body (plist-get node :body) :content-type (plist-get node :content-type)
                  :tags (plist-get node :tags)
                  :props props)
            (and (plist-get node :parent) (list :parent (plist-get node :parent))))))

(defun techo-sync--task-owned (props)
  "Return the members of a Task's PROPS the contract owns, as projected.
`status', TODO when PROPS has none (the guide keeps no member that only
repeats a default), then `deadline' and `scheduled' when PROPS has
them.  Pure."
  (cons (cons 'status (or (alist-get 'status props) "TODO"))
        (cl-loop for key in '(deadline scheduled)
                 when (alist-get key props) collect (cons key (alist-get key props)))))

(defun techo-sync--foreign-p (node)
  "Return non-nil when NODE's content is not Org, as a Note file's must be.
Its content type is named, and not text/org (slice M3a1)."
  (let ((type (plist-get node :content-type)))
    (and type (not (equal type "text/org")))))

(defun techo-sync--at (value)
  "Return VALUE's TECHO_AT, the prop `at': a Note value's or a node's; or nil."
  (alist-get 'at (plist-get value :props)))

(defun techo-sync--dates (value)
  "Return VALUE's dates, (DEADLINE SCHEDULED): a Task value's or a node's.
Each a When, or nil; both nil for a Note, a Project or a Journal.  Part
of a Task's content, sent by a replace, as a Note's `at' is (slice
M3c4)."
  (let ((props (plist-get value :props)))
    (list (alist-get 'deadline props) (alist-get 'scheduled props))))

(defun techo-sync--finished (value)
  "Return VALUE's `status' and `closed', (STATUS CLOSED): a Task's, or a node's.
What a Task's create sends and no replace does: a change of either
after the create is a Task command (slice M3c6).  Both nil
for any other kind.  Pure."
  (let ((props (plist-get value :props)))
    (list (alist-get 'status props) (alist-get 'closed props))))

(defun techo-sync--holds (save sent &optional replace)
  "Return non-nil when the latest SAVE still has every field SENT sent.
Body, title, TECHO_AT, a Task's dates (slice M3c4), the parent a
create sends (slice M3b3), a Task's status and `closed' a create sends,
and tags as a set.  REPLACE non-nil: SENT is a replace, which sends no
parent, status or `closed', so they are not judged; a parent changed
since is a move of its own (slice M3b4a)."
  (and save sent
       (equal (plist-get save :body) (plist-get sent :body))
       (equal (plist-get save :title) (plist-get sent :title))
       (equal (techo-sync--at save) (techo-sync--at sent))
       (equal (techo-sync--dates save) (techo-sync--dates sent))
       (or replace (equal (techo-sync--finished save) (techo-sync--finished sent)))
       (or replace (equal (plist-get save :parent) (plist-get sent :parent)))
       (techo-sync--same-raw (plist-get save :tags) (plist-get sent :tags))))

(defun techo-sync--effective-tags (tags base-tags ack)
  "Return the stored form of the raw TAGS, as far as the slice can prove it.
:keep is the BASE-TAGS; tags an acknowledgment ACK covers are its
stored ones; any other raw list is taken as it is (no preview)."
  (cond ((eq tags :keep) base-tags)
        ((and ack (techo-sync--same-raw tags (car ack))) (cdr ack))
        (t tags)))

(defun techo-sync--at-base-p (save base ack)
  "Return non-nil when the latest SAVE equals BASE on every sent field.
Body, title, TECHO_AT (slice M3a1), a Task's dates (slice M3c4) and
tags; a Task's status is no field a replace sends.  ACK is the tag
acknowledgment.  The models' `at_base'."
  (and base (plist-get base :tags)
       (equal (plist-get save :body) (plist-get base :body))
       (equal (plist-get save :title) (plist-get base :title))
       (equal (techo-sync--dates save) (techo-sync--dates base))
       (equal (techo-sync--at save) (techo-sync--at base))
       (techo-sync--same-raw (techo-sync--effective-tags
                              (plist-get save :tags) (plist-get base :tags) ack)
                             (plist-get base :tags))))

(defun techo-sync-pending-p (record)
  "Return non-nil when RECORD's file has a local edit not yet agreed.
The latest save's projection against the projection recorded at the
last agreement, body, title, TECHO_AT, a Task's `deadline' and
`scheduled' (slice M3c4) and tags: the same function on both sides, so
a server value that only normalises differently is no edit.  A Task's
`status' is no edit: its change is a Task command (slice M3c6).  With
no agreement, every save is an edit."
  (let ((save (plist-get record :save)) (agreed (plist-get record :agreed)))
    (not (and agreed
              (equal (plist-get save :body) (plist-get agreed :body))
              (equal (plist-get save :title) (plist-get agreed :title))
              (equal (techo-sync--dates save) (techo-sync--dates agreed))
              (equal (techo-sync--at save) (techo-sync--at agreed))
              (techo-sync--same-raw (plist-get save :tags)
                                    (plist-get agreed :tags))))))

;;;; Requests

(defun techo-sync--url (path &optional query)
  "Return the URL of PATH on `techo-sync-server', with QUERY, an alist."
  (concat (string-remove-suffix "/" techo-sync-server) path
          (if query (concat "?" (url-build-query-string query)) "")))

(defun techo-sync--props-object (value)
  "Return VALUE's props as a JSON object: `{}' for none."
  (or (plist-get value :props) (make-hash-table)))

(defun techo-sync--note-props (base-props save)
  "Return the props a replace of the Note SAVE sends.
The node it goes on holds BASE-PROPS.  Nil, so the request leaves
them out, when SAVE's TECHO_AT (`at') is the node's: the node keeps
its own.  Else BASE-PROPS with `at' set to
SAVE's, or taken out when SAVE has none: every member the client does
not know goes back as it came (the guide, \"Props, by kind\").  None
left is `{}', an empty hash table, which clears them.  BASE-PROPS is
not changed.  Pure."
  (let ((at (techo-sync--at save)))
    (unless (equal at (alist-get 'at base-props))
      (or (if at
              (let ((props (copy-alist base-props)))
                (setf (alist-get 'at props) at)
                props)
            (assq-delete-all 'at (copy-alist base-props)))
          (make-hash-table)))))

(defun techo-sync--task-props (base-props save)
  "Return the props a replace of the Task SAVE sends, on a node holding BASE-PROPS.
Nil, so the request leaves them out and the node keeps its own, when
SAVE's `deadline' and `scheduled' are the node's.  Else BASE-PROPS
without `status' and `closed', which a replace never changes and,
left out, are kept (the guide, \"A Task\", A6), with `deadline' and
`scheduled' SAVE's, a date SAVE has none of taken out: every member
the client does not know goes back as it came (\"Props, by kind\").
None left is `{}', an empty hash table.  BASE-PROPS is not changed.
Pure."
  (let ((props (plist-get save :props)))
    (unless (and (equal (alist-get 'deadline props) (alist-get 'deadline base-props))
                 (equal (alist-get 'scheduled props) (alist-get 'scheduled base-props)))
      (or (append (cl-remove-if (lambda (member)
                                  (memq (car member) '(status closed deadline scheduled)))
                                base-props)
                  (cl-loop for key in '(deadline scheduled)
                           when (alist-get key props) collect (cons key (alist-get key props))))
          (make-hash-table)))))

(defun techo-sync--replace-props (base-props save)
  "Return the props a replace of SAVE sends, on a node holding BASE-PROPS, or nil.
A Task's (`techo-sync--task-props'), else a Note's
\(`techo-sync--note-props').  Pure."
  (if (equal (plist-get save :kind) "task")
      (techo-sync--task-props base-props save)
    (techo-sync--note-props base-props save)))

(defun techo-sync--request-content-type (value)
  "Return the content type a write of the Note VALUE sends.
VALUE's own; text/org when its file names none, for a Note file is
Org (body-contract.md).  A replace sends it too, not its base's, so
keeping a file whose server version is not Org sends it as Org."
  (let ((type (plist-get value :content-type)))
    (if (eq type :keep) "text/org" type)))

(defun techo-sync--sends-props-p (value)
  "Return non-nil when a write of VALUE sends props: a Note's or a Task's.
Never a folder's: a Project and a Journal have none (the guide,
\"Props, by kind\"), and their TECHO_AT is a property of the file's
own, never read: their writes leave `props' out, so a replace keeps
whatever the node holds (slice M3b2).  Pure."
  (member (plist-get value :kind) '("note" "task")))

(defun techo-sync-request-object (record value)
  "Return the JSON object a write of VALUE for RECORD sends.
VALUE is a file's projection: a Note's, a Project's or a Journal's,
or a Task heading's (slice M3c4).
Built once: `techo-sync-create-request' and `techo-sync-put-request'
send it, and `techo-sync-precheck' measures it, so the size checked
is the size sent (slice M3a1).  A create, RECORD's machine not
`upload': VALUE's kind (slice M3b2), its parent when it has one (slice
M3b3; none at the top level), the title, body, content type, a Note's
or a Task's props (`{}' for none), a Task's its `status', dates and,
finished, its `closed', and the tags unless the file has none.  A
replace never sends a parent: the guide refuses one there.
A replace on RECORD's `:base': the title, body, content type, the tags
unless the file has none, and a Note's or a Task's props as
`techo-sync--replace-props' gives them, left out when VALUE's TECHO_AT,
or its dates, are the base's.  A Project or a Journal sends no props
\(`techo-sync--sends-props-p').  The content type is VALUE's
\(`techo-sync--request-content-type').  Pure."
  (let ((content `((title . ,(plist-get value :title)) (body . ,(plist-get value :body))
                   (content_type . ,(techo-sync--request-content-type value))))
        (tags (unless (eq (plist-get value :tags) :keep)
                `((tags . ,(plist-get value :tags)))))
        (props-p (techo-sync--sends-props-p value)))
    (if (eq (plist-get record :machine) 'upload)
        (let ((props (and props-p (techo-sync--replace-props
                                   (plist-get (plist-get record :base) :props) value))))
          (append content tags (and props `((props . ,props)))))
      (append `((kind . ,(plist-get value :kind)))
              (and (plist-get value :parent) `((parent . ,(plist-get value :parent))))
              content
              (and props-p `((props . ,(techo-sync--props-object value)))) tags))))

(defun techo-sync-create-request (record mark)
  "Return the create of RECORD's frozen save, with its request ID.
MARK is the restore mark synced to, which a create carries (rule 2).
A client holds one before its first write: a sync is due until its
own read shows the mark (`techo-store-fresh-sync').  Its body is
`techo-sync-request-object''s."
  (techo-http-with-mark
   (techo-http-make-request
    "PUT" (techo-sync--url (concat "/v1/nodes/" (plist-get record :id)))
    `(("If-None-Match" . "*") ("Techo-Request-Id" . ,(plist-get record :rid)))
    (techo-sync-request-object record (plist-get record :frozen)))
   mark))

(defun techo-sync-put-request (record)
  "Return the replace RECORD's attempt froze: `If-Match' its base's revision.
`If-Match' is built from the JSON's revision, as the guide says, never
copied from an ETag header.  The values are the file's projection: a
trimmed title and a body ending in a newline (body-contract.md,
\"Normal values\"), in `techo-sync-request-object''s body, its props
judged on the node the attempt was frozen on (`:was'), so each copy of
it is the same.  It carries the mark its base was read in, the
record's `:base-mark' (rule 2)."
  (let* ((attempt (plist-get record :attempt))
         (value (plist-get attempt :value))
         (was (plist-get attempt :was)))
    (techo-http-with-mark
     (techo-http-make-request
      "PUT" (techo-sync--url (concat "/v1/nodes/" (plist-get record :id)))
      `(("If-Match" . ,(format "\"%d\"" (plist-get attempt :if-match)))
        ("Techo-Request-Id" . ,(plist-get attempt :rid)))
      (techo-sync-request-object (if was (plist-put (copy-sequence record) :base was) record)
                                 value))
     (plist-get record :base-mark))))

;;;; Local pre-checks (slice M3a1)

(defconst techo-sync-title-most 1000
  "The most a title may hold: the guide's 1,000 characters, as code points.")

(defconst techo-sync-body-most 1048576
  "The most bytes of UTF-8 a body may hold: the guide's 1 MiB.")

(defconst techo-sync-props-most 4096
  "The most bytes a node's props may take, as Techo stores them: the guide's 4,096.
Never checked here: a client cannot compute the form Techo stores, so a
check of its own could hold back a save the server would take.  The
server's `413' `props_too_large' names it (`techo-sync--after-step').")

(defconst techo-sync-request-most 2097152
  "The most bytes a write's JSON body may take, as sent: the guide's 2 MiB.")

(defconst techo-sync-tags-most 50
  "The most tags a node may carry, as sent.")

(defconst techo-sync-tag-most 256
  "The most code points a tag may hold, as sent.")

(defun techo-sync-precheck (value base)
  "Return the first limit of the server's the Note VALUE passes, or nil.
BASE is the node a replace of VALUE goes on top of, nil for a create.
A limit passed is (:rule RULE :limit N :size M), M the size VALUE
has, past N; or (:rule RULE) for a rule with no size.  The rules, in
the order they are judged: `id-not-v7', `nul' (U+0000 in the title or
body), `tags-too-many' and `tag-too-long' (code points, as sent), the
four a save never meets, for the file's decoding or its projection
refuses them first; then
`title-too-long' (`techo-sync-title-most' code points),
`body-too-large' (`techo-sync-body-most' bytes of UTF-8) and
`request-too-large' (`techo-sync-request-most' bytes of the JSON sent,
escapes and all, as `techo-sync-request-object' builds it).  The props
are not judged: the server counts them as it stores them, which a
client cannot compute (`techo-sync-props-most').  From the prototype's
`techo-body-precheck'.  Pure."
  (let* ((title (plist-get value :title)) (body (plist-get value :body))
         (tags (plist-get value :tags))
         (object (techo-sync-request-object
                  (if base (list :machine 'upload :base base) (list :machine 'create))
                  value)))
    (cl-flet ((past (rule most size)
                (and (> size most) (list :rule rule :limit most :size size))))
      (cond ((not (techo-note-v7-p (plist-get value :id))) (list :rule 'id-not-v7))
            ((or (string-search "\0" title) (string-search "\0" body)) (list :rule 'nul))
            ((and (vectorp tags) (past 'tags-too-many techo-sync-tags-most (length tags))))
            ((and (vectorp tags)
                  (past 'tag-too-long techo-sync-tag-most
                        (apply #'max 0 (mapcar #'length tags)))))
            ((past 'title-too-long techo-sync-title-most (length title)))
            ((past 'body-too-large techo-sync-body-most
                   (string-bytes (encode-coding-string body 'utf-8 t))))
            ((past 'request-too-large techo-sync-request-most
                   (string-bytes (json-serialize object))))))))

;;;; A parent judged at the command (slice M3b3)

(defconst techo-sync-folders-above-most 63
  "The most folders a parent may have above it.
The guide, \"What a parent must be\": \"a parent may have at most 63
folders above it\".")

(defconst techo-sync-parent-rules
  '(parent-loop parent-not-held parent-kind parent-trashed parent-too-deep)
  "The rules a hold names for a create's parent refused at the command.")

(defun techo-sync--folders-above (id view-of)
  "Return how many folders above node ID this client knows.
Each folder's parent is its projected one (`techo-queue-projected'),
read by VIEW-OF, a function of a node ID that gives its queue view or
nil; the climb ends at the top level, at a folder not held here, or
at one met before.  Pure, given VIEW-OF."
  (let ((count 0) (seen (list id))
        (above (plist-get (techo-queue-projected (funcall view-of id)) :parent)))
    (while (and above (not (member above seen)) (funcall view-of above))
      (push above seen)
      (setq count (1+ count)
            above (plist-get (techo-queue-projected (funcall view-of above)) :parent)))
    count))

(defun techo-sync--loop-p (id parent view-of)
  "Return non-nil when node ID is PARENT, or above it, in the projected tree.
Each folder's parent is its projected one, read by VIEW-OF, a function
of a node ID that gives its queue view or nil; the climb ends at the
top level, at a folder not held here, or at one met before.  The
queue's `techo-queue--loop-p', on the shell's views.  Pure, given
VIEW-OF."
  (let ((node parent) (seen nil) (loop nil))
    (while (and node (not loop) (not (member node seen)))
      (if (equal node id)
          (setq loop t)
        (push node seen)
        (let ((view (funcall view-of node)))
          (setq node (and view (plist-get (techo-queue-projected view) :parent))))))
    loop))

(defun techo-sync-parent-refusal (kind parent view-of &optional id)
  "Return why node ID, of KIND, may not be made under PARENT here, or nil.
Operations.md C, pre-checks at the command, in this order: the parent
is the node itself, or below it in the tree this client knows, so the
create would wait on itself (`techo-sync--loop-p'), `parent-loop'; it
is not a Project or Journal synced here, or is lost (the owner's
decision O4), `parent-not-held'; it cannot hold KIND, a Journal
holding Notes only and a Note nothing (the guide, \"Folders\"),
`parent-kind'; it is in the server's trash as this client knows it,
its projected state (O2), `parent-trashed'; it has more than
`techo-sync-folders-above-most' folders above it among those this
client knows, `parent-too-deep'.  PARENT nil, the top level, refuses
nothing.  VIEW-OF, a function of a node ID, gives that node's queue
view, or nil when none is held here (`techo-sync--node-view').
Pure, given VIEW-OF."
  (when parent
    (let ((folder (funcall view-of parent)))
      (cond ((and id (techo-sync--loop-p id parent view-of)) 'parent-loop)
            ((or (null folder) (techo-queue-lost-p parent nil (list :records (list folder))))
             'parent-not-held)
            ((not (member kind (cdr (assoc (plist-get folder :kind) techo-queue-holds))))
             'parent-kind)
            ((techo-sync--trashed-view-p folder) 'parent-trashed)
            ((> (techo-sync--folders-above parent view-of) techo-sync-folders-above-most)
             'parent-too-deep)))))

(defun techo-sync--parent-chosen-p (record)
  "Return non-nil when RECORD's create will send its latest save's parent.
A create neither answered nor frozen: its parent is still the latest
save's to choose, a change of it folded into the create (the owner's
decision O7).  Pure."
  (and (eq (plist-get record :machine) 'create)
       (null (plist-get record :base)) (null (plist-get record :frozen))))

(defun techo-sync--parent-held (record value)
  "Return the hold of RECORD's save VALUE for its parent, or nil.
Judged when RECORD's create will send VALUE's parent
\(`techo-sync--parent-chosen-p'), or when VALUE asks for a move of
RECORD's node (`techo-sync--move-wanted', slice M3b4a), by
`techo-sync-parent-refusal' on the
records held here: (:rule RULE :parent ID :name NAME), with what the
words need, the parent's kind and VALUE's for `parent-kind', the
count and the most for `parent-too-deep'.  Reads the store."
  (let ((parent (plist-get value :parent)))
    (when (and parent (or (techo-sync--parent-chosen-p record)
                          ;; A move the save asks for (slice M3b4a).
                          (techo-sync--move-wanted
                           (thread-first (copy-sequence record)
                                         (plist-put :save value)
                                         (plist-put :prechecked nil)))))
      (let ((rule (techo-sync-parent-refusal (plist-get value :kind) parent
                                             #'techo-sync--node-view (plist-get value :id))))
        (when rule
          (append (list :rule rule :parent parent :name (techo-sync--parent-name parent))
                  (pcase rule
                    ('parent-kind (list :kind (plist-get value :kind)
                                        :holder (plist-get (techo-sync--node-view parent) :kind)))
                    ('parent-too-deep
                     (list :limit techo-sync-folders-above-most
                           :size (techo-sync--folders-above parent #'techo-sync--node-view))))))))))

(defun techo-sync--parent-rule-p (held)
  "Return non-nil when HELD, a save's hold, is for its parent (slice M3b3)."
  (memq (plist-get held :rule) techo-sync-parent-rules))

(defun techo-sync--hold-tail (held)
  "Return what ends HELD, a save's hold, in words: a save within it.  Pure."
  (if (techo-sync--parent-rule-p held)
      "no save of it is sent till one names a parent it can go in, or none"
    "no save of it is sent till one is within that limit"))

(defun techo-sync--limit-words (held)
  "Return HELD, a limit `techo-sync-precheck' names, in words for the person.
What of the Note passes which limit, and by how much; or, for a
parent refused at the command (slice M3b3), why.  Pure."
  (let ((size (plist-get held :size)) (most (plist-get held :limit))
        (name (plist-get held :name)))
    (pcase (plist-get held :rule)
      ('parent-loop (format "its parent, %s, is itself or a folder inside it" name))
      ('parent-not-held (format "its parent, %s, is not a Project or Journal synced here" name))
      ('parent-kind (format "its parent, %s, is a %s, which cannot hold a %s" name
                            (or (plist-get held :holder) "node of no kind") (plist-get held :kind)))
      ('parent-trashed (techo-sync-refusal-words 'parent-trashed name))
      ('parent-too-deep (format "its parent, %s, has %d folders above it, more than the \
server's %d" name size most))
      ('title-too-long (format "its title is %d characters, more than the server's %d" size most))
      ('body-too-large (format "its body is %d bytes, more than the server's %d" size most))
      ('request-too-large (format "its request is %d bytes, more than the server's %d" size most))
      ('tags-too-many (format "it has %d tags, more than the server's %d" size most))
      ('tag-too-long (format "a tag of it is %d characters, more than the server's %d" size most))
      ('id-not-v7 "its ID is not a version 7 UUID")
      ('nul "its title or body holds the character U+0000"))))

(defun techo-sync--held-words (record held)
  "Return the words told when RECORD's save is held for HELD, a limit.
The Note's name, the limit and the size, and that no save of it goes
till one is within that limit.  Pure."
  (format "%s is saved here but not sent: %s.  %s" (techo-sync--name record)
          (techo-sync--limit-words held)
          (let ((tail (techo-sync--hold-tail held)))
            (concat (upcase (substring tail 0 1)) (substring tail 1)))))

(defun techo-sync-precheck-hold (record)
  "Return the limit RECORD's latest save is held for, while it stands; or nil.
A save past a limit (`techo-sync-precheck') is taken and kept, never
sent (the owner's decision 7): the record's `:prechecked' names the
limit, the size and the hash of the bytes it was judged on.  It stands
while the record's `:hash' is that hash: a later save is judged again,
and a write of another version, a merge or an undo makes other bytes,
which are judged when they would be sent (`techo-sync--freeze-held')."
  (let ((held (plist-get record :prechecked)))
    (and held (equal (plist-get held :hash) (plist-get record :hash)) held)))

(defun techo-sync--held-again (record)
  "Return RECORD with a hold that stands judged again on the base it has now.
A save judged as a create, or on a base a step has since moved, may
be within every limit as it would now be sent: the hold goes.  Or its
size is another: the hold says so.  RECORD with no hold standing is
returned as it is, and so is one for its parent (slice M3b3).  Pure."
  (if (or (not (techo-sync-precheck-hold record))
          ;; A parent is judged at a save only: an untrash or a create
          ;; answered sends nothing by itself (the owner's decision O2).
          (techo-sync--parent-rule-p (techo-sync-precheck-hold record)))
      record
    (let ((held (techo-sync-precheck (plist-get record :save) (techo-sync--save-base record))))
      (plist-put record :prechecked
                 (and held (append held (list :hash (plist-get record :hash))))))))

(defun techo-sync--save-base (record)
  "Return the base of a write of RECORD's latest save: nil for a create."
  (and (eq (plist-get record :machine) 'upload) (plist-get record :base)))

(defun techo-sync--prechecked (record value)
  "Return RECORD, its latest save VALUE, with the hold that save has.
VALUE past a limit (`techo-sync-precheck', on the record's base) holds
it: `:prechecked', with the record's `:hash', and the person is told,
once for each save; else no hold.  So does a parent its create cannot
be made under, refused at the command (`techo-sync--parent-held',
slice M3b3): judged at each save, never by itself.  RECORD is not
changed."
  (let ((held (or (techo-sync-precheck value (techo-sync--save-base record))
                  (techo-sync--parent-held record value))))
    (when held (techo-sync--log 'refused "%s" (techo-sync--held-words record held)))
    (plist-put (copy-sequence record) :prechecked
               (and held (append held (list :hash (plist-get record :hash)))))))

(defun techo-sync--freeze-held (id record event)
  "Hold node ID's latest save, RECORD's, if EVENT would freeze it past a limit.
An upload's dispatch from `idle' freezes the latest save into a
replace: judged again on the base it goes on top of now, which may
have moved since the save.  Held, the record keeps the hold
\(`techo-sync-precheck-hold'), the person is told, and nothing is
sent.  Return non-nil when held.  A create's freeze, from `queued', is
not judged again: a create depends on no base, and every save of it
was judged as it was taken (slice M3a1, round 2)."
  (when (and (eq event 'dispatch) (eq (plist-get record :state) 'idle))
    (let ((held (techo-sync-precheck (plist-get record :save) (techo-sync--save-base record))))
      (when held
        (techo-store-put-record techo-sync--store id
                                (plist-put record :prechecked
                                           (append held (list :hash (plist-get record :hash)))))
        (techo-sync--log 'refused "%s" (techo-sync--held-words record held))
        t))))

(defun techo-sync-get-request (id)
  "Return the read of node ID's head: the restore mark's read of its node."
  (techo-http-make-request "GET" (techo-sync--url (concat "/v1/nodes/" id)) nil nil))

(defun techo-sync-revision-request (id revision)
  "Return the read of node ID's copy at REVISION: a write of ours read back.
The guide, \"What comes back\": our own write is at
`GET /v1/nodes/{id}/revisions/{revision}' for a create and a replace."
  (techo-http-make-request "GET" (techo-sync--url (format "/v1/nodes/%s/revisions/%d" id revision))
                           nil nil))

(defun techo-sync-lookup-request (rid)
  "Return the lookup of the request ID RID: did it land, and where?"
  (techo-http-make-request "GET" (techo-sync--url (concat "/v1/requests/" rid))
                           nil nil))

(defun techo-sync-sync-request ()
  "Return the sync's own read: where the feed ends, with the database's mark.
A changes answer shows the mark (the guide, \"The restore mark\")."
  (techo-http-make-request "GET" (techo-sync--url "/v1/changes/latest") nil nil))

(defun techo-sync-page-request (cursor limit)
  "Return the feed's page after CURSOR, LIMIT items at most."
  (techo-http-make-request
   "GET" (techo-sync--url "/v1/changes" `((after ,cursor) (limit ,limit)))
   nil nil))

;;;; The client-wide wait (slice M2c2): pure parts

(defun techo-sync-failure (answer)
  "Return in words why ANSWER is a failure of the server's; else nil.
Any 5xx, a 429, and no answer at all: a timeout, a connection refused,
any error of the transport but the client's own refusal to send
\(`refused'), which never reached the server."
  (let ((status (plist-get answer :status)) (lost (plist-get answer :error)))
    (cond ((eq lost 'refused) nil)
          (lost (let ((detail (plist-get answer :detail)))
                  (format "no answer from the server (%s%s)" lost
                          (if (and (stringp detail) (not (string-empty-p detail)))
                              (concat ": " detail)
                            ""))))
          ((and (integerp status) (or (= status 429) (<= 500 status 599)))
           (let ((code (alist-get 'code (techo-sync--json answer))))
             (format "the server answered %d%s" status
                     (if (stringp code) (concat " " code) "")))))))

(defun techo-sync-down-after (down answer now jitter)
  "Return the client-wide wait after ANSWER, a failure (`techo-sync-failure').
DOWN is the wait before it, or nil; NOW is when ANSWER came, in
seconds; JITTER is a fraction from 0 to 1.  The failures go up by one.
The client's own wait is `techo-sync-backoff', doubled for each failure
after the first, times 1 + JITTER/4, and at most
`techo-sync-backoff-most' (nil: no most).  A first wait not above 0
counts as 1 s, and a most not above 0 as the first wait: the wait is
never none.  A `Retry-After' of whole seconds (`techo-sync-retry-after':
a date is none) is a floor on it, times 1 + JITTER/4 too, at most
`techo-sync-login-wait-most'.  Return (:fails N :until TIME :wait
SECONDS :floor TIME :why WORDS): :floor is when that floor passes, nil
with none; WORDS say why, as `techo-sync-failure' does, and what wait
the server asked for.  Pure but for the two options it reads."
  (let* ((fails (1+ (or (plist-get down :fails) 0)))
         (first (if (> techo-sync-backoff 0) techo-sync-backoff 1))
         (most (and techo-sync-backoff-most
                    (if (> techo-sync-backoff-most 0) techo-sync-backoff-most first)))
         (stretch (+ 1 (/ jitter 4.0)))
         (doubled (* first (expt 2 (min 30 (1- fails)))))
         (jittered (* doubled stretch))
         (own (min (or most jittered) jittered))
         (asked (techo-sync-retry-after (techo-http-header answer "retry-after")))
         (held (and asked (min techo-sync-login-wait-most (* asked stretch))))
         (wait (max own (or held 0)))
         (why (techo-sync-failure answer)))
    (list :fails fails
          :until (+ now wait)
          :wait wait
          :floor (and held (+ now held))
          :why (if asked (format "%s and asked Techo to wait %d s" why asked) why))))

(defun techo-sync-down-p (down now)
  "Return non-nil while the client-wide wait DOWN is still on at NOW.
Nothing is sent then.  Once it ends only the probe goes; once a probe
was answered (:until nil) the wait holds nothing back."
  (let ((until (plist-get down :until)))
    (and until (< now until))))

(defun techo-sync-down-words (down now &optional signed-out)
  "Return the client-wide wait DOWN at NOW in words for the person; or nil.
Why, and till when; once it ended, that the server is tried again.
SIGNED-OUT non-nil: that it is tried again after a login.  Nil once a
probe was answered: it holds nothing back."
  (cond ((null (plist-get down :until)) nil)
        (signed-out
         (format "%s: the server is tried again after you log in" (plist-get down :why)))
        ((techo-sync-down-p down now)
         (format "%s: nothing is sent till %s, then one request tries the server again"
                 (plist-get down :why) (format-time-string "%T" (plist-get down :until))))
        (t (format "%s: one request tries the server again now" (plist-get down :why)))))

;;;; Answers to events

(defun techo-sync-answer-event (machine kind answer &optional rid)
  "Return the event ANSWER is for MACHINE, to a request of KIND; nil if none.
KIND is `create', `put', `get' (the node read again), `getrev' (a
write of ours read back, slice M3b1) or `lookup'; RID is the request
ID a create or a PUT carried.  A lost answer (a
timeout, a broken connection, nothing sent) is `restart' for the
create machine and `recover' for the upload machine, the models' one
event for a timeout or a restart; a 5xx is `fault', and to a node
read or a lookup so is any 5xx or a 429 (`techo-sync-failure', slice
M2c2): the server failing, never a reason to stop.  So is an answer
that is not Techo's word (the guide, \"The echo\"): one to a create
or a PUT that does not carry RID back, a 401 aside, and a lookup's 404
whose code is not `unknown_request'.  The request goes again within
its budget, as after a 5xx.  A 413 that does not carry RID back has
no event: past a size limit, the server's or a proxy's, it is neither
Techo's refusal nor a request in doubt, and the Note stops on it
\(`techo-sync--note-answer').  A 412 whose code is `restored' is
`restored'.  A request the transport refused to send has no event."
  (let ((status (plist-get answer :status))
        (code (alist-get 'code (techo-sync--json answer))))
    (cond ((eq (plist-get answer :error) 'refused) nil)
          ((plist-get answer :error)
           (if (eq machine 'create) 'restart 'recover))
          ((eq kind 'lookup)
           (pcase status
             (200 'found)
             (404 (if (equal code "unknown_request") 'not-so-far 'fault))
             (401 'unauthorized)
             ((guard (techo-sync-failure answer)) 'fault)))
          ((memq kind '(get getrev))
           (pcase status
             (200 (if (eq kind 'get) 'head 'revision))
             (404 'not-found)
             (401 'unauthorized)
             ((guard (techo-sync-failure answer)) 'fault)))
          ((eql status 401) 'unauthorized)
          ((not (techo-sync--echo-p answer rid)) (and (not (eql status 413)) 'fault))
          (t (pcase status
               (201 (and (eq kind 'create) 'created))
               (200 (cond ((equal (techo-http-header answer "techo-replayed")
                                  "true")
                           'replayed)
                          ((eq kind 'put) 'applied)))
               (412 (if (techo-http-restored-p answer) 'restored
                      'precondition-failed))
               (400 'refused)
               (409 (if (equal code "request_id_reused") 'request-id-reused
                      'refused))
               (413 'too-large)
               (404 'not-found)
               ((or 500 503 504) 'fault))))))

(defun techo-sync--unechoed-p (event answer kind)
  "Return non-nil when ANSWER, EVENT to a request of KIND, lacked the echo.
An answer to a create or a PUT that `techo-sync-answer-event' made a
`fault' for want of its request ID: not a 5xx, which carries none on
any server.  The record counts them (`:unechoed'), so a stall can say
why its budget went (`techo-sync--why')."
  (and (eq event 'fault) (memq kind '(create put))
       (not (memq (plist-get answer :status) '(nil 500 503 504)))))

(defun techo-sync--may-have-applied-p (event answer kind)
  "Return non-nil when ANSWER, EVENT to a request of KIND, may have applied.
A 500 or a 504; and an answer to a create or a PUT that is not
Techo's word, which `techo-sync-answer-event' makes a `fault' (a 503
aside): what the server did with the request is not known."
  (let ((status (plist-get answer :status)))
    (or (memq status '(500 504))
        (and (eq event 'fault) (memq kind '(create put)) status
             (not (eql status 503))))))

(defun techo-sync--answer-node (event json)
  "Return the node in an answer JSON to EVENT, as a plist, or nil."
  (if (memq event '(replayed found))
      (techo-sync--node (alist-get 'node json))
    (techo-sync--node json)))

;;;; The restore mark's facts, from the sync record and the answer

(defun techo-sync--context-sync (context)
  "Return the sync record CONTEXT carries, or that of a client with no mark."
  (or (plist-get context :sync) techo-store-fresh-sync))

(defun techo-sync-sync-answer-facts (sync answer unmarked-restored)
  "Return the sync table's facts for ANSWER, any answer a node takes.
SYNC is the client's sync record before it.  UNMARKED-RESTORED is the
node's judgement of a 412 `restored' showing no mark: a sign of a
restore with no mark to read.  `mark-old': the answer shows a mark
left behind; `mark-new': another than the one synced to, or any while
none is held.  From the record and the answer alone."
  (let ((mark (techo-http-mark answer)))
    (cond (unmarked-restored '(unmarked-restored))
          ((null mark) nil)
          ((member mark (plist-get sync :left)) '(mark-old))
          ((not (equal mark (plist-get sync :synced))) '(mark-new)))))

(defun techo-sync-sync-read-facts (sync answer round)
  "Return the sync table's facts for ANSWER to the sync's own read of ROUND.
SYNC is the client's sync record.  A 401; a fault, or no mark shown; a
read of an earlier round than the sync now due; the first mark, none
being held; the mark synced to.  A restore has none of these."
  (let ((mark (techo-http-mark answer)))
    (cond ((eql (plist-get answer :status) 401) '(unauthorized))
          ((not (and (eql (plist-get answer :status) 200) mark)) '(mark-none))
          ((not (eql round (plist-get sync :round))) '(other-round))
          ((null (plist-get sync :synced)) '(mark-first))
          ((equal mark (plist-get sync :synced)) '(mark-same)))))

(defun techo-sync-sync-dispatch-facts (sync)
  "Return the sync table's facts for the sync's own read, about to go.
SYNC is the client's sync record.  `budget-spent': the reads sent since
the sync fell due or was resumed reach the attempt budget, so the read
goes no more and the sync stalls."
  (and (>= (or (plist-get sync :sends) 0) techo-sync-attempt-budget)
       '(budget-spent)))

(defun techo-sync-unmarked-restored-p (record sync answer event)
  "Return non-nil when ANSWER, to EVENT on RECORD, is a sign of a restore.
A 412 `restored' showing no mark is one when the copy carried the mark
synced to, SYNC's: a create's always, a PUT's when its base was read
under that mark.  The Note's judgement, which the sync takes as
`unmarked-restored' (`techo-sync-sync-answer-facts')."
  (and (eq event 'restored) (null (techo-http-mark answer))
       (or (eq (plist-get record :machine) 'create)
           (equal (plist-get record :base-mark) (plist-get sync :synced)))))

(defun techo-sync-marks-left (sync mark)
  "Return the mark list left behind once the sync's read showed MARK, sorted.
SYNC is the record before: the mark the answer that brought the sync
showed and the mark synced to join the marks left, less MARK, the
database's now.  One rule for the first mark, the same and a restore."
  (sort (delete-dups
         (seq-remove (lambda (m) (or (null m) (eq m :unshown) (equal m mark)))
                     (append (list (plist-get sync :suspect) (plist-get sync :synced))
                             (plist-get sync :left))))
        #'string<))

(defun techo-sync--note-mark-facts (sync answer event)
  "Return a Note's mark facts for ANSWER to EVENT, with the sync record SYNC.
`syncing' while a sync is due or stalled; `mark-old' and `mark-new' as
for the sync; `mark-none' for a 412 `restored' that shows no mark."
  (let ((mark (techo-http-mark answer)) (facts nil))
    (when (plist-get sync :suspect) (push 'syncing facts))
    (cond ((null mark))
          ((member mark (plist-get sync :left)) (push 'mark-old facts))
          ((not (equal mark (plist-get sync :synced))) (push 'mark-new facts)))
    (when (and (eq event 'restored) (null mark)) (push 'mark-none facts))
    (nreverse facts)))

(defun techo-sync-set-aside-p (sync answer event)
  "Return non-nil when ANSWER, to EVENT, is set aside for its restore mark.
SYNC is the client's sync record before it.  Rules 3 and 4, before
anything else, as the models' `judge_mark': a sync due, a mark left
behind or another mark (`techo-sync--note-mark-facts') sets the answer
aside, its request still out."
  (cl-intersection '(syncing mark-old mark-new)
                   (techo-sync--note-mark-facts sync answer event)))

(defun techo-sync--as-it-was-p (was head)
  "Return non-nil when HEAD is the node WAS as it was when the write was made.
The same revision and everything else a read shows: kind, content,
state, parent, tags and props (the guide, rule 5)."
  (and was head
       (cl-every (lambda (key) (equal (plist-get was key) (plist-get head key)))
                 '(:revision :kind :title :body :content-type :state :parent
                             :tags :props))))

;;;; Decide: after a final 412, the head against the save (slice M2b3)

(defun techo-sync--merge-scalar (base local remote)
  "Return (VALUE) for one value merged three ways, or nil when both changed it.
BASE, LOCAL and REMOTE are compared with `equal': a side unchanged
takes the other; the same change on both sides is taken once."
  (cond ((equal local base) (list remote))
        ((or (equal remote base) (equal local remote)) (list local))))

(defun techo-sync--merge-tags (base local remote ack)
  "Return (TAGS) for the tags merged three ways, or nil when both changed them.
BASE and REMOTE are stored tags, LOCAL the save's raw ones, or `:keep'
when the file has none: then the server keeps its own, and so does the
merge.  ACK is the tag acknowledgment, which names raw tags the server
stores in another form (`techo-sync--effective-tags').  Unchanged
locally, the merge takes REMOTE's stored tags; else, REMOTE unchanged
or changed alike, LOCAL's raw ones.  Each compared as a set."
  (let ((effective (techo-sync--effective-tags local base ack)))
    (cond ((eq local :keep) (list :keep))
          ((techo-sync--same-raw effective base) (list remote))
          ((or (techo-sync--same-raw remote base) (techo-sync--same-raw effective remote))
           (list local)))))

(defun techo-sync--merge-body (base local remote)
  "Return the body LOCAL and REMOTE make from BASE, as `techo-note-merge-body'.
A side unchanged takes the other, and the same change on both sides
is taken once, with no hunks; else the lines merge."
  (let ((one (techo-sync--merge-scalar base local remote)))
    (if one (list :merged (car one) :hunks nil)
      (techo-note-merge-body base local remote))))

(defun techo-sync-decide (base save head ack &optional expected parents statuses)
  "Return Decide's judgement of the latest SAVE against HEAD, a 412's node read.
BASE is the node to merge from: the one the request was made from,
its revision the one expected, or a write of ours found landed and
read back.  EXPECTED is the revision the 412 refused, BASE's by
default.  ACK is the tag acknowledgment.  PARENTS, when given, count
as BASE's parent for the parent field, the person having chosen in a
review `parent' (slice M3b4b, `techo-sync--rebased-parent'); STATUSES
as BASE's status, the person having chosen in a review `status'
\(slice M3c7, `techo-sync--rebased-status').  The
upload table's exclusive
facts of a decision, as the models' `decide', with what goes with
each, as a plist (`techo-sync-head-past-p' the first):

  (:fact fault)          HEAD is at or below EXPECTED: no answer to
                         decide on, for a 412 said the server held a
                         revision past it.
  (:fact life-changed)   HEAD is under another parent than BASE, and
                         SAVE names a third: a parent change of the
                         file's own that no replace can send, and no
                         move is built (M3b4): a hand-off, a stop.
                         A Note's one step, its content's replace,
                         sets neither the state nor the parent, so
                         the queue's rebase (`techo-queue-rebase',
                         operations.md D, slices M3a4 and M3b3b)
                         keeps it on any head: HEAD archived or
                         trashed is decided as any other, and HEAD
                         under another parent too, its parent taken
                         (`techo-sync--rebased-parent').
  (:fact merge-conflict :reason status)
                         a Task's status changed on both sides, to
                         two others: SAVE's keyword shows one, HEAD
                         another, neither BASE's (operations.md D, the
                         review `status', slice M3c7).
  (:fact merge-conflict :reason content-type)
                         HEAD's content type is not BASE's: what its
                         body is changed, which no merge decides
                         (slice M3a1).
  (:fact merge-conflict :reason R ...)
                         both sides changed the same body lines
                         (`prose', with the merge's :hunks, or
                         :too-large and the cells it needed), the tags
                         (`tags'), the title (`title'), the TECHO_AT
                         (`at', slice M3a1), or a Task's `deadline' or
                         `scheduled' (slice M3c5), first found in that
                         order.
  (:fact merge-kept :merged SAVE)
                         the merge is SAVE as it is: the server holds
                         nothing the save lacks, its parent included.
  (:fact merge-changes :merged V :hunks H)
                         V is SAVE with the merged body, title, tags
                         and TECHO_AT, or a Task's dates and its
                         status rebased (`techo-sync--merged-props'), under
                         the parent the rebase
                         gives, HEAD's; H the body's hunks, nil when
                         one side alone changed it.  So it is for SAVE
                         as it is under another parent than its own:
                         the file's TECHO_PARENT is to follow.

The body merges line by line (`techo-note-merge-body') when both
sides changed it; the title, the TECHO_AT and a Task's `deadline' and
`scheduled' each as one value; a Task's status is HEAD's, but for
a change of the person's HEAD left alone, which stays SAVE's, and a
change on both sides to two others, which is for a person to decide
\(`techo-sync--rebased-status'); the tags as a set, a change on both
sides being for a person to decide (`techo-sync--merge-tags').  Pure."
  (if (not (techo-sync-head-past-p (or expected (plist-get base :revision)) head))
      '(:fact fault)
    (let ((status (techo-sync--rebased-status save head base statuses))
          (body (techo-sync--merge-body (plist-get base :body) (plist-get save :body)
                                        (plist-get head :body)))
          (tags (techo-sync--merge-tags (plist-get base :tags) (plist-get save :tags)
                                        (plist-get head :tags) ack))
          (title (techo-sync--merge-scalar (plist-get base :title) (plist-get save :title)
                                           (plist-get head :title)))
          (at (techo-sync--merge-scalar (techo-sync--at base) (techo-sync--at save)
                                        (techo-sync--at head)))
          ;; A Task's dates, each one value as TECHO_AT is (slice M3c5).
          (deadline (techo-sync--merge-scalar (car (techo-sync--dates base))
                                              (car (techo-sync--dates save))
                                              (car (techo-sync--dates head))))
          (scheduled (techo-sync--merge-scalar (cadr (techo-sync--dates base))
                                               (cadr (techo-sync--dates save))
                                               (cadr (techo-sync--dates head))))
          (parent (techo-sync--rebased-parent base save head parents)))
      (cond
       ;; A parent change of the file's own the head does not share: no
       ;; replace sends it, and no move is built (M3b4).
       ((null parent) '(:fact life-changed))
       ;; Both sides changed a Task's status, each to another (slice M3c7).
       ((null status) '(:fact merge-conflict :reason status))
       ((not (equal (plist-get head :content-type) (plist-get base :content-type)))
        '(:fact merge-conflict :reason content-type))
       ((plist-get body :too-large)
        (list :fact 'merge-conflict :reason 'prose :too-large (plist-get body :too-large)))
       ((plist-get body :conflict)
        (list :fact 'merge-conflict :reason 'prose :hunks (plist-get body :conflict)))
       ((null tags) '(:fact merge-conflict :reason tags))
       ((null title) '(:fact merge-conflict :reason title))
       ((null at) '(:fact merge-conflict :reason at))
       ((null deadline) '(:fact merge-conflict :reason deadline))
       ((null scheduled) '(:fact merge-conflict :reason scheduled))
       ((and (equal (plist-get body :merged) (plist-get save :body))
             (equal (car title) (plist-get save :title))
             (equal (car at) (techo-sync--at save))
             (equal (list (car deadline) (car scheduled)) (techo-sync--dates save))
             ;; A Task's status is the head's: no step of ours sets it.
             (equal (car status) (and (car status) (or (car (techo-sync--finished save)) "TODO")))
             (techo-sync--same-raw
              (techo-sync--effective-tags (car tags) (plist-get head :tags) ack)
              (techo-sync--effective-tags (plist-get save :tags) (plist-get head :tags) ack))
             ;; A file to be filed elsewhere is no file kept as it is.
             (equal (car parent) (plist-get save :parent)))
        (list :fact 'merge-kept :merged save))
       (t (let ((merged (thread-first (copy-sequence save)
                                      (plist-put :body (plist-get body :merged))
                                      (plist-put :title (car title))
                                      (plist-put :tags (car tags))
                                      (plist-put :props (techo-sync--merged-props
                                                         save head base (car at) (car deadline)
                                                         (car scheduled) (car status))))))
            (list :fact 'merge-changes
                  :merged (if (equal (car parent) (plist-get save :parent))
                              merged
                            (techo-sync--with-parent merged (car parent)))
                  :hunks (plist-get body :hunks))))))))

(defun techo-sync--rebased-status (save head base &optional statuses)
  "Return (STATUS), a merge's of the Task SAVE with HEAD; nil when both changed it.
Operations.md D, the status rebase from BASE (slice M3c6's review): K,
SAVE's status, its keyword's; B, BASE's; V, HEAD's, TODO when it names
none.  STATUSES, when given, stand for B: the person's choice in a
review `status' (slice M3c7, `techo-sync--status-resolved'), as
`techo-sync--rebased-parent' takes a parent's.  V B, the other side's
status left alone: K, the person's change, if any, stays, and its
step goes on the head's revision once the merge is sent.  K B, no
change of the person's, or K V, both made it: V, the step done.  Any
other: nil, both sides changed it, each to another, which is for the
person to choose, the review `status'.  (nil) for SAVE no Task.
Pure."
  (if (not (equal (plist-get save :kind) "task"))
      (list nil)
    (let ((k (or (car (techo-sync--finished save)) "TODO"))
          (was (or statuses (list (or (alist-get 'status (plist-get base :props)) "TODO"))))
          (v (or (alist-get 'status (plist-get head :props)) "TODO")))
      (cond ((member v was) (list k))
            ((or (member k was) (equal k v)) (list v))))))

(defun techo-sync--merged-props (save head base at deadline scheduled &optional status)
  "Return the props of SAVE merged with HEAD: AT, or a Task's own.
A Task's are its STATUS, rebased from BASE (`techo-sync--rebased-status',
worked out here when not given), then DEADLINE and SCHEDULED when it
has them, as its projection
orders them (slice M3c5); `closed' is the server's.  A SAVE that names
no status leaves out one that only repeats the default, TODO, as the
guide's Techo keeps none (\"Props, by kind\").  Any other kind's, `at'
when AT is a When.  Pure."
  (if (equal (plist-get save :kind) "task")
      (let ((status (or status (car (techo-sync--rebased-status save head base)))))
        (append (and (or (assq 'status (plist-get save :props)) (not (equal status "TODO")))
                     (list (cons 'status status)))
                (and deadline (list (cons 'deadline deadline)))
                (and scheduled (list (cons 'scheduled scheduled)))))
    (and at (list (cons 'at at)))))

(defun techo-sync--rebased-parent (base save head &optional parents)
  "Return (PARENT), the parent the rebase gives the latest SAVE; or nil.
Operations.md D for the parent, a scalar a Note's replace never sets
\(slice M3b3b): BASE is the node the request was made from, HEAD the
server's now, and SAVE the file's.  HEAD under BASE's parent: SAVE's
parent stands, as before.  HEAD under another, and SAVE under BASE's,
no parent change of the file's own: \"with no step on the field, the
head's value is taken\", HEAD's.  SAVE under HEAD's already: the change
is made, HEAD's.  SAVE under a third: nil, a change of the file's own
that only a move could send (M3b4): both moved it, a review `parent'.
PARENTS, when given, stand for BASE's parent: the person's choice in
that review (slice M3b4b, `techo-sync--parent-resolved').  Keeping the
file, the server's parent then and BASE's own both count, so HEAD
under either lets SAVE's stand; taking the server's, that parent
alone, so HEAD elsewhere since is taken.  PARENT nil is the top level.
Pure."
  (let ((was (or parents (list (plist-get base :parent)))) (now (plist-get head :parent))
        (mine (plist-get save :parent)))
    (cond ((member now was) (list mine))
          ((or (member mine was) (equal mine now)) (list now)))))

(defun techo-sync--with-parent (value parent)
  "Return the Note VALUE under PARENT, as a file's projection has it.
Its `:parent' last, or none at the top level, PARENT nil
\(`techo-note-project').  Pure."
  (let ((out nil))
    (cl-loop for (key field) on value by #'cddr
             unless (eq key :parent) do (setq out (nconc out (list key field))))
    (if parent (nconc out (list :parent parent)) out)))

;;;; Facts

(defconst techo-sync-computed-facts
  '((create live own given-up purged base-known at-revision
            parent-intended tags-acknowledged own-write budget-spent
            may-have-landed may-have-applied echo given-up-open holds-frozen
            other-open budget-left at-rest refused-differs frozen
            stage-creating stage-checking stage-fetching stage-looking
            mark-new mark-old mark-none syncing held asked-held no-node
            outcome-known life-changed meta-changed merge-conflict merge-kept)
    (upload live purged own given-up no-news at-revision refusal-cleared
            refusal-stands tags-acknowledged own-write echo holds-attempt
            given-up-landed budget-spent may-have-landed may-have-applied
            refused-differs ack-kept pending frozen at-rest stage-waiting
            stage-checking stage-fetching stage-looking given-up-open
            held-open held-never asked mark-new mark-old mark-none syncing
            base-mark-stale held as-it-was asked-held given-up-none
            life-changed merge-conflict merge-kept merge-changes))
  "The facts the shell computes, by machine, named as the tables name them.
The facts of a merge (`life-changed', `merge-conflict', `merge-kept',
`merge-changes', and `refusal-stands' after a merge) are the upload's
Decide on a head read after a final 412, and its `apply' (slice M2b3,
`techo-sync-decide'), and on that head after the give-up rule's lookups (M2b5);
a request held back after a restore is reviewed, never merged
\(`techo-sync--decision').  A create's (`life-changed', `meta-changed',
`merge-conflict', `merge-kept') are its Decide on the head read after
revision 1 of a create of ours (slice M3b1, `techo-sync--create-decide').
Everywhere else they do not hold, and a row's negation of them is
true.")

(defun techo-sync--echo-p (answer rid)
  "Return non-nil when ANSWER carries RID back as `Techo-Request-Id'."
  (and rid (equal (techo-http-header answer "techo-request-id") rid)))

(defun techo-sync--read-echo-p (event answer rid)
  "Return non-nil when ANSWER to EVENT carries RID back, and it is read.
The guide: read nothing from an echo on a 401; the models' 401 never
carries one."
  (and (not (eq event 'unauthorized)) (techo-sync--echo-p answer rid)))

(defun techo-sync--live-p (record context)
  "Return non-nil when CONTEXT's answer is to RECORD's latest request.
The token is the one the latest send took (`:live'), as the models'
`live' is: a save between the send and the answer leaves it."
  (and (plist-get context :token)
       (eql (plist-get context :token) (plist-get record :live))))

(defun techo-sync--create-facts (record event context)
  "Return the facts for EVENT on the create RECORD.
As `.plans/machine_traces.py' names them.  CONTEXT is the event's data,
its `:sync' the client's sync record before the event."
  (let* ((frozen (plist-get record :frozen)) (save (plist-get record :save))
         (sends (or (plist-get record :sends) 0))
         (sync (techo-sync--context-sync context))
         (answer (plist-get context :answer))
         (sent (plist-get context :rid-sent)) (rid (plist-get record :rid))
         (json (techo-sync--json answer))
         (node (techo-sync--answer-node event json))
         (given-up (plist-get record :given-up))
         (outcome (plist-get record :outcome))
         (open (seq-filter #'techo-sync--unsettled-p given-up))
         (facts nil))
    (cl-flet ((add (fact) (push fact facts)))
      (when (plist-get record :held) (add 'held))
      (pcase event
        ('save (when (and (plist-get record :refused)
                          (not (techo-sync--holds
                                (plist-get context :value)
                                (plist-get (plist-get record :refused) :value))))
                 (add 'refused-differs)))
        ((or 'dispatch 'restart)
         (when (and (eq event 'dispatch) (plist-get sync :suspect)) (add 'syncing))
         (when frozen
           (add 'frozen)
           ;; Every request of the frozen create counts, in every state:
           ;; its sends and its reads (the models' `issue').
           (when (>= sends techo-sync-attempt-budget) (add 'budget-spent)))
         (when (plist-get record :may-have-landed) (add 'may-have-landed)))
        ('resume (add (intern (format "stage-%s" (plist-get record :stage)))))
        ('restore-learned (when (and frozen rid) (add 'frozen)))
        ((guard answer)
         (dolist (fact (techo-sync--note-mark-facts sync answer event)) (add fact))
         (when (and (plist-get record :held) (eq (plist-get record :state) 'looking)
                    (null outcome) (null open))
           (add 'asked-held)
           (when (eq (plist-get record :head) 'none) (add 'no-node)))
         (when (techo-sync--live-p record context) (add 'live))
         (when (techo-sync--read-echo-p event answer sent) (add 'echo))
         (when open (add 'given-up-open))
         (when (and frozen (techo-sync--holds save frozen)) (add 'holds-frozen))
         (when (< sends (1- techo-sync-attempt-budget)) (add 'budget-left))
         (when (plist-get record :may-have-landed) (add 'may-have-landed))
         (when (techo-sync--may-have-applied-p event answer (plist-get context :kind))
           (add 'may-have-applied))
         (when (and outcome rid (equal (car outcome) rid)) (add 'own-write))
         (when (and (memq event '(created replayed head revision)) frozen node
                    (techo-sync--holds-tags-otherwise save frozen node))
           (add 'tags-acknowledged))
         (pcase event
           ('head
            ;; A decision on revision 1 known to be ours: the create's
            ;; Decide (slice M3b1, `techo-sync--create-decide'); a merge
            ;; that changes the save has no fact of its own.
            (when (and frozen outcome)
              (add 'outcome-known)
              (let ((fact (plist-get (techo-sync--decision record event context) :fact)))
                (when (memq fact '(life-changed meta-changed merge-conflict merge-kept))
                  (add fact)))))
           ((or 'created 'replayed)
            (when (and frozen rid (equal sent rid)) (add 'own))
            (when (cl-find sent given-up :key (lambda (g) (plist-get g :rid))
                           :test #'equal)
              (add 'given-up))
            (when (and outcome (cdr outcome) (plist-get record :base))
              (add 'base-known))
            (unless frozen (add 'at-rest))
            (if (eq event 'replayed)
                (cond ((null node) (add 'purged))
                      ((eql (plist-get node :revision) (alist-get 'revision json))
                       (add 'at-revision)))
              (when (equal (plist-get node :parent)
                           (plist-get (or frozen save) :parent))
                (add 'parent-intended))))
           ('found (unless node (add 'purged)))
           ('not-so-far
            (when (cl-find-if (lambda (g) (not (equal (plist-get g :rid)
                                                      (plist-get (car open) :rid))))
                              open)
              (add 'other-open)))))))
    (nreverse facts)))

(defun techo-sync--holds-tags-otherwise (save sent node)
  "Return (RAW . STORED) when NODE stored SENT's raw tags in another form.
Only while the latest SAVE still holds those raw tags, as the models'
`acknowledge' says; else nil."
  (let ((raw (plist-get sent :tags)))
    (and (vectorp raw) node
         (not (equal raw (plist-get node :tags)))
         (techo-sync--same-raw (plist-get save :tags) raw)
         (cons raw (plist-get node :tags)))))

(defun techo-sync--held-p (record base outcome ack)
  "Return non-nil when RECORD's refusal would stand on BASE with OUTCOME.
The models' `upload_held': the latest save is still the refused
request, which did not land, and is not BASE.  ACK is the tag
acknowledgment on BASE."
  (let ((refused (plist-get record :refused)))
    (and refused
         (techo-sync--holds (plist-get record :save) (plist-get refused :value) t)
         (not (and outcome (equal (car outcome) (plist-get refused :rid))))
         (not (techo-sync--at-base-p (plist-get record :save) base ack)))))

(defun techo-sync--upload-answer-facts (record event context)
  "Return the facts for the answer EVENT on the upload RECORD.
CONTEXT is the event's data.  As `upload_answer_facts' in
`.plans/machine_traces.py'."
  (let* ((attempt (plist-get record :attempt)) (save (plist-get record :save))
         (base (plist-get record :base)) (sends (or (plist-get record :sends) 0))
         (budget (and attempt (>= sends techo-sync-attempt-budget)))
         (answer (plist-get context :answer)) (sent (plist-get context :rid-sent))
         (json (techo-sync--json answer)) (given-up (plist-get record :given-up))
         (outcome (plist-get record :outcome)) (facts nil))
    (cl-flet ((add (fact) (push fact facts)))
      (when (and attempt (techo-sync--live-p record context)
                 (memq (plist-get record :state)
                       '(waiting checking fetching looking)))
        (add 'live))
      (when (techo-sync--read-echo-p event answer sent) (add 'echo))
      (when (plist-get record :may-have-landed) (add 'may-have-landed))
      (when (techo-sync--may-have-applied-p event answer (plist-get context :kind))
        (add 'may-have-applied))
      (when (and outcome attempt (equal (car outcome) (plist-get attempt :rid)))
        (add 'own-write))
      (if (memq event '(applied replayed))
          (let* ((node (techo-sync--answer-node event json))
                 (r (if (eq event 'applied) (plist-get node :revision)
                      (alist-get 'revision json)))
                 (own (and attempt (equal sent (plist-get attempt :rid))))
                 (kept (cl-find sent (plist-get record :kept)
                                :key (lambda (k) (plist-get k :rid)) :test #'equal))
                 (sender (if own (plist-get attempt :value)
                           (plist-get kept :value)))
                 (given (cl-find sent given-up :key (lambda (g) (plist-get g :rid))
                                 :test #'equal))
                 (version (if (eq event 'applied) node
                            (and node (eql (plist-get node :revision) r)
                                 (plist-put (copy-sequence node) :body
                                            (plist-get sender :body))))))
            (when (and version sender
                       (techo-sync--holds-tags-otherwise save sender version))
              (add 'tags-acknowledged))
            (if (null node)
                (add 'purged)
              (when own (add 'own))
              (when given (add 'given-up))
              (when (or (and base r (<= r (plist-get base :revision)))
                        (and (eq event 'replayed) (equal outcome (cons sent r))))
                (add 'no-news))
              (when (eql (plist-get node :revision) r) (add 'at-revision))
              (cond
               ((null attempt)
                (add 'at-rest)
                (if (eq event 'applied)
                    (let ((ack (and kept (techo-sync--holds-tags-otherwise
                                          save sender node)))
                          (refused (plist-get record :refused)))
                      (when (and refused
                                 (or (equal (plist-get refused :rid) sent)
                                     (techo-sync--at-base-p save node ack)))
                        (add 'refusal-cleared)))
                  (when (and kept version
                             (techo-sync--held-p
                              record version (cons sent r)
                              (techo-sync--holds-tags-otherwise save sender version)))
                    (add 'refusal-stands))))
               ((and own (not (memq 'no-news facts)))
                (if version
                    (when (techo-sync--held-p
                           record version (cons sent (plist-get version :revision))
                           (techo-sync--holds-tags-otherwise save sender version))
                      (add 'refusal-stands))
                  (when budget (add 'budget-spent))))
               ((and given (eq (plist-get record :state) 'looking))
                ;; Marked landed while the give-up rule looks: it settles
                ;; at once (slice M3b1, the models' `applied').
                (dolist (fact (techo-sync--settle-facts
                               record (techo-sync--marked record event context json)
                               (plist-get record :head)))
                  (add fact))))))
        (when (and attempt (techo-sync--holds save (plist-get attempt :value) t))
          (add 'holds-attempt))
        (when (cl-some (lambda (g) (natnump (plist-get g :landed))) given-up)
          (add 'given-up-landed))
        (dolist (fact (techo-sync--upload-read-facts record event context))
          (add fact))))
    (nreverse facts)))

(defun techo-sync--unsettled-p (given)
  "Return non-nil while the given-up ID GIVEN is not known to have landed.
Its lookup is still to ask (the give-up rule).  A store an earlier build
left may hold `unknown' where the lookup said `unknown_request' of a
copy sent with no mark: such an ID is asked again."
  (not (natnump (plist-get given :landed))))

(defun techo-sync--pending (given-up)
  "Return the first of GIVEN-UP not yet asked about.
The give-up rule asks it next."
  (cl-find-if #'techo-sync--unsettled-p given-up))

(defun techo-sync--settle-facts (record given-up head &optional sends decision)
  "Return the facts of the give-up rule's settle on RECORD.
GIVEN-UP and HEAD are as in the rule.  The models'
`upload_settle_facts': a given-up ID landed, one still to ask, the held
request's own lookup next, none; then, with a HEAD, the held request's
end, as it was, or else the decision on the true base,
DECISION, Decide's judgement of HEAD (`techo-sync--decision', its
facts `techo-sync--decision-facts').  SENDS counts the requests
against the budget, the record's by default."
  (let* ((attempt (plist-get record :attempt))
         (sends (or sends (plist-get record :sends) 0))
         (outcome (plist-get record :outcome))
         (held (plist-get record :held))
         (facts nil))
    (cl-flet ((add (fact) (push fact facts)))
      (when (and attempt (>= sends techo-sync-attempt-budget)) (add 'budget-spent))
      (cond ((cl-some (lambda (g) (natnump (plist-get g :landed))) given-up)
             (add 'given-up-landed))
            ((techo-sync--pending given-up) (add 'given-up-open))
            ((and held (null outcome)) (add 'held-open))
            (t (add 'given-up-none)
               (when (and head held attempt
                          (equal outcome (cons (plist-get attempt :rid) 'never)))
                 (add 'held-never))
               (cond ((null head))
                     ;; Never as it was for a request that carries a parent
                     ;; Techo took from the server (slice M3b4b): sent again on
                     ;; the base, that line would go as the person's move.
                     ((and (memq 'held-never facts) (not (plist-get attempt :taken))
                           (techo-sync--as-it-was-p (plist-get attempt :was) head))
                      (add 'as-it-was))
                     (t (dolist (fact (techo-sync--decision-facts record head decision))
                          (add fact)))))))
    (nreverse facts)))

(defun techo-sync--decision-facts (record head decision)
  "Return the facts of DECISION, Decide's judgement of HEAD for RECORD.
Its exclusive fact, and with `merge-kept' whether a refusal stands on
HEAD as the base (`techo-sync--held-p').  None for no DECISION.  A
head not past the revision expected is no head to decide on:
`head-not-past', the shell's own fact, which stops the Note before
the step (`techo-sync--shell-stops').  A live head read after a 412
never meets it, for the shell stops the Note on that read before its
table is asked (`techo-sync--head-not-past', slice M3a4), or takes one
with no revision as a fault (`techo-sync--head-event')."
  (pcase (plist-get decision :fact)
    ('nil nil)
    ('fault '(head-not-past))
    ('merge-kept
     (cons 'merge-kept
           (and (techo-sync--held-p record head (plist-get record :outcome)
                                    (plist-get record :tag-ack))
                '(refusal-stands))))
    (fact (list fact))))

(defun techo-sync--decision (record event context)
  "Return Decide's judgement for EVENT on RECORD, with CONTEXT; or nil.
The upload's `head', its answer's node judged against the latest save
from the base; `apply', the head recorded judged again against the
latest save (`techo-sync-decide'); and the give-up rule's settle on the head
recorded before it (M2b5): a lookup's answer, and a fault, a lost
answer or a resume while looking.  Only when settle can use it:
no given-up ID is left to ask after EVENT, so the merge is not made
while one is, nor at each pump of a Note waiting on one.  The
revision expected is `techo-sync--expected''s.  A request held back
after a restore is never merged (the owner's decision 3, 2026-12-15):
whatever its head, its judgement is a review,
`(:fact merge-conflict :restored t)'.
CONTEXT's `:decision', when it has one, is the judgement already
made."
  (or (plist-get context :decision)
      (let ((head (pcase event
                    ('head (techo-sync--answer-node
                            'head (techo-sync--json (plist-get context :answer))))
                    ((or 'apply 'found 'not-so-far 'fault 'recover 'resume)
                     (plist-get record :head)))))
        (if (eq (plist-get record :machine) 'create)
            (and (consp head) (memq event '(head apply))
                 (plist-get record :frozen) (plist-get record :outcome)
                 (techo-sync--create-decide record head))
        (and (consp head) (eq (plist-get record :machine) 'upload) (plist-get record :base)
             ;; Settle judges the head only once no given-up ID is left
             ;; to ask: none still is, after a lookup's `unknown_request'.
             (<= (seq-count #'techo-sync--unsettled-p (plist-get record :given-up))
                 (if (eq event 'not-so-far) 1 0))
             (if (plist-get record :held)
                 '(:fact merge-conflict :restored t)
               (techo-sync-decide (plist-get record :base) (plist-get record :save) head
                                  (plist-get record :tag-ack) (techo-sync--expected record)
                                  ;; A review `parent' resolved (slice M3b4b), or
                                  ;; `status' (slice M3c7).
                                  (plist-get (plist-get record :attempt) :parents)
                                  (plist-get (plist-get record :attempt) :statuses))))))))

(defconst techo-sync--prop-defaults '(("task" (status . "TODO")))
  "For each kind, the props members a node of it holds unless told otherwise.
The guide, \"A Task\": \"A new Task is `TODO' unless you say
otherwise.\"")

(defun techo-sync--same-props (kind a b)
  "Return non-nil when the props A and B of a node of KIND mean the same.
Each an alist.  The guide: \"Techo may rewrite what you send\", storing
no member that only repeats a default, and what is read back \"means
the same\": so each is judged with KIND's defaults filled in."
  (cl-flet ((meant (props)
              (let ((out (copy-sequence props)))
                (dolist (default (cdr (assoc kind techo-sync--prop-defaults)))
                  (unless (assq (car default) out) (push default out)))
                (sort out (lambda (x y) (string< (symbol-name (car x))
                                                 (symbol-name (car y))))))))
    (equal (meant a) (meant b))))

(defun techo-sync--create-decide (record head)
  "Return Decide's judgement of HEAD for the create RECORD known to have landed.
A create of ours made the node (its outcome), and revision 1, read back,
is the true base (`:base'): the create model's `decide' (slice M3b1).
As `techo-sync-decide' gives one, first found:

  (:fact life-changed)   HEAD is under another parent than the create
                         sent, and that create intends another parent
                         than the one the create that made the node
                         sent (`:maker-parent'): a parent change of
                         its own, which only a move could make (M3b4),
                         a hand-off, as an upload's 412 meets one.
  (:fact meta-changed :reason fields)
                         its kind, content type or props are not what
                         the create sent: what no merge covers.
  any of `techo-sync-decide''s, from revision 1 to the latest save
  against HEAD, every head past it: HEAD moved since the node was made
  is taken (slice M3b3b), as an upload takes one.

HEAD archived or trashed is decided as any other, as the queue's rebase
takes a state no step of the Note sets (slice M3a4): the create
model hands it off, the shell does not (the trace test's `rebase').
Nil while revision 1 is not read back.  Pure."
  (let ((frozen (plist-get record :frozen)) (base (plist-get record :base)))
    (cond ((and (not (equal (plist-get head :parent) (plist-get frozen :parent)))
                (not (equal (plist-get frozen :parent) (plist-get record :maker-parent))))
           '(:fact life-changed))
          ((not (and (equal (plist-get head :kind) (plist-get frozen :kind))
                     (equal (plist-get head :content-type) (plist-get frozen :content-type))
                     (techo-sync--same-props (plist-get frozen :kind) (plist-get head :props)
                                             (plist-get frozen :props))))
           '(:fact meta-changed :reason fields))
          (base (techo-sync-decide base (plist-get record :save) head (plist-get record :tag-ack)
                                   0)))))

(defun techo-sync--expected (record)
  "Return the revision a head must be past for RECORD's Decide to judge it.
The one its request out was sent on, which the 412 refused, and the
ones its given-up requests were sent on, the highest: the give-up rule's
`unknown_request' is final only once the read shows the request can
no longer apply.  No request out and none given up: 0, and a late
head is judged as the models judge it."
  (apply #'max (or (plist-get (plist-get record :attempt) :if-match) 0)
         (mapcar (lambda (g) (or (plist-get g :if-match) 0)) (plist-get record :given-up))))

(defun techo-sync--apply-refusal-stands-p (record decision)
  "Return non-nil when RECORD's refusal stands once DECISION's merge is applied.
The models' `apply': a refused request the latest save still holds
takes the merge too, so nothing is sent until a save that differs;
then the refusal stands unless it landed or the merge is the head."
  (let* ((merged (plist-get decision :merged))
         (refused (plist-get record :refused))
         (taken (and refused
                     (if (techo-sync--holds (plist-get record :save) (plist-get refused :value) t)
                         (plist-put (copy-sequence refused) :value merged)
                       refused))))
    (and taken
         (techo-sync--held-p (thread-first (copy-sequence record)
                                           (plist-put :save merged)
                                           (plist-put :refused taken))
                             (plist-get record :head) (plist-get record :outcome) nil))))

(defun techo-sync--upload-read-facts (record event context)
  "Return the upload facts of an answer EVENT that is not a 200 or a replay.
A head, a lookup and a fault: the restore mark's reads (rule 5), and
the give-up rule's settle where they lead.  RECORD and CONTEXT as
`techo-sync-facts' takes them."
  (let* ((attempt (plist-get record :attempt))
         (state (plist-get record :state))
         (sends (or (plist-get record :sends) 0))
         (budget (and attempt (>= sends techo-sync-attempt-budget)))
         (given-up (plist-get record :given-up))
         (json (techo-sync--json (plist-get context :answer)))
         (decision (techo-sync--decision record event context))
         (facts nil))
    (cl-flet ((add (fact) (push fact facts))
              (settle (rest head &optional over)
                (dolist (fact (techo-sync--settle-facts (or over record) rest head nil decision))
                  (push fact facts))))
      (when (and (memq event '(head revision)) attempt
                 (techo-sync--holds-tags-otherwise (plist-get record :save)
                                                   (plist-get attempt :value)
                                                   (if (eq event 'head) (techo-sync--node json)
                                                     (techo-sync--copy-node record json))))
        (add 'tags-acknowledged))
      (cond
       ((and (eq event 'fault) (eq state 'looking))
        (settle given-up (plist-get record :head)))
       ((eq event 'head)
        ;; Decide (M2b3): the head read after a final 412.
        (settle given-up (techo-sync--node json)))
       ((and (memq event '(found not-so-far)) (eq state 'looking)
             (plist-get record :held) (null (plist-get record :outcome))
             (null (techo-sync--pending given-up)))
        ;; Rule 5: the held request's own lookup.  Every copy carried a
        ;; mark (rule 2), so `unknown_request' under the new mark is final.
        (add 'asked-held)
        (pcase event
          ('found (if (null (techo-sync--answer-node event json)) (add 'purged)
                    (when budget (add 'budget-spent))))
          ('not-so-far
           (settle given-up (plist-get record :head)
                   (plist-put (copy-sequence record) :outcome
                              (cons (plist-get attempt :rid) 'never))))))
       ((memq event '(found not-so-far))
        (let ((asked (techo-sync--pending given-up)))
          (if (null asked)
              (settle given-up (plist-get record :head))
            (add 'asked)
            (if (eq event 'found)
                (if (null (techo-sync--answer-node event json)) (add 'purged)
                  (when budget (add 'budget-spent)))
              (settle (techo-sync--given-up-asked given-up asked)
                      (plist-get record :head))))))
       (budget (add 'budget-spent))))
    (nreverse facts)))

(defun techo-sync--copy-node (record json)
  "Return the base a write of ours read back gives RECORD: its copy, JSON.
The copy at the revision the write made (`GET /v1/nodes/{id}/revisions/{n}')
is that write as stored: its revision, title, body, tags, content type
and props.  A copy keeps no state or parent: the write kept those of
the base it was sent on, RECORD's (the models' `read' of `rev').  For a
create, revision 1, made active (`techo-sync--create-copy').  Pure."
  (let ((copy (techo-sync--node json)) (base (plist-get record :base)))
    (if (eq (plist-get record :machine) 'create)
        (techo-sync--create-copy record copy)
      (thread-first (copy-sequence base)
                    (plist-put :revision (plist-get copy :revision))
                    (plist-put :title (plist-get copy :title))
                    (plist-put :body (plist-get copy :body))
                    (plist-put :tags (plist-get copy :tags))
                    (plist-put :content-type (plist-get copy :content-type))
                    (plist-put :props (plist-get copy :props))))))

(defun techo-sync--create-copy (record copy)
  "Return revision 1 of RECORD's node as its create made it, from COPY, read back.
A copy shows no ID, kind, state or parent (the server's shape; the
guide promises none of them): the node is RECORD's, of the kind its
create sent, and was active under the parent it sent (`:maker-parent'),
as the create model's `read' of `rev' has it.  Its revision is the
copy's own, which a read of another than 1 never gives
\(`techo-sync--copy-not-asked').  Pure."
  (thread-first (copy-sequence copy)
                (plist-put :id (plist-get record :id))
                (plist-put :kind (plist-get (or (plist-get record :frozen)
                                                (plist-get record :save))
                                            :kind))
                (plist-put :state "active")
                (plist-put :parent (plist-get record :maker-parent))))

(defun techo-sync--copy-not-asked (record json)
  "Return why a copy read back, JSON, is not the one RECORD asked for; or nil.
Its revision must be the one the read named (`techo-sync--copy-revision'):
another would be taken as the true base, and Decide would merge from a
write that is not ours (slice M3b1).  The Note stops on it, nothing
written or sent; resuming reads it again.  Pure."
  (let ((asked (techo-sync--copy-revision record)) (got (alist-get 'revision json)))
    (and (not (eql asked got))
         (format "the server's copy of revision %s came back as revision %s: it is not \
taken as the base, and nothing was written or sent; resume to read it again (a \
request budget spent stalls it first: resume again)" asked got))))

(defun techo-sync--given-up-asked (given-up asked)
  "Return GIVEN-UP once ASKED's lookup said `unknown_request'.
Every copy of it carried a mark (rule 2), so it never lands: it is
dropped (the give-up rule)."
  (cl-remove (plist-get asked :rid) given-up
             :key (lambda (g) (plist-get g :rid)) :test #'equal))

(defun techo-sync--upload-facts (record event context)
  "Return the facts for EVENT on the upload RECORD.
As `.plans/machine_traces.py' names them.  CONTEXT is the event's
data, its `:sync' the client's sync record before the event.  The
facts of a revision's copy are not computed: this slice reads none."
  (let* ((attempt (plist-get record :attempt)) (save (plist-get record :save))
         (sends (or (plist-get record :sends) 0))
         (budget (and attempt (>= sends techo-sync-attempt-budget)))
         (sync (techo-sync--context-sync context))
         (answer (plist-get context :answer))
         (new (plist-get context :value))
         (facts nil))
    (cl-flet ((add (fact) (push fact facts)))
      (unless (equal (plist-get record :base-mark) (plist-get sync :synced))
        (add 'base-mark-stale))
      (when (plist-get record :held) (add 'held))
      (when (and (plist-get sync :suspect)
                 (memq event '(dispatch recover resume retry)))
        (add 'syncing))
      (pcase event
        ((or 'save 'save-title 'save-tags)
         ;; The save after this event: the field it writes, a `save' its
         ;; body and its TECHO_AT (`write-text', slice M3a1).
         (let* ((key (pcase event ('save :body) ('save-title :title) (_ :tags)))
                (after (plist-put (copy-sequence save) key (plist-get new key)))
                (after (if (eq event 'save) (plist-put after :props (plist-get new :props))
                         after)))
           (when (and (plist-get record :refused)
                      (not (techo-sync--holds
                            after (plist-get (plist-get record :refused) :value))))
             (add 'refused-differs)))
         (when (and (eq event 'save-tags) (plist-get record :tag-ack)
                    (techo-sync--same-raw (plist-get new :tags)
                                          (plist-get save :tags)))
           (add 'ack-kept)))
        ((or 'dispatch 'retry)
         ;; The models' `pending' is a state of `idle': the save not the base.
         (when (and (eq (plist-get record :state) 'idle) (techo-sync-pending-p record))
           (add 'pending)))
        ('recover
         (when attempt (add 'frozen))
         (cond ((eq (plist-get record :state) 'looking)
                (dolist (fact (techo-sync--settle-facts
                               record (plist-get record :given-up)
                               (plist-get record :head) nil
                               (techo-sync--decision record event context)))
                  (add fact)))
               (budget (add 'budget-spent))))
        ('resume
         (add (intern (format "stage-%s" (plist-get record :stage))))
         (when (eq (plist-get record :stage) 'looking)
           (dolist (fact (techo-sync--settle-facts
                          record (plist-get record :given-up) (plist-get record :head) 0
                          (techo-sync--decision record event context)))
             (add fact))))
        ('restore-learned
         (when attempt (add 'frozen))
         (when budget (add 'budget-spent)))
        ('apply
         ;; The merge made again, against the latest save (M2b3).
         (let ((decision (techo-sync--decision record event context)))
           (if (eq (plist-get decision :fact) 'merge-conflict)
               (add 'merge-conflict)
             (when (techo-sync--apply-refusal-stands-p record decision)
               (add 'refusal-stands)))))
        ((guard answer)
         (setq facts (append (reverse (techo-sync--upload-answer-facts
                                       record event context))
                             facts))
         (dolist (fact (techo-sync--note-mark-facts sync answer event))
           (add fact)))))
    (nreverse facts)))

(defun techo-sync-facts (record event &optional context)
  "Return the facts that hold for EVENT on RECORD.
CONTEXT is the event's data: :value (a save's), :answer, :token,
:rid-sent and :kind (an answer's), and :sync, the client's sync
record before the event (a client with no mark when absent).  Every
fact of the event's kind is computed, whether a row reads it or not,
as the models' export does."
  (if (eq (plist-get record :machine) 'upload)
      (techo-sync--upload-facts record event context)
    (techo-sync--create-facts record event context)))

;;;; Effects

(defconst techo-sync-handled-effects
  '(send-create send-put send-get send-getrev send-lookup
                set-identity set-save write-text write-title write-tags
                write-generation set-frozen clear-frozen set-request-id
                clear-request-id write-request-ids set-attempt clear-attempt
                set-may-have-landed clear-may-have-landed write-request-count
                set-base write-base set-outcome clear-outcome set-tag-ack
                clear-tag-ack write-given-up write-given-up-requests
                write-maker-parent set-refused clear-refused set-refusal-code
                clear-refusal-code set-result clear-result set-stage set-head
                clear-head write-base-mark set-held clear-held)
  "Every effect `techo-sync-apply-effects' writes.
Some write a value only in the cases this slice knows, and signal
`techo-sync-outside-slice' in any other: `set-base', `write-base',
`set-outcome', `set-tag-ack', `write-given-up',
`write-given-up-requests' and `set-refused' (see their branches).
Decide's (slice M2b3): the head as the base, or the node the request
was made from (`techo-sync--decided-base'); a refusal kept, or taking
the merge; the decision's reason as the result (`techo-sync--result').  The
restore mark's write the base's mark (`write-base-mark', the mark
synced to) and the hold (`set-held', `clear-held').")

(defun techo-sync--need (context key)
  "Return KEY of CONTEXT, or signal that the slice cannot give it."
  (or (plist-get context key) (signal 'techo-sync-outside-slice (list key))))

(defun techo-sync--own-live-p (context)
  "Return non-nil when CONTEXT's answer is our latest request's own."
  (let ((facts (plist-get context :facts)))
    (and (memq 'own facts) (memq 'live facts))))

(defun techo-sync--sent (record)
  "Return what RECORD's latest request sent: the frozen create or the attempt."
  (or (plist-get record :frozen) (plist-get (plist-get record :attempt) :value)))

(defun techo-sync--sent-hash (record)
  "Return the hash of the file bytes RECORD's latest request sent."
  (if (plist-get record :frozen) (plist-get record :frozen-hash)
    (plist-get (plist-get record :attempt) :hash)))

(defun techo-sync--recovered (record context json)
  "Return the request a given-up write found landed at RECORD's rest recovers.
The request as it was sent (`:kept'), whose ID CONTEXT's answer, JSON,
settles as landed: a replay of it, or the first known landed at a
refusal.  It is read back as if frozen (slice M3b1).  Signal
`techo-sync-outside-slice' when none is kept."
  (let ((rid (car (techo-sync--outcome record context json))))
    (or (cl-find rid (plist-get record :kept) :key (lambda (k) (plist-get k :rid))
                 :test #'equal)
        (signal 'techo-sync-outside-slice '(attempt)))))

(defun techo-sync--answer-base (record context json)
  "Return the base an answer JSON gives RECORD, by CONTEXT's event.
Our own write's answer, by whichever copy, or a given-up write's taken
at rest (slice M3b1): a 201 or a 200 is the node; a replay at the
revision our write made is the node with the body we sent, the kept
request's for a given-up one.  Any other signals
`techo-sync-outside-slice'."
  (let ((event (plist-get context :event)) (facts (plist-get context :facts)))
    (cond ((and (memq event '(created applied))
                (or (memq 'own facts) (memq 'given-up facts)))
           (techo-sync--node json))
          ((and (eq event 'replayed) (memq 'at-revision facts)
                (or (memq 'own facts) (memq 'given-up facts)))
           (plist-put (techo-sync--node (alist-get 'node json)) :body
                      (plist-get (car (techo-sync--answer-sender record context json)) :body)))
          (t (signal 'techo-sync-outside-slice '(base))))))

(defun techo-sync--agreed-bytes (record sender)
  "Return the hash of the file's bytes agreed once SENDER is, from RECORD.
SENDER is (VALUE . HASH): what a write sent, and the hash of the bytes
it was made from (`techo-sync--answer-sender').  Those bytes are
agreed; or, when RECORD's latest save is exactly VALUE, the latest
save's bytes (`:hash'), saved since with text the server never sees
alone, such as a clock-in while the write was out: they project to
what the server now holds, so they agree as the sent ones do (M3c1's
review).  A latest save that holds anything else of the person's, an
edit of the body, title, tags or TECHO_AT, is not VALUE: the sent
bytes are agreed, the save stays a local edit, and it is sent.  So is
a Task's keyword saved since, its status another, which its latest
save holds (`techo-sync--save-events', slice M3c5): those bytes do not
show what the server holds.  A sender with no bytes agrees none (HASH
nil).  Pure."
  (if (and (cdr sender) (plist-get record :hash)
           (techo-sync--same-save-p (plist-get record :save) (car sender)))
      (plist-get record :hash)
    (cdr sender)))

(defun techo-sync--answer-sender (record context json)
  "Return what the write CONTEXT's answer, JSON, is for sent, from RECORD.
\(VALUE . HASH), HASH the file's bytes it was made from: our latest
request's; a given-up one's, as the upload kept it (slice M3b1); for a
given-up create, which keeps no request it gave up, the node its
answer shows, which no bytes of the file agreed (HASH nil).  A given-up
upload request with none kept signals `techo-sync-outside-slice': what
it sent is not the latest request's."
  (if (memq 'own (plist-get context :facts))
      (cons (techo-sync--sent record) (techo-sync--sent-hash record))
    (let ((kept (cl-find (plist-get context :rid-sent) (plist-get record :kept)
                         :key (lambda (k) (plist-get k :rid)) :test #'equal)))
      (cond (kept (cons (plist-get kept :value) (plist-get kept :hash)))
            ((and (eq (plist-get record :machine) 'create)
                  (eq (plist-get context :event) 'created))
             (techo-sync--agreed-on (techo-sync--node json) nil nil))
            (t (signal 'techo-sync-outside-slice '(base)))))))

(defun techo-sync--read-base (record context)
  "Return the base a read of the node gives RECORD, or nil if none does.
The node as it was, read again under the mark synced to: rule 5's
read, once the held request's own lookup said `unknown_request'
\(CONTEXT's event), the head read before it.  The agreement does not
move: the node is the one the file last agreed with."
  (let ((facts (plist-get context :facts)))
    (and (eq (plist-get context :event) 'not-so-far)
         (memq 'as-it-was facts) (memq 'live facts)
         (plist-get record :head))))

(defun techo-sync--agreed-on (node text ack &optional record)
  "Return (VALUE . HASH): what a Note file holding TEXT agrees with NODE.
A file whose projection is NODE's on every field the upload sends
\(`techo-sync--at-base-p', ACK the tag acknowledgment), of NODE's kind
and under NODE's parent (slice M3b3), agrees as it is: its projection
and the hash of its bytes.  Under another parent, a move of the file's
own still to make, it agrees but for that parent (slice M3b4b): VALUE
is its projection under NODE's parent, and HASH nil, for its bytes
name another; so with a Task's keyword showing another status than
NODE's, a command still to send (slice M3c6's review), VALUE then
holding NODE's status; the move's or the command's landing agrees it as it is
\(`techo-sync--move-taken').  Else VALUE is TEXT with
NODE written in, projected, and HASH the hash of those bytes
\(`techo-sync--agreed-for').  With no TEXT, or one NODE cannot be
written into, VALUE is NODE as the file would project it and HASH
nil: no bytes of the file ever agreed, so a write of the server's
into it is held as for a file changed on disk.  NODE with no title or
body agrees with nothing: nil.  RECORD is the node's record, nil for a
file node: VALUE and HASH are its node's in TEXT (the node seam)."
  (let* ((value (and text (plist-get (techo-sync--node-project record text) :value)))
         (content (and value (techo-sync--at-base-p value node ack)
                       (equal (plist-get value :kind) (plist-get node :kind))))
         ;; A Task's keyword showing a status of the person's, the rebase's
         ;; to keep (slice M3c6's review): no bytes agree till it lands.
         (status (and content (equal (plist-get value :kind) "task")
                      (not (equal (or (car (techo-sync--finished value)) "TODO")
                                  (or (alist-get 'status (plist-get node :props)) "TODO")))))
         (as-it-is (and content (not status)
                        (equal (plist-get value :parent) (plist-get node :parent))))
         (agreed (and text (not content) (techo-sync--agreed-for node text record))))
    (cond (as-it-is (cons value (techo-sync--node-hash record text)))
          (content (cons (techo-sync--with-parent (if status (techo-sync--with-status value node)
                                                    value)
                                                  (plist-get node :parent))
                         nil))
          ((plist-get agreed :text)
           (cons (plist-get agreed :value)
                 (techo-sync--node-hash record (plist-get agreed :text))))
          ((and (stringp (plist-get node :title)) (stringp (plist-get node :body)))
           (cons (techo-note-normal (techo-sync--node-value node)) nil)))))

(defun techo-sync--decided-base (record context json)
  "Return the base a decision gives RECORD, by CONTEXT's event; or nil.
A plist: `:base', and `:agreed' (VALUE . HASH) when the agreement moves.
JSON is the event's answer, whose node a head read shows.
An apply, or Decide keeping the save (`merge-kept'), rests the Note on
the head: never on what was sent nor on the merge, which the server
has not acknowledged, so the save, or the merge in the file, is a
local edit on top of the head, to send as a new request.  Its
agreement is what the head means for the file, CONTEXT's `:text'
\(`techo-sync--agreed-on').  A request held back after a restore that
never landed, its node not as it was, decides from the node it was
made from (`techo-sync--settle-facts'), whose agreement stands."
  (let ((event (plist-get context :event)) (facts (plist-get context :facts))
        (text (plist-get context :text)))
    ;; A create's Decide on revision 1 read back rests it on the head the
    ;; same way (slice M3b1).
    (cond ((eq event 'apply)
           (let ((head (plist-get record :head)))
             ;; The merge cleared the acknowledgment (`clear-tag-ack').
             (list :base head :agreed (techo-sync--agreed-on head text nil record))))
          ((memq 'merge-kept facts)
           (let ((head (if (eq event 'head) (techo-sync--answer-node event json)
                         (plist-get record :head))))
             (list :base head
                   :agreed (techo-sync--agreed-on head text (plist-get record :tag-ack)
                                                  record))))
          ((and (memq 'held-never facts) (not (memq 'as-it-was facts)))
           (list :base (plist-get (plist-get record :attempt) :was))))))

(defun techo-sync--result (record context)
  "Return what a step's `set-result' writes on RECORD, by CONTEXT's event.
A decision's: a review its reason (`prose', `title' or `tags'), or
`restored' for a request held back after a restore; a merge `merge'.
Any other step, a stall's among them, its event."
  (let ((decision (techo-sync--decision record (plist-get context :event) context))
        (facts (plist-get context :facts)))
    (cond ((and (memq 'merge-conflict facts)
                (if (plist-get decision :restored) 'restored (plist-get decision :reason))))
          ((memq 'merge-changes facts) 'merge)
          (t (plist-get context :event)))))

(defun techo-sync--marked (record event context json)
  "Return RECORD's given-up IDs once EVENT, CONTEXT's answer, is a landing.
An applied answer or a replay for a given-up ID marks it landed at the
revision it made (E1, the models' `applied'); any other answer marks
none.  JSON is the answer's.  Pure."
  (let ((sent (plist-get context :rid-sent)))
    (mapcar (lambda (g)
              (if (and (memq event '(applied replayed))
                       (equal (plist-get g :rid) sent))
                  (plist-put (copy-sequence g) :landed (alist-get 'revision json))
                g))
            (plist-get record :given-up))))

(defun techo-sync--first-landed (given-up)
  "Return the first of GIVEN-UP known to have landed, or nil.
The give-up rule settles on it: that write took the base's revision to
the next, so no other ID at the base lands (D2)."
  (cl-find-if (lambda (g) (natnump (plist-get g :landed))) given-up))

(defun techo-sync--settles-landing-p (record context)
  "Return non-nil when CONTEXT's step on RECORD settles a landing at once.
The give-up rule settles a given-up write known landed whenever it runs:
a head read, a lookup or its fault, a timeout or a resume while
looking, a refusal at rest (the models' `rest'), and an applied
answer or a replay for a given-up ID at rest or while looking.  While
a request of the Note is out, such an answer only marks it landed,
for the rule to settle after that request's 412."
  (let ((event (plist-get context :event)) (facts (plist-get context :facts)))
    (or (eq (plist-get record :machine) 'create)
        (not (memq event '(applied replayed)))
        (memq 'at-rest facts)
        (eq (plist-get record :state) 'looking))))

(defun techo-sync--outcome (record context json)
  "Return the outcome in an answer JSON: (REQUEST-ID . REVISION or `never').
CONTEXT names the event, its facts and the request ID sent; RECORD is
the record before the step.  Our own write's answer, by whichever copy
it came; a given-up write's landing, taken at rest or settled by the
give-up rule, the first known (slice M3b1); an echoed 412; a lookup
that found its ID landed, a create's at 1; rule 5's own lookup."
  (let* ((sent (plist-get context :rid-sent))
         (event (plist-get context :event)) (facts (plist-get context :facts))
         (create (eq (plist-get record :machine) 'create))
         (landed (and (memq event '(applied replayed refused too-large head not-so-far found
                                             fault recover resume))
                      (techo-sync--settles-landing-p record context)
                      (techo-sync--first-landed (techo-sync--marked record event context json)))))
    (cond ((and (memq event '(created applied replayed)) (memq 'own facts))
           (cons sent (alist-get 'revision json)))
          ((and create (memq event '(created replayed)) (memq 'given-up facts))
           ;; A create of ours made the node: revision 1 (the models' `landed').
           (cons sent 1))
          ((and (memq event '(applied replayed)) (memq 'given-up facts) (memq 'at-rest facts))
           (cons sent (alist-get 'revision json)))
          ((and (eq event 'precondition-failed) (memq 'live facts))
           (cons sent 'never))
          (landed (cons (plist-get landed :rid) (plist-get landed :landed)))
          ((and (eq event 'found) (memq 'live facts))
           ;; The lookup's ID landed, at that revision; a create's at 1.
           (cons sent (if create 1 (alist-get 'revision json))))
          ((and (eq event 'not-so-far) (memq 'asked-held facts) (memq 'live facts))
           ;; Rule 5: the held request's own lookup, under the new mark.
           (cons sent 'never))
          (t (signal 'techo-sync-outside-slice '(outcome))))))

(defun techo-sync--given-up (record context)
  "Return RECORD's given-up IDs after CONTEXT's answer.
A live refusal gives the request's ID up, always; our own live answer
that applied drops them all.  A sync that learnt a restore, or a 412
`restored' to a base read before it, asks every one anew; a lookup
that found one landed drops them all, and one that said
`unknown_request' settles the one it asked (the give-up rule).  Any other
signals."
  (let* ((event (plist-get context :event)) (facts (plist-get context :facts))
         (given-up (plist-get record :given-up))
         (json (techo-sync--json (plist-get context :answer)))
         (marked (techo-sync--marked record event context json))
         (settles (techo-sync--settles-landing-p record context)))
    (cond ((and (memq event '(created applied replayed)) (memq 'own facts))
           ;; Our write landed, by whichever copy: no other ID at its base
           ;; lands (D2).
           nil)
          ((and (memq event '(created applied replayed)) (memq 'given-up facts))
           ;; A given-up write landed: settled now, every ID with it; or,
           ;; while a request is out, marked for the give-up rule after its
           ;; 412 (slice M3b1).
           (if settles nil marked))
          ((and (memq event '(refused too-large)) (memq 'live facts))
           ;; A refusal at rest settles a given-up write known landed (the
           ;; models' `rest').
           (and (not (techo-sync--first-landed given-up))
                (append given-up
                        (list (append
                               (list :rid (techo-sync--need context :rid-sent)
                                     :if-match (plist-get (plist-get record :attempt)
                                                          :if-match)
                                     :landed nil)
                               ;; A create keeps the parent it sent: a copy
                               ;; of revision 1 shows none (slice M3b3).
                               (and (eq (plist-get record :machine) 'create)
                                    (list :parent (plist-get (plist-get record :frozen)
                                                             :parent))))))))
          ((and (techo-sync--first-landed given-up) settles
                (memq event '(head not-so-far found fault recover resume)))
           ;; The give-up rule settled on a given-up write known landed.
           nil)
          ((or (eq event 'restore-learned)
               (and (eq event 'restored) (memq 'base-mark-stale facts)))
           ;; Held after a restore, or at the refusal of a base read
           ;; before it: what the replaced database said of each given-up
           ;; ID is asked anew.
           (mapcar (lambda (g) (plist-put (copy-sequence g) :landed nil)) given-up))
          ((and (eq event 'found) (memq 'live facts)) nil)
          ((and (eq event 'head) (memq 'given-up-landed facts) (memq 'live facts)) nil)
          ((and (eq event 'not-so-far) (memq 'live facts)
                (techo-sync--pending given-up))
           (techo-sync--given-up-asked given-up (techo-sync--pending given-up)))
          (t (signal 'techo-sync-outside-slice '(given-up))))))

(defun techo-sync--maker-parent (record context)
  "Return the parent the create of RECORD's that made its node sent, or nil.
The models' `under' (slice M3b3).  A freeze, CONTEXT's `dispatch',
knows no maker yet.  Else the request CONTEXT's answer names landed:
RECORD's frozen create's, sent with its parent, or a given-up one's,
kept with the parent it sent; a copy of revision 1 shows none.  Pure."
  (let* ((rid (plist-get context :rid-sent))
         (given (cl-find rid (plist-get record :given-up)
                         :key (lambda (g) (plist-get g :rid)) :test #'equal)))
    (cond ((eq (plist-get context :event) 'dispatch) nil)
          (given (plist-get given :parent))
          ((and rid (equal rid (plist-get record :rid)))
           (plist-get (plist-get record :frozen) :parent)))))

(defun techo-sync--head (record context json)
  "Return the head a read's JSON gives, by CONTEXT's event: the node, or `none'.
A 404 to the node's read after a sync is `none': no node, as before a
create; a lookup that found the ID landed on a node since purged,
`gone'.  A lookup's `unknown_request' shows no node: the head is the
one RECORD read before it."
  (pcase (plist-get context :event)
    ('not-found 'none)
    ('found (or (techo-sync--answer-node 'found json) 'gone))
    ('not-so-far (plist-get record :head))
    (event (techo-sync--answer-node event json))))

(defun techo-sync--stage (record event state facts)
  "Return the live phase a stall from STATE on EVENT, with FACTS, resumes.
The request the models' `issue' would have sent next names it, as
RECORD's machine has it: after a restore the node read again; after a
412, a read of the head; a landing, a read of its copy; rule 5's head
or lookup, a PUT on the node as it was or the next lookup."
  (cond ((eq event 'restore-learned) 'checking)
        ((eq (plist-get record :machine) 'create) state)
        ((memq event '(precondition-failed revision)) 'checking)
        ((memq event '(replayed found)) 'fetching)
        ((memq event '(head not-so-far))
         (cond ((memq 'as-it-was facts) 'waiting)
               ((and (eq event 'head) (memq 'given-up-landed facts)) 'fetching)
               (t 'looking)))
        (t state)))

(defun techo-sync--save-field (record context key)
  "Return RECORD with its latest save's KEY taken from CONTEXT's save."
  (plist-put record :save
             (plist-put (copy-sequence (plist-get record :save)) key
                        (plist-get (techo-sync--need context :value) key))))

(defun techo-sync-apply-effects (record effects context)
  "Return (RECORD SENDS): RECORD with EFFECTS written.
Each effect names one field of the Note's record, `set-F', `clear-F' or
`write-F'; what a `write-F' and a `set-F' write comes from CONTEXT, the
event's data and its :facts.  SENDS lists the send effects, in order.
RECORD is copied first, never changed.  An effect whose value this
slice cannot work out signals `techo-sync-outside-slice'."
  (let* ((json (techo-sync--json (plist-get context :answer)))
         (event (plist-get context :event))
         (facts (plist-get context :facts))
         (synced (plist-get (techo-sync--context-sync context) :synced))
         (old (copy-sequence record))
         (record (copy-sequence record))
         ;; An apply writes the merge: the latest save, merged again.
         (merged (and (eq event 'apply) (not (plist-member context :value))
                      (plist-get (techo-sync--decision old event context) :merged)))
         (context (if merged (append (list :value merged) context) context))
         (sends nil))
    ;; Every value is worked out from OLD, the record before the step, as
    ;; the models do; the effects are in name order, not the model's.
    (cl-flet ((put (key value) (setq record (plist-put record key value))))
      (dolist (effect effects)
        (pcase effect
          ((or 'send-create 'send-put 'send-get 'send-getrev 'send-lookup)
           (push effect sends))
          ('set-identity (put :id (plist-get (techo-sync--need context :value) :id)))
          ('set-save (put :save (techo-sync--need context :value)))
          ;; The text: the body and, a Note's other content the upload
          ;; sends with it, its TECHO_AT (slice M3a1).
          ('write-text (setq record (techo-sync--save-field
                                     (techo-sync--save-field record context :body)
                                     context :props)))
          ('write-title (setq record (techo-sync--save-field record context :title)))
          ('write-tags (setq record (techo-sync--save-field record context :tags)))
          ('write-generation (put :generation (1+ (or (plist-get old :generation) 0))))
          ('set-frozen (put :frozen (plist-get old :save))
                       (put :frozen-hash (plist-get old :hash)))
          ('clear-frozen (put :frozen nil))
          ('set-request-id (put :rid (techo-sync--need context :rid-new)))
          ('clear-request-id (put :rid nil))
          ('write-request-ids
           (put :ids (append (plist-get old :ids)
                             (list (techo-sync--need context :rid-new)))))
          ('set-attempt
           (if (plist-member context :answer)
               ;; A given-up write found landed at rest is recovered as if
               ;; frozen: its request as it was sent (slice M3b1, the
               ;; models' `applied' and `rest').
               (put :attempt (techo-sync--recovered old context json))
             ;; A freeze: its copies carry the base's mark (rule 2), and it
             ;; keeps the node as it was (rule 5).
             (put :attempt
                  (list :value (plist-get old :save)
                        :rid (techo-sync--need context :rid-new)
                        :if-match (plist-get (plist-get old :base) :revision)
                        :hash (plist-get old :hash)
                        :mark (plist-get old :base-mark)
                        :was (plist-get old :base)))))
          ('clear-attempt (put :attempt nil))
          ('set-may-have-landed (put :may-have-landed t))
          ('clear-may-have-landed (put :may-have-landed nil))
          ('write-request-count nil)
          ((or 'set-base 'write-base)
           (let ((read (techo-sync--read-base old context))
                 (decided (techo-sync--decided-base old context json)))
             (cond
              (read (put :base read))
              (decided
               (put :base (plist-get decided :base))
               (when (plist-member decided :agreed)
                 (put :agreed (car (plist-get decided :agreed)))
                 (put :agreed-hash (cdr (plist-get decided :agreed)))))
              ((eq event 'revision)
               ;; A write of ours read back: the true base (slice M3b1).
               ;; What the file held when it was sent is agreed, as for its
               ;; own answer.  A copy of another revision is no base.
               (when (techo-sync--copy-not-asked old json)
                 (signal 'techo-sync-outside-slice '(base)))
               (put :base (techo-sync--copy-node old json))
               (unless (eq (plist-get old :machine) 'create)
                 (put :agreed (techo-sync--sent old))
                 (put :agreed-hash (techo-sync--agreed-bytes
                                    old (cons (techo-sync--sent old)
                                              (techo-sync--sent-hash old))))))
              (t
               (put :base (techo-sync--answer-base old context json))
               ;; What the file held when it was sent is now agreed: the
               ;; server's own answer to it says so.
               (let ((sender (techo-sync--answer-sender old context json)))
                 (put :agreed (car sender))
                 (put :agreed-hash (techo-sync--agreed-bytes old sender)))))))
          ;; The base is a revision read under the mark synced to (rule 1).
          ('write-base-mark (put :base-mark synced))
          ('set-held (put :held t))
          ('clear-held (put :held nil))
          ('set-outcome (put :outcome (techo-sync--outcome old context json)))
          ('clear-outcome (put :outcome nil))
          ('set-tag-ack
           (cond ((and (eq event 'save-tags) (memq 'ack-kept facts))
                  ;; The same raw tags as a set: the acknowledgment held
                  ;; is kept, as the models' `save_tags' keeps it.
                  (put :tag-ack (plist-get old :tag-ack)))
                 ((memq 'own facts)
                  (put :tag-ack (cons (plist-get (techo-sync--sent old) :tags)
                                      (plist-get (techo-sync--answer-node event json)
                                                 :tags))))
                 ((eq event 'revision)
                  ;; Our write's own copy read back acknowledges its raw
                  ;; tags (slice M3b1).
                  (put :tag-ack (techo-sync--holds-tags-otherwise
                                 (plist-get old :save) (techo-sync--sent old)
                                 (techo-sync--copy-node old json))))
                 ((memq 'given-up facts)
                  ;; A given-up write's landing taken at rest, from its own
                  ;; answer: its raw tags as kept (slice M3b1).
                  (put :tag-ack (cons (plist-get (car (techo-sync--answer-sender old context json)) :tags)
                                      (plist-get (techo-sync--answer-node event json) :tags))))
                 (t (signal 'techo-sync-outside-slice '(tag-ack)))))
          ('clear-tag-ack (put :tag-ack nil))
          ('write-given-up (put :given-up (techo-sync--given-up old context)))
          ('write-given-up-requests
           (unless (and (memq event '(refused too-large)) (memq 'live facts))
             (signal 'techo-sync-outside-slice '(given-up-requests)))
           (put :kept (append (plist-get old :kept)
                              (list (plist-get old :attempt)))))
          ('write-maker-parent (put :maker-parent (techo-sync--maker-parent old context)))
          ('set-refused
           (cond ((and (memq event '(refused too-large)) (memq 'live facts))
                  (put :refused (list :value (techo-sync--sent old)
                                      :rid (plist-get context :rid-sent))))
                 ;; Decide keeping the save: the refusal stands as it was.
                 ((memq 'merge-kept facts) (put :refused (plist-get old :refused)))
                 ;; A given-up write's landing taken at rest: another
                 ;; refusal stands as it was (H2, slice M3b1).
                 ((and (memq event '(applied replayed)) (memq 'given-up facts))
                  (put :refused (plist-get old :refused)))
                 ;; An apply: a refused request the save holds takes the merge.
                 ((eq event 'apply)
                  (let ((refused (plist-get old :refused)))
                    (put :refused
                         (if (techo-sync--holds (plist-get old :save) (plist-get refused :value) t)
                             (plist-put (copy-sequence refused) :value
                                        (techo-sync--need context :value))
                           refused))))
                 (t (signal 'techo-sync-outside-slice '(refused)))))
          ('clear-refused (put :refused nil))
          ('set-refusal-code
           (put :refusal-code
                (or (alist-get 'code json)
                    (plist-get (plist-get context :answer) :status))))
          ('clear-refusal-code (put :refusal-code nil))
          ('set-result (put :result (techo-sync--result old context)))
          ('clear-result (put :result nil))
          ('set-stage (put :stage (techo-sync--stage old event
                                                     (plist-get context :state)
                                                     facts)))
          ('set-head (put :head (techo-sync--head old context json)))
          ('clear-head (put :head nil))
          (_ (signal 'techo-sync-outside-slice (list effect)))))
      ;; The request count: a freeze or a resume starts it again, each
      ;; request sent adds one, and a step that sends none retires it.
      (when (memq 'write-request-count effects)
        (put :sends (if sends
                        (1+ (if (or (memq 'set-frozen effects)
                                    (memq 'set-attempt effects)
                                    (eq event 'resume))
                                0
                              (or (plist-get old :sends) 0)))
                      0)))
      ;; The answers that came without the echo, counted for the stall's
      ;; words (`techo-sync--note-answer'), go with the count they were
      ;; met in: when it starts again or retires.
      (when (and (plist-get record :unechoed) (memq 'write-request-count effects)
                 (or (null sends) (memq 'set-frozen effects) (memq 'set-attempt effects)
                     (eq event 'resume)))
        (put :unechoed nil))
      ;; A given-up request is kept, as sent, only while its ID is given
      ;; up, as the models' `Client' keeps it: an ID that leaves the
      ;; given-up IDs takes its request's record with it.
      (when (plist-get record :kept)
        (let ((rids (mapcar (lambda (g) (plist-get g :rid)) (plist-get record :given-up))))
          (put :kept (seq-filter (lambda (kept) (member (plist-get kept :rid) rids))
                                 (plist-get record :kept))))))
    ;; A hold judged on another base is judged again on this one (M3a1).
    (setq record (techo-sync--held-again record))
    ;; A base the step made may hold the revision the feed left waiting.
    (list (techo-sync-behind-settled record) (nreverse sends))))

;;;; Steps

(defun techo-sync--machine (record)
  "Return the table of RECORD's machine."
  (if (eq (plist-get record :machine) 'upload)
      techo-machine-upload
    techo-machine-create))

(defvar techo-sync--event-facts-cache (make-hash-table :test #'eq :weakness 'key)
  "For each table, the facts its rows name for each event, kept once read.")

(defun techo-sync--event-facts (machine event)
  "Return the facts the rows of MACHINE name for EVENT, in any state.
The tables are closed over each event's facts, so these are exactly
the facts the models compute for EVENT (`.plans/machines.md').  Return
t for an event no row takes: the table judges none of its facts."
  (let ((by (or (gethash machine techo-sync--event-facts-cache)
                (let ((by (make-hash-table :test #'eq)))
                  (dolist (row (plist-get machine :rows))
                    (dolist (literal (nth 2 row))
                      (cl-pushnew (if (consp literal) (cadr literal) literal)
                                  (gethash (nth 1 row) by))))
                  (puthash machine by techo-sync--event-facts-cache)))))
    (gethash event by t)))

(defun techo-sync--with-sync (context)
  "Return CONTEXT with `:sync', the store's sync record when it has none."
  (if (plist-member context :sync) context
    (append (list :sync (techo-store-sync techo-sync--store)) context)))

(defconst techo-sync--shell-stops
  '((head-not-past . "the server's version read is not past revision %s, which a \
request of this Note was sent on: a copy of it could still land, so nothing is \
decided on it"))
  "The shell's own facts, which no table names; each stops the step before it.
Each is (FACT . WORDS), WORDS a format of the revision expected
\(`techo-sync--expected').  It is not reachable; it guards a step
the tables would take wrongly.  (Slice M3b1 retired `create-merge': a
create's Decide is the shell's now.)  `head-not-past':
Decide on a head that does not show every request of the Note can no
longer apply (`techo-sync--decision-facts'), as a late head, or the
give-up rule's lookup on a head not past a given-up request's revision.  Every
given-up request is sent on the base's revision, as the request a 412
refused is, and the head read after that 412 is past it, or the Note
stops on it (`techo-sync--head-not-past'), so no model met it.
Its stop changes nothing, so a resume asks the same lookup again and
stops the same way: a dead end, kept as a guard of the give-up rule.")

(defun techo-sync--table-state (record event)
  "Return the state RECORD's table judges EVENT in: RECORD's own, but one.
A shell departure (M2b5): the upload table has rows for a restore
learnt in `looking' only while a request is held (no model met one
during the give-up rule's lookups after a 412), so an upload `looking' held by
no restore takes `restore-learned' as `checking' does, its lookups
not yet sent: the request is held, and its node read again, or it
stalls when its budget is spent.  The given-up IDs are asked anew in
the hold, every one."
  (let ((state (plist-get record :state)))
    (if (and (eq event 'restore-learned) (eq state 'looking)
             (eq (plist-get record :machine) 'upload) (not (plist-get record :held)))
        'checking
      state)))

(defun techo-sync--take (record event context)
  "Take EVENT, with CONTEXT, on RECORD, changing nothing.
Return (:record R :sends SENDS :next STATE :decision D), D Decide's
judgement when the step made one (`techo-sync--decision'), or (:stop WHY)
when no row takes it or its values are beyond this slice.  When no row
takes it, the stop also holds `:no-row', why in words of their own, and
`:facts', the facts it was judged on.  A fact of the shell's own
\(`techo-sync--shell-stops') stops it before the table is asked.
CONTEXT's `:sync' is the sync record the facts are judged with, the
store's own when it has none."
  (let* ((machine (techo-sync--machine record))
         (state (techo-sync--table-state record event))
         (context (techo-sync--with-sync context))
         ;; Decide's judgement, made once for the facts and the effects.
         (decision (techo-sync--decision record event context))
         (context (if decision (append (list :decision decision) context) context))
         (facts (techo-sync-facts record event context))
         (beyond (seq-some (lambda (fact) (assq fact techo-sync--shell-stops)) facts))
         (known (techo-sync--event-facts machine event))
         (stray (and (listp known)
                     (seq-difference (remq (car beyond) facts) known)))
         (step (and (not beyond) (not stray)
                    (condition-case nil
                        (techo-machine-step machine state (cons event facts))
                      (techo-machine-no-transition nil)))))
    (cond
     (beyond
      (list :stop (format "`%s' on `%s': %s; nothing was sent and nothing was changed"
                          event state (format (cdr beyond) (techo-sync--expected record)))))
     (stray
      ;; A fact the rows of this event never name: no model met the event
      ;; with it, whether no exploration reached the case or the shell
      ;; computes a fact no model computes for the event.  No row could
      ;; judge it.
      (let ((why (format "no model has met `%s' with %s yet, so this case is not handled"
                         event (mapconcat (lambda (f) (format "`%s'" f)) stray ", "))))
        (list :stop (format "the Note stopped: %s; nothing was changed" why)
              :no-row why :facts facts)))
     ((not step)
      (let ((why (format "the %s table has no row for state `%s' and event `%s' %S"
                         (plist-get machine :name) state event facts)))
        (list :stop (or (techo-sync--unanswered record event facts)
                        (concat why "; nothing was changed"))
              :no-row why :facts facts)))
     (t
      (condition-case problem
          (let ((result (techo-sync-apply-effects
                         record (cdr step)
                         (append (list :event event :state state :facts facts)
                                 context))))
            (techo-sync--log 'step "%s: %s, %s %S -> %s %S"
                             (techo-sync--name record) state event facts
                             (car step) (cdr step))
            (list :record (techo-sync--reviewed
                           (plist-put (nth 0 result) :state (car step)) state decision
                           (plist-get (plist-get context :sync) :synced))
                  :sends (nth 1 result) :next (car step) :decision decision))
        (techo-sync-outside-slice
         (list :stop (format "the step `%s' -> `%s' on `%s' writes %S, which \
this slice cannot compute; nothing was changed"
                             state (car step) event (cdr problem)))))))))

(defun techo-sync--unanswered (record event facts)
  "Return why RECORD stops on EVENT, a fault no row takes, with FACTS; or nil.
A stall's words, for the upload's reads after a final 412, held by
no restore.  The head's read (`checking') with its budget spent, no
answer having been lost (M2b3).  The give-up rule's lookup (`looking'), the
model having met no fault after a lost answer within the budget, nor
one past it after a save (M2b5).  Either way, a resume tries again."
  (and (eq event 'fault) (eq (plist-get record :machine) 'upload)
       (not (plist-get record :held))
       (pcase (plist-get record :state)
         ('checking (and (memq 'budget-spent facts)
                         (format "the server's version was not read: no answer after %d \
requests; resume to try again" techo-sync-attempt-budget)))
         ('looking (techo-sync--unlooked record (memq 'budget-spent facts))))))

(defun techo-sync--lookup-stall (record)
  "Return why RECORD stalled in the give-up rule's lookups after a 412.
Its budget is spent.  Its last lookup answered (`:result', the
stall's event), how many given-up requests are still to look up; else
which one was not looked up (`techo-sync--unlooked').  Either way a
resume goes on."
  (if (memq (plist-get record :result) '(found not-so-far))
      (let ((left (seq-count #'techo-sync--unsettled-p (plist-get record :given-up))))
        (format "its budget of %d requests is spent, with %d request%s given up still to \
look up; resume to go on" techo-sync-attempt-budget left (if (= left 1) "" "s")))
    (techo-sync--unlooked record t)))

(defun techo-sync--unlooked (record spent)
  "Return words for RECORD's lookup of a given-up request left unanswered.
SPENT is non-nil when its budget of requests is spent."
  (format "request %s, given up, was not looked up: no answer%s; resume to try again"
          (techo-sync--asking record)
          (if spent (format " after %d requests" techo-sync-attempt-budget) "")))

(defun techo-sync--commit (id taken)
  "Keep TAKEN, a step of node ID's record that `techo-sync--take' gave.
The record commits with the event's other changes, its move record
handed back when nothing is left of it (`techo-sync--moves-settled')."
  (techo-store-put-record techo-sync--store id
                          (techo-sync--moves-settled (plist-get taken :record))))

(defun techo-sync--moves-settled (record)
  "Return RECORD less its move record once nothing is left of it, at rest.
No step queued, and no ID given up on the base RECORD rests on now: a
base advance settled each (`techo-queue-note-move', D2), so the record
is handed back to the upload for good (slice M3b4a).  Any other RECORD
as it is.  Pure."
  (let ((move (plist-get record :move)))
    (if (and move (eq (plist-get move :state) 'idle) (null (techo-queue-note-move record)))
        (plist-put (copy-sequence record) :move nil)
      record)))

(defun techo-sync--stop (id why &rest extra)
  "Stop node ID's sync and say WHY; put the plist EXTRA into its record too.
Nothing else of the record changes."
  (let ((record (techo-sync-record id)))
    (when record
      (setq record (plist-put record :stopped why))
      (cl-loop for (key value) on extra by #'cddr
               do (setq record (plist-put record key value)))
      (techo-store-put-record techo-sync--store id record))
    (techo-sync--log 'stop "%s: %s" (if record (techo-sync--name record) id)
                     why)))

(defun techo-sync--step (id event &optional context)
  "Feed EVENT, with CONTEXT, to node ID's machine and take the step it picks.
With no row for an event the client raises itself
\(`techo-sync--client-events') the Note waits (`techo-sync--wait');
with no row for any other, or values this slice cannot compute, it
stops.  Either way nothing changes but its mark.  Any step a waiting
Note takes ends the wait.  A dispatch that would freeze a save past a
limit is no step: the save is held instead (`techo-sync--freeze-held',
slice M3a1)."
  (let* ((record (techo-sync-record id))
         (held (techo-sync--freeze-held id record event))
         (taken (and (not held) (techo-sync--take record event context))))
    (cond
     (held nil)
     ((and (plist-get taken :no-row) (memq event techo-sync--client-events))
      (techo-sync--wait id event context taken))
     ((plist-get taken :stop)
      (techo-sync--stop id (plist-get taken :stop)))
     (t
      ;; Any step ends a wait, not only the step of the event waited on:
      ;; the Note is in another state now, and is due what that state says.
      (when (plist-get record :waiting)
        (setq taken (plist-put taken :record
                               (plist-put (plist-get taken :record) :waiting nil))))
      (techo-sync--commit id taken)
      (techo-sync--told-review record (plist-get taken :record))
      (let ((adopted (techo-sync--adopted-words record (plist-get taken :record)
                                                (plist-get taken :decision)))
            ;; What a head after a 412 made of a move (slice M3b4b).
            (moved (techo-sync--move-read-words record (plist-get taken :record)
                                                (plist-get taken :decision) event))
            ;; And of a Task command, or a review `status' resolved (slice M3c7).
            (commanded (or (techo-sync--command-read-words record (plist-get taken :record)
                                                           (plist-get taken :decision) event)
                           (techo-sync--status-resolved-words record (plist-get taken :record)
                                                              (plist-get taken :decision) event))))
        (when adopted (techo-sync--log 'user "%s" adopted))
        (when moved (techo-sync--log 'user "%s" moved))
        (when commanded (techo-sync--log 'user "%s" commanded)))
      (techo-sync--after-step id (plist-get taken :next)
                              (plist-get taken :sends) context)))))

(defun techo-sync--told-review (before after)
  "Tell the person a step from record BEFORE to AFTER put its Note in review."
  (when (and (plist-get after :review) (not (plist-get before :review)))
    (techo-sync--log 'user "%s is in review: %s" (techo-sync--name after)
                     (plist-get (plist-get after :review) :words))))

(defconst techo-sync--trash-held-words
  "its edit is kept here, and nothing is sent while it is there.  When it is on the server \
again you are told, and the edit goes at your next save of it or M-x techo-sync-resume"
  "What becomes of an edit to a Note in the server's trash (slice M3a4).")

(defun techo-sync--adopted-words (before after decision)
  "Return what the person is told of a 412's head archived or trashed, or nil.
BEFORE is the Note's record before the step, AFTER after it; DECISION
is Decide's on the head read after the 412 or after the give-up rule's
lookups (`techo-sync--decision').  Decide takes the head's state
\(slice M3a4): archived, the edit goes to the archived Note, which no
write brings out of the archive; in the server's trash, the edit is
kept and held (`techo-sync-held').  An edit the person sent on a base
in the trash (`techo-sync--released') that meets a head in the trash
is held again, and that is said (`techo-sync--trashed-again-words').
Told at the decision, once, inside the event that commits it: a
merge's write made again (`apply') is a step of its own, which tells
nothing of it (`techo-sync--apply-step'), and a held request's review
says it in words of its own (`techo-sync--life-words').  Nil for any
other step.  Pure."
  (let* ((head (if (consp (plist-get after :head)) (plist-get after :head)
                 (plist-get after :base)))
         (fact (plist-get decision :fact))
         (was (plist-get (plist-get before :base) :state))
         (name (techo-sync--name after)))
    (and (memq fact '(merge-kept merge-changes merge-conflict))
         (not (plist-get decision :restored))
         (pcase (plist-get head :state)
           ("archived"
            (and (not (equal was "archived"))
                 (format "%s is archived on the server: %s" name
                         (if (eq fact 'merge-conflict)
                             "keeping the file in its review sends the edit to the archived Note"
                           "its edit is sent to the archived Note"))))
           ("trashed" (if (equal was "trashed") (techo-sync--trashed-again-words before)
                        (techo-sync--in-the-trash-words after)))))))

(defun techo-sync--trashed-again-words (record)
  "Return the words of RECORD's edit held again for the server's trash.
Its edit went on a base in the trash, the person's release: shown out
of the trash by the feed (`:untrashed'), the Note is in it again; sent
for a newer revision no item showed (`:unread'), it is in the trash,
as the server's version read now shows.  Pure."
  (if (plist-get (plist-get record :untrashed) :unread)
      (techo-sync--in-the-trash-words record)
    (format "%s is in the server's trash again: %s" (techo-sync--name record)
            techo-sync--trash-held-words)))

(defun techo-sync--wait (id event context taken)
  "Make node ID wait: no row takes EVENT, which the client raised, with CONTEXT.
TAKEN is what `techo-sync--take' gave: the facts EVENT was judged on and
why no row takes them.  Nothing is sent, and nothing of the record
changes but its mark, `:waiting': the event, its CONTEXT less the sync
record (read again at each try), the facts and the words.  A lost
answer's request is no longer out: the mark holds its event, and its
context the request's token.  Each pump works the facts out again and
takes the event once they differ (`techo-sync--try-again'); a resume
clears the mark.  The person is told when the Note starts to wait;
tried again on new facts that no row takes either, it waits again,
quietly."
  (let* ((record (techo-sync-record id))
         (again (eq (plist-get (plist-get record :waiting) :event) event))
         (why (plist-get taken :no-row)))
    (techo-store-put-record
     techo-sync--store id
     (plist-put record :waiting
                (list :event event :facts (plist-get taken :facts) :why why
                      :context (cl-loop for (key value) on context by #'cddr
                                        unless (eq key :sync) append (list key value)))))
    (techo-sync--log (if again 'step 'wait) "%s waits: %s.  Nothing was sent; it is \
tried again when something changes, and M-x techo-sync-resume tries it now"
                     (techo-sync--name record) why)))

(defun techo-sync--landed (record)
  "Return why RECORD stalled reading its write landed back.
A lookup found it, or a replay showed it, at a revision since moved
on: its own request, or one given up earlier (the give-up rule).  Its
copy, at that revision, is read back (slice M3b1), and the budget of
requests was spent before that read was answered: a resume reads it."
  (let ((outcome (plist-get record :outcome)))
    (format "%s%s landed at revision %s%s, and its budget of %d requests was spent before \
that revision was read back; resume to read it"
            (if (techo-sync--given-up-landed-p record) "a write given up earlier" "the write")
            (if (stringp (car outcome)) (format " (request %s)" (car outcome)) "")
            (if (natnump (cdr outcome)) (cdr outcome) "unknown")
            (if (techo-sync--given-up-landed-p record) " after all" "")
            techo-sync-attempt-budget)))

(defun techo-sync--given-up-landed-p (record)
  "Return non-nil when RECORD's outcome is a given-up request's, not its own.
The give-up rule's lookup found that request landed after all."
  (let ((outcome (plist-get record :outcome)) (attempt (plist-get record :attempt)))
    (and outcome attempt (not (equal (car outcome) (plist-get attempt :rid))))))

(defun techo-sync--why (record state context)
  "Return why RECORD, now in STATE after CONTEXT's answer, stops in this slice.
CONTEXT may hold no answer: a dispatch, a restore or a resume."
  (let* ((answer (plist-get context :answer))
         (status (or (plist-get answer :status) (plist-get answer :error)))
         (code (or (alist-get 'code (techo-sync--json answer)) ""))
         ;; A read's 200 says nothing of why: only a refusal or a fault is named.
         (said (if (and answer (not (memql status '(200 201)))) (format "%s %s: " status code)
                 "")))
    (pcase state
      ('checking
       ;; A create's: an upload reads the head after its 412 (M2b3).
       (format "%sthe server holds a version this Note has not seen.  \
Merging a create is not in this slice: nothing was written, and the server's version \
was not read" said))
      ('handoff
       (if (memq (plist-get record :head) '(none gone))
           ;; A create of ours found landed, its node since gone (M3b1).
           (format "%sthe node a create of this Note made is gone on the server; re-keying is \
not in this slice: nothing was written, and nothing more is sent" said)
         ;; A move made on the server is taken (slice M3b3b); what stops
         ;; is a parent of the Note's own the server's does not share,
         ;; named for the head just read: both moved it, which is the
         ;; review `parent', M3b4b's.
         (format "%sthe Note is %s on the server, and its TECHO_PARENT puts it %s: it was moved \
on the server while a move of yours was to be made, and choosing between the two is not built \
yet: its edit is not merged, nothing was written, and nothing more is sent.  The file keeps \
your text.  Name the server's parent in its TECHO_PARENT and save, then M-x techo-sync-resume \
reads it again; or M-x techo-sync-forget stops syncing it" said
                 (techo-sync--parent-words (plist-get (plist-get record :head) :parent))
                 (techo-sync--parent-words
                  (plist-get (or (plist-get record :frozen) (plist-get record :save)) :parent)))))
      ('stalled (cond ((eq (plist-get record :result) 'unauthorized)
                       "the server refused the key (401): log in again")
                      ((and (plist-get record :unechoed)
                            ;; A PUT's count: no read after its 412 meets one.
                            (not (memq (plist-get record :stage) '(checking looking))))
                       ;; Its budget went on answers no Techo would send.
                       (let ((n (plist-get record :unechoed)))
                         (format "%d answer%s came without the request-ID echo (a \
proxy's?), and none was taken; resume to try again" n (if (= n 1) "" "s"))))
                      ((and (eq (plist-get record :machine) 'create)
                            (eq (plist-get record :stage) 'creating)
                            (plist-get record :may-have-landed))
                       ;; A request of its budget went unanswered: lost, or a
                       ;; 500 or 504.  The count is every request of the
                       ;; budget.  A budget the hold's answered reads spent
                       ;; says so, below.
                       (format "the create got no answer after %d requests; \
resume to try again" (or (plist-get record :sends) 0)))
                      ((eq (plist-get record :stage) 'fetching)
                       (techo-sync--landed record))
                      ;; The give-up rule's lookups after a 412 (M2b5).
                      ((and (eq (plist-get record :stage) 'looking) (not (plist-get record :held)))
                       (techo-sync--lookup-stall record))
                      ((or (null answer)
                           (not (or (plist-get answer :error)
                                    (memq (plist-get answer :status) '(500 503 504)))))
                       ;; The budget was found spent before a request went,
                       ;; at a dispatch or after an answer that was taken:
                       ;; nothing went unanswered at this step.
                       (format "its budget of %d requests is spent; resume to %s"
                               techo-sync-attempt-budget
                               (if (plist-get record :held) "read its node again"
                                 "try again")))
                      (t (format "no answer after %d requests"
                                 techo-sync-attempt-budget))))
      ('fetching (techo-sync--landed record))
      ('looking
       (format "%sa request given up is to be looked up before the server's version is \
merged, and that lookup is not in this slice: nothing was written" said))
      ('dead (format "%sthe node is gone on the server; re-keying is not in this \
slice" said))
      ('stopped (format "%sa request ID was used for another request, a client bug"
                        said))
      (_ (format "%sstate `%s' is not in this slice" said state)))))

(defun techo-sync--backoff-delay (sends)
  "Return the seconds before a create's resend, after SENDS requests of it."
  (min 60 (* techo-sync-backoff (expt 2 (max 0 (1- sends))))))

(defun techo-sync--mark-read-p (record)
  "Return non-nil during RECORD's read of its node for the restore mark.
A request held back after a restore (rule 5)."
  (plist-get record :held))

(defun techo-sync--carries-on-p (record state)
  "Return non-nil when the shell carries RECORD on from STATE."
  (let ((machine (plist-get record :machine)))
    (or (memq state (alist-get machine techo-sync--continues))
        (and (memq state (alist-get machine techo-sync--mark-reads))
             (techo-sync--mark-read-p record)))))

(defun techo-sync--sendable (record send)
  "Return the kind of request the send effect SEND is, if the shell sends it.
A create and a PUT; a read of the node, the head after a final 412
\(M2b3) or the restore mark's; a lookup, the give-up rule's after that
412 (M2b5), a create's echoed 412 among them (slice M3b1), or the
restore mark's; and a write of ours read back from its revision's copy
\(`getrev', slice M3b1).  RECORD is the Note's."
  (ignore record)
  (pcase send
    ('send-create 'create)
    ('send-put 'put)
    ('send-get 'get)
    ('send-getrev 'getrev)
    ('send-lookup 'lookup)))

(defun techo-sync--owe (id kind)
  "Owe node ID a request of KIND, and send it now if nothing stands in the way.
The wire takes one request at a time, a sync due sends only its own
read, a stopped or waiting Note sends nothing until it goes on, and
nothing is sent before the session signs in (a restart's steps come
first), while a command waits for the server, or while the client-wide
wait holds anything back, till its probe is answered
\(`techo-sync--gate'): the pump sends what is owed once it can."
  (let ((record (plist-put (techo-sync-record id) :owed kind)))
    (techo-store-put-record techo-sync--store id record)
    (unless (or techo-sync--out (plist-get record :stopped) (plist-get record :waiting)
                (null techo-sync--key) techo-sync--hold
                (plist-get techo-sync--down :until)
                (plist-get (techo-store-sync techo-sync--store) :suspect))
      (techo-sync--send-owed id))))

(defun techo-sync--send-owed (id)
  "Send the request node ID is owed."
  (let* ((record (techo-sync-record id)) (kind (plist-get record :owed)))
    (techo-store-put-record techo-sync--store id (plist-put record :owed nil))
    (techo-sync--send-note id kind)))

(defun techo-sync--unmarked-write (record kind)
  "Return why RECORD's write of KIND may not go, for want of a mark; or nil.
A PUT carries its base's mark, the record's `:base-mark'; a create the
mark synced to (rule 2).  A client that keeps marks never sends a write
without one: a base an earlier build kept with no mark is read again
only by enrolling the Note again."
  (pcase kind
    ('put (and (null (plist-get record :base-mark))
               "its base holds no restore mark, so its PUT would carry none; \
nothing was sent.  Forget the Note and enrol it again"))
    ('create (and (null (plist-get (techo-store-sync techo-sync--store) :synced))
                  "no restore mark is held, so its create would carry none; \
nothing was sent"))))

(defun techo-sync--after-step (id state sends context)
  "Carry node ID on after a step to STATE that asked for SENDS, CONTEXT's.
A write that would carry no restore mark stops the Note instead
\(`techo-sync--unmarked-write')."
  (let* ((record (techo-sync-record id))
         (kind (and sends (techo-sync--sendable record (car sends))))
         (unmarked (and kind (techo-sync--unmarked-write record kind))))
    (cond ((cdr sends)
           (techo-sync--stop id (format "one step asked for two requests: %S"
                                        sends)))
          ;; A read's stand-in, held by a restore and found as it was, is
          ;; never sent: the Task rests on the base (the review of slice M3c7).
          ((techo-sync--stand-in-due-p record state)
           (techo-sync--stand-in-dropped id))
          (unmarked (techo-sync--stop id unmarked))
          (kind (techo-sync--owe id kind))
          ((plist-get record :stopped) nil)
          ;; Both moved it: a review `parent', not a stop (slice M3b4b).
          ((and (eq state 'handoff) (techo-sync--third-parent-p record))
           (techo-sync--parent-review id))
          ;; Both changed its status: the review `status', at rest (slice M3c7).
          ((and (eq state 'review) (eq (plist-get record :machine) 'upload)
                (eq (plist-get (plist-get record :review) :reason) 'status))
           (techo-sync--status-review id))
          ((or (car sends) (not (techo-sync--carries-on-p record state)))
           (techo-sync--stop id (techo-sync--why record state context)))
          ((and (equal (alist-get 'code (techo-sync--json (plist-get context :answer)))
                       "props_too_large")
                (eq state 'refused))
           ;; Slice M3a1: the one limit judged only by the server, as it
           ;; stores the props (`techo-sync-props-most').
           (techo-sync--log 'refused "%s: the server refused the save: its props are more than %d \
bytes as the server stores them (413 props_too_large).  The file is kept as it is, and nothing is \
sent again till a save that differs" (techo-sync--name record) techo-sync-props-most)
           (techo-sync--promoted-waits id))
          ((and (eq state 'refused) (plist-get context :answer))
           (let* ((answer (plist-get context :answer))
                  (json (techo-sync--json answer))
                  ;; A create refused for its parent, in the trash (slice M3b5).
                  (parent (and (eq (plist-get record :machine) 'create)
                               (null (plist-get record :base))
                               (eql (plist-get answer :status) 409)
                               (techo-sync--refused-parent-words
                                (plist-get (or (plist-get record :frozen) (plist-get record :save))
                                           :parent)
                                (alist-get 'code json)))))
             (if parent
                 (techo-sync--log 'refused "%s: the server refused the save (%s): %s.  Then \
M-x techo-sync-retry, or a save, sends it again" (techo-sync--name record)
                                  (techo-sync--status-words 409 (alist-get 'code json)) parent)
               (techo-sync--log
                'refused "%s: the server refused the save: %s %s %s.  Change \
the Note and save again"
                (techo-sync--name record) (plist-get answer :status)
                (or (alist-get 'code json) "") (or (alist-get 'detail json) "")))
             ;; A Note promoted out of waits for it (D9, slice M3c8b).
             (techo-sync--promoted-waits id)))
          ((eq state 'established) (techo-sync--hand-off id))
          ((and (eq (plist-get record :machine) 'create) (memq state '(merging review))
                (plist-get record :base))
           ;; A create of ours found landed, decided on revision 1 read
           ;; back: a merge, or a review, the upload's to take (M3b1).
           (techo-sync--hand-off-decided id))
          ((and (eq state 'creating) (plist-get record :may-have-landed))
           ;; A create with no answer is sent again, later: the shell's
           ;; backoff, longer for each request of its budget.  The table
           ;; stalls it once that budget is spent.
           (let ((delay (techo-sync--backoff-delay
                         (or (plist-get record :sends) 1))))
             (techo-store-put-record techo-sync--store id
                                     (plist-put record :retry-at
                                                (+ (float-time) delay)))
             (run-at-time delay nil #'techo-sync--pump-timer))))))

(defconst techo-sync--hand-off-keys
  '(:intent :behind :gone :shape :context :conflict :missing :id-changed :held-context :stopped
    :review :settle :owed :in-flight :retry-at :promotion :dependency)
  "The keys a create record hands to its upload record as they are, when set.
Besides those each hand-off builds anew (`techo-sync--hand-off',
`techo-sync--hand-off-decided'): what the feed left waiting past the
base and a node gone (`:behind', `:gone'), a Task's shape and the
context it was read by (slice M3c4), and every mark that holds a node
back (`techo-sync--may-step-p', `techo-sync--own-hold'): an ID in two
files, a Task gone from its file, its ID edited there, or held for its
file's context, a stop, a review, a settle, a request out or owed, a
backoff, a promotion out of the Note open (`:promotion'), and the Task
its next edit waits for (`:dependency', slice M3c8b); and a write of
Techo's not acknowledged (`:intent'), which holds a Task arriving
\(`:arrival', slice M3c8c) and which no create record has.  A spec reads
those functions' forms and fails when one reads a key no hand-off
keeps (slice M3c4's second review).")

(defun techo-sync--hand-off (id)
  "Start node ID's upload record from its established create record.
The base, with its state and parent, the latest save, the agreement
and the tag correspondence go to the upload machine, as note-create.md
says.  So do a revision the feed left waiting past the base
\(`:behind'), a node gone on the server (`:gone') and a latest save
held for a limit (`:prechecked', slice M3a1), judged again on the
base, as the replace it now is (`techo-sync--held-again')."
  (let ((created (techo-sync-record id)))
    (techo-store-put-record
     techo-sync--store id
     ;; Judged as a create, a hold is judged again as the replace it is now.
     (techo-sync--held-again
      (append
       (list :id id :file (plist-get created :file) :hash (plist-get created :hash)
            :prechecked (plist-get created :prechecked)
            :machine 'upload :state (plist-get techo-machine-upload :initial)
            :save (plist-get created :save) :base (plist-get created :base)
            :agreed (plist-get created :agreed)
            :agreed-hash (plist-get created :agreed-hash)
            :tag-ack (plist-get created :tag-ack) :ids (plist-get created :ids)
            :outcome (plist-get created :outcome) :live (plist-get created :live)
            ;; The base was read under the mark synced to (rule 1).
            :base-mark (plist-get (techo-store-sync techo-sync--store) :synced)
            :sends 0 :generation 0)
      ;; The step that made the base settled `:behind' already.  A Task
      ;; keeps its shape and the context it was read by (slice M3c4), and
      ;; every mark that holds it back.
      (cl-loop for key in techo-sync--hand-off-keys
               when (plist-get created key) append (list key (plist-get created key))))))
    ;; Its create applied: a Note whose edit waited for it no longer does.
    (techo-sync--dependency-met id)
    (techo-sync--log 'step "%s: created at revision %s; the upload machine \
takes it" (techo-sync--name created)
                     (plist-get (plist-get created :base) :revision))))

(defun techo-sync--hand-off-decided (id)
  "Start node ID's upload record from its create record, in its decision.
A create of ours found landed (its outcome), revision 1 read back as
the true base, and the head decided against it (slice M3b1): a merge to
write into the file (`merging'), or a review for the person (`review').
Each is the upload's to take, by its merge's apply
\(`techo-sync--apply-due') or a resolve, as after an upload's 412: the
upload record starts in the same state, its base revision 1, read under
the mark synced to, its head the one decided on, its result and its
review, and the rest as `techo-sync--hand-off' gives them.  No agreement
moves: the file agreed with no version yet.  Nothing is sent."
  (let ((created (techo-sync-record id)))
    (techo-store-put-record
     techo-sync--store id
     (techo-sync--held-again
      (append
       (list :id id :file (plist-get created :file) :hash (plist-get created :hash)
             :prechecked (plist-get created :prechecked)
             :machine 'upload :state (plist-get created :state)
             :save (plist-get created :save) :base (plist-get created :base)
             :head (plist-get created :head) :result (plist-get created :result)
             :tag-ack (plist-get created :tag-ack) :ids (plist-get created :ids)
             :outcome (plist-get created :outcome) :live (plist-get created :live)
             :base-mark (plist-get (techo-store-sync techo-sync--store) :synced)
             :sends 0 :generation 0)
       (cl-loop for key in techo-sync--hand-off-keys
                when (plist-get created key) append (list key (plist-get created key))))))
    (techo-sync--dependency-met id)
    (techo-sync--log 'step "%s: a create of it landed, read back at revision 1; the upload \
machine takes its %s" (techo-sync--name created)
                     (if (eq (plist-get created :state) 'merging) "merge" "review"))))

;;;; A Note's move (slice M3b4a)

;; The owner's decision O5: a Note's move runs on the queue table, its
;; content on the create and upload tables, and the two hand over at
;; rest only.  The move is asked for by the file, as every step is
;; (body-contract.md, "Where each queue step comes from"): a save whose
;; TECHO_PARENT names another parent than the one its node will be
;; under once its moves are made (`techo-sync--move-wanted').  That
;; save is the person's command, and it is durable in the record's
;; latest save.  The queue sees the step it asks for behind the
;; content slot (`techo-queue-note-view'), so content goes first and a
;; move that waits on its new parent lets the content pass.  When the
;; upload rests (`idle', nothing given up, no edit to send) and the
;; step may go, the move record (`:move', a queue record) is handed
;; the upload's base and mark as they are then (`techo-queue-note-move'),
;; takes the command and its dispatch through the queue table, and the
;; move goes, frozen on that base and mark.  The record keeps no base,
;; mark or target of its own (round 2): each take is handed the
;; upload's, and a refused move goes where the latest save says.  Only
;; an applied answer or a replay at the revision the move made gives
;; the upload's base the move's revision and parent, nothing else
;; (`techo-sync--move-taken').  While the move record holds a request
;; out, refused or read, or an ID given up, it is kept; with none, it
;; goes.

(defconst techo-sync--task-ops '(done wontdo reopen)
  "The Task commands: the ops of a status step (slice M3c6).")

(defconst techo-sync--move-rests '(idle out refused stalled)
  "The states of a Note's move record the shell carries a Note on from.
A move's `read', after its 412 or a replay past the revision it was
sent on, is handed to the upload at once, which reads the node and
decides (`techo-sync--move-reread', slice M3b4b); a restore learnt
while one is out puts it back at rest (`techo-sync--move-restored').
`look' and `review' are never reached by a Note's move: the shell
stops on them.")

(defun techo-sync--move-rereadable-p (move)
  "Return non-nil when the upload may read and decide for MOVE, its move record.
MOVE is in `read', after a 412 or a replay past: it holds a true base,
the base it was sent on or the one it made, and no restore holds it.
A Task command's replay past holds the revision of its copy instead
\(`:copy'), which the upload reads first (slice M3c7: the guide, \"What
comes back\", keeps one for `done', `wontdo' and `reopen').
Nothing reaches a held `read' or one with no true base today: a
`restored' answer is set aside, its sync learns the restore first, and
`techo-sync--move-restored' puts a move out at rest; a Note's move
always has a base.  The check stays as a guard, for a read the upload
could not decide would freeze a move on nothing.  Pure."
  (and (eq (plist-get move :state) 'read) (not (plist-get move :held))
       (or (consp (plist-get move :true-base))
           ;; A Task command's copy, to read (slice M3c7).
           (and (memq (techo-sync--step-op move) techo-sync--task-ops)
                (natnump (plist-get move :copy))))))

(defun techo-sync--move-wanted (record)
  "Return (PARENT) when RECORD's latest save asks for a move under PARENT; or nil.
An upload's record, its node on the server: its TECHO_PARENT names
another parent than the one the node will be under once its moves
are made (`techo-sync--moved-parent').  Not one the server is known
to hold the node under already (`techo-sync--newer-parent'): that
agrees, and no move is asked for (slice M3b3b).  Not a save held for
its parent (`techo-sync--parent-held'), which asks for nothing till a
save names a parent it can go in.  PARENT nil is the top level.
Pure."
  (let ((save (plist-get record :save)))
    (and (eq (plist-get record :machine) 'upload) (plist-get record :base) save
         (not (techo-sync--parent-rule-p (techo-sync-precheck-hold record)))
         (let ((parent (plist-get save :parent))
               (newer (techo-sync--newer-parent record)))
           (and (not (equal parent (techo-sync--moved-parent record)))
                (not (and newer (equal parent (car newer))))
                (list parent))))))

(defun techo-sync--moved-parent (record)
  "Return the parent RECORD's node will be under once its move out is made.
The parent of the move out or stalled, whose request may land; else its
base's.  A refused move holds no parent: it goes where the latest save
says, when it is retried (round 2).  Pure."
  (let* ((move (plist-get record :move))
         (attempt (and (memq (plist-get move :state) '(out stalled)) (plist-get move :attempt))))
    (if attempt
        (plist-get (plist-get attempt :step) :arg)
      (plist-get (plist-get record :base) :parent))))

(defun techo-sync--moved-or-wanted (record)
  "Return the parent RECORD's node is to go under, by a move of its own.
The one its latest save asks for, else the one its move out would
leave it under (`techo-sync--moved-parent').  Pure."
  (let ((wanted (techo-sync--move-wanted record)))
    (if wanted (car wanted) (techo-sync--moved-parent record))))

(defun techo-sync--move-busy-p (record)
  "Return non-nil while RECORD's move is not at rest: out, refused, read, stopped.
The upload sends nothing then, and the feed writes nothing into its
file (`techo-sync-local-edit-p').  Pure."
  (let ((move (plist-get record :move)))
    (and move (not (eq (plist-get move :state) 'idle)))))

(defun techo-sync--move-pending-p (record)
  "Return non-nil while RECORD has a move of its own to make, or not at rest.
A move its latest save asks for (`techo-sync--move-wanted'), or one
out, refused or read (`techo-sync--move-busy-p').  An ID given up alone
is not one: it is settled by the next base advance
\(`techo-queue-note-move').  Pure."
  (or (techo-sync--move-busy-p record)
      (and (techo-sync--move-wanted record) t)))

(defun techo-sync--move-due-p (record)
  "Return non-nil when RECORD's move may be handed to the queue table and sent now.
The upload rests with nothing given up (the owner's decision O5) and,
its content slot empty or held, the queue's next step is a move
\(`techo-queue-eligible' on the view, operations.md C and E): its new
parent's create answered, the parent not in the trash.  Reads the
store."
  (and (eq (plist-get record :machine) 'upload) (eq (plist-get record :state) 'idle)
       (null (plist-get record :given-up)) (not (techo-sync--move-busy-p record))
       (let ((view (techo-sync--queue-view record)))
         (eq (plist-get (car (techo-queue-eligible view (techo-sync--queue-context view))) :op)
             'move))))

(defun techo-sync--move-context (record move &rest context)
  "Return the queue's CONTEXT for a step of RECORD's move record MOVE.
The views of the parents its steps, and the move RECORD's save asks
for, name (`techo-sync--node-view'), the sync record and the client's
step counter (`:queue-seq', 1 before the first step).  Reads the
store."
  (let ((parents (append (mapcar (lambda (step) (plist-get step :arg)) (techo-queue-steps move))
                         (techo-sync--move-wanted record)
                         ;; The step a refused move held, which the core
                         ;; judges a retry's orphan by before the take.
                         (mapcar (lambda (step) (plist-get step :arg))
                                 (plist-get (plist-get record :move) :queue)))))
    (append context
            (list :records (delq nil (mapcar #'techo-sync--node-view (delete-dups parents)))
                  :sync (techo-store-sync techo-sync--store)
                  :seq (or (techo-sync-field :queue-seq) 1)))))

(defun techo-sync--move-take (record move event context)
  "Take EVENT, with CONTEXT, on RECORD's move record MOVE; change nothing.
Return what `techo-queue-take' does, (:record M :sends S :client C
...) or (:stop WHY).  An answer's events raised on other nodes are
left out: a Note's views work out what waits on what each time."
  (techo-queue-take move event (apply #'techo-sync--move-context record move context)))

(defun techo-sync--move-taken (record move &optional landed)
  "Return RECORD once its move record has become MOVE, the take's.
LANDED, the node the move made, given by the step of an applied answer
or a replay at that revision (`techo-sync--move-step'), and only then,
gives the upload's base the revision and the parent it has, nothing
else, for a move changes nothing else (the guide, \"Folders\"), and a
Task's props, the server's at that revision, for a Task command sets
its `status' and `closed' alone and its answer has no body (the guide,
\"A Task\"; slice M3c6): the base keeps its prose.  Under the mark the
answer was judged under, MOVE's; and its agreement: the latest save,
when its content is the agreed one, it names that parent and its
keyword shows that status, is the file agreeing with the node, else
the agreement takes the parent and the status alone.  No other step
moves the base (round 2): a move at rest on another revision is no
landing.  MOVE is kept without what it
was handed (`techo-queue-note-move-kept') while it holds a request out,
refused or read, or an ID given up at RECORD's base; else it goes,
handed back.  Pure."
  (let ((record (copy-sequence record)))
    (when landed
      (let* ((parent (plist-get landed :parent)) (agreed (plist-get record :agreed))
             (task (equal (plist-get (plist-get record :base) :kind) "task"))
             ;; A Task's props are the server's at that revision: a command
             ;; sets its `status' and `closed', and nothing else (slice
             ;; M3c6); a move leaves them as they were.
             (status (lambda (value) (if task (techo-sync--with-status value landed) value))))
        (setq record (plist-put record :base
                                (thread-first (copy-sequence (plist-get record :base))
                                              (plist-put :revision (plist-get landed :revision))
                                              (plist-put :parent parent))))
        (when task
          (setq record (plist-put record :base (plist-put (plist-get record :base) :props
                                                          (plist-get landed :props)))))
        (setq record (plist-put record :base-mark (plist-get move :base-mark)))
        (cond ((and (not (techo-sync-pending-p record))
                    (equal (plist-get (plist-get record :save) :parent) parent)
                    (equal (or (car (techo-sync--finished (plist-get record :save))) "TODO")
                           (techo-sync--server-status record)))
               (setq record (plist-put record :agreed (plist-get record :save)))
               (setq record (plist-put record :agreed-hash (plist-get record :hash))))
              (agreed
               (setq record (plist-put record :agreed
                                       (funcall status (techo-sync--with-parent agreed parent))))))
        (setq record (techo-sync-behind-settled record))))
    (techo-sync--moves-settled
     (plist-put record :move (techo-queue-note-move-kept move)))))

(defun techo-sync--move-step (id event &optional context)
  "Take EVENT, with CONTEXT, on node ID's move record, and carry the Note on.
The record as the queue table takes it now, handed the upload's base
and mark and the parent the latest save asks for
\(`techo-queue-note-move').  A step no row takes stops the Note, in
words, its move record as it was: nothing is sent.  A step to `read',
a 412 or a replay past the revision the move was sent on, is kept and
handed to the upload at once, which reads the node and decides, the
person asked for nothing (`techo-sync--move-reread', slice M3b4b);
one the upload cannot read for, held by a restore or with no true
base, stops the Note in words.  Any other step into a state the shell
carries no Note on from (`techo-sync--move-rests') is kept, and stops
it.  Else the step commits with the client's step counter, the
request it sends is owed, and the person is told what became of the
move.  An applied answer or a replay at the revision the move made, at
rest again, gives the upload's base its revision and parent
\(`techo-sync--move-taken').  A restore learnt while the move was out
holds it, and the shell puts it back at rest, its request given up
\(`techo-sync--move-restored').  In the event open."
  (let* ((record (techo-sync-record id))
         (move (or (techo-queue-note-move record (techo-sync--move-wanted record)
                                          (techo-sync--status-wanted record))
                   (techo-queue-note-move-new record)))
         (status (memq (techo-sync--step-op move) techo-sync--task-ops))
         (taken (techo-sync--move-take record move event context))
         (after (plist-get taken :record))
         (landed (and (memq event '(applied replayed)) (eq (plist-get after :state) 'idle)
                      (plist-get after :base))))
    (cond
     ((plist-get taken :stop)
      ;; A Task command's 409 meets no row of the queue table (slice M3c6).
      (techo-sync--stop id (format "its %s was not taken: %s" (if status (car status) "move")
                                   (plist-get taken :stop))))
     ((and (eq event 'restore-learned) (eq (plist-get after :state) 'read))
      (techo-sync--move-restored id record move after))
     ((techo-sync--move-rereadable-p after)
      ;; Carried on at once (slice M3b4b): the upload reads the head.
      (techo-sync--commit id (list :record (techo-sync--move-taken record after)))
      (techo-sync--move-reread id))
     ((not (memq (plist-get after :state) techo-sync--move-rests))
      (techo-sync--commit id (list :record (techo-sync--move-taken record after)))
      (techo-sync--stop id (if status (techo-sync--status-stop-words record after context)
                             (techo-sync--move-stop-words record after context))))
     (t
      (techo-sync--commit id (list :record (techo-sync--move-taken record after landed)))
      (let ((seq (plist-get (plist-get taken :client) :queue-seq)))
        (unless (eql seq (techo-sync-field :queue-seq))
          (techo-store-set-field techo-sync--store :queue-seq seq)))
      (if status (techo-sync--status-said record move after context)
        (techo-sync--move-said record move after context))
      (when (plist-get taken :sends) (techo-sync--owe id 'move))))))

(defun techo-sync--move-restored (id record move after)
  "Put node ID's move, held by a restore learnt while it was out, back at rest.
RECORD is the Note's before, MOVE its move record as taken, AFTER the
queue table's step, `restore-learned', to `read', its request held.
The queue's read and lookups of a held move are M3b4b's; here the held
request is given up, kept till a base advance settles it, and nothing
is frozen: the feed reads every Note again after a restore
\(`techo-sync--start-again').  Once this one is read: as it was, its
base stands under the new mark, and the move its latest save asks for
goes on it with a new request ID; already under the move's parent, and
nothing else changed, with no edit pending, the move is taken as made
\(`techo-sync--move-made-p'); past it otherwise, the read is a review
`restored', as any Note's with a local edit.
No row of the table takes it back to
rest: a shell departure, as `techo-sync--move-reread' is.  The person
is told.  In the event open."
  (ignore move)
  (let* ((held (plist-get after :attempt))
         (rest (techo-queue-note-move-rest after))
         (rest (plist-put rest :given-up (append (plist-get rest :given-up)
                                                 (and (plist-get held :rid) (list held))))))
    (techo-sync--commit id (list :record (techo-sync--move-taken record rest)))
    (if (memq (plist-get (plist-get held :step) :op) techo-sync--task-ops)
        ;; A Task command (slice M3c6).
        (techo-sync--log 'user "%s: the server was restored while its %s was out: once the Task \
is read again, it goes again, or is found made" (techo-sync--name record)
                         (plist-get (plist-get held :step) :op))
      (techo-sync--log 'user "%s: the server was restored while its move %s was out: once the \
Note is read again, the move goes again, or is found made" (techo-sync--name record)
                       (techo-sync--parent-words (plist-get (plist-get held :step) :arg))))))

(defun techo-sync--move-dispatch (id)
  "Hand node ID's move to the queue table, and send it: one event.
The move the latest save asks for (`techo-sync--move-wanted') is the
person's command, taken through the table on the move record handed
the upload's base and mark as they are now; the dispatch then freezes
it with a new request ID (`techo-sync--move-step').  Never a parent a
step was given before: the save's is worked out at each dispatch
\(round 2)."
  (let* ((record (techo-sync-record id))
         (wanted (techo-sync--move-wanted record))
         (move (or (techo-queue-note-move record wanted) (techo-queue-note-move-new record)))
         (unmarked (techo-sync--unmarked-write record 'put)))
    (cond
     ;; A move carries its base's mark, as a PUT does (rule 2).
     (unmarked (techo-sync--stop id unmarked))
     ((null wanted) nil)
     (t
      (let ((taken (techo-sync--move-take record move 'command
                                          (list :command (list :op 'move :arg (car wanted))))))
        (if (or (plist-get taken :stop) (null (plist-get (plist-get taken :record) :queue)))
            (techo-sync--stop id (format "its move under %s was not taken: %s"
                                         (techo-sync--parent-name (car wanted))
                                         (or (plist-get taken :stop) "the queue refused it")))
          ;; The step queued, kept only for the dispatch that follows at once.
          (let* ((queued (plist-get taken :record))
                 (frozen (techo-sync--move-take record queued 'dispatch
                                                (list :rid-new (techo-sync-uuid)))))
            (if (plist-get frozen :stop)
                (techo-sync--stop id (format "its move was not taken: %s" (plist-get frozen :stop)))
              (techo-sync--commit id (list :record (techo-sync--move-taken
                                                    record (plist-get frozen :record))))
              (techo-store-set-field techo-sync--store :queue-seq
                                     (plist-get (plist-get frozen :client) :queue-seq))
              (when (plist-get frozen :sends) (techo-sync--owe id 'move))))))))))

(defun techo-sync--move-dropped (id)
  "Drop node ID's refused move, which its latest save no longer asks for.
The person put its TECHO_PARENT back where the node is (round 2): the
queue table's `cancel', nothing written, the refused request's ID kept
given up till a base advance settles it.  The edit the move held back
then goes.  The person is told.  In the event open."
  (let* ((record (techo-sync-record id))
         (move (techo-queue-note-move record))
         (taken (techo-sync--move-take record move 'cancel nil)))
    (if (plist-get taken :stop)
        (techo-sync--stop id (format "its refused move, no longer asked for, was not dropped: %s"
                                     (plist-get taken :stop)))
      (techo-sync--commit id (list :record (techo-sync--move-taken record (plist-get taken :record))))
      (if (techo-sync--status-step-p record)
          ;; A refused Task command (slice M3c6).
          (techo-sync--log 'user "%s: its refused %s is dropped, for its keyword shows its status \
on the server, %s, again" (techo-sync--name record) (techo-sync--step-op (plist-get record :move))
                           (techo-sync--server-status record))
        (techo-sync--log 'user "%s: its refused move is dropped, for its TECHO_PARENT names where it \
is on the server again" (techo-sync--name record))))))

(defun techo-sync-move-request (record)
  "Return the move RECORD's move record froze: `POST .../move'.
Its body names the parent.
`{\"parent\": ID}', or null for the top level (the guide, \"Folders\");
`If-Match' the revision it was frozen on, its request ID and the mark
its base was read under, as every write carries them."
  (let* ((attempt (plist-get (plist-get record :move) :attempt))
         (parent (plist-get (plist-get attempt :step) :arg)))
    (techo-http-with-mark
     (techo-http-make-request
      "POST" (techo-sync--url (concat "/v1/nodes/" (plist-get record :id) "/move"))
      `(("If-Match" . ,(concat "\"" (number-to-string (plist-get attempt :if-match)) "\""))
        ("Techo-Request-Id" . ,(plist-get attempt :rid)))
      `((parent . ,(or parent :null))))
     (plist-get attempt :mark))))

(defun techo-sync--move-node (json)
  "Return JSON, a move's answer's node, which has no body, as the queue's node.
No prose: the queue keeps its base's (`techo-queue--with-prose'), for a
move changes none.  Nil for none.  Pure."
  (let ((node (techo-sync--node json)))
    (and node (let ((out (techo-queue-note-node node)))
                (cl-remf out :text)
                out))))

(defun techo-sync-move-answer (answer rid)
  "Return ANSWER to a move sent with the request ID RID, decoded for the queue.
\(EVENT . DECODED): EVENT the queue's (`techo-queue-answer-event'),
DECODED its (:rid :status :code :replayed :revision :node).  No answer
at all, a 5xx, a 429, or an answer that is not Techo's word, for it
does not carry RID back (the guide, \"The echo\"), is `timeout': the
same request goes again within its budget.  A 401, and a request the
transport would not send, are nil: nothing is decided, and the move
goes again once it can.  Pure."
  (let* ((status (plist-get answer :status))
         (json (techo-sync--json answer))
         (replayed (equal (techo-http-header answer "techo-replayed") "true"))
         (decoded (list :rid rid :status status :code (alist-get 'code json)
                        :replayed replayed
                        :revision (alist-get 'revision json)
                        :node (techo-sync--move-node (if replayed (alist-get 'node json) json)))))
    (cond ((memq (plist-get answer :error) '(refused)) nil)
          ((eql status 401) nil)
          ((or (techo-sync-failure answer) (not (techo-sync--echo-p answer rid)))
           (cons 'timeout nil))
          (t (cons (techo-queue-answer-event decoded) decoded)))))

(defun techo-sync--move-answer (id rid answer token)
  "Take ANSWER, to node ID's move sent with the request ID RID, as its event.
TOKEN is the request's callback token.  The answer goes through the
client's sync first (`techo-sync--sync-answer'); the queue judges it
with the mark facts it shows (`techo-sync--note-mark-facts'), and one
a mark sets aside changes nothing: the move is sent again once the
sync decides, after the shell's backoff for a mark left behind.  An
answer with no event leaves the move out, to go again.  An answer for
a Note forgotten meanwhile is passed over."
  (when (techo-sync-record id)
    (techo-sync--move-answer-1 id rid answer token)))

(defun techo-sync--move-answer-1 (id rid answer token)
  "Take ANSWER to node ID's move sent with RID; see `techo-sync--move-answer'.
TOKEN is the request's callback token."
  (let* ((record (thread-first (techo-sync-record id) (plist-put :in-flight nil)))
         (sync (techo-store-sync techo-sync--store))
         (decoded (techo-sync-move-answer answer rid))
         (event (car decoded)))
    (ignore token)
    (techo-store-put-record techo-sync--store id record)
    (when (plist-get answer :status)
      (techo-sync--sync-answer
       answer (and (null (techo-http-mark answer)) (eq event 'restored)
                   (equal (plist-get (plist-get (plist-get record :move) :attempt) :mark)
                          (plist-get sync :synced)))))
    (when (memq 'mark-old (techo-sync-sync-answer-facts sync answer nil))
      ;; A mark left behind: the move goes again after the backoff.
      (techo-sync--later
       id (techo-sync--backoff-delay (max 1 (or (plist-get (plist-get record :move) :sends) 1)))))
    (cond
     ((null event))
     ;; Rules 3 and 4, before the table, as a write's answer is set aside
     ;; (`techo-sync--note-answer'): a sync due, a mark left behind or
     ;; another mark.  The move stays out, to go again once the sync
     ;; decides (`move-again').
     ((and (cdr decoded) (techo-sync-set-aside-p sync answer event))
      (techo-sync--log 'step "%s: its move's answer %s set aside by its restore mark (%s)"
                       (techo-sync--name record) event
                       (or (techo-http-mark answer) "a sync is due")))
     (t (techo-sync--move-step
         id event (and (cdr decoded)
                       (list :answer (cdr decoded) :sync sync
                             :mark-facts (techo-sync--note-mark-facts sync answer event))))))))

(defun techo-sync--move-said (before move after context)
  "Tell the person what a step took the move of BEFORE's Note to: AFTER, from MOVE.
Made: the Note is under its new parent.  Refused: by the server, with
its code, and both ways out, `techo-sync-retry' and `techo-sync-cancel'
\(the owner's decision O6).  Stalled: its budget spent, and the way on.
CONTEXT is the step's.  Nothing for any other step."
  (let* ((name (techo-sync--name before))
         (step (plist-get (plist-get move :attempt) :step))
         (where (techo-sync--parent-words (plist-get step :arg))))
    (pcase (cons (plist-get move :state) (plist-get after :state))
      ('(out . idle)
       (techo-sync--log 'user "%s is moved %s" name where))
      ('(out . refused)
       (let* ((decoded (plist-get context :answer))
              ;; Refused for its new parent, in the trash (slice M3b5).
              (parent (and (eql (plist-get decoded :status) 409)
                           (techo-sync--refused-parent-words (plist-get step :arg)
                                                             (plist-get decoded :code)))))
         (techo-sync--log
          'refused "%s was not moved %s: the server refused it (%s)%s.  M-x techo-sync-retry \
sends the move again; M-x techo-sync-cancel drops it and puts its TECHO_PARENT back %s"
          name where (techo-sync--status-words (plist-get decoded :status) (plist-get decoded :code))
          (if parent (concat ": " parent) "")
          (techo-sync--parent-words (plist-get (plist-get before :base) :parent)))))
      ('(out . stalled)
       (techo-sync--stop (plist-get before :id)
                         (format "its move %s got no answer after %d requests; resume to send \
it again" where techo-queue-attempt-budget))))))

(defun techo-sync--move-stop-words (before move context)
  "Return why BEFORE's Note stops: a step left its move in MOVE's state.
A 412 to it, or a replay past the revision it was sent on: the
server's version is to be read, which a resume has the upload do
\(`techo-sync--move-reread').  A 404: the node is gone (Dead).  A
request ID used twice: a client bug.  CONTEXT is the step's."
  (let* ((decoded (plist-get context :answer))
         (said (if decoded (format "%s %s: " (plist-get decoded :status)
                                   (or (plist-get decoded :code) ""))
                 ""))
         (attempt (plist-get (plist-get before :move) :attempt))
         (where (techo-sync--parent-words (plist-get (plist-get attempt :step) :arg))))
    (pcase (plist-get move :state)
      ('dead (format "%sthe node is gone on the server; re-keying is not in this slice" said))
      ('stopped (format "%sa request ID was used for another request, a client bug" said))
      (_ (format "%sits move %s met a newer version on the server than the one it was sent on.  \
Nothing was written and nothing more is sent; the file keeps your text and its TECHO_PARENT.  \
M-x techo-sync-resume reads the server's version and decides again" said where)))))

;;;; A Task's status step (slice M3c6)

;; The owner's decision C6: a Task command (`done', `wontdo', `reopen')
;; runs on the queue table, in the node's one queue-table record, the
;; move's (`:move'), handed over at rest and handed back exactly as a
;; move is.  The command is asked for by the file: a saved keyword that
;; maps to another status than the one the node will have once its
;; status step out is made (`techo-sync--status-wanted').  It is worked
;; out from the latest save at each dispatch (A7): DONE then TODO saved
;; before it goes sends nothing, and a keyword of the same status, NEXT
;; for TODO, asks for none.  The queue sees it after the content slot
;; and the move (`techo-queue-note-view'): content goes first, then a
;; move, then the command, which passes a move waiting on its new
;; parent, and waits, held, on a base in the server's trash.  Its
;; request has no body (`techo-sync-status-request'); its 200, which has
;; no body either, gives the base its revision, `status' and `closed',
;; the base keeping its prose (`techo-sync--move-taken').  A 412, or a
;; replay past the revision it was sent on, is read at once (slice M3c7,
;; `techo-sync--command-reread').

(defun techo-sync--status-op (status)
  "Return the Task command to take a Task to STATUS.
`done' for DONE, `wontdo' for WONTDO, `reopen' for TODO: the queue's
targets (`techo-queue-targets').  Pure."
  (seq-find (lambda (op) (equal (alist-get op techo-queue-targets) status)) techo-sync--task-ops))

(defun techo-sync--step-op (move)
  "Return the op of the step in MOVE, a node's queue-table record; or nil.
Its frozen request's, else the landing it reads for, else its first
step queued, a refused one.  Pure."
  (plist-get (or (plist-get (plist-get move :attempt) :step)
                 (plist-get (plist-get move :landing-taken) :step)
                 (car (plist-get move :queue)))
             :op))

(defun techo-sync--status-step-p (record)
  "Return non-nil when a Task command is the step of RECORD's queue-table record.
Pure."
  (and (memq (techo-sync--step-op (plist-get record :move)) techo-sync--task-ops) t))

(defun techo-sync--status-out (record)
  "Return the status RECORD's Task will have once its command out is made.
The status of the command out or stalled, whose request may land; else
its base's (`techo-sync--server-status').  A refused command holds no
status: it goes as the latest save says, when it is retried.  Pure."
  (let* ((move (plist-get record :move))
         (op (and (memq (plist-get move :state) '(out stalled))
                  (plist-get (plist-get (plist-get move :attempt) :step) :op))))
    (if (memq op techo-sync--task-ops)
        (techo-sync--op-status op)
      (techo-sync--server-status record))))

(defun techo-sync--status-wanted (record)
  "Return (OP) when RECORD's latest save asks for the Task command OP; or nil.
An upload's record, its node a Task on the server: the keyword its
latest save shows maps to another status than the one its Task will
have once its command out is made (`techo-sync--status-out').  OP takes
it there: `done' to DONE, `wontdo' to WONTDO, `reopen' to TODO (A7);
the guide takes each from either other status.  Pure."
  (let ((save (plist-get record :save)) (base (plist-get record :base)))
    (and (eq (plist-get record :machine) 'upload) base save
         (equal (plist-get base :kind) "task")
         (let ((here (or (car (techo-sync--finished save)) "TODO")))
           (and (not (equal here (techo-sync--status-out record)))
                (list (techo-sync--status-op here)))))))

(defun techo-sync--status-due-p (record)
  "Return non-nil when RECORD's Task command may be handed over and sent now.
As a move is (`techo-sync--move-due-p'): the upload rests with nothing
given up, its queue-table record at rest, and the queue's next step is
the command (`techo-queue-eligible' on the view): no content to send,
no move to make first but one waiting on its new parent, and no base
in the server's trash.  Nor while a newer version of the Task is known
to wait (`techo-sync--newer-waits-p', slice M3c6's review): sent on the
base, it would meet a 412; that version is written first, the person's
keyword kept by the status rebase (`techo-sync--status-kept'), and the
command then goes on its revision, the wait said meanwhile
\(`techo-sync--status-waits-words').  Nor while a write intent is not
acknowledged (`:intent'): the base is the one before that write, which
its recovery acknowledges first (slice M3c6's second review).  Reads
the store."
  (and (eq (plist-get record :machine) 'upload) (eq (plist-get record :state) 'idle)
       (null (plist-get record :given-up)) (not (techo-sync--move-busy-p record))
       ;; A newer version known to wait is written first (slice M3c6's review).
       (not (techo-sync--newer-waits-p record))
       ;; Nor while a write of Techo's is not acknowledged: its base is the
       ;; one before that write (slice M3c6's second review).
       (not (plist-get record :intent))
       (let ((view (techo-sync--queue-view record)))
         (memq (plist-get (car (techo-queue-eligible view (techo-sync--queue-context view))) :op)
               techo-sync--task-ops))))

(defun techo-sync--status-alone-p (record)
  "Return non-nil when RECORD's only work to send is its Task command.
Its latest save asks for one (`techo-sync--status-wanted'), and holds
no edit of content (`techo-sync-pending-p') nor a move of its own
\(`techo-sync--move-pending-p').  Such a Task in the server's trash
is held by the queue alone: the feed's versions are read and written
into it as into any Task, its keyword kept by the status rebase, and
the command goes once its base is out of the trash (slice M3c6's
second review).  Pure but for the store's reads."
  (and (techo-sync--status-wanted record)
       (not (techo-sync-pending-p record)) (not (techo-sync--move-pending-p record))
       t))

(defun techo-sync--newer-waits-p (record)
  "Return non-nil when a newer version of RECORD's node than its base waits.
The feed showed one it has not written (`:behind'), past the base's
revision.  Pure."
  (> (or (plist-get (plist-get record :behind) :revision) 0)
     (or (plist-get (plist-get record :base) :revision) 0)))

(defun techo-sync--status-waits-words (record)
  "Return the words of RECORD's Task command waiting for a newer version, or nil.
Its latest save asks for one (`techo-sync--status-wanted'), and a newer
version waits (`techo-sync--newer-waits-p'): the command, sent on the
base, would meet a 412, so it waits till that version, or a later one,
is written (slice M3c6's second review).  The words name the command,
the revision that waits and why it is not written yet, and when the
command goes.  Pure but for the store's reads."
  (let ((wanted (techo-sync--status-wanted record))
        (behind (plist-get record :behind)))
    (and wanted (techo-sync--newer-waits-p record)
         (format "%s's %s waits: the server's revision %s is not written into its file yet (%s), \
and the %s, sent before it, would meet a newer version; it goes once that version, or a later one \
its file can hold, is written, its keyword kept%s"
                 (techo-sync--name record) (car wanted) (plist-get behind :revision)
                 (or (plist-get behind :why) "not read yet") (car wanted)
                 (if (equal (plist-get (plist-get record :base) :state) "trashed")
                     ", and shows the Task out of the server's trash"
                   "")))))

(defun techo-sync--status-dispatch (id)
  "Hand node ID's Task command to the queue table, and send it: one event.
The command its latest save asks for (`techo-sync--status-wanted') is
the person's, taken through the table on the queue-table record handed
the upload's base and mark as they are now, then frozen with a new
request ID, as a move is (`techo-sync--move-dispatch')."
  (let* ((record (techo-sync-record id))
         (wanted (techo-sync--status-wanted record))
         (move (or (techo-queue-note-move record (techo-sync--move-wanted record) wanted)
                   (techo-queue-note-move-new record)))
         (unmarked (techo-sync--unmarked-write record 'put)))
    (cond
     ;; A command carries its base's mark, as a PUT does (rule 2).
     (unmarked (techo-sync--stop id unmarked))
     ((null wanted) nil)
     (t
      (let ((taken (techo-sync--move-take record move 'command
                                          (list :command (list :op (car wanted))))))
        (if (or (plist-get taken :stop) (null (plist-get (plist-get taken :record) :queue)))
            (techo-sync--stop id (format "its %s was not taken: %s" (car wanted)
                                         (or (plist-get taken :stop) "the queue refused it")))
          (let ((frozen (techo-sync--move-take record (plist-get taken :record) 'dispatch
                                               (list :rid-new (techo-sync-uuid)))))
            (if (plist-get frozen :stop)
                (techo-sync--stop id (format "its %s was not taken: %s" (car wanted)
                                             (plist-get frozen :stop)))
              (techo-sync--commit id (list :record (techo-sync--move-taken
                                                    record (plist-get frozen :record))))
              (techo-store-set-field techo-sync--store :queue-seq
                                     (plist-get (plist-get frozen :client) :queue-seq))
              (when (plist-get frozen :sends) (techo-sync--owe id 'move))))))))))

(defun techo-sync-status-request (record)
  "Return the Task command RECORD's queue-table record froze: `POST .../OP'.
OP is `done', `wontdo' or `reopen' (the guide, \"A Task\"), with no
body; `If-Match' the revision it was frozen on, its request ID and the
mark its base was read under, as every write carries them."
  (let ((attempt (plist-get (plist-get record :move) :attempt)))
    (techo-http-with-mark
     (techo-http-make-request
      "POST" (techo-sync--url (concat "/v1/nodes/" (plist-get record :id) "/"
                                      (symbol-name (plist-get (plist-get attempt :step) :op))))
      `(("If-Match" . ,(concat "\"" (number-to-string (plist-get attempt :if-match)) "\""))
        ("Techo-Request-Id" . ,(plist-get attempt :rid)))
      nil)
     (plist-get attempt :mark))))

(defun techo-sync--op-status (op)
  "Return the status OP, a Task command, takes a Task to: DONE, WONTDO or TODO.
Pure."
  (alist-get op techo-queue-targets))

(defun techo-sync--status-said (before move after context)
  "Tell the person what a step took BEFORE's Task command to: AFTER, from MOVE.
Made: the Task's status on the server.  Refused: by the server, with
its code, its keyword kept, and both ways out, `techo-sync-retry' and
`techo-sync-cancel' (A8).  Stalled: its budget spent, and the way on.
CONTEXT is the step's.  Nothing for any other step."
  (let* ((name (techo-sync--name before))
         (op (plist-get (plist-get (plist-get move :attempt) :step) :op))
         (status (techo-sync--op-status op)))
    (pcase (cons (plist-get move :state) (plist-get after :state))
      ('(out . idle) (techo-sync--log 'user "%s is %s on the server" name status))
      ('(out . refused)
       (let ((decoded (plist-get context :answer)))
         (techo-sync--log
          'refused "%s was not made %s: the server refused its %s (%s).  Its keyword is kept \
here, and nothing more is sent.  M-x techo-sync-retry sends it again; M-x techo-sync-cancel \
drops it and puts its keyword back to %s, as on the server"
          name status op (techo-sync--status-words (plist-get decoded :status) (plist-get decoded :code))
          (techo-sync--server-status before))))
      ('(out . stalled)
       (techo-sync--stop (plist-get before :id)
                         (format "its %s got no answer after %d requests; resume to send it again"
                                 op techo-queue-attempt-budget))))))

(defun techo-sync--status-stop-words (before move context)
  "Return why BEFORE's Task stops: a step left its command in MOVE's state.
A 412 to it, or a replay past the revision it was sent on, that the
upload cannot read for, held by a restore (`techo-sync--move-rereadable-p'):
the server's version is to be read, which a resume has the upload do
\(slice M3c7).  A 404: the node is gone (Dead).  A request ID used
twice: a client bug.  CONTEXT is the step's."
  (let* ((decoded (plist-get context :answer))
         (said (if decoded (format "%s %s: " (plist-get decoded :status)
                                   (or (plist-get decoded :code) ""))
                 ""))
         (op (techo-sync--step-op (or (plist-get before :move) move))))
    (pcase (plist-get move :state)
      ('dead (format "%sthe node is gone on the server; re-keying is not in this slice" said))
      ('stopped (format "%sa request ID was used for another request, a client bug" said))
      (_ (format "%sits %s met a newer version on the server than the one it was sent on.  \
Nothing was written and nothing more is sent; the file keeps its keyword.  M-x techo-sync-resume \
reads the server's version and decides again" said op)))))

;;;; A Task command's 412 read, and the review `status' (slice M3c7)

;; After a Task command's 412, or its replay past the revision it was
;; sent on, the upload reads the server's version and decides at once
;; (`techo-sync--command-reread'), as after a move's (slice M3b4b): for a
;; replay past, the copy at the revision our command made first
;; (`fetching', M3b1's), then the head.  Decide rebases the status
;; (`techo-sync--rebased-status', operations.md D), B the base's, K the
;; keyword's, V the head's.  V B, the other side changed something
;; else: the head is merged into the heading, the keyword kept, and the
;; command goes again on the head's revision under a new request ID.  V
;; K: taken as made, nothing more goes.  A third status, both sides
;; changed it each to another: the review `status', at rest
;; (`techo-sync--status-review'), which a feed write, a settle's write
;; and a merge open too.  Keeping the file reads the head again and
;; merges it, the keyword kept, and the command goes on it; taking the
;; server's (`C-u') writes its keyword into the heading, then reads the
;; head again and merges it, and no command goes
;; (`techo-sync--resolve-status').

(defun techo-sync--command-reread (id)
  "Have node ID's upload read its Task and decide, its command read after a 412.
The command's step went to `read' on a 412, holding the base it was
sent on as its true base, or on a replay past the revision it was sent
on, holding the revision our command made (`:copy'), whose copy is
read first (the guide, \"What comes back\"; slice M3c7).  As a move's
read is (`techo-sync--move-reread', slice M3b4b), the upload reads, its
request what the command made or would have made, the content agreed
with the command's status, as if sent on the base, under a request ID
never sent (`:stand-in'; the review of slice M3c7: a copy read back
agrees no edit the person has not sent, and the request itself is never
sent, `techo-sync--stand-in-due-p'); for a 412 it reads the head
\(`checking'), that request
refused by it, as the command was (its outcome `never'), for a replay
past the copy first (`fetching', slice M3b1's, its outcome that
request's at the copy's revision): the copy is then the true base.
That request names the command (`:command') for the words of what the
head shows (`techo-sync--command-read-words').  What a request before
left goes.  The queue-table record is handed back: after a 412 its
commands given up on the base, a restore's (`techo-sync--move-restored'),
go to the upload, whose give-up rule looks each up once the head is
read (the guide, \"Giving a request up\"): one found landed has its
copy read back, and the rebase decides from it; one not, the command
goes again under a new ID.  After a replay past, our command made the
base's next revision, so none of them ever lands (D2).  No row of the
tables hands over so.  In the event open."
  (let* ((record (techo-sync-record id))
         (move (plist-get record :move))
         (op (techo-sync--step-op move))
         (copy (plist-get move :copy))
         (base (plist-get record :base))
         (stand-in (techo-sync-uuid))
         ;; Commands given up on the base: the give-up rule's, after a 412
         ;; (slice M3c7).  A move's stays, settled by a base advance.
         (given (and (not copy)
                     (seq-filter (lambda (request)
                                   (and (eql (plist-get request :if-match)
                                             (plist-get base :revision))
                                        (memq (plist-get (plist-get request :step) :op)
                                              techo-sync--task-ops)))
                                 (plist-get move :given-up))))
         (kept (seq-difference (plist-get move :given-up) given)))
    (techo-store-put-record
     techo-sync--store id
     (thread-first (copy-sequence record)
                   (plist-put :move (and kept (plist-put (techo-queue-note-move-rest move)
                                                         :given-up kept)))
                   (plist-put :given-up (append (plist-get record :given-up)
                                                (mapcar (lambda (request)
                                                          (list :rid (plist-get request :rid)
                                                                :if-match (plist-get request
                                                                                     :if-match)
                                                                :landed nil))
                                                        given)))
                   (plist-put :outcome (cons stand-in (or copy 'never)))
                   (plist-put :may-have-landed nil)
                   (plist-put :result nil)
                   (plist-put :state (if copy 'fetching 'checking))
                   (plist-put :sends 0)
                   (plist-put :attempt
                              ;; What the command made, or would have: the
                              ;; content agreed, the command's status.  No bytes of
                              ;; the file show it alone, and a copy read back agrees
                              ;; nothing more (the review of slice M3c7).
                              (list :value (techo-sync--with-status
                                            (plist-get record :agreed)
                                            (list :props (list (cons 'status
                                                                     (techo-sync--op-status op)))))
                                    :rid stand-in
                                    :if-match (plist-get base :revision)
                                    :hash nil
                                    :mark (plist-get record :base-mark)
                                    :was base :command op
                                    ;; Never sent (the review of slice M3c7).
                                    :stand-in t))))
    (techo-sync--log 'step "%s: its %s met a newer version; the server's is read and decided \
again%s" (techo-sync--name record) op
                     (if copy (format ", its copy at revision %s first" copy) ""))))

(defun techo-sync--stand-in-due-p (record state)
  "Return non-nil when RECORD, stepped to STATE, would send a read's stand-in.
Its request (`:attempt') is a stand-in (`:stand-in'), made for a read
and never sent: a Task command's read after its 412
\(`techo-sync--command-reread') or a review `status' resolved
\(`techo-sync--status-resolved').  A restore learnt during that read
holds it; its lookup finds it never landed and the node as it was, and
the upload table sends a held request so found (`waiting', or
`stalled' with that stage, whose resume sends it).  The review of
slice M3c7: such a request would be a replace the person never made,
under an ID no request of theirs carries.  Pure."
  (and (plist-get (plist-get record :attempt) :stand-in)
       (or (eq state 'waiting)
           (and (eq state 'stalled) (eq (plist-get record :stage) 'waiting)))))

(defun techo-sync--stand-in-dropped (id)
  "Put node ID's upload at rest on its base, its held stand-in dropped, unsent.
The step that found the node as it was (`techo-sync--stand-in-due-p')
made it the base, under the mark synced to; the stand-in goes, as a
dispatch clears a request, and nothing is sent for it: what the latest
save asks for, an edit or a Task command, goes as at any rest, under
request IDs of its own.  As a review `parent' or `status' is put at
rest (`techo-sync--parent-review'), no row of the tables does this.
In the event open."
  (let ((record (techo-sync-record id)))
    (techo-store-put-record
     techo-sync--store id
     (thread-first (copy-sequence record)
                   (plist-put :state 'idle)
                   (plist-put :attempt nil)
                   (plist-put :stage nil)
                   (plist-put :outcome nil)
                   (plist-put :may-have-landed nil)
                   (plist-put :result nil)
                   (plist-put :sends 0)))
    (techo-sync--log 'step "%s: the server is as it was at revision %s, under its new mark: \
the read's stand-in is not sent" (techo-sync--name record)
                     (plist-get (plist-get record :base) :revision))))

(defun techo-sync--command-read-words (before after decision event)
  "Return what the person is told of a head decided on BEFORE's command, or nil.
BEFORE is the Task's upload record before the step, AFTER after it,
DECISION Decide's on the head read after its command's 412, or after a
replay past, EVENT `head', or after the give-up rule's lookups,
`not-so-far' (slice M3c7).  The head showing the status the keyword
shows: the command is made, by another device or by a copy of its own,
and nothing more goes.  The head leaving the status of the base the
request was made from, edited elsewhere: it is merged into the heading,
the keyword kept, and the command goes again after it.  The base the
request was made from showing the keyword's status, a copy of a command
of its own read back (its outcome a revision), and the head another:
the command was made, and the server's status changed since, which the
keyword now shows (the review of slice M3c7).  A review is told in its
own words.  Nil for any other step.  Pure."
  (let* ((attempt (plist-get before :attempt))
         (op (plist-get attempt :command))
         (head (if (consp (plist-get after :head)) (plist-get after :head)
                 (plist-get after :base)))
         (mine (or (car (techo-sync--finished (plist-get before :save))) "TODO"))
         (was (techo-sync--server-status before))
         (there (or (alist-get 'status (plist-get head :props)) "TODO"))
         (name (techo-sync--name before)))
    (and op (consp head) (memq event '(head not-so-far))
         (memq (plist-get decision :fact) '(merge-kept merge-changes))
         (cond ((equal there mine)
                (format "%s is %s on the server already, at revision %s, so its %s is not sent \
again" name there (plist-get head :revision) op))
               ((and (equal there was) (not (equal mine was)))
                (format "%s's %s met revision %s on the server, edited elsewhere: that version \
is merged into its heading, its keyword kept, and the %s goes again after it"
                        name op (plist-get head :revision) (techo-sync--status-op mine)))
               ;; Our command made, then changed on the server (the review of slice M3c7).
               ((and (equal was mine) (natnump (cdr (plist-get before :outcome))))
                (format "%s's %s was made, at revision %s, and its status changed on the server \
since: it is %s at revision %s, which its keyword now shows"
                        name op (plist-get (plist-get before :base) :revision) there
                        (plist-get head :revision)))))))

(defun techo-sync--status-resolved-words (before after decision event)
  "Return what the person is told of a head read after a review `status' resolved.
BEFORE is the Task's upload record before the step, AFTER after it,
DECISION Decide's on the head, EVENT `head' or `not-so-far'.  The
review's version was read some time before; the head may have moved
since (the review of slice M3c7).  Kept, and the head shows the
keyword's status already: no command goes, as the resolve said one
would.  Taken, and the head shows another status than the one written
into the keyword: the head's is written in turn.  Nil for any other
step, and when the head shows what the resolve said.  Pure."
  (let* ((attempt (plist-get before :attempt))
         (statuses (plist-get attempt :statuses))
         (head (if (consp (plist-get after :head)) (plist-get after :head)
                 (plist-get after :base)))
         (mine (or (car (techo-sync--finished (plist-get before :save))) "TODO"))
         (there (or (alist-get 'status (plist-get head :props)) "TODO"))
         (name (techo-sync--name before)))
    (and statuses (consp head) (memq event '(head not-so-far))
         (memq (plist-get decision :fact) '(merge-kept merge-changes))
         (cond ((and (cdr statuses) (equal there mine))
                (format "%s is %s on the server already, at revision %s, as its keyword shows: \
no %s is sent" name there (plist-get head :revision) (techo-sync--status-op mine)))
               ((and (null (cdr statuses)) (not (equal there (car statuses))))
                (format "%s's status changed on the server again since its review, to %s at \
revision %s, which its keyword now shows; no command is sent" name there
                        (plist-get head :revision)))))))

(defun techo-sync--status-review-words (record node)
  "Return the words of RECORD's review `status' on NODE, the server's version.
RECORD's Task shows one status in its keyword (its latest save's), NODE
another, and its base a third: both sides changed it since the base's
revision (slice M3c7).  Both statuses, that nothing is sent or written,
and the two ways out (`techo-sync-resolve'): keeping the file's keeps
its status and sends its command once the server's version is read
again and merged; taking the server's writes NODE's status into its
keyword, the text merged the same way, and sends no command.  Pure."
  (let ((mine (or (car (techo-sync--finished (plist-get record :save))) "TODO"))
        (there (or (alist-get 'status (plist-get node :props)) "TODO")))
    (format "%s is %s here and %s on the server: both sides changed its status since revision \
%s; nothing is sent or written.  M-x techo-sync-resolve keeps %s: the server's version is read \
again and merged into its heading, its keyword kept, and its %s goes on it.  C-u M-x \
techo-sync-resolve takes %s into its keyword, the text merged the same way, and no command goes"
            (techo-sync--name record) mine there (plist-get (plist-get record :base) :revision)
            mine (techo-sync--status-op mine) there)))

(defun techo-sync--status-review (id)
  "Put node ID's Task, in the upload's review `status', at rest.
Decide found its status changed on both sides, each to another
\(`techo-sync--rebased-status'), and the upload table took it to
`review', the review's words said (`techo-sync--reviewed').  Slice
M3c7: as a review `parent' is (`techo-sync--parent-review'), the shell
puts the upload at rest, `idle', keeping nothing of its request, which
was final (an echoed 412) or never sent (a read's stand-in): no
`:attempt', `:head', `:outcome', `:may-have-landed' or `:result'; its
base the one the request was made from; its `:review' the head read,
with the choice of a review `parent' its request carried
\(`techo-sync--choice-kept').  While it is open nothing is sent or
written (`techo-sync--may-step-p'), and a save is kept.  No row of the
tables leaves `review' so.  In the event open."
  (let ((record (techo-sync-record id)))
    (techo-store-put-record
     techo-sync--store id
     (thread-first (copy-sequence record)
                   (plist-put :state 'idle)
                   (plist-put :attempt nil)
                   (plist-put :head nil)
                   (plist-put :outcome nil)
                   (plist-put :may-have-landed nil)
                   (plist-put :result nil)
                   (plist-put :sends 0)
                   (plist-put :review (techo-sync--choice-kept (plist-get record :review)
                                                               (plist-get record :attempt)
                                                               :parents))))))

(defun techo-sync--choice-kept (review attempt key)
  "Return REVIEW with the choice ATTEMPT carries for the other field, KEY.
KEY is `:parents', a review `parent''s choice, or `:statuses', a review
`status''s (`techo-sync--parent-resolved', `techo-sync--status-resolved').
A Task whose parent and status both changed on both sides is in one
review, then, its read decided again, in the other: that review keeps
the first one's choice, and the field Techo took from the server
\(`:taken'), so its own resolve carries them on, and neither is asked
again (the second review of slice M3c7).  Pure."
  (let ((taken (plist-get attempt :taken)))
    (append review
            (and (plist-get attempt key) (list key (plist-get attempt key)))
            ;; A status taken is (:status S :revision N); a parent, (PARENT N).
            (and taken (eq (and (plist-member taken :status) t) (eq key :statuses))
                 (list :taken taken)))))

(defun techo-sync--status-review-opened (id node &optional settled)
  "Put node ID's Task, at rest, in a review `status' on NODE; write nothing.
NODE is the server's version a feed write or a settle's write would
put into its heading, past its base; its keyword shows a status changed
here, NODE another, both sides having changed it (slice M3c7,
`techo-sync--status-third-p').  The record keeps its base; its
`:review' is NODE, its revision, the mark synced to and the words
\(`techo-sync--status-review-words'), which `techo-sync-behind' says.
Either way out reads the server's version again
\(`techo-sync--status-resolved').  SETTLED non-nil: the read settles a
Task read again since the feed started again (`techo-sync--settled').
The person is told.  A commit of its own, the scope's lock checked
first."
  (let* ((record (techo-sync-record id))
         (words (techo-sync--status-review-words record node))
         (review (list :reason 'status :revision (plist-get node :revision) :words words
                       :node node
                       :mark (plist-get (techo-store-sync techo-sync--store) :synced))))
    (techo-sync--check-lock)
    (techo-store-put-record
     techo-sync--store id
     (plist-put (if settled (techo-sync--settled record) record) :review review))
    (techo-sync--log 'user "%s is in review: %s" (techo-sync--name record) words)))

(defun techo-sync--status-third-p (record value node)
  "Return non-nil when NODE written into RECORD's Task VALUE meets a third status.
VALUE is the Task as its file now reads; NODE the server's version to
write.  Its keyword shows a status changed here, NODE another, both
other than the base's (`techo-sync--status-rebase', `third'): for the
person to choose, the review `status' (slice M3c7).  Pure."
  (eq (techo-sync--status-rebase record value node) 'third))

(defun techo-sync--status-resolve-problem (record read value theirs)
  "Return why RECORD's review `status' may not be resolved so, or nil.
READ is its file as `techo-sync--node-read' gives it, VALUE its
projection; THEIRS non-nil takes the server's status.  Asked once
`techo-sync-resolve-problem' finds nothing.  Taking the server's status
into a keyword that shows another, the file is written as a review
`parent''s server parent is (`techo-sync--parent-resolve-problem'): no
buffer with unsaved edits, its bytes those of its last save here,
nothing blocking the write (`techo-sync--new-id-problem').  Keeping the
file needs nothing more: its keyword is the person's.  In words for
the person.  Pure but for the file system."
  (let ((there (or (alist-get 'status (plist-get (plist-get (techo-sync-review-of record) :node)
                                                 :props))
                   "TODO")))
    (and theirs
         (cond ((techo-sync--modified-p (plist-get record :file))
                (format "%s has unsaved edits in a buffer: save first, then resolve"
                        (techo-sync--name record)))
               ((not (equal (or (car (techo-sync--finished value)) "TODO") there))
                (techo-sync--new-id-problem record read "resolve it again"))))))

(defun techo-sync--resolve-status (file theirs)
  "Resolve FILE's review `status': keep its keyword, or, THEIRS, the server's.
Slice M3c7, as a review `parent' is (`techo-sync--resolve-parent'): the
file is read on disk and judged first (`techo-sync-resolve-problem'),
then by the status's own rules (`techo-sync--status-resolve-problem').
Keeping the file takes it as it is.  Taking the server's status writes
the keyword that shows it into the Task's heading, nothing else of the
file changed (`techo-sync--node-inject'), by the worker's write, a
buffer visiting it taking it too, outside any event; a keyword that
shows it already is taken as it is.  Whatever the write cannot be made
with leaves the file and the record as they were, and the person is
told why.  Then the review ends in one event
\(`techo-sync--status-resolved'), and the server's version is read
again."
  (let* ((record (techo-sync--conflict-settled (techo-sync--node-at file)))
         (node (plist-get (techo-sync-review-of record) :node))
         (there (or (alist-get 'status (plist-get node :props)) "TODO"))
         (read (techo-sync--resolve-read record file))
         (text (plist-get read :text))
         (value (and text (plist-get (techo-sync--node-project record text) :value)))
         (problem (or (techo-sync-resolve-problem
                       record read theirs (techo-sync--modified-p file)
                       (plist-get (techo-store-sync techo-sync--store) :synced)
                       (not (techo-sync--there-p file)))
                      (techo-sync--status-resolve-problem record read value theirs)))
         (write (and (not problem) theirs
                     (not (equal (or (car (techo-sync--finished value)) "TODO") there))))
         (new (and write (techo-sync--node-inject record text
                                                  (techo-sync--with-status value node))))
         (why (or (and (techo-sync--keyword-refusal-p new)
                       (techo-sync--keyword-words new node "resolve again"))
                  (plist-get new :refused)
                  (and write
                       (condition-case failure
                           (progn
                             (techo-sync--check-lock)
                             (techo-sync--node-write record file (car (techo-note-buffers file))
                                                     (plist-get new :text) read)
                             nil)
                         ;; Renamed, its directory not synced: the file holds the
                         ;; keyword, and the next sync of it makes it last.
                         (techo-note-not-synced nil)
                         (techo-note-error (error-message-string failure)))))))
    (cond (problem (techo-sync--log 'user "%s" problem))
          (why (techo-sync--log 'user "%s's review was not resolved: %s; nothing was changed"
                                (techo-sync--name record) why))
          (t (techo-sync--event
              (lambda () (techo-sync--status-resolved (plist-get record :id)
                                                      (if write (plist-get new :text) text)
                                                      theirs)))))))

(defun techo-sync--status-resolved (id text theirs)
  "End node ID's review `status', its file holding TEXT; read the server's anew.
TEXT is the file as judged, or as written with the server's status,
THEIRS (`techo-sync--resolve-status'): its projection is the latest
save, and its bytes' hash the save's.  The review ends
\(`techo-sync--review-ended'), and the upload goes to `checking', its
request that save as if sent on the base, under a request ID never
sent, as a review `parent' resolved does (`techo-sync--parent-resolved',
slice M3b4b).  That request carries the person's choice for the
status (`:statuses', `techo-sync--rebased-status'): keeping the file,
the server's status and the base's both stand for the base's, so the
keyword stands against a head at either, and its command goes once the
head is merged; taking the server's, that status alone, so a head moved
since to another is taken, and no command goes.  Taking it, the
request says so (`:taken', the status Techo wrote and the revision it
came from): a restore learnt during the read never finds it as it was,
for sent again on the base its keyword would go as a command the person
never asked for, and the Task goes to review (`techo-sync--settle-facts').
The choice of a review `parent' resolved before it, which the review
kept (`techo-sync--choice-kept'), goes on in the request too
\(`:parents', and its `:taken'), so neither review is asked again.
What the request the review held left goes, as a dispatch clears it.
No row of the tables does this.  A Task no longer in the review, a
restore or another resolve meanwhile, is left as it is, and the person
is told.  In the event open."
  (let* ((record (techo-sync-record id))
         (review (techo-sync-review-of record))
         (node (plist-get review :node))
         (there (or (alist-get 'status (plist-get node :props)) "TODO"))
         (value (plist-get (techo-sync--node-project record text) :value))
         (mine (or (car (techo-sync--finished value)) "TODO"))
         ;; The keyword's status before the resolve wrote the server's.
         (prior (or (car (techo-sync--finished (plist-get record :save))) "TODO"))
         (hash (techo-sync--node-hash record text))
         (name (techo-sync--name record)))
    (if (not (eq (plist-get review :kind) 'status))
        (techo-sync--log 'user "%s is not in its review of the status now: nothing was resolved"
                         name)
      (let ((base (plist-get record :base)))
        (techo-store-put-record
         techo-sync--store id
         (thread-first (techo-sync--unheld (techo-sync--review-ended record))
                       (plist-put :save value)
                       (plist-put :hash hash)
                       (plist-put :outcome nil)
                       (plist-put :may-have-landed nil)
                       (plist-put :state 'checking)
                       (plist-put :sends 0)
                       (plist-put :attempt (list :value value :rid (techo-sync-uuid)
                                                 :if-match (plist-get base :revision)
                                                 :hash hash :mark (plist-get record :base-mark)
                                                 :was base
                                                 :statuses (if theirs (list there)
                                                             (list there
                                                                   (techo-sync--server-status
                                                                    record)))
                                                 ;; A review `parent''s choice before
                                                 ;; it (the second review of slice M3c7).
                                                 :parents (plist-get (plist-get record :review)
                                                                     :parents)
                                                 ;; Never sent (the review of slice M3c7).
                                                 :stand-in t
                                                 ;; The status Techo wrote, and the
                                                 ;; revision it came from.
                                                 :taken (if theirs
                                                            (list :status there
                                                                  :revision
                                                                  (plist-get node :revision))
                                                          (plist-get (plist-get record :review)
                                                                     :taken))))))
        (techo-sync--log
         'user "%s is resolved, %s" name
         (cond ((and theirs (not (equal prior there)))
                (format "taking the server's status, %s, into its keyword: its %s is dropped, \
and the server's version is read again and merged into its heading"
                        there (techo-sync--status-op prior)))
               ((equal mine there)
                (format "its keyword showing %s, as on the server, so no command goes: the \
server's version is read again and merged into its heading" there))
               (t (format "keeping its keyword, %s: the server's version is read again and merged \
into its heading, and its %s goes on it" mine (techo-sync--status-op mine)))))
        (techo-sync--pump)))))

;;;; A move's 412 read, and the review `parent' (slice M3b4b)

;; After a move's 412 the upload reads the head and decides
;; (`techo-sync--move-reread'), as after an edit's.  Three ends, each
;; told: the head under the parent the move was sent from, edited
;; elsewhere, is merged and the move goes again
;; (`techo-sync--move-read-words'); the head under the parent the file
;; names is the move made, and nothing more goes; the head under a third
;; parent, both devices having moved the Note, is Decide's
;; `life-changed', which the upload table hands off and the shell turns
;; into a review `parent' (operations.md D) for the person
;; (`techo-sync--parent-review').  Either way out of it reads the head
;; again and merges the text (`techo-sync--resolve-parent').

(defun techo-sync--third-parent-p (record)
  "Return non-nil when RECORD's head read is under a third parent.
An upload's record with its head read after a 412 (`:head') and Decide's
`life-changed': the head under another parent than the base the request
was made from, and the latest save under neither, a parent change of
the file's own (`techo-sync--rebased-parent').  Both moved the Note: a
review `parent'.  Pure."
  (let ((head (plist-get record :head)))
    (and (eq (plist-get record :machine) 'upload) (consp head)
         (plist-get record :base) (plist-get record :save)
         (null (techo-sync--rebased-parent (plist-get record :base) (plist-get record :save)
                                           head (plist-get (plist-get record :attempt)
                                                           :parents))))))

(defun techo-sync--parent-review-words (record head)
  "Return the words of RECORD's review `parent' on HEAD, under a third parent.
Where the server has the Note, HEAD's parent; where its file's
TECHO_PARENT puts it, the latest save's; that nothing is sent or
written; and the two ways out (`techo-sync-resolve'): keeping the
file's parent sends the move once the text is merged, taking the
server's parent writes it into the file and drops the move, the text
merged either way.  Pure but for the parents' names, read from the
store."
  (format "%s is %s on the server, moved there while a move of its own was to be made, and its \
TECHO_PARENT puts it %s; nothing is sent or written.  M-x techo-sync-resolve keeps the file's \
parent: the server's version is read again, its text merged into the file, and the move goes on \
it.  C-u M-x techo-sync-resolve takes the server's parent into the file's TECHO_PARENT and drops \
the move, the text merged the same way"
          (techo-sync--name record) (techo-sync--parent-words (plist-get head :parent))
          (techo-sync--parent-words (plist-get (plist-get record :save) :parent))))

(defun techo-sync--parent-review (id)
  "Put node ID's Note, handed off on a third parent, in a review `parent'.
Operations.md D: the parent changed on both sides, the file's
TECHO_PARENT a move of its own and the head's the server's, is for the
person to choose (`techo-sync--third-parent-p').  No row of the tables
leaves `handoff' so: the shell puts the upload at rest, `idle', as a
review after a start again or an undo is, keeping nothing of its
request, which was final (an echoed 412): no `:attempt', `:head',
`:outcome', `:may-have-landed' or `:result'; its base the one the
request was made from; its `:review' the head read, the server's
version it was decided on, under the mark synced to, words naming
both parents and the ways out (`techo-sync-resolve'), and the choice of
a review `status' its request carried (`techo-sync--choice-kept').  While it is
open nothing is sent or written (`techo-sync--may-step-p'), the file
keeps the person's line, and a save is kept.  A restore since is the
settle read's, as for any Note.  The person is told.  In the event
open."
  (let* ((record (techo-sync-record id))
         (head (plist-get record :head))
         (words (techo-sync--parent-review-words record head)))
    (techo-store-put-record
     techo-sync--store id
     (thread-first (copy-sequence record)
                   (plist-put :state 'idle)
                   (plist-put :attempt nil)
                   (plist-put :head nil)
                   (plist-put :outcome nil)
                   (plist-put :may-have-landed nil)
                   (plist-put :result nil)
                   (plist-put :sends 0)
                   (plist-put :review
                              (techo-sync--choice-kept
                               (list :reason 'parent :revision (plist-get head :revision)
                                     :words words :node head
                                     :mark (plist-get (techo-store-sync techo-sync--store)
                                                      :synced))
                               (plist-get record :attempt) :statuses))))
    (techo-sync--log 'user "%s is in review: %s" (techo-sync--name record) words)))

(defun techo-sync--move-read-words (before after decision event)
  "Return what the person is told of a head decided on BEFORE's parent, or nil.
BEFORE is the Note's upload record before the step, AFTER after it,
DECISION Decide's on the head read after a 412, EVENT `head', or after
the give-up rule's lookups, `not-so-far' (slice M3b4b).  The head
under the parent the latest save names, which the Note was not under
before its move (`:move-from' on a move's read,
`techo-sync--move-reread'; else the base's): the move is made, by
another device or by a copy of its own that landed after all, and no
move goes.  After a move's 412, the head under the parent the move was
sent from, edited elsewhere: it is merged with the file, and the move
goes again after it.  A review, a conflict's or the parent's, is told
in its own words.  Nil for any other step.  Pure but for the parents'
names, read from the store."
  (let* ((attempt (plist-get before :attempt))
         (reread (plist-member attempt :move-from))
         (from (if reread (plist-get attempt :move-from)
                 (plist-get (plist-get before :base) :parent)))
         (head (if (consp (plist-get after :head)) (plist-get after :head)
                 (plist-get after :base)))
         (save (plist-get (plist-get before :save) :parent))
         (name (techo-sync--name before)))
    (and (consp head) (memq event '(head not-so-far))
         (memq (plist-get decision :fact) '(merge-kept merge-changes))
         (cond ((and (equal save (plist-get head :parent)) (not (equal save from)))
                (format "%s is moved %s: the server's version, revision %s, is there already, so \
no move is sent" name (techo-sync--parent-words save) (plist-get head :revision)))
               ((and reread (not (equal save (plist-get head :parent)))
                     (equal (plist-get head :parent) (plist-get (plist-get before :base) :parent)))
                (format "%s's move %s met revision %s on the server, edited elsewhere: that version \
is merged with the file, and the move goes again after it"
                        name (techo-sync--parent-words save) (plist-get head :revision)))))))

(defun techo-sync--parent-rebased (record node)
  "Return RECORD with its base under NODE's parent, the base's revision kept.
RECORD is in a review `parent' decided on NODE; the person's choice
makes the server's parent the base's for that field (operations.md D:
\"remote equals base: the steps stay\"), so the parent the file names
stands against the head.  Pure."
  (plist-put (copy-sequence record) :base
             (plist-put (copy-sequence (plist-get record :base)) :parent
                        (plist-get node :parent))))

(defun techo-sync--parent-resolve-problem (record read value theirs)
  "Return why RECORD's review `parent' may not be resolved so, or nil.
READ is its file as `techo-sync--node-read' gives it, VALUE its projection;
THEIRS non-nil takes the server's parent.  Asked once
`techo-sync-resolve-problem' finds nothing: a file holding another ID
it refuses, for the server's version cannot be written into it.
Keeping the file, its TECHO_PARENT is judged as a save naming it is,
against the base under the server's parent (`techo-sync--parent-held'):
a loop, a folder not synced here, one that cannot hold the Note, one
in the server's trash, too deep.  Taking the server's parent into a
file that names another, the file is written as a refused move's
cancel writes it: its bytes those of its last save here, no buffer with
unsaved edits, nothing blocking the write
\(`techo-sync--new-id-problem').  In words for the person.  Pure but
for the parents' names and the file system."
  (let ((node (plist-get (techo-sync-review-of record) :node)))
    (if theirs
        (cond ((techo-sync--modified-p (plist-get record :file))
               (format "%s has unsaved edits in a buffer: save first, then resolve"
                       (techo-sync--name record)))
              ((not (equal (plist-get value :parent) (plist-get node :parent)))
               (techo-sync--new-id-problem record read "resolve it again")))
      (let ((held (techo-sync--parent-held (techo-sync--parent-rebased record node) value)))
        (and held (format "%s cannot be resolved keeping the file: %s; name another parent \
and save, then resolve" (techo-sync--name record) (techo-sync--limit-words held)))))))

(defun techo-sync--resolve-parent (file theirs)
  "Resolve FILE's review `parent': keep its parent, or, THEIRS, the server's.
Slice M3b4b.  The file is read on disk and judged first, as any resolve
is (`techo-sync-resolve-problem'), then by the parent's own rules
\(`techo-sync--parent-resolve-problem').  Keeping the file takes it as
it is.  Taking the server's parent writes it into the file's
TECHO_PARENT, nothing else of the file changed, by the worker's
write, a buffer visiting it taking it too, outside any event, as a
refused move's cancel writes it (`techo-sync--cancel-move'); a file
naming the server's parent already is taken as it is.  Whatever the
write cannot be made with leaves the file and the record as they
were, and the person is told why.  Then the review ends in one event
\(`techo-sync--parent-resolved'), and the server's version is read
again."
  (let* ((record (techo-sync--conflict-settled (techo-sync--node-at file)))
         (there (plist-get (plist-get (techo-sync-review-of record) :node) :parent))
         (read (techo-sync--resolve-read record file))
         (text (plist-get read :text))
         (value (and text (plist-get (techo-sync--node-project record text) :value)))
         (problem (or (techo-sync-resolve-problem
                       record read theirs (techo-sync--modified-p file)
                       (plist-get (techo-store-sync techo-sync--store) :synced)
                       (not (techo-sync--there-p file)))
                      (techo-sync--parent-resolve-problem record read value theirs)))
         (write (and (not problem) theirs (not (equal (plist-get value :parent) there))))
         (new (and write (techo-sync--node-inject record text
                                                  (techo-sync--with-parent value there)
                                                  (techo-sync--held-title there))))
         (why (or (plist-get new :refused)
                  (and write
                       (condition-case failure
                           (progn
                             (techo-sync--check-lock)
                             (techo-sync--node-write record file (car (techo-note-buffers file))
                                                     (plist-get new :text) read)
                             nil)
                         ;; Renamed, its directory not synced: the file holds the
                         ;; parent, and the next sync of it makes it last.
                         (techo-note-not-synced nil)
                         (techo-note-error (error-message-string failure)))))))
    (cond (problem (techo-sync--log 'user "%s" problem))
          (why (techo-sync--log 'user "%s's review was not resolved: %s; nothing was changed"
                                (techo-sync--name record) why))
          (t (techo-sync--event
              (lambda () (techo-sync--parent-resolved (plist-get record :id)
                                                      (if write (plist-get new :text) text)
                                                      theirs)))))))

(defun techo-sync--parent-resolved (id text theirs)
  "End node ID's review `parent', its file holding TEXT; read the server's anew.
TEXT is the file as judged, or as written with the server's parent,
THEIRS (`techo-sync--resolve-parent'): its projection is the latest
save, and its bytes' hash the save's.  The review ends
\(`techo-sync--review-ended'), and the upload goes to `checking', its
request that save as if sent on the base the move was made from, a
version the server held, under a request ID never sent, as a move's
read is.  That request carries the person's choice for the parent
field (`:parents', `techo-sync--rebased-parent'): keeping the file,
the server's parent and the base's both stand for the base's; taking
the server's, that parent alone, and the request says so (`:taken',
the parent Techo wrote and the revision it came from): a restore
learnt during the read never finds it as it was, for sent again on
the base its line would go as a move the person never asked for, and
the Note goes to review (`techo-sync--settle-facts').  So Decide on
the head read again merges the text as after any 412, and the parent
the file names stands: the move goes after the merge, on the revision
it rests on, or none goes; a head moved since under a parent neither counts is a
review again.  The choice of a review `status' resolved before it,
which the review kept (`techo-sync--choice-kept'), goes on in the
request too (`:statuses', and its `:taken'; the second review of slice
M3c7), so neither review is asked again.  What the request the review
held left (`:outcome', `:may-have-landed', `:result') goes, as a
dispatch clears it.  No row
of the tables does this, as none hands a move's read over
\(`techo-sync--move-reread').  A Note no longer in the review, a
restore or another resolve meanwhile, is left as it is, and the person
is told.  In the event open."
  (let* ((record (techo-sync-record id))
         (review (techo-sync-review-of record))
         (node (plist-get review :node))
         (there (plist-get node :parent))
         (value (plist-get (techo-sync--node-project record text) :value))
         (hash (techo-sync--node-hash record text))
         (name (techo-sync--name record)))
    (if (not (eq (plist-get review :kind) 'parent))
        (techo-sync--log 'user "%s is not in its review of the parent now: nothing was resolved"
                         name)
      (let ((base (plist-get record :base)))
        (techo-store-put-record
         techo-sync--store id
         (thread-first (techo-sync--unheld (techo-sync--review-ended record))
                       (plist-put :save value)
                       (plist-put :hash hash)
                       (plist-put :outcome nil)
                       (plist-put :may-have-landed nil)
                       (plist-put :state 'checking)
                       (plist-put :sends 0)
                       (plist-put :attempt (list :value value :rid (techo-sync-uuid)
                                                 :if-match (plist-get base :revision)
                                                 :hash hash :mark (plist-get record :base-mark)
                                                 :was base
                                                 :parents (if theirs (list there)
                                                            (list there
                                                                  (plist-get base :parent)))
                                                 ;; A review `status''s choice before
                                                 ;; it (the second review of slice M3c7).
                                                 :statuses (plist-get (plist-get record :review)
                                                                      :statuses)
                                                 ;; The parent Techo wrote, and the
                                                 ;; revision it came from.
                                                 :taken (if theirs
                                                            (list there (plist-get node :revision))
                                                          (plist-get (plist-get record :review)
                                                                     :taken))))))
        (techo-sync--log
         'user "%s is resolved, %s" name
         (cond (theirs
                (format "taking the server's parent, %s, into its TECHO_PARENT: its move is \
dropped, and the server's version is read again and merged into the file"
                        (if there (techo-sync--parent-name there) "the top level")))
               ((equal (plist-get value :parent) there)
                (format "its TECHO_PARENT naming %s, where the server has it, so no move goes: \
the server's version is read again and merged into the file"
                        (if there (techo-sync--parent-name there) "the top level")))
               (t (format "keeping its TECHO_PARENT %s: the server's version is read again, its \
text merged into the file, and the move goes on it"
                          (techo-sync--parent-words (plist-get value :parent))))))
        (techo-sync--pump)))))

;;;; The wire

(defun techo-sync--session-key ()
  "Return the session's key, while the server is the one it signed in to.
Decision I6: once `techo-sync-server' is another address the key is
never sent; the person logs in there."
  (and (equal techo-sync--key-server techo-sync-server) techo-sync--key))

(defun techo-sync--address-changed ()
  "Sign out, in memory, when the server is not the one the key signed in to.
The work is kept; nothing is sent until a login at the new address.
The old server's wait ends with it (`techo-sync--down')."
  (when (and techo-sync--key (not (techo-sync--session-key)))
    (setq techo-sync--key nil techo-sync--key-server nil)
    (techo-sync--down-clear)
    (techo-sync--log 'user "The server address changed: log in again.  \
Edits are kept, and the key was not sent to the new address.")))

(defun techo-sync--authorized (request key)
  "Return REQUEST with KEY as its Bearer key, when KEY is non-nil."
  (if key
      (plist-put (copy-sequence request) :headers
                 (cons (cons "Authorization" (concat "Bearer " key))
                       (plist-get request :headers)))
    request))

(defun techo-sync--send (request label handler &optional key token id kind)
  "Send REQUEST, logged as LABEL; call HANDLER with the answer and its token.
KEY overrides the session's key; TOKEN, the callback token, is a new
one unless given; ID names the Note the request is for.  KIND is
`command' for a command's request, which neither starts nor ends the
client-wide wait, `probe' for the probe, nil for any other.  One
request is on the wire at a time.  Inside an event the request goes on
the wire once the event commits, never before (`techo-sync--event').  A
transport that signals is answered (:error not-sent).  Return the
token."
  (when techo-sync--out
    (error "Techo: a request is already on the wire: %s"
           (plist-get techo-sync--out :label)))
  (let* ((token (or token (cl-incf techo-sync--tokens)))
         (authorized (techo-sync--authorized request
                                             (or key (techo-sync--session-key))))
         (send (lambda ()
                 (let ((sent (float-time)))
                   (condition-case problem
                       (techo-http-send
                        authorized
                        (lambda (answer)
                          ;; A network callback: a store that cannot open is logged.
                          (techo-sync--background
                           (lambda () (techo-sync--answered token request label
                                                            handler sent answer)))))
                     (error (techo-sync--answered
                             token request label handler sent
                             (list :error 'not-sent
                                   :detail (techo-http--redact
                                            (error-message-string problem)
                                            authorized)))))))))
    (setq techo-sync--out (list :token token :label label :id id
                                :session (and (null key) (techo-sync--session-key) t)
                                :kind kind))
    (if techo-sync--in-event
        (push send techo-sync--event-sends)
      (funcall send))
    token))

(defun techo-sync--answered (token request label handler sent answer)
  "Take ANSWER to the request TOKEN, REQUEST, sent at SENT as LABEL, by HANDLER.
The client-wide wait takes it first, but for a command's
\(`techo-sync--server-answered').  An error in HANDLER stops the Note
the request was for, or the feed, and clears the request: the person
can resume."
  (when (eql token (plist-get techo-sync--out :token))
    (let ((id (plist-get techo-sync--out :id)) (start (float-time))
          (session (plist-get techo-sync--out :session))
          (kind (plist-get techo-sync--out :kind)))
      (setq techo-sync--out nil)
      ;; Decision I12: a 401 to the session's key ends that key for good.
      (when (and session (eql (plist-get answer :status) 401))
        (techo-sync--key-refused))
      ;; A command's answers neither start the wait nor end it.
      (unless (eq kind 'command)
        (techo-sync--server-answered answer (eq kind 'probe)))
      (unwind-protect
          (condition-case problem
              (funcall handler answer token)
            ;; No store: not the Note's error, and nothing of it to stop.
            (techo-sync-not-open (signal (car problem) (cdr problem)))
            (error
             (let ((why (format "an error in the shell: %s"
                                (techo-http--redact (error-message-string problem)
                                                    request))))
               (if id
                   ;; An event of its own, so under the lock.
                   (techo-sync--event
                    (lambda () (techo-sync--stop id why :in-flight nil)))
                 (techo-sync--feed-stop why)))))
        (setq techo-sync-requests
              (techo-sync--bounded
               (cons (list :label label :method (plist-get request :method)
                           :path (url-filename (url-generic-parse-url
                                                (plist-get request :url)))
                           :status (or (plist-get answer :status)
                                       (plist-get answer :error))
                           :echo (and (techo-sync--echo-p
                                       answer (cdr (assoc "Techo-Request-Id"
                                                          (plist-get request :headers))))
                                      t)
                           :sent (length (plist-get request :body))
                           :received (string-bytes (or (plist-get answer :body) ""))
                           :ms (* 1000 (- start sent))
                           :handled-ms (* 1000 (- (float-time) start)))
                     techo-sync-requests)))))
    (techo-sync--pump)))

(defun techo-sync--pump ()
  "Put the next request on the wire, when it is free and the session signed in.
One event, as the client-wide wait lets (`techo-sync--pump-gated').
Before a sign-in nothing is asked of the store, so a timer left by an
ended session opens none.  Outside an event, a merge due goes into its
file first (`techo-sync--apply-due'), so the merge's request is among
those due: the wait holds back what is sent, not what is written."
  (techo-sync--address-changed)
  (when (and techo-sync--key (not techo-sync--out) (not techo-sync--hold))
    (unless techo-sync--in-event (techo-sync--apply-due))
    (techo-sync--event #'techo-sync--pump-gated)))

(defun techo-sync--pump-timer ()
  "Pump, for a timer: a store that cannot open is logged, never signalled."
  (techo-sync--background #'techo-sync--pump))

;;;; The client-wide wait (slice M2c2)

(defun techo-sync-down ()
  "Return why nothing is sent now, the server failing, and till when; or nil.
The client-wide wait (`techo-sync--down') in words, while it holds
anything back: till its end, then while its probe is out.  Signed
out, that the server is tried again after a login."
  (techo-sync-down-words techo-sync--down (float-time) (null (techo-sync--session-key))))

(defun techo-sync--jitter ()
  "Return a random fraction from 0 to 1, the client-wide wait's jitter."
  (/ (random 1001) 1000.0))

(defun techo-sync--down-clear ()
  "End the client-wide wait, and cancel the timer armed for its end.
Its cause, told once (`techo-sync--server-answered'), is forgotten."
  (when techo-sync--down-timer
    (cancel-timer techo-sync--down-timer))
  (setq techo-sync--said (assq-delete-all 'wait techo-sync--said))
  (setq techo-sync--down nil techo-sync--down-timer nil))

(defun techo-sync--down-end ()
  "End the client-wide wait: the server answers again.  Say so."
  (techo-sync--down-clear)
  (techo-sync--log 'user "the server answers again: syncing goes on"))

(defun techo-sync--down-arm ()
  "Arm the timer that pumps when the client-wide wait ends; cancel the last.
None once a probe was answered.  A millisecond past the end, so the
timer never meets a wait that still runs by a rounding."
  (when techo-sync--down-timer (cancel-timer techo-sync--down-timer))
  (let ((until (plist-get techo-sync--down :until)))
    (setq techo-sync--down-timer
          (and until (run-at-time (+ 0.001 (max 0 (- until (float-time)))) nil
                                  #'techo-sync--pump-timer)))))

(defun techo-sync--gate ()
  "Return what the pump may send now, by the client-wide wait.
`wait' while it runs (`techo-sync-down-p'): nothing.  `probe' once it
has ended: the probe alone.  `open' with no wait, or once a probe was
answered: whatever is due."
  (cond ((null (plist-get techo-sync--down :until)) 'open)
        ((techo-sync-down-p techo-sync--down (float-time)) 'wait)
        (t 'probe)))

(defun techo-sync--pump-gated ()
  "Put the next request on the wire, within the client-wide wait.
In the pump's event.  While the wait runs, nothing; once it has ended,
the probe (`techo-sync--send-probe'); else what is due
\(`techo-sync--pump-1').  The create's, the mark left behind's and the
sync's own waits are each kept on their records, and a request is due
only once both its own and this one are over.  The first pump after a
probe was answered (:lifted) ends the wait when it sends nothing: no
real request is left to fail, so the outage is over
\(`techo-sync--down-end'); when it sends one, that request's answer
decides, as any real request's does."
  (pcase (techo-sync--gate)
    ('wait nil)
    ('probe (techo-sync--send-probe))
    (_ (techo-sync--pump-1)
       (when (plist-get techo-sync--down :lifted)
         (if techo-sync--out
             (setq techo-sync--down (plist-put (copy-sequence techo-sync--down) :lifted nil))
           (techo-sync--down-end))))))

(defun techo-sync--send-probe ()
  "Send the probe, the feed's end, `latest', to try the server again.
It is no Note's request and not the sync's own read, so it spends no
budget.  The client-wide wait takes its answer first
\(`techo-sync--server-answered'), then the client's sync, as any
answer's (`techo-sync--sync-answer'): a new mark brings a sync.  Not
`/health', which answers without the database."
  (techo-sync--send (techo-sync-sync-request) "probe"
                    (lambda (answer _token)
                      (when (plist-get answer :status)
                        (techo-sync--event
                         (lambda () (techo-sync--sync-answer answer nil)))))
                    nil nil nil 'probe))

(defun techo-sync--server-answered (answer probe)
  "Take ANSWER, to a request of the session's own, as news of the server.
PROBE is non-nil for the probe's.  Signed out, by a 401 to this request
or before it came, there is no wait, and nothing is said: a stale
answer starts none, and the server that answered a 401 is up.  An
answer the transport refused to send tells nothing of the server: the
wait stays as it was, a refused probe's as long again
\(:wait), so no probe loops.  A failure (`techo-sync-failure') starts
the client-wide wait, or makes it longer (`techo-sync-down-after'),
and arms the timer for its end.  The person is told when a wait
starts for a cause not told since the last wait truly ended: a request
that keeps failing while the probes are answered is told once, not at
each cycle, and another cause is told (slice M2c3).  The probe a
command asked for is told each time it fails: the person asked.  Any
other answer to the probe ends the wait (:lifted, see
`techo-sync--pump-gated'), but its failures stay counted: an answer to
a real request ends it for good, and says so.  With
`techo-sync-backoff-most' nil nothing waits."
  (let* ((down techo-sync--down) (now (float-time))
         (why (and techo-sync-backoff-most (techo-sync-failure answer))))
    (cond ((null (techo-sync--session-key)) (techo-sync--down-clear))
          ((eq (plist-get answer :error) 'refused)
           (when (and probe (plist-get down :until))
             (setq techo-sync--down
                   (plist-put (copy-sequence down) :until (+ now (plist-get down :wait))))
             (techo-sync--down-arm)))
          (why
           (setq techo-sync--down (techo-sync-down-after down answer now (techo-sync--jitter)))
           (techo-sync--down-arm)
           (let ((cause (plist-get techo-sync--down :why)))
             (techo-sync--log (if (or (plist-get down :asked)
                                      (not (equal cause (alist-get 'wait techo-sync--said))))
                                  'user 'step)
                              "%s%s" (techo-sync-down-words techo-sync--down now)
                              (if (plist-get down :until) "" ".  Edits are kept"))
             (setf (alist-get 'wait techo-sync--said) cause)))
          ((null down))
          (probe
           ;; The timer has run, or runs once more to no effect.
           (setq techo-sync--down (thread-first (copy-sequence down)
                                                (plist-put :until nil)
                                                (plist-put :lifted t)))
           (techo-sync--log 'step "the server answered the probe: the next request goes"))
          (t (techo-sync--down-end)))))

(defun techo-sync--ask-now ()
  "Try the server now, for a command the person ran during the client-wide wait.
Or a sign-in.  One probe goes at once, unless the `Retry-After' the
server gave still runs: then nothing is sent, and the person is told
when it ends, after which a command tries the server.  The probe goes
at the next pump, the command's own or the timer's, armed for now."
  (let ((down techo-sync--down) (now (float-time)))
    (when (techo-sync-down-p down now)
      (if (and (plist-get down :floor) (< now (plist-get down :floor)))
          (techo-sync--log 'user "%s: nothing is sent till %s; after that, a command \
tries the server at once" (plist-get down :why) (format-time-string "%T" (plist-get down :floor)))
        (setq techo-sync--down (thread-first (copy-sequence down)
                                             (plist-put :until now)
                                             (plist-put :asked t)))
        (techo-sync--down-arm)
        (techo-sync--log 'step "a command tries the server now, before the wait's end")))))

(defun techo-sync--command-now (function &optional position)
  "Call FUNCTION for a command that sends, as `techo-sync--command' does.
During the client-wide wait the person asked for it now: the server is
tried first (`techo-sync--ask-now').  POSITION is as that takes it."
  (techo-sync--command (lambda () (techo-sync--ask-now) (funcall function)) position))

(defun techo-sync--pump-1 ()
  "Put the next request on the wire, when it is free and the session signed in.
While a sync is due its own read goes, and nothing else; while it is
stalled, nothing.  Else a request a Note is owed goes first, then a
Note due a send, then a page of the feed."
  (when (and techo-sync--key (not techo-sync--out))
    (let ((sync (techo-store-sync techo-sync--store)))
      (if (plist-get sync :suspect)
          (unless (or (plist-get sync :stalled)
                      (and (plist-get sync :retry-at)
                           (> (plist-get sync :retry-at) (float-time))))
            (techo-sync--send-sync))
        (techo-sync--pump-work)))))

(defun techo-sync--pump-work ()
  "Put the next request on the wire: an owed one, a due one, then the feed's.
First the read of a restore the person asked for, if one waits
\(`techo-sync--send-restore', slice M2d2).  A Note whose turn sends
nothing, because its step stopped or stalled
it or made it wait, leaves the wire to the next: each Note takes one
turn, until a request is out.  A waiting Note whose facts changed
takes the event it waits on again first, then its turn, if it is due
one.  The feed's is a behind Note's read, or a page
\(`techo-sync--feed-ask')."
  (let ((taken nil) (id nil))
    (techo-sync--send-restore)
    (while (and (not techo-sync--out)
                (setq id (techo-sync--next-work taken)))
      (push id taken)
      (condition-case problem
          (progn
            (when (plist-get (techo-sync-record id) :waiting)
              (techo-sync--try-again id))
            (unless techo-sync--out
              (techo-sync--turn id)))
        (error (techo-sync--stop
                id (format "an error in the shell: %s" (error-message-string problem))
                :in-flight nil))))
    (when (and (not techo-sync--out)
               (plist-get techo-sync--feed :wanted)
               (not (plist-get techo-sync--feed :stop))
               (not (plist-get techo-sync--feed :page)))
      (techo-sync--feed-ask))))

(defun techo-sync--next-work (taken)
  "Return the next Note to take a turn on the wire, none of TAKEN; or nil.
A Note owed a request first, then a Note due a send or waiting on
facts that changed, in the store's order."
  (let ((ids (seq-difference (techo-store-ids techo-sync--store) taken)))
    (or (cl-find-if (lambda (id) (techo-sync--owes-p (techo-sync-record id))) ids)
        (cl-find-if (lambda (id)
                      (let ((record (techo-sync-record id)))
                        (or (techo-sync--due-p record) (techo-sync--tried-again record))))
                    ids))))

(defun techo-sync--turn (id)
  "Take node ID's turn on the wire: send what it is owed, or step as due.
A move is the queue table's (`techo-sync--move-dispatch', slice M3b4a)."
  (let* ((record (techo-sync-record id))
         (event (techo-sync--due-event record)))
    (cond ((techo-sync--owes-p record) (techo-sync--send-owed id))
          ((eq event 'move) (techo-sync--move-dispatch id))
          ((eq event 'status) (techo-sync--status-dispatch id))
          ((eq event 'move-again) (techo-sync--move-step id 'timeout))
          ((eq event 'move-drop)
           ;; Dropped, the edit it held back takes the turn.
           (techo-sync--move-dropped id)
           (unless (techo-sync--move-busy-p (techo-sync-record id)) (techo-sync--turn id)))
          (event (techo-sync--step id event (list :rid-new (techo-sync-uuid)))))))

(defun techo-sync--owes-p (record)
  "Return non-nil when RECORD is owed a request, not stopped and not waiting."
  (and (plist-get record :owed)
       (not (plist-get record :stopped)) (not (plist-get record :waiting))))

(defun techo-sync--may-step-p (record)
  "Return non-nil when RECORD may take an event of the client's own now.
Nothing holds it back: it is not stopped, its ID is in no other file,
it is not in review (`:review') nor to settle since the feed started
again (`:settle': its base is in doubt till its read), nothing of it
is out or owed, no backoff of it runs, and its latest save is held for
no limit (`techo-sync-precheck-hold', slice M3a1): nothing of such a
Note goes, its merge's write neither, till a save within the limit.
Nor a Task whose heading is gone from its Task file (`:missing'), nor
one that reads otherwise for its file's context alone
\(`:held-context'), till a save ends the hold (slice M3c4's review).
Nor a Note a promotion out of it reserves (`:promotion', slice
M3c8b) till the promotion is finished or abandoned.  Nor a Task made
on another device, arriving (`:intent' `:arrival', slice M3c8c): no
agreement holds it back from a send till its recovery decides it."
  (and record
       (not (techo-sync-precheck-hold record))
       (not (plist-get record :stopped)) (not (plist-get record :conflict))
       ;; A Task gone from its file, or held for its file's context (slice M3c4).
       (not (plist-get record :missing)) (not (plist-get record :held-context))
       ;; A promotion out of the Note open (slice M3c8b).
       (not (plist-get record :promotion))
       ;; A Task made elsewhere, arriving (slice M3c8c).
       (not (plist-get (plist-get record :intent) :arrival))
       (not (plist-get record :review)) (not (plist-get record :settle))
       (not (plist-get record :in-flight)) (not (plist-get record :owed))
       (not (and (plist-get record :retry-at)
                 (> (plist-get record :retry-at) (float-time))))))

(defun techo-sync--tried-again (record)
  "Return the event RECORD waits on, once its facts are not those it waited on.
Return nil while they are, or while RECORD may not step, or, a send
it waits on, while the queue holds it back (`techo-sync-held').  The facts are
worked out again for the event and its context, with the sync record
as it is now: no timer, and nothing tried again on the same facts."
  (let ((waiting (plist-get record :waiting)))
    (and waiting (techo-sync--may-step-p record)
         ;; A send held back by the queue is not tried again (slice M3a4).
         (not (and (eq (plist-get waiting :event) 'dispatch) (techo-sync-held record)))
         (not (equal (techo-sync-facts record (plist-get waiting :event)
                                       (techo-sync--with-sync (plist-get waiting :context)))
                     (plist-get waiting :facts)))
         (plist-get waiting :event))))

(defun techo-sync--try-again (id)
  "Take again the event node ID waits on, with the context it was raised with.
A request ID made for it and never sent is made anew."
  (let* ((waiting (plist-get (techo-sync-record id) :waiting))
         (context (plist-get waiting :context)))
    (techo-sync--step id (plist-get waiting :event)
                      (if (plist-member context :rid-new)
                          (plist-put (copy-sequence context) :rid-new (techo-sync-uuid))
                        context))))

(defun techo-sync--queue-view (record)
  "Return RECORD, a Note's, as the queue sees it (`techo-queue-note-view').
Its content slot is queued while its latest save is not agreed
\(`techo-sync-pending-p'), a move after it while that save asks for
one (`techo-sync--move-wanted', slice M3b4a), and a Task command after
that while its keyword asks for one (`techo-sync--status-wanted', slice
M3c6)."
  (techo-queue-note-view record (techo-sync-pending-p record) (techo-sync--move-wanted record)
                         (techo-sync--status-wanted record)))

(defun techo-sync--node-view (id)
  "Return node ID's record as the queue sees it, or nil when none is held here.
`techo-sync--queue-view'; a node the feed showed purged or gone from
the server (`:purged', `:gone') is lost, its view's state `purged'
\(the model's `lost'), whatever its machine's state.  A node the feed
showed out of the trash while its own edit is held for it (`:untrashed',
slice M3a4) keeps its trashed base, but is not in the trash for any
other node that judges it, a child's create or move: its view's base
is `active' (`techo-sync--folder-in-trash-p', the one judgement of a
folder in the trash, slice M3b5).  Only whether it is trashed counts
there; an archive the item showed is not kept.  Used only for the
nodes another node waits on or names.  Reads the store."
  (let ((record (and id techo-sync--store (techo-sync-record id))))
    (and record
         (let ((view (techo-sync--queue-view record)))
           (cond ((or (plist-get record :purged) (plist-get record :gone))
                  (plist-put view :state 'purged))
                 ((and (equal (plist-get (plist-get view :base) :state) "trashed")
                       (not (techo-sync--folder-in-trash-p record)))
                  (plist-put view :base (plist-put (copy-sequence (plist-get view :base))
                                                   :state "active")))
                 (t view))))))

(defun techo-sync--queue-context (view)
  "Return the queue's context for VIEW: the records of the nodes it waits on.
`:records', the view of the parent each of VIEW's creates names, when
it is held here (`techo-sync--node-view', operations.md E, slice
M3b3), and each of its moves (slice M3b4a); and the Task its next
edit waits for, a promotion's (`:dependency', slice M3c8b).  Reads the
store."
  (list :records (delq nil (cons (techo-sync--node-view (plist-get view :dependency))
                                 (mapcar (lambda (step)
                                           (and (memq (plist-get step :op) '(create move))
                                                (techo-sync--node-view (plist-get step :arg))))
                                         (techo-queue-steps view))))))

(defun techo-sync--queue-why (record)
  "Return why the queue will not let RECORD's next step go, or nil when it may.
Judged only for a Note at rest, whose step is not yet frozen: the
queue's `eligible' on the Note's view (`techo-sync--queue-view'), its
WHY when no step may go: `held' for a step on a base the server has in
its trash (operations.md C), `done' for a Note with nothing to send;
`waiting' for a create whose parent's create is not answered, or whose
parent is in the server's trash, and `orphaned' for one whose parent
is lost (operations.md E, slice M3b3): purged, gone, or no longer held
here.  The parent's record is read from the store
\(`techo-sync--queue-context').  A frozen request is no step to judge:
it goes again as before, its answer lost."
  (let ((view (techo-sync--queue-view record)))
    (and (eq (plist-get view :state) 'idle)
         (let* ((context (techo-sync--queue-context view))
                (eligible (techo-queue-eligible view context))
                (why (and (null (car eligible)) (cdr eligible))))
           (cond ((not (stringp why)) why)
                 ((techo-queue-lost-p why nil context) 'orphaned)
                 (t 'waiting))))))

(defun techo-sync--waits-on (record)
  "Return the parent RECORD's create waits on, or nil when it waits on none.
Its create's, not yet answered: the parent it was frozen with, else
its latest save's.  Or the new parent of a move of RECORD's not yet
sent: one its move record holds queued, else the one its latest
save asks for (`techo-sync--move-wanted', slice M3b4a).  Pure."
  (if (eq (plist-get record :machine) 'create)
      (and (null (plist-get record :base))
           (plist-get (or (plist-get record :frozen) (plist-get record :save)) :parent))
    (let ((move (techo-queue-note-move record)))
      (and (not (techo-sync--move-busy-p record))
           (if (plist-get move :queue)
               (plist-get (car (plist-get move :queue)) :arg)
             (car (techo-sync--move-wanted record)))))))

(defun techo-sync--held-title (id)
  "Return the title of node ID when it is held here and has one, else nil.
A parent's link description (`techo-note-inject', slice M3b3).  Reads
the store."
  (let* ((record (and id techo-sync--store (techo-sync-record id)))
         (title (plist-get (or (plist-get record :save) (plist-get record :base)) :title)))
    (and title (not (equal title "")) title)))

(defun techo-sync--parent-name (id)
  "Return a name for node ID, a parent: its title, else its file's name.
The ID itself when it is not held here (`techo-sync--folder-name').
Reads the store."
  (let ((record (and id techo-sync--store (techo-sync-record id))))
    (if record (techo-sync--folder-name record) id)))

(defun techo-sync--folder-name (record)
  "Return a name for RECORD's node, a folder: its title, else its file's name.
Its latest save's title, else its base's.  Pure."
  (let ((title (plist-get (or (plist-get record :save) (plist-get record :base)) :title)))
    (if (and title (not (equal title ""))) title (techo-sync--name record))))

(defun techo-sync--say-wait (id)
  "Tell the person node ID's create waits on its parent, or is orphaned.
Nothing when it does neither, or when its save is held: the hold was
said (`techo-sync--prechecked')."
  (let ((record (techo-sync-record id)))
    (unless (or (null record) (techo-sync-precheck-hold record))
      (let ((words (techo-sync--wait-words record)))
        (when words (techo-sync--log 'refused "%s" words))))))

(defun techo-sync--wait-words (record)
  "Return the words of RECORD's create held for its parent, or nil.
`waiting': it names the parent, and says why it waits: not on the
server yet, or in its trash.  `orphaned': the parent is lost, gone
from the server or no longer held here (`techo-sync--lost-why'), and
the words say which and name both ways out, a save naming a parent that
is not lost, or none, and `techo-sync-cancel' (slice M3b3).  Reads the
store."
  (let* ((name (techo-sync--name record)) (id (techo-sync--waits-on record))
         (parent (techo-sync--parent-name id))
         (view (techo-sync--node-view id))
         (move (eq (plist-get record :machine) 'upload)))
    (pcase (and id (techo-sync-held record))
      ;; A move behind an edit given up (round 2): the owner's decision O5
      ;; hands a move over only with nothing given up.
      ((and 'nil (guard (and move (techo-sync--move-wanted record)
                             (not (techo-sync--move-busy-p record))
                             (plist-get record :given-up)
                             (not (techo-sync-pending-p record)))))
       (format "%s's move %s waits: an edit sent earlier was refused and given up, and a copy of \
it may still land, so nothing is moved till a later edit is taken.  Save an edit of it: it goes \
first, and the move follows; or put its TECHO_PARENT back" name
               (techo-sync--parent-words (car (techo-sync--move-wanted record)))))
      ((and 'waiting (guard move))
       ;; A move waits as a create does; the edits pass it (slice M3b4a).
       (format "%s's move waits: %s, its new parent, %s; the move goes once %s, and its \
edits go meanwhile" name parent
               (if (and (plist-get view :base)
                        (equal (plist-get (techo-queue-projected view) :state) "trashed"))
                   "is in the server's trash" "is not on the server yet")
               (if (plist-get view :base) (format "%s is out of it" parent)
                 (format "%s's create is answered" parent))))
      ((and 'orphaned (guard move))
       (format "%s cannot be moved: its new parent, %s, is %s, and nothing was sent.  Save it \
naming another Project or Journal, or its parent on the server, and that goes" name parent
               (if (eq (techo-sync--lost-why id) 'parent-gone) "gone from the server"
                 "no longer synced here")))
      ('waiting
       (if (and (plist-get view :base)
                (equal (plist-get (techo-queue-projected view) :state) "trashed"))
           (format "%s is waiting: %s, its parent, is in the server's trash; its create goes \
once %s is out of it" name parent parent)
         (format "%s is waiting: %s, its parent, is not on the server yet; its create goes once \
%s's create is answered" name parent parent)))
      ('orphaned
       (if (eq (techo-sync--lost-why id) 'parent-gone)
           (format "%s cannot be created: its parent, %s, is gone from the server, and nothing \
was sent.  Save it naming a Project or Journal that is not gone, or none, and it goes; or M-x \
techo-sync-cancel stops syncing it" name parent)
         (format "%s cannot be created: its parent, %s, is no longer synced here, and nothing \
was sent.  Save it naming a Project or Journal synced here, or none, and it goes; enrol the \
parent again; or M-x techo-sync-cancel stops syncing it" name parent))))))

(defun techo-sync--lost-why (id)
  "Return why the parent ID is lost: `parent-gone' or `parent-not-held'; or nil.
`parent-gone': its record says the server holds it no more, purged,
gone or dead.  `parent-not-held': no record of it is held here, as
after `techo-sync-forget', or the new ID the review `identity' gives
its file.  Nil for one that is not lost.  Reads the store."
  (let ((view (techo-sync--node-view id)))
    (cond ((null view) 'parent-not-held)
          ((techo-queue-lost-p id nil (list :records (list view))) 'parent-gone))))

(defun techo-sync-held (record)
  "Return why RECORD's next step may not go now, the queue holding it; or nil.
Slice M3a4, the owner's decision 5 (2026-12-18).  `untrashed': the
feed showed the Note on the server again while its edit was held for
the server's trash (`:untrashed'), and the edit waits for the person,
their next save of it or `techo-sync-resume', never going by itself.
Released by the person (`:released', `techo-sync--released'), the
step goes whatever its base: the server holds a revision past the
base, so a write on it meets a 412 first (the guide, \"Putting a node
away\"), then the head is read and merged, or held again, as after
any.  `:untrashed' is kept only while the base is short of its
revision and the Note is not gone (`techo-sync-behind-settled',
`techo-sync--gone').  Else the queue's own reason
\(`techo-sync--queue-why'): `held' while its base is in the server's
trash; `waiting' while its create waits on its parent's, `orphaned'
when that parent is lost (slice M3b3).  Reads the parent's record from
the store."
  (let ((untrashed (plist-get record :untrashed)))
    (cond ((null untrashed) (techo-sync--queue-why record))
          ((not (plist-get untrashed :released)) 'untrashed))))

(defun techo-sync--unread-past-trash (record)
  "Return the revision past RECORD's base in the trash that no item showed trashed.
Or nil.  RECORD's edit is held for the server's trash (`techo-sync-held'),
its Note not gone, and a revision past its base waits (`:behind') whose
words are not those of a node shown in the trash (the function
`techo-sync--trashed-held'): an item came while the Note's own hold or
its review kept it from the feed (slice M3a4), so the Note may be out
of the trash, unseen.  The person's save, resume or resolve sends the
edit (`techo-sync--released'), never the feed.  Pure."
  (let ((behind (plist-get record :behind)))
    (and (eq (techo-sync-held record) 'held)
         (not (plist-get record :gone))
         (> (or (plist-get behind :revision) 0)
            (or (plist-get (plist-get record :base) :revision) 0))
         (not (techo-sync--trashed-held record))
         (plist-get behind :revision))))

(defun techo-sync--due-event (record)
  "Return the event RECORD is due now, `dispatch' or `recover'; or nil.
Or, for its move (slice M3b4a), `move', to hand it to the queue table
and send it (`techo-sync--move-due-p'), `move-again', a move out
with nothing in flight, as after a timeout, or `move-drop', a refused
move its latest save no longer asks for (`techo-sync--move-dropped').
A create's reads after a restore are dispatched as its sends are; an
upload's, its node read again and its lookup, go again as after a
timeout, the models' `recover'.  A waiting Note is due nothing: the
event it waits on goes again only on new facts (`techo-sync--tried-again').
Nor is a Note whose latest save is held for a limit
\(`techo-sync--may-step-p', slice M3a1), nor one whose step the queue
holds back (`techo-sync-held', slice M3a4)."
  (and (techo-sync--may-step-p record) (not (plist-get record :waiting))
       (not (techo-sync-held record))
       (pcase (cons (plist-get record :machine) (plist-get record :state))
         ((or '(create . queued) '(create . creating)) 'dispatch)
         ;; A create's reads: the restore mark's, and since slice M3b1 the
         ;; give-up rule's lookups after its echoed 412, revision 1 read
         ;; back, and the head.
         ((or '(create . checking) '(create . looking) '(create . fetching)) 'dispatch)
         ;; A frozen write with nothing out, after a stop and a resume:
         ;; the same request again.
         ('(upload . waiting) 'dispatch)
         ;; A move not at rest holds the content back (the owner's decision
         ;; O5, slice M3b4a); one out with nothing in flight, its answer
         ;; set aside or lost to a 401, goes again as after a timeout.
         ((and '(upload . idle) (guard (techo-sync--move-busy-p record)))
          (pcase (plist-get (plist-get record :move) :state)
            ('out 'move-again)
            ;; A refused move the latest save no longer asks for (round 2),
            ;; or a refused Task command (slice M3c6).
            ('refused (and (null (if (techo-sync--status-step-p record)
                                     (techo-sync--status-wanted record)
                                   (techo-sync--move-wanted record)))
                           'move-drop))))
         ('(upload . idle) (cond ((techo-sync-pending-p record) 'dispatch)
                                 ((techo-sync--move-due-p record) 'move)
                                 ;; A Task command (slice M3c6).
                                 ((techo-sync--status-due-p record) 'status)))
         ;; The head read after a 412, its answer lost (M2b3), or the mark's;
         ;; the give-up rule's lookups after it (M2b5); a write of ours read
         ;; back (M3b1).
         ('(upload . checking) 'recover)
         ('(upload . looking) 'recover)
         ('(upload . fetching) 'recover))))

(defun techo-sync--due-p (record)
  "Return non-nil when RECORD is due a send now."
  (and (techo-sync--due-event record) t))

(defun techo-sync-busy-p ()
  "Return non-nil while a request is out or work waits for the wire now.
Work owed or due while the client-wide wait holds it back counts too:
it goes once the probe is answered.  So does a restore's read the
person asked for (`techo-sync--restoring', slice M2d2).  A stalled sync
waits for the person, and the work behind it with it.
A waiting Note does not count: it waits for its facts to change, or
for the person.  With no store open, only a request out counts: no
store is opened."
  (let ((sync (and techo-sync--store (techo-store-sync techo-sync--store))))
    (or techo-sync--out
        (and techo-sync--key techo-sync--store
             (if (plist-get sync :suspect)
                 (not (plist-get sync :stalled))
               (or techo-sync--restoring
                   (cl-some (lambda (id)
                              (let ((record (techo-sync-record id)))
                                (or (techo-sync--due-p record)
                                    (techo-sync--owes-p record))))
                            (techo-store-ids techo-sync--store))
                   (and (plist-get techo-sync--feed :wanted)
                        (not (plist-get techo-sync--feed :stop)))))))))

(defun techo-sync--asking (record)
  "Return the request ID RECORD's next lookup asks about.
The first given-up ID not yet settled (the give-up rule); then, held back after
a restore, the frozen request's own (rule 5)."
  (or (plist-get (techo-sync--pending (plist-get record :given-up)) :rid)
      (if (eq (plist-get record :machine) 'create) (plist-get record :rid)
        (plist-get (plist-get record :attempt) :rid))))

(defun techo-sync--copy-revision (record)
  "Return the revision of the write of ours that RECORD is to read back.
A create's is 1; an upload's, the revision its outcome names, the
write that landed (the guide, \"What comes back\")."
  (if (eq (plist-get record :machine) 'create) 1
    (cdr (plist-get record :outcome))))

(defun techo-sync--send-note (id kind)
  "Send node ID's request of KIND: create, put, get, getrev, lookup or move.
A create carries the mark synced to, a PUT its base's, and a move its
move record's frozen request's (slice M3b4a)."
  (let* ((record (techo-sync-record id))
         (request (pcase kind
                    ('create (techo-sync-create-request
                              record (plist-get (techo-store-sync techo-sync--store)
                                                :synced)))
                    ('get (techo-sync-get-request id))
                    ('getrev (techo-sync-revision-request id (techo-sync--copy-revision record)))
                    ('lookup (techo-sync-lookup-request (techo-sync--asking record)))
                    ;; The queue-table record's request: a move, or a Task
                    ;; command (slice M3c6).
                    ('move (if (techo-sync--status-step-p record)
                               (techo-sync-status-request record)
                             (techo-sync-move-request record)))
                    (_ (techo-sync-put-request record))))
         (rid (pcase kind
                ('create (plist-get record :rid))
                ('put (plist-get (plist-get record :attempt) :rid))
                ('lookup (techo-sync--asking record))
                ('move (plist-get (plist-get (plist-get record :move) :attempt) :rid))))
         (token (cl-incf techo-sync--tokens)))
    (setq record (plist-put record :live token))
    (setq record (plist-put record :in-flight token))
    (setq record (plist-put record :retry-at nil))
    (techo-store-put-record techo-sync--store id record)
    (techo-sync--send request (format "%s %s" kind (techo-sync--name record))
                      (lambda (answer token)
                        ;; The answer, its step and what it sends: one event.
                        (techo-sync--event
                         (lambda ()
                           (if (eq kind 'move)
                               (techo-sync--move-answer id rid answer token)
                             (techo-sync--note-answer id kind rid answer token)))))
                      nil token id)))

(defun techo-sync--note-answer (id kind rid answer token)
  "Feed ANSWER, to node ID's request of KIND with request ID RID, as an event.
TOKEN is the request's callback token.  The answer goes through the
client's sync first (`techo-sync--sync-answer'), and the Note's table
judges it with the sync record as it was before.  A stopped Note's
answer still goes through its table, so what the server did is
settled; when no row takes it, it is kept in the record's :late for
the next start.  An answer showing a mark left behind settles nothing,
and the request goes again after the shell's backoff.  A write's lost
answer is never set aside, a sync due or not (slice M3a4): its table
notes that the write may have landed (`techo-sync--lost-write-p').  A
head read after a 412 at or below the revision sent stops the Note at
once (`techo-sync--head-not-past', the owner's decision 9)."
  (let* ((record (plist-put (techo-sync-record id) :in-flight nil))
         (event (techo-sync--head-event
                 record (techo-sync-answer-event (plist-get record :machine) kind answer rid)
                 answer))
         (sync (techo-store-sync techo-sync--store))
         (context (append (list :answer answer :token token :rid-sent rid :kind kind
                                :sync sync)
                          ;; What the file holds: a decision, on the head
                          ;; read or after the give-up rule's lookups,
                          ;; may rest the Note on the head, agreed as
                          ;; the file holds it.
                          (and (memq event '(head not-so-far))
                               (list :text (techo-sync--file-text record))))))
    (when (techo-sync--unechoed-p event answer kind)
      ;; Not part of the machine's facts: only the stall's words read it.
      (setq record (plist-put record :unechoed (1+ (or (plist-get record :unechoed) 0)))))
    (techo-store-put-record techo-sync--store id record)
    (when (plist-get answer :status)
      (techo-sync--sync-answer
       answer (techo-sync-unmarked-restored-p record sync answer event)))
    (when (memq 'mark-old (techo-sync-sync-answer-facts sync answer nil))
      (techo-sync--later id (techo-sync--backoff-delay
                             (max 1 (or (plist-get record :sends) 1)))))
    (cond
     ((and (techo-sync-set-aside-p sync answer event)
           (not (techo-sync--lost-write-p record answer)))
      ;; Most answer rows of the tables do not name these facts, so the
      ;; table is not asked.
      (techo-sync--log 'step "%s: %s set aside by its restore mark (%s)"
                       (techo-sync--name record) (or event (plist-get answer :status))
                       (or (techo-http-mark answer) "a sync is due")))
     ((and (memq event '(created applied))
           (not (natnump (alist-get 'revision (techo-sync--json answer)))))
      (techo-sync--stop id (format "the server's %s answer has no revision; \
it was not taken" (plist-get answer :status))))
     ((and (null event) (memq kind '(create put)) (eql (plist-get answer :status) 413))
      ;; No echo: a size limit's refusal, the server's or a proxy's, never
      ;; sent again as if in doubt (`techo-sync-answer-event').
      (techo-sync--stop id "the server, or a proxy before it, refused the request as \
too large (413), with no request-ID echo: nothing was given up, and nothing was \
sent again"))
     ((techo-sync--head-not-past record event answer)
      (techo-sync--stop id (techo-sync--head-not-past record event answer)))
     ((techo-sync--head-lacks record event answer)
      (techo-sync--stop id (techo-sync--head-lacks record event answer)))
     ((null event)
      (techo-sync--stop
       id (format "an answer this slice has no event for: %s %s"
                  (or (plist-get answer :status) (plist-get answer :error))
                  (or (alist-get 'code (techo-sync--json answer))
                      (plist-get answer :detail) ""))))
     ((and (eq kind 'getrev) (eq event 'revision)
           (techo-sync--copy-not-asked record (techo-sync--json answer)))
      (techo-sync--stop id (techo-sync--copy-not-asked record (techo-sync--json answer))))
     ((and (eq kind 'getrev) (eq event 'not-found) (not (plist-get record :stopped)))
      ;; The guide, "`GET /v1/nodes/{id}/revisions/{n}'": a 404 is a
      ;; revision that kept no copy, or a node that is gone: read the node
      ;; to tell which.  Nothing is decided on the copy's 404 alone
      ;; (slice M3b1).
      (techo-store-put-record techo-sync--store id
                              (plist-put record :copy-gone (techo-sync--copy-revision record)))
      (techo-sync--owe id 'get))
     ((and (eq kind 'get) (plist-get record :copy-gone) (eq (plist-get record :state) 'fetching))
      (techo-store-put-record techo-sync--store id (plist-put record :copy-gone nil))
      (if (eq event 'head)
          (techo-sync--stop
           id (format "revision %s of this Note, a write of its own, has no copy on the server \
\(404), yet the node is there at revision %s: the guide says a write's copy is kept, so \
nothing was decided; resume to read it again"
                      (plist-get record :copy-gone)
                      (plist-get (techo-sync--node (techo-sync--json answer)) :revision)))
        ;; A 404: the node is gone, which the copy's 404 meant.  A fault
        ;; or a 401: the table's, whose read of the copy goes again.
        (techo-sync--step id event context)))
     ((plist-get record :stopped)
      (let ((taken (techo-sync--take record event context)))
        (if (plist-get taken :stop)
            (techo-sync--stop
             id (plist-get record :stopped)
             :late (append (plist-get record :late)
                           (list (list event (plist-get answer :status) rid))))
          (techo-sync--commit id taken)
          (techo-sync--log 'step "%s: an answer to a stopped Note settled: %s"
                           (techo-sync--name record) event))))
     (t (techo-sync--step id event context)))))

(defun techo-sync-head-past-p (expected head)
  "Return non-nil when HEAD, a node read, is past the revision EXPECTED.
After a 412 to `If-Match' EXPECTED the server held a revision past
it; a read that shows none is no answer to decide on."
  (let ((revision (plist-get head :revision)))
    (and (natnump revision) (> revision expected))))

(defun techo-sync--head-event (record event answer)
  "Return the event ANSWER, EVENT to RECORD's request, is for its table.
A head read after an upload's final 412, or after a restore held its
request, whose node shows no revision is a `fault': no answer to
decide on, read again within the budget (slice M3a4; before, a held
read of one was judged not as it was, and reviewed).  One that shows a revision
at or below the one expected stops the Note before its table is asked
\(`techo-sync--head-not-past', slice M3a4).  Any other: EVENT."
  (let ((node (and (eq event 'head) (techo-sync--node (techo-sync--json answer)))))
    (if (and node (eq (plist-get record :machine) 'upload)
             (eq (plist-get record :state) 'checking)
             (natnump (plist-get (plist-get record :attempt) :if-match))
             (not (natnump (plist-get node :revision))))
        'fault
      event)))

(defun techo-sync--head-not-past (record event answer)
  "Return why ANSWER, EVENT to RECORD's head read after its 412, stops it; or nil.
Nil unless it is such a read, the upload's in `checking', held by no
restore, and the node it shows is at or below the revision the request
expected (`techo-sync-head-past-p'); one that shows no revision is a
fault before this is asked (`techo-sync--head-event').  The guide says
such a read means
the database was restored (\"The revision is the ETag\").  The owner's
decision 9 (2026-12-18): the Note stops at once, in words, nothing
written or sent, and a resume reads it again; no budget is spent on
reads that cannot help."
  (let ((node (and (eq event 'head) (techo-sync--node (techo-sync--json answer))))
        (expected (plist-get (plist-get record :attempt) :if-match)))
    (and node (eq (plist-get record :machine) 'upload)
         (eq (plist-get record :state) 'checking)
         (not (plist-get record :held))
         (natnump expected)
         (not (techo-sync-head-past-p expected node))
         (format "the server's version read after the 412 is at revision %s, not past \
revision %d, which the edit was sent on: the server may have been restored from a backup.  \
Nothing was written or sent; resume to read it again"
                 (plist-get node :revision) expected))))

(defun techo-sync--lost-write-p (record answer)
  "Return non-nil when ANSWER is a lost answer to RECORD's write.
No answer at all (`:error'), a restart's among them, while the
record's create or replace is out (`creating', `waiting').  While a
sync is due it is not set aside as an answer showing a mark is: no
mark came, and the write may have landed, which its table notes
\(`set-may-have-landed', slice M3a4).  A read's lost answer is set
aside: the read goes again once the sync decides."
  (and (plist-get answer :error)
       (member (cons (plist-get record :machine) (plist-get record :state))
               '((create . creating) (upload . waiting)))
       t))

(defun techo-sync--head-lacks (record event answer)
  "Return why ANSWER, EVENT to RECORD's head read after its 412, cannot be merged.
Nil unless it is such a read, the upload's in `checking', held by no
restore, and it shows no node, or one with no body or no title: the
guide promises the whole node (guide gap).  The Note then stops, in
plain words, and a resume reads it again."
  (let ((node (techo-sync--node (techo-sync--json answer))))
    (and (eq event 'head) (eq (plist-get record :machine) 'upload)
         (eq (plist-get record :state) 'checking) (not (plist-get record :held))
         (not (and (stringp (plist-get node :body)) (stringp (plist-get node :title))))
         "the server's version read after the 412 came without its node, its body or \
its title: it cannot be merged; nothing was written or sent.  Resume to read it again")))

(defun techo-sync--file-text (record)
  "Return the text in RECORD's file now, or nil when it cannot be read as one.
The whole file's, in which its node is (`techo-sync--node-read').  Nil
too for a Task whose file's context is not its record's
\(`techo-sync--context-moved-p', slice M3c5's review): nothing is
agreed from a read under a context the Task was not saved under."
  (let* ((file (plist-get record :file))
         (text (and file (file-readable-p file)
                    (condition-case nil (plist-get (techo-sync--node-read record) :text)
                      (error nil)))))
    (and text (not (techo-sync--context-reads-otherwise-p record text)) text)))

(defun techo-sync--later (id delay)
  "Make node ID due again only after DELAY seconds, and pump then."
  (techo-store-put-record techo-sync--store id
                          (plist-put (techo-sync-record id) :retry-at
                                     (+ (float-time) delay)))
  (run-at-time delay nil #'techo-sync--pump-timer))

;;;; The restore mark's sync

(defun techo-sync--sync-state (sync)
  "Return the sync table's state of the sync record SYNC."
  (cond ((null (plist-get sync :suspect)) 'synced)
        ((plist-get sync :stalled) 'stalled)
        (t 'due)))

(defun techo-sync-sync-effects (sync event effects mark)
  "Return the sync record SYNC with the sync table's EFFECTS of EVENT written.
MARK is the mark the event's answer showed, or nil.  A sync falls due
with that mark, or `:unshown' for a 412 `restored' showing none; the
count goes up with each read sent and starts again when the sync
decides or is resumed; the marks left follow `techo-sync-marks-left'.
The send and the fan-out of `restore-learned' are the caller's."
  (let ((new (copy-sequence sync)))
    (cl-flet ((put (key value) (setq new (plist-put new key value))))
      (dolist (effect effects new)
        (pcase effect
          ('set-sync-due (put :suspect (or mark :unshown)))
          ('clear-sync-due (put :suspect nil) (put :retry-at nil))
          ('write-sync-round (put :round (1+ (or (plist-get sync :round) 0))))
          ('write-sync-count (put :sends (if (eq event 'dispatch)
                                             (1+ (or (plist-get sync :sends) 0))
                                           0)))
          ('set-sync-stalled (put :stalled (if (eq event 'dispatch) "unanswered"
                                             "401")))
          ('clear-sync-stalled (put :stalled nil) (put :retry-at nil))
          ('write-synced-mark (put :synced mark))
          ('write-marks-left (put :left (techo-sync-marks-left sync mark)))
          ((or 'restore-learned 'send-sync) nil)
          (_ (error "Techo: the sync table wrote `%s', which the shell does not know"
                    effect)))))))

(defun techo-sync--sync-take (event facts &optional mark)
  "Take EVENT with FACTS on the client's sync record, and keep the step.
MARK is the mark the event's answer showed.  Return the step's effects
with the state before and after: (BEFORE AFTER . EFFECTS); nil when the
sync table has no row, which changes nothing."
  (let* ((sync (techo-store-sync techo-sync--store))
         (before (techo-sync--sync-state sync))
         (step (condition-case nil
                   (techo-machine-step techo-machine-sync before (cons event facts))
                 (techo-machine-no-transition nil))))
    (when step
      (techo-store-put-sync techo-sync--store
                            (techo-sync-sync-effects sync event (cdr step) mark))
      (techo-sync--log 'step "the sync: %s, %s %S -> %s %S" before event facts
                       (car step) (cdr step))
      (cons before (cons (car step) (cdr step))))))

(defun techo-sync--sync-answer (answer unmarked-restored)
  "Take ANSWER, any answer a Note takes, through the client's sync first.
UNMARKED-RESTORED is the Note's judgement of a 412 `restored' showing
no mark.  A mark another than the one synced to, or a first, brings a
sync, which the sync's own read decides."
  (let* ((sync (techo-store-sync techo-sync--store))
         (taken (techo-sync--sync-take
                 'answer (techo-sync-sync-answer-facts sync answer unmarked-restored)
                 (techo-http-mark answer))))
    (when (and taken (eq (car taken) 'synced) (eq (cadr taken) 'due))
      (techo-sync--log 'user "an answer showed %s: a sync is due, and nothing \
settles until its own read shows the mark"
                       (if (techo-http-mark answer)
                           (format "the restore mark %s" (techo-http-mark answer))
                         "a restored refusal with no mark")))))

(defun techo-sync-sync-stop ()
  "Return why the sync of the restore mark stalled, for the person; or nil.
With no store open, nil: no store is opened."
  (pcase (and techo-sync--store (plist-get (techo-store-sync techo-sync--store) :stalled))
    ("unanswered" "no answer to the sync's read showed the restore mark; every \
Note waits for it: resume (M-x techo-sync-resume) to read it again")
    ("401" "the server refused the key on the sync's read (401): log in again, \
then resume")))

(defun techo-sync--send-sync ()
  "Send the sync's own read, or stall the sync once its budget is spent."
  (let* ((sync (techo-store-sync techo-sync--store))
         (taken (techo-sync--sync-take 'dispatch
                                       (techo-sync-sync-dispatch-facts sync))))
    (cond ((memq 'send-sync (cddr taken))
           (let ((round (plist-get sync :round)))
             (techo-sync--send (techo-sync-sync-request) "sync"
                               (lambda (answer _token)
                                 ;; The sync's decision and every Note's hold:
                                 ;; one event, one commit.
                                 (techo-sync--event
                                  (lambda () (techo-sync--sync-answered answer round)))))))
          ((eq (cadr taken) 'stalled)
           (techo-sync--log 'stop "%s" (techo-sync-sync-stop))))))

(defun techo-sync--sync-answered (answer round)
  "Take ANSWER to the sync's own read, sent for the sync of ROUND.
A 401 stalls the sync, as any 401 is shown.  The mark it shows, if
the read is of the sync now due, decides it: the same, the first, or
a restore, which every Note takes as `restore-learned', and which
starts the feed again (`techo-sync--start-again'), all in the sync's
event.  A read that decides nothing goes again after the shell's
backoff."
  (let* ((sync (techo-store-sync techo-sync--store))
         (mark (techo-http-mark answer))
         (taken (techo-sync--sync-take
                 'mark-read (techo-sync-sync-read-facts sync answer round) mark)))
    (cond ((null taken))
          ((and (eq (cadr taken) 'stalled)
                (equal (plist-get (techo-store-sync techo-sync--store) :stalled) "401"))
           (techo-sync--log 'stop "%s" (techo-sync-sync-stop)))
          ((and (memq (car taken) '(due stalled)) (eq (cadr taken) 'synced))
           (techo-sync--log 'user "the sync's read showed the restore mark %s: %s"
                            mark (cond ((memq 'restore-learned (cddr taken))
                                        "the server was restored")
                                       ((plist-get sync :synced) "it was so already")
                                       (t "the first mark held")))
           (when (memq 'restore-learned (cddr taken))
             (techo-sync--restore-learned)
             (techo-sync--start-again "the server was restored from a backup")))
          ((eq (cadr taken) 'due)
           (let ((delay (techo-sync--backoff-delay
                         (or (plist-get (techo-store-sync techo-sync--store) :sends) 1))))
             (techo-store-put-sync techo-sync--store
                                   (plist-put (techo-store-sync techo-sync--store)
                                              :retry-at (+ (float-time) delay)))
             (run-at-time delay nil #'techo-sync--pump-timer))))))

(defun techo-sync--restore-learned ()
  "Every Note takes `restore-learned': the server was restored.
A request out is held and its node read again; a Note at rest is
unchanged.  A stopped Note takes it too, and sends once resumed."
  (dolist (id (techo-store-ids techo-sync--store))
    (condition-case problem
        (progn
          (techo-sync--step id 'restore-learned)
          ;; A Note's move record takes it on the queue table (slice M3b4a).
          (when (plist-get (techo-sync-record id) :move)
            (techo-sync--move-step id 'restore-learned)))
      (error (techo-sync--stop id (format "an error in the shell: %s"
                                          (error-message-string problem)))))))

;;;; The node seam (slice M3c3)

;; A record syncs one node, and the shell reaches a node's text only
;; through this section.  Each function takes the node's record, nil
;; for a file not synced yet, and its file's text where it needs one:
;;
;;   `techo-sync--node-shape'    pure  what the node is in its file
;;   `techo-sync--node-read'     disk  its file read, the hash the node's
;;   `techo-sync--node-project'  pure  its value in a file's text
;;   `techo-sync--node-hash'     pure  the hash of its bytes in a text
;;   `techo-sync--node-inject'   pure  a value written in: the file's new text
;;   `techo-sync--node-write'    disk  the guarded write of that text
;;   `techo-sync--name'          pure  its name in the person's words
;;   `techo-sync--node-at'       store the record of the node at a position
;;
;; A file node, a Note, a Project or a Journal, is its whole file: its
;; text, its bytes and their hash are the file's, a value goes into the
;; file's whole text, and each function does what the shell did before
;; the seam.  A heading, a Task in a Task file (slice M3c4), is one
;; subtree of its file, found by its ID (`techo-note-file-nodes',
;; `techo-sync--heading-of'), projected by `techo-note-heading-project'
;; with the file's context, its hash its subtree's
;; (`techo-note-node-hash'), named by its file and its title, and at
;; point the innermost managed heading (`techo-sync--managed-at').  A
;; save of a Task file works its nodes and context out once
;; (`techo-sync--task-read').  Since slice M3c5 a value goes into a
;; heading's subtree alone (`techo-sync--heading-inject'), spliced back
;; over the bytes it was made from (`techo-sync--heading-splice'), and
;; the file is written whole by the same guarded write, its receipt the
;; subtree's hash; `techo-sync--node-create' still signals for one, a
;; Task's restore being a later build's (decision C5).  One branch tells the
;; shapes apart, `techo-sync--node-shape'.  An intent's `:before' and
;; `:after', and a record's `:hash' and `:agreed-hash', are the node's
;; hashes, so recovery and the agreement judge the node, not its file.
;;
;; No other function names what reads, hashes or writes a node's text:
;; `techo-note-read', `techo-note-project', `techo-note-inject',
;; `techo-note-write', `techo-note-replace-and-write', the heading's,
;; enrolment's and restore's own, nor `secure-hash' but for the local
;; trash's whole-file hash (`techo-sync--bytes-hash').  A spec reads
;; the package's forms and holds the rule, as the store's SQLite rule is
;; held (`techo-store-test-only-the-node-seam-reaches-a-nodes-text').

(defun techo-sync--node-shape (record)
  "Return the shape of RECORD's node in its file: `file' or `heading'.
RECORD nil is a file not synced yet.  A record says its shape
\(`:shape'): none, or `file', is a file node's, a Note's, a Project's
or a Journal's, and every record is one before slice M3c4; `heading'
is a Task's, one subtree of a Task file (slice M3c4).  Any other shape
signals, so nothing is read, hashed or written.  The one test of a
node's shape (the node seam).  Pure."
  (pcase (plist-get record :shape)
    ((or 'nil 'file) 'file)
    ('heading 'heading)
    (shape (error "Techo: a node of shape %s is not one this build syncs" shape))))

(defun techo-sync--heading-p (record)
  "Return non-nil when RECORD's node is a heading, a Task in a Task file.
Pure."
  (eq (techo-sync--node-shape record) 'heading))

(defvar techo-sync--nodes-memo nil
  "The last Task file's text whose headings were listed, and them.
\(TEXT . NODES), for `techo-sync--file-nodes'.")

(defun techo-sync--file-nodes (text)
  "Return the managed headings of TEXT, a Task file's: `techo-note-file-nodes'.
Listed once for a text, kept for the next call on the same text: a
write into one Task of a large file reads its file's headings at each
of its checks (slice M3c5's cost).  The list is shared: no caller
changes it.  Pure but for the memo, which a text of other characters
replaces."
  (if (and techo-sync--nodes-memo (string= text (car techo-sync--nodes-memo)))
      (cdr techo-sync--nodes-memo)
    (let ((nodes (techo-note-file-nodes text)))
      (setq techo-sync--nodes-memo (cons (copy-sequence text) nodes))
      nodes)))

(defun techo-sync--heading-of (record nodes)
  "Return RECORD's heading among NODES, a Task file's: (:node NODE), or why not.
NODES as `techo-note-file-nodes' lists them.  The heading whose ID is
RECORD's: `node-missing' when none holds it, `id-twice' when two do
\(decision J9), each with the ID as its detail.  Pure."
  (let ((found (seq-filter (lambda (node) (equal (plist-get node :id) (plist-get record :id)))
                           nodes)))
    (cond ((null found) (list :refused 'node-missing :detail (plist-get record :id)))
          ((cdr found) (list :refused 'id-twice :detail (plist-get record :id)))
          (t (list :node (car found))))))

(defun techo-sync--task-file-facts (text)
  "Return the nodes of TEXT, a Task file's: (:nodes NODES :context CONTEXT).
NODES its managed headings as `techo-note-file-nodes' lists them, each
with `:hash', its subtree's (`techo-note-node-hash'); CONTEXT how they
read (`techo-note-file-context').  Each is worked out once for a text,
for every node of it (slice M3c4's cost).  Pure."
  (list :nodes (mapcar (lambda (node)
                         (append node (list :hash (techo-note-node-hash
                                                   text (plist-get node :start)
                                                   (plist-get node :end)))))
                       (techo-sync--file-nodes text))
        :context (techo-note-file-context text)))

(defun techo-sync--file-drawer-p (text)
  "Return non-nil when TEXT, a file's, opens with a Techo drawer of its own.
A file node's, a Note's, a Project's or a Journal's, or one of a kind
that is no file's: Org's file-level property drawer holding
TECHO_KIND.  A Task file has none.  Pure."
  (not (memq (plist-get (techo-note-project text) :refused) '(not-managed drawer-invalid))))

(defun techo-sync--task-read (file)
  "Read FILE, a Task file: (:text TEXT :attributes ATTRIBUTES :facts FACTS).
FACTS as `techo-sync--task-file-facts' works them out, once; `:drawer'
too when the file has a Techo drawer of its own
\(`techo-sync--file-drawer-p').  Or (:refused file-encoding :detail
WHY), as `techo-note-read' gives it.  Reads the disk."
  (let ((read (techo-note-read file)))
    (if (plist-get read :refused) read
      (let ((text (plist-get read :text)))
        (list :text text :attributes (plist-get read :attributes)
              :facts (techo-sync--task-file-facts text)
              :drawer (techo-sync--file-drawer-p text))))))

(defun techo-sync--node-read (record &optional file)
  "Read RECORD's node: its file's text, and the hash of the node's bytes.
FILE is the file read, RECORD's own (`:file') when nil; RECORD nil is
a file not synced yet, a file node.  Return what `techo-note-read'
gives, (:text TEXT :attributes ATTRIBUTES :hash HASH): TEXT and
ATTRIBUTES the whole file's, for the node's projection and the guarded
write; HASH the node's bytes', which a file node's are the file's.  A
heading's are its subtree's, found by its ID (slice M3c4); HASH is nil
when the file holds no heading of that ID, or two.  Or
\(:refused file-encoding :detail WHY).  Signals as `techo-note-read'
does.  Reads the disk."
  (pcase-exhaustive (techo-sync--node-shape record)
    ('file (techo-note-read (or file (plist-get record :file))))
    ('heading
     (let ((read (techo-note-read (or file (plist-get record :file)))))
       (if (plist-get read :refused) read
         (plist-put read :hash (techo-sync--node-hash record (plist-get read :text))))))))

(defun techo-sync--with-closed (value text node closed)
  "Return VALUE, the Task in NODE of TEXT, with its `closed' when it is finished.
A Task DONE or WONTDO is made with the time it was finished (A5): its
`CLOSED:' time in this device's zone (`techo-note-heading-closed'); with
no `CLOSED:' line, CLOSED, the save's time, when given; with a line it
cannot take a time from, before 1970 among them, none, and Techo takes
the time the Task is made.  A TODO Task has none, a `CLOSED:' line left
from before or not.  Pure."
  (let* ((props (plist-get value :props))
         (start (plist-get node :start)) (end (plist-get node :end))
         (finished (member (alist-get 'status props) '("DONE" "WONTDO")))
         (time (and finished
                    (or (techo-note-heading-closed text start end nil)
                        (and (not (techo-note-heading-closed-line-p text start end)) closed)))))
    (if time
        (plist-put (copy-sequence value) :props (append props (list (cons 'closed time))))
      value)))

(defun techo-sync--node-project (record text &optional facts closed)
  "Return RECORD's node in TEXT, its file's text, as a value.
\(:value VALUE), or (:refused RULE :detail DETAIL), as
`techo-note-project' gives them.  A file node's text is the whole of
TEXT.  A heading's is its subtree, found by its ID
\(`techo-sync--heading-of'), read by the file's context, a finished
Task with its `closed' (`techo-sync--with-closed', CLOSED the save's
time); FACTS are TEXT's as `techo-sync--task-file-facts' gives them,
worked out when nil (slice M3c4).  A text just written is read back so
too.  Pure."
  (pcase-exhaustive (techo-sync--node-shape record)
    ('file (techo-note-project text))
    ('heading
     (let* ((facts (or facts (techo-sync--task-file-facts text)))
            (found (techo-sync--heading-of record (plist-get facts :nodes))))
       (if (plist-get found :refused) found
         (let* ((node (plist-get found :node))
                (projected (techo-note-heading-project text (plist-get node :start)
                                                       (plist-get node :end)
                                                       (plist-get facts :context))))
           (if (plist-get projected :refused) projected
             (list :value (techo-sync--with-closed (plist-get projected :value) text node
                                                   closed)))))))))

(defun techo-sync--text-hash (text)
  "Return the hash of the bytes TEXT is in a Note file: UTF-8, Unix line ends."
  (secure-hash 'sha256 (encode-coding-string text 'utf-8-unix)))

(defun techo-sync--node-hash (record text)
  "Return the hash of the bytes of RECORD's node in TEXT, its file's text.
SHA-256, in hex, of the node's text as its file holds it, UTF-8 with
Unix line ends (`techo-sync--text-hash'): a file node's text is the
whole of TEXT, so its hash is its file's.  A heading's is its
subtree's (`techo-note-node-hash'), nil when TEXT holds no heading of
its ID, or two (slice M3c4).  What an intent's `:before' and `:after',
and a record's `:hash' and `:agreed-hash', hold.  Pure."
  (pcase-exhaustive (techo-sync--node-shape record)
    ('file (techo-sync--text-hash text))
    ('heading
     (let ((node (plist-get (techo-sync--heading-of record (techo-sync--file-nodes text)) :node)))
       (and node (techo-note-node-hash text (plist-get node :start) (plist-get node :end)))))))

(defun techo-sync--node-inject (record text value &optional parent-title)
  "Write VALUE into RECORD's node in TEXT, its file's text: the file's new text.
\(:text NEW), NEW the whole file's, or (:refused RULE :detail DETAIL),
as `techo-note-inject' gives them; PARENT-TITLE describes a new
parent's link.  A file node's text is the whole of TEXT.  A heading's
is its subtree, found by its ID: VALUE goes into it alone
\(`techo-sync--heading-inject'), and the new subtree is put back over
the bytes it was made from, every other byte of TEXT kept
\(`techo-sync--heading-splice', slice M3c5).  Pure."
  (pcase-exhaustive (techo-sync--node-shape record)
    ('file (techo-note-inject text value parent-title))
    ('heading (techo-sync--heading-splice
               record text (techo-sync--heading-inject record text value parent-title)))))

(defun techo-sync--heading-inject (record text value &optional parent-title)
  "Write VALUE into RECORD's heading in TEXT, a Task file's: its new subtree.
\(:text SUBTREE :hash HASH), as `techo-note-heading-inject' gives it,
HASH the bytes' of the subtree it was made from, or why not: the
heading not found once by its ID (`techo-sync--heading-of'), or
inject's refusal.  Its keyword changes only when it does not show
VALUE's status; a status no keyword of the file shows is refused
\(`no-wontdo-keyword' and its siblings).  PARENT-TITLE as
`techo-sync--node-inject' takes it.  Pure."
  (let ((found (techo-sync--heading-of record (techo-sync--file-nodes text))))
    (if (plist-get found :refused) found
      (let ((node (plist-get found :node)))
        (techo-note-heading-inject text (plist-get node :start) (plist-get node :end)
                                   value parent-title)))))

(defun techo-sync--heading-splice (record text injected)
  "Return TEXT with RECORD's heading made INJECTED's subtree: (:text NEW).
INJECTED is `techo-sync--heading-inject''s, or its refusal, given
back.  The heading is found again by its ID in TEXT, and its subtree
replaced only while it holds the bytes INJECTED was made from
\(`techo-note-splice' with INJECTED's hash), else `changed-underneath'.
Every byte outside the subtree is TEXT's: a sibling's edit, saved or
not, and the text between Tasks.  In this build every caller splices
into the text the subtree was made from, so that check never fires:
what keeps a write made from a stale read off the person's edit is
the guarded write, which abandons it when the file is no longer the
one read (`techo-note-changed-underneath'), and the buffers, judged to
hold that text (`techo-sync--judge-buffers').  The hash stays for a
caller that splices into another text.  Pure."
  (if (plist-get injected :refused) injected
    (let ((found (techo-sync--heading-of record (techo-sync--file-nodes text))))
      (if (plist-get found :refused) found
        (let* ((node (plist-get found :node))
               (spliced (techo-note-splice text (plist-get node :start) (plist-get node :end)
                                           (plist-get injected :text)
                                           (plist-get injected :hash))))
          (if (plist-get spliced :refused) spliced
            (list :text (plist-get spliced :text))))))))

(defun techo-sync--context-moved-p (record text)
  "Return non-nil when TEXT gives RECORD's Task another context than its record's.
TEXT is its Task file's.  A Task's record keeps the context its file was
read by when it was last saved or written here (`:context', slice
M3c4): the file's TODO keywords and the drawers its settings name
\(`techo-note-file-context').  Those lines are outside the Task's
subtree, so its hash cannot show that they changed; another program
can change them (slice M3c5's review).  Nil for a file node, its
context its own bytes.  Pure."
  (and (techo-sync--heading-p record)
       (not (equal (techo-note-file-context text) (plist-get record :context)))))

(defun techo-sync--context-reads-otherwise-p (record text)
  "Return non-nil when RECORD's Task would read otherwise by TEXT's context.
TEXT is its Task file's.  Its context moved
\(`techo-sync--context-moved-p')
and its projection under the context now differs, in a field a write
sends (`techo-sync--sent-fields-equal-p'), from its projection of the
same TEXT under the context its record keeps: a log drawer read as
body, a keyword read as title (slice M3c5's second review).  A context
that moved without changing how the Task reads holds nothing, as a
save takes it (`techo-sync--context-changed').  Equal projections of
the same bytes classify the same lines as local text: a line local
under one context and not the other would show in the body of one
projection only.  A Task not projected under either, or a record that
keeps no context, reads otherwise.  Pure."
  (and (techo-sync--context-moved-p record text)
       (let* ((facts (techo-sync--task-file-facts text))
              (now (plist-get (techo-sync--node-project record text facts) :value))
              (was (and (plist-get record :context)
                        (plist-get (techo-sync--node-project
                                    record text (list :nodes (plist-get facts :nodes)
                                                      :context (plist-get record :context)))
                                   :value))))
         (not (and now was (techo-sync--sent-fields-equal-p now was))))))

(defun techo-sync--context-changes (record text)
  "Return what of RECORD's Task file's context differs in TEXT, as a list.
Of `keywords', the file's TODO keywords; `drawers', the drawers its
settings make local; `wontdo', `techo-wontdo-keywords' as read: each
that differs from the context RECORD keeps (`:context').  Pure."
  (let ((was (plist-get record :context)) (now (techo-note-file-context text)))
    (append (unless (and (equal (plist-get was :todo) (plist-get now :todo))
                         (equal (plist-get was :done) (plist-get now :done)))
              '(keywords))
            (unless (equal (plist-get was :drawers) (plist-get now :drawers)) '(drawers))
            (unless (equal (plist-get was :wontdo) (plist-get now :wontdo)) '(wontdo)))))

(defun techo-sync--with-context (record text)
  "Return RECORD with the context TEXT, its Task file's, gives it, or RECORD.
Its record keeps the context a Task was last saved or written under
\(`:context', slice M3c4); a write or a resolve that reads it the same
under the context now takes that context in its own commit (slice
M3c5's second review).  A file node keeps none.  Pure."
  (if (techo-sync--heading-p record)
      (plist-put record :context (techo-note-file-context text))
    record))

(defun techo-sync--node-write (record file buffer text read &optional before)
  "Write TEXT into FILE, RECORD's node's, by the guarded write; return the receipt.
TEXT is the whole file's new text (`techo-sync--node-inject'): the
write is always the file's whole.  BUFFER, visiting FILE, takes TEXT
first, or nil for none (`techo-note-replace-and-write'); READ is FILE
as read when TEXT was made, and another version of it just before the
rename abandons the write (`techo-note-changed-underneath'); BEFORE,
when given, is called just before the file is written.  The receipt
is (:attributes ATTRIBUTES :hash HASH), HASH the node's bytes' as
written, which a file node's are the file's.  A heading's are its
subtree's in TEXT (`techo-sync--node-hash', slice M3c5), never the
file's.  Signals as `techo-note-replace-and-write' does.  Writes the
disk."
  ;; The shape first: one this build does not sync signals before any write.
  (let* ((shape (techo-sync--node-shape record))
         (receipt (techo-note-replace-and-write buffer file text (plist-get read :attributes)
                                                before)))
    (pcase-exhaustive shape
      ('file receipt)
      ('heading (plist-put (copy-sequence receipt) :hash (techo-sync--node-hash record text))))))

(defun techo-sync--name (record)
  "Return a short name for RECORD in a message: its node's, by its file's name.
For a Note whose text is in its local trash, the name the person gave
its file, not the trash file's (`:trash', slice M2d1).  A file node is
named by its file alone; a heading by its file and its title, its
latest save's or else its server version's, \"tasks.org: Title\" (slice
M3c4), or its ID when it has no title.  With no file, its ID.  Pure."
  (let ((file (or (plist-get (plist-get record :trash) :from) (plist-get record :file)))
        (title (or (plist-get (plist-get record :save) :title)
                   (plist-get (plist-get record :base) :title))))
    (cond ((null file) (plist-get record :id))
          ((not (techo-sync--heading-p record)) (file-name-nondirectory file))
          ((member title '(nil "")) (format "%s: %s" (file-name-nondirectory file)
                                            (plist-get record :id)))
          (t (format "%s: %s" (file-name-nondirectory file) title)))))

(defun techo-sync--managed-at (text position)
  "Return the innermost managed heading of TEXT around POSITION.
As `techo-note-file-nodes' lists it, or nil.  POSITION is a buffer's
position in TEXT, the whole of its file's text: at TEXT's end it is in
the last subtree.  Pure."
  (let ((at (1- position)) (inner nil))
    (dolist (node (techo-sync--file-nodes text))
      (when (and (<= (plist-get node :start) at)
                 (or (< at (plist-get node :end))
                     (and (= at (length text)) (= at (plist-get node :end))))
                 (or (null inner) (> (plist-get node :start) (plist-get inner :start))))
        (setq inner node)))
    inner))

(defun techo-sync--task-file-p (file)
  "Return non-nil when FILE, by truename, is enrolled as a Task file.
Its shape, kept in the store's `:task-files' when it was enrolled
\(decision C3), never read from its text: a Note whose drawer is
deleted is still a Note's file.  A store from before slice M3c4 holds
none.  Reads the store."
  (and (member (file-truename file) (techo-sync-field :task-files)) t))

(defun techo-sync--node-at (file &optional position)
  "Return the record of the node at POSITION in FILE, or nil when none is synced.
For the commands that take a file.  POSITION is a position in the
current buffer, visiting FILE, nil for none.  A file node, a Note, a
Project or a Journal, is the whole of its file, so it is FILE's one
record, whatever POSITION (`techo-sync--records-of-file'), or the
record of the Note whose text left FILE for its local trash
\(`techo-sync--record-of-trashed', slice M2d1).  In a Task file it is
the Task whose heading holds POSITION, the innermost managed one
\(`techo-sync--managed-at', slice M3c4), by its ID; nil when that
heading is not synced yet; and a user error with POSITION in no
managed heading, or none given.  POSITION nil is the one the command
under way was given (`techo-sync--position').  Reads the store."
  (if (not (techo-sync--task-file-p file))
      (or (car (techo-sync--records-of-file file)) (techo-sync--record-of-trashed file))
    (let ((at (techo-sync--task-at file position)))
      (unless (plist-get at :heading)
        (user-error "Techo: %s is a Task file, and point is in none of its Tasks: put point \
in the Task's heading or under it" (file-name-nondirectory file)))
      (plist-get at :record))))

(defun techo-sync--task-at (file &optional position)
  "Return what is at POSITION in FILE, a Task file, its buffer the current one.
\(:text TEXT :heading HEADING :record RECORD): TEXT the buffer's whole
text, HEADING the innermost managed heading holding POSITION, as
`techo-note-file-nodes' lists it, or nil outside every one, and RECORD
its Task's record, nil when it has none (slice M3c4).  POSITION nil is
the one the command under way was given (`techo-sync--position').  A
user error when the current buffer does not visit FILE, or no position
is given.  Reads the store."
  (let* ((position (or position techo-sync--position))
         (text (and position (buffer-file-name)
                    (equal (file-truename (buffer-file-name)) (file-truename file))
                    (save-restriction (widen)
                                      (buffer-substring-no-properties (point-min) (point-max)))))
         (heading (and text (techo-sync--managed-at text position))))
    (unless text
      (user-error "Techo: %s is a Task file, and point is in none of its Tasks: put point \
in the Task's heading or under it" (file-name-nondirectory file)))
    (list :text text :heading heading
          :record (and heading
                       (seq-find (lambda (record)
                                   (equal (plist-get record :id) (plist-get heading :id)))
                                 (techo-sync--records-of-file file))))))

(defun techo-sync--managed-headings (text)
  "Return the managed headings of TEXT, a Task file's: `techo-note-file-nodes'.
Pure."
  (techo-sync--file-nodes text))

(defun techo-sync--new-uuid ()
  "Return a new version 7 ID for a node, made now."
  (techo-sync-uuid (truncate (* 1000 (float-time)))))

(defun techo-sync--file-enrol-text (text kind)
  "Return TEXT, a file's with no drawer, with one for a new node of KIND.
As `techo-note-enrol-text' makes it, with a new version 7 ID; or its
refusal.  Pure but for the ID."
  (techo-note-enrol-text text (techo-sync--new-uuid) kind))

(defun techo-sync--heading-enrol-text (text start)
  "Return TEXT, a Task file's, with the heading at START enrolled as a Task.
\(:text NEW :id ID), as `techo-note-heading-enrol-text' gives it, a new
version 7 ID offered; or its refusal.  Pure but for the ID."
  (techo-note-heading-enrol-text text start (techo-sync--new-uuid)))

(defun techo-sync--forget-heading-text (record text)
  "Return TEXT, RECORD's Task file's, with RECORD's heading no longer managed.
\(:text NEW), its TECHO_KIND line gone and its ID kept
\(`techo-note-heading-forget-text', decision C3); or why not, the
heading not found once by its ID among them.  Pure."
  (let ((found (techo-sync--heading-of record (techo-sync--file-nodes text))))
    (if (plist-get found :refused) found
      (techo-note-heading-forget-text text (plist-get (plist-get found :node) :start)))))

(defun techo-sync--wontdo-shown-p (text)
  "Return non-nil when TEXT, a Task file's, has a done keyword for WONTDO.
One of `techo-wontdo-keywords' among its done keywords
\(`techo-note-file-context').  Pure."
  (let ((context (techo-note-file-context text)))
    (seq-some (lambda (keyword) (member keyword (plist-get context :done)))
              (plist-get context :wontdo))))

(defun techo-sync--wontdo-text (text keyword)
  "Return TEXT, a Task file's, with KEYWORD one of its done keywords, or why not.
As `techo-note-wontdo-text' gives it (F9, decision C7).  Pure."
  (techo-note-wontdo-text text keyword))

(defun techo-sync--new-file-text (id kind)
  "Return the text of a new file node ID of KIND, its drawer alone.
As enrolment writes one (`techo-note-enrol-text').  Pure."
  (techo-note-enrol-text "" id kind))

(defun techo-sync--node-new-id (record text id)
  "Return TEXT, RECORD's file's, its node's ID made ID: (:text NEW), or why not.
A file node's drawer takes it (`techo-note-new-id', slice M3b1); a
heading's ID line, found by RECORD's ID, its subtree and every other
byte kept (`techo-note-heading-new-id'): a Task's create can meet the
review `identity' too, its 412 not stopped (slice M3c4's review).
Pure."
  (pcase-exhaustive (techo-sync--node-shape record)
    ('file (techo-note-new-id text id))
    ('heading
     (let ((found (techo-sync--heading-of record (techo-sync--file-nodes text))))
       (if (plist-get found :refused) found
         (techo-note-heading-new-id text (plist-get (plist-get found :node) :start) id))))))

(defun techo-sync--local-text-p (text)
  "Return non-nil when there is local-only text in TEXT, a file node's.
As `techo-note-local-text-p' reads it (slice M3c1).  Pure."
  (techo-note-local-text-p text))

(defun techo-sync--node-local-text-p (record text)
  "Return non-nil when there is local text in RECORD's node in TEXT, its file's.
A file node's is the whole of TEXT (`techo-sync--local-text-p'); a
heading's, its own subtree, found by its ID
\(`techo-note-heading-local-text-p', slice M3c5): a sibling's clock is
no Task's but its own.  Nil for a heading not found once.  Pure."
  (pcase-exhaustive (techo-sync--node-shape record)
    ('file (techo-sync--local-text-p text))
    ('heading
     (let ((node (plist-get (techo-sync--heading-of record (techo-sync--file-nodes text)) :node)))
       (and node (techo-note-heading-local-text-p text (plist-get node :start)
                                                  (plist-get node :end)))))))

(defun techo-sync--node-create (record file text)
  "Make FILE, a new file, of TEXT, RECORD's node restored: the receipt.
As `techo-note-create' makes it, never over a file at FILE.  A heading
is restored by a later build (decision C5): a restore of one is
refused first, so it signals.  Writes the disk."
  (pcase-exhaustive (techo-sync--node-shape record)
    ('file (techo-note-create file text))
    ('heading (error "Techo: a Task heading is restored in a later slice"))))

(defun techo-sync--file-holds-p (file id tasks)
  "Return non-nil when node ID is in FILE, read now.
TASKS non-nil: FILE is a Task file, which holds it when a managed
heading of it has the ID (`techo-note-file-nodes'), once or more.  Else
a file node's file, which holds it when its projection's ID is ID.
Reads the disk."
  (let ((text (or (plist-get (techo-note-read file) :text) "")))
    (if tasks
        (and (seq-find (lambda (node) (equal (plist-get node :id) id))
                       (techo-sync--file-nodes text))
             t)
      (equal (plist-get (plist-get (techo-note-project text) :value) :id) id))))

(defun techo-sync--promote-cut (note start capture task-id)
  "Cut the TODO at START of NOTE, a Note's text, for CAPTURE, a Task file's.
As `techo-note-promote-cut' cuts it (slice M3c8a): START a character
offset in NOTE; CAPTURE nil for a file not made yet; TASK-ID the
Task's ID when the TODO holds no version 7 ID of its own.  Pure."
  (techo-note-promote-cut note start (or capture "") task-id))

(defun techo-sync--promote-intent (cut capture)
  "Return the intent of the promotion CUT into CAPTURE, its Task file's truename.
As `techo-note-promote-intent' makes it.  Pure."
  (techo-note-promote-intent cut capture))

(defun techo-sync--promote-decide (intent note capture)
  "Return what the promotion INTENT does next, NOTE and CAPTURE its files' texts.
Each nil for a file that is missing.  As `techo-note-promote-recover'
decides it (slice M3c8a): `write-target', `write-source',
`finalise', `retire' or `review'.  Pure."
  (techo-note-promote-recover intent note capture))

(defun techo-sync--promote-found (intent note capture)
  "Return where the promotion INTENT's text stands in NOTE and CAPTURE, exactly.
Each nil for a file that is missing.  As `techo-note-promote-found'
finds it: the subtree at a heading, byte for byte, the link's line, the
Task's headings by its ID, and whether one is the Task as written.
Pure."
  (techo-note-promote-found intent note capture))

(defun techo-sync--links-to-p (text id)
  "Return non-nil when there is an `id:' link to node ID in TEXT, a Note's.
The link a promotion leaves, `[[id:ID][TITLE]]', or any other to ID
\(R1, slice M3c8b's review).  Pure."
  (and text id (string-match-p (concat "\\[\\[id:" (regexp-quote id) "\\]") text) t))

(defun techo-sync--promote-read (file)
  "Read FILE, one of a promotion's two: (:text TEXT :attributes A :hash HASH).
\(:missing t) when nothing is at its name; (:refused RULE :detail WHY)
when it cannot be read as text: `file-encoding', as `techo-note-read'
refuses one, or `unreadable', the file system's refusal its detail.
A file that is there but cannot be read is never taken for one that
is missing.  Reads the disk."
  (condition-case problem
      (if (not (techo-sync--there-p file))
          (list :missing t)
        (techo-note-read file))
    (file-error (list :refused 'unreadable :detail (error-message-string problem)))))

(defun techo-sync--keep-create (file text)
  "Make FILE, a new file, hold TEXT, never over a file: an abandon's kept text.
As `techo-note-create' makes one.  Where the file system gives no file
a second name (`techo-note-link-refused': exFAT, some network shares),
by an exclusive create instead, `write-region' with MUSTBENEW `excl',
which also never writes over a file, as UTF-8 with Unix line ends; the
caller syncs it (slice M3c8b's third review).  Signals as those do.
Writes the disk."
  (condition-case nil
      (techo-note-create file text)
    (techo-note-link-refused
     (let ((coding-system-for-write 'utf-8-unix) (write-region-inhibit-fsync nil)
           (write-region-annotate-functions nil) (write-region-post-annotation-function nil)
           (create-lockfiles nil))
       (write-region text nil file nil 'silent nil 'excl)))))

(defun techo-sync--promote-write (file read text)
  "Make FILE hold TEXT, READ being FILE as last read; return the receipt.
FILE missing when READ was made (`:missing'): made, never over a file
another program put there since (`techo-note-create').  Else written
by the guarded write, its one buffer, judged already, taking TEXT
first, and given up when the file is no longer the version READ read
\(`techo-note-replace-and-write').  Writes the disk."
  (if (plist-get read :missing)
      (techo-note-create file text)
    (techo-note-replace-and-write (car (techo-note-buffers file)) file text
                                  (plist-get read :attributes))))

(defun techo-sync--arrival-target (capture node)
  "Return CAPTURE, a Task file's text, with NODE, made elsewhere, at its end.
As `techo-note-arrival-target' makes it (slice M3c8c): NODE's value
\(`techo-sync--node-value'), its parent named by its title when that
is held here (`techo-sync--held-title'), as every write names one.
Pure but for the parent's title, read from the store."
  (techo-note-arrival-target capture (techo-sync--node-value node)
                             (techo-sync--held-title (plist-get node :parent))))

(defun techo-sync--arrival-decide (intent capture)
  "Return what the arrival INTENT does next, CAPTURE its file's text or nil.
As `techo-note-arrival-recover' decides it (slice M3c8c).  Pure."
  (techo-note-arrival-recover intent capture))

(defun techo-sync--arrival-hash (text id)
  "Return the hash of Task ID's subtree in TEXT, a Task file's, or nil.
Nil when TEXT holds no managed heading of ID, or two.  Pure."
  (techo-sync--node-hash (list :id id :shape 'heading) text))

(defvar techo-sync--ids-memo nil
  "Each enrolled file's last text whose node IDs were listed, and them.
An alist (TRUENAME HASH . IDS), HASH the text's (`techo-sync--text-hash'),
for `techo-sync--ids-in': no copy of the text is kept.")

(defun techo-sync--ids-in (file)
  "Return the node IDs in FILE, an enrolled file read now, and how.
\(:ids ((ID . MANAGED) ...)): each ID on a property line `ID' or
`TECHO_ID', in any case, down-cased, a CR ending its line aside,
MANAGED non-nil when a managed heading has it (`techo-note-file-nodes'),
a Task not saved yet or twice; else a line Techo does not sync, a Task
forgotten here keeps (slice M3c8c).  Nil for a file not there, which
holds none.  (:unreadable WHY) for one there that cannot be read as
text, refused (CR LF line ends, a coding, a byte order mark) or with
no read permission, or any error reading it: it may hold any ID, and
is never taken for one holding none (slice M3c8c's review).  The list
is kept for the text it was read from, by that text's hash, as
`techo-sync--file-nodes' keeps its headings: a text of other bytes
lists them again.  Reads the disk."
  (condition-case problem
      (let* ((truename (file-truename file))
             (read (techo-sync--promote-read truename))
             (text (plist-get read :text))
             (hash (and text (techo-sync--text-hash text)))
             (memo (assoc truename techo-sync--ids-memo)))
        (cond ((plist-get read :missing) nil)
              ((null text)
               (list :unreadable (format "%s" (or (plist-get read :detail)
                                                  (plist-get read :refused)))))
              ((and memo (equal hash (cadr memo))) (list :ids (cddr memo)))
              (t (let ((managed (delq nil (mapcar (lambda (node) (plist-get node :id))
                                                  (techo-sync--file-nodes text))))
                       (ids nil) (start 0) (case-fold-search t))
                   (while (string-match
                           "^[ \t]*:\\(?:TECHO_\\)?ID:[ \t]+\\([^ \t\r\n]+\\)[ \t\r]*$"
                           text start)
                     (cl-pushnew (downcase (string-remove-suffix "\r" (match-string 1 text))) ids
                                 :test #'equal)
                     (setq start (match-end 0)))
                   (setq ids (mapcar (lambda (id)
                                       (cons id (and (member id (mapcar #'downcase managed)) t)))
                                     (nreverse ids)))
                   (setf (alist-get truename techo-sync--ids-memo nil nil #'equal)
                         (cons hash ids))
                   (list :ids ids)))))
    (error (list :unreadable (error-message-string problem)))))

(defun techo-sync--same-text-p (file read)
  "Return non-nil when FILE, read again now, has the text READ read from it.
Byte for byte, by the hashes of the two texts (`techo-sync--text-hash'):
a write that failed left it as it was.  Nil when it cannot be read as
text now, or READ holds none.  Reads the disk."
  (let ((now (plist-get (techo-sync--promote-read file) :text)))
    (and now (plist-get read :text)
         (equal (techo-sync--text-hash now) (techo-sync--text-hash (plist-get read :text))))))

;;;; Saves, enrolment, resume

(defun techo-sync--enrolled-p (truename)
  "Return non-nil when the file of TRUENAME is enrolled."
  (member truename (techo-sync-field :enrolled)))

(defconst techo-sync-file-kinds '("note" "project" "journal")
  "The kinds a file of its own may hold: a Task and a Contact are headings.")

(defconst techo-sync--task-file-kind "tasks"
  "What `techo-sync-enrol' calls a Task file among the kinds it offers.
A file with no drawer, each heading enrolled in it a Task (decision C3).")

(defun techo-sync--drawerless-p ()
  "Return non-nil when the current buffer's whole text has no Techo drawer yet.
Widened: a buffer narrowed to a later heading still opens with the
drawer its file has.  A question of a file's own drawer, so of a file
node's (slice M3c4)."
  (save-restriction
    (widen)
    (eq (plist-get (techo-sync--node-project
                    nil (buffer-substring-no-properties (point-min) (point-max)))
                   :refused)
        'not-managed)))

(defun techo-sync--enrolled-here-p ()
  "Return non-nil when the current buffer's file is enrolled: a file or Tasks.
For the questions `techo-sync-enrol' asks: an enrolled file keeps its
shape, so a Note whose drawer is deleted is never offered as a Task
file.  Nil when no store opens."
  (and (buffer-file-name)
       (ignore-errors (techo-sync--enrolled-p (file-truename (buffer-file-name))))))

(defun techo-sync--read-kind ()
  "Ask the kind to enrol the current buffer's file as; return it.
One of `techo-sync-file-kinds', a Note by default, or \"tasks\", a Task
file (decision C3)."
  (completing-read (format "Enrol %s as (note, project, journal or tasks): "
                           (file-name-nondirectory (buffer-file-name)))
                   (append techo-sync-file-kinds (list techo-sync--task-file-kind))
                   nil t nil nil "note"))

;;;###autoload
(defun techo-sync-enrol (&optional kind position)
  "Make the current buffer's file a Note to sync, sending it now or at its save.
A file with no Techo drawer gets one, with a new version 7 ID, after
its comment lines, saying KIND: \"note\", the default, \"project\" or
\"journal\".  With a prefix argument, the kind is asked for such a
file (slice M3b2, the owner's decision O8).  A file whose drawer is
there already keeps it, its kind as it says, and nothing is asked.  A
file this slice cannot sync is refused, and the buffer is left as it
was: a Task or a Contact is a heading, never a file.  So it is when no
store opens: then return why (`techo-sync--command').  The whole file
is judged and enrolled, whatever part of it the buffer is narrowed to,
and the narrowing stays as it was.  A file whose drawer is there
already, in a buffer with no unsaved edits, is sent at once: its
create is queued from the file on disk (the owner's decision O1);
any other is sent at its next save.

KIND \"tasks\" enrols the file as a Task file, and writes no drawer
\(slice M3c4, decision C3): each heading enrolled in it is a Task.  In
a Task file, the heading holding POSITION, point when interactive, is
enrolled as a Task (`techo-sync--enrol-heading').  In a file with no
drawer, not enrolled, with no KIND and POSITION in a heading, the
person is asked once whether to enrol the file as a Task file with
that heading as a Task; no enrols it as a Note."
  (interactive (list (and current-prefix-arg (buffer-file-name) (techo-sync--drawerless-p)
                          (not (techo-sync--enrolled-here-p))
                          (techo-sync--read-kind))
                     (point)))
  (techo-sync--command
   (lambda () (save-restriction (widen) (techo-sync--enrol-at kind position)))))

(defun techo-sync--heading-line-at (position)
  "Return the start of the heading line holding POSITION or above it, or nil.
In the current buffer, widened: a line of stars and a blank, as Org's
outline reads one."
  (and position
       (save-excursion
         (goto-char position)
         (end-of-line)
         (and (re-search-backward "^\\*+ " nil t) (point)))))

(defun techo-sync--enrol-at (kind position)
  "Enrol the current buffer's file by KIND, or its heading holding POSITION.
The buffer is widened.  A Task file (`techo-sync--task-file-p'): its
heading at POSITION (`techo-sync--enrol-heading').  KIND \"tasks\": the
file as a Task file (`techo-sync--enrol-tasks').  No KIND, the file
not enrolled and with no drawer, POSITION in a heading: asked once
whether to make it a Task file with that heading a Task; else, and
for every other file, as a file node (`techo-sync--enrol')."
  (let* ((file (or (buffer-file-name) (user-error "Techo: this buffer visits no file")))
         (heading (techo-sync--heading-line-at position)))
    (cond ((techo-sync--task-file-p file)
           (when kind
             (user-error "Techo: %s is a Task file already: enrol a heading in it with M-x \
techo-sync-enrol, point in the heading" (file-name-nondirectory file)))
           (techo-sync--enrol-heading heading))
          ((equal kind techo-sync--task-file-kind) (techo-sync--enrol-tasks))
          ((and (null kind) heading (not (techo-sync--enrolled-p (file-truename file)))
                (techo-sync--drawerless-p)
                (y-or-n-p (format "Enrol %s as a Task file, this heading a Task in it (no: a \
Note)? " (file-name-nondirectory file))))
           ;; The heading's start, kept by a marker through F9's line.
           (let ((at (copy-marker heading t)))
             (unwind-protect
                 (progn (techo-sync--enrol-tasks t)
                        (techo-sync--enrol-heading (marker-position at)))
               (set-marker at nil))))
          (t (techo-sync--enrol kind)))))

(defun techo-sync--change-buffer (old new)
  "Make the current buffer's whole text, OLD when it was read, NEW.
Changed only where the two differ: what comes before the first
difference and after the last stays, with its markers, a person's own
edit, as enrolment's drawer is.  Done widened, whatever the person's
narrowing, which stays, as point does (`save-restriction',
`save-excursion'); offsets are counted on the whole text.  A buffer
whose whole text is not OLD now, or whose part to replace does not
hold OLD's bytes there, is not changed: a user error says so (slice
M3c4's second review)."
  (save-restriction
    (widen)
    (let* ((start (or (cl-mismatch old new) (length old)))
           (tail (let ((same 0) (o (length old)) (n (length new)))
                   (while (and (< same (- o start)) (< same (- n start))
                               (eq (aref old (- o same 1)) (aref new (- n same 1))))
                     (setq same (1+ same)))
                   same))
           (from (+ (point-min) start))
           (to (+ (point-min) (- (length old) tail))))
      (unless (and (equal (buffer-substring-no-properties (point-min) (point-max)) old)
                   (equal (buffer-substring-no-properties from to)
                          (substring old start (- (length old) tail))))
        (user-error "Techo: %s changed since Techo read it: nothing in it was changed; do it \
again" (buffer-name)))
      (save-excursion
        (goto-char from)
        (delete-region from to)
        (insert (substring new start (- (length new) tail)))))))

(defun techo-sync--wontdo-words (file keyword)
  "Return the question of F9 for FILE, which has no done KEYWORD (decision C7)."
  (format "%s has no keyword for a Task marked won't-do on another device.  Add %s to its \
#+TODO line? " (file-name-nondirectory file) keyword))

(defun techo-sync--enrol-tasks (&optional quiet answer)
  "Enrol the current buffer's file, widened, as a Task file, with no drawer.
Decision C3: its shape, a Task file, is kept in the store
\(`:task-files'), as its enrolment (`:enrolled').  A file with a drawer
of its own, or enrolled already, is refused, and the buffer is left as
it was; so is a Note's local trash.  With no done keyword that shows
won't-do (`techo-wontdo-keywords'), the person is asked first whether
to add one to its #+TODO line (F9, decision C7): yes writes it into the
buffer, as the person's own edit; no enrols it anyway.  A buffer with
no unsaved edits is taken as a save at once, so a heading whose drawer
is whole already goes now (A2); any other at the file's save.  QUIET
non-nil says nothing of the file, for a heading enrolled next, and
takes no save.  ANSWER, `yes' or `no', is F9's answer asked already,
by a promotion into the file (`techo-promote', slice M3c8b)."
  (let* ((file (buffer-file-name))
         (truename (file-truename file))
         (text (buffer-substring-no-properties (point-min) (point-max)))
         (trash (techo-sync--trash-claimer truename))
         (keyword (car (default-value 'techo-wontdo-keywords))))
    (cond (trash
           (user-error "Techo: %s holds the text of %s, trashed or purged on the server: it \
is not enrolled, so nothing is ever sent from it" (file-name-nondirectory file)
                       (techo-sync--name trash)))
          ((techo-sync--enrolled-p truename)
           (user-error "Techo: %s is enrolled already, as a Note's file: it stays one"
                       (file-name-nondirectory file)))
          ((not (techo-sync--drawerless-p))
           (user-error "Techo: %s has a Techo drawer of its own: a Task file has none; it \
was not enrolled" (file-name-nondirectory file))))
    ;; F9's question, once the file can be enrolled (decision C7).
    (let ((new (and keyword (not (techo-sync--wontdo-shown-p text))
                    (if answer (eq answer 'yes) (y-or-n-p (techo-sync--wontdo-words file keyword)))
                    (techo-sync--wontdo-text text keyword))))
      (when (plist-get new :refused)
        (user-error "Techo: %s's #+TODO line cannot take %s: %s; it was not enrolled"
                    (file-name-nondirectory file) keyword (plist-get new :refused)))
      (when new (barf-if-buffer-read-only))
      (techo-sync--event
       (lambda ()
         ;; F9's line first, checked: refused, nothing is enrolled.  A
         ;; commit failing after it leaves the person's #+TODO line and
         ;; no Task file: nothing of it is synced.
         (when new (techo-sync--change-buffer text (plist-get new :text)))
         (techo-store-set-field techo-sync--store :enrolled
                                (cons truename (techo-sync-field :enrolled)))
         (techo-store-set-field techo-sync--store :task-files
                                (cons truename (techo-sync-field :task-files)))))
      (add-hook 'after-save-hook #'techo-sync--after-save)
      (unless quiet
        (techo-sync--log 'user "%s is enrolled as a Task file: M-x techo-sync-enrol on a heading \
in it makes the heading a Task; %s" (file-name-nondirectory file)
                         ;; Tasks made on other devices (decision C5, slice M3c8c).
                         (techo-sync--arrivals-enrol-words truename)))
      (unless (or quiet (buffer-modified-p))
        ;; A heading whose drawer is whole already goes now (A2).
        (techo-sync-saved file)))))

(defun techo-sync--enrol-heading (start)
  "Enrol the heading at START, in the current buffer's Task file, as a Task.
The buffer is widened.  Its drawer goes in after its heading line, or
its planning line, with a new version 7 ID, or the one it holds
\(`techo-note-heading-enrol-text'), and it is sent at the file's next
save (A2).  A heading managed already, its drawer whole, goes at the
file's save as it is: now, as a file whose drawer is whole does, when
the buffer has no unsaved edits and it is not synced yet (A2, O1).
Refused, the buffer left as it was: START nil, point in no heading;
one inside a managed heading or holding one; an Org ID that is not
version 7 (A1); one that could not sync as it is."
  (let* ((file (buffer-file-name))
         (text (buffer-substring-no-properties (point-min) (point-max)))
         (enrolled (and start (techo-sync--heading-enrol-text text (1- start)))))
    (cond ((null start)
           (user-error "Techo: point is in no heading of %s: put it in the heading to enrol"
                       (file-name-nondirectory file)))
          ((and (equal (plist-get enrolled :detail) 'managed) (not (buffer-modified-p))
                (not (techo-sync--node-at file start)))
           (techo-sync--log 'user "This heading is a Task already, and goes to the server now")
           (techo-sync-saved file))
          ((equal (plist-get enrolled :detail) 'managed)
           (user-error "Techo: this heading is a Task already: it is sent at the file's save"))
          ((plist-get enrolled :refused)
           (user-error "Techo: this heading cannot be a Task this build syncs: %s %s"
                       (plist-get enrolled :refused) (or (plist-get enrolled :detail) "")))
          (t
           (barf-if-buffer-read-only)
           ;; Under the lock, before the buffer changes.
           (techo-sync--check-lock)
           (techo-sync--change-buffer text (plist-get enrolled :text))
           (techo-sync--log 'user "%s is enrolled as a Task: save it to send it"
                            (techo-sync--name
                             (list :shape 'heading :file (file-truename file)
                                   :id (plist-get enrolled :id)
                                   :save (plist-get (techo-sync--node-project
                                                     (list :shape 'heading
                                                           :id (plist-get enrolled :id))
                                                     (plist-get enrolled :text))
                                                    :value))))))))

(defun techo-sync--enrol (&optional kind)
  "Enrol the current buffer's file, a drawer for KIND going in if it has none.
See `techo-sync-enrol', which widens the buffer first: the text read
and the drawer put in are the whole file's.  A buffer with no unsaved
edits once enrolled, its drawer there already, has its file on disk
taken as a save at once, so its create is queued now (the owner's
decision O1, slice M3b3): a child named under it is judged against its
record.  A buffer the drawer went into, or with other unsaved edits,
queues its create at its save.  The store is asked first,
in an event: when none opens, or the lock is lost, the buffer is left
as it was.  A Note's local trash is refused
\(`techo-sync--trash-claimer', slice M2d2): a save there would send to
a trashed node."
  (let* ((file (or (buffer-file-name)
                   (user-error "Techo: this buffer visits no file")))
         (trash (techo-sync--trash-claimer (file-truename file)))
         (text (buffer-substring-no-properties (point-min) (point-max)))
         ;; A file node's: a Task file is enrolled by `techo-sync--enrol-at'.
         (new (if (eq (plist-get (techo-sync--node-project nil text) :refused) 'not-managed)
                  (techo-sync--file-enrol-text text kind)
                text))
         (projected (if (stringp new) (techo-sync--node-project nil new) new)))
    (when trash
      (user-error "Techo: %s holds the text of %s, trashed or purged on the server: it \
is not enrolled, so nothing is ever sent from it"
                  (file-name-nondirectory file) (techo-sync--name trash)))
    (when (plist-get projected :refused)
      (user-error "Techo: this file is not a Note this slice can sync: %s %s"
                  (plist-get projected :refused)
                  (or (plist-get projected :detail) "")))
    ;; A drawer that cannot go in: nothing is enrolled.
    (unless (equal new text) (barf-if-buffer-read-only))
    ;; In an event, so under the lock, and before the buffer changes: a
    ;; lock lost leaves the buffer as it was.
    (techo-sync--event
     (lambda ()
       (unless (techo-sync--enrolled-p (file-truename file))
         (techo-store-set-field techo-sync--store :enrolled
                                (cons (file-truename file)
                                      (techo-sync-field :enrolled))))))
    (unless (equal new text)
      (let ((at (or (cl-mismatch text new) (length text))))
        (save-excursion
          (goto-char (1+ at))
          (insert (substring new at (+ at (- (length new) (length text))))))))
    (add-hook 'after-save-hook #'techo-sync--after-save)
    (if (or (buffer-modified-p)
            ;; A file node's one record: never a Task file's here.
            (techo-sync--record-of-file file))
        (techo-sync--log 'user "%s is enrolled as a %s: save it to send it"
                         (file-name-nondirectory file)
                         (plist-get (plist-get projected :value) :kind))
      ;; The file on disk is the buffer's text, its drawer in it: its
      ;; create is queued now (the owner's decision O1, slice M3b3).
      (techo-sync--log 'user "%s is enrolled as a %s, and goes to the server now"
                       (file-name-nondirectory file)
                       (plist-get (plist-get projected :value) :kind))
      (techo-sync-saved file))))

(defun techo-sync--after-save ()
  "Take the save of the current buffer when its file is enrolled.
For `after-save-hook'.  With no store open it does nothing, and makes
no SQLite call.  A cheap check first: a remote buffer is never looked
at, and the buffer's own truename is compared with no file system
call.  No signal leaves it (`techo-sync--take-save')."
  (when (and buffer-file-name buffer-file-truename
             (not (file-remote-p buffer-file-name))
             techo-sync--store)
    (techo-sync--take-save buffer-file-name (expand-file-name buffer-file-truename))))

(defun techo-sync--take-save (file &optional truename)
  "Take the save of FILE, whose truename is TRUENAME, when it is enrolled.
Return non-nil once it is taken, or found not enrolled.  Identity.md's
`save-never-fails': FILE is pending, in memory, before the store is
asked anything; the save is taken with `inhibit-quit', and no signal,
not even a quit, leaves here.  A save the store cannot take, busy
past its wait, stays pending, for a timer to try again
\(`techo-sync--retry-pending'), and the log says why.  TRUENAME nil
is FILE's own."
  (cl-pushnew file techo-sync--pending :test #'equal)
  (let ((inhibit-quit t) (taken nil))
    (condition-case problem
        (progn
          (when (techo-sync--enrolled-p (or truename (file-truename file)))
            (techo-sync-saved file))
          (setq techo-sync--pending (delete file techo-sync--pending)
                taken t))
      (t (techo-sync--log 'step "%s is pending: %s" (file-name-nondirectory file)
                          (error-message-string problem))))
    ;; A C-g pressed meanwhile is absorbed.
    (setq quit-flag nil)
    (unless taken (techo-sync--retry-later))
    taken))

(defun techo-sync--retry-later ()
  "Have a timer try what is pending again, unless one will already."
  (when (and techo-sync--store techo-sync--pending (not techo-sync--pending-timer))
    (setq techo-sync--pending-timer
          (run-at-time techo-sync-pending-retry nil #'techo-sync--retry-pending))))

(defun techo-sync--retry-pending ()
  "Take each pending save again; those that fail again stay pending.
For a timer.  A file that is gone is pending no more.  It stops once
the store is closed, by a lost lock among others: it never opens one,
nor takes a lock."
  (setq techo-sync--pending-timer nil)
  (cl-loop for file in (reverse techo-sync--pending)
           while techo-sync--store
           do (if (file-exists-p file)
                  (techo-sync--take-save file)
                (setq techo-sync--pending (delete file techo-sync--pending)))))

(defun techo-sync--record-of-file (file)
  "Return the record of the Note in FILE, by truename, or nil.
The first in the store's order: a file node's file has one record.  A
Task file (slice M3c4) has one for each Task: see
`techo-sync--records-of-file'."
  (let ((truename (file-truename file)))
    (cl-loop for id in (techo-store-ids techo-sync--store)
             for record = (techo-sync-record id)
             when (equal (plist-get record :file) truename) return record)))

(defun techo-sync--records-of-file (file)
  "Return every record whose file is FILE, by truename, in the store's order.
A file node's file has one, or none; a Task file (slice M3c4) one for
each Task enrolled in it.  Reads the store."
  (let ((truename (file-truename file)))
    (cl-loop for id in (techo-store-ids techo-sync--store)
             for record = (techo-sync-record id)
             when (equal (plist-get record :file) truename) collect record)))

(defun techo-sync--holds-id-p (file id)
  "Return non-nil when FILE exists, node ID in it: its Note's, or a Task's.
By the shape the store keeps for FILE: a Task file holds it when a
managed heading of it has the ID, once or more (slice M3c4); a file
node's file when its projection's ID is ID (`techo-sync--file-holds-p')."
  (and (file-exists-p file)
       (techo-sync--file-holds-p file id (techo-sync--task-file-p file))))

(defun techo-sync--conflict-settled (record)
  "Clear RECORD's ID conflict when the other file no longer has its ID.
Return the record as it is now.  Outside an event, the scope's lock is
checked first (`techo-sync--check-lock'); inside one, the event's
check holds."
  (let ((other (plist-get record :conflict)))
    (if (and other (not (techo-sync--holds-id-p other (plist-get record :id))))
        (let ((cleared (plist-put (copy-sequence record) :conflict nil)))
          (unless techo-sync--in-event (techo-sync--check-lock))
          (techo-store-put-record techo-sync--store (plist-get record :id)
                                  cleared)
          (techo-sync--log 'user "%s: %s no longer holds its ID; syncing again"
                           (techo-sync--name record)
                           (file-name-nondirectory other))
          cleared)
      record)))

(defun techo-sync-saved (file)
  "Take a save of FILE, an enrolled Note: capture it, or feed what changed.
One event, with what it sends (`techo-sync--saved-1')."
  (techo-sync--event (lambda () (techo-sync--saved-1 file))))

(defun techo-sync--kind-of (record)
  "Return the kind of RECORD's node: the server's, else its latest save's; or nil.
Every save taken is of one kind (`techo-sync--kind-edited'), the one
its create sends.  Pure."
  (or (plist-get (plist-get record :base) :kind)
      (plist-get (plist-get record :save) :kind)))

(defun techo-sync--kind-clash (record value)
  "Return why VALUE, RECORD's file projected, is not of its node's kind; or nil.
`identity-changed' (body-contract.md, \"Identity\"): a node's kind is
set when it is made and never changes (the guide, \"Nodes\").  The
words name both kinds, for the person to put the file's back.  Pure."
  (let ((kind (techo-sync--kind-of record)))
    (and kind value (not (equal kind (plist-get value :kind)))
         (format "its TECHO_KIND says %s, but its node is a %s, and a node's kind never \
changes (identity-changed)" (plist-get value :kind) kind))))

(defun techo-sync--kind-edited (record value)
  "Return why the save VALUE of RECORD's file is refused for its kind; or nil.
Its kind is not its node's (`techo-sync--kind-clash'): it is refused as
a save whose ID changed is, the Note stopped, the save not taken and
nothing sent (slice M3b2).  The way on: the kind put back, then a
resume.  A kind changed before the first save is the person's to
choose.  Pure."
  (let ((clash (techo-sync--kind-clash record value)))
    (and clash
         (format "%s: nothing was sent; put the kind back to %s, then M-x techo-sync-resume"
                 clash (techo-sync--kind-of record)))))

(defun techo-sync--given-up-parent (record value)
  "Return (PARENT) for RECORD's create given up under another parent than VALUE's.
A create refused, its ID given up, may still land (the guide, \"Giving
a request up\"): under the parent it was sent with, PARENT, nil for the
top level.  Nil when none is held, or each was sent under VALUE's
parent.  Pure."
  (let ((other (cl-find-if (lambda (g) (not (equal (plist-get g :parent)
                                                    (plist-get value :parent))))
                           (and (eq (plist-get record :machine) 'create)
                                (plist-get record :given-up)))))
    (and other (list (plist-get other :parent)))))

(defun techo-sync--parent-words (id)
  "Return where a parent ID puts a node, in words: under it, or at the top level."
  (if id (concat "under " (techo-sync--parent-name id)) "at the top level"))

(defun techo-sync--newer-parent (record &optional node)
  "Return (PARENT), the parent RECORD's node is under on the server now; or nil.
The newest known past RECORD's base: NODE's, a version about to be
written, when given; else the server's version a review was decided
on (`techo-sync-review-of'); else the head read after a 412 (`:head');
else the parent the feed last showed (`:behind''s `:parent').  Nil
when none is known.  PARENT nil is the top level (slice M3b3b).  Pure."
  (let ((reviewed (plist-get (techo-sync-review-of record) :node))
        (head (plist-get record :head))
        (behind (plist-get record :behind)))
    (cond (node (list (plist-get node :parent)))
          (reviewed (list (plist-get reviewed :parent)))
          ((consp head) (list (plist-get head :parent)))
          ((plist-member behind :parent) (list (plist-get behind :parent))))))

(defun techo-sync--parent-moved (record value &optional node)
  "Return why the save VALUE of RECORD's file is not taken, for its parent; or nil.
Its TECHO_PARENT names another parent than the one its create was
frozen with, sent or about to be, and not yet answered: the node may
be made under that parent, and a move goes only on a node the server
holds (slice M3b4a): the save is taken once the create is answered.
A node the server holds takes any parent: a move
\(`techo-sync--move-wanted').  So does one that names another parent than a
create of it given up, which may still land under the parent it was
sent with (`techo-sync--given-up-parent'): its parent cannot change
till Techo knows whether it landed.  Taken, the file and the server
would differ with no step to bring them together, and a write of the
server's version would put the old parent back over the person's
line.  A create neither frozen nor given up takes any parent, judged at
the command (`techo-sync--parent-held').  A save naming the parent
the server holds the node under now, as far as this client knows it
\(`techo-sync--newer-parent', NODE, a version about to be written, the
newest), is taken too (slice M3b3b): the server's version a review was
decided on, keeping the file then needing that parent
\(`techo-sync--keep-parent-problem'); the head read after a 412, which
a merge then takes; or the parent the feed showed, which its next
write takes.  The words name both parents, the node's as the server
holds it when that is known.  Pure but for the parents' names, read
from the store."
  (let* ((made (and (null (plist-get record :base)) (plist-get record :frozen)))
         (given (and record value (not made) (null (plist-get record :base))
                     (techo-sync--given-up-parent record value)))
         (newer (and record (techo-sync--newer-parent record node)))
         (named (if (plist-get value :parent)
                    (techo-sync--parent-name (plist-get value :parent))
                  "no parent")))
    (cond ((and record value made
                (not (equal (plist-get value :parent) (plist-get made :parent)))
                (not (and newer (equal (plist-get value :parent) (car newer)))))
           (if (and newer (not (equal (car newer) (plist-get made :parent))))
               (format "its TECHO_PARENT names %s, but its node is %s on the server, and its \
create is not answered yet: nothing was sent; name that parent in it, or put the line back, \
then save" named (techo-sync--parent-words (car newer)))
             (format "its TECHO_PARENT names %s, but its node was sent to be made %s, and its \
create is not answered yet, so it cannot be moved: nothing was sent; put the line back and \
save, or save it again once its create is answered, which moves it"
                     named (techo-sync--parent-words (plist-get made :parent)))))
          (given
           (format "its TECHO_PARENT names %s, but a create of it was sent to be made %s, and \
may have landed there: its parent cannot change till Techo knows whether it did, so nothing \
was sent; put the line back, then save"
                   named (techo-sync--parent-words (car given)))))))

(defun techo-sync--saved-1 (file)
  "Take a save of FILE, an enrolled file: capture its nodes, or feed what changed.
By the shape the store keeps for it (`techo-sync--task-file-p'), never
by its text: a Task file's Tasks (`techo-sync--saved-tasks', slice
M3c4), or a file node (`techo-sync--saved-file')."
  (if (techo-sync--task-file-p file)
      (techo-sync--saved-tasks file)
    (techo-sync--saved-file file)))

(defun techo-sync--saved-file (file)
  "Take a save of FILE, an enrolled Note: capture it, or feed what changed.
A save whose kind is not its node's is refused (`techo-sync--kind-edited'),
and one whose parent is no longer its to choose is not taken
\(`techo-sync--parent-moved', slice M3b3).  A create held for its parent,
or waiting on it, is said so (`techo-sync--wait-words').  FILE is a
file node's, enrolled so (`techo-sync--saved-1'): its one record."
  (let* ((truename (file-truename file))
         ;; A file node's one record: a Task file's save is `techo-sync--saved-tasks'.
         (known (techo-sync--record-of-file file))
         (read (techo-sync--node-read known file))
         (projected (and (not (plist-get read :refused))
                         (techo-sync--node-project known (plist-get read :text))))
         (value (plist-get projected :value))
         (same-id (and value (techo-sync-record (plist-get value :id))))
         (edited (techo-sync--kind-edited (or known same-id) value))
         (reparented (and (not edited) (techo-sync--parent-moved (or known same-id) value))))
    (cond ((plist-get known :promotion)
           ;; Reserved by a promotion out of it (slice M3c8b): its
           ;; finalisation takes the file as it is then.
           (techo-sync--promotion-reserved known))
          ((null value)
           (techo-sync--log 'stop "%s was not sent: %s %s"
                            (file-name-nondirectory file)
                            (or (plist-get read :refused)
                                (plist-get projected :refused))
                            (or (plist-get read :detail)
                                (plist-get projected :detail) "")))
          ((and known (not (equal (plist-get known :id) (plist-get value :id))))
           (techo-sync--stop (plist-get known :id)
                             "the file's ID changed; it was not sent"))
          ((and same-id (not (equal (plist-get same-id :file) truename))
                (techo-sync--holds-id-p (plist-get same-id :file)
                                        (plist-get value :id)))
           ;; Decision J9: an ID in two files blocks both until the person
           ;; keeps one.  The original's record is kept as it is.
           (techo-store-put-record techo-sync--store (plist-get value :id)
                                   (plist-put same-id :conflict truename))
           (techo-sync--log 'stop "%s and %s hold the same ID; neither is \
synced until one is removed or given a new ID"
                            (techo-sync--name same-id)
                            (file-name-nondirectory file)))
          ;; Its kind edited: refused, as an ID edited is (slice M3b2).
          (edited (techo-sync--stop (plist-get (or known same-id) :id) edited))
          ;; Its parent edited once the create left: a move, M3b4's.
          (reparented (techo-sync--log 'refused "%s was not sent: %s"
                                       (file-name-nondirectory file) reparented))
          ((and same-id (not (equal (plist-get same-id :file) truename)))
           ;; The Note's file moved: its old name no longer holds the ID.
           (let ((moved (plist-put same-id :file truename)))
             (techo-store-put-record techo-sync--store (plist-get value :id) moved)
             (techo-sync--log 'user "%s moved to %s"
                              (techo-sync--name same-id)
                              (file-name-nondirectory file))
             (techo-sync--save-events (techo-sync--linked moved (plist-get read :text))
                                      value (plist-get read :hash))))
          ((null known)
           (let ((id (plist-get value :id)))
             (techo-store-put-record
              techo-sync--store id
              ;; A first save past a limit makes no create (slice M3a1).
              (techo-sync--prechecked
               (list :id id :file truename :machine 'create
                     :state (plist-get techo-machine-create :initial)
                     :hash (plist-get read :hash) :sends 0)
               value))
             (techo-sync--step id 'capture (list :value value))
             (techo-sync--say-wait id)))
          (t (setq known (techo-sync--conflict-settled known))
             (if (plist-get known :conflict)
                 (techo-sync--log 'user "%s is blocked: %s holds the same ID"
                                  (techo-sync--name known)
                                  (file-name-nondirectory
                                   (plist-get known :conflict)))
               ;; R1: its wait for a Task goes with the link to it.
               (techo-sync--save-events (techo-sync--linked known (plist-get read :text))
                                        value (plist-get read :hash)))))
    (techo-sync--pump)))

;;;; The save of a Task file (slice M3c4)

;; A Task file holds many nodes, each a managed heading, each with a
;; record of its own (`:shape' `heading').  A save of it reads the file
;; once, works out its headings and their context once
;; (`techo-sync--task-read'), and steps each Task in the one event the
;; save is: every Task's save is taken, or none is.  A Task whose
;; subtree's bytes, and the context it was read by, are as its record
;; last took them is not projected again: a sibling's save leaves it as
;; it was, agreed or not.

(defun techo-sync--saved-tasks (file)
  "Take a save of FILE, an enrolled Task file: each Task in it, in one event.
Decision C3: a Task file has no drawer of its own, and one that gains
one is refused, nothing of it sent.  Each managed heading is a Task
\(`techo-sync--saved-task'); the text around them is no node's, and
sends nothing.  The records of FILE whose heading is not in it are
worked out first: a new heading may be one of them, its ID edited in
place (`techo-sync--edited-from').  Then each such record followed its
heading to another Task file, or is missing
\(`techo-sync--task-not-here').  A Task made elsewhere, arriving, is
neither: its recovery decides it (slice M3c8c).  Then the wire."
  (let* ((truename (file-truename file))
         (name (file-name-nondirectory file))
         (read (techo-sync--task-read file)))
    (cond
     ((plist-get read :refused)
      (techo-sync--log 'stop "%s was not sent: %s %s" name (plist-get read :refused)
                       (or (plist-get read :detail) "")))
     ((plist-get read :drawer)
      (techo-sync--log 'refused "%s" (techo-sync--task-file-drawer-words name)))
     (t
      (let* ((records (make-hash-table :test #'equal))
             (seen (make-hash-table :test #'equal))
             (now (truncate (* 1000 (float-time))))
             (nodes (plist-get (plist-get read :facts) :nodes))
             (ids (delq nil (mapcar (lambda (node) (plist-get node :id)) nodes)))
             (gone nil)
             ;; The Tasks open promotions are making: none is taken (slice M3c8b).
             (reserved nil))
        (dolist (id (techo-store-ids techo-sync--store))
          (let ((record (techo-sync-record id)))
            (puthash id record records)
            (when (plist-get record :promotion)
              (push (plist-get (plist-get record :promotion) :task-id) reserved))))
        (maphash (lambda (id record)
                   (when (and (equal (plist-get record :file) truename)
                              (techo-sync--heading-p record)
                              (not (member id ids))
                              ;; Arriving, its heading perhaps not appended yet:
                              ;; its recovery decides it (slice M3c8c).
                              (not (techo-sync--arriving-p record)))
                     (push record gone)))
                 records)
        (dolist (node nodes)
          (unless (and (plist-get node :id) (gethash (plist-get node :id) seen))
            (when (plist-get node :id) (puthash (plist-get node :id) t seen))
            (if (member (plist-get node :id) reserved)
                ;; A promotion's Task: its finalisation makes its record.
                (techo-sync--log 'step "%s: the Task %s is being promoted into it; its save is \
taken once the promotion is finished" name (plist-get node :id))
              (techo-sync--saved-task truename read node
                                      (gethash (plist-get node :id) records) now gone))))
        ;; Each as it is now: an ID edited in place marked it.
        (dolist (record gone)
          (let ((now-record (techo-sync-record (plist-get record :id))))
            (when now-record (techo-sync--task-not-here truename now-record now)))))))
    (techo-sync--pump)))

(defun techo-sync--task-file-drawer-words (name)
  "Return why the Task file NAME, which has a Techo drawer of its own, is not sent."
  (format "%s is a Task file, and a Techo drawer at its top would make it a Note's: nothing \
of it was sent.  Take the drawer out, then save it" name))

(defun techo-sync--saved-task (truename read node record now &optional gone)
  "Take the save of NODE, a managed heading of the Task file TRUENAME, READ.
READ as `techo-sync--task-read' gives it; RECORD the record of NODE's
ID, in any file, or nil; NOW the save's time, in milliseconds; GONE the
records of TRUENAME whose heading is not in it.  An ID twice in the
file blocks both copies (decision J9), as does one in another file
that still holds it; a Task refiled from another Task file keeps its
record, its file changed and nothing sent for the move itself.  A Task
missing before is back, and its hold ends (`:missing').  A Task whose
bytes and context are as its record last took them is not projected
again (slice M3c4's cost), and a hold for its context ends; one whose
bytes are, its file's context not, is judged by that alone
\(`techo-sync--context-changed').  A Task whose bytes are its own write
not acknowledged yet is left to that write's recovery, its context as
it was (`techo-sync--own-bytes-pending-p'); one edited on top of such a
write, under a context it reads otherwise by, is taken from no
projection, and said so (slice M3c5's second review).  A Task made on
another device, arriving, is not taken at all: its recovery decides it
\(`techo-sync--arriving-p', slice M3c8c).  Any other is projected and
taken as a file node's save is (`techo-sync--saved-heading')."
  (let* ((id (plist-get node :id))
         (name (file-name-nondirectory truename))
         (facts (plist-get read :facts)))
    (cond
     ((null id)
      (techo-sync--log 'stop "%s was not sent: a heading of it has TECHO_KIND and no ID (no-id)"
                       name))
     ;; A Task made elsewhere, arriving: no save takes it, nor its file's
     ;; context; its recovery decides it, and the file's next save after
     ;; that takes an edit of it (slice M3c8c).
     ((and record (techo-sync--arriving-p record))
      (techo-sync--log 'step "%s: it is arriving from another device, not appended yet as far \
as Techo knows; its recovery decides it" (techo-sync--name record)))
     ((plist-get node :twice)
      ;; Decision J9, in one file: a copy yanked.  Neither is sent: the
      ;; record's steps wait (`techo-sync--may-step-p').
      (when (and record (equal (plist-get record :file) truename)
                 (not (equal (plist-get record :conflict) truename)))
        (techo-store-put-record techo-sync--store id (plist-put record :conflict truename)))
      (techo-sync--log 'stop "%s" (techo-sync--twice-words name id)))
     ((and record (not (techo-sync--heading-p record)))
      (techo-sync--log 'stop "%s was not sent: a heading of it has the ID of %s, a Note's; \
give the heading a new ID" name (techo-sync--name record)))
     ((and record (not (equal (plist-get record :file) truename))
           (techo-sync--holds-id-p (plist-get record :file) id))
      ;; Decision J9, across files: the original's record is kept.
      (unless (equal (plist-get record :conflict) truename)
        (techo-store-put-record techo-sync--store id (plist-put record :conflict truename)))
      (techo-sync--log 'stop "%s and %s hold the same ID; neither is synced until one is \
removed or given a new ID" (techo-sync--name record) name))
     (t
      (when (and record (not (equal (plist-get record :file) truename)))
        ;; Refiled: its old file no longer holds it.  Nothing is sent for it.
        (let ((was (techo-sync--name record)))
          (setq record (thread-first (copy-sequence record)
                                     (plist-put :file truename) (plist-put :conflict nil)))
          (techo-store-put-record techo-sync--store id record)
          (techo-sync--log 'user "%s moved to %s" was name)))
      (when (and record (equal (plist-get record :conflict) truename))
        ;; Its copy in this file is gone (J9).
        (setq record (plist-put (copy-sequence record) :conflict nil))
        (techo-store-put-record techo-sync--store id record)
        (techo-sync--log 'user "%s: its copy is gone; syncing again" (techo-sync--name record)))
      (when (and record (or (plist-get record :missing) (plist-get record :id-changed)))
        ;; Back in a Task file: its hold ends (slice M3c4's review).
        (setq record (thread-first (copy-sequence record)
                                   (plist-put :missing nil) (plist-put :id-changed nil)))
        (techo-store-put-record techo-sync--store id record)
        (techo-sync--log 'user "%s is back in %s; syncing again" (techo-sync--name record) name))
      (when record (setq record (techo-sync--conflict-settled record)))
      (cond ((and record (plist-get record :conflict))
             (techo-sync--log 'user "%s is blocked: %s holds the same ID"
                              (techo-sync--name record)
                              (file-name-nondirectory (plist-get record :conflict))))
            ;; Techo's own write, not acknowledged yet: its recovery decides
            ;; it, and no save takes it, nor its file's context (slice M3c5's
            ;; second review).
            ((and record (techo-sync--own-bytes-pending-p record node))
             (techo-sync--log 'step "%s: its write is not acknowledged yet; its recovery \
decides it" (techo-sync--name record)))
            ;; Edited on top of that write, under a context that write was not
            ;; made under: nothing is taken from this projection.
            ((and record (techo-sync--write-pending-p record)
                  (not (equal (plist-get record :hash) (plist-get node :hash)))
                  (techo-sync--context-held-words record (plist-get read :text)))
             (techo-sync--say-once (cons 'context (plist-get record :id)) 'refused
                                   (techo-sync--cut-write-words record (plist-get read :text))))
            ;; Its bytes and their context as last taken: nothing to do but
            ;; end a hold for a context that is back.
            ((and record (equal (plist-get record :hash) (plist-get node :hash))
                  (equal (plist-get record :context) (plist-get facts :context)))
             (when (plist-get record :held-context)
               (techo-store-put-record techo-sync--store id
                                       (plist-put (copy-sequence record) :held-context nil))
               (techo-sync--log 'user "%s reads as it did again; syncing again"
                                (techo-sync--name record))))
            ;; Its bytes as taken, its file's context not (the review's 7).
            ((and record (equal (plist-get record :hash) (plist-get node :hash)))
             (techo-sync--context-changed read record now))
            (t (techo-sync--saved-heading truename read node record now gone)))))))

(defun techo-sync--write-pending-p (record)
  "Return non-nil when RECORD has a write into its file not acknowledged.
A worker's write of the server's version, a merge or an undo
\(`:intent'), not a move to or from a local trash.  Pure."
  (let ((intent (plist-get record :intent)))
    (and intent (not (plist-get intent :move)))))

(defun techo-sync--own-bytes-pending-p (record node)
  "Return non-nil when NODE, RECORD's heading at a save, has Techo's own bytes.
The bytes of a write of RECORD's not acknowledged yet
\(`techo-sync--write-pending-p'): its intent's `:after'.  They are no
edit of the person's, whatever RECORD's `:hash', stale only because the
write waits: its recovery decides them, acknowledging them, or holding
them for the context (`techo-sync--recover-intent'), and a save takes
neither them nor its file's context (slice M3c5's second review).
Pure."
  (and (techo-sync--write-pending-p record)
       (equal (plist-get node :hash) (plist-get (plist-get record :intent) :after))))

(defun techo-sync--twice-words (name id)
  "Return what the person is told of the Task file NAME holding node ID twice."
  (format "%s holds the ID %s twice, a heading and its copy: neither is synced until one is \
removed or given a new ID" name id))

(defun techo-sync--same-task-p (a b)
  "Return non-nil when A and B are one Task's value, their IDs aside.
Title, body, tags as a set, parent, dates and status.  Pure."
  (and a b
       (equal (plist-get a :title) (plist-get b :title))
       (equal (plist-get a :body) (plist-get b :body))
       (techo-sync--same-raw (plist-get a :tags) (plist-get b :tags))
       (equal (plist-get a :parent) (plist-get b :parent))
       (equal (techo-sync--dates a) (techo-sync--dates b))
       (equal (car (techo-sync--finished a)) (car (techo-sync--finished b)))))

(defun techo-sync--context-changed (read record now)
  "Take RECORD's Task, its bytes as last taken and its file's context changed.
READ is its Task file's, as `techo-sync--task-read' gives it; NOW the
save's time.  Projected by the new context as the record's latest save,
or as it read by the old one (the record's `:context'), it just takes
the new context.  Else it reads otherwise for the context alone: no
such change is sent (slice M3c4's review).  The Task is held
\(`:held-context', `techo-sync--may-step-p'), the person told why and
the way out, till the context is back or the Task's own bytes change."
  (let* ((facts (plist-get read :facts))
         (text (plist-get read :text))
         (closed (or (alist-get 'closed (plist-get (plist-get record :save) :props)) now))
         (value (plist-get (techo-sync--node-project record text facts closed) :value))
         (same (or (techo-sync--same-task-p value (plist-get record :save))
                   (techo-sync--same-task-p
                    value (plist-get (techo-sync--node-project
                                      record text
                                      (list :nodes (plist-get facts :nodes)
                                            :context (plist-get record :context))
                                      closed)
                                     :value)))))
    (if same
        (techo-store-put-record techo-sync--store (plist-get record :id)
                                (thread-first (copy-sequence record)
                                              (plist-put :context (plist-get facts :context))
                                              (plist-put :held-context nil)))
      (techo-store-put-record techo-sync--store (plist-get record :id)
                              (plist-put (copy-sequence record) :held-context
                                         (plist-get facts :context)))
      (techo-sync--say-once (cons 'context (plist-get record :id)) 'refused
                            (techo-sync--context-words record value)))))

(defun techo-sync--context-words (record value)
  "Return why RECORD's Task, VALUE now for its file's context alone, is held.
VALUE nil: it no longer reads as a Task at all."
  (format "%s now reads otherwise, for its file's TODO keywords or drawer settings changed%s: \
nothing of it is sent.  Change that line back, or save an edit of the Task itself to send it as \
it now reads" (techo-sync--name record)
(if value
    (format " (title \"%s\", status %s)" (plist-get value :title)
            (car (techo-sync--finished value)))
  " (it no longer reads as a Task)")))

(defun techo-sync--edited-from (id value gone)
  "Return the record among GONE whose Task's ID was edited in place to ID, or nil.
GONE are the records of a Task file whose heading is not in it at its
save; ID a heading's there with no record, VALUE its projection.  One
already marked so (`:id-changed' ID); else one that went at this save,
not missing before, whose latest save is VALUE but for the ID
\(`techo-sync--same-task-p').  Each record matches one heading at most:
one matched is marked so in GONE (`techo-sync--id-edited').  Pure."
  (or (seq-find (lambda (record) (equal (plist-get record :id-changed) id)) gone)
      (seq-find (lambda (record)
                  (and (not (plist-get record :missing)) (not (plist-get record :id-changed))
                       (techo-sync--same-task-p value (plist-get record :save))))
                gone)))

(defun techo-sync--id-edited (record id gone)
  "Hold RECORD's Task, its heading's ID edited in place to ID: neither is sent.
RECORD is kept missing (`:missing') and marked (`:id-changed' ID), so
the heading of ID is not created while it stands (slice M3c4's
review).  RECORD is GONE's element: it is changed there too, so no
other heading of the same save matches it (the second review).  The
person is told once: the ID changed, and the ways out."
  (let ((held (thread-first (copy-sequence record)
                            (plist-put :missing t) (plist-put :id-changed id))))
    (techo-store-put-record techo-sync--store (plist-get record :id) held)
    (setcar (memq record gone) held))
  (techo-sync--say-once (cons 'id-changed (plist-get record :id)) 'stop
                        (techo-sync--id-edited-words record id)))

(defun techo-sync--id-edited-words (record id)
  "Return what the person is told of RECORD's Task, its ID edited in place to ID."
  (format "%s: its heading's ID was edited to %s: the ID changed; it was not sent, nor the \
heading under the new ID.  To keep the Task, put the old ID back and save; to send the heading \
as a new Task, forget the old one with M-x techo-sync-forget at the heading, then save"
          (techo-sync--name record) id))

(defun techo-sync--saved-heading (truename read node record now &optional gone)
  "Take the save of NODE, a Task in the Task file TRUENAME, READ, of RECORD.
RECORD nil is a Task not synced yet: its create is queued, as a new
Note's is, unless it is a Task of GONE whose ID was edited in place
\(`techo-sync--edited-from'), held then, neither sent.  NOW is the
save's time, a finished Task's `closed' when it has no `CLOSED:' line,
or the one its latest save took (A5).  A save whose kind or parent is
not its to change is refused as a Note's is.  A keyword whose status
is not the server's asks for a Task command, sent once the Task rests
\(`techo-sync--status-wanted', slice M3c6); held while the Task is in
the server's trash, which the person is told once.  The Task's own
bytes changed: a hold for its file's context ends, and it is taken as
it now reads."
  (let* ((id (plist-get node :id))
         (facts (plist-get read :facts))
         (probe (or record (list :id id :file truename :shape 'heading)))
         (closed (or (alist-get 'closed (plist-get (plist-get record :save) :props)) now))
         (projected (techo-sync--node-project probe (plist-get read :text) facts closed))
         (value (plist-get projected :value))
         (from (and (null record) value (techo-sync--edited-from id value gone)))
         (edited (and record (techo-sync--kind-edited record value)))
         (reparented (and record (not edited) (techo-sync--parent-moved record value))))
    (cond ((null value)
           (techo-sync--log 'stop "%s was not sent: %s %s"
                            (techo-sync--name (plist-put (copy-sequence probe) :save nil))
                            (plist-get projected :refused) (or (plist-get projected :detail) "")))
          ;; Its ID edited in place: neither is sent (the review's 4).
          (from (techo-sync--id-edited from id gone))
          (edited (techo-sync--stop id edited))
          (reparented (techo-sync--log 'refused "%s was not sent: %s"
                                       (techo-sync--name record) reparented))
          ((null record)
           (techo-store-put-record
            techo-sync--store id
            ;; A first save past a limit makes no create (slice M3a1).
            (techo-sync--prechecked
             (list :id id :file truename :shape 'heading :context (plist-get facts :context)
                   :machine 'create :state (plist-get techo-machine-create :initial)
                   :hash (plist-get node :hash) :sends 0)
             value))
           (techo-sync--step id 'capture (list :value value))
           (techo-sync--say-wait id))
          (t
           (techo-sync--save-events (thread-first (copy-sequence record)
                                                  (plist-put :context (plist-get facts :context))
                                                  (plist-put :held-context nil))
                                    value (plist-get node :hash))
           ;; A command held for the trash, or waiting for a newer version
           ;; (slice M3c6's second review), is said.
           (let* ((after (techo-sync-record id))
                  (words (or (techo-sync--status-trash-words after)
                             (techo-sync--status-waits-words after))))
             (when words (techo-sync--say-once (cons 'status id) 'refused words)))))))

(defun techo-sync--status-trash-words (record)
  "Return the words of RECORD's Task command held for the server's trash, or nil.
Its latest save asks for one (`techo-sync--status-wanted'), and the
queue holds it, its base in the server's trash (`techo-sync-held'):
nothing is sent to a node there (operations.md C).  It goes once the
feed shows the Task out of the trash (slice M3c6).  A newer version
shown already is read and written first, which the words say
\(`techo-sync--status-waits-words', slice M3c6's second review).  Pure
but for the store's reads."
  (let ((wanted (techo-sync--status-wanted record)))
    (and wanted (memq (techo-sync-held record) '(held untrashed))
         ;; A newer version shown: it is read and written first (slice M3c6's
         ;; second review).
         (or (techo-sync--status-waits-words record)
             (format "%s is in the server's trash: its status here, %s, is kept in its keyword, \
and its %s goes once the Task is out of the trash" (techo-sync--name record)
                     (or (car (techo-sync--finished (plist-get record :save))) "TODO")
                     (car wanted))))))

(defun techo-sync--task-not-here (truename record now)
  "Take RECORD's Task, no longer in its Task file TRUENAME, at that file's save.
Refiled into another Task file already saved with it, which kept its
record blocked for the ID twice (`:conflict'): the record follows it
there, its file changed, and its save there is taken at once, from
that file as it is (`techo-sync--saved-task', NOW the save's time):
an edit made on the way is sent (slice M3c4's review).  Else it is
missing here, listed by `techo-missing' as deleted, and held: nothing
of it is dispatched while its heading is not back in a Task file
\(`:missing', `techo-sync--may-step-p'), and nothing is deleted on the
server.  A request already out is not called back: its answer is taken,
and the words say so.  The person is told once."
  (let ((other (plist-get record :conflict)))
    (if (and other (not (equal other truename)) (techo-sync--holds-id-p other (plist-get record :id)))
        (let ((moved (thread-first (copy-sequence record)
                                   (plist-put :file other) (plist-put :conflict nil)))
              (read (techo-sync--task-read other)))
          (techo-store-put-record techo-sync--store (plist-get record :id) moved)
          (techo-sync--log 'user "%s moved to %s" (techo-sync--name record)
                           (file-name-nondirectory other))
          (let ((node (and (not (plist-get read :refused)) (not (plist-get read :drawer))
                           (seq-find (lambda (node) (equal (plist-get node :id)
                                                           (plist-get record :id)))
                                     (plist-get (plist-get read :facts) :nodes)))))
            (when node (techo-sync--saved-task other read node moved now))))
      (unless (plist-get record :missing)
        (techo-store-put-record techo-sync--store (plist-get record :id)
                                (plist-put (copy-sequence record) :missing t)))
      (unless (plist-get record :id-changed)
        (techo-sync--say-once (cons 'missing (plist-get record :id)) 'user
                              (techo-sync--not-here-words record))))))

(defun techo-sync--not-here-words (record)
  "Return what the person is told of RECORD's Task, gone from its Task file.
With a request of it out, that it had left already."
  (format "%s is no longer in %s: nothing is sent for it, and nothing is deleted on the \
server%s; M-x techo-missing lists it" (techo-sync--name record)
(file-name-nondirectory (plist-get record :file))
(if (plist-get record :in-flight)
    ", but one request of it had left already, and its answer is taken"
  "")))

(defun techo-sync--stopped-save (record value events)
  "Return RECORD, a stopped Note's, with the save VALUE as its latest save.
RECORD holds VALUE's bytes' hash already.  EVENTS, what the save
changed, are taken through the table as any save's are, the stop kept;
when no row takes one, VALUE is kept as a held review keeps a save
\(`techo-sync--review-save').  Either way the record's `:save' and
`:hash' are of one save (slice M3a1, round 2): a resume sends VALUE, or
nothing, never an older save under VALUE's bytes."
  (let ((stepped record))
    (dolist (event events)
      (when stepped
        (let ((taken (techo-sync--take stepped event (list :value value))))
          (setq stepped (and (not (plist-get taken :stop)) (plist-get taken :record))))))
    (or stepped (techo-sync--review-save record value))))

(defun techo-sync--local-save-p (record value)
  "Return non-nil when the save VALUE is an edit of local text alone.
Text the server never sees.  RECORD is its Note's before the save.
Then the file's new bytes are what agrees with the server, and its
next change is written into them, the local text kept (slice M3b2,
round 2): a property the contract does not own, a folder's TECHO_AT,
a comment line, and since slice M3c1 a LOGBOOK, a clock or a logged
note.  Only when all of these hold: VALUE is RECORD's latest save,
content type and all, so the save is no event; the bytes before it
were the ones agreed (`:hash' is `:agreed-hash'); and the Note is at
rest, with no local edit (`techo-sync-pending-p'), write intent, stop
or review.  Else the file is not what was agreed, and a change of the
server's is held for it as before (`techo-sync--file-problem').  A
merge's undo record kept (`:merge') holds no agreement back (M3c1's
review): its merge is agreed once sent, the save leaves the merge's
projection as it was, and an undo judges the file's projection, not
its agreement (`techo-sync-undo-problem'), writing the text before
the merge around the local text there now, or refusing.  A Task's
status is part of VALUE: a keyword saved alone, its status another,
is no local text (slice M3c5); its `closed', from a `CLOSED:' line,
is (decision 6, `techo-sync--same-save-p').  A Task has a second way
\(`techo-sync--agreed-again-p', slice M3c5's review): a save that
shows exactly what the server holds agrees, whatever the bytes before
it were.  Pure."
  (or (and (techo-sync--same-save-p value (plist-get record :save))
           (plist-get record :agreed-hash)
           (equal (plist-get record :hash) (plist-get record :agreed-hash))
           (not (techo-sync-pending-p record))
           (not (or (plist-get record :intent) (plist-get record :stopped)
                    (plist-get record :review))))
      (techo-sync--agreed-again-p record value)))

(defun techo-sync--sent-fields-equal-p (a b)
  "Return non-nil when the Task values A and B are one in every field sent.
Its ID and kind, title, body, content type, tags as a set, parent,
`deadline', `scheduled' and status, TODO when it names none: all a
create or a replace sends, or a Task command will (slice M3c6).  Local
text is in neither, and `closed' is the server's.  Pure."
  (and a b
       (equal (plist-get a :id) (plist-get b :id))
       (equal (plist-get a :kind) (plist-get b :kind))
       (equal (plist-get a :title) (plist-get b :title))
       (equal (plist-get a :body) (plist-get b :body))
       (equal (plist-get a :content-type) (plist-get b :content-type))
       (techo-sync--same-raw (plist-get a :tags) (plist-get b :tags))
       (equal (plist-get a :parent) (plist-get b :parent))
       (equal (techo-sync--dates a) (techo-sync--dates b))
       (equal (or (car (techo-sync--finished a)) "TODO")
              (or (car (techo-sync--finished b)) "TODO"))))

(defun techo-sync--agreed-again-p (record value)
  "Return non-nil when the save VALUE of RECORD's Task agrees its new bytes.
For a heading only; a file node agrees by `techo-sync--local-save-p''s
first way alone.  VALUE is the same as what the server holds in every
field sent (`techo-sync--sent-fields-equal-p'): its content as
RECORD's agreement (`:agreed'), and its status as the server's, its
base's, which `:agreed' need not hold, for an answer agrees the status
the person's save showed when it was sent; and the Task is at rest:
nothing pending and no request out or given up
\(`techo-sync-local-edit-p'), no write intent, stop, review, settle,
merge waiting, nor any mark that holds it (`techo-sync--own-hold').
Whether or not the bytes before the save were the agreed ones: those
bytes project to exactly what the server holds, so writing the
server's next version into them loses nothing of the person's but
local text, which stays in place.  So a keyword put back to the
server's status with Org's state note logged agrees (slice M3c5's
review).  Pure."
  (let ((agreed (plist-get record :agreed)))
    (and (techo-sync--heading-p record) agreed
         (techo-sync--sent-fields-equal-p
          value (techo-sync--with-status
                 agreed (list :props (list (cons 'status (techo-sync--server-status record))))))
         (not (techo-sync-local-edit-p record))
         (not (or (plist-get record :intent) (plist-get record :stopped)
                  (plist-get record :review) (plist-get record :settle)
                  (plist-get record :apply-held) (techo-sync--own-hold record))))))

(defun techo-sync--same-save-p (a b)
  "Return non-nil when A and B are one save's value, a Task's `closed' aside.
Its `closed' is read from its `CLOSED:' line, local text (decision 6),
or is the time of a save: no replace or command sends it, and the
server sets its own.  Its status is not aside: a keyword showing
another is a change of the person's (slice M3c5).  Pure."
  (cl-flet ((open (value)
              (if (assq 'closed (plist-get value :props))
                  (plist-put (copy-sequence value) :props
                             (cl-remove-if (lambda (m) (eq (car m) 'closed))
                                           (plist-get value :props)))
                value)))
    (equal (open a) (open b))))

(defun techo-sync--save-events (record value hash)
  "Feed RECORD's machine what the save VALUE, its bytes hashing to HASH, changed.
All of one save's events are taken together, or none of them.  A save
whose Note is not the merge, in body, title, tags or anything else it
projects to, drops the merge's undo record (`:merge'): the file no
longer holds the merge, so a record kept can always be undone
\(`techo-sync-undo-problem').  The upload's `save' is a change of the
body or of TECHO_AT, which a replace sends as its props (slice M3a1).
The save is judged against the server's limits first
\(`techo-sync--prechecked'): one past a limit is taken and kept all the
same, held, and nothing of the Note is sent till a save within it.  A
save to a Note in the server's trash is taken and kept, and not sent
\(`techo-sync-held', slice M3a4), the person told; one made once the
Note is on the server again, or may be, sends its edit
\(`techo-sync--released'), unless the Note is stopped or in a held
request's review.  A save of text the server never sees, alone, at
rest, makes its bytes the agreed ones (`techo-sync--local-save-p'), so
the server's next change is written into them."
  (let* ((id (plist-get record :id)) (old (plist-get record :save))
         (merged (plist-get (plist-get record :merge) :merged))
         (local (techo-sync--local-save-p record value))
         (record (plist-put (copy-sequence record) :hash hash))
         ;; An upload's table takes no parent: the save's parent is the
         ;; move it asks for, the queue's (slice M3b4a).
         (moved (and (eq (plist-get record :machine) 'upload) old
                     (not (equal (plist-get value :parent) (plist-get old :parent)))))
         (record (if moved
                     (plist-put record :save (techo-sync--with-parent old (plist-get value :parent)))
                   record))
         ;; A Task's keyword saved alone, its status another (slice M3c5):
         ;; no event, but the latest save holds the status its bytes show,
         ;; so an answer never agrees those bytes for the status sent.
         (record (if (and (eq (plist-get record :machine) 'upload) old
                          (not (equal (car (techo-sync--finished value))
                                      (car (techo-sync--finished old)))))
                     (plist-put record :save (techo-sync--with-status (plist-get record :save)
                                                                      value))
                   record))
         (record (if local (plist-put record :agreed-hash hash) record))
         ;; A Task's `closed' aside: a save's own time is no change of it.
         (record (if (and merged (not (techo-sync--same-save-p value merged)))
                     (plist-put record :merge nil)
                   record))
         (record (techo-sync--prechecked record value))
         (events
          (if (eq (plist-get record :machine) 'create)
              (unless (techo-sync--holds value old) '(save))
            (append (unless (and (equal (plist-get value :body) (plist-get old :body))
                                 (equal (techo-sync--dates value) (techo-sync--dates old))
                                 (equal (techo-sync--at value) (techo-sync--at old)))
                      '(save))
                    (cl-loop for (key . event) in '((:title . save-title) (:tags . save-tags))
                             unless (equal (plist-get value key) (plist-get old key))
                             collect event)))))
    (cond
     ((plist-get record :stopped)
      (techo-store-put-record techo-sync--store id (techo-sync--stopped-save record value events))
      (techo-sync--log 'user "%s is stopped; the save was not sent"
                       (techo-sync--name record)))
     ((and events (techo-sync--held-review-p record))
      ;; No row takes a save there (`base-mark-stale'): it is kept as a
      ;; review keeps one, and nothing is sent till resolved (M2b5).
      (techo-store-put-record techo-sync--store id (techo-sync--review-save record value)))
     (t
      (let ((stop nil) (taken nil))
        (dolist (event events)
          (unless stop
            (setq taken (techo-sync--take record event (list :value value)))
            (if (plist-get taken :stop)
                (setq stop (plist-get taken :stop))
              (setq record (plist-get taken :record)))))
        (if stop (techo-sync--stop id stop)
          ;; The person's save releases an edit held for the trash (M3a4).
          (setq record (techo-sync--released record))
          (techo-store-put-record techo-sync--store id record)
          ;; A save to a Note in the server's trash is kept, not sent (M3a4).
          (let ((trash (and events (techo-sync--trash-words record))))
            (when trash (techo-sync--log 'refused "%s" trash)))
          ;; A create waiting on its parent, or orphaned, is said (M3b3),
          ;; and a move (M3b4a).
          (when (or events moved) (techo-sync--say-wait id))
          ;; A refused move holds this save back (round 2).
          (when (and (or events moved)
                     (eq (plist-get (plist-get record :move) :state) 'refused)
                     (techo-sync--move-wanted record))
            (techo-sync--log 'refused "%s's move is refused: this save is kept and not sent.  M-x \
techo-sync-retry sends the move, %s now, and the save after it; M-x techo-sync-cancel drops the \
move" (techo-sync--name record)
                             (techo-sync--parent-words (car (techo-sync--move-wanted record)))))
          ;; A save while merging may free the merge's write: tried once
          ;; the command that saved is over (`techo-sync--apply-due').
          (when (eq (plist-get record :state) 'merging)
            (run-at-time 0 nil #'techo-sync--pump-timer))))))))

(defun techo-sync--trash-words (record)
  "Return what the person is told of RECORD's edit held for the server's trash.
Or nil when the queue holds nothing of it for the trash
\(`techo-sync-held', slice M3a4): in the trash, the edit is kept and not
sent (`techo-sync--in-the-trash-words'); out of it again, the edit
waits for the person; purged, it is kept and can never be sent
\(`techo-sync--kept-words').  With a revision past the base that no
item showed in the trash (`techo-sync--unread-past-trash'), the Note
may be out of it, unseen, and nothing tells the person when: the
words say what sends the edit.  Pure."
  (pcase (and (not (techo-sync--status-alone-p record)) (techo-sync-held record))
    ;; A Task command alone, in its own words (slice M3c6's second review).
    ('nil (and (techo-sync--status-alone-p record) (techo-sync--status-trash-words record)))
    ('held (and (equal (plist-get (plist-get record :base) :state) "trashed")
                (cond ((plist-get record :purged) (techo-sync--kept-words record))
                      ((techo-sync--unread-past-trash record)
                       (format "%s was in the server's trash at revision %s, and the server has \
revision %s since, not read yet: its edit is kept here, and goes at your next save of it or \
M-x techo-sync-resume, which holds it again if the Note is still in the trash"
                               (techo-sync--name record)
                               (plist-get (plist-get record :base) :revision)
                               (techo-sync--unread-past-trash record)))
                      (t (techo-sync--in-the-trash-words record)))))
    ('untrashed (techo-sync--untrashed-words record))))

(defun techo-sync--in-the-trash-words (record)
  "Return the words of RECORD's edit held while its Note is in the server's trash.
Pure."
  (format "%s is in the server's trash: %s" (techo-sync--name record)
          techo-sync--trash-held-words))

;;;###autoload
(defun techo-sync-push ()
  "Send whatever is due now.
During the client-wide wait the server is tried now, with one request
\(`techo-sync--ask-now').  When no store opens, return why
\(`techo-sync--command')."
  (interactive)
  (techo-sync--command-now (lambda () (techo-sync--open) (techo-sync--pump))))

(defun techo-sync-never-left-p (record)
  "Return non-nil when RECORD proves that no request of its Note ever left.
It never made a request ID (`:ids'): a create's freeze makes one in the
step that sends it, and the request goes only after the commit that
records it; an upload's record holds its create's.  So nothing of it
was ever put on the wire.  Pure."
  (null (plist-get record :ids)))

(defun techo-sync-may-have-landed-p (record)
  "Return non-nil when RECORD's create may have landed, unseen by Techo.
A create whose request left, frozen in any state but `empty' and
`queued', and that no answer showed landed or refused: neither handed
off to the upload, nor at rest as refused or queued again, where every
copy it sent was refused, since only a refusal's retry freezes a
create anew (the create table's `refused retry'); nor in a review
`identity', where its echoed 412 was final and the give-up rule's
lookups found no create of it landed (slice M3b1).  Forgetting it may
leave a node on the server that nothing syncs (the owner's decision
6).  Pure."
  (and (eq (plist-get record :machine) 'create)
       (not (memq (plist-get record :state) '(empty queued refused)))
       (not (techo-sync--identity-p record))))

;;;###autoload
(defun techo-sync-forget (file &optional anyway position)
  "Stop syncing FILE: forget its record and its enrolment, in the store.
A Note whose create may have landed unseen
\(`techo-sync-may-have-landed-p') is not forgotten: the person is told,
for its node may be on the server with nothing to sync it.  ANYWAY,
the prefix argument, forgets it all the same.  A Note in the review
`identity', its ID another node's, gives its file a new ID first, or
is not forgotten when the file cannot take it
\(`techo-sync--forget-identity', slice M3b1).  When no store opens,
return why (`techo-sync--command').
In a Task file it takes the Task at POSITION, point when interactive
\(`techo-sync--node-at', slice M3c4)."
  (interactive (list (or (buffer-file-name)
                         (user-error "Techo: this buffer visits no file"))
                     current-prefix-arg
                     (point)))
  (techo-sync--command
   (lambda ()
     (techo-sync--open)
     (if (techo-sync--task-file-p file)
         ;; The Task at point; never the file's enrolment for a heading's
         ;; sake (slice M3c4).
         (techo-sync--forget-in-tasks file anyway)
       (let ((record (techo-sync--node-at file)))
         (if (and record (techo-sync--identity-p record))
             ;; Its ID is another node's: the file takes a new one first,
             ;; outside any event, as a merge is written (slice M3b1).
             (techo-sync--forget-identity file record)
           (techo-sync--event (lambda () (techo-sync--forget-1 file anyway))))))) position))

(defun techo-sync--forget-in-tasks (file anyway)
  "Forget what is at point in FILE, a Task file, its buffer the current one.
Point in a Task synced: its record goes, and its heading loses its
TECHO_KIND line, keeping its ID (decision C3, `techo-sync--forget-1');
one that may have landed only ANYWAY.  One in the review `identity':
its heading takes a new ID instead, and stays a Task
\(`techo-sync--forget-identity-heading').  Point in a managed heading
with no record: when its ID is the new one of a Task whose ID was
edited in place, that Task is forgotten, and the heading goes as a new
Task at the next save (`techo-sync--forget-edited'); else the heading
loses its TECHO_KIND line (`techo-sync--unmanage-heading').  Point in
no managed heading: the file is no longer a Task file when it holds
no Task and no managed heading (`techo-sync--forget-task-file'), and
the command is refused otherwise.  The file's enrolment never goes for
a heading's sake (slice M3c4's review)."
  (let* ((at (techo-sync--task-at file))
         (heading (plist-get at :heading))
         (record (plist-get at :record))
         (edited (and heading (null record)
                      (techo-sync--id-changed-to file (plist-get heading :id)))))
    (cond ((null heading) (techo-sync--forget-task-file file (plist-get at :text) anyway))
          ((and record (techo-sync--identity-p record))
           (techo-sync--forget-identity-heading record (plist-get at :text)))
          (record (techo-sync--event (lambda () (techo-sync--forget-1 file anyway))))
          (edited (techo-sync--forget-edited edited (plist-get heading :id)))
          (t (techo-sync--unmanage-heading file heading (plist-get at :text))))))

(defun techo-sync--forget-task-file (file text &optional anyway)
  "Forget what is in FILE, a Task file, outside its headings: TEXT is its buffer's.
Records of FILE whose heading is gone from TEXT: offered by title, or
all of them (`techo-sync--forget-gone'), there being no heading to put
point in.  Else no record and no managed heading in TEXT: FILE leaves
`:task-files' and `:enrolled', in one event, the save hook going with
the last enrolment.  Else refused, saying how many Tasks it holds and
the way out.  ANYWAY forgets a Task whose create may have landed."
  (let* ((name (file-name-nondirectory file))
         (records (techo-sync--records-of-file file))
         (headings (techo-sync--managed-headings text))
         (ids (mapcar (lambda (node) (plist-get node :id)) headings))
         (gone (seq-remove (lambda (record) (member (plist-get record :id) ids)) records))
         (count (length (seq-uniq (append (mapcar (lambda (record) (plist-get record :id)) records)
                                          (mapcar (lambda (node) (or (plist-get node :id) node))
                                                  headings))))))
    (cond
     (gone (techo-sync--forget-gone file gone anyway))
     ((or records headings)
      (user-error "Techo: %s holds %d Task%s: forget each at its heading first, then forget \
the file with point in none of them; a Task whose heading is gone from it is offered here then"
                  name count (if (= count 1) "" "s")))
     (t
      (techo-sync--event
       (lambda ()
         (techo-store-set-field techo-sync--store :task-files
                                (remove (file-truename file) (techo-sync-field :task-files)))
         (techo-store-set-field techo-sync--store :enrolled
                                (remove (file-truename file) (techo-sync-field :enrolled)))
         (unless (techo-sync-field :enrolled)
           (remove-hook 'after-save-hook #'techo-sync--after-save))
         (techo-sync--log 'user "%s is no longer a Task file: nothing of it is synced" name)))))))

(defun techo-sync--gone-choice (record)
  "Return how RECORD's Task, gone from its file, is offered: its title and ID."
  (format "%s [%s]" (or (plist-get (plist-get record :save) :title) "") (plist-get record :id)))

(defun techo-sync--forget-gone (file gone anyway)
  "Offer GONE, Tasks of FILE whose heading is gone from it; forget those chosen.
One by its title and ID, or \"all of them\".  Each record goes, in one
event: nothing is sent, and nothing is deleted on the server, as for a
Task forgotten at its heading (slice M3c4's second review).  One whose
create may have landed unseen is kept, and said, unless ANYWAY."
  (let* ((all "all of them")
         (choices (mapcar (lambda (record) (cons (techo-sync--gone-choice record) record)) gone))
         (choice (completing-read (format "Forget which Task gone from %s: "
                                          (file-name-nondirectory file))
                                  (append (mapcar #'car choices) (list all)) nil t))
         (chosen (if (equal choice all) gone (list (cdr (assoc choice choices))))))
    (techo-sync--event
     (lambda ()
       (dolist (record chosen)
         (cond
          ;; R2 (slice M3c8b's review): a Note's edit waits for it.
          ((techo-sync--forget-refusal record)
           (techo-sync--log 'user "%s" (techo-sync--forget-refusal record)))
          ((and (not anyway) (techo-sync-may-have-landed-p record))
           (techo-sync--log 'user "%s is still synced: its create was sent, and Techo has not \
seen whether it landed.  C-u M-x techo-sync-forget forgets it anyway" (techo-sync--name record)))
          (t
           (techo-store-drop-record techo-sync--store (plist-get record :id))
           (techo-sync--log 'user "%s is no longer synced, its heading gone from %s: nothing was \
sent, and nothing is deleted on the server" (techo-sync--name record)
(file-name-nondirectory file)))))))))

(defun techo-sync--unmanage-heading (file heading text)
  "Take HEADING, never synced, out of FILE's Tasks; TEXT is the buffer's.
Its TECHO_KIND line goes, its ID kept, as the person's own edit
\(`techo-sync--forget-heading-text', decision C3); no record is
touched, and the file stays a Task file.  Refused while a Note's edit
waits for the Task of its ID (R2, slice M3c8b's second review)."
  (let* ((probe (list :id (plist-get heading :id) :shape 'heading :file (file-truename file)))
         (title (plist-get (plist-get (techo-sync--node-project probe text) :value) :title))
         (name (techo-sync--name (plist-put (copy-sequence probe) :save (list :title title))))
         (waiting (techo-sync--promoted-from (plist-get heading :id)))
         (new (techo-sync--forget-heading-text probe text)))
    (cond
     ;; R2 (slice M3c8b's second review): a Note's edit waits for this
     ;; heading's Task, not made yet.
     (waiting (techo-sync--log 'user "%s" (techo-sync-refusal-words 'promoted-forget name waiting)))
     ((plist-get new :refused)
        (techo-sync--log 'user "%s was never synced: take its TECHO_KIND line out of its \
heading, or its next save sends it" name))
     (t
      (barf-if-buffer-read-only)
      (techo-sync--change-buffer text (plist-get new :text))
      (techo-sync--log 'user "%s is no longer a Task: its TECHO_KIND line is out and its ID \
kept; nothing of it was ever sent" name)))))

(defun techo-sync--forget-1 (file &optional anyway)
  "Forget FILE's record and its enrolment, in the event open.
A Note whose text is in its local trash is found by either name
\(`techo-sync--node-at', slice M2d1).  With neither a record nor
an enrolment, the person is told it was not synced.  A create that may
have landed unseen is forgotten only ANYWAY (slice M3a4).  Neither a
Note a promotion out of it is open on, nor a Task a Note's edit waits
for, ANYWAY or not (`techo-sync--forget-refusal', slice M3c8b's
review)."
  (let* ((record (techo-sync--node-at file))
         (enrolled (member (file-truename file) (techo-sync-field :enrolled)))
         (refusal (and record (techo-sync--forget-refusal record))))
    (cond
     (refusal (techo-sync--log 'user "%s" refusal))
     ((and record (not anyway) (techo-sync-may-have-landed-p record))
        (techo-sync--log 'user "%s is still synced: its create was sent, and Techo has not seen \
whether it landed, so its node may be on the server with nothing to sync it.  M-x \
techo-sync-resume lets the create settle; C-u M-x techo-sync-forget forgets it anyway"
                         (techo-sync--name record)))
     (t (techo-sync--forget-2 file record enrolled)))))

(defun techo-sync--forget-refusal (record &optional what)
  "Return why RECORD may not be forgotten or cancelled now, in words; or nil.
WHAT is \"forgotten\", the default, or \"cancelled\".  Slice M3c8b's
review: a Note a promotion out of it is open on (`:promotion'), whose
intent would go unsaid; and, for a forget, a Task a Note's edit waits
for (R2, `techo-sync--promoted-from'), which would leave that Note's
link with no Task, its edit held for good.  A cancel of such a Task
is refused by its own rule (A8).  Reads the store."
  (let ((what (or what "forgotten")) (id (plist-get record :id)))
    (cond ((plist-get record :promotion)
           (techo-sync-refusal-words 'promotion-open (techo-sync--name record) (list what)))
          ((and (equal what "forgotten") (techo-sync--promoted-from id))
           (techo-sync-refusal-words 'promoted-forget (techo-sync--name record)
                                     (techo-sync--promoted-from id))))))

(defun techo-sync--unmanage (record)
  "Take RECORD's Task, to be forgotten, out of the Techo headings of its buffer.
The current buffer, visiting its Task file, as the commands that take
a Task at point have it (`techo-sync--task-at').  Its heading's
TECHO_KIND line goes, its ID kept, as the person's own edit, which
their save makes last (`techo-sync--forget-heading-text', decision
C3): so its next save does not make it again.  Read and changed
widened, the person's narrowing kept (`techo-sync--change-buffer').
A buffer that visits another file, is read-only, or holds no heading of
RECORD's ID once is not changed, and a user error says so."
  (unless (and (buffer-file-name)
               (equal (file-truename (buffer-file-name)) (plist-get record :file)))
    (user-error "Techo: %s: visit its Task file to forget it there" (techo-sync--name record)))
  (barf-if-buffer-read-only)
  (let* ((text (save-restriction (widen)
                                 (buffer-substring-no-properties (point-min) (point-max))))
         (new (techo-sync--forget-heading-text record text)))
    (unless (plist-get new :text)
      (user-error "Techo: %s: its TECHO_KIND line could not be taken out (%s): nothing was \
changed" (techo-sync--name record) (plist-get new :refused)))
    (techo-sync--change-buffer text (plist-get new :text))))

(defun techo-sync-cancel-refusal (view)
  "Return why a cancel of the node VIEW is refused before the queue table, or nil.
VIEW is a node's queue record (`techo-sync--queue-view' for a Note's).
`reading': a node the server holds, being read after a 412 (the queue's
`read' or `look' with a base): its step is in the give-up rule's
recovery, and nothing is there to cancel until it rests (M3b1, row
5c).  `watched': cancelled already, and watched until Techo says
whether its create landed (row 6).  The queue model takes neither.
Pure."
  (pcase (plist-get view :state)
    ((and (or 'read 'look) (guard (plist-get view :base))) 'reading)
    ('watch 'watched)))

(defun techo-sync--dependants (id)
  "Return the names of the Notes whose create waits on node ID's, sorted.
Each held here, its create not yet answered, naming ID its parent
\(`techo-sync--waits-on'): never node ID itself, nor a create whose
save is held for its parent, refused at the command, so that nothing
of it waits.  Reads the store."
  (sort (cl-loop for other in (techo-store-ids techo-sync--store)
                 for record = (techo-sync-record other)
                 when (and (not (equal other id))
                           (equal (techo-sync--waits-on record) id)
                           (not (techo-sync--parent-rule-p
                                 (techo-sync-precheck-hold record))))
                 collect (techo-sync--name record))
        #'string<))

(defun techo-sync-refusal-words (reason name &optional others)
  "Return the words of a command refused at once for REASON, NAME what it names.
`reading' and `watched' refuse a cancel of the Note NAME
\(`techo-sync-cancel-refusal'); `depended-on' refuses a cancel of NAME
while OTHERS, the names of Notes whose create waits on its, do
\(operations.md E, slice M3b3); `promoted-from' a cancel of the Task
NAME while OTHERS, the Notes it was promoted out of, wait for its
create (A8, slice M3c8b), and `promoted-forget' a forget of it (R2,
slice M3c8b's review); `promotion-open' refuses a forget or a cancel,
OTHERS' first which, of the Note NAME while a promotion out of it is
open.  `parent-trashed' refuses a create or
a move into the folder NAME, in the server's trash as this client
knows it (the owner's decision O2, 2026-12-19;
`techo-queue-precheck'), at the save or in the server's 409: which
folder, that only the folder a node is filed in directly counts (the
guide, \"Only the folder you name is looked at\"), and what to do
\(slice M3b5).  `parent-refused' is the server's 409 `invalid_parent'
to a create or a move into NAME, a folder this client does not know
to be in the trash: another device may have trashed it since the
last poll.  `parent-gone' is the server's 409 to a create or a move
into NAME, a folder the feed showed deleted or that a read found gone:
it cannot be untrashed.  Nil for another REASON.  Pure."
  (pcase reason
    ('depended-on (format "%s cannot be cancelled: the create of %s waits on its own; cancel \
that first, or file it elsewhere" name (string-join others ", ")))
    ;; A8 (slice M3c8b): the Note a promotion made it from waits for it.  R1's
    ;; way out first (slice M3c8b's review).
    ('promoted-from (format "%s cannot be cancelled: it was promoted out of %s, whose edit holds \
the link to it and waits for its create.  Put the TODO back in %s in place of the link and save: \
that edit then goes without the Task, and the Task can be cancelled.  Or change the Task and save \
it, or M-x techo-sync-retry at its heading, to send its create; that edit goes after it" name
                            (string-join others ", ") (string-join others ", ")))
    ;; R2 (slice M3c8b's review): a forget of the Task, likewise.
    ('promoted-forget (format "%s cannot be forgotten: it was promoted out of %s, whose edit holds \
the link to it and waits for its create.  Put the TODO back in %s in place of the link and save: \
that edit then goes without the Task, and the Task can be forgotten.  Or change the Task and save \
it, or M-x techo-sync-retry at its heading, to send its create; that edit goes after it" name
                              (string-join others ", ") (string-join others ", ")))
    ;; Slice M3c8b's review: a Note a promotion out of it is open on.
    ('promotion-open (format "%s cannot be %s now: a TODO is being promoted out of it.  Let a \
poll or M-x techo-sync-resume finish it, or M-x techo-promote-abandon drop it, first" name
                             (or (car others) "forgotten")))
    ('reading (format "%s cannot be cancelled: it is being read after a 412; cancel once it rests"
                      name))
    ('watched (format "%s cannot be cancelled: it is already cancelled, and watched until Techo \
says whether its create landed" name))
    ('parent-trashed (format "its parent, %s, is in the server's trash: untrash it, or file this \
elsewhere.  Only the folder it is filed in counts, not those above it" name))
    ('parent-refused (format "its parent, %s, was refused by the server: another device may \
have put it in the server's trash, deleted it or moved it too deep.  Only the folder it is filed \
in counts, not those above it: poll to see, then untrash it, or file this elsewhere" name))
    ('parent-gone (format "its parent, %s, is gone from the server: file this elsewhere, in a \
Project or Journal synced here, or at the top level" name))))

(defun techo-sync--trashed-view-p (view)
  "Return non-nil when VIEW, a node's queue view, is in the server's trash.
Its projected state (`techo-queue-projected'), as this client knows it:
the pre-check `parent-trashed' (the owner's decision O2).  A folder's
view from `techo-sync--node-view' is out of the trash once the feed
showed it so, as the walk judges it (`techo-sync--folder-in-trash-p').
Pure."
  (and view (equal (plist-get (techo-queue-projected view) :state) "trashed")))

(defun techo-sync--refused-parent-words (parent code)
  "Return why a create or a move into PARENT was refused, in words; or nil.
The server's 409, CODE its code, judged as the save's pre-check judges
a parent (`techo-sync-parent-refusal'), lost first: PARENT, a folder
held here, gone from the server (`techo-sync--lost-why'),
`parent-gone'; in the server's trash as this client knows it
\(`techo-sync--trashed-view-p'), `parent-trashed'; else, for
`invalid_parent', `parent-refused' (`techo-sync-refusal-words', slice
M3b5).  Nil for PARENT nil, the top level, and for any other 409.
Words only: the step is Refused whatever the code (operations.md B).
Reads the store."
  (when parent
    (let ((name (techo-sync--parent-name parent)))
      (cond ((eq (techo-sync--lost-why parent) 'parent-gone)
             (techo-sync-refusal-words 'parent-gone name))
            ((techo-sync--trashed-view-p (techo-sync--node-view parent))
             (techo-sync-refusal-words 'parent-trashed name))
            ((equal code "invalid_parent")
             (techo-sync-refusal-words 'parent-refused name))))))

(defun techo-sync--status-words (status code)
  "Return an answer's STATUS and CODE as told: \"409 invalid_parent\", or \"409\".
CODE nil or empty, the status alone.  Pure."
  (if (and (stringp code) (not (equal code ""))) (format "%s %s" status code) (format "%s" status)))

;;;###autoload
(defun techo-sync-cancel (file &optional position)
  "Take back FILE's Note whose create never left: forget it, sending nothing.
Only a create its record proves never left (`techo-sync-never-left-p',
the owner's decision 6): its record and its enrolment go, and its file
is kept as it is.  Anything else is refused, in words: what was sent
cannot be taken back until Techo can trash a Note (M3e); a Note being
read after a 412, or one watched, before anything else
\(`techo-sync-cancel-refusal').  When no store opens, return why
\(`techo-sync--command').
In a Task file it takes the Task at POSITION, point when interactive
\(`techo-sync--node-at', slice M3c4)."
  (interactive (list (or (buffer-file-name)
                         (user-error "Techo: this buffer visits no file")) (point)))
  (techo-sync--command
   (lambda ()
     (techo-sync--open)
     (let ((record (techo-sync--node-at file)))
       (if (eq (plist-get (plist-get record :move) :state) 'refused)
           ;; A refused move (the owner's decision O6, slice M3b4a): its
           ;; file is written first, outside any event.
           (techo-sync--cancel-move file record)
     (techo-sync--event
      (lambda ()
        (let* ((record (techo-sync--node-at file))
               (refusal (and record (techo-sync-cancel-refusal (techo-sync--queue-view record)))))
          (cond ((null record)
                 (techo-sync--log 'user "%s is not synced: there is nothing to cancel"
                                  (file-name-nondirectory file)))
                ;; A promotion out of it open (slice M3c8b's review).
                ((plist-get record :promotion)
                 (techo-sync--log 'user "%s" (techo-sync--forget-refusal record "cancelled")))
                (refusal
                 (techo-sync--log 'user "%s" (techo-sync-refusal-words
                                              refusal (techo-sync--name record))))
                ;; A Note promoted out of waits on it: cancelled, its edit
                ;; would be orphaned (A8, operations.md E; slice M3c8b).
                ((techo-sync--promoted-from (plist-get record :id))
                 (techo-sync--log 'user "%s" (techo-sync-refusal-words
                                              'promoted-from (techo-sync--name record)
                                              (techo-sync--promoted-from
                                               (plist-get record :id)))))
                ;; A child's create waits on it: cancelled, the child would
                ;; be orphaned (operations.md E, F; slice M3b3).
                ((techo-sync--dependants (plist-get record :id))
                 (techo-sync--log 'user "%s" (techo-sync-refusal-words
                                              'depended-on (techo-sync--name record)
                                              (techo-sync--dependants (plist-get record :id)))))
                ((techo-sync-never-left-p record)
                 (techo-sync--forget-2
                  file record (member (file-truename file) (techo-sync-field :enrolled))
                  (format "%s is cancelled: its create never left, so nothing was sent; it is \
no longer synced, and its file is kept as it is" (techo-sync--name record))))
                (t (techo-sync--log 'user "%s cannot be cancelled: %s" (techo-sync--name record)
                                    (if (eq (plist-get record :machine) 'create)
                                        "its create was sent to the server.  Taking it back is \
not in this slice; M-x techo-sync-forget stops syncing it"
                                      "it is on the server.  Taking it back is not in this \
slice; M-x techo-sync-forget stops syncing it")))))))))) position))

(defun techo-sync--same-content-p (a b)
  "Return non-nil when the Note values A and B are one but for their parent.
ID, kind, title, body, content type, TECHO_AT and tags as a set.  Pure."
  (and (techo-sync--holds a b t)
       (equal (plist-get a :id) (plist-get b :id))
       (equal (plist-get a :kind) (plist-get b :kind))
       (equal (plist-get a :content-type) (plist-get b :content-type))))

(defun techo-sync--cancel-move (file record)
  "Cancel the refused move of FILE's Note, RECORD: the owner's decision O6.
Decided first: the queue table's `cancel', taken on the record as it
is and kept nowhere yet (`techo-sync--move-take').  Refused, nothing is
written or changed, and the person is told why.  Then the file is
judged as it is on disk (round 3), no buffer of it holding unsaved
edits or in the middle of a change (`techo-sync--judge-buffers'):
- its bytes the latest save's, naming another parent than the one its
  node is under on the server, its base's: that parent is written back
  into its TECHO_PARENT, so the file agrees and the next save asks for
  no move (`techo-sync--move-wanted').  Written as the new ID of a review
  `identity' is (`techo-sync--forget-identity'): only the parent line
  changes, by the worker's write, a buffer visiting the file taking it
  too, outside any event, the file judged first
  (`techo-sync--new-id-problem');
- its bytes the latest save's, naming the base's parent: nothing to write;
- other bytes, changed on disk, by another editor say, whose content is
  the latest save's but for the parent: that text is taken as the
  latest save, nothing written, whatever parent it names;
- other bytes whose content is not the latest save's: refused, to save
  it in Emacs first.
Then the step commits, in one event, the text written or taken as the
latest save (`techo-sync--move-cancelled').  Whatever the write cannot
be made with leaves the file and the record as they were, and the
person is told why.  The step's ID stays given up till a base advance
settles it (operations.md F).  A Task's parent line is written into
its own subtree alone, its keyword and every other byte kept (slice
M3c5).  A refused Task command (A8, slice M3c6) is cancelled the same
way, its keyword the line written back: the one that shows the
server's status, its base's, nothing else of the subtree changed, its
`CLOSED:' line kept; so after the write the base, the agreement, the
latest save and both hashes describe the bytes written, and the
keyword Techo wrote is never sent as the person's change."
  (let* ((name (techo-sync--name record))
         (status (techo-sync--status-step-p record))
         (what (if status (techo-sync--step-op (plist-get record :move)) "move"))
         (taken (techo-sync--move-take record (techo-queue-note-move record) 'cancel nil))
         (back (plist-get (plist-get record :base) :parent))
         (read (and (not (plist-get taken :stop)) (file-readable-p file)
                    (condition-case nil (techo-sync--node-read record file) (error nil))))
         (text (plist-get read :text))
         (value (and text (plist-get (techo-sync--node-project record text) :value)))
         (same (equal (plist-get read :hash) (plist-get record :hash)))
         (write (and value same
                     (if status
                         (not (equal (or (car (techo-sync--finished value)) "TODO")
                                     (techo-sync--server-status record)))
                       (not (equal (plist-get value :parent) back)))))
         (problem (cond ((plist-get taken :stop)
                         (format "the queue does not take it now (%s)" (plist-get taken :stop)))
                        ;; A Task under a context its record was not saved under
                        ;; (slice M3c5's review).
                        ((and text (techo-sync--context-held-words record text)))
                        ((null value) (format "%s cannot be read as a Note" name))
                        (write (techo-sync--new-id-problem record read
                                                           (format "cancel the %s again" what)))
                        ((techo-sync--judge-buffers file (techo-note-buffers file) text
                                                    (techo-sync--busy-p t)))
                        ((and (not same)
                              (not (techo-sync--same-content-p value (plist-get record :save))))
                         (format "%s changed on disk since it was last saved here: save it in \
Emacs, then cancel the %s again" name what))))
         (new (and write (not problem)
                   (techo-sync--node-inject record text
                                            (if status
                                                (techo-sync--with-status
                                                 value (list :props
                                                             (list (cons 'status
                                                                         (techo-sync--server-status
                                                                          record)))))
                                              (techo-sync--with-parent value back))
                                            (techo-sync--held-title back))))
         (why (or problem (plist-get new :refused)
                  (and write
                       (condition-case failure
                           (progn
                             (techo-sync--check-lock)
                             (techo-sync--node-write record file (car (techo-note-buffers file))
                                                     (plist-get new :text) read)
                             nil)
                         ;; Renamed, its directory not synced: the file holds the
                         ;; parent, and the next sync of it makes it last.
                         (techo-note-not-synced nil)
                         (techo-note-error (error-message-string failure)))))))
    (if why
        (techo-sync--log 'user "%s's %s was not cancelled: %s; nothing was changed" name what why)
      (techo-sync--event
       (lambda () (techo-sync--move-cancelled (plist-get record :id)
                                              (cond (write (plist-get new :text))
                                                    ((not same) text))))))))

(defun techo-sync--move-cancelled (id text)
  "Drop node ID's refused move, its file now holding TEXT, or as it was when nil.
The queue table's `cancel' on its move record, taken again in this
event.  TEXT, the file written with its node's parent, or as changed
on disk and taken (`techo-sync--cancel-move'), is its latest save
whatever the step does: the record never names bytes the file no
longer holds.  The file agrees when its content is the agreed one.  A
cancel the table no longer takes leaves the move refused, and the
person is told; the save naming the node's parent then drops it at the
next turn (`techo-sync--move-dropped').  A move its latest save still
asks for afterwards, a third parent the file names, is not said to be
cancelled: it goes, as a move of its own (round 3).  In the event
open."
  (let* ((record (techo-sync-record id))
         (move (plist-get record :move))
         (status (and (techo-sync--status-step-p record) (techo-sync--step-op move)))
         (after record)
         (taken (and (eq (plist-get move :state) 'refused)
                     (techo-sync--move-take record (techo-queue-note-move record) 'cancel nil))))
    (when (and taken (not (plist-get taken :stop)))
      (setq after (techo-sync--move-taken record (plist-get taken :record))))
    (when text
      (let ((value (plist-get (techo-sync--node-project record text) :value))
            (hash (techo-sync--node-hash record text)))
        (setq after (thread-first (copy-sequence after)
                                  (plist-put :save value)
                                  (plist-put :hash hash)
                                  (techo-sync--with-context text)))
        (unless (techo-sync-pending-p after)
          (setq after (thread-first after
                                    (plist-put :agreed value)
                                    (plist-put :agreed-hash hash))))))
    (techo-store-put-record techo-sync--store id after)
    (cond
     ((and status (or (null taken) (plist-get taken :stop)))
      (techo-sync--log 'user "%s's %s was not cancelled: %s%s" (techo-sync--name record) status
                       (if taken (plist-get taken :stop) "it is not refused now")
                       (if text "; its keyword shows its status on the server" "")))
     ;; A refused Task command (A8, slice M3c6).
     (status
      (techo-sync--log 'user "%s's %s is cancelled%s" (techo-sync--name record) status
                       (if text (format ": its keyword shows %s, as on the server"
                                        (techo-sync--server-status record))
                         "")))
     ((or (null taken) (plist-get taken :stop))
      (techo-sync--log 'user "%s's move was not cancelled: %s%s" (techo-sync--name record)
                       (if taken (plist-get taken :stop) "it is not refused now")
                       (if text "; its file names the node's parent on the server" "")))
     ((techo-sync--move-wanted after)
      (techo-sync--log 'user "%s's refused move is dropped, but its file names %s now, so a move \
there goes: put its TECHO_PARENT back and save to keep it where it is" (techo-sync--name record)
                       (let ((there (car (techo-sync--move-wanted after))))
                         (if there (techo-sync--parent-name there) "the top level"))))
     (t
      (techo-sync--log 'user "%s's move is cancelled%s" (techo-sync--name record)
                       (if text (format ": its TECHO_PARENT names %s, as on the server"
                                        (let ((back (plist-get (plist-get record :base) :parent)))
                                          (if back (techo-sync--parent-name back) "no parent")))
                         ""))))
    (techo-sync--pump)))

;;;###autoload
(defun techo-sync-retry (file &optional position)
  "Send FILE's Note's refused save again, with a new request ID.
The tables' `retry' (the owner's decision, 2026-12-18): the same save,
a new request ID, never the refused one's.  Refused, with words and
nothing sent, when the Note holds no refused save, is stopped, in two
files, held for a limit (`techo-sync-precheck-hold'), or held for the
server's trash (`techo-sync-held').  During the client-wide wait the
server is tried now, with one request (`techo-sync--ask-now').  When
no store opens, return why (`techo-sync--command').
In a Task file it takes the Task at POSITION, point when interactive
\(`techo-sync--node-at', slice M3c4)."
  (interactive (list (or (buffer-file-name)
                         (user-error "Techo: this buffer visits no file")) (point)))
  (techo-sync--command-now
   (lambda () (techo-sync--event (lambda () (techo-sync--retry-1 file)))) position))

(defun techo-sync--retry-problem (record)
  "Return why RECORD's refused save may not be sent again now, or nil.
In words for the person.  Pure."
  (let ((name (techo-sync--name record)) (limit (techo-sync-precheck-hold record)))
    (cond ((techo-sync--own-hold record)
           (format "%s cannot be retried: %s" name (techo-sync--own-hold record)))
          ((not (or (eq (plist-get record :state) 'refused)
                    ;; A refused move (slice M3b4a).
                    (eq (plist-get (plist-get record :move) :state) 'refused)))
           (format "%s has no refused save to send again" name))
          ;; A refused Task command its latest save no longer asks for,
          ;; dropped at the next turn as a move is (slice M3c6).
          ((and (not (eq (plist-get record :state) 'refused))
                (techo-sync--status-step-p record) (null (techo-sync--status-wanted record)))
           (format "%s has no refused save to send again: its refused %s is dropped, for its \
keyword shows its status on the server" name (techo-sync--step-op (plist-get record :move))))
          ;; A refused move its latest save no longer asks for, dropped at the
          ;; next turn (`techo-sync--move-dropped', slice M3b4b).
          ((and (not (eq (plist-get record :state) 'refused))
                (not (techo-sync--status-step-p record))
                (null (techo-sync--move-wanted record)))
           (format "%s has no refused save to send again: its refused move is dropped, for its \
TECHO_PARENT names where it is on the server" name))
          (limit (format "%s cannot be retried: its latest save is held, not sent: %s" name
                         (techo-sync--limit-words limit)))
          ;; The queue holds a replace on a base in the trash (slice M3a4).
          ((eq (techo-queue-condition (techo-sync--queue-view record)
                                      (techo-queue-note-step 'replace) nil)
               'held)
           (format "%s cannot be retried: it is in the server's trash, where nothing is sent to it"
                   name)))))

(defun techo-sync--retry-disk-problem (record)
  "Return why RECORD's refused move may not go again, judged on disk; or nil.
A retry sends the move to the parent the latest save names (slice
M3b4a).  A command that answers for a file reads it on disk (slice
M3b4b): bytes other than its last save's, from another editor or from
a cancel whose event failed after its write, may name another parent,
so nothing goes till the file is saved here.  In words for the person.
Reads the file."
  (let ((read (techo-sync--resolve-read record)))
    (cond ((not (and read (equal (plist-get read :hash) (plist-get record :hash))))
           (format "%s cannot be retried: it changed on disk since it was last saved here; save \
it in Emacs, then retry" (techo-sync--name record)))
          ;; A Task under a context its record was not saved under (slice
          ;; M3c5's review): nothing of it goes from this read.
          ((techo-sync--context-held-words record (plist-get read :text))
           (format "%s cannot be retried: %s" (techo-sync--name record)
                   (techo-sync--context-held-words record (plist-get read :text)))))))

(defun techo-sync--retry-1 (file)
  "Send FILE's refused save again, in the event open; see `techo-sync-retry'.
A refused move's file is judged on disk first
\(`techo-sync--retry-disk-problem')."
  (let* ((record (techo-sync--node-at file))
         (problem (cond ((null record) (format "%s is not synced: there is nothing to retry"
                                               (file-name-nondirectory file)))
                        ((techo-sync--retry-problem record))
                        ((eq (plist-get (plist-get record :move) :state) 'refused)
                         (techo-sync--retry-disk-problem record)))))
    (cond
     (problem (techo-sync--log 'user "%s" problem))
     ((eq (plist-get (plist-get record :move) :state) 'refused)
      ;; The queue table's `retry': the step queued again, to go with a
      ;; new request ID at its dispatch (slice M3b4a).
      (techo-sync--move-step (plist-get record :id) 'retry)
      (unless (plist-get (techo-sync--node-at file) :stopped)
        (techo-sync--log 'user "%s: its refused %s goes again, with a new request ID"
                         (techo-sync--name record)
                         ;; The step refused: a move, or a Task command, the one
                         ;; its latest save asks for (slice M3c6).
                         (if (techo-sync--status-step-p record)
                             (or (car (techo-sync--status-wanted record))
                                 (techo-sync--step-op (plist-get record :move)))
                           "move")))
      (techo-sync--pump))
     (t
      (techo-sync--step (plist-get record :id) 'retry (list :rid-new (techo-sync-uuid)))
      (unless (plist-get (techo-sync-record (plist-get record :id)) :stopped)
        (techo-sync--log 'user "%s: its refused save goes again, with a new request ID"
                         (techo-sync--name record)))
      (techo-sync--pump)))))

(defun techo-sync--forget-2 (file record enrolled &optional words)
  "Forget FILE's RECORD and its enrolment ENROLLED, in the event open.
The person is told WORDS, or that it is no longer synced, or that it
was not synced, with neither a record nor an enrolment.  A Task's
record goes alone: its Task file stays enrolled, the other Tasks in it
synced, and its heading loses its TECHO_KIND line, keeping its ID
\(decision C3, `techo-sync--unmanage'): first, in its buffer, the
current one, so that an edit refused signals and the event leaves the
store as it was.  Should the commit fail after it, the heading is plain
Org in the buffer and the record stays: missing at the file's next
save, held, and never made twice (slice M3c4's second review).  A Task
file's enrolment never goes here, with a record or none: a file node's
arm is no Task file's (slice M3c4's review)."
  ;; A Task's heading loses its line first, in its buffer: an edit refused
  ;; signals, and the event leaves the store as it was.
  (when (techo-sync--heading-p record) (techo-sync--unmanage record))
  (when record (techo-store-drop-record techo-sync--store (plist-get record :id)))
  (unless (or (techo-sync--heading-p record) (techo-sync--task-file-p file))
    (techo-store-set-field techo-sync--store :enrolled
                           (remove (file-truename file) (techo-sync-field :enrolled)))
    (unless (techo-sync-field :enrolled)
      (remove-hook 'after-save-hook #'techo-sync--after-save)))
  (cond (words (techo-sync--log 'user "%s" words))
        ((or record enrolled)
         (techo-sync--log 'user "%s is no longer synced"
                          (if record (techo-sync--name record) (file-name-nondirectory file))))
        (t (techo-sync--log 'user "%s was not synced" (file-name-nondirectory file)))))

;;;###autoload
(defun techo-sync-resume (file &optional position)
  "Carry on FILE's stopped or waiting Note: clear its stop and send what is due.
A stalled Note takes the table's `resume'.  A waiting Note's wait is
cleared and its turn taken now, as a stopped Note's is: if no row
takes it still, it waits again, and says so.  A stalled sync of the
restore mark, which every Note waits for, is resumed first: its read
goes again, with a new budget, and a Note stopped while holding its
request after a restore keeps its own stop and reason.  A Note in a
state this slice sends nothing from stays stopped, saying why.  A Note
in review (`:review') stays so, its reason and its ways out said
again (`techo-sync-resolve'); a stop or a wait it has goes, so a
resolve can take it.  A write into its file held by a buffer is said
instead, in its words (`techo-sync--intent-words').  A latest save
held for a limit stays held, and is said (`techo-sync-precheck-hold',
slice M3a1).  An edit held for the server's trash stays held, and is
said; once the Note is on the server again, or may be, the resume
sends it (`techo-sync--released', slice M3a4).  One event, with
what it sends.  During the client-wide wait the server is tried now,
with one request (`techo-sync--ask-now').  When no store opens,
return why (`techo-sync--command').
In a Task file it takes the Task at POSITION, point when interactive
\(`techo-sync--node-at', slice M3c4).  A Note a promotion out of it
reserves carries the promotion on instead, from its two files as they
are, outside any event (`techo-sync--promotion-go', slice M3c8b)."
  (interactive (list (or (buffer-file-name)
                         (user-error "Techo: this buffer visits no file")) (point)))
  (techo-sync--command-now
   (lambda ()
     (techo-sync--open)
     (let ((record (techo-sync--node-at file)))
       (if (plist-get record :promotion)
           (progn (techo-sync--promotion-go (plist-get record :id) t)
                  (techo-sync--pump))
         (techo-sync--event (lambda () (techo-sync--resume-1 file))))))
   position))

(defun techo-sync--resume-1 (file)
  "Carry on FILE's stopped or waiting Note, in the event open.
See `techo-sync-resume'."
  (let ((record (techo-sync--node-at file)) (own nil) (held nil))
    (unless record (user-error "Techo: %s is not synced" file))
    (when (plist-get (techo-store-sync techo-sync--store) :stalled)
      (techo-sync--sync-take 'resume nil)
      (techo-sync--log 'user "the sync reads the restore mark again")
      (when (and (plist-get record :stopped) (techo-sync--mark-read-p record))
        (setq own (plist-get record :stopped))))
    (setq record (techo-sync--conflict-settled record))
    ;; The person's resume releases an edit held for the trash (M3a4).
    (let ((released (techo-sync--released record)))
      (unless (eq released record)
        (setq record released)
        (techo-store-put-record techo-sync--store (plist-get record :id) record)
        ;; Its edit taken back while it was stopped: nothing goes.
        (when (plist-get record :untrashed)
          (techo-sync--log 'user "%s" (techo-sync--release-words record)))))
    ;; A write held by a buffer is what the person can act on.
    (setq held (and (plist-get (plist-get record :intent) :held)
                    (techo-sync--intent-words record)))
    (cond
     (own (techo-sync--log 'user "%s stays stopped: %s" (techo-sync--name record) own))
     ((plist-get record :review)
      ;; Its stop or wait goes, so a resolve can take it; the review stays.
      (when (or (plist-get record :stopped) (plist-get record :waiting))
        (techo-store-put-record techo-sync--store (plist-get record :id)
                                (plist-put (plist-put record :stopped nil) :waiting nil)))
      (unless held
        (techo-sync--log 'user "%s stays in review: %s" (techo-sync--name record)
                         (plist-get (plist-get record :review) :words))))
     ((not (or (eq (plist-get record :state) 'stalled)
               (techo-sync--carries-on-p record (plist-get record :state))
               (techo-sync--decided-again-p record)))
      (techo-sync--stop (plist-get record :id)
                        (techo-sync--why record (plist-get record :state) nil)))
     (t (techo-sync--carry-on record)))
    (when held (techo-sync--log 'user "%s waits: %s" (techo-sync--name record) held))
    ;; A save held for a limit stays so: a resume sends none of it (M3a1).
    (let ((limit (techo-sync-precheck-hold (techo-sync-record (plist-get record :id)))))
      (when limit (techo-sync--log 'user "%s" (techo-sync--held-words record limit))))
    ;; An edit held for the server's trash stays so (M3a4).
    (let ((trash (techo-sync--trash-words (techo-sync-record (plist-get record :id)))))
      (when trash (techo-sync--log 'user "%s" trash)))
    (techo-sync--pump)))

(defun techo-sync--decided-again-p (record)
  "Return non-nil when a resume is to read RECORD's head again and decide again.
RECORD stopped in `handoff' on a head read, which it keeps (`:head'):
after a 412 to an upload's write, or on a create of ours found landed.
No row of the tables leaves `handoff' at a resume; the shell carries it
on from `checking', the state it was decided in, whose rows read the
head and Decide on it (`techo-sync--due-event'), as for a Note stopped
in `checking' (slice M3b3b).  A head that still cannot be decided hands
off again, its stop in words for that head.  A hand-off on a node gone,
or with no head read, stays.  Pure."
  (and (eq (plist-get record :state) 'handoff)
       (memq (plist-get record :machine) '(create upload))
       (consp (plist-get record :head))
       (if (eq (plist-get record :machine) 'create)
           (and (plist-get record :frozen) (plist-get record :outcome) t)
         (and (plist-get record :attempt) t))))

(defun techo-sync--carry-on (record)
  "Clear RECORD's stop and its wait; a stalled Note takes `resume'.
A create that waits or stopped starts a new budget, as the table's
`resume' gives a stalled one: with its budget spent and no row to
stall it, every dispatch after would wait again.  So does an upload
stopped in its reads after a 412 (`checking', `looking'), whose stop
past the budget says to resume (`techo-sync--unanswered'): one resume
reads again.  A Note stopped in `handoff' on a head read is carried
on from `checking', as one stopped there is: its head is read again and
decided again (`techo-sync--decided-again-p', slice M3b3b).  In the
event open."
  (let ((stalled (eq (plist-get record :state) 'stalled)))
    (when (techo-sync--decided-again-p record)
      (setq record (plist-put (copy-sequence record) :state 'checking)))
    (techo-store-put-record
     techo-sync--store (plist-get record :id)
     (thread-first (if (and (not stalled)
                            (or (eq (plist-get record :machine) 'create)
                                ;; The reads after a 412 (M2b5): a stop past the
                                ;; budget would stall at once.
                                (memq (plist-get record :state) '(checking looking))))
                       (plist-put record :sends 0)
                     record)
                   (plist-put :stopped nil)
                   (plist-put :in-flight nil)
                   (plist-put :retry-at nil)
                   (plist-put :waiting nil)))
    (when stalled
      (techo-sync--step (plist-get record :id) 'resume))
    ;; A Note's move (slice M3b4a).
    (pcase (plist-get (plist-get record :move) :state)
      ('stalled (techo-sync--move-step (plist-get record :id) 'resume))
      ('read (techo-sync--move-reread (plist-get record :id)))
      ((or 'look 'review 'dead 'stopped)
       (techo-sync--stop (plist-get record :id)
                         (if (techo-sync--status-step-p record)
                             (techo-sync--status-stop-words record (plist-get record :move) nil)
                           (techo-sync--move-stop-words record (plist-get record :move) nil)))))))

(defun techo-sync--move-reread (id)
  "Have node ID's upload read its node and decide again, its move read after a 412.
Its move met a 412, or a replay past the revision it was sent on, and
the queue table took it to `read' (slice M3b4a): the step that met it
calls this at once (slice M3b4b), and so does a resume of a Note an
earlier build stopped there.  The upload reads the head, as after a
412 of its own (`checking'), and Decide merges the latest save, its
TECHO_PARENT among it, from the base the move was sent on, or, for a
replay past, the base our move made at the revision it gave.  No row
of the tables hands over so: the shell puts the move record back at
rest (`techo-queue-note-move-rest'), the move the save asks for worked
out again once the upload rests on the head, and the upload in
`checking', its request the latest save as if sent on that base, as a
hand-off is carried on (slice M3b3b), under a request ID never sent
\(slice M3b4b): a restore learnt during the read holds that request,
and the give-up rule's lookup of it is then a true one, which the
server answers `unknown_request'.  That request keeps the parent the
Note was under before its move
\(`:move-from'), for the words of what the head shows
\(`techo-sync--move-read-words'); it goes with the request, at the
decision's rest or the next send.  What an earlier request left
\(`:outcome', `:may-have-landed', `:result') goes, as a dispatch
clears it.  A move held by a restore, or with
no true base, stays stopped, in words (`techo-sync--move-rereadable-p').
A Task command's is read the same way (slice M3c7,
`techo-sync--command-reread').  In the event open."
  (let* ((record (techo-sync-record id))
         (move (plist-get record :move))
         (true (plist-get move :true-base))
         (base (plist-get record :base)))
    (cond
     ((not (techo-sync--move-rereadable-p move))
      (techo-sync--stop id (if (techo-sync--status-step-p record)
                               (techo-sync--status-stop-words record move nil)
                             (techo-sync--move-stop-words record move nil))))
     ((techo-sync--status-step-p record) (techo-sync--command-reread id))
     (t
      (let ((from (plist-get base :parent))
            (base (thread-first (copy-sequence base)
                                (plist-put :revision (plist-get true :revision))
                                (plist-put :parent (plist-get true :parent)))))
        (techo-store-put-record
         techo-sync--store id
         (thread-first (copy-sequence record)
                       (plist-put :move (let ((rest (techo-queue-note-move-rest move)))
                                          (and (plist-get rest :given-up) rest)))
                       (plist-put :base base)
                       (plist-put :outcome nil)
                       (plist-put :may-have-landed nil)
                       (plist-put :result nil)
                       (plist-put :state 'checking)
                       (plist-put :sends 0)
                       (plist-put :attempt (list :value (plist-get record :save)
                                                 :rid (techo-sync-uuid)
                                                 :if-match (plist-get base :revision)
                                                 :hash (plist-get record :hash)
                                                 :mark (plist-get record :base-mark)
                                                 :was base :move-from from))))
        (techo-sync--log 'step "%s: its move met a newer version; the server's is read and \
decided again" (techo-sync--name record)))))))

;;;###autoload
(defun techo-sync-resolve (file &optional theirs position)
  "Resolve the review of FILE's Note: keep the file, or, THEIRS, the server's.
Keep it, as it is on disk: the Note rests on the server's version the
review was decided on, and the file is a local edit to send on top
of it (`techo-sync-resolved'), in one commit; then the next dispatch
sends it.  With a prefix argument, THEIRS: that server version is
written into the file, and an open buffer, as a feed write is
\(`techo-sync--write-target'), and nothing is sent; what holds a feed
write, such as unsaved edits, leaves the review as it was, saying
why.  A review `parent', both devices having moved the Note, is
resolved on its parent alone, the text merged either way
\(`techo-sync--resolve-parent', slice M3b4b): keeping the file keeps
its TECHO_PARENT and sends the move; THEIRS writes the server's parent
into it and drops the move.  A review `status', both devices having
changed a Task's status, is resolved on its status alone, the same way
\(`techo-sync--resolve-status', slice M3c7): keeping the file keeps its
keyword and sends its command; THEIRS writes the server's status into
its keyword, and no command goes.  Either way nothing is changed when the
command refuses (`techo-sync-resolve-problem'), and the person is
told why.  During the client-wide wait the server is tried now, with
one request (`techo-sync--ask-now').  When no store opens, return why
\(`techo-sync--command').
In a Task file it takes the Task at POSITION, point when interactive
\(`techo-sync--node-at', slice M3c4)."
  (interactive (list (or (buffer-file-name)
                         (user-error "Techo: this buffer visits no file"))
                     current-prefix-arg
                     (point)))
  (techo-sync--command-now
   (lambda ()
     (techo-sync--open)
     ;; A Note in its local trash, named by its old name (slice M2d1).
     (setq file (techo-sync--note-file file))
     (let ((record (techo-sync--node-at file)))
       (cond ((null record)
              (techo-sync--log 'user "%s is not synced: there is nothing to resolve"
                               (file-name-nondirectory file)))
             ((eq (plist-get (techo-sync-review-of record) :kind) 'parent)
              (techo-sync--resolve-parent file theirs))
             ;; Both sides changed a Task's status (slice M3c7).
             ((eq (plist-get (techo-sync-review-of record) :kind) 'status)
              (techo-sync--resolve-status file theirs))
             (theirs (techo-sync--take-theirs file))
             (t (techo-sync--keep-mine file))))) position))

(defun techo-sync--resolve-read (record &optional file)
  "Return RECORD's node read from FILE, or nil when it cannot be read.
As `techo-sync--node-read' gives it; FILE nil is RECORD's own."
  (let ((file (or file (plist-get record :file))))
    (and (file-readable-p file)
         (condition-case nil (techo-sync--node-read record file) (error nil)))))

(defun techo-sync--modified-p (file)
  "Return non-nil when a buffer visiting FILE has unsaved edits."
  (and (cl-some #'buffer-modified-p (techo-note-buffers file)) t))

(defun techo-sync--keep-mine (file)
  "Resolve the review of FILE's Note by keeping the file: one event.
The file is read once, judged (`techo-sync-resolve-problem') and the
record resolved on that text (`techo-sync-resolved'); it commits with
the dispatch it falls due, and the write goes once that commits.  A
Note resolved onto a version in the server's trash keeps its edit,
held (`techo-sync-held'), unless the server holds a revision past that
version no item showed in the trash: the resolve then sends the edit,
as a save would (`techo-sync--released', slice M3a4).  A Task's status
is rebased as Decide rebases it (`techo-sync--keep-status', the review
of slice M3c7): a keyword showing the status last agreed with the
server takes the server's first, written into its heading by the
guarded write (`techo-sync--keep-takes-status'), so no command goes;
one the person changed goes as its command after the file; both having
changed it, the review becomes the review `status'
\(`techo-sync--keep-meets-status').  In a review `restored' the file is
what the person wants, its status as its text: a keyword other than
the server's is kept, its command going after the file.  The person is
told once it committed, or why it was refused."
  (let* ((record (techo-sync--conflict-settled (techo-sync--node-at file)))
         (read (techo-sync--resolve-read record file))
         (review (techo-sync-review-of record))
         (value (and (plist-get read :text) (not (plist-get read :refused))
                     (plist-get (techo-sync--node-project record (plist-get read :text)) :value)))
         (status (and record value
                      (techo-sync--keep-status record value (plist-get review :node)
                                               (eq (plist-get review :kind) 'restored))))
         (problem (and (memq status '(take third))
                       (techo-sync-resolve-problem
                        record read nil (techo-sync--modified-p file)
                        (plist-get (techo-store-sync techo-sync--store) :synced)
                        (not (techo-sync--there-p file)))))
         (why (or problem
                  (and (eq status 'take) (techo-sync--keep-takes-status record read value)))))
    (cond
     (why (techo-sync--log 'user "%s" why))
     ((eq status 'third)
      (techo-sync--event (lambda () (techo-sync--keep-meets-status (plist-get record :id) value))))
     (t (techo-sync--keep-mine-1
         file (and (eq status 'take)
                   (cons (or (car (techo-sync--finished value)) "TODO")
                         (or (alist-get 'status (plist-get (plist-get review :node) :props))
                             "TODO"))))))))

(defun techo-sync--keep-takes-status (record read value)
  "Write RECORD's review's status into its Task's keyword; or say why not.
READ is RECORD's file as `techo-sync--node-read' gives it, VALUE its
projection.  The person keeps the file in a review, and its keyword
shows a status they did not change, the base's, while the server's
version shows another (`techo-sync--keep-status', `take'): that status
is the server's, as Decide's rebase takes it.  Written as a review
`status' taken is (`techo-sync--resolve-status'): only the keyword,
the file judged first (`techo-sync--status-resolve-problem'), by the
worker's write, a buffer visiting it taking it too, outside any event.
The base the keep then rests on holds that status, so the keyword is
never read as the person's change, a restore since or not (the review
of slice M3c7).  Return the words of why nothing was written, or nil."
  (let* ((file (plist-get record :file))
         (node (plist-get (techo-sync-review-of record) :node))
         (problem (techo-sync--status-resolve-problem record read value t))
         (new (and (not problem) (techo-sync--node-inject record (plist-get read :text)
                                                          (techo-sync--with-status value node))))
         (why (or problem
                  (and (techo-sync--keyword-refusal-p new)
                       (techo-sync--keyword-words new node "resolve again"))
                  (plist-get new :refused)
                  (condition-case failure
                      (progn
                        (techo-sync--check-lock)
                        (techo-sync--node-write record file (car (techo-note-buffers file))
                                                (plist-get new :text) read)
                        nil)
                    ;; Renamed, its directory not synced: the file holds the keyword.
                    (techo-note-not-synced nil)
                    (techo-note-error (error-message-string failure))))))
    (and why (format "%s's review was not resolved: %s; nothing was changed"
                     (techo-sync--name record) why))))

(defun techo-sync--keep-meets-status (id value)
  "Turn node ID's review into the review `status': a keep met a third status.
VALUE is the Task as its file reads.  Its keyword shows a status the
person changed, the server's version another, neither its base's
\(`techo-sync--keep-status', `third'): as after a 412 (slice M3c7), the
person chooses, before the rest of the review is decided again.  The
upload rests, as in a review `status' (`techo-sync--status-review'),
its review that version's, the words naming both statuses, with the
choice of a review `parent' its request carried
\(`techo-sync--choice-kept').  Nothing is sent or written.  The review
of slice M3c7.  In the event open."
  (let* ((record (techo-sync-record id))
         (review (techo-sync-review-of record))
         (node (plist-get review :node))
         (words (techo-sync--status-review-words (plist-put (copy-sequence record) :save value)
                                                 node)))
    (techo-store-put-record
     techo-sync--store id
     (thread-first (copy-sequence record)
                   (plist-put :state 'idle)
                   (plist-put :attempt nil)
                   (plist-put :head nil)
                   (plist-put :outcome nil)
                   (plist-put :may-have-landed nil)
                   (plist-put :result nil)
                   (plist-put :sends 0)
                   (plist-put :review (techo-sync--choice-kept
                                       (list :reason 'status :revision (plist-get node :revision)
                                             :words words :node node
                                             :mark (plist-get review :mark))
                                       (plist-get record :attempt) :parents))))
    (techo-sync--log 'user "%s is not resolved yet: both sides changed its status, so it is in \
review of its status first: %s" (techo-sync--name record) words)))

(defun techo-sync--keep-mine-1 (file taken)
  "Resolve FILE's review keeping the file, in one event (`techo-sync--keep-mine').
TAKEN, (MINE . THERE), when the keep wrote the server's status, THERE,
into the Task's keyword first, over MINE, the status last agreed."
  (let ((said (techo-sync--event
               (lambda ()
                 (let* ((record (techo-sync--conflict-settled
                                 (techo-sync--node-at file)))
                        (read (techo-sync--resolve-read record file))
                        (problem (techo-sync-resolve-problem
                                  record read nil (techo-sync--modified-p file)
                                  (plist-get (techo-store-sync techo-sync--store) :synced)
                                  (not (techo-sync--there-p file)))))
                   (if problem
                       problem
                     (let* ((resolved (techo-sync--released
                                       (techo-sync-resolved record (plist-get read :text))))
                            (released (plist-get (plist-get resolved :untrashed) :released))
                            (revision (plist-get (plist-get (techo-sync-review-of record) :node)
                                                 :revision))
                            ;; A command the file asks for goes after it (slice M3c7).
                            (command (techo-sync--status-wanted resolved)))
                       (techo-store-put-record techo-sync--store (plist-get record :id) resolved)
                       (techo-sync--pump)
                       (format "%s is resolved, keeping the file%s%s" (techo-sync--name record)
                               (cond ((and (not (techo-sync-pending-p resolved)) (not command))
                                      (format ": it holds the server's revision %s already, so \
nothing is sent" revision))
                                     ((not (techo-sync-pending-p resolved))
                                      (format ": it holds the server's revision %s already"
                                              revision))
                                     ((plist-get resolved :settle)
                                      (format ": it is sent on top of the server's revision %s \
once the Note's read since the feed started again settles it" revision))
                                     ;; Held for the trash, or sent past it (M3a4).
                                     (released
                                      (format ": the server's revision %s is in its trash, and \
the server has revision %s since, so the edit goes to the server now, merged on its version, or \
held again if the Note is still in the trash" revision
                                              (plist-get (plist-get resolved :untrashed) :revision)))
                                     ((techo-sync--trash-words resolved)
                                      (format ", its edit held: %s"
                                              (techo-sync--trash-words resolved)))
                                     (t (format ": it is sent on top of the server's revision %s"
                                                revision)))
                               ;; The status, rebased (the review of slice M3c7).
                               (cond (taken (format "; %s, and no command goes"
                                                    (techo-sync--keep-took-words
                                                     (car taken) (cdr taken) "showed")))
                                     (command
                                      (concat "; " (techo-sync--keep-sent-words
                                                    (or (car (techo-sync--finished
                                                              (plist-get resolved :save)))
                                                        "TODO"))))
                                     (t ""))))))))))
    (techo-sync--log 'user "%s" said)))

(defun techo-sync--take-theirs (file)
  "Resolve the review of FILE's Note by taking the server's version into the file.
Written as a feed write is, outside any event (`techo-sync--write-target'):
the write intent commits, then the file and an open buffer take it,
then the acknowledgement ends the review.  Held, the review stays."
  (let* ((record (techo-sync--conflict-settled (techo-sync--node-at file)))
         (problem (techo-sync-resolve-problem
                   record (techo-sync--resolve-read record file) t nil
                   (plist-get (techo-store-sync techo-sync--store) :synced)
                   (not (techo-sync--there-p file)))))
    (if problem
        (techo-sync--log 'user "%s" problem)
      (let* ((review (techo-sync-review-of record))
             (revision (plist-get (plist-get review :node) :revision)))
        (techo-sync--write-target (plist-get record :id) (plist-get review :node) nil nil
                                  (plist-get review :mark))
        (let ((after (techo-sync-record (plist-get record :id)))
              (moving (techo-sync--move-wanted record))
              (commanding (techo-sync--status-wanted record)))
          (if (plist-get after :review)
              (techo-sync--log 'user "%s stays in review, the server's revision %s not \
taken: %s.  C-u M-x techo-sync-resolve tries again" (techo-sync--name record) revision
                               (plist-get (plist-get after :behind) :why))
            (techo-sync--log 'user "%s is resolved, taking the server's revision %s into \
the file%s%s; nothing is sent" (techo-sync--name record) revision
                             ;; Its parent line the server's: the move is dropped (M3b4b).
                             (if moving
                                 (format ", its TECHO_PARENT among it, so its move %s is dropped"
                                         (techo-sync--parent-words (car moving)))
                               "")
                             ;; Its keyword the server's: the command is dropped (slice
                             ;; M3c7).
                             (if (and commanding (not (techo-sync--status-wanted after)))
                                 (format ", its keyword among it, so its %s is dropped"
                                         (car commanding))
                               ""))))))))

;;;; Promotion (slice M3c8b)

;; `techo-promote' moves a TODO subtree out of an enrolled Note into the
;; capture file, a Task file (`techo-capture-file'), and leaves an `id:'
;; link where it was (task-promotion.md, decision C8).  The text and the
;; decisions are pure (slice M3c8a: `techo-sync--promote-cut',
;; `-intent', `-decide' in the node seam); here are the store, the two
;; writes and the recovery.  The protocol, in order:
;;
;;   1. the intent, on the source Note's record (`:promotion'), is
;;      committed before any write;
;;   2. the write-start marker (`:started' on it) is committed before
;;      the capture file's first write;
;;   3. the capture file is written, made when missing, never over a
;;      file, then the Note: each by the guarded write, judged on the one
;;      read it is made from;
;;   4. one transaction finalises: the Task's record and its create;
;;      the Note's save, taken from its file, its next edit waiting for
;;      the Task's create (`:dependency', operations.md E, D9), which
;;      the subtree's removal from the server so waits for; the intent
;;      retired.  The capture file holds the text meanwhile, and no
;;      forget drops the Task while the Note waits for it (R2).
;;
;; The Note's wait follows its link (R1): a save of it without the link
;; ends it.  An abandon leaves it waiting when the link stays.
;;
;; Every step is decided again from the two files as they are
;; (`techo-sync--promotion-step'), in the command and at each recovery:
;; the store's open, each poll and a resume.  While the intent is open
;; the two nodes are reserved: the Note takes no save, no write of the
;; server's and no step (`techo-sync--may-step-p', `techo-sync--own-hold'),
;; and the Task, with no record yet, no save (`techo-sync--saved-tasks').
;; The other nodes of both files sync as usual.

;;;###autoload
(defun techo-promote (&optional position)
  "Promote the TODO at POSITION, point, out of this Note into `techo-capture-file'.
The TODO's whole subtree becomes a Task at the end of the capture file,
at the top level, and `[[id:ID][TITLE]]' stands where it was in the
Note.  The Task is made on the server, then the Note's edit goes:
never the link before its Task.  Both files are written by Techo, and
a buffer visiting either takes the change.  A capture file not enrolled
is enrolled as a Task file first, and asked about CANCELLED (decision
C7); one missing is made.  What of the TODO no longer syncs once it is
a Task, its native tags, priority, `CLOSED:' line, repeater, a range's
end or its own properties, is said: nothing of it is lost here.

Refused, with nothing written or stored: no capture file set; a buffer
of either file with unsaved edits, under another name, one of two,
read-only, not text or not UTF-8; the two names one file; a promotion
or a write of Techo's open on either; the Note not at rest, or changed
since Techo last took it; and the heading not one that can be promoted
as it stands (`techo-note-promote-cut').  A promotion a kill or a
failure cut short is carried on at the next poll, or held with words
and the ways out: `techo-sync-resume' tries it again, and
`techo-promote-abandon' drops it.  When no store opens, return why
\(`techo-sync--command')."
  (interactive (list (point)))
  (techo-sync--command-now (lambda () (techo-sync--promote position)) position))

;;;###autoload
(defun techo-promote-abandon (file)
  "Drop the promotion open out of FILE's Note, or into FILE, writing neither file.
FILE is the Note's file or the capture file the promotion writes into,
the current buffer's interactively.  The promotion's intent goes, and
the person is told where its text is now, judged byte for byte: the
TODO as it was promoted still in the Note, the link there, the Task in
the capture file as a heading not synced yet, as written or edited, or
both, so the promotion can be finished, or undone, by hand.  A Task
heading left is sent at the capture file's next save, as any managed
heading with no record is.  With a link to the Task left in the Note,
the Note's edit waits for a Task of its ID to be made, as after a
promotion, until the link is taken out (R1).  A text in neither file,
byte for byte, is kept first in a new file beside the Note,
NOTE.promoted-ID.org, never over a file, and put on the kill ring.
The Note's file is then taken as a save.  Refused, nothing dropped,
while either file is there and cannot be read as text, or the kept
file cannot be made and synced.  When no store opens, return why
\(`techo-sync--command')."
  (interactive (list (or (buffer-file-name) (user-error "Techo: this buffer visits no file"))))
  (techo-sync--command (lambda () (techo-sync--promote-abandon file))))

(defvar techo-sync--promoting nil
  "Non-nil while a promotion is carried on for the person's own command.
`techo-promote', `techo-sync-resume' or a poll the person asked for:
Emacs is then in the middle of a command only in a recursive edit, a
minibuffer or a search (`techo-sync--busy-p').  Nil for the poll
timer's, which a key sequence half typed holds, as a feed write.")

(defun techo-sync--not-promoted (words)
  "Refuse the promotion asked for, for WORDS: a user error, nothing written."
  (user-error "Techo: the TODO was not promoted: %s" words))

(defun techo-sync--capture-truename ()
  "Return the truename of `techo-capture-file', or refuse: it is not set."
  (if (and (stringp techo-capture-file) (not (equal techo-capture-file "")))
      (file-truename (expand-file-name techo-capture-file))
    (techo-sync--not-promoted (techo-sync--not-promoted-words 'no-capture))))

(defun techo-sync--promotions ()
  "Return each promotion open in the store: (ID . INTENT), ID its Note's.
In the store's order."
  (cl-loop for id in (techo-store-ids techo-sync--store)
           for intent = (plist-get (techo-sync-record id) :promotion)
           when intent collect (cons id intent)))

(defun techo-sync--one-file-p (a b)
  "Return non-nil when A and B name one file: one truename, or one inode.
One inode on one device: a symbolic link and a second hard link alike,
as B4 found."
  (let ((x (file-truename a)) (y (file-truename b)))
    (or (equal x y)
        (let ((ax (file-attributes x)) (ay (file-attributes y)))
          (and ax ay (equal (file-attribute-file-identifier ax)
                            (file-attribute-file-identifier ay)))))))

(defun techo-sync--not-promoted-words (reason &optional a b)
  "Return why a promotion is refused for REASON, in words; A and B what it names.
The command's own reasons: `no-capture', `in-task-file', `not-enrolled',
`not-synced', `same-file', `capture-a-note' and `capture-a-trash' (A
the capture file's name), `capture-dir' (A its directory),
`unreadable' (A a file's name, B why), `open-here', `open-there' (A
the capture file's name), `write-open' (A a name, B the write's
words), `id-synced' and `id-promoted' (A the ID), and `changed'.  And
each of `techo-note-promote-cut''s refusals, A its detail.  Pure."
  (pcase reason
    ('no-capture "no capture file is set: set techo-capture-file to the Task file promoted \
TODOs go to")
    ('in-task-file "this is a Task file: a TODO is promoted out of a Note")
    ('not-enrolled "this file is not enrolled: a TODO is promoted out of a Note Techo syncs")
    ('not-synced "this Note is not synced yet: save it, then promote")
    ('same-file (format "the capture file, %s, is this Note's own file under another name: set \
techo-capture-file to another file" a))
    ('capture-a-note (format "the capture file, %s, is enrolled as a Note: a TODO goes to a Task \
file; set techo-capture-file to one" a))
    ('capture-a-trash (format "the capture file, %s, holds a trashed Note's text: set \
techo-capture-file to another file" a))
    ('capture-dir (format "the capture file's directory, %s, does not exist: make it, or set \
techo-capture-file to another file" a))
    ('unreadable (format "%s cannot be read as text (%s): nothing was written" a b))
    ('open-here "a promotion out of this Note is open already: M-x techo-sync-resume carries it \
on, M-x techo-promote-abandon drops it")
    ('open-there (format "a promotion into %s is open already: finish it first, or drop it with \
M-x techo-promote-abandon in %s" a a))
    ('write-open (format "%s: %s" a b))
    ('id-synced (format "the TODO's ID, %s, is a synced node's already: give the TODO another \
ID, or take its ID line out" a))
    ('id-promoted (format "the TODO's ID, %s, is a Task another promotion is making: finish \
that first" a))
    ('changed "this Note changed while the promotion was made ready: try again")
    ('not-a-task-file "the capture file has a Techo drawer of its own, as a Note's: a Task \
file has none")
    ;; `techo-note-promote-cut''s refusals (slice M3c8a).
    ('not-a-subtree "point is in no heading: put it in the TODO's heading, or under it")
    ('already-managed "this heading is synced already, as a node of its own")
    ('nested-managed "this heading holds a synced node, or is inside one")
    ('no-keyword "this heading has no TODO keyword: only a heading still to do is promoted")
    ('not-todo (format "this heading is %s, not still to do: only a heading still to do is \
promoted" a))
    ('not-a-note (format "this file is not a Note this build syncs (%s)" a))
    ('outside-slice "this heading has a TECHO_PARENT: a promoted Task is made at the top \
level; take the line out, promote it, then file the Task")
    ('id-taken (format "its ID, %s, is in the Note or the capture file already: give the TODO \
another ID" a))
    ('link-taken (format "a line of the Note is the link the TODO would leave already (%s): \
change that line first" a))
    ('id-not-v7 "its ID is no version 7 UUID, which this build syncs: take the ID line out, and \
a new one is given")
    ('unrepresentable
     (pcase a
       (:link "its title would not read back as the link's: change the title")
       (:link-joins "the link would join what is above it (a list, a footnote, a name or \
caption): put a blank line above the heading")
       (:file-setting "it holds a line Org reads for its whole file (#+...): take it out first")
       (:local-in-task "a line of it would stop syncing in the Task (a log or a drawer): \
change it first")
       (:local-in-note "a line of it that stays on this device in the Note would be sent from \
the Task: change it first")
       (:capture "it would read otherwise in the capture file, by that file's TODO keywords or \
drawer settings: make them read it the same")
       (:sibling "the Task at the end of the capture file would read otherwise with it after: \
end that Task with a blank line")
       (:not-one-node "it would not be one Task of its own at the end of the capture file")
       (_ "the Note without it would read otherwise")))
    (_ (format "%s %s" reason (or a "")))))

(defun techo-sync--made-local-words (made)
  "Return what of a promoted TODO no longer syncs, MADE, in words; or nil.
MADE is the cut's `:made-local' (`techo-note-promote-cut'): in a Note
those parts were body; in a Task they are this device's own (F1)."
  (when made
    (let ((parts (mapcar (lambda (part)
                           (pcase part
                             ('tags "its native tags")
                             ('priority "its priority")
                             ('closed "its CLOSED: line")
                             ('repeater "its repeater or warning")
                             ('range "the end of its time range")
                             ('properties "its own properties")
                             (_ (symbol-name part))))
                         made)))
      (format "as a Task, %s stay%s on this device and no longer sync; nothing of it is lost here"
              (if (cdr parts)
                  (concat (string-join (butlast parts) ", ") " and " (car (last parts)))
                (car parts))
              (if (cdr parts) "" "s")))))

(defun techo-sync--promote-source (file)
  "Return the record of FILE's Note, which a TODO is promoted out of; or refuse.
FILE is the current buffer's: enrolled as a Note, not a Task file, and
synced, its record made by a save."
  (let ((record (techo-sync--record-of-file file)))
    (cond ((techo-sync--task-file-p file)
           (techo-sync--not-promoted (techo-sync--not-promoted-words 'in-task-file)))
          ((not (techo-sync--enrolled-p (file-truename file)))
           (techo-sync--not-promoted (techo-sync--not-promoted-words 'not-enrolled)))
          ((null record) (techo-sync--not-promoted (techo-sync--not-promoted-words 'not-synced)))
          (t record))))

(defun techo-sync--promote-buffers-problem (file text)
  "Return why the buffers visiting FILE keep a promotion's write out of it, or nil.
TEXT is what FILE holds, \"\" when it is missing.  As for a write of
the server's version (`techo-sync--judge-buffers'): unsaved edits, a
buffer under another name, two buffers, one not text, one read-only,
one holding other text than TEXT; and one read in a coding system that
does not decode UTF-8 (item 24).  And Emacs in the middle of a
command, as `techo-sync--busy-p' judges it, for the person's own
command when `techo-sync--promoting' says so."
  (let* ((buffers (techo-note-buffers file))
         (other (seq-find (lambda (facts) (plist-get facts :other-coding))
                          (mapcar #'techo-sync--buffer-facts buffers))))
    (or (techo-sync--judge-buffers file buffers text (techo-sync--busy-p techo-sync--promoting))
        (and other (format "%s is open in buffer %s, read as %s, which is not UTF-8: close it, \
then poll again" (file-name-nondirectory file) (plist-get other :name)
(plist-get other :other-coding)))
        ;; A file made by `techo-note-create' leaves such a buffer stale:
        ;; its save would put its text over the Task.
        (and buffers (not (techo-sync--there-p file))
             (format "%s is open in a buffer, but not on disk yet: close the buffer, then poll \
again" (file-name-nondirectory file))))))

(defun techo-sync--promote-write-problem (file text)
  "Return why a promotion's write may not go into FILE now, TEXT its text; or nil.
TEXT is \"\" for a file missing.  Every check a worker's write makes
of a file: its buffers (`techo-sync--promote-buffers-problem', which
asks `techo-sync--judge-buffers' as the feed's write does, and adds
the coding and a buffer of a file not made yet), then what blocks the
write and an auto-save file newer than it (`techo-sync--write-blocked',
J10); for a file missing, its directory not writable.  Asked of both
files before anything is stored, and again before each write, before
the write-start marker: a write that cannot go never leaves the marker
set with no Task written, which recovery could only review."
  (or (techo-sync--promote-buffers-problem file text)
      (techo-sync--write-blocked
       file (if (techo-sync--there-p file)
                (techo-note-blocked file)
              (and (not (file-writable-p (file-name-directory file))) 'directory-unwritable)))))

(defun techo-sync--promote-note-problem (record text)
  "Return why RECORD's Note may not be promoted out of now, in words; or nil.
TEXT is its file's text.  Allowed: a create not answered yet, queued
or out (A11), whose save then folds into it or follows it; or an
upload at rest, `idle', with no request out or owed and no move under
way, its latest save sent or not: an edit queued is taken with the
promotion's, as one (task-promotion.md, the hooks probe's resume).
And its file's bytes are those its record last took: else a save was
cut short, or the file changed outside Emacs.  Refused: a Note held
\(`techo-sync--own-hold'), in review, waiting, to settle, in the
server's trash or gone, or in any other state; and one whose edit
still waits for a Task promoted out of it before (`:dependency'), for
the wait names one Task."
  (let ((name (techo-sync--name record))
        (machine (plist-get record :machine)) (state (plist-get record :state))
        (hold (techo-sync--own-hold record)))
    (cond
     (hold (format "%s cannot take it now: %s" name hold))
     ((plist-get record :review) (format "%s is in review: resolve it first, with M-x \
techo-sync-resolve" name))
     ((plist-get record :waiting) (format "%s waits: M-x techo-sync-resume first" name))
     ((plist-get record :settle) (format "%s is to be read again since the feed started again: \
poll first" name))
     ((or (plist-get record :trash) (plist-get record :gone) (plist-get record :purged)
          (equal (plist-get (plist-get record :base) :state) "trashed"))
      (format "%s is in the server's trash, or gone from the server" name))
     ((and (eq machine 'create) (not (memq state '(queued creating))))
      (format "%s's create is %s, not queued or sent: M-x techo-sync-resume, or a poll, first"
              name state))
     ((and (not (eq machine 'create))
           (or (not (eq state 'idle)) (plist-get record :in-flight) (plist-get record :owed)
               (techo-sync--move-busy-p record)))
      (format "%s has a request out or not settled (%s): poll, then promote again" name state))
     ;; One wait at a time (`:dependency' names one Task): a second
     ;; promotion's could let the edit go before the first Task is made.
     ((plist-get record :dependency)
      (format "%s's edit still waits for the create of the Task promoted out of it before: \
promote again once that is answered" name))
     ((not (equal (techo-sync--node-hash record text) (plist-get record :hash)))
      (format "%s changed since Techo last took it: save it, then promote again" name)))))

(defun techo-sync--promote-problem (file capture record note target)
  "Return why no TODO is promoted out of FILE's Note into CAPTURE now; or nil.
RECORD is the Note's; NOTE and TARGET the two files as
`techo-sync--promote-read' read them; CAPTURE a truename.  See
`techo-promote'."
  (let ((capture-name (file-name-nondirectory capture)))
    (cond
     ((techo-sync--one-file-p file capture)
      (techo-sync--not-promoted-words 'same-file capture-name))
     ((and (techo-sync--enrolled-p capture) (not (techo-sync--task-file-p capture)))
      (techo-sync--not-promoted-words 'capture-a-note capture-name))
     ((techo-sync--trash-claimer capture)
      (techo-sync--not-promoted-words 'capture-a-trash capture-name))
     ((and (plist-get target :missing) (not (file-directory-p (file-name-directory capture))))
      (techo-sync--not-promoted-words 'capture-dir (file-name-directory capture)))
     ((or (plist-get note :refused) (plist-get note :missing))
      (techo-sync--not-promoted-words 'unreadable (file-name-nondirectory file)
                                      (or (plist-get note :detail) (plist-get note :refused)
                                          "it is gone")))
     ((plist-get target :refused)
      (techo-sync--not-promoted-words 'unreadable capture-name (plist-get target :detail)))
     ((plist-get record :promotion) (techo-sync--not-promoted-words 'open-here))
     ((seq-find (lambda (open) (equal (plist-get (cdr open) :capture) capture))
                (techo-sync--promotions))
      (techo-sync--not-promoted-words 'open-there capture-name))
     ((plist-get record :intent)
      (techo-sync--not-promoted-words 'write-open (techo-sync--name record)
                                      (techo-sync--intent-words record)))
     ((seq-find (lambda (other) (plist-get other :intent)) (techo-sync--records-of-file capture))
      (let ((other (seq-find (lambda (other) (plist-get other :intent))
                             (techo-sync--records-of-file capture))))
        (techo-sync--not-promoted-words 'write-open (techo-sync--name other)
                                        (techo-sync--intent-words other))))
     ((techo-sync--promote-write-problem file (plist-get note :text)))
     ((techo-sync--promote-write-problem capture (or (plist-get target :text) "")))
     ((techo-sync--promote-note-problem record (plist-get note :text))))))

(defun techo-sync--promote-ask (capture text)
  "Return how CAPTURE, TEXT its text or nil, is enrolled first, or nil.
Nil when it need not be, a Task file already.  Else `yes' or `no',
F9's answer, asked now when none of its done keywords shows won't-do
\(decision C7); or `none' when it is not asked."
  (unless (techo-sync--task-file-p capture)
    (let ((keyword (car (default-value 'techo-wontdo-keywords))))
      (cond ((or (null keyword) (techo-sync--wontdo-shown-p (or text ""))) 'none)
            ((y-or-n-p (techo-sync--wontdo-words capture keyword)) 'yes)
            (t 'no)))))

(defun techo-sync--promote-judged (file capture record start &optional enrol)
  "Judge and cut the promotion of the TODO at START of FILE's Note into CAPTURE.
RECORD is the Note's.  Refused with words (`techo-sync--not-promoted')
for any cause `techo-sync--promote-problem' names, or a refusal of the
cut; else return (:cut CUT :answer ANSWER).  CUT is made on the two
files as read here, once: with ENROL and CAPTURE not a Task file yet,
on its text as enrolment will leave it, F9's question asked first
\(ANSWER, `techo-sync--promote-ask').  The Task's ID is a new one, or
the TODO's own, and no record or open promotion may hold it."
  (let* ((note (techo-sync--promote-read file))
         (target (techo-sync--promote-read capture))
         (problem (techo-sync--promote-problem file capture record note target)))
    (when problem (techo-sync--not-promoted problem))
    (let* ((answer (and enrol (techo-sync--promote-ask capture (plist-get target :text))))
           (wontdo (and (eq answer 'yes)
                        (techo-sync--wontdo-text (or (plist-get target :text) "")
                                                 (car (default-value 'techo-wontdo-keywords)))))
           (cut (techo-sync--promote-cut (plist-get note :text) start
                                         (if wontdo (plist-get wontdo :text) (plist-get target :text))
                                         (techo-sync--new-uuid)))
           (id (plist-get cut :task-id)))
      (when (plist-get wontdo :refused)
        (techo-sync--not-promoted (format "the capture file's #+TODO line cannot take %s: %s"
                                          (car (default-value 'techo-wontdo-keywords))
                                          (plist-get wontdo :refused))))
      (when (plist-get cut :refused)
        (techo-sync--not-promoted (techo-sync--not-promoted-words (plist-get cut :refused)
                                                                  (plist-get cut :detail))))
      (when (techo-sync-record id)
        (techo-sync--not-promoted (techo-sync--not-promoted-words 'id-synced id)))
      (when (seq-find (lambda (open) (equal (plist-get (cdr open) :task-id) id))
                      (techo-sync--promotions))
        (techo-sync--not-promoted (techo-sync--not-promoted-words 'id-promoted id)))
      (list :cut cut :answer answer))))

(defun techo-sync--promote-enrol (capture answer)
  "Enrol CAPTURE as a Task file, F9's question answered ANSWER already.
By M3c4's code (`techo-sync--enrol-tasks'), in a buffer visiting it,
widened: its own, or one made for it and killed after.  F9's line,
for ANSWER `yes', is the person's edit their command made: the buffer
is saved.  Then a file there is taken as a save, as at its enrolment
\(A2): a heading of it managed already goes now."
  (let* ((live (car (techo-note-buffers capture)))
         (buffer (or live (find-file-noselect capture)))
         (saved nil))
    (unwind-protect
        (with-current-buffer buffer
          (save-restriction
            (widen)
            (techo-sync--enrol-tasks t (if (eq answer 'yes) 'yes 'no)))
          (when (buffer-modified-p)
            ;; Its save hook takes the save.
            (let ((make-backup-files nil)) (save-buffer))
            (setq saved t)))
      (unless live
        ;; Made here, holding nothing of the person's that is not saved.
        (with-current-buffer buffer (set-buffer-modified-p nil))
        (kill-buffer buffer)))
    (techo-sync--log 'user "%s is enrolled as a Task file, for the TODOs promoted into it; %s"
                     (file-name-nondirectory capture)
                     ;; Tasks made on other devices (decision C5, slice M3c8c).
                     (techo-sync--arrivals-enrol-words (file-truename capture)))
    (when (and (not saved) (file-exists-p capture)) (techo-sync-saved capture))))

(defun techo-sync--promote (position)
  "Promote the TODO at POSITION of the current buffer's Note; see `techo-promote'.
Return how it ended, as `techo-sync--promotion-go' says."
  (techo-sync--open)
  (let* ((techo-sync--promoting t)
         (file (or (buffer-file-name) (user-error "Techo: this buffer visits no file")))
         (capture (techo-sync--capture-truename))
         (record (techo-sync--promote-source file))
         (start (save-restriction (widen) (techo-sync--heading-line-at position))))
    (unless start (techo-sync--not-promoted (techo-sync--not-promoted-words 'not-a-subtree)))
    (let* ((judged (techo-sync--promote-judged file capture record (1- start) t))
           (cut (plist-get judged :cut)))
      (when (plist-get judged :answer)
        ;; Enrolled first (decision C7), then judged and cut again on the
        ;; files as enrolment left them.
        (techo-sync--promote-enrol capture (plist-get judged :answer))
        (setq record (techo-sync-record (plist-get record :id))
              cut (plist-get (techo-sync--promote-judged file capture record (1- start)) :cut)))
      (techo-sync--promotion-commit (plist-get record :id)
                                    (techo-sync--promote-intent cut capture)
                                    (plist-get record :hash))
      (let ((ended (techo-sync--promotion-go (plist-get record :id) t))
            (local (techo-sync--made-local-words (plist-get cut :made-local))))
        (when (eq ended 'done)
          (techo-sync--log 'user "%s: \"%s\" is a Task in %s now, and a link to it stands where \
it was%s" (techo-sync--name record) (plist-get cut :title) (file-name-nondirectory capture)
(if local (concat "; " local) "")))
        (techo-sync--pump)
        ended))))

(defun techo-sync--promotion-commit (id intent hash)
  "Commit INTENT on node ID's record, its Note's bytes hashing to HASH: step 1.
Before any write.  One event, in which the record is judged again: a
promotion or a write intent open on it, or its bytes another save's
since, refuse it, and nothing is stored."
  (techo-sync--event
   (lambda ()
     (let ((record (techo-sync-record id)))
       (when (or (null record) (plist-get record :promotion) (plist-get record :intent)
                 (not (equal (plist-get record :hash) hash)))
         (techo-sync--not-promoted (techo-sync--not-promoted-words 'changed)))
       (techo-store-put-record techo-sync--store id (plist-put record :promotion intent))))))

(defun techo-sync--promotion-go (id &optional told)
  "Carry node ID's open promotion on, step by step, as far as it can go now.
Each step is decided from the two files as they are then
\(`techo-sync--promotion-step').  Return how it ended: `done',
`retired', `review', `held', or nil when none is open.  An error in a
step holds it, told, for the next poll.  TOLD non-nil: the person
asked, by the command or a resume, and a hold or a review is said
again."
  (let ((ended nil) (steps 0)
        (techo-sync--promoting (or told techo-sync--promoting
                                   (memq this-command '(techo-sync-poll techo-sync-push)))))
    (while (and (null ended) (< steps 6))
      (setq steps (1+ steps)
            ended (condition-case problem
                      (techo-sync--promotion-step id told)
                    (techo-sync-not-open (signal (car problem) (cdr problem)))
                    (error (techo-sync--promotion-held
                            id (format "an error carrying it on: %s; the next poll tries again"
                                       (error-message-string problem))
                            told)))))
    (if (eq ended 'gone) nil (or ended 'held))))

(defun techo-sync--promotion-step (id told)
  "Take the next step of node ID's open promotion; nil to take another after it.
Both files are read once, and the step is decided on those reads
\(`techo-sync--promote-decide'), and made from them: the capture file
written (`techo-sync--capture-append'), the Note written, the
finalisation, the intent retired, or a review.  A file that cannot be
read holds it.  Return `gone' when none is open, else as
`techo-sync--promotion-go' says.  TOLD as that takes it."
  (let* ((record (techo-sync-record id))
         (intent (plist-get record :promotion)))
    (if (null intent)
        'gone
      (techo-sync--check-lock)
      (let* ((file (plist-get record :file))
             (capture (plist-get intent :capture))
             (note (techo-sync--promote-read file))
             (target (techo-sync--promote-read capture))
             (unread (cond ((plist-get note :refused) (cons file note))
                           ((plist-get target :refused) (cons capture target)))))
        (if unread
            (techo-sync--promotion-held
             id (techo-sync--not-promoted-words 'unreadable (file-name-nondirectory (car unread))
                                                (or (plist-get (cdr unread) :detail)
                                                    (plist-get (cdr unread) :refused)))
             told)
          (let ((next (techo-sync--promote-decide intent (plist-get note :text)
                                                  (plist-get target :text))))
            (pcase (plist-get next :step)
              ('write-target
               (let ((held (techo-sync--capture-append
                            capture target (plist-get next :text)
                            (lambda () (techo-sync--promotion-marked id intent)))))
                 (and held (techo-sync--promotion-held id held told))))
              ('write-source
               (let ((held (techo-sync--promote-write-problem file (plist-get note :text))))
                 (if held
                     (techo-sync--promotion-held id held told)
                   (techo-sync--promote-write file note (plist-get next :text))
                   nil)))
              ('finalise (techo-sync--promotion-finalise id intent note target told))
              ('retire (techo-sync--promotion-retire id intent (plist-get next :reason)
                                                     (plist-get next :detail)))
              (_ (techo-sync--promotion-held
                  id (techo-sync--promotion-review-words record intent (plist-get next :reason)
                                                         (plist-get next :detail))
                  told 'review)))))))))

(defun techo-sync--capture-append (capture read text mark)
  "Make the Task file CAPTURE hold TEXT, a Task subtree put at its end.
Under an intent.  READ is CAPTURE as `techo-sync--promote-read' read
it, once, and TEXT was made from it: its text with the subtree at its
end: a promotion's (`techo-sync--promote-decide''s `write-target'),
or a Task made on another device (`techo-sync--arrival-append', slice
M3c8c).  The buffers visiting CAPTURE are
judged on READ's text first, and what blocks the worker's write
\(`techo-sync--promote-write-problem'): when either keeps the write
out, return its words, and nothing is written or marked.  Else MARK,
a function, commits the write-start marker, then the file is written
\(`techo-sync--promote-write'): made
when READ found it missing, never over a file another program put
there since; else by the guarded write, given up when the file is no
longer the version READ read.  Return nil once written.  Writes the
disk."
  (or (techo-sync--promote-write-problem capture (or (plist-get read :text) ""))
      (progn (funcall mark)
             (techo-sync--promote-write capture read text)
             nil)))

(defun techo-sync--promotion-marked (id intent)
  "Commit the write-start marker on node ID's promotion INTENT: step 2.
Before the capture file's first write: once it is committed, a Task
missing from the capture file may be the person's deletion, and
recovery reviews it, never writes it again (task-promotion.md).  The
words of a hold go with it.  One event; INTENT must be the record's."
  (techo-sync--event
   (lambda ()
     (let ((record (techo-sync-record id)))
       (unless (equal (plist-get record :promotion) intent)
         (error "The promotion out of %s changed meanwhile" (techo-sync--name record)))
       (techo-store-put-record
        techo-sync--store id
        (plist-put record :promotion (thread-first (copy-sequence intent)
                                                   (plist-put :started t)
                                                   (plist-put :held nil))))))))

(defun techo-sync--promotion-synced (id file capture)
  "Sync FILE and CAPTURE, a promotion's two files, and their directories.
Before the finalisation publishes anything (S3), as an acknowledgment
does: a kill may have cut a write after its rename, before its
directory's sync.  Return non-nil once synced; a sync that fails holds
node ID's promotion, told."
  (condition-case problem
      (let ((files (mapcar #'file-truename (list file capture))))
        (funcall techo-note-sync-function
                 (seq-uniq (append files (mapcar #'file-name-directory files))))
        t)
    (error (techo-sync--promotion-held
            id (format "its files' sync failed (%s): the next poll tries again"
                       (error-message-string problem))
            nil)
           nil)))

(defun techo-sync--promotion-finalise (id intent note target told)
  "Publish node ID's promotion INTENT, both its files written: step 4.
NOTE and TARGET are the Note's and the capture file's reads, the ones
the step was decided on.  Held, nothing published, while a buffer of
either file has unsaved edits or other text, which its save would put
back over what was written (`techo-sync--recovery-buffers-problem');
and reviewed when the Task no longer reads as the intent's value, by
the capture file's context now (`unrepresentable' `:capture'): it is
never made as something else.  Then both files are synced
\(`techo-sync--promotion-synced'), and one transaction makes the
Task's record and its create; takes the Note's save from NOTE, its
next edit waiting
for the Task's create (`:dependency'), an edit of it queued before
taken with it; and retires the intent.  Any failure in it rolls all
of it back.  Return `done', or as a hold returns.  TOLD as
`techo-sync--promotion-go' takes it."
  (let* ((record (techo-sync-record id))
         (file (plist-get record :file))
         (capture (plist-get intent :capture))
         (task-id (plist-get intent :task-id))
         (probe (list :id task-id :file capture :shape 'heading))
         (text (plist-get target :text))
         (task (plist-get (techo-sync--node-project probe text) :value))
         (projected (techo-sync--node-project record (plist-get note :text)))
         (value (plist-get projected :value))
         (held (or (techo-sync--recovery-buffers-problem file (plist-get note :text))
                   (techo-sync--recovery-buffers-problem capture text))))
    (cond
     (held (techo-sync--promotion-held id held told))
     ((not (equal task (plist-get intent :value)))
      (techo-sync--promotion-held
       id (techo-sync--promotion-review-words record intent 'unrepresentable :capture)
       told 'review))
     ((not (equal (plist-get value :id) id))
      (techo-sync--promotion-held
       id (format "%s does not read as its Note now (%s %s): change it back" (techo-sync--name record)
                  (plist-get projected :refused) (or (plist-get projected :detail) ""))
       told))
     ((not (techo-sync--promotion-synced id file capture)) 'held)
     (t
      (techo-sync--event
       (lambda ()
         (let ((now (techo-sync-record id)))
           (unless (equal (plist-get now :promotion) intent)
             (error "The promotion out of %s changed meanwhile" (techo-sync--name now)))
           (when (techo-sync-record task-id)
             (error "The Task's ID, %s, is a synced node's already" task-id))
           ;; The Task's record and its create (A2's, as a save's).
           (techo-store-put-record
            techo-sync--store task-id
            (techo-sync--prechecked
             (list :id task-id :file capture :shape 'heading
                   :context (plist-get (techo-sync--with-context (copy-sequence probe) text)
                                       :context)
                   :machine 'create :state (plist-get techo-machine-create :initial)
                   :hash (techo-sync--node-hash probe text) :sends 0)
             task))
           (techo-sync--step task-id 'capture (list :value task))
           ;; The Note's save, from its file: its next edit waits for the
           ;; Task's create (operations.md E, D9).  The intent goes with it.
           (techo-sync--save-events (thread-first (copy-sequence now)
                                                  (plist-put :promotion nil)
                                                  (plist-put :dependency task-id))
                                    value (techo-sync--node-hash now (plist-get note :text))))))
      'done))))

(defun techo-sync--promotion-held (id words told &optional ended)
  "Keep node ID's promotion open, held for WORDS; return ENDED, `held' by default.
The words go on the intent (`:held'), so whatever meets the Note says
them (`techo-sync--promotion-words'), in a commit made when they
change.  The person is told once, or again when TOLD: they asked."
  (let* ((record (techo-sync-record id))
         (intent (plist-get record :promotion))
         (line (format "%s: the promotion of \"%s\" waits: %s" (techo-sync--name record)
                       (plist-get (plist-get intent :value) :title) words)))
    (unless (or (null intent) (equal words (plist-get intent :held)))
      (techo-sync--event
       (lambda ()
         (let ((now (techo-sync-record id)))
           (when (plist-get now :promotion)
             (techo-store-put-record
              techo-sync--store id
              (plist-put now :promotion (plist-put (copy-sequence (plist-get now :promotion))
                                                   :held words))))))))
    (if told
        (techo-sync--log 'user "%s" line)
      (techo-sync--say-once (cons 'promotion id) 'user line))
    (or ended 'held)))

(defun techo-sync--promotion-review-words (record intent reason detail)
  "Return the words of a review of RECORD's promotion INTENT, for REASON, DETAIL.
As `techo-sync--promote-decide' gives them: what was found, and the
ways out.  Nothing was written."
  (let* ((name (file-name-nondirectory (plist-get record :file)))
         (capture (file-name-nondirectory (plist-get intent :capture)))
         (found
          (pcase reason
            ('target-twice (format "%s holds the Task twice (ID %s): delete one of them" capture
                                   (plist-get intent :task-id)))
            ('target-differs (format "%s holds the Task, but not as Techo wrote it: it was \
edited before it was synced" capture))
            ('target-unmarked (format "%s holds the Task already, though Techo had not begun to \
write it" capture))
            ('target-missing (format "%s does not hold the Task, and Techo had begun to write \
it: it may have been deleted" capture))
            ('source-missing (format "%s is gone" name))
            ('source-diverged (format "%s is neither as it was before the promotion nor as \
Techo wrote it" name))
            ('cut-before-target (format "%s holds the link, but %s has no Task of it" name
                                        capture))
            (_ (format "the Task would no longer read in %s as it read in %s (%s)" capture name
                       (techo-sync--not-promoted-words reason detail))))))
    (format "%s; nothing was written.  Put it right and poll, or M-x techo-sync-resume in %s; \
or M-x techo-promote-abandon there drops the promotion, to finish it by hand" found name)))

(defun techo-sync--promotion-retire (id intent rule detail)
  "Drop node ID's promotion INTENT, never begun: RULE and DETAIL say why.
Nothing was written and its marker is not set; the TODO, as the Note
holds it, no longer goes into the capture file as it read there
\(L4).  One event; the person is told."
  (techo-sync--event
   (lambda ()
     (let ((record (techo-sync-record id)))
       (when (equal (plist-get record :promotion) intent)
         (techo-store-put-record techo-sync--store id (plist-put record :promotion nil))))))
  (techo-sync--log 'user "%s: \"%s\" was not promoted, and nothing of it was written: %s"
                   (techo-sync--name (techo-sync-record id))
                   (plist-get (plist-get intent :value) :title)
                   (techo-sync--not-promoted-words rule detail))
  'retired)

(defun techo-sync--promotion-words (record)
  "Return the words for what RECORD's open promotion is doing to its Note.
The words of its hold or review (`:held'), else that it is under way."
  (let ((intent (plist-get record :promotion)))
    (or (plist-get intent :held)
        (format "\"%s\" is going into %s, and the next poll carries it on"
                (plist-get (plist-get intent :value) :title)
                (file-name-nondirectory (plist-get intent :capture))))))

(defun techo-sync--promotion-reserved (record)
  "Leave a save of RECORD's Note, which a promotion reserves, to that promotion.
Its finalisation takes the Note's file as it is then; an abandon
leaves it to the next save.  The person is told once."
  (techo-sync--say-once (cons 'promotion (plist-get record :id)) 'user
                        (format "%s was not sent: a TODO is being promoted out of it, and its \
save is taken once that is finished.  %s" (techo-sync--name record)
(techo-sync--promotion-words record))))

(defun techo-sync--promotions-recover ()
  "Carry each promotion open in the store on, from its two files as they are.
For `techo-sync--recover-intents': at the store's open and each poll,
outside any transaction.  Each says its own hold or review.  With no
promotion open nothing is done, nor the lock checked: every other path
meets a lost lock by its own guard, as before slice M3c8b.  With one, a
lost lock is as for the write intents before it: the scope's lock is
checked first, and a lock lost then or during a step ends the session
and signals (`techo-sync--check-lock', `techo-sync--promotion-go').
With the store closed already, by a lock lost before, nothing is read
or done."
  (let ((open (and techo-sync--store (techo-sync--promotions))))
    (when open
      (techo-sync--check-lock)
      (dolist (promotion open)
        (techo-sync--promotion-go (car promotion))))))

(defun techo-sync--promotion-state (intent note capture)
  "Return where INTENT's text is in NOTE and CAPTURE, its files' texts or nil.
\(:todo T :link L :tasks N): T non-nil when NOTE holds the subtree as
it was cut, at a heading, byte for byte (`techo-sync--promote-found'),
never its heading's line alone; L when NOTE links to the Task, as R1
judges a link (`techo-sync--links-to-p'); N how many of CAPTURE's
managed headings have the Task's ID (slice M3c8b's reviews).  Pure."
  (let ((found (techo-sync--promote-found intent note capture)))
    (list :todo (> (plist-get found :todo) 0)
          :link (techo-sync--links-to-p note (plist-get intent :task-id))
          :tasks (plist-get found :tasks))))

(defun techo-sync--abandon-findings (intent note capture)
  "Return what an abandon of INTENT meets in NOTE and CAPTURE, texts or nil.
\(:note WHAT :link L :capture WHAT :copies N :given-back FLAG), each
judged byte for byte (`techo-sync--promote-found').  The Note's:
`missing'; `todo', the TODO as it was cut; `twin', a TODO byte for byte
as it was cut, but the Note held two such when it was cut (the
intent's `:unique' nil), so which is which cannot be told; `edited',
neither.  L non-nil when the Note links to the Task, as R1 judges it
\(`techo-sync--links-to-p').  The capture file's: `missing'; `none', no
heading of the Task's ID; `written', one, the Task as written;
`edited', one, not as written; `several', more.  N how many of its
headings are the Task as written.  FLAG non-nil when the text stands
in neither file, byte for byte: the intent holds its only copy, which
the abandon keeps in a file (`techo-sync--keep-promoted').  Pure."
  (let* ((found (techo-sync--promote-found intent note capture))
         (todo (plist-get found :todo)) (tasks (plist-get found :tasks))
         (copies (plist-get found :written)))
    (list :note (cond ((null note) 'missing)
                      ((zerop todo) 'edited)
                      ((plist-get intent :unique) 'todo)
                      (t 'twin))
          :link (techo-sync--links-to-p note (plist-get intent :task-id))
          :capture (cond ((null capture) 'missing) ((zerop tasks) 'none) ((> tasks 1) 'several)
                         ((= copies 1) 'written) (t 'edited))
          :copies copies
          :given-back (and (zerop todo) (zerop copies)))))

(defun techo-sync--promoted-names (record intent)
  "Return the names a promotion INTENT's text may be kept under, in order.
Beside RECORD's Note: NOTE-BASENAME.promoted-SHORTID.org, SHORTID the
Task ID's last eight characters, then NOTE-BASENAME.promoted-SHORTID-2.org
to -9.  Pure."
  (let* ((file (plist-get record :file))
         (base (concat (file-name-directory file) (file-name-base file) ".promoted-"
                       (substring (plist-get intent :task-id) -8))))
    (cons (concat base ".org")
          (mapcar (lambda (n) (format "%s-%d.org" base n)) (number-sequence 2 9)))))

(defun techo-sync--promoted-text (record intent)
  "Return the text a promotion INTENT's subtree is kept as, a comment above it.
RECORD is its Note's.  Plain Org with no Techo drawer: nothing syncs
it.  The comment says what it is and when."
  (concat (format "# Techo kept this TODO, promoted out of %s into %s as \"%s\", when that \
promotion was dropped on %s: it was in neither file.\n"
                  (file-name-nondirectory (plist-get record :file))
                  (file-name-nondirectory (plist-get intent :capture))
                  (plist-get (plist-get intent :value) :title)
                  (format-time-string "%F %T"))
          (plist-get intent :subtree)))

(defun techo-sync--keep-promoted (record intent)
  "Keep RECORD's promotion INTENT's subtree in a new file beside its Note.
Its only copy, the text in neither file (slice M3c8b's second review).
Return (FILE . KEPT): FILE where it is now, KEPT non-nil when an earlier
abandon, cut short, made it already (one of `techo-sync--promoted-names'
holding a kept text ending in the subtree): no second file is made.
Else the first of those names nothing is at is made, never over a file
\(`techo-sync--keep-create'), then it and its directory synced.  A
user error, nothing dropped, when no name can take it, the write fails,
or the file is made but its sync fails: then that file is the one, and
a later abandon uses it (slice M3c8b's third review).  Writes the disk."
  (let ((subtree (plist-get intent :subtree)) (text (techo-sync--promoted-text record intent))
        (names (techo-sync--promoted-names record intent))
        (found nil) (problem nil) (unsynced nil))
    (while (and names (not (or found problem unsynced)))
      (let ((name (pop names)))
        (if (techo-sync--there-p name)
            (let ((there (plist-get (techo-sync--promote-read name) :text)))
              (when (and there (string-prefix-p "# Techo kept this TODO" there)
                         (string-suffix-p subtree there))
                (setq found (cons name t))))
          (condition-case failure
              (progn (techo-sync--keep-create name text)
                     (setq found (cons name nil)))
            (file-already-exists nil)
            ;; Made, its directory not synced: that file, no other.
            (techo-note-not-synced (setq unsynced name problem (error-message-string failure)))
            (error (setq problem (error-message-string failure)))))))
    (when found
      (condition-case failure
          (funcall techo-note-sync-function
                   (list (car found) (file-name-directory (car found))))
        (error (setq unsynced (car found) found nil
                     problem (error-message-string failure)))))
    (let ((dir (file-name-directory (plist-get record :file))))
      (cond
       (found found)
       (unsynced
        (user-error "Techo: the promotion was not dropped: the TODO's text, as it was promoted, \
in neither file, is in %s, but it could not be synced (%s): drop it again once it can be, and \
that file is used" unsynced problem))
       ((not (file-directory-p dir))
        (user-error "Techo: the promotion was not dropped: the TODO's text, as it was promoted, \
is in neither file, and the directory to keep it in, %s, is missing: make it, then drop it \
again" dir))
       (t
        (user-error "Techo: the promotion was not dropped: the TODO's text, as it was promoted, \
is in neither file, and could not be kept in a file beside %s (%s): make that directory \
writable, then drop it again" (file-name-nondirectory (plist-get record :file))
                    (or problem "every name tried is taken")))))))

(defun techo-sync--abandon-words (record intent findings &optional kept)
  "Return what the person is told when RECORD's promotion INTENT is dropped.
FINDINGS are the abandon's (`techo-sync--abandon-findings'), said as
they are: never that the TODO can be promoted again unless it stands
in the Note byte for byte, nor to delete \"the TODO\" when its twin
stands beside it.  KEPT, (FILE . AGAIN), is where a text in neither
file was kept (`techo-sync--keep-promoted')."
  (let* ((name (file-name-nondirectory (plist-get record :file)))
         (capture (file-name-nondirectory (plist-get intent :capture)))
         (note (plist-get findings :note)) (link (plist-get findings :link))
         (task (plist-get findings :capture)))
    (concat
     (mapconcat
      #'identity
      (delq nil
            (list
             (format "%s: the promotion of \"%s\" is dropped; neither file was written" name
                     (plist-get (plist-get intent :value) :title))
             (pcase note
               ('missing (format "%s is missing" name))
               ('todo (format "%s holds the TODO as it was promoted%s" name
                              (if link ", and a link to the Task" "")))
               ('twin (format "%s holds a TODO byte for byte as the promoted one%s, but it held \
two such when the promotion began: Techo cannot tell whether that is the promoted TODO or its \
twin" name (if link ", and a link to the Task" "")))
               (_ (if link
                      (format "%s holds a link to the Task, not the TODO as it was promoted" name)
                    (format "%s holds neither the TODO as it was promoted nor a link to the Task: \
it was edited since" name))))
             (pcase task
               ('missing (format "%s is missing" capture))
               ('none (format "%s holds no Task of it" capture))
               ('written (format "%s holds the Task as it was written, not synced yet: its next \
save sends it" capture))
               ('edited (format "%s holds a Task of its ID, edited since it was written, not \
synced yet: its next save sends it" capture))
               (_ (format "%s holds more than one Task of its ID, %d of them as it was written, \
none synced: keep one" capture (plist-get findings :copies))))
             (cond (kept
                    (format "The text as it was promoted, in neither file, is kept in %s%s, and \
on the kill ring: compare before you use it" (car kept) (if (cdr kept) " already" "")))
                   ((and (eq note 'todo) (not (memq task '(none missing))))
                    (format "Keep one: delete the Task from %s to undo the promotion, or the TODO \
from %s to finish it" capture name))
                   ((and (eq note 'twin) (not (memq task '(none missing))))
                    (format "Delete the Task from %s to undo the promotion; to finish it, look in \
%s first: of its two TODOs alike, Techo cannot tell which was promoted" capture name))
                   ((memq note '(todo twin)) "Promote it again when you like"))
             (and link
                  (format "%s's edit, which holds the link, waits for a Task of its ID to be made; \
or put the TODO back in %s in place of the link and save, and it goes without it" name name))))
      ".  ")
     ".")))

(defun techo-sync--promote-abandon (file)
  "Drop the promotion open out of FILE's Note, or into FILE.
See `techo-promote-abandon'.  Both files are read once, and what they
hold judged byte for byte (`techo-sync--abandon-findings').  A file
that is there and cannot be read as text refuses it, nothing dropped:
only a file not there is missing (slice M3c8b's third review).  A text in
neither file is kept in a file of its own first, and on the kill ring
\(`techo-sync--keep-promoted'): when it cannot be, nothing is dropped.
Then one event drops the intent, and leaves the Note waiting for a
Task of the intent's ID when it links to it, as R1 judges a link
\(`:dependency', `techo-sync--links-to-p'), else waiting for none; and
then the Note's file is taken as a save, so an edit saved while the
promotion reserved it goes now.  Return where its text is
\(`techo-sync--promotion-state')."
  (techo-sync--open)
  (let* ((truename (file-truename file))
         (open (seq-find (lambda (open)
                           (or (equal (plist-get (techo-sync-record (car open)) :file) truename)
                               (equal (plist-get (cdr open) :capture) truename)))
                         (techo-sync--promotions))))
    (unless open
      (user-error "Techo: no promotion is open out of %s or into it"
                  (file-name-nondirectory file)))
    (let* ((id (car open)) (intent (cdr open)) (record (techo-sync-record id))
           (note-read (techo-sync--promote-read (plist-get record :file)))
           (capture-read (techo-sync--promote-read (plist-get intent :capture)))
           ;; Missing is only a file that is not there (slice M3c8b's third review).
           (unread (cond ((plist-get note-read :refused) (cons (plist-get record :file) note-read))
                         ((plist-get capture-read :refused)
                          (cons (plist-get intent :capture) capture-read))))
           (note (plist-get note-read :text))
           (capture (plist-get capture-read :text))
           (findings (techo-sync--abandon-findings intent note capture))
           (state (techo-sync--promotion-state intent note capture))
           ;; Its only copy on disk first: the intent goes only after.
           (kept (and (not unread) (plist-get findings :given-back)
                      (techo-sync--keep-promoted record intent))))
      (when unread
        (user-error "Techo: the promotion was not dropped: %s; it is kept until that file can \
be read, then drop it again"
                    (techo-sync--not-promoted-words
                     'unreadable (file-name-nondirectory (car unread))
                     (or (plist-get (cdr unread) :detail) (plist-get (cdr unread) :refused)))))
      (techo-sync--event
       (lambda ()
         (let ((now (techo-sync-record id)))
           (when (equal (plist-get now :promotion) intent)
             (techo-store-put-record
              techo-sync--store id
              (thread-first (copy-sequence now)
                            (plist-put :promotion nil)
                            ;; A link left: it waits for its Task, as after a
                            ;; finalisation (D9), R1's link (slice M3c8b's reviews).
                            (plist-put :dependency (and (plist-get findings :link)
                                                        (plist-get intent :task-id)))))))))
      (when kept (kill-new (plist-get intent :subtree)))
      (techo-sync--log 'user "%s" (techo-sync--abandon-words record intent findings kept))
      ;; Its file as a save: what was saved while it was reserved goes now.
      (when note (techo-sync-saved (plist-get record :file)))
      state)))

(defun techo-sync--promoted-from (id)
  "Return the names of the Notes whose next edit waits for node ID's create.
Sorted.  Each a TODO was promoted out of into ID (`:dependency'), till
ID's create is applied (`techo-sync--dependency-met').  Reads the
store."
  (sort (cl-loop for other in (techo-store-ids techo-sync--store)
                 for record = (techo-sync-record other)
                 when (equal (plist-get record :dependency) id)
                 collect (techo-sync--name record))
        #'string<))

(defun techo-sync--promoted-waits (id)
  "Tell the person which Notes' edits wait for node ID's create, refused or held.
Words on both (D9): the Task's refusal is said by its caller."
  (dolist (name (techo-sync--promoted-from id))
    (techo-sync--log 'refused "%s's edit, which holds the link to the Task, waits for its create: \
nothing of it is sent till the Task is made, or till the TODO is put back in %s in place of the \
link and saved" name name)))

(defun techo-sync--linked (record text)
  "Return RECORD, its Note's file saved as TEXT, its wait for a Task kept or ended.
R1 (slice M3c8b's review): a Note's edit waits for a Task's create
\(`:dependency') only while the Note holds a link to it
\(`techo-sync--links-to-p'): the person put the TODO back in place of
the link, and the edit goes as any edit, told.  The one way out that
always works, whatever became of the Task.  Pure but for the log."
  (let ((task-id (plist-get record :dependency)))
    (if (or (null task-id) (techo-sync--links-to-p text task-id))
        record
      (techo-sync--log 'user "%s no longer holds the link to the Task promoted out of it (%s): its \
edit goes without waiting for that Task" (techo-sync--name record) task-id)
      (plist-put (copy-sequence record) :dependency nil))))

(defun techo-sync--dependency-met (id)
  "Clear each record's wait for node ID's create, now applied (`:dependency').
In the event of ID's hand-off from its create: the Notes promoted out
of into ID wait no more, and a later loss of ID orphans none of them.
Reads and writes the store."
  (dolist (other (techo-store-ids techo-sync--store))
    (let ((record (techo-sync-record other)))
      (when (equal (plist-get record :dependency) id)
        (techo-store-put-record techo-sync--store other (plist-put record :dependency nil))))))

(defun techo-sync--dependency-why (record)
  "Return why RECORD's edit waits for the Task promoted out of it, or nil.
Its replace waits while the queue says it waits on its `:dependency'
\(`techo-queue-eligible', D9).  What stands in the way of the Task's
create, first found of: with no record of it here, `unsaved', a
managed heading of its ID stands once in an enrolled Task file, and
that file's next save makes it; `twice', such headings stand more than
once (J9); `forgotten', none does (`techo-sync--task-headings'); `lost', gone
from the server, the edit orphaned; `id-changed', its heading's ID
edited; `missing', its heading gone from its Task file; `held-context',
it reads otherwise for its file's context; `conflict', its ID in two
places; `stopped'; `identity', its ID another node's on the server;
`held' for a limit (`techo-sync-precheck-hold'); `refused' by the
server; `stalled', its budget spent; `waiting', no row for it; `review',
in another review; else `pending', its create not answered yet.  None
is silent: each has its words (`techo-sync--dependency-words').  Reads
the store."
  (let* ((task-id (plist-get record :dependency))
         (view (and task-id (techo-sync--queue-view record)))
         (why (and view (eq (plist-get view :state) 'idle)
                   (cdr (techo-queue-eligible view (techo-sync--queue-context view))))))
    (when (and why (equal why task-id))
      (let ((task (techo-sync-record task-id)))
        (cond ((null task)
               (let ((headings (techo-sync--task-headings task-id)))
                 (cond ((null headings) 'forgotten)
                       ((and (null (cdr headings)) (= (cdar headings) 1)) 'unsaved)
                       (t 'twice))))
              ((or (plist-get task :purged) (plist-get task :gone)
                   (eq (techo-sync--queue-why record) 'orphaned))
               'lost)
              ;; An ID edited marks its Task missing too: the edit is the cause.
              ((plist-get task :id-changed) 'id-changed)
              ((plist-get task :missing) 'missing)
              ((plist-get task :held-context) 'held-context)
              ((plist-get task :conflict) 'conflict)
              ((plist-get task :stopped) 'stopped)
              ((techo-sync--identity-p task) 'identity)
              ((techo-sync-precheck-hold task) 'held)
              ((eq (plist-get task :state) 'refused) 'refused)
              ((eq (plist-get task :state) 'stalled) 'stalled)
              ((plist-get task :waiting) 'waiting)
              ((plist-get task :review) 'review)
              (t 'pending))))))

(defun techo-sync--task-headings (id)
  "Return where a managed heading of node ID stands: ((FILE . COUNT) ...).
In each enrolled Task file (`:task-files') that holds one, read now,
COUNT how many.  Reads the disk."
  (cl-loop for file in (techo-sync-field :task-files)
           for text = (plist-get (techo-sync--promote-read file) :text)
           for count = (and text (seq-count (lambda (node) (equal (plist-get node :id) id))
                                            (techo-sync--file-nodes text)))
           when (and count (> count 0)) collect (cons file count)))

(defun techo-sync--link-way-out (record)
  "Return R1's way out for RECORD's Note, which waits for a Task, in words.
The one that always works (slice M3c8b's review)."
  (format "or put the TODO back in %s in place of the link and save: its edit then goes \
without the Task" (file-name-nondirectory (plist-get record :file))))

(defun techo-sync--dependency-words (record)
  "Return why RECORD's edit waits for the Task promoted out of it, in words.
What is wrong with the Task, as `techo-sync--dependency-why' finds it,
the way on for it, then R1's way out (`techo-sync--link-way-out'); or
nil when the edit waits for none.  Reads the store."
  (let* ((why (techo-sync--dependency-why record))
         (task-id (plist-get record :dependency))
         (task (and why (techo-sync-record task-id)))
         (headings (and (memq why '(unsaved twice)) (techo-sync--task-headings task-id)))
         (name (if task (techo-sync--name task) task-id))
         (file (cond (task (file-name-nondirectory (plist-get task :file)))
                     (headings (file-name-nondirectory (caar headings))))))
    (and why
         (format "its edit holds the link to %s, the Task promoted out of it, and waits for its \
create, which %s; nothing of the edit was sent.  %s" name
                 (pcase why
                   ('unsaved (format "is not made yet: its heading stands in %s, not saved since"
                                     file))
                   ('twice (format "is held: %s"
                                   (if (cdr headings)
                                       (format "%s hold the same ID; neither is synced until one \
is removed or given a new ID"
                                               (string-join (mapcar (lambda (h)
                                                                      (file-name-nondirectory
                                                                       (car h)))
                                                                    headings)
                                                            " and "))
                                     (techo-sync--twice-words file task-id))))
                   ('forgotten "will not come: the Task is no longer synced here")
                   ('lost "will not come: the Task is gone from the server")
                   ('missing (format "is held: its heading is gone from %s" file))
                   ('id-changed (format "is held: its heading's ID was edited to %s"
                                        (plist-get task :id-changed)))
                   ('held-context (format "is held: it reads otherwise by %s's TODO keywords or \
drawer settings" file))
                   ('conflict "is held: its ID is in two files")
                   ('stopped (format "is stopped: %s" (plist-get task :stopped)))
                   ('identity "will not come: its ID is another node's on the server")
                   ('held (format "is held: %s" (techo-sync--limit-words
                                                 (techo-sync-precheck-hold task))))
                   ('refused "the server refused")
                   ('stalled "stalled, its budget spent")
                   ('waiting "waits, no rule taking it")
                   ('review "is in review")
                   (_ "is not answered yet"))
                 (if (eq why 'identity)
                     ;; Under R2 the Task cannot take a new ID while the Note
                     ;; waits for it: R1's way out comes first.
                     (format "Put the TODO back in %s in place of the link and save: its edit then \
goes without the Task; then M-x techo-sync-forget at the Task's heading gives it a new ID, and \
its file's next save sends it as a new Task" (file-name-nondirectory (plist-get record :file)))
                   (format
                    "%s, %s"
                 (pcase why
                   ('unsaved (format "It goes at %s's next save" file))
                   ('twice "Remove one, or give it a new ID, and save")
                   ((or 'forgotten 'lost) "Make the Task again from its text")
                   ('missing (format "Put its heading back in %s and save" file))
                   ('id-changed "Put its ID back and save")
                   ('held-context "Change that line back, or save an edit of the Task")
                   ('conflict "Keep one of the two and save")
                   ((or 'stopped 'stalled 'waiting) "M-x techo-sync-resume at its heading")
                   ('review "M-x techo-sync-resolve at its heading")
                   ('held "Bring the Task within the limit and save it")
                   ('refused "Change the Task and save it, or M-x techo-sync-retry at its heading")
                   (_ "It goes once that create is answered"))
                 (techo-sync--link-way-out record)))))))

;;;; A Task made on another device (slice M3c8c)

;; A feed item for a Task this device holds no record of, not in the
;; server's trash, is appended to the capture file, `techo-capture-file',
;; once it is an enrolled Task file (the owner's C5(i) = B).  One store
;; event makes the Task's record, its heading not yet written, with an
;; arrival intent on it (`:intent', `:arrival'): the subtree to append.
;; The write-start marker (`:started') commits just before the capture
;; file's write (`techo-sync--capture-append'), then the append, then the
;; acknowledgment (`techo-sync--acknowledge').  Recovery decides from the
;; capture file as it is (`techo-sync--arrival-decide').  A Task that
;; cannot arrive now waits in the store's `:arrivals', each poll judging
;; it again, and is read once it can.

(defconst techo-sync--arrivals-bound 100
  "How many Tasks made on other devices the store keeps waiting at most.
Past it, a Task made elsewhere is not remembered: it arrives when it
next changes on another device.")

(defun techo-sync--arrival-p (node)
  "Return non-nil when NODE, an item's or a read's, is a Task that may arrive.
Of kind `task', its content Org (`techo-sync--foreign-p'), and not in
the server's trash; nil for a node deleted.  Pure."
  (and node (equal (plist-get node :kind) "task") (not (techo-sync--foreign-p node))
       (not (equal (plist-get node :state) "trashed"))))

(defun techo-sync--arriving-p (record)
  "Return non-nil when RECORD's Task is arriving: its arrival not acknowledged.
Its record was made with an arrival intent (`:intent' `:arrival'),
which holds it: nothing of it steps, no save of its file takes it, and
no feed write goes into it, till its recovery decides it.  Pure."
  (and (plist-get (plist-get record :intent) :arrival) t))

(defun techo-sync--arrival-capture (&optional own)
  "Return the capture file a Task made elsewhere would take now, and its hold.
A plist: `:file', the truename of `techo-capture-file' when it is an
enrolled Task file, else `:none' t; `:read', that file read once
\(`techo-sync--promote-read'); `:hold', why nothing goes into it now, or
nil (`techo-sync--arrival-hold').  OWN, an arriving Task's ID, is not
its own hold.  Reads the store and the disk."
  (let* ((name (and (stringp techo-capture-file) (not (equal techo-capture-file ""))
                    (file-truename (expand-file-name techo-capture-file))))
         (file (and name (techo-sync--task-file-p name) name)))
    (if (null file)
        (list :none t :hold (techo-sync--arrivals-none-words name))
      (let ((read (techo-sync--promote-read file)))
        (list :file file :read read :hold (techo-sync--arrival-hold file read own))))))

(defun techo-sync--arrival-hold (file read &optional own)
  "Return why FILE, the capture file, takes no Task made elsewhere now; or nil.
READ is FILE as `techo-sync--promote-read' read it, once.  Held, with
words, nothing stored or written: FILE gone from disk, which an
arrival never makes; not text; a promotion into it open; a write of
Techo's into it not acknowledged, another Task's arrival among them,
but OWN's, the arriving Task's ID, so they arrive in the order they
came.  What keeps any worker's write out of FILE, a buffer with
unsaved edits (A3) or stale, a block, a newer auto-save, is judged by
the append itself, on the same read (`techo-sync--capture-append'):
the arrival then waits, its intent stored.  Reads the store and the
disk."
  (let ((name (file-name-nondirectory file))
        (open (seq-find (lambda (record)
                          (and (techo-sync--write-pending-p record)
                               (not (equal (plist-get record :id) own))))
                        (techo-sync--records-of-file file))))
    (cond
     ((plist-get read :missing)
      (format "%s, the capture file, is gone from disk: Tasks made on other devices are appended \
once it is back" name))
     ((plist-get read :refused)
      (format "%s, the capture file, cannot be read as text (%s): make it readable, then poll \
again" name (or (plist-get read :detail) (plist-get read :refused))))
     ((seq-find (lambda (promotion) (equal (plist-get (cdr promotion) :capture) file))
                (techo-sync--promotions))
      (format "a promotion into %s, the capture file, is open: Tasks made on other devices are \
appended once it is finished" name))
     (open (techo-sync--intent-words open)))))

(defun techo-sync--arrivals-none-words (name)
  "Return why no capture Task file takes Tasks made elsewhere, NAME the one set.
NAME is the truename `techo-capture-file' names, nil when it is not
set: then no file, or a file not enrolled as a Task file, or a Note's."
  (let ((fix "set techo-capture-file to a Task file, or C-u M-x techo-sync-enrol in the file it \
names and choose tasks"))
    (cond ((null name) (format "techo-capture-file is not set: %s" fix))
          ((techo-sync--enrolled-p name)
           (format "%s, techo-capture-file, is enrolled as a Note, not as a Task file: %s"
                   (file-name-nondirectory name) fix))
          (t (format "%s, techo-capture-file, is not enrolled as a Task file: %s"
                     (file-name-nondirectory name) fix)))))

(defun techo-sync--arrival-ids ()
  "Return where each node ID stands in the enrolled files, read now.
\(TABLE . UNREADABLE): TABLE a hash table of each ID, down-cased, to
\(FILE . MANAGED), as `techo-sync--ids-in' finds it in FILE, the first
enrolled file that holds it; UNREADABLE (FILE . WHY), the first
enrolled file there that cannot be read as text, which may hold any
ID, or nil (slice M3c8c's review).  Every enrolled file, Task files and
Notes, is read once, its IDs listed once for its text.  Reads the
store and the disk."
  (let ((table (make-hash-table :test #'equal)) (unreadable nil))
    (dolist (file (techo-sync-field :enrolled))
      (let ((found (techo-sync--ids-in file)))
        (when (and (plist-get found :unreadable) (null unreadable))
          (setq unreadable (cons file (plist-get found :unreadable))))
        (dolist (id (plist-get found :ids))
          (unless (gethash (car id) table)
            (puthash (car id) (cons file (cdr id)) table)))))
    (cons table unreadable)))

(defun techo-sync--arrival-unreadable-words (unreadable)
  "Return why no Task made elsewhere is appended: UNREADABLE, (FILE . WHY).
FILE, an enrolled file, cannot be read as text, for WHY: it may hold
any Task's ID, a forgotten one's among them, which must not come back
as a second copy."
  (format "%s, an enrolled file, cannot be read as text (%s): no Task made on another device is \
appended till it can, as it may hold one's ID; make it readable as UTF-8 text with Unix line \
ends, then poll again" (file-name-nondirectory (car unreadable)) (cdr unreadable)))

(defun techo-sync--arrival-here (id &optional ids)
  "Return where node ID stands here already, or nil: (FILE . MANAGED).
In an open promotion, its Task (FILE `promotion'); or in an enrolled
file, a Task file or a Note, on disk: a property line `ID' or
`TECHO_ID' of ID, MANAGED non-nil for a managed heading, a Task not
saved yet or twice, nil for a line Techo does not sync, such as a Task
forgotten here keeps.  A Task standing here is never appended (slice
M3c8c).  IDS is `techo-sync--arrival-ids''s, read now when nil; an
enrolled file there that cannot be read as text is judged by the
caller (`techo-sync--arrival-ids').  Reads the store, and the disk
when IDS is nil."
  (if (seq-find (lambda (promotion) (equal (plist-get (cdr promotion) :task-id) id))
                (techo-sync--promotions))
      (list 'promotion)
    (gethash (downcase id) (car (or ids (techo-sync--arrival-ids))))))

(defun techo-sync--arrival-name (id &optional title)
  "Return how Task ID, made elsewhere, is named to the person: by its TITLE.
TITLE nil: the one its waiting entry keeps, else its ID."
  (let ((title (or title (plist-get (techo-sync--arrival-entry id) :title))))
    (if (member title '(nil "")) (format "the Task %s" id) (format "the Task %s" title))))

(defun techo-sync--arrival-here-words (id here &optional title)
  "Return why Task ID, TITLE, made on another device, is not appended: it is HERE.
HERE as `techo-sync--arrival-here' gives it."
  (let ((name (techo-sync--arrival-name id title)))
    (pcase here
      (`(promotion) (format "%s, made on another device, is not appended to the capture file: a \
promotion here is making it" name))
      (`(,file . t) (format "%s, made on another device, is not appended to the capture file: %s \
holds a Task heading of its ID already, not synced yet, which that file's save takes" name
                            (file-name-nondirectory file)))
      (`(,file . ,_) (format "%s, made on another device, is not appended to the capture file: %s \
holds a heading or a line with its ID, %s, that Techo does not sync, as a Task forgotten here \
keeps it.  To have it here again, take that ID line out of %s, or delete the heading, and save: \
its next change on another device then appends it to the capture file"
                             name (file-name-nondirectory file) id
                             (file-name-nondirectory file))))))

(defun techo-sync--arrival-entry (id)
  "Return the store's waiting entry of Task ID, made elsewhere, or nil.
\(:id ID :revision R :why WORDS :tried T), R the newest revision known
to wait, T a revision whose read showed a cause only a read sees."
  (seq-find (lambda (entry) (equal (plist-get entry :id) id)) (techo-sync-field :arrivals)))

(defun techo-sync--arrivals-put (arrivals)
  "Make ARRIVALS the store's waiting Tasks, when they changed.
Outside an event, a commit of its own, the scope's lock checked first."
  (unless (equal arrivals (techo-sync-field :arrivals))
    (unless techo-sync--in-event (techo-sync--check-lock))
    (techo-store-set-field techo-sync--store :arrivals arrivals)))

(defun techo-sync--arrival-forget (id)
  "Take Task ID off the store's waiting Tasks made elsewhere, if it is on them."
  (when (techo-sync--arrival-entry id)
    (techo-sync--arrivals-put (seq-remove (lambda (entry) (equal (plist-get entry :id) id))
                                          (techo-sync-field :arrivals)))))

(defun techo-sync--arrival-wait (id revision why &optional once tried title)
  "Keep Task ID, made elsewhere, waiting: REVISION waits, for WHY; return WHY.
TITLE, its title when known, is kept to name it.  ONCE t: no capture
Task file is set, and the person is told once a session how many
Tasks wait, and what to do; ONCE a file's truename: that enrolled
file cannot be read as text, and WHY is told once a session; else WHY
is told once for ID (`techo-sync--say-once').  TRIED, a revision whose read
showed a cause only a read sees, is kept: the next poll reads it only
for a newer revision.  The store keeps the first
`techo-sync--arrivals-bound' of them: one past it is not kept, and
arrives when it next changes on another device, which is said."
  (let* ((entry (techo-sync--arrival-entry id))
         (arrivals (techo-sync-field :arrivals))
         (new (list :id id :revision (max (or revision 0) (or (plist-get entry :revision) 0))
                    :why why))
         (title (or title (plist-get entry :title)))
         (tried (or tried (plist-get entry :tried))))
    (when tried (setq new (append new (list :tried tried))))
    (when title (setq new (append new (list :title title))))
    (cond (entry (techo-sync--arrivals-put
                  (mapcar (lambda (e) (if (equal (plist-get e :id) id) new e)) arrivals)))
          ((< (length arrivals) techo-sync--arrivals-bound)
           (techo-sync--arrivals-put (append arrivals (list new))))
          (t (techo-sync--say-once 'arrivals-past 'user
                                   (format "more Tasks made on other devices wait than Techo keeps \
waiting (%d): %s arrives when it next changes on another device"
                                           techo-sync--arrivals-bound
                                           (techo-sync--arrival-name id title)))))
    (if once
        (let ((key (if (stringp once) once 'none)))
          (techo-sync--log (if (member key techo-sync--arrivals-told) 'step 'user) "%s"
                           (if (stringp once) why (techo-sync--arrivals-waiting-words why)))
          (cl-pushnew key techo-sync--arrivals-told :test #'equal))
      (techo-sync--say-once (cons 'arrival id) 'user
                            (format "%s, made on another device, waits to be appended to the \
capture file: %s" (techo-sync--arrival-name id title) why)))
    why))

(defun techo-sync--arrivals-waiting-words (why)
  "Return the words of the Tasks made elsewhere that wait for a capture Task file.
WHY says why none is set, and what to do."
  (let ((count (length (techo-sync-field :arrivals))))
    (format "%d Task%s made on other devices wait%s to be appended to the capture file, and \
nothing of %s is lost: %s.  They are appended at the next poll after that; a Task past the %d \
Techo keeps waiting arrives when it next changes on another device"
            count (if (= count 1) "" "s") (if (= count 1) "s" "") (if (= count 1) "it" "them")
            why techo-sync--arrivals-bound)))

(defun techo-sync--arrival-item (id node)
  "Take a feed item showing NODE, Task ID, made on another device and held nowhere.
No capture Task file: it waits, said (`techo-sync--arrival-wait'),
and no enrolled file is read for it.  Standing here already
\(`techo-sync--arrival-here'): never appended, said once, and taken
off the waiting Tasks.  An enrolled file there that cannot be read as
text, which may hold its ID: it waits, the file named once a session
\(slice M3c8c's review).  A capture file that cannot take it now: it
waits, said.  Read already at that revision, showing a cause only a
read sees: it waits, not read again.  Else its node is read, for its
body (`techo-sync--read-arrival').  Return non-nil when the read went
out: its answer goes on with the page."
  (let* ((revision (plist-get node :revision))
         (title (plist-get node :title))
         (capture (techo-sync--arrival-capture))
         (ids (and (not (plist-get capture :none)) (techo-sync--arrival-ids)))
         (here (and ids (techo-sync--arrival-here id ids)))
         (entry (techo-sync--arrival-entry id)))
    (cond (here
           (techo-sync--say-once (cons 'arrival-here id) 'user
                                 (techo-sync--arrival-here-words id here title))
           (techo-sync--arrival-forget id)
           nil)
          ;; An enrolled file not read as text may hold its ID (slice M3c8c's review).
          ((cdr ids)
           (techo-sync--arrival-wait id revision (techo-sync--arrival-unreadable-words (cdr ids))
                                     (car (cdr ids)) nil title)
           nil)
          ((plist-get capture :hold)
           (techo-sync--arrival-wait id revision (plist-get capture :hold)
                                     (plist-get capture :none) nil title)
           nil)
          ((and entry (>= (or (plist-get entry :tried) 0) revision))
           (techo-sync--arrival-wait id revision (plist-get entry :why) nil nil title)
           nil)
          (t (techo-sync--read-arrival id revision) t))))

(defun techo-sync--arrival-fetched (id answer revision)
  "Take ANSWER, the read of node ID, a Task made elsewhere, REVISION waiting.
No answer the feed can take is as for a Note's read
\(`techo-sync--feed-pause', `techo-sync--arrival-unanswered').  A
record of ID made meanwhile takes it, as any Task held here.  A 404,
or a node no longer a Task that may arrive, in the server's trash
among them: never appended, and off the waiting Tasks.  Any other
answer but a 200 keeps it waiting.  A 200 brings it to the capture
file (`techo-sync--arrive').  Then the page being applied goes on."
  (when (techo-sync--feed-marked-p answer)
    (let ((status (plist-get answer :status))
          (node (techo-sync--node (techo-sync--json answer))))
      (if (techo-sync-read-unanswered-p status)
          (if (or (eql status 401) (plist-get techo-sync--feed :page))
              (techo-sync--feed-pause id nil answer)
            (techo-sync--arrival-unanswered id answer))
        (cond
         ((techo-sync-record id)
          (techo-sync--log 'step "%s, read to arrive, is synced here already" id))
         ((eql status 404)
          (techo-sync--arrival-forget id)
          (techo-sync--log 'step "the Task %s, made on another device, is gone from the server: \
nothing is appended" id))
         ((not (eql status 200))
          (techo-sync--arrival-wait id revision
                                    (format "the read of it answered %s %s" status
                                            (or (alist-get 'code (techo-sync--json answer)) ""))))
         ((not (and (equal (plist-get node :id) id) (techo-sync--arrival-p node)))
          (techo-sync--arrival-forget id)
          (techo-sync--log 'step "the Task %s, made on another device, is in the server's trash, \
or no Task in Org: nothing is appended" id))
         (t (techo-sync--arrive id node)))
        (techo-sync--feed-go-on)))))

(defun techo-sync--arrival-unanswered (id answer)
  "Ask the page next: the read of Task ID, made elsewhere, waiting, got ANSWER.
No answer, a 429 or a 5xx: it waits as it was, and nothing else is read
in this poll, as for a Note's catch-up (`techo-sync--catch-up-unanswered')."
  (setq techo-sync--feed (plist-put (plist-put techo-sync--feed :catch-up nil) :arrive nil))
  (techo-sync--log (if (plist-get techo-sync--down :until) 'step 'user)
                   "the read of the Task %s, made on another device, got no answer the feed can \
take (%s): the page is asked, and the next poll tries it again" id
                   (or (plist-get answer :status) (plist-get answer :error))))

(defun techo-sync--arrival-fixed-here-p (refusal)
  "Return non-nil when REFUSAL, of a Task made elsewhere, an edit here can end.
A status no keyword of the capture file shows (decision C7), and the
Task at the file's end that would read otherwise with it after
\(`:sibling'): read again at each poll.  Any other is the Task's own,
read again only once it changes (`:tried').  Pure."
  (or (techo-sync--keyword-refusal-p refusal)
      (and (eq (plist-get refusal :refused) 'unrepresentable)
           (eq (plist-get refusal :detail) :sibling))))

(defun techo-sync--arrival-refused-words (name refusal node)
  "Return why NODE, a Task made elsewhere, is not appended to NAME, by REFUSAL."
  (let ((rule (plist-get refusal :refused)) (detail (plist-get refusal :detail)))
    (cond ((techo-sync--keyword-refusal-p refusal)
           (format "it cannot be written into %s: %s" name
                   (techo-sync--keyword-words refusal node "the next poll appends it")))
          ((and (eq rule 'unrepresentable) (eq detail :sibling))
           (format "the Task at the end of %s would read otherwise with it after: end that Task \
with a blank line and save, and the next poll appends it" name))
          ((and (eq rule 'unrepresentable) (memq detail '(:keywords :drawers)))
           (format "its body holds a line that would change how %s's other Tasks read, a TODO \
keyword or a drawer setting: take it out on the device that wrote it, and its next version is \
appended" name))
          ((memq rule '(body-local-syntax body-has-title))
           (format "%s; take it out on the device that wrote it, and its next version is \
appended" (techo-sync--unwritable-words refusal)))
          ((and (eq rule 'unrepresentable) (memq detail '(:title :nul)))
           (techo-sync--unwritable-words refusal))
          (t (format "it would not read as itself at the end of %s (%s %s)" name rule
                     (or detail ""))))))

(defun techo-sync--arrive (id node)
  "Append NODE, Task ID read now, made on another device, to the capture file.
Judged again on the capture file read once: standing here already,
never; an enrolled file not read as text, which may hold its ID, or a
capture file that cannot take it now, or a NODE it cannot hold
as it reads, waits, in words, a refusal for NODE's own text read again
only once it changes (`:tried').  Else one event makes its record and
its arrival intent (`techo-sync--arrival-commit'), and the arrival is
carried on from that same read (`techo-sync--arrival-go').  Outside any
transaction, as the feed's writes are."
  (let* ((ids (techo-sync--arrival-ids))
         (here (techo-sync--arrival-here id ids))
         (unreadable (and (not here) (cdr ids)))
         (capture (and (not here) (not unreadable) (techo-sync--arrival-capture)))
         (read (plist-get capture :read))
         (made (and capture (not (plist-get capture :hold))
                    (techo-sync--arrival-target (plist-get read :text) node)))
         (revision (plist-get node :revision)))
    (cond
     (here (techo-sync--arrival-forget id)
           (techo-sync--say-once (cons 'arrival-here id) 'user
                                 (techo-sync--arrival-here-words id here (plist-get node :title))))
     ;; An enrolled file not read as text may hold its ID (slice M3c8c's review).
     (unreadable
      (techo-sync--arrival-wait id revision (techo-sync--arrival-unreadable-words unreadable)
                                (car unreadable) nil (plist-get node :title)))
     ((plist-get capture :hold)
      (techo-sync--arrival-wait id revision (plist-get capture :hold) (plist-get capture :none)
                                nil (plist-get node :title)))
     ((plist-get made :refused)
      (techo-sync--arrival-wait
       id revision
       (techo-sync--arrival-refused-words (file-name-nondirectory (plist-get capture :file))
                                          made node)
       nil (and (not (techo-sync--arrival-fixed-here-p made)) revision) (plist-get node :title)))
     ((techo-store-in-transaction-p techo-sync--store)
      (error "Techo: a file write inside a store transaction"))
     (t (techo-sync--arrival-commit id node (plist-get capture :file) made)
        (techo-sync--arrival-go id read)))))

(defun techo-sync--arrival-commit (id node file made)
  "Make the record of Task ID, NODE made elsewhere, arriving in FILE: step 1.
MADE is `techo-sync--arrival-target''s, the capture file's text with
the Task at its end.  One event, before any write: the record, of a
heading in FILE, its base NODE under the mark synced to, nothing of it
saved or agreed yet, its context FILE's, with the arrival intent: the
subtree to append (`:task'), what it reads as (`:value'), the hash of
its bytes (`:after'), NODE and the mark, and the write-start marker not
set (`:started').  ID leaves the waiting Tasks in the same event.  A
record of ID made meanwhile refuses it: nothing is stored."
  (techo-sync--event
   (lambda ()
     (when (techo-sync-record id)
       (error "Techo: the Task %s is synced here already" id))
     (let* ((mark (plist-get (techo-store-sync techo-sync--store) :synced))
            (text (plist-get made :text))
            (record (list :id id :file file :shape 'heading
                          :machine 'upload :state (plist-get techo-machine-upload :initial)
                          :base node :base-mark mark :sends 0 :generation 0
                          :intent (list :arrival t :task (plist-get made :task)
                                        :value (plist-get made :value)
                                        :after (techo-sync--arrival-hash text id)
                                        :node node :mark mark :started nil))))
       (techo-store-put-record techo-sync--store id (techo-sync--with-context record text))
       (techo-sync--arrival-forget id)))))

(defun techo-sync--arrival-go (id &optional read told)
  "Carry node ID's arrival on as far as it can go now; return how it ended.
READ is the capture file as last read, the one the arrival was decided
on, or nil to read it now.  `done', `held', `dropped', `retired', or
nil when none is open (`techo-sync--arrival-step').  An error in it
holds it, told, for the next poll.  TOLD non-nil: the person asked,
and a hold is said again.  The person's own command under way
\(`techo-sync-poll', `techo-sync-push', `techo-sync-resume') is no
command to wait for (`techo-sync--promoting')."
  (let ((techo-sync--promoting (or told techo-sync--promoting
                                   (memq this-command
                                         '(techo-sync-poll techo-sync-push techo-sync-resume)))))
    (condition-case problem
        (techo-sync--arrival-step id read told)
      (techo-sync-not-open (signal (car problem) (cdr problem)))
      (error (techo-sync--arrival-held id (format "an error carrying it on: %s; the next poll \
tries again" (error-message-string problem))
                                       told)))))

(defun techo-sync--arrival-step (id read told)
  "Take the next step of node ID's arrival, READ the capture file or nil.
The file is read once, now when READ is nil, and the step decided on
that read (`techo-sync--arrival-decide') and made from it: the append
\(`techo-sync--arrival-append'), the acknowledgment, the intent dropped
or retired, or held.  A file that cannot be read as text holds it,
never taken for missing.  TOLD as `techo-sync--arrival-go' takes it."
  (let* ((record (techo-sync-record id))
         (intent (plist-get record :intent)))
    (if (not (plist-get intent :arrival))
        nil
      (techo-sync--check-lock)
      (let* ((capture (plist-get record :file))
             (read (or read (techo-sync--promote-read capture))))
        (if (plist-get read :refused)
            (techo-sync--arrival-held
             id (format "%s cannot be read as text (%s): make it readable, then poll again"
                        (file-name-nondirectory capture)
                        (or (plist-get read :detail) (plist-get read :refused)))
             told)
          (let ((next (techo-sync--arrival-decide intent (plist-get read :text))))
            (pcase (plist-get next :step)
              ('append (techo-sync--arrival-append id intent capture read (plist-get next :text)
                                                   told))
              ('acknowledge (techo-sync--arrival-recovered id intent capture read told))
              ('hold (techo-sync--arrival-held
                      id (format "%s, the capture file, is gone from disk: it is appended once \
it is back" (file-name-nondirectory capture))
                      told))
              ('retire (techo-sync--arrival-retired id intent (plist-get next :reason)
                                                    (plist-get next :detail)))
              (_ (techo-sync--arrival-dropped id intent (plist-get next :reason))))))))))

(defun techo-sync--arrival-append (id intent capture read text told)
  "Append node ID's Task, of the arrival INTENT, to CAPTURE: TEXT, from READ.
First, before the marker, the enrolled files are read once
\(`techo-sync--arrival-ids'): when the Task's ID stands in one now
\(`techo-sync--arrival-here'), it is never appended, and the arrival
ends with its record (`techo-sync--arrival-stands-here', slice M3c8c's
second review); else, while one there cannot be read as text, which
may hold the ID, it is held (slice M3c8c's review).  CAPTURE's own
text is judged on READ by the append's own refusal
\(`techo-sync--arrival-decide').  Held, nothing written or marked,
while CAPTURE cannot take it (`techo-sync--arrival-hold'), judged on
READ.  Else the guarded append (`techo-sync--capture-append'), which
judges the buffers and what blocks the write on READ, commits the
write-start marker (`techo-sync--arrival-marked'), then writes, given
up when CAPTURE is no longer the version READ read.  A write given up
before the file was replaced, by a buffer that would not take it or
another version on disk, takes its marker back: nothing was appended,
and the next poll appends it.  Any other failure reads CAPTURE again:
byte for byte READ's text, it was not replaced, and the marker goes
too; else the marker stays, and the next poll decides by what CAPTURE
holds (slice M3c8c's review).  A lost lock is no failure: it ends the
session.  Written, it is acknowledged from the bytes written
\(`techo-sync--arrival-acknowledged'); a sync that failed leaves that
to the next poll.  TOLD as `techo-sync--arrival-go' takes it."
  (let* ((ids (techo-sync--arrival-ids))
         (here (techo-sync--arrival-here id ids))
         (held (and (not here)
                    (if (cdr ids) (techo-sync--arrival-unreadable-words (cdr ids))
                      (techo-sync--arrival-hold capture read id)))))
    (cond
     ;; Its ID stands in an enrolled file now: never a second copy (slice
     ;; M3c8c's second review).
     (here (techo-sync--arrival-stands-here id intent here))
     (held (techo-sync--arrival-held id held told))
     (t
      (condition-case problem
          (let ((why (techo-sync--capture-append
                      capture read text (lambda () (techo-sync--arrival-marked id intent t)))))
            (if why
                (techo-sync--arrival-held id why told)
              (techo-sync--arrival-acknowledged id text)))
        (techo-sync-not-open (signal (car problem) (cdr problem)))
        (techo-note-not-synced
         (techo-sync--arrival-held
          id (format "%s holds it, but its sync failed: the next poll tries again"
                     (file-name-nondirectory capture))
          told))
        ((techo-note-buffer-refused techo-note-changed-underneath)
         ;; Nothing was written: the marker goes, so the next poll appends it.
         (techo-sync--arrival-marked id (plist-get (techo-sync-record id) :intent) nil)
         (techo-sync--arrival-held
          id (format "%s was not written (%s): the next poll tries again"
                     (file-name-nondirectory capture) (error-message-string problem))
          told))
        (error
         ;; Any other failure: read again, the text the append was made
         ;; from, the file was not replaced, and the marker goes; else it
         ;; stays, the safe side (slice M3c8c's review).
         (let ((same (techo-sync--same-text-p capture read)))
           (when same
             (techo-sync--arrival-marked id (plist-get (techo-sync-record id) :intent) nil))
           (techo-sync--arrival-held
            id (format "%s: its write failed (%s): %s" (file-name-nondirectory capture)
                       (error-message-string problem)
                       (if same "it was not written, and the next poll tries again"
                         "the file changed meanwhile, and the next poll decides by what it holds"))
            told))))))))

(defun techo-sync--arrival-marked (id intent started)
  "Commit node ID's arrival INTENT with its write-start marker STARTED: step 2.
Before the capture file's write: once it is set, a Task missing from
the capture file may be the person's deletion, and recovery never
appends it again.  Nil takes it back, only once a write is known not to
have replaced the file.  The words of a hold go with it.  One event;
INTENT must be the record's."
  (techo-sync--event
   (lambda ()
     (let ((record (techo-sync-record id)))
       (unless (equal (plist-get record :intent) intent)
         (error "The arrival of %s changed meanwhile" (techo-sync--name record)))
       (techo-store-put-record
        techo-sync--store id
        (plist-put record :intent (thread-first (copy-sequence intent)
                                                (plist-put :started started)
                                                (plist-put :held nil))))))))

(defun techo-sync--arrival-acknowledged (id text)
  "Acknowledge node ID's arrival, TEXT just written into its capture file: step 4.
As a feed write's (`techo-sync--acknowledge'): the base is the node the
intent holds, under its mark, and the agreed value, both hashes and the
latest save describe the bytes written, so nothing is sent; the context
is the file's; the intent goes.  A commit of its own, the scope's lock
checked first.  The person is told.  Return `done'."
  (let* ((record (techo-sync-record id)) (intent (plist-get record :intent)))
    (techo-sync--check-lock)
    (techo-sync--acknowledge id record intent text (techo-sync--arrival-hash text id))
    (techo-sync--log 'user "%s" (techo-sync--arrived-words (techo-sync-record id)))
    'done))

(defun techo-sync--arrived-words (record)
  "Return what the person is told of RECORD's Task, made elsewhere, once appended."
  (format "%s: made on another device, appended to the capture file"
          (techo-sync--name record)))

(defun techo-sync--arrival-recovered (id intent capture read told)
  "Acknowledge node ID's arrival INTENT, found in CAPTURE, READ, as written.
Not while a buffer of CAPTURE has unsaved edits or other text, whose
save would put that back over it (`techo-sync--recovery-buffers-problem'),
nor while CAPTURE's context reads it otherwise than when it was made
\(`techo-sync--context-held-words'): it waits, in words.  Else CAPTURE
and its directory are synced (`techo-sync--synced-again'), and it is
acknowledged from the bytes it holds now (`techo-sync--acknowledge').
TOLD as `techo-sync--arrival-go' takes it."
  (let* ((record (techo-sync-record id))
         (text (plist-get read :text))
         (held (or (techo-sync--recovery-buffers-problem capture text)
                   (techo-sync--context-held-words record text))))
    (cond (held (techo-sync--arrival-held id held told))
          ((not (techo-sync--synced-again id capture (techo-sync--name record)
                                          (techo-sync--intent-what intent)))
           'held)
          (t (techo-sync--check-lock)
             (techo-sync--acknowledge id record intent text (techo-sync--arrival-hash text id))
             (techo-sync--log 'user "%s" (techo-sync--arrived-words (techo-sync-record id)))
             'done))))

(defun techo-sync--arrival-dropped (id intent reason)
  "Drop node ID's arrival INTENT, its Task not in its capture file as written.
REASON is `target-missing', gone once its write began: the person may
have deleted it, and it is never appended again; `target-twice' or
`target-differs', there but not as written.  The record stays, as M3c4
leaves a Task whose heading is gone (`:missing') or changed: agreed on
the Task as it was to be written, its hashes those bytes', so nothing
is sent, nor written over, till the file's next save takes it.  One
event; the person is told what holds it, and the ways out."
  (techo-sync--event
   (lambda ()
     (let ((record (techo-sync-record id)))
       (when (equal (plist-get record :intent) intent)
         (techo-store-put-record
          techo-sync--store id
          (thread-first (copy-sequence record)
                        (plist-put :intent nil)
                        (plist-put :save (plist-get intent :value))
                        (plist-put :agreed (plist-get intent :value))
                        (plist-put :hash (plist-get intent :after))
                        (plist-put :agreed-hash (plist-get intent :after))
                        (plist-put :missing (eq reason 'target-missing))))))))
  (techo-sync--log 'user "%s" (techo-sync--arrival-dropped-words (techo-sync-record id) reason))
  'dropped)

(defun techo-sync--arrival-dropped-words (record reason)
  "Return what the person is told of RECORD's arrival dropped for REASON.
As `techo-sync--arrival-dropped' takes REASON: what holds the Task now,
and the ways out."
  (let ((name (techo-sync--name record))
        (capture (file-name-nondirectory (plist-get record :file))))
    (pcase reason
      ('target-missing
       (format "%s, a Task made on another device, is not in %s, and Techo had begun to append \
it: it may have been deleted, so it is not appended again.  It stays on the server.  M-x \
techo-sync-forget in %s, with point in none of its Tasks, stops syncing it; its next change on \
another device then appends it" name capture capture))
      ('target-twice
       (format "%s, a Task made on another device, is in %s twice: neither is synced until one is \
removed or given a new ID, and saved" name capture))
      (_ (format "%s, a Task made on another device, is in %s, but not as Techo appended it: it \
was edited before Techo took it.  The file's next save takes it as it is, and sends what of it \
differs from the server" name capture)))))

(defun techo-sync--arrival-retired (id intent reason detail)
  "Drop node ID's arrival INTENT, never begun: REASON and DETAIL say why.
Nothing was written and its marker is not set; the Task no longer goes
into the capture file as it reads there.  One event: its record goes,
and it waits again, as a Task made elsewhere held nowhere does, read
again once it changes when the cause is its own text.  The person is
told."
  (let* ((record (techo-sync-record id))
         (node (plist-get intent :node))
         (refusal (list :refused reason :detail detail))
         (words (techo-sync--arrival-refused-words
                 (file-name-nondirectory (plist-get record :file)) refusal node)))
    (techo-sync--event
     (lambda ()
       (when (equal (plist-get (techo-sync-record id) :intent) intent)
         (techo-store-drop-record techo-sync--store id)
         (techo-sync--arrival-wait id (plist-get node :revision) words nil
                                   (and (not (techo-sync--arrival-fixed-here-p refusal))
                                        (plist-get node :revision))
                                   (plist-get node :title)))))
    'retired))

(defun techo-sync--arrival-stands-here (id intent here)
  "End node ID's arrival INTENT, not begun: its ID stands HERE now.
HERE as `techo-sync--arrival-here' gives it: an enrolled file holds
the ID, a Task forgotten there among them, or a promotion makes it.
Its write-start marker is not set, so nothing was appended: the record
made at its commit goes, and the Task never arrives, nor waits, as a
feed item of it would not (slice M3c8c's second review).  One event,
INTENT judged again in it; said once, as the feed says it.  Return
`retired'."
  (techo-sync--event
   (lambda ()
     (let ((record (techo-sync-record id)))
       (when (and (equal (plist-get record :intent) intent) (not (plist-get intent :started)))
         (techo-store-drop-record techo-sync--store id)
         (techo-sync--arrival-forget id)))))
  (techo-sync--say-once (cons 'arrival-here id) 'user
                        (techo-sync--arrival-here-words
                         id here (plist-get (plist-get intent :node) :title)))
  'retired)

(defun techo-sync--arrival-abandoned (id intent)
  "Drop node ID's arrival INTENT, not begun, its Task trashed or purged since.
Its write-start marker is not set, so nothing was appended: the record
goes, and the Task never arrives, as one trashed or purged before it
arrived never does (slice M3c8c).  One event, INTENT judged again in
it; the person is told."
  (techo-sync--event
   (lambda ()
     (let ((record (techo-sync-record id)))
       (when (and (equal (plist-get record :intent) intent) (not (plist-get intent :started)))
         (techo-store-drop-record techo-sync--store id)
         (techo-sync--log 'user "%s, a Task made on another device, was trashed or deleted there \
before Techo appended it: it is not appended" (techo-sync--name record)))))))

(defun techo-sync--arrival-held (id words told)
  "Keep node ID's arrival open, held for WORDS; return `held'.
The words go on the intent (`:held'), so whatever meets the Task says
them (`techo-sync--intent-words'), in a commit made when they change.
The person is told once, or again when TOLD: they asked."
  (let* ((record (techo-sync-record id))
         (intent (plist-get record :intent))
         (held (plist-put record :intent (plist-put (copy-tree intent) :held words)))
         (line (techo-sync--intent-words held)))
    (when (and (plist-get intent :arrival) (not (equal words (plist-get intent :held))))
      (techo-sync--check-lock)
      (techo-store-put-record techo-sync--store id held))
    (if told
        (techo-sync--log 'user "%s" line)
      (techo-sync--say-once (cons 'intent id) 'user line))
    'held))

(defun techo-sync--judge-arrivals ()
  "Judge again each Task made elsewhere that waits; return those to read now.
In the order they came.  One synced here meanwhile leaves the waiting
Tasks.  While the capture file cannot take one, each stays, in fresh
words, and nothing more is read.  Else one standing here already
\(`techo-sync--arrival-here') leaves them too, said once: each
enrolled file is read once for all of them; while one there cannot be
read as text, each stays, the file named once a session (slice
M3c8c's review).  One whose last read
showed a cause only a read sees stays, unread, till a newer revision
waits (`:tried').  The rest are read before the next page (`:arrive',
`techo-sync--feed-ask')."
  (let ((capture (and (techo-sync-field :arrivals) (techo-sync--arrival-capture)))
        (ids nil) (ready nil))
    (dolist (entry (techo-sync-field :arrivals))
      (let ((id (plist-get entry :id)))
        (cond
         ((techo-sync-record id) (techo-sync--arrival-forget id))
         ;; Held: nothing of the enrolled files is read for it.
         ((plist-get capture :hold)
          (techo-sync--arrival-wait id nil (plist-get capture :hold) (plist-get capture :none)))
         ((let ((here (techo-sync--arrival-here
                       id (or ids (setq ids (techo-sync--arrival-ids))))))
            (when here
              (techo-sync--say-once (cons 'arrival-here id) 'user
                                    (techo-sync--arrival-here-words id here))
              (techo-sync--arrival-forget id)
              t)))
         ;; An enrolled file not read as text may hold its ID (slice M3c8c's review).
         ((cdr ids)
          (techo-sync--arrival-wait id nil (techo-sync--arrival-unreadable-words (cdr ids))
                                    (car (cdr ids))))
         ((>= (or (plist-get entry :tried) 0) (plist-get entry :revision)))
         (t (push id ready)))))
    (nreverse ready)))

(defun techo-sync--arrivals-enrol-words (truename)
  "Return what a Task file TRUENAME enrolled means for Tasks made elsewhere.
The capture file: Tasks made on other devices are appended to it from
now on, those waiting at the next poll; ones made before that never
came arrive when they next change (decision C5).  Another Task file:
they go to the capture file, not here."
  (let ((capture (and (stringp techo-capture-file) (not (equal techo-capture-file ""))
                      (file-truename (expand-file-name techo-capture-file))))
        (count (length (techo-sync-field :arrivals))))
    (if (equal capture truename)
        (format "it is techo-capture-file: Tasks made on other devices are appended to it from \
now on%s; older ones arrive when they next change on another device"
                (if (> count 0)
                    (format ", and the %d waiting at the next poll" count)
                  ""))
      "Tasks made on other devices go to techo-capture-file, not here")))

;;;; Login and the key

(defmacro techo-sync--quietly (&rest body)
  "Run BODY, an `auth-source' call carrying a secret, leaving no copy.
From `techo-shell--quietly': no debug message (it prints the search,
secret included), no password cache, no debugger, no lock file."
  (declare (indent 0) (debug t))
  `(let ((auth-source-debug nil)
         (auth-source-do-cache nil)
         (debug-on-signal nil)
         (create-lockfiles nil))
     ,@body))

(defun techo-sync--secret (entry)
  "Return ENTRY's secret, a string or nil."
  (let ((secret (plist-get entry :secret)))
    (if (functionp secret) (funcall secret) secret)))

(defun techo-sync--key-read (host port &optional user)
  "Return (USER . SECRET) stored for HOST and PORT, and USER when given; or nil.
Only this server's entries are forgotten from the cache first.  From
`techo-shell-key-read'."
  (techo-sync--quietly
    (auth-source-forget (list :host host :port port))
    (let ((entry (car (apply #'auth-source-search :max 1 :host host :port port
                             :require '(:user :secret)
                             (and user (list :user user))))))
      (and entry (cons (plist-get entry :user) (techo-sync--secret entry))))))

(defun techo-sync--key-save (host port user secret)
  "Store SECRET for HOST, PORT and USER; believe it only when read back.
Return non-nil when it was.  From `techo-shell-key-save'."
  (techo-sync--quietly
    (condition-case nil
        (let* ((entry (car (auth-source-search :max 1 :create t :host host
                                               :port port :user user
                                               :secret secret)))
               (save (plist-get entry :save-function)))
          (when save (funcall save))
          (equal (cdr (techo-sync--key-read host port user)) secret))
      (error nil))))

(defun techo-sync--plaintext-target (sources)
  "Return the unencrypted file a new key would go to, given SOURCES, or nil.
From `techo-shell-plaintext-target'."
  (cl-loop for source in sources
           for file = (cond ((stringp source) source)
                            ((and (consp source)
                                  (stringp (plist-get source :source)))
                             (plist-get source :source)))
           do (cond ((and (stringp source) (string-prefix-p "secrets:" source))
                     (cl-return nil))
                    ((eq source 'default) (cl-return nil))
                    ((null file) nil)
                    ((string-match-p "\\.\\(?:plist\\|gpg\\)\\'" file)
                     (cl-return nil))
                    (t (cl-return file)))))

(defun techo-sync-login-outcome (status code)
  "Return the login's outcome for an answer STATUS with problem CODE.
STATUS nil is no answer.  From `techo-shell-login-outcome'."
  (pcase status
    (201 'ok)
    (401 (if (equal code "invalid_credentials") 'credentials 'lost))
    (409 (if (equal code "too_many_keys") 'key-cap 'invalid))
    (429 'rate-limited)
    (503 'unavailable)
    ((or 400 413 415) 'invalid)
    (_ 'lost)))

(defun techo-sync-account-id-p (string)
  "Return non-nil when STRING has an account ID's form, a UUID, and no more.
From `techo-shell-account-id-p'."
  (and (stringp string)
       (let ((case-fold-search nil))
         (string-match-p
          (concat "\\`[0-9a-fA-F]\\{8\\}-[0-9a-fA-F]\\{4\\}-[0-9a-fA-F]\\{4\\}"
                  "-[0-9a-fA-F]\\{4\\}-[0-9a-fA-F]\\{12\\}\\'")
          string))
       t))

(defconst techo-sync--login-messages
  '((credentials . "Wrong email or password.")
    (key-cap . "The account has 100 keys: revoke one, then log in.")
    (rate-limited . "Too many login tries: wait, then log in again.")
    (unavailable . "The server is busy: log in again in a few seconds.")
    (invalid . "The server refused the login request.")
    (lost . "No answer to the login: a key may have been made.")
    (account . "The server did not say whose key it is; nothing was stored.")
    (not-stored . "The key could not be stored in auth-source.")
    (other-account . "That key or login is another account's: none of this \
account's work was sent with it.  This data directory is one account's: \
for another, set `techo-data-directory' to another directory.")
    (refused . "The stored key was refused; log in with your password.")
    (bind-failed . "The account file in `techo-data-directory' could not be \
written; nothing was stored.")
    (scope-failed . "Not logged in; nothing was stored.")
    (store-failed . "The store could not record the new key, so it was not \
kept: log in again."))
  "What the user is told for each way a login can end, from identity.md.")

(defun techo-sync-server-problem (server allow-plain)
  "Return why SERVER, a URL or nil, may not be logged in to; or nil.
Decision I9: https:, or plain http: to this machine; plain http: to
another host only when ALLOW-PLAIN is non-nil."
  (let* ((url (and (stringp server) (url-generic-parse-url server)))
         (scheme (and url (url-type url)))
         (host (and url (url-host url))))
    (cond ((or (null host) (string-empty-p host)) "no server is set")
          ((equal scheme "https") nil)
          ((not (equal scheme "http"))
           (format "the server's address is neither https: nor http: (%s)" server))
          ((or allow-plain
               (member (downcase host) '("localhost" "::1" "[::1]"))
               (string-match-p
                "\\`127\\.[0-9]\\{1,3\\}\\.[0-9]\\{1,3\\}\\.[0-9]\\{1,3\\}\\'" host))
           nil)
          (t (format "plain http: to %s would send the password and the key \
unencrypted; use https:, or set `techo-sync-allow-plain-http'" host)))))

(defun techo-sync--server-address ()
  "Return (HOST . PORT) of `techo-sync-server', PORT a string."
  (let ((url (url-generic-parse-url techo-sync-server)))
    (cons (url-host url) (number-to-string (url-port url)))))

(defun techo-sync--call (request label &optional key)
  "Send REQUEST, logged as LABEL, with KEY, and wait for its answer.
For the login command only: the person who ran it waits for it.
Emacs keeps running timers and processes meanwhile, so no event may be
open: a timer's event would nest in it.  A command's request neither
waits for the client-wide wait nor starts it."
  (when techo-sync--in-event
    (error "Techo: a login cannot wait inside an event"))
  (let ((answer nil) (deadline (+ (float-time) techo-http-timeout 10)))
    (techo-sync--send request label (lambda (got _token) (setq answer got)) key
                      nil nil 'command)
    (while (and (not answer) (< (float-time) deadline))
      (accept-process-output nil 0.05))
    (or answer (progn (setq techo-sync--out nil) '(:error timeout)))))

(defun techo-sync--account (key)
  "Return the account ID that KEY belongs to; `refused' on a 401; or nil."
  (let ((answer (techo-sync--call
                 (techo-http-make-request "GET" (techo-sync--url "/v1/account")
                                          nil nil)
                 "account" key)))
    (cond ((eql (plist-get answer :status) 401) 'refused)
          ((eql (plist-get answer :status) 200)
           (let ((id (alist-get 'id (techo-sync--json answer))))
             (and (techo-sync-account-id-p id) id))))))

(defun techo-sync--signed-in (key user account &optional recorded)
  "Hold KEY, stored under USER, for ACCOUNT; take the feed's end if none is kept.
KEY is recorded as the store's first (`techo-sync--record-key'), unless
RECORDED says it is already.  A cursor kept from an earlier session
stays: the feed goes on from it.  Every key left for revoking is
revoked with KEY.  A Note or a sync that a 401 stalled is resumed.  A
sync stalled for another reason, in this session or an earlier one, is
shown again.  During the client-wide wait the server is tried now, as
a command does (`techo-sync--ask-now').
Return `signed-in', or `lost' when the feed's end cannot be read."
  (unless recorded (techo-sync--record-key user account))
  (techo-sync--signed-in-1 key))

(defun techo-sync--record-key (user account)
  "Record the key stored under USER as the store's key, for ACCOUNT; one event.
A key it replaces is left for revoking.  USER, left for revoking when
its key was made (`techo-sync--leave-new-key'), is left no more."
  (techo-sync--event
   (lambda ()
     (let ((old (techo-sync--key-user)))
       (when (and old (not (equal old user)))
         (techo-sync--leave-for-revoking old)))
     ;; The key signed in with is the store's now: not left for revoking.
     (when (member user (techo-sync-field :revoke))
       (techo-store-set-field techo-sync--store :revoke
                              (remove user (techo-sync-field :revoke))))
     (techo-store-set-field techo-sync--store :account account)
     (techo-store-set-field techo-sync--store :key-id (techo-sync--key-id-of user))
     (techo-store-set-field techo-sync--store :key-user user))))

(defun techo-sync--signed-in-1 (key)
  "Sign in with KEY, recorded as the store's; see `techo-sync--signed-in'."
  (let ((outcome 'signed-in))
    (unless (techo-sync-field :cursor)
      (let ((position (techo-sync-latest-position
                       (techo-sync--call (techo-sync-sync-request) "latest" key))))
        (if position
            (techo-sync--event
             (lambda ()
               (techo-store-set-field techo-sync--store :cursor (car position))
               (techo-store-set-field techo-sync--store :seq (cdr position))))
          (setq outcome 'lost))))
    (when (eq outcome 'signed-in)
      (techo-sync--revoke-left key)
      (techo-sync--event #'techo-sync--resume-refused)
      (setq techo-sync--key key techo-sync--key-server techo-sync-server)
      ;; The person's: what the polls told once is told again (slice M2c3).
      (setq techo-sync--said nil)
      (techo-sync--arm-poll)
      ;; And a move the file system refused is tried again (slice M2d1).
      (setq techo-sync--moves-tried nil)
      (techo-sync--log 'user "Signed in to %s." techo-sync-server)
      ;; A sync stalled in an earlier session is shown again, each session.
      (let ((stall (techo-sync-sync-stop)))
        (when stall (techo-sync--log 'stop "%s" stall)))
      ;; The person's: during a wait it tries the server now, as a poll.
      (techo-sync--ask-now)
      (techo-sync--pump))
    outcome))

;;;; The data directory and the login's wait

(defconst techo-sync-sync-markers '(".stfolder" ".dropbox")
  "Files a sync tool puts at the top of a folder it syncs.
Syncthing's and Dropbox's, as the tools document them.")

(defun techo-sync-data-dir-refusal (data)
  "Return why the directory DATA may not hold Techo's data, or nil.
`remote' for a remote name; `synced' when DATA, or a directory above
it, holds one of `techo-sync-sync-markers'.  From
`techo-shell-data-dir-refusal', without the Techo directory's grounds."
  (cond ((file-remote-p data) 'remote)
        ((let ((dir (file-name-as-directory (file-truename data))) (found nil))
           (while (and dir (not found))
             (setq found (seq-some (lambda (marker)
                                     (file-exists-p (expand-file-name marker dir)))
                                   techo-sync-sync-markers))
             (let ((up (file-name-directory (directory-file-name dir))))
               (setq dir (and up (not (equal up dir)) up))))
           found)
         'synced)))

;;;; The scope: DATA/account names it

(defun techo-sync-account-text-id (text)
  "Return the account ID in TEXT, or nil.
TEXT is the account file's: an account ID (`techo-sync-account-id-p')
and one newline, nothing else."
  (and (stringp text) (string-suffix-p "\n" text)
       (let ((id (substring text 0 -1)))
         (and (techo-sync-account-id-p id) id))))

(defun techo-sync--account-file ()
  "Return the name of the file that names the data directory's account."
  (expand-file-name "account" techo-data-directory))

(defun techo-sync--read-account ()
  "Return (account ID) for the account DATA/account names.
Return `no-scope' when there is no such file, and `account-invalid'
when it holds anything but an account ID and a newline, or cannot be
read.  At most 64 bytes are read: an account file is 37."
  (let ((file (techo-sync--account-file)))
    (condition-case nil
        (if (not (file-exists-p file))
            'no-scope
          (let ((id (techo-sync-account-text-id
                     (with-temp-buffer
                       (insert-file-contents-literally file nil 0 64)
                       (buffer-string)))))
            (if id (list 'account id) 'account-invalid)))
      (file-error 'account-invalid))))

(defun techo-sync--scope-directory (account)
  "Return the scope directory of ACCOUNT: DATA/scopes/ACCOUNT/.
Only an account ID (`techo-sync-account-id-p') ever becomes part of a
path: anything else signals."
  (unless (techo-sync-account-id-p account)
    (error "Techo: not an account ID: %S" account))
  (file-name-as-directory
   (expand-file-name account (expand-file-name "scopes" techo-data-directory))))

(defun techo-sync--bind-account (account)
  "Make DATA/account name ACCOUNT, once.
Return `bound', `other-account' when it names another account already,
or `bind-failed' when it cannot be written.  The ID and a newline go
to a temporary file beside it, synced, which is then linked to its
name; the link fails if the name exists.  So no reader sees half a
file, and of two binders one wins.  No Emacs file lock is taken: a
stale one cannot stop it."
  (let ((file (techo-sync--account-file))
        (create-lockfiles nil) (write-region-inhibit-fsync nil)
        (coding-system-for-write 'no-conversion)
        (temp nil))
    (condition-case nil
        (unwind-protect
            (progn
              (setq temp (make-temp-file (concat file ".")))
              (write-region (concat account "\n") nil temp nil 'silent)
              (condition-case nil
                  (progn (add-name-to-file temp file) 'bound)
                (file-already-exists
                 (pcase (techo-sync--read-account)
                   (`(account ,named) (if (equal named account) 'bound 'other-account))
                   (_ 'bind-failed)))))
          (when (and temp (file-exists-p temp)) (delete-file temp)))
      (error 'bind-failed))))

(defun techo-sync-login-waits (text now)
  "Return the login waits in TEXT still running at NOW, seconds since the epoch.
TEXT is the login-wait file's: one printed alist of (ADDRESS . UNTIL).
A wait that has passed is left out, and so is one further off than
`techo-sync-login-wait-most': no answer gave it.  Text of any other
form holds no wait.  Nothing in TEXT is evaluated."
  (let ((form (condition-case nil
                  (let ((read-circle nil))
                    (car (read-from-string text)))
                (error nil))))
    (and (proper-list-p form)
         (seq-every-p (lambda (entry)
                        (and (consp entry) (stringp (car entry))
                             (integerp (cdr entry))))
                      form)
         (seq-filter (lambda (entry)
                       (< now (cdr entry) (+ now techo-sync-login-wait-most 1)))
                     form))))

(defun techo-sync-retry-after (value)
  "Return the wait in VALUE, a Retry-After header's text, in seconds, or nil.
Only a whole number above zero is a wait; one above
`techo-sync-login-wait-most' is that many seconds.  A date is none.
For a login's 429 and for the client-wide wait (`techo-sync-down-after')."
  (and (stringp value)
       (string-match-p "\\`[0-9]+\\'" value)
       (let ((seconds (string-to-number value)))
         (and (> seconds 0) (min seconds techo-sync-login-wait-most)))))

(defun techo-sync--login-wait-file ()
  "Return the login-wait file's name, or nil when no directory may hold it."
  (and techo-data-directory
       (not (techo-sync-data-dir-refusal techo-data-directory))
       (expand-file-name "login-wait" techo-data-directory)))

(defun techo-sync--login-waits-now ()
  "Return every login wait still running: this session's and the file's.
A file that cannot be read holds no wait: the server refuses a login
sent too soon."
  (let* ((now (truncate (float-time)))
         (file (techo-sync--login-wait-file))
         (kept (and file
                    (condition-case nil
                        (with-temp-buffer
                          (insert-file-contents file)
                          (techo-sync-login-waits (buffer-string) now))
                      (error nil))))
         (waits (techo-sync-login-waits (prin1-to-string techo-sync--login-waits)
                                        now)))
    (dolist (entry kept waits)
      (let ((have (assoc (car entry) waits)))
        (cond ((null have) (push (cons (car entry) (cdr entry)) waits))
              ((> (cdr entry) (cdr have)) (setcdr have (cdr entry))))))))

(defun techo-sync--login-address (address)
  "Return ADDRESS, (HOST . PORT), as the login-wait file names it."
  (concat (downcase (car address)) ":" (cdr address)))

(defun techo-sync--login-wait (address)
  "Return the seconds a login to ADDRESS, (HOST . PORT), must still wait, or nil."
  (let ((until (cdr (assoc (techo-sync--login-address address)
                           (techo-sync--login-waits-now)))))
    (and until (max 1 (- until (truncate (float-time)))))))

(defun techo-sync--login-wait-keep (address seconds)
  "Keep a wait of SECONDS for logins to ADDRESS, in memory and in the file.
The file is written whole, beside its name, then renamed.  When it
cannot be written the wait holds for this session, and the log says so."
  (let* ((until (+ (truncate (float-time)) seconds))
         (name (techo-sync--login-address address))
         (waits (cons (cons name until)
                      (seq-remove (lambda (entry) (equal (car entry) name))
                                  (techo-sync--login-waits-now))))
         (file (techo-sync--login-wait-file)))
    (setq techo-sync--login-waits waits)
    (condition-case err
        (if (null file)
            (when techo-data-directory
              (techo-sync--log 'user "The login's wait is kept for this session \
only: `techo-data-directory' is %s."
                               (techo-sync-data-dir-refusal techo-data-directory)))
          (let ((dir (file-name-directory file)) (create-lockfiles nil))
            (unless (file-directory-p dir)
              (with-file-modes #o700 (make-directory dir t)))
            (let ((temp (make-temp-file (concat file "."))))
              ;; `make-temp-file' made it the user's alone.
              (write-region (let ((print-length nil) (print-level nil))
                              (concat (prin1-to-string waits) "\n"))
                            nil temp nil 'silent)
              (rename-file temp file t))))
      (error (techo-sync--log 'user "The login's wait is kept for this session \
only: %s." (error-message-string err))))))

;;;###autoload
(defun techo-sync-login (&optional email password)
  "Sign in to `techo-sync-server': with the stored key, else with a new one.
A key stored in auth-source for the server is checked with `GET
/v1/account' and used; only when there is none, or the server refuses
it, does a login with EMAIL and PASSWORD make a new key, kept in
auth-source.  Every auth-source call is made here, in the command, never
in a network callback.  Return the outcome: `signed-in', or a refusal's
name.  The command waits for the server while it runs.  The store is
opened first, so an earlier session's restart is taken before anything
is sent.  With no scope yet (no login on this data directory), it is
a password login, and the account's scope is made once the server says
whose the key is (`techo-sync--first-scope').  When no store can open
otherwise, nothing is sent, and the outcome says why
\(`techo-sync--command')."
  (interactive)
  (let ((problem (techo-sync-server-problem techo-sync-server
                                            techo-sync-allow-plain-http))
        (interactive (called-interactively-p 'any)))
    (techo-sync--address-changed)
    (cond (problem (techo-sync--log 'user "Not logged in: %s." problem)
                   'plain-http)
          ;; identity.md, step 1.  A login sent with the session's key
          ;; would end that key on a wrong password.
          ((techo-sync--session-key)
           (techo-sync--log 'user "Already logged in.")
           'already)
          (t (techo-sync--command
              (lambda () (techo-sync--login email password interactive)))))))

(defun techo-sync--other-account-p (account)
  "Return non-nil when the store is another account's than ACCOUNT.
The store's account is its scope's, or else the one a login signed in
to.  A store in memory no login has signed in to is nobody's yet, and
so is no store."
  (let ((own (and techo-sync--store
                  (or techo-sync--scope (techo-sync-field :account)))))
    (and own (not (equal own account)))))

(defun techo-sync--open-or-none ()
  "Return the session's store, opening it; nil when there is no scope yet.
Any other reason no store opens signals, as in `techo-sync--open'."
  (condition-case why (techo-sync--open)
    (techo-sync-not-open
     (if (eq (cadr why) 'no-scope) nil (signal (car why) (cdr why))))))

(defun techo-sync--settle-key (key key-id name)
  "Revoke KEY, of KEY-ID and NAME, with itself; if it stays, name it.
Decision I5, for a fresh key the login does not keep.  The person is
told its name and ID, never the key.  Revoked, it is no longer left
for revoking in a store still open (`techo-sync--leave-new-key'); a
store that cannot record that now keeps it there, for the next key to
revoke again, and nothing signals.  Return non-nil when it was revoked."
  (let* ((answer (and (techo-sync-account-id-p key-id)
                      (techo-sync--call
                       (techo-http-make-request
                        "POST" (techo-sync--url (format "/v1/keys/%s/revoke" key-id))
                        nil nil)
                       "revoke" key)))
         (revoked (eql (plist-get answer :status) 200)))
    (when (and revoked techo-sync--store)
      (condition-case nil
          (when (member key-id (techo-sync-field :revoke))
            (techo-sync--event
             (lambda ()
               (techo-store-set-field techo-sync--store :revoke
                                      (remove key-id (techo-sync-field :revoke))))))
        (error nil)))
    (if revoked
        (techo-sync--log 'user "The new key was revoked.")
      (techo-sync--log 'user "The new key \"%s\" (%s) could not be revoked and \
still works: revoke it from another device." name key-id))
    revoked))

(defun techo-sync--leave-new-key (key-id)
  "Leave the fresh key KEY-ID for revoking, in the store; return t.
Before the key is stored, so that a session cut short before it signs
in leaves the key for the next one to revoke, not an orphan
\(identity.md, \"Logging in\", step 7).  `techo-sync--signed-in' takes it
out again."
  (techo-sync--event
   (lambda ()
     (techo-store-set-field techo-sync--store :revoke
                            (cons key-id (remove key-id (techo-sync-field :revoke))))))
  t)

(defun techo-sync--login (email password interactive)
  "Sign in with the stored key, else as EMAIL with PASSWORD; return the outcome.
INTERACTIVE non-nil asks before a key goes to an unencrypted file, and
clears the password read.  A stored key is looked up only by the user
the store names: with no scope yet, or a store that names no key (a
login cut short, a key it could not store, a logout), it is a password
login.  A read for no user would return whatever key was saved last
for the server, another account's included."
  (let* ((scope (techo-sync--open-or-none))
         (address (techo-sync--server-address))
         (user (and scope (techo-sync--key-user)))
         (stored (and user
                      (techo-sync--key-read (car address) (cdr address) user)))
         ;; Decision I12: a key the server refused is never sent again.
         (stored (and stored
                      (not (member (car stored) (techo-sync-field :dead)))
                      stored))
         (account (and stored (techo-sync--account (cdr stored)))))
    (cond
     ((and stored (stringp account) (techo-sync--other-account-p account))
      (techo-sync--log 'user "%s" (alist-get 'other-account techo-sync--login-messages))
      'other-account)
     ((and stored (stringp account))
      (techo-sync--signed-in (cdr stored) (car stored) account))
     ((and stored (not (eq account 'refused)))
      (techo-sync--log 'user "%s" (alist-get 'lost techo-sync--login-messages))
      'lost)
     (t
      (when stored
        (techo-sync--event
         (lambda ()
           (techo-sync--leave-for-revoking (car stored))
           (when (equal (car stored) (techo-sync--key-user))
             (techo-store-set-field techo-sync--store :key-id nil)
             (techo-store-set-field techo-sync--store :key-user nil))))
        (techo-sync--log 'user "%s" (alist-get 'refused techo-sync--login-messages)))
      (if (techo-sync--login-wait address)
          ;; Rule `login-wait': no login until the 429's wait has passed.
          (progn (techo-sync--log-login-wait address) 'waiting)
        (let ((file (techo-sync--plaintext-target auth-sources)))
          (when (and file interactive
                     (not (yes-or-no-p (format "Techo: the key would be \
written unencrypted to %s.  Go on? " file))))
            (user-error "Techo: not logged in")))
        (let* ((email (or email (read-string "Techo email: ")))
               (password (or password (read-passwd "Techo password: ")))
               (outcome (techo-sync--login-1 email password address)))
          (when interactive (clear-string password))
          (cond ((eq outcome 'signed-in))
                ((and (eq outcome 'rate-limited) (techo-sync--login-wait address))
                 (techo-sync--log-login-wait address))
                ;; Told when it was found (`techo-sync--lock-lost').
                ((eq outcome 'lock-lost))
                (t (techo-sync--log 'user "%s"
                                    (or (alist-get outcome techo-sync--login-messages)
                                        ;; A reason no store opened.
                                        (techo-sync--not-open-message (list outcome))))))
          outcome))))))

(defun techo-sync--log-login-wait (address)
  "Tell the person how long a login to ADDRESS must wait."
  (techo-sync--log 'user "Too many login tries: wait %d seconds, then log in \
again." (techo-sync--login-wait address)))

(defun techo-sync--login-1 (email password address)
  "Log in as EMAIL with PASSWORD and keep the key for ADDRESS, (HOST . PORT).
Return the outcome."
  (let* ((name (format "Emacs on %s, %s" (system-name) (format-time-string "%F")))
         (name (substring name 0 (min 64 (length name))))
         (request (techo-http-make-request
                   "POST" (techo-sync--url "/v1/login") nil
                   `((email . ,email) (password . ,password) (name . ,name))))
         (answer (techo-sync--call request "login"))
         (json (techo-sync--json answer))
         (outcome (techo-sync-login-outcome (plist-get answer :status)
                                            (alist-get 'code json))))
    (clear-string (plist-get request :body))
    (when (eq outcome 'rate-limited)
      (let ((seconds (techo-sync-retry-after
                      (techo-http-header answer "retry-after"))))
        (when seconds (techo-sync--login-wait-keep address seconds))))
    (if (not (eq outcome 'ok))
        outcome
      (let* ((key (alist-get 'key json)) (key-id (alist-get 'id json))
             (account (techo-sync--account key))
             (first (null techo-sync--store)) (refused nil))
        ;; A fresh key that is not kept is revoked with itself, or named.
        (cond ((not (stringp account))
               (techo-sync--settle-key key key-id name) 'account)
              ((techo-sync--other-account-p account)
               (techo-sync--settle-key key key-id name) 'other-account)
              ((and first (setq refused (techo-sync--first-scope account)))
               (techo-sync--settle-key key key-id name) refused)
              (t (techo-sync--keep-new-key key key-id name account address first)))))))

(defun techo-sync--keep-new-key (key key-id name account address first)
  "Keep KEY, a login's fresh key KEY-ID named NAME, for ACCOUNT; sign in.
ADDRESS is (HOST . PORT); FIRST is non-nil when this login opened its
scope.  Identity.md, \"Logging in\", step 7: the key is left for
revoking, then stored and read back, then recorded as the store's key,
and the session signed in.  Till it is recorded the key is the
login's alone.  If a step fails (auth-source cannot store it, the
store cannot record it, the lock was lost while the login waited), it
is revoked with itself or named (`techo-sync--settle-key'), dropped
from auth-source if it was stored, and what a first login opened is
closed.  Stored, not revoked and still in auth-source, its user is
marked dead (`techo-sync--mark-dead').  No signal of those steps
reaches the person.  Return the outcome: as `techo-sync--signed-in'
gives it, `not-stored', `lock-lost' or `store-failed'."
  (let* ((saved nil)
         (failed
          (condition-case problem
              (progn
                (techo-sync--leave-new-key key-id)
                (setq saved (techo-sync--key-save (car address) (cdr address) key-id key))
                (when saved (techo-sync--record-key key-id account))
                nil)
            (techo-sync-not-open (cadr problem))
            (error (techo-sync--log 'step "The new key was not recorded: %s"
                                    (error-message-string problem))
                   'store-failed))))
    (if (and saved (not failed))
        (techo-sync--signed-in key key-id account t)
      (let ((revoked (techo-sync--settle-key key key-id name)))
        (when (and saved (techo-sync--key-drop key-id) (not revoked))
          (techo-sync--mark-dead key-id)))
      (when (and first techo-sync--store) (techo-sync--close))
      (or failed 'not-stored))))

(defun techo-sync--mark-dead (user)
  "Mark the key of USER dead, and left for revoking, in a store still open.
No later login reads it.  Nothing signals: with no store open, or one
that cannot record it now, nothing is written; the store names no such
key user then, so no login reads it either."
  (when techo-sync--store
    (condition-case nil
        (techo-sync--event (lambda () (techo-sync--leave-for-revoking user)))
      (error nil))))

(defun techo-sync--first-scope (account)
  "Open the scope of ACCOUNT for its first login, and bind DATA/account to it.
Identity.md, \"First login, no scope yet\": the scope's directory and
its lock, then its store, then the binding.  Return nil once it is
open and bound, else why not, with nothing of it left open:
`not-owner' when another Emacs holds its lock, `other-account' when
DATA/account names another account (another login bound it first),
`bind-failed' when the file cannot be written, `scope-failed' when the
store cannot be opened."
  (let ((outcome 'scope-failed))
    (unwind-protect
        (condition-case problem
            (progn
              (techo-sync--open-scope account)
              (setq outcome (pcase (techo-sync--bind-account account)
                              ('bound nil)
                              (why why))))
          (techo-sync-not-open (setq outcome (cadr problem)))
          (error (techo-sync--log 'user "The account's store could not be opened: %s."
                                  (error-message-string problem))))
      (when outcome (techo-sync--close)))
    outcome))

;;;; The key's life

(defun techo-sync--key-id-of (user)
  "Return the key ID in USER, an auth-source user: KEY-ID, or KEY-ID/N."
  (car (split-string user "/")))

(defun techo-sync--key-user ()
  "Return the auth-source user the store's key is kept under, or nil."
  (or (techo-sync-field :key-user) (techo-sync-field :key-id)))

(defun techo-sync--leave-for-revoking (user)
  "Leave the key stored under USER for the next key to revoke.
USER is also kept as dead, for good: a backend that cannot delete its
entry still holds it, and no login reads it again.  In the event open."
  (techo-store-set-field techo-sync--store :dead
                         (cons user (remove user (techo-sync-field :dead))))
  (techo-store-set-field techo-sync--store :revoke
                         (cons user (remove user (techo-sync-field :revoke)))))

(defun techo-sync--key-dead ()
  "Drop the store's key and leave it for revoking.  In the event open."
  (let ((user (techo-sync--key-user)))
    (when user (techo-sync--leave-for-revoking user))
    (techo-store-set-field techo-sync--store :key-id nil)
    (techo-store-set-field techo-sync--store :key-user nil)))

(defun techo-sync--key-refused ()
  "Take a 401 to the session's key: the key is dead for good.
Decision I12.  It is forgotten, dropped from the store and left for the
next key to revoke; no later login sends it.  The work is kept."
  (when techo-sync--key
    (setq techo-sync--key nil techo-sync--key-server nil)
    (techo-sync--event #'techo-sync--key-dead)
    (techo-sync--log 'user "The server refused the key: log in again.  \
Edits are kept.")))

(defun techo-sync--revoke-request (key-id)
  "Return the request that revokes the key KEY-ID."
  (techo-http-make-request
   "POST" (techo-sync--url (format "/v1/keys/%s/revoke" key-id)) nil nil))

(defun techo-sync--key-drop (user)
  "Delete the auth-source entry of USER at the server; return non-nil if it stays.
A netrc file cannot delete a line, so the entry is read again."
  (let ((address (techo-sync--server-address)))
    (techo-sync--quietly
      (condition-case nil
          (auth-source-delete :host (car address) :port (cdr address) :user user)
        (error nil)))
    (and (techo-sync--key-read (car address) (cdr address) user) t)))

(defun techo-sync--revoke-left (key)
  "Revoke, with KEY, each key left for revoking; drop its auth-source entry.
A key the server revoked, or does not know (a 404), is left no more.
The store's own key is never revoked here."
  (dolist (user (techo-sync-field :revoke))
    (let* ((id (techo-sync--key-id-of user))
           (own (equal id (techo-sync-field :key-id)))
           (status (and (not own) (techo-sync-account-id-p id)
                        (plist-get (techo-sync--call (techo-sync--revoke-request id)
                                                     "revoke" key)
                                   :status))))
      (techo-sync--key-drop user)
      (when (or own (memq status '(200 404)) (not (techo-sync-account-id-p id)))
        (techo-sync--event
         (lambda ()
           (techo-store-set-field techo-sync--store :revoke
                                  (remove user (techo-sync-field :revoke)))))))))

(defun techo-sync--resume-refused ()
  "Resume the sync and each Note a 401 stalled.  In the event open.
A login is what they waited for."
  (when (equal (plist-get (techo-store-sync techo-sync--store) :stalled) "401")
    (techo-sync--sync-take 'resume nil))
  (dolist (id (techo-store-ids techo-sync--store))
    (let ((record (techo-sync-record id)))
      (when (and (eq (plist-get record :state) 'stalled)
                 (eq (plist-get record :result) 'unauthorized))
        (condition-case problem
            (techo-sync--carry-on record)
          (error (techo-sync--stop id (format "an error in the shell: %s"
                                              (error-message-string problem)))))))))

(defun techo-sync--ask (request label &optional key)
  "Send REQUEST, logged as LABEL, for a command, and wait for its answer.
The pump is held meanwhile, and a request already out is waited for
first.  KEY overrides the session's key.  If the wire stays taken, the
answer is (:error busy) and nothing is sent; if the session's key was
refused meanwhile, (:error signed-out), and nothing is sent."
  (let ((techo-sync--hold t)
        (deadline (+ (float-time) techo-http-timeout 10)))
    (while (and techo-sync--out (< (float-time) deadline))
      (accept-process-output nil 0.05))
    (cond (techo-sync--out '(:error busy))
          ((not (or key (techo-sync--session-key))) '(:error signed-out))
          (t (techo-sync--call request label key)))))

;;;###autoload
(defun techo-sync-logout ()
  "Sign out: revoke the key with itself and forget it; keep the work.
Decision I4.  Nothing more is sent.  If the server does not answer, the
key is left for the next login's key to revoke.  The key is dropped
from auth-source where the backend can; where it cannot, the person is
told it is still there.  The client-wide wait ends, and the poll timer
is disarmed.  Return `signed-out', or `not-signed-in'; when no store
opens, why \(`techo-sync--command')."
  (interactive)
  (techo-sync--command #'techo-sync--logout))

(defun techo-sync--logout ()
  "Sign out; see `techo-sync-logout'."
  (techo-sync--address-changed)
  (let ((key techo-sync--key) (user (and techo-sync--store (techo-sync--key-user))))
    (if (not key)
        (progn (techo-sync--log 'user "Not logged in.") 'not-signed-in)
      ;; First, so that nothing more is sent with it.
      (setq techo-sync--key nil techo-sync--key-server nil)
      (techo-sync--disarm-poll)
      (let* ((id (and user (techo-sync--key-id-of user)))
             (revoked (and id (techo-sync-account-id-p id)
                           (eql (plist-get (techo-sync--ask
                                            (techo-sync--revoke-request id)
                                            "revoke" key)
                                           :status)
                                200)))
             (left (and user (techo-sync--key-drop user))))
        ;; After the revoke, which waited for the request out: no answer
        ;; is left to start a wait again (slice M2c2).
        (techo-sync--down-clear)
        ;; Nor to answer a restore asked, whose read now never goes (M2d2).
        (techo-sync--restores-dropped "you logged out")
        (techo-sync--event
         (lambda ()
           (techo-sync--key-dead)
           (when revoked
             (techo-store-set-field techo-sync--store :revoke
                                    (remove user (techo-sync-field :revoke))))))
        (techo-sync--log
         'user "Signed out.  Edits are kept.%s%s"
         (if revoked "" "  The key could not be revoked: the next login revokes it.")
         (if left (format "  The key is still in auth-source (login %s): \
remove its line." user)
           ""))
        'signed-out))))

(defun techo-sync--keys ()
  "Return the account's keys, a list of alists; or `failed'.
Every page of `GET /v1/keys', asked with the session's key."
  (let ((keys nil) (after nil) (more t) (pages 0))
    (while (and more (not (eq keys 'failed)))
      (let* ((answer (techo-sync--ask
                      (techo-http-make-request
                       "GET" (techo-sync--url "/v1/keys"
                                              (and after `(("after" ,after))))
                       nil nil)
                      "keys"))
             (json (techo-sync--json answer))
             (items (alist-get 'items json)))
        (if (not (and (eql (plist-get answer :status) 200) (vectorp items)))
            (setq keys 'failed)
          (setq keys (append keys (append items nil))
                after (techo-sync--null (alist-get 'next json))
                pages (1+ pages)
                ;; 100 active keys at most; revoked ones are listed too.
                more (and (stringp after) (< pages 100))))))
    keys))

(defun techo-sync--key-line (key)
  "Return a line that describes KEY, an alist of a key's fields."
  (let ((day (lambda (ms) (if (numberp ms)
                              (format-time-string "%F" (/ ms 1000))
                            "never"))))
    (format "%s  %-30s made %s  last write %s  %s%s"
            (alist-get 'id key) (alist-get 'name key)
            (funcall day (alist-get 'created key))
            (funcall day (techo-sync--null (alist-get 'last_used key)))
            (if (techo-sync--null (alist-get 'revoked key)) "revoked" "works")
            (if (equal (alist-get 'id key) (techo-sync-field :key-id))
                "  (this Emacs)" ""))))

;;;###autoload
(defun techo-sync-keys ()
  "List the account's keys in a buffer; return the keys, or `failed'.
A key's last use counts writes only: a device that only reads looks
unused.  When no store opens, return why (`techo-sync--command')."
  (interactive)
  (let ((interactive (called-interactively-p 'any)))
    (techo-sync--command (lambda () (techo-sync--list-keys interactive)))))

(defun techo-sync--list-keys (interactive)
  "List the account's keys; see `techo-sync-keys'.
INTERACTIVE non-nil shows the buffer."
  (if (not (techo-sync--session-key))
      (progn (techo-sync--log 'user "Not logged in.") 'failed)
    (let ((keys (techo-sync--keys)))
      (if (eq keys 'failed)
          (techo-sync--log 'user "The keys could not be read.")
        (with-current-buffer (get-buffer-create "*Techo keys*")
          (let ((inhibit-read-only t))
            (erase-buffer)
            (dolist (key keys) (insert (techo-sync--key-line key) "\n")))
          (special-mode)
          (when interactive (display-buffer (current-buffer)))))
      (techo-sync--pump)
      keys)))

;;;###autoload
(defun techo-sync-revoke-key (key-id)
  "Revoke KEY-ID, another key of the account; return non-nil when it is revoked.
This Emacs's own key is revoked by `techo-sync-logout'.  When no store
opens, return why (`techo-sync--command')."
  (interactive
   (let* ((keys (techo-sync-keys))
          (lines (and (listp keys)
                      (mapcar (lambda (key)
                                (cons (techo-sync--key-line key) (alist-get 'id key)))
                              (seq-remove (lambda (key)
                                            (techo-sync--null (alist-get 'revoked key)))
                                          keys)))))
     (unless lines (user-error "Techo: no key to revoke"))
     (list (cdr (assoc (completing-read "Revoke key: " lines nil t) lines)))))
  (techo-sync--command (lambda () (techo-sync--revoke-key key-id))))

(defun techo-sync--revoke-key (key-id)
  "Revoke KEY-ID; see `techo-sync-revoke-key'."
  (cond ((not (techo-sync--session-key))
         (techo-sync--log 'user "Not logged in.") nil)
        ((not (techo-sync-account-id-p key-id))
         (techo-sync--log 'user "That is no key ID.") nil)
        ((equal key-id (techo-sync-field :key-id))
         (techo-sync--log 'user "That is this Emacs's key: M-x techo-sync-logout \
revokes it.")
         nil)
        (t
         (let ((status (plist-get (techo-sync--ask (techo-sync--revoke-request key-id)
                                                   "revoke")
                                  :status)))
           (techo-sync--log 'user (pcase status
                                    (200 "The key %s was revoked.")
                                    (404 "The account has no key %s.")
                                    (_ "The key %s could not be revoked."))
                            key-id)
           (techo-sync--pump)
           (eql status 200)))))

(defun techo-sync--next-user (user)
  "Return the auth-source user for the secret after USER's: KEY-ID/N.
A netrc file cannot replace a secret, so each secret has its own user."
  (let ((parts (split-string user "/")))
    (format "%s/%d" (car parts)
            (1+ (max 1 (string-to-number (or (cadr parts) "1")))))))

;;;###autoload
(defun techo-sync-rotate-key ()
  "Swap the key's secret for a new one, kept in auth-source.
Decision I7.  The old secret stops working at once.  If no answer comes
the old secret is tried once, as the guide says: if the server refuses
it, the key is gone and the person logs in again.  Return `rotated',
`not-stored', `unchanged', `signed-out', `unknown', `busy', `refused'
or `not-signed-in'; when no store opens, why (`techo-sync--command')."
  (interactive)
  (techo-sync--command #'techo-sync--rotate-key))

(defun techo-sync--rotate-key ()
  "Swap the key's secret; see `techo-sync-rotate-key'."
  (techo-sync--address-changed)
  (let* ((user (and techo-sync--key (techo-sync--key-user)))
         (id (and user (techo-sync--key-id-of user))))
    (if (not (and id (techo-sync-account-id-p id)))
        (progn (techo-sync--log 'user "Not logged in.") 'not-signed-in)
      (let* ((answer (techo-sync--ask
                      (techo-http-make-request
                       "POST" (techo-sync--url (format "/v1/keys/%s/regenerate" id))
                       nil nil)
                      "regenerate"))
             (status (plist-get answer :status))
             (secret (alist-get 'key (techo-sync--json answer)))
             (outcome
              (cond
               ((and (eql status 200) (stringp secret))
                (techo-sync--rotated user secret))
               ((memq status '(400 403 404 409)) 'refused)
               ((eq (plist-get answer :error) 'busy) 'busy)
               (t (techo-sync--try-old-secret)))))
        (techo-sync--log
         'user "%s"
         (pcase outcome
           ('rotated "The key has a new secret.")
           ('not-stored "The key has a new secret, but auth-source could not \
store it: this session goes on, and the next needs a login.")
           ('unchanged "No answer to the rotation; the old secret still works.")
           ('signed-out "The key no longer works: log in again.  Edits are kept.")
           ('unknown "No answer to the rotation, nor to a try of the old secret: \
if the server refuses the key later, log in again.")
           ('busy "Another request did not end in time; nothing was sent.  \
Rotate the key again.")
           (_ "The server refused to rotate the key.")))
        (techo-sync--pump)
        outcome))))

(defun techo-sync--rotated (user secret)
  "Hold SECRET, the new secret of the key stored under USER, and store it.
Return `rotated', or `not-stored'."
  (setq techo-sync--key secret)
  (let ((address (techo-sync--server-address))
        (new (techo-sync--next-user user)))
    (if (not (techo-sync--key-save (car address) (cdr address) new secret))
        'not-stored
      (techo-sync--event
       (lambda () (techo-store-set-field techo-sync--store :key-user new)))
      (techo-sync--key-drop user)
      'rotated)))

(defun techo-sync--try-old-secret ()
  "Try the old secret once, after a rotation with no answer.
Return `unchanged' when it works, `signed-out' when the server refused
it, else `unknown'."
  (let ((status (plist-get (techo-sync--ask
                            (techo-http-make-request
                             "GET" (techo-sync--url "/v1/account") nil nil)
                            "account")
                           :status)))
    (cond ((null techo-sync--key) 'signed-out)
          ((eql status 200) 'unchanged)
          (t 'unknown))))

;;;; The feed

(defun techo-sync-page-problem (page seq)
  "Return why PAGE, a feed page asked after the item SEQ, is refused; or nil.
SEQ nil is unknown.  The cursor must be text of 1 to
`techo-sync-cursor-bound' bytes; the items' seqs follow SEQ with none
skipped, up to `latest.seq', and a page of none is at it; an item's
node is an object, which agrees with the item and with itself
\(`techo-sync--node-problem'), or null."
  (let ((cursor (alist-get 'cursor page)) (items (alist-get 'items page))
        (latest (alist-get 'seq (alist-get 'latest page))))
    (cond ((not (and (stringp cursor)
                     (< 0 (string-bytes cursor) (1+ techo-sync-cursor-bound))))
           "its cursor is missing, empty or too long")
          ((not (vectorp items)) "it has no items")
          ((not (natnump latest)) "it has no latest seq")
          ((and seq (zerop (length items)) (> latest seq))
           (format "it is empty below its latest, %s" latest))
          (t (let ((next (and seq (1+ seq))) (problem nil))
               (seq-doseq (item items)
                 (let ((at (alist-get 'seq item)))
                   (cond (problem)
                         ((not (natnump at)) (setq problem "an item has no seq"))
                         ((and next (/= at next))
                          (setq problem (format "seq %s where %s was next" at next)))
                         ((> at latest)
                          (setq problem (format "seq %s is past the latest, %s"
                                                at latest)))
                         ((not (or (consp (alist-get 'node item))
                                   (eq (alist-get 'node item) :null)))
                          (setq problem (format "item %s carries no node object, nor \
null" at)))
                         ((consp (alist-get 'node item))
                          (setq problem (techo-sync--node-problem item))))
                   (setq next (and (natnump at) (1+ at)))))
               problem)))))

(defun techo-sync--node-problem (item)
  "Return the problem with the node ITEM carries, or nil.
The node is the item's own; a snapshot it shows is a revision from 1
to its own (a node that shows none, or null, is read:
`techo-sync-item-action'); and its revision is the item's or later,
the node being as it is now."
  (let* ((node (alist-get 'node item)) (at (alist-get 'seq item))
         (revision (alist-get 'revision node))
         (snapshot (techo-sync--null (alist-get 'snapshot node)))
         (made (alist-get 'revision item)))
    (cond ((not (equal (alist-get 'id node) (alist-get 'id item)))
           (format "item %s shows another node" at))
          ((and snapshot (not (and (natnump snapshot) (natnump revision)
                                   (<= 1 snapshot revision))))
           (format "item %s shows a node whose snapshot, %S, is not one of its \
revisions" at snapshot))
          ((and (natnump made) (natnump revision) (> made revision))
           (format "item %s shows a node older than the item" at)))))

(defun techo-sync-page-position (page cursor seq)
  "Return (CURSOR . SEQ) to keep once PAGE, asked after CURSOR at SEQ, is applied.
A page of items gives its own cursor and its last item's seq.  An
empty one gives back the cursor it was asked after: CURSOR stays, or,
none stored, the page's is kept; SEQ stays."
  (let ((items (alist-get 'items page)))
    (if (> (length items) 0)
        (cons (alist-get 'cursor page) (alist-get 'seq (aref items (1- (length items)))))
      (cons (or cursor (alist-get 'cursor page)) seq))))

(defun techo-sync-caught-up-p (page)
  "Return non-nil when PAGE is the feed's end: empty, or reaching its latest.
Never judged by fewer items than the limit."
  (let ((items (alist-get 'items page)))
    (or (zerop (length items))
        (>= (alist-get 'seq (aref items (1- (length items))))
            (alist-get 'seq (alist-get 'latest page))))))

(defun techo-sync-local-edit-p (record)
  "Return non-nil when RECORD is not ready to take a server version.
A local edit not yet agreed, a request out or given up, a tag
acknowledgment, or another state than the upload machine's `idle'.
Or a move of its own to make, out, refused or read
\(`techo-sync--move-pending-p', slice M3b4a): a server version
written then would put back the parent the person's line moves it
from.  So does a Task command out, refused or read (slice M3c6); one
its keyword asks for and not yet handed over holds none: a version of
the base's status is written with the keyword kept, one of the
keyword's agrees, and one of a third status opens the review `status'
\(`techo-sync--write-target', slice M3c7)."
  (not (and (eq (plist-get record :machine) 'upload)
            (eq (plist-get record :state) 'idle)
            (null (plist-get record :in-flight)) (null (plist-get record :given-up))
            (null (plist-get record :tag-ack))
            (not (techo-sync-pending-p record))
            (not (techo-sync--move-pending-p record)))))

(defun techo-sync--own-hold (record)
  "Return why RECORD's own record bars any read of its Note, or nil.
It is stopped, or its ID is in two files; a Task, its heading gone
from its file, its ID edited there, or reading otherwise for its
file's context (slice M3c4); a Note a promotion out of it reserves
\(`:promotion', slice M3c8b): nothing of the server's is written into
it till the promotion is finished or abandoned; a Task made on another
device, arriving (`:intent' `:arrival', slice M3c8c), till its
recovery decides it."
  (cond ((plist-get record :stopped) "the Note is stopped")
        ((plist-get record :conflict) "the Note's ID is in two files")
        ((plist-get record :promotion)
         (format "a TODO is being promoted out of it: %s" (techo-sync--promotion-words record)))
        ((plist-get (plist-get record :intent) :arrival) (techo-sync--intent-words record))
        ((plist-get record :id-changed)
         (format "the Task's heading's ID was edited to %s: the ID changed; it was not sent"
                 (plist-get record :id-changed)))
        ((plist-get record :missing) "the Task's heading is no longer in its file")
        ((plist-get record :held-context)
         "the Task reads otherwise for its file's TODO keywords or drawer settings")))

(defun techo-sync-note-hold (record)
  "Return why RECORD's Note cannot take a server version now, or nil.
Judged by the record alone: it is stopped, its ID is in two files, it
is in review (`:review'), or it has a local edit or a request not
settled."
  (cond ((techo-sync--own-hold record))
        ((plist-get record :review)
         (format "the Note is in review: %s" (plist-get (plist-get record :review) :words)))
        ((techo-sync-local-edit-p record)
         (format "a newer version came while the Note is `%s' with a local edit \
or a request not settled: it is merged into the file once the edit goes to the server"
                 (plist-get record :state)))))

(defun techo-sync--read-hold (record)
  "Return why RECORD's Note may not be read for the feed now, or nil.
A Note to settle since the feed started again (`:settle', either
value) is read even with a local edit or in review: a confirmation
needs no write, and a write of it waits for that read
\(`techo-sync--may-step-p').  Only its own record holds it
\(`techo-sync--own-hold'), or a write into its file not acknowledged
yet, which its recovery decides first.  Any other Note is held as for
a server version (`techo-sync-note-hold')."
  (if (plist-get record :settle)
      (or (techo-sync--own-hold record)
          (and (plist-get record :intent)
               (format "a write of the server's version into %s is not acknowledged \
yet: the next poll tries again" (techo-sync--name record))))
    (techo-sync-note-hold record)))

(defun techo-sync-state-takeable-p (base node)
  "Return non-nil when a Note at rest on BASE takes NODE's state and parent.
The same state, or any two of the three states: a trash or an untrash
is written as any change, the file's bytes the same, and the file then
moves to or from its local trash (`techo-sync-move-owed', slice
M2d1); an archive or an unarchive is written as any change, and the
file stays where it is: an archived node is an ordinary node (the
guide, \"Putting a node away\"; slice M3a4).  Any parent: a move made
elsewhere is written as any change, the file's TECHO_PARENT then
naming the new parent, and the file stays where it is (slice M3b3b).
A Note at rest has no parent change of its own pending: one the
person saved is not taken (`techo-sync--parent-moved'), and leaves
the file other than the agreed bytes, which hold any write
\(`techo-sync--file-problem').  Pure."
  (let ((was (plist-get base :state)) (now (plist-get node :state))
        (states '("active" "archived" "trashed")))
    (or (equal now was)
        (and (member now states) (member was states) t))))

(defconst techo-sync--trashed-held
  "the Note was trashed on the server while it holds an edit not sent: kept here"
  "The words of a Note behind a trash, for a local edit not sent (slice M2d1).")

(defun techo-sync--untakeable-words (node _op)
  "Return why a Note does not take NODE, in a state it cannot take.
A state Techo does not know (`techo-sync-state-takeable-p').  The
item's op, or nil for a read, is not said.  Pure."
  (format "the Note is in a state Techo does not know on the server (%s)"
          (plist-get node :state)))

(defun techo-sync--untrashed-words (record)
  "Return what the person is told of RECORD's Note out of the server's trash.
Its edit, held while the Note was in the trash, is kept and waits for
the person (slice M3a4, the owner's decision 5).  Pure."
  (format "%s is on the server again: its edit, kept here, goes at your next save of it or \
M-x techo-sync-resume" (techo-sync--name record)))

(defun techo-sync--trash-held-p (record)
  "Return non-nil when RECORD's edit is held for the server's trash (slice M3a4).
Held by the queue for its base in the server's trash, or waiting for
the person since the feed showed it on the server again
\(`techo-sync-held'): an upload at rest with an edit not sent.  Not
while it is stopped or in two files (`techo-sync--own-hold'), which
holds it in words of their own.  The feed moves its base under it never, and
sends nothing (`techo-sync-item-action')."
  (and (not (techo-sync--own-hold record))
       (memq (techo-sync-held record) '(held untrashed))
       ;; A Task command alone, held on a base in the trash, is no edit:
       ;; the feed's change of state alone moves its base under it,
       ;; writing nothing, so it goes once out of the trash (slice M3c6).
       (or (techo-sync-pending-p record) (techo-sync--move-pending-p record)
           (plist-get record :untrashed) (not (techo-sync--status-wanted record)))
       t))

(defun techo-sync--untrash-at-rest-p (record)
  "Return non-nil when RECORD's edit, held for the trash, waits out of it unsent.
Shown out of the trash (`:untrashed', slice M3a4), released by the
person or not (`techo-sync--released'), and at rest, its request not
yet frozen; not stopped nor in two files (`techo-sync--own-hold'),
which hold it in words of their own.  The mark goes with the last
edit to send (`techo-sync--released'), so one is left.  An item
showing its node in the trash holds it again before it goes
\(`techo-sync-item-action')."
  (and (plist-get record :untrashed)
       (not (techo-sync--own-hold record))
       (eq (plist-get record :state) 'idle)))

(defun techo-sync--trashed-held (record)
  "Return why RECORD's Note is behind a trash, its local edit kept; or nil.
Its last words were those (`techo-sync--trashed-held'), and it still
holds a local edit (`techo-sync-local-edit-p'): a poll's judge says
them again, not the words of any newer version a local edit holds."
  (and (equal (plist-get (plist-get record :behind) :why) techo-sync--trashed-held)
       (techo-sync-local-edit-p record)
       techo-sync--trashed-held))

(defun techo-sync-item-action (item record)
  "Return what the feed does with ITEM given its node's RECORD.
\(skip . WHY); (behind . WHY) when the Note cannot take it now;
\(gone . WHY) when its node is deleted; (back . WHY) when a Note gone
shows its node alive again, to take the item afresh once it is no
longer gone; or (apply . FETCH), FETCH non-nil when the body changed
past the base, or the node shows no snapshot to tell, so the node
must be read.  A Note gone takes no item that shows no node, and a
`link' or `unlink' item is passed over.  An op the guide does not
list is taken as \"this node changed\", as the guide says.  A Note
read again since the feed started again (`:settle') is behind for any
item with a node, its base's revision no longer the server's to
compare, and gone for one with none.  A trash or an untrash is taken
as any change (`techo-sync-state-takeable-p'), and the file moves
after (`techo-sync-move-owed', slice M2d1); so is a move to another
parent, the file's TECHO_PARENT written (slice M3b3b); a Note trashed
while it holds a local edit is behind, in words that say so.  A Note gone by
a read's 404 takes no later item that shows no node: it is never
marked purged, so its file never moves.  An archive or an unarchive
is taken as any change (slice M3a4).  A Note whose edit is held for
the server's trash (`techo-sync--trash-held-p', slice M3a4) takes no
item into its base: (untrashed . WHY) for one showing its node out of
the trash, its edit then to go at the person's save or resume;
\(retrashed . WHY) for one showing it in the trash again after that,
the person's release not yet sent among them
\(`techo-sync--untrash-at-rest-p'); and (behind . WHY), WHY those of a
Note behind a trash, for one showing it in the trash still, never shown
out of it."
  (let* ((op (alist-get 'op item))
         (node (techo-sync--node (alist-get 'node item)))
         (base (plist-get record :base))
         (hold (techo-sync-note-hold record)))
    (cond ((null record) '(skip . "not enrolled"))
          ((plist-get record :settle)
           (if node '(behind . "read again since the feed started again")
             (cons 'gone (format "its node was deleted on the server (%s)" op))))
          ((plist-get record :gone)
           (if node '(back . "its node is on the server again")
             '(skip . "gone on the server")))
          ((null node)
           (cons 'gone (format "its node was deleted on the server (%s)" op)))
          ((member op '("link" "unlink"))
           '(skip . "a link changed; links are not in this slice"))
          ((and base (>= (plist-get base :revision) (plist-get node :revision)))
           '(skip . "held"))
          ;; An edit held for the server's trash (slice M3a4): its base
          ;; never moves under it; only the person sends it.
          ((and (techo-sync--trash-held-p record) (not (equal (plist-get node :state) "trashed")))
           (cons 'untrashed (techo-sync--untrashed-words record)))
          ((and (equal (plist-get node :state) "trashed") (techo-sync--untrash-at-rest-p record))
           (cons 'retrashed techo-sync--trashed-held))
          ;; In the trash still, a tag's rename say: the edit stays held.
          ((techo-sync--trash-held-p record) (cons 'behind techo-sync--trashed-held))
          ((and hold (equal (plist-get node :state) "trashed")
                (not (equal (plist-get base :state) "trashed"))
                (techo-sync-local-edit-p record))
           (cons 'behind techo-sync--trashed-held))
          (hold (cons 'behind hold))
          ((not (techo-sync-state-takeable-p base node))
           (cons 'behind (techo-sync--untakeable-words node op)))
          (t (cons 'apply (let ((snapshot (plist-get node :snapshot)))
                            (or (null snapshot)
                                (> snapshot (plist-get base :revision)))))))))

(defconst techo-sync--review-ways-out
  "M-x techo-sync-resolve keeps the file and sends it on top of the server's version; \
C-u M-x techo-sync-resolve takes the server's version into the file"
  "The two ways out of a review, in its words (`techo-sync-resolve').")

(defun techo-sync--held-review-p (record)
  "Return non-nil when RECORD is in a held request's review, `restored' (M2b5).
The upload table's `review', a held write never landed on a node not
as it was; its base was read before the restore, so the table has no
row for a save in it."
  (and (eq (plist-get record :machine) 'upload) (eq (plist-get record :state) 'review)
       (eq (plist-get (techo-sync-review-of record) :kind) 'restored)))

(defun techo-sync--review-save (record value)
  "Return RECORD, in a held request's review, with the save VALUE kept.
A shell departure (M2b5): what the review rows write for a save, the
table having none here (`techo-sync--held-review-p'); and for a stopped
Note's save no row takes (`techo-sync--stopped-save').  VALUE is the
latest save and the generation moves on; a tag acknowledgment goes
unless VALUE's raw tags are the same set as the save's before.
Nothing is sent: the review holds the Note till resolved, which sends
the file as it is then, or takes the server's version.  Pure."
  (let ((ack (plist-get record :tag-ack)))
    (thread-first (copy-sequence record)
                  (plist-put :save value)
                  (plist-put :generation (1+ (or (plist-get record :generation) 0)))
                  (plist-put :tag-ack
                             (and ack (techo-sync--same-raw (plist-get value :tags)
                                                            (plist-get (plist-get record :save)
                                                                       :tags))
                                  ack)))))

(defun techo-sync--life-words (was head &optional mine)
  "Return words for HEAD archived, trashed or moved since WAS, or \"\".
For a held request's review (M2b5): what a resolve then does (slice
M3a4).  Keeping the file sends it to the archived Note, or keeps it
held while the Note is in the trash (`techo-sync-held'); for a moved
Note, it needs the file's TECHO_PARENT to name the new parent first
\(`techo-sync--keep-parent-problem', slice M3b3b).  Taking the
server's version takes it into the file, archived, trashed or moved
\(`techo-sync-state-takeable-p').  MINE, (PARENT), the parent the file
names: when it is HEAD's, keeping the file needs nothing first, and
the words say the file puts it there (slice M3b4b).  Pure but for the
new parent's name, read from the store."
  (let ((change (cond ((not (equal (plist-get head :parent) (plist-get was :parent)))
                       "moved")
                      ((not (equal (plist-get head :state) (plist-get was :state)))
                       (plist-get head :state)))))
    (pcase change
      ('nil "")
      ((and "moved" (guard (and mine (equal (car mine) (plist-get head :parent)))))
       (format ", moved on the server meanwhile, %s, where its TECHO_PARENT puts it"
               (techo-sync--parent-words (plist-get head :parent))))
      ("moved" (format ", moved on the server meanwhile, %s: keeping the file needs its \
TECHO_PARENT to name that parent first, and taking the server's version takes it into the file, \
moved" (techo-sync--parent-words (plist-get head :parent))))
      ("archived" ", archived on the server meanwhile: keeping the file sends it to the \
archived Note, and taking the server's version takes it into the file")
      ("trashed" ", trashed on the server meanwhile: keeping the file keeps it here, not sent \
while the Note is in the trash, and taking the server's version takes it into the file, which \
then moves to its local trash")
      (state (format ", %s on the server meanwhile: keeping the file sends it, and taking the \
server's version takes it into the file" state)))))

(defconst techo-sync--foreign-ways-out
  "M-x techo-sync-resolve keeps the file and sends it as text/org on top of the server's \
version; the server's version cannot be taken into the file, as an Org file holds only text/org"
  "The ways out of a review of a content type that is not Org (slice M3a1).")

(defun techo-sync--ways-out (node &optional record restored)
  "Return the ways out of a review decided on NODE, in words.
Both (`techo-sync--review-ways-out'); only keeping the file when NODE
is not Org (`techo-sync--foreign-ways-out', slice M3a1), for no Org
file holds it.  RECORD, the Note's, with a move of its own to make
under another parent than NODE's: taking the server's version takes
its parent too, and drops the move (slice M3b4b).  With a Task
command to make to another status than NODE's, its keyword too, and
drops the command (slice M3c7).  Keeping the file of a Task says what
it does to its status, judged as the keep will judge it against NODE
\(`techo-sync--keep-status', RESTORED non-nil for a review `restored',
the review of slice M3c7): takes NODE's status into a keyword that
shows the status last agreed with the server, keeps the keyword and
sends its command after the file, or asks about the status first.
Pure but for the parent's name, read from the store."
  (let* ((moving (and record (techo-sync--move-wanted record)))
         (commanding (and record (techo-sync--status-wanted record)))
         (save (plist-get record :save))
         (mine (or (car (techo-sync--finished save)) "TODO"))
         (there (or (alist-get 'status (plist-get node :props)) "TODO"))
         (keep (pcase (and record (techo-sync--keep-status record save node restored))
                 ('take (concat ": " (techo-sync--keep-took-words mine there "shows")))
                 ('send (concat ": " (techo-sync--keep-sent-words mine)))
                 ('third ", once a review of its status, which both sides changed, is resolved")
                 (_ ""))))
    (when (and moving (equal (car moving) (plist-get node :parent)))
      (setq moving nil))
    (when (and commanding (equal (techo-sync--op-status (car commanding)) there))
      (setq commanding nil))
    (cond ((techo-sync--foreign-p node) techo-sync--foreign-ways-out)
          ((or moving commanding (not (equal keep "")))
           (concat "M-x techo-sync-resolve keeps the file and sends it on top of the server's \
version" keep "; C-u M-x techo-sync-resolve takes the server's version into the file"
                   (and moving (format ", its TECHO_PARENT among it, which drops the move %s"
                                       (techo-sync--parent-words (car moving))))
                   (and commanding (format ", its keyword among it, which drops the %s"
                                           (car commanding)))))
          (t techo-sync--review-ways-out))))

(defun techo-sync--keep-status (record value node &optional restored)
  "Return what keeping RECORD's file VALUE does to its Task's status, against NODE.
NODE is the server's version a review was decided on.  The status
rebase, as Decide's (`techo-sync--rebased-status', operations.md D),
from RECORD's base, B: nil when VALUE is no Task, or its keyword shows
NODE's status, so nothing is to do; `take' when its keyword shows B,
the status last agreed with the server, and NODE another: keeping the
file takes NODE's status into the keyword, and no command goes; `send'
when the person changed the status and NODE left B's, its command
going after the file; and `third' when both changed it, each to
another: the review `status'.  A review decided on the read a review
`status' resolved asked for counts the person's choice there (its
request's `:statuses'), so it is not asked again.  RESTORED non-nil, a
review `restored', a restore since: the base is no history of the
server's, and keeping the file means the file is what the person
wants, its status as its text, so a keyword other than NODE's is
`send', never `take' or `third' (the second review of slice M3c7).
The review of slice M3c7: a keep took any keyword as the person's.
Pure."
  (when (and value node (equal (plist-get value :kind) "task"))
    (let ((rebased (techo-sync--rebased-status value node (plist-get record :base)
                                               (plist-get (plist-get record :attempt) :statuses)))
          (k (or (car (techo-sync--finished value)) "TODO"))
          (v (or (alist-get 'status (plist-get node :props)) "TODO")))
      (cond ((equal k v) nil)
            (restored 'send)
            ((null rebased) 'third)
            ((equal (car rebased) k) 'send)
            (t 'take)))))

(defun techo-sync--keep-took-words (mine there verb)
  "Return, in words, why keeping the file takes THERE into a keyword showing MINE.
MINE is the status last agreed with the server, and the server's has
changed since, to THERE (`techo-sync--keep-status', `take'); VERB says
what the keyword does, \"shows\" or \"showed\".  Pure."
  (format "its keyword %s %s, the status last agreed with the server, and the server's has \
changed since, to %s, so the server's is taken" verb mine there))

(defun techo-sync--keep-sent-words (mine)
  "Return, in words, what keeping the file does to a keyword showing MINE.
The person's status, its command going after the file
\(`techo-sync--keep-status', `send').  Pure."
  (format "its keyword, %s, is kept, and its %s goes after the file"
          mine (techo-sync--status-op mine)))

(defun techo-sync--revision-words (node)
  "Return NODE's revision, and its content type when it is not Org, in words."
  (if (techo-sync--foreign-p node)
      (format "%s, %s, not Org" (plist-get node :revision) (plist-get node :content-type))
    (plist-get node :revision)))

(defun techo-sync--review-words (record decision)
  "Return the words of RECORD's review for DECISION, Decide's conflict.
A merge local text keeps out of the file says so, and what to do
\(`techo-sync--merge-in-the-way-words', M3c1's review); any other, what
both sides changed (`techo-sync--conflict-words')."
  (let ((refusal (list :refused (plist-get decision :refused)
                       :detail (plist-get decision :detail))))
    (cond ((and (plist-get decision :refused)
                (techo-sync--fixed-here-p refusal (plist-get decision :local)))
           (techo-sync--merge-in-the-way-words (techo-sync--name record)
                                               (plist-get (plist-get record :head) :revision)
                                               refusal))
          ;; Both sides changed a Task's status (slice M3c7).
          ((eq (plist-get decision :reason) 'status)
           (techo-sync--status-review-words record (plist-get record :head)))
          (t (techo-sync--conflict-words record decision)))))

(defun techo-sync--conflict-words (record decision)
  "Return the words of RECORD's review for DECISION, Decide's conflict.
What both sides changed, from which revision to which, or for a
request held back after a restore, that the server's version is not
as it was; and the ways out (`techo-sync-resolve'), those the
server's version allows (`techo-sync--ways-out', slice M3a1)."
  (let ((name (techo-sync--name record))
        (since (plist-get (plist-get record :base) :revision))
        (now (plist-get (plist-get record :head) :revision)))
    (format "%s %s; nothing is sent or written: %s"
            name
            (pcase (plist-get decision :reason)
              ((guard (and (plist-get decision :restored)
                           (plist-member (plist-get (plist-get record :attempt) :taken) :status)))
               ;; The server's status taken in a review `status' (slice M3c7); what
               ;; keeping the file then does, its ways out say (its second review).
               (let* ((taken (plist-get (plist-get record :attempt) :taken))
                      (head (plist-get record :head)))
                 (format "took the server's status, %s, into its keyword from its revision %s, \
and the server was restored since: it holds revision %s, %s"
                         (plist-get taken :status) (plist-get taken :revision)
                         (techo-sync--revision-words head)
                         (or (alist-get 'status (plist-get head :props)) "TODO"))))
              ((guard (and (plist-get decision :restored)
                           (plist-get (plist-get record :attempt) :taken)))
               ;; The server's parent taken in a review `parent' (slice M3b4b).
               (let* ((taken (plist-get (plist-get record :attempt) :taken))
                      (there (car taken)) (head (plist-get record :head)))
                 (format "took the server's parent, %s, from its revision %s, and the server \
was restored since: it holds revision %s, %s%s"
                         (if there (techo-sync--parent-name there) "the top level") (cadr taken)
                         (techo-sync--revision-words head)
                         (techo-sync--parent-words (plist-get head :parent))
                         (if (equal there (plist-get head :parent)) ""
                           (format "; keeping the file moves it %s again"
                                   (techo-sync--parent-words there))))))
              ((guard (plist-get decision :restored))
               (format "held its write on revision %s back when the server was restored, \
and the server's version is not as it was then (it holds revision %s)%s" since
                       (techo-sync--revision-words (plist-get record :head))
                       (techo-sync--life-words (plist-get record :base)
                                               (plist-get record :head)
                                               (list (plist-get (plist-get record :save)
                                                                :parent)))))
              ('content-type
               (format "is %s on the server since its revision %s, where revision %s was %s"
                       (plist-get (plist-get record :head) :content-type) now since
                       (plist-get (plist-get record :base) :content-type)))
              ('fields
               ;; A create's Decide (slice M3b1): what no merge covers.
               (format "holds another kind, content type or TECHO_AT on the server at its \
revision %s than its create sent at revision %s" now since))
              ('title (format "and the server's revision %s both changed the title of \
revision %s" now since))
              ('tags (format "and the server's revision %s both changed the tags of \
revision %s" now since))
              ('at (format "and the server's revision %s both changed the TECHO_AT of \
revision %s" now since))
              ;; A Task's dates (slice M3c5).
              ('deadline (format "and the server's revision %s both changed the deadline of \
revision %s" now since))
              ('scheduled (format "and the server's revision %s both changed the scheduled \
time of revision %s" now since))
              ((guard (plist-get decision :refused))
               (format "and the server's revision %s merge into what the file cannot hold \
\(%s)" now (plist-get decision :refused)))
              (_ (if (plist-get decision :too-large)
                     (format "and the server's revision %s both changed the body of revision \
%s, and merging them would take %d cells, more than %d" now since
                             (plist-get decision :too-large) techo-note-merge-cells)
                   (format "and the server's revision %s changed the same lines of revision %s"
                           now since))))
            (techo-sync--ways-out (plist-get record :head) record
                                  (plist-get decision :restored)))))

(defun techo-sync--undo-in-the-way-words (name refusal)
  "Return why NAME's merge is not undone when local text is in the way.
REFUSAL is inject's, writing the text before the merge into the file
\(`techo-sync-undo-problem', M3c1's review).  Pure."
  (format "what %s held before the merge cannot be written into it now: %s; %s" name
          (techo-sync--in-the-way-words refusal "the undo")
          (techo-sync--in-the-way-fix refusal "undo again" t)))

(defun techo-sync--merge-in-the-way-words (name revision refusal)
  "Return the words of NAME's review when local text is in its merge's way.
The merge of the server's REVISION is clean, but REFUSAL, inject's,
says the file's local text cannot stay in place around it (M3c1's
review): what is in the way, what to do, and what each resolve then
does.  Keeping the file sends it over the server's change, which the
file must hold too; taking the server's version drops the file's own
change.  Neither merges again.  Pure."
  (format "%s and the server's revision %s merge cleanly, but %s; nothing is sent or written: \
%s.  M-x techo-sync-resolve keeps the file and sends it over the server's version, so make the \
file hold the server's change too; C-u M-x techo-sync-resolve takes the server's version into \
the file, and the file's own change is not kept"
          name revision (techo-sync--in-the-way-words refusal "the merge")
          (techo-sync--in-the-way-fix refusal "resolve")))

(defun techo-sync--identity-words (record)
  "Return the words of RECORD's review `identity': its ID is another node's.
Its create met an echoed 412, so a node is there under its ID, and the
give-up rule's lookups found none of this enrolment's creates made it
\(the guide, \"Giving a request up\").  The node may be another Note's
whose file this one copies, or this file's own from before it was
forgotten, whose record knew it: neither is told apart here.  The way
out, what `techo-sync-forget' does for such a Note, is said before it
is taken.  Pure."
  (if (techo-sync--heading-p record)
      (format "%s's ID is already used on the server by a node this Task's creates did not \
make: it may copy another Task, or have been synced before and forgotten.  Nothing more is \
sent for it, and its heading is kept as it is.  M-x techo-sync-forget at its heading gives \
the heading a new ID, changing nothing else in it, and stops syncing the old one; save the \
file then to send it as a new Task.  The node on the server is left as it is"
              (techo-sync--name record))
    (format "%s's ID is already used on the server by a node this Note's creates did not \
make: it may copy another Note's file, or have been synced before and forgotten.  Nothing \
more is sent for it, and its file is kept as it is.  M-x techo-sync-forget gives the file \
a new ID, changing nothing else in it, and stops syncing it; enrol it then to send it as a \
new Note.  The node on the server is left as it is" (techo-sync--name record))))

(defun techo-sync--forget-identity-heading (record text)
  "Give RECORD's Task, in review `identity', a new ID; forget the old one.
TEXT is the current buffer's, visiting its Task file.  Its heading's
ID line takes a new version 7 ID, nothing else in it changed
\(`techo-sync--node-new-id'), as the person's own edit
\(`techo-sync--change-buffer'), checked first, then the record goes, in
one event: the heading stays a Task, and its next save creates it
under that ID (slice M3c4's review).  The node on the
server is left as it is.  Refused, nothing changed, when the heading
cannot take it or the buffer is read-only; or when a Note's edit waits
for this Task (R2, `techo-sync--forget-refusal')."
  (let* ((id (techo-sync--new-uuid))
         (name (techo-sync--name record))
         (refusal (techo-sync--forget-refusal record))
         (new (techo-sync--node-new-id record text id)))
    (cond
     (refusal (techo-sync--log 'user "%s" refusal))
     ((plist-get new :refused)
      (techo-sync--log 'user "%s is still synced: its heading was not given a new ID: %s; \
nothing was changed" name (plist-get new :refused)))
     (t
      (barf-if-buffer-read-only)
      (techo-sync--event
       (lambda ()
         ;; The edit first, checked: refused, it signals and the store is as
         ;; it was.  A commit failing after it leaves the new ID in the
         ;; buffer and the old record: at the next save the heading is the
         ;; old Task's ID edited in place, held, neither sent.
         (techo-sync--change-buffer text (plist-get new :text))
         (techo-store-drop-record techo-sync--store (plist-get record :id))
         (techo-sync--log 'user "%s has a new ID, %s, in its heading, and the old one is no \
longer synced: save the file to send it as a new Task" name id)))))))

(defun techo-sync--id-changed-to (file id)
  "Return the record of FILE's Task whose ID was edited in place to ID, or nil.
Its heading went from FILE at a save where a heading of ID came in with
its text (`:id-changed', `techo-sync--id-edited').  Reads the store."
  (seq-find (lambda (record) (equal (plist-get record :id-changed) id))
            (techo-sync--records-of-file file)))

(defun techo-sync--forget-edited (record id)
  "Forget RECORD's Task, whose ID was edited in place to ID: one event.
The heading of ID stays managed, and its next save creates it as a new
Task (slice M3c4's review).  The node on the server is left as it is.
Refused while a Note's edit waits for RECORD's Task (R2,
`techo-sync--forget-refusal')."
  (techo-sync--event
   (lambda ()
     (let ((refusal (techo-sync--forget-refusal record)))
       (if refusal
           (techo-sync--log 'user "%s" refusal)
         (techo-store-drop-record techo-sync--store (plist-get record :id))
         (techo-sync--log 'user "%s, whose ID this heading had, is no longer synced: save the \
file to send the heading, %s, as a new Task" (techo-sync--name record) id))))))

(defun techo-sync--identity-p (record)
  "Return non-nil when RECORD is a create in the review `identity'."
  (eq (plist-get (techo-sync-review-of record) :kind) 'identity))

(defun techo-sync--new-id-problem (record read &optional again)
  "Return why RECORD's file cannot take a new ID now, or nil.
AGAIN is what to do once it is saved, in words: forget it again, by
default.
READ is the file as `techo-sync--node-read' gave it just now, nil when it
could not be read.  The file must be RECORD's Note, its bytes those of
its last save here (`:hash'), so the person's text is the one the Note
knows; no buffer may hold unsaved edits of it, or be in the middle of
a change (`techo-sync--judge-buffers', the command under way being
this one); and nothing may block the worker's write
\(`techo-note-blocked'), nor an auto-save file be newer.  Pure but for
reading the file system."
  (let* ((file (plist-get record :file))
         (name (techo-sync--name record))
         (value (and (plist-get read :text)
                     (plist-get (techo-sync--node-project record (plist-get read :text)) :value))))
    (cond ((null value) (format "%s cannot be read as a Note" name))
          ((not (equal (plist-get read :hash) (plist-get record :hash)))
           (format "%s changed on disk since it was last saved here: save it in Emacs, \
then %s" name (or again "forget it again")))
          ((techo-sync--judge-buffers file (techo-note-buffers file) (plist-get read :text)
                                      (techo-sync--busy-p t)))
          ((techo-sync--write-blocked file (techo-note-blocked file))))))

(defun techo-sync--forget-identity (file record)
  "Forget FILE's RECORD, in the review `identity', giving its file a new ID first.
Its ID is another node's, so the same ID enrolled again would meet the
same 412 (slice M3b1).  The file takes a new version 7 ID in its
drawer, nothing else of it changed (`techo-note-new-id'), by the
worker's write, a buffer visiting it taking it too, as a merge is
written (`techo-note-replace-and-write'), outside any event; then the
record and the enrolment go, in one event.  Whatever the write cannot
be made with (`techo-sync--new-id-problem'), or a write that fails
before its rename, leaves the file and the record as they were, and
the person is told why.  A file that holds another ID already, from
such a write a crash cut before the record went, is forgotten as it
is.  Refused, nothing written, while a promotion out of the Note is
open (`techo-sync--forget-refusal', slice M3c8b's review)."
  (let* ((name (techo-sync--name record))
         (refusal (techo-sync--forget-refusal record))
         (read (and (file-readable-p file)
                    (condition-case nil (techo-sync--node-read record file) (error nil))))
         (held (plist-get (plist-get (techo-sync--node-project record (or (plist-get read :text) ""))
                                     :value)
                          :id))
         (enrolled (member (file-truename file) (techo-sync-field :enrolled))))
    (cond
     (refusal (techo-sync--log 'user "%s" refusal))
     ((and held (not (equal held (plist-get record :id))))
        (techo-sync--event
         (lambda () (techo-sync--forget-2 file record enrolled
                                         (format "%s is no longer synced: it holds a new ID \
already; enrol it to send it as a new Note" name)))))
     (t
      (let* ((id (techo-sync-uuid (truncate (* 1000 (float-time)))))
             (problem (techo-sync--new-id-problem record read))
             ;; A file node's: a Task's review `identity' takes its new ID at
             ;; its heading, in its buffer (`techo-sync--forget-identity-heading').
             (new (and (not problem) (techo-sync--node-new-id record (plist-get read :text) id)))
             (why (or problem (plist-get new :refused)
                      (condition-case failure
                          (progn
                            (techo-sync--check-lock)
                            (techo-sync--node-write record file (car (techo-note-buffers file))
                                                    (plist-get new :text) read)
                            nil)
                        ;; Renamed, its directory not synced: the file holds
                        ;; the new ID, and the next sync of it makes it last.
                        (techo-note-not-synced nil)
                        (techo-note-error (error-message-string failure))))))
        (if why
            (techo-sync--log 'user "%s is still synced: its file was not given a new ID: %s; \
nothing was changed" name why)
          (techo-sync--event
           (lambda () (techo-sync--forget-2 file record enrolled
                                           (format "%s has a new ID, %s, and is no longer \
synced; enrol it to send it as a new Note" name id))))))))))

(defun techo-sync--reviewed (record before decision mark)
  "Return RECORD, its step from state BEFORE taken, with the review it is in.
A step into the upload's `review' from another state, on DECISION, a
conflict Decide found, or a request held back after a restore that
never landed, on a node not as it was (`:restored', M2b5): the record
keeps its `:review', what a resolve needs (`techo-sync-review-of'):
the reason, `prose', `title', `tags', `at' or `content-type' (slice
M3a1), none for the held request,
whose review is `restored'; the head's revision and the words; the
head, the server's version the review was decided on; MARK, the
restore mark that read was judged under, the mark synced to.  A step
out of `review', a restore learnt, ends any review: its hold reads
the node again and decides afresh.  A review of a record at rest,
after a start again (`restored') or an undo (`undone'), is not the
table's, and stays.  Any other step: RECORD.  Pure."
  (cond ((and (eq (plist-get record :machine) 'create) (eq (plist-get record :state) 'review)
              (not (eq before 'review)) (null (plist-get record :base)))
         ;; A create's echoed 412, every given-up ID never landing: the node
         ;; under its ID is none of ours (slice M3b1).
         (plist-put record :review (list :reason 'identity
                                         :words (techo-sync--identity-words record)
                                         :mark mark)))
        ((and (eq (plist-get record :state) 'review) (not (eq before 'review))
              (or (plist-get decision :reason) (plist-get decision :restored)))
         (let ((head (plist-get record :head)))
           (plist-put record :review
                      (append (and (plist-get decision :reason)
                                   (list :reason (plist-get decision :reason)))
                              (list :revision (plist-get head :revision)
                                    :words (techo-sync--review-words record decision)
                                    :node head :mark mark)))))
        ((and (eq before 'review) (not (eq (plist-get record :state) 'review)))
         (plist-put record :review nil))
        (t record)))

(defun techo-sync--move-made-p (record node)
  "Return non-nil when NODE, a read, is RECORD's own move made, and nothing else.
NODE is under another parent than RECORD's base, the one its latest
save names, and otherwise as the base was but for its revision
\(`techo-sync--as-it-was-p'); no edit of RECORD's content is pending,
and no move of it is out or read: a move given up, as at a restore
\(`techo-sync--move-restored'), or refused, landed.  Pure."
  (let ((base (plist-get record :base)) (move (plist-get record :move)))
    (and base (consp node) (eq (plist-get record :machine) 'upload)
         (not (techo-sync-pending-p record))
         (not (memq (plist-get move :state) '(out stalled read look review)))
         (not (equal (plist-get node :parent) (plist-get base :parent)))
         (equal (plist-get (plist-get record :save) :parent) (plist-get node :parent))
         (techo-sync--as-it-was-p (thread-first (copy-sequence base)
                                                (plist-put :revision (plist-get node :revision))
                                                (plist-put :parent (plist-get node :parent)))
                                  node))))

(defun techo-sync-settle-outcome (record node mark &optional disk)
  "Return what NODE, a read of RECORD's node, settles: a Note to settle.
MARK is the restore mark the read's answer showed, nil for none.  DISK
is the hash of the file's bytes now, or nil when they were not read.
Pure.  One of:

  (unmarked . WORDS) the answer showed no mark (a proxy may strip it):
                    nothing is settled, and WORDS tell the person.
  (confirmed)       NODE is the base as it was, everything a read shows
                    (`techo-sync--as-it-was-p'): the base stands, now
                    under MARK, and nothing is written.
  (moved)           NODE is the base moved where the Note's own move
                    was for, nothing else changed, and no edit is
                    pending (`techo-sync--move-made-p'): NODE is the
                    base, under MARK, the file agrees, and nothing is
                    written or sent (slice M3b4a).
  (apply)           the ordinary feed case: the base was read under
                    MARK and NODE's revision is past it.
  (review . R)      the base's revision is not the server's, and the
                    Note has a local edit (`techo-sync-local-edit-p'),
                    or DISK is not the hash last agreed: R is the
                    record's `:review', (:revision N :words W :node
                    NODE :mark MARK), NODE and MARK what a resolve
                    rests the Note on (`techo-sync-resolved'), W
                    naming its two ways out.
  (taken . WORDS)   the same with neither: NODE is written; WORDS tell
                    the person the revision the Note held is lost."
  (let* ((base (plist-get record :base))
         (held (plist-get base :revision)) (now (plist-get node :revision))
         (name (techo-sync--name record))
         ;; A version that is not Org is named, and cannot be taken (M3a1).
         (holds (techo-sync--revision-words node))
         (ways (techo-sync--ways-out node record t))
         ;; Moved since its base: keeping the file needs that parent named
         ;; first (`techo-sync--keep-parent-problem'), as a held write's
         ;; review says (slice M3b4b).
         (moved (if (equal (plist-get node :parent) (plist-get base :parent)) ""
                  (techo-sync--life-words base node
                                          (list (plist-get (plist-get record :save) :parent))))))
    (cond ((null mark)
           (cons 'unmarked (format "%s: its read showed no restore mark (a proxy may \
strip it), so it settles nothing; it is read again at the next poll" name)))
          ((techo-sync--as-it-was-p base node) '(confirmed))
          ;; A move of its own found made (slice M3b4a, round 3).
          ((techo-sync--move-made-p record node) '(moved))
          ((and (equal (plist-get record :base-mark) mark) held now (> now held))
           '(apply))
          ((techo-sync-local-edit-p record)
           (cons 'review
                 (list :revision now
                       :words (format "%s has a local edit made on revision %s, which the \
server no longer holds (it holds revision %s%s); nothing is sent or written: %s"
                                      name held holds moved ways)
                       :node node :mark mark)))
          ((and disk (not (equal disk (plist-get record :agreed-hash))))
           (cons 'review
                 (list :revision now
                       :words (format "%s changed on disk since revision %s, which the \
server no longer holds (it holds revision %s%s); nothing is sent or written: %s"
                                      name held holds moved ways)
                       :node node :mark mark)))
          (t (cons 'taken (format "%s: the server no longer holds revision %s, which the \
Note held; its file now holds the server's revision %s" name held now))))))

;;;; Resolving a review (slice M2b2)

(defun techo-sync-review-of (record)
  "Return RECORD's review, (:kind KIND :node NODE :mark MARK); or nil.
KIND says why the Note is in review: `restored', its read after the
feed started again showed another version than its base while it had
a local edit or its file had changed (`techo-sync-settle-outcome');
`prose', `title' or `tags', both sides changed it after a final 412
\(`techo-sync-decide', the review's `:reason'); `undone', the person
undid a merge (`techo-sync-undo-merge', the review's `:undone').  NODE
is the server's version the review was decided on, and MARK the
restore mark its read showed: a resolve rests the Note on them
\(`techo-sync-resolved').  NODE is nil for a review an earlier build
kept.  Nil for a Note not in review.  Pure."
  (let ((review (plist-get record :review)))
    (and review
         (list :kind (cond ((plist-get review :reason))
                           ((plist-get review :undone) 'undone)
                           (t 'restored))
               :node (plist-get review :node) :mark (plist-get review :mark)))))

(defun techo-sync--agreed-for (node text &optional record)
  "Return what NODE means for a Note file holding TEXT: (:text NEW :value V).
NEW is TEXT with NODE written in (`techo-note-inject'), and V its
projection: what the file would hold and agree, had it taken NODE, as
a feed write's acknowledgement agrees it (`techo-sync--acknowledge').
Or inject's refusal, (:refused RULE :detail DETAIL).  RECORD is the
node's record, nil for a file node: NODE goes into its node in TEXT,
and V is that node's (the node seam): a Task's goes into its subtree
alone, its keyword showing NODE's status (slice M3c5).  Pure."
  (let ((injected (techo-sync--node-inject record text (techo-sync--node-value node))))
    (if (plist-get injected :refused)
        injected
      (list :text (plist-get injected :text)
            :value (plist-get (techo-sync--node-project record (plist-get injected :text))
                              :value)))))

(defun techo-sync--review-ended (record)
  "Return RECORD with its review ended: at rest in `idle', nothing of it held.
The review goes (`:review'), and what the Note kept of the write the
review held back: the request a 412 refused (`:attempt'), given-up IDs
and their requests (`:given-up', `:kept'), a refusal and its code, the
head read, the result, a wait (`:waiting'), and an edit held since the
Note left the server's trash (`:untrashed', slice M3a4): the person's
resolve releases it.  A revision the feed
left waiting (`:behind') still waits, its words no longer the
review's: the next poll reads it.  A key it does not hold is not
added.  Pure."
  (let ((record (plist-put (copy-sequence record) :state 'idle)))
    (dolist (key '(:review :attempt :given-up :kept :refused :refusal-code :head :result
                           :waiting :untrashed))
      (when (plist-get record key) (setq record (plist-put record key nil))))
    (when (plist-get record :behind)
      (setq record (plist-put record :behind
                              (plist-put (copy-sequence (plist-get record :behind)) :why
                                         "its review was resolved, and the next poll reads it"))))
    record))

(defun techo-sync--unheld (record)
  "Return RECORD with no save held for a limit (`:prechecked'): RECORD itself.
A key it does not hold is not added."
  (if (plist-get record :prechecked) (plist-put record :prechecked nil) record))

(defun techo-sync-resolved (record text)
  "Return RECORD, in review, resolved to keep its file, whose text is TEXT.
The Note rests on the server's version the review was decided on, its
base, under the restore mark its read showed, its base's mark
\(`techo-sync-review-of'); its agreement is what that version means
for this file (`techo-sync--agreed-for'), the hash of those bytes the
hash agreed.  TEXT's projection is the latest save, and its bytes'
hash the save's: so TEXT, which differs, is a local edit still to
send, and the next dispatch sends it, `If-Match' that revision, under
that mark.  Should the server have moved on since, that write meets a
412 or a `restored' as any write does.  The review ends
\(`techo-sync--review-ended').  A Note to settle stays so (`:settle'):
a start again since the review put its node in doubt, so nothing is
sent till the Note's read settles it.  A revision the feed left
waiting past the review's node still waits; one the node holds waits
no more (`techo-sync-behind-settled').  The file is not changed.  TEXT
is one `techo-sync-resolve-problem' passes, so within every limit: no
save is held (`:prechecked').  A version the file cannot take, one that
is not Org (`techo-sync--foreign-p', slice M3a1), means nothing for it:
no agreement, so the file is an edit to send, as text/org.  Pure."
  (let* ((review (techo-sync-review-of record))
         (agreed (techo-sync--agreed-for (plist-get review :node) text record)))
    (thread-first (techo-sync--review-ended record)
                  (plist-put :base (plist-get review :node))
                  (plist-put :base-mark (plist-get review :mark))
                  (plist-put :agreed (plist-get agreed :value))
                  (plist-put :agreed-hash (and (plist-get agreed :text)
                                               (techo-sync--node-hash
                                                record (plist-get agreed :text))))
                  (techo-sync--unheld)
                  (plist-put :save (plist-get (techo-sync--node-project record text) :value))
                  (plist-put :hash (techo-sync--node-hash record text))
                  (techo-sync--with-context text)
                  (techo-sync-behind-settled))))

(defun techo-sync-resolve-problem (record read &optional theirs modified synced gone)
  "Return why RECORD's review may not be resolved now, or nil.
READ is its file as `techo-sync--node-read' gives it, nil when it cannot be
read.  THEIRS non-nil takes the server's version; nil keeps the file.
MODIFIED is non-nil when a buffer visiting the file has unsaved edits.
SYNCED is the restore mark synced to.  In words for the person, the
first of: the Note is not in review, or its review, an earlier
build's, keeps no server version; it is stopped, or its ID is in two
files (`techo-sync--own-hold'); a write into its file, an undo's among
them, is not acknowledged yet (`techo-sync--intent-words'); taking the
server's version, the node is gone on the server; a 412's review
\(slice M2b3) whose read showed another mark than SYNCED, or whose Note
is held: a restore came
that the Note did not take (a `restored' or `undone' review keeps its
older mark: its Note is to settle, and sends nothing till its read
does); a request of it is out or owed; keeping
the file, a buffer has unsaved edits, for the saved text is what
goes; the file cannot be read, is
not valid text, or is no Note this slice syncs; its TECHO_KIND is not
its node's kind (`techo-sync--kind-clash', slice M3b2); taking the server's
version, it is not Org (`techo-sync--foreign-p'), which no Org file
holds; keeping the file, it is past a limit of the server's
\(`techo-sync-precheck'), so it would never be sent (slice M3a1); the
server's version cannot be written into it.  Taking the server's
version, a buffer's edits hold its write, as they hold a feed write's.
Keeping the file sends its TECHO_AT, and sends it as text/org on a
version that is not Org (slice M3a1).  GONE non-nil: nothing is at the
file's name, deleted here, and that is said in place of a file that
cannot be read, with the way out (slice M2d2).  A Task is resolved as
a Note is, in its own subtree (slice M3c5); taking the server's
version that left the status alone writes it with the person's keyword
kept, and the Task command then goes (the status rebase, slice M3c6's
review); one of a third status, both sides having changed it, is
taken with its status, the person's choice (slice M3c7).  A review
`status' rests on no version of the server's but reads the head again,
so the server's version is not judged against the file here, nor the
file's parent against it.
Pure."
  (let* ((name (techo-sync--name record))
         (review (techo-sync-review-of record))
         (node (plist-get review :node))
         (hold (techo-sync--own-hold record))
         (text (plist-get read :text))
         (projected (and text (techo-sync--node-project record text)))
         ;; A review `status' reads the head again either way (slice M3c7).
         (agreed (and node (plist-get projected :value) (not (techo-sync--foreign-p node))
                      (not (eq (plist-get review :kind) 'status))
                      (techo-sync--agreed-for node text record)))
         (limit (and node (not theirs) (plist-get projected :value)
                     (techo-sync-precheck (plist-get projected :value) node))))
    (cond ((null review)
           (format "%s is not in review: there is nothing to resolve" name))
          ((eq (plist-get review :kind) 'identity)
           ;; No version of the server's is ours to rest on (slice M3b1).
           (techo-sync--identity-words record))
          ((null (plist-get review :node))
           (format "%s's review was kept by an earlier build, with no server version to \
rest on: forget the Note, then enrol it again" name))
          (hold (format "%s cannot be resolved now: %s" name hold))
          ;; A write not acknowledged, an undo's among them: its recovery
          ;; decides the file first.
          ((plist-get record :intent) (techo-sync--intent-words record))
          ((and theirs (plist-get record :gone))
           (format "%s is gone on the server, so there is no server version to take: %s"
                   name (plist-get record :gone)))
          ((and (not (memq (plist-get review :kind) '(restored undone)))
                (or (plist-get record :held)
                    (and synced (not (equal (plist-get review :mark) synced)))))
           (format "%s's review was decided on a version read before the server was \
restored, and the Note did not take that restore: nothing is sent or written.  Forget the \
Note, then enrol it again" name))
          ((or (plist-get record :in-flight) (plist-get record :owed))
           (format "%s has a request out: resolve it once its answer is in" name))
          ((and modified (not theirs))
           (format "%s has unsaved edits in a buffer: save first, then resolve, which \
sends the saved file" name))
          ((and (null read) gone)
           (format "%s was deleted here, and resolving its review needs its file: %s" name
                   (techo-sync--deleted-way-out record)))
          ((null read) (format "%s cannot be read: make it readable, then resolve" name))
          ((plist-get read :refused)
           (format "%s is not valid text (%s): fix it, then resolve" name
                   (techo-sync--refusal-words read)))
          ;; A Task whose file's context moved outside Emacs: neither its
          ;; file is sent, nor the server's version written (M3c5's review).
          ((techo-sync--context-held-words record text)
           (format "%s cannot be resolved: %s" name
                   (techo-sync--context-held-words record text)))
          ((plist-get projected :refused)
           (format "%s is not a Note this slice can sync (%s): fix it, then resolve" name
                   (techo-sync--refusal-words projected)))
          ;; Its kind edited: neither way out is right till it is put back,
          ;; and forgetting it would make a second node (slice M3b2).
          ((techo-sync--kind-clash record (plist-get projected :value))
           (format "%s cannot be resolved: %s; put the kind back to %s and save, then resolve"
                   name
                   (techo-sync--kind-clash record (plist-get projected :value))
                   (techo-sync--kind-of record)))
          ;; A move whose request may still land (slice M3b4a).  Taking the
          ;; server's version drops a move only to make or refused (slice
          ;; M3b4b): its parent line is the server's.  No review opens over
          ;; a move out or stalled: Decide needs content sent, which waits
          ;; while a move is out; a settle read reviews only after a
          ;; restore, which puts such a move at rest first
          ;; (`techo-sync--restore-learned'); an undo is refused then
          ;; (`techo-sync-undo-problem').  It stays as a guard.
          ((and theirs (memq (plist-get (plist-get record :move) :state) '(out stalled)))
           (format "%s cannot take the server's version: its move %s was sent and may still \
land.  Resolve once it is answered; M-x techo-sync-resume sends a stalled one again" name
                   (techo-sync--parent-words (techo-sync--moved-parent record))))
          ;; Its parent another than the version it would rest on: kept,
          ;; the file would name another parent than its node's, with no
          ;; move to send (M3b3), whoever moved it (M3b3b).  A review
          ;; `parent' keeps it with a move (slice M3b4b), and so does a
          ;; review its read opened, for the parent chosen there (M3c8d).
          ((and (not theirs) (not (memq (plist-get review :kind) '(parent status)))
                (techo-sync--keep-parent-problem record (plist-get projected :value) node))
           (format "%s cannot be resolved keeping the file: %s" name
                   (techo-sync--keep-parent-problem record (plist-get projected :value) node)))
          ((and theirs (techo-sync--foreign-p node))
           (format "the server's version of %s is %s, not Org, which Techo does not write into \
an Org file: keep the file instead, with M-x techo-sync-resolve, which sends it as text/org"
                   name (plist-get node :content-type)))
          (limit
           (format "%s cannot be resolved keeping the file: %s; bring it within that limit and \
save, then resolve" name (techo-sync--limit-words limit)))
          ;; A Task's status no keyword of its file shows (decision C7).
          ((techo-sync--keyword-refusal-p agreed)
           (format "the server's version cannot be written into %s: %s" name
                   (techo-sync--keyword-words agreed node "resolve again")))
          ((plist-get agreed :refused)
           (format "the server's version cannot be written into %s (%s): forget the \
Note, then enrol it again" name (techo-sync--refusal-words agreed))))))

(defun techo-sync--keep-parent-problem (record value node)
  "Return why RECORD's review may not be resolved keeping the file VALUE; or nil.
VALUE is the file's projection, NODE the server's version the review
was decided on, which keeping the file rests the Note on
\(`techo-sync-resolved'): the file must name NODE's parent, for nothing
sends a parent change and a keep writes no file (slice M3b3b).  A
parent the person changed is said as a save of it is
\(`techo-sync--parent-moved'); so is the parent they chose in a review
`parent' kept before this one, against NODE's (slice M3c8d,
`techo-sync--parent-kept-p'): keeping the file then sends it as a
move.  Any other move made on the server names its new parent and both
ways out.  Pure but for the parents' names, read from the store."
  (and value node (not (equal (plist-get value :parent) (plist-get node :parent)))
       (if (or (equal (plist-get node :parent) (plist-get (plist-get record :base) :parent))
               (techo-sync--parent-kept-p record value node))
           (techo-sync--parent-moved record value)
         (format "the server's version it would rest on was moved %s, and its TECHO_PARENT \
names %s: nothing was sent.  Name that parent in it and save, then resolve; or C-u M-x \
techo-sync-resolve takes the server's version"
                 (techo-sync--parent-words (plist-get node :parent))
                 (if (plist-get value :parent)
                     (techo-sync--parent-name (plist-get value :parent))
                   "no parent")))))

(defun techo-sync--parent-kept-p (record value node)
  "Return non-nil when VALUE's parent, not NODE's, is the choice made in RECORD.
RECORD is in a review that a read made after a review `parent' was kept
opened, NODE that read's head.  The request of that read carries the
person's choice (`techo-sync--parent-resolved'): the parents that stand
for the base's (`:parents', the server's then and the base's own) and
the save it was made of (`:value').  NODE is under one of those, and
VALUE, the file's projection, names the parent that save named: the
difference is the move the person chose, still to make.  A parent
named since, or a NODE moved since, is no choice made.  Only in a
review of content, which a read opened on a field both sides changed:
in a review `restored' or `undone', which a restore or an undo opened,
the request may still be on the record, but its choice was made on a
server that is no more, and keeping the file needs NODE's parent
named first, as the review's words say (M3c8d's review).  Slice M3c8d;
the known fault of M3b4b.  Pure."
  (let ((attempt (plist-get record :attempt)))
    (unless (memq (plist-get (techo-sync-review-of record) :kind) '(restored undone))
      (and (member (plist-get node :parent) (plist-get attempt :parents))
           (equal (plist-get value :parent) (plist-get (plist-get attempt :value) :parent))))))

(defun techo-sync--refusal-words (refusal)
  "Return REFUSAL, a (:refused RULE :detail DETAIL), as \"RULE DETAIL\"."
  (string-trim (format "%s %s" (plist-get refusal :refused)
                       (or (plist-get refusal :detail) ""))))

(defun techo-sync-behind-p (record)
  "Return non-nil when RECORD's Note is behind the server, and not gone.
A newer revision of it waits (`:behind'), and a poll tries it again."
  (and (plist-get record :behind) (not (plist-get record :gone))))

(defun techo-sync-catch-up-p (record)
  "Return non-nil when a poll is to read RECORD's Note again: behind, not gone.
Not while the last read of it, at the revision that waits or past it,
showed a cause only a read sees (`:tried'): a newer revision waiting
lets one read more.  A Note to settle since the feed started again
\(`:settle', either value) is read at every poll, gone or not, till
its read settles it."
  (let ((behind (plist-get record :behind)))
    (or (and (plist-get record :settle) t)
        (and (techo-sync-behind-p record)
             (< (or (plist-get behind :tried) 0) (plist-get behind :revision))))))

(defun techo-sync-behind-after (behind revision why &optional tried shown)
  "Return a Note's `:behind' once REVISION waits for WHY; BEHIND is its last.
The highest revision known to wait is kept: REVISION nil adds none.
WHY is what the person is told.  TRIED, given when a read of the
node at that revision showed a cause only a read sees, is kept as
`:tried', the revision raised to it at least; else the last one's.
SHOWN, (PARENT), the parent the node that waits is under, when
REVISION is the highest known, is kept as `:parent', nil for the top
level, whatever the base's: the base may move before it is used, so
it is compared with the base only where it is used
\(`techo-sync--newer-parent', slice M3b3b; M3b4a's round 3).  Else the
last one's."
  (let* ((tried (or tried (plist-get behind :tried)))
         (newest (max (or revision 0) (or (plist-get behind :revision) 0) (or tried 0)))
         (parent (cond ((and shown revision (>= revision newest)) shown)
                       ((plist-member behind :parent) (list (plist-get behind :parent))))))
    (append (list :revision newest :why why)
            (and tried (list :tried tried))
            (and parent (list :parent (car parent))))))

(defun techo-sync-read-unanswered-p (status)
  "Return non-nil when a node read's STATUS is no answer the feed can take.
None at all, a 401, a 429 or a 5xx: the server did not answer for the
Note, so the Note is not behind for it."
  (or (null status) (memql status '(401 429)) (>= status 500)))

(defun techo-sync-behind-settled (record)
  "Return RECORD with no `:behind' once its base is at the revision that waits.
And with no `:untrashed' once its base is at the revision the feed
showed out of the trash, or past it (slice M3a4): its base holds it
now, so nothing of it waits for the person.  Changed in place, and
only then; none is added where none was."
  (let ((behind (plist-get record :behind))
        (untrashed (plist-get record :untrashed))
        (revision (or (plist-get (plist-get record :base) :revision) 0)))
    (when (and behind (>= revision (plist-get behind :revision)))
      (setq record (plist-put record :behind nil)))
    (when (and untrashed (>= revision (plist-get untrashed :revision)))
      (setq record (plist-put record :untrashed nil)))
    record))

;;;###autoload
(defun techo-sync-poll ()
  "Ask the feed what changed since the stored cursor, and apply it.
First each Note behind the server is tried again.  A stopped feed
starts again from the same cursor.  During a page, the poll is kept
for when the page ends.  During the client-wide wait the server is
tried now, with one request (`techo-sync--ask-now').  What the polls
told once is told again (`techo-sync--say-once'): the person asked.
A feed the loop guard stopped (`:fresh') starts again: the guard keeps
the timer's polls from a loop, not the person's.  When no store opens,
return why (`techo-sync--command')."
  (interactive)
  (setq techo-sync--moves-tried nil)
  (setq techo-sync--said nil)
  (when (plist-get techo-sync--feed :fresh)
    (setq techo-sync--feed (plist-put (copy-sequence techo-sync--feed) :fresh nil)))
  (techo-sync--command-now #'techo-sync--poll))

(defun techo-sync--poll-timer ()
  "Poll, for the poll timer: a store that cannot open is logged.
A tick is no command of the person's: during the client-wide wait it
marks the feed wanted and sends nothing, no probe at once, and what a
poll told once it does not tell again (`techo-sync--say-once').  After
a 401 its polls send nothing, but still decide the worker's writes and
judge the Notes behind.  An interval set without Customize, so that
the timer no longer repeats at `techo-sync--poll-seconds', is taken
first: the tick arms the timer again, or disarms it, and polls no
more (`techo-sync--arm-poll').  An error in the poll is told once and
goes no further: the next tick polls again."
  (let ((armed (and techo-sync--timer (timer--repeat-delay techo-sync--timer)))
        (seconds (techo-sync--poll-seconds)))
    (if (and armed (not (and seconds (= seconds armed))))
        (techo-sync--arm-poll)
      (condition-case problem
          (techo-sync--background #'techo-sync--poll)
        (error (techo-sync--say-once 'tick 'user
                                     (format "an error in the poll: %s; %s"
                                             (error-message-string problem)
                                             (techo-sync--again-words))))))))

(defun techo-sync--poll ()
  "Ask the feed what changed, the store open first; see `techo-sync-poll'.
The worker's writes not acknowledged are decided before the page is
asked (`techo-sync--recover-intents'), and then each Note behind the
server is judged again (`techo-sync--judge-behind').  What the polls
told once of a Note's cause that has cleared is forgotten
\(`techo-sync--said-sweep').  Then each file that is owed a move to or
from its local trash moves, or is told why it waits
\(`techo-sync--owed-moves', slice M2d1)."
  (techo-sync--open)
  (techo-sync--recover-intents)
  (techo-sync--said-sweep)
  (techo-sync--owed-moves)
  (if (plist-get techo-sync--feed :page)
      (setq techo-sync--feed (plist-put techo-sync--feed :again t))
    (setq techo-sync--feed (list :wanted t :fresh (plist-get techo-sync--feed :fresh))))
  (techo-sync--judge-behind)
  (techo-sync--pump))

(defun techo-sync-feed-stop ()
  "Return why the feed stopped, or nil."
  (plist-get techo-sync--feed :stop))

;;;###autoload
(defun techo-sync-behind (file &optional tell position)
  "Return why FILE's Note does not hold the server's newest version, or nil.
In words for the person: a write into its file held by a buffer
\(`:held' on its intent, `techo-sync--intent-words'); in review after
the feed started again (`:review'), its node gone on the server
\(`:gone'), to settle since the feed started again and held (`:settle'
with `:behind'): its read held, or, read, its write held (`:settle'
`read'); its latest save held for a limit, of which nothing is sent
till a save within it (`techo-sync-precheck-hold', slice M3a1); or a
newer revision waiting (`:behind').  With no store open,
nil: no store is opened.  Interactively, on the file the current
buffer visits, TELL is non-nil: the person is told that, and also why
the feed stopped (`techo-sync-feed-stop') and why nothing is sent now,
the server failing (`techo-sync-down'), whatever FILE's Note: the
polls tell those once (slice M2c3).  In a Task file, FILE's Note is the
Task at POSITION, point when interactive (`techo-sync--node-at')."
  (interactive (list (or (buffer-file-name)
                         (user-error "Techo: this buffer visits no file"))
                     t (point)))
  (let ((why (let ((techo-sync--position position)) (techo-sync--behind-words file))))
    (when tell
      (techo-sync--log 'user "%s"
                       (string-join
                        (delq nil (list (format "%s: %s" (file-name-nondirectory file)
                                                (or why "nothing of the server's waits for it"))
                                        (and (techo-sync-feed-stop)
                                             (concat "the feed stopped: " (techo-sync-feed-stop)))
                                        (techo-sync-down)))
                        "\n")))
    why))

(defun techo-sync--behind-words (file)
  "Return why FILE's Note does not hold the server's newest version, or nil.
See `techo-sync-behind'.  FILE may also be the name a Note had before
its text went to its local trash (slice M2d1).  Last, a create waiting
on its parent's, or orphaned (`techo-sync--wait-words', slice M3b3)."
  (let ((record (and techo-sync--store (techo-sync--node-at file))))
    (techo-sync--and-held-words
     record
     (cond ((plist-get (plist-get record :intent) :held) (techo-sync--intent-words record))
           ;; A promotion out of it open (slice M3c8b).
           ((plist-get record :promotion)
            (format "a TODO is being promoted out of it: %s" (techo-sync--promotion-words record)))
          ;; Its file deleted here: what holds it or brings it back (M2d2).
          ((and record (techo-sync--deleted-here-p record))
           (format "%s%s" (if (plist-get record :behind)
                              (format "revision %s waits: "
                                      (plist-get (plist-get record :behind) :revision))
                            "")
                   (techo-sync--gone-file-words record)))
          ((plist-get record :review)
           (format "in review, revision %s: %s"
                   (plist-get (plist-get record :review) :revision)
                   (plist-get (plist-get record :review) :words)))
          ((and record (techo-sync--move-words record)))
          ((plist-get record :gone)
           (format "gone on the server: %s" (plist-get record :gone)))
          ((and (eq (plist-get record :settle) 'read) (plist-get record :behind))
           (format "read again since the feed started again, not yet taken: %s"
                   (plist-get (plist-get record :behind) :why)))
          ((and (plist-get record :settle) (plist-get record :behind))
           (format "to read again since the feed started again: %s"
                   (plist-get (plist-get record :behind) :why)))
          ;; A Task command waiting for it says so (slice M3c6's second review).
          ((and record (techo-sync--status-waits-words record)))
          ((plist-get record :behind)
           (format "revision %s waits: %s"
                   (plist-get (plist-get record :behind) :revision)
                   (plist-get (plist-get record :behind) :why)))
          ;; Its edit waiting for the Task promoted out of it (D9, slice M3c8b).
          ((and record (techo-sync--dependency-words record)))
          ;; A create waiting on its parent's, or orphaned (slice M3b3).
          ((and record (not (techo-sync-precheck-hold record)))
           (techo-sync--wait-words record))))))

(defun techo-sync--and-held-words (record why)
  "Return WHY, a reason RECORD's Note is behind, with its hold for a limit.
Either alone, or both, the hold's last (slice M3a1): a held Note gone
on the server, or with a newer revision waiting, says both."
  (let ((held (and record (techo-sync-precheck-hold record))))
    (if (null held)
        why
      (let ((words (format "not sent: %s; %s" (techo-sync--limit-words held)
                           (techo-sync--hold-tail held))))
        (if why (concat why "; " words) words)))))

(defun techo-sync--feed-stop (why)
  "Stop the feed and say WHY.  The stored cursor stays where it was.
The next poll starts it again; a stop that comes back the same way is
told once (`techo-sync--say-once')."
  (setq techo-sync--feed (list :stop why))
  (techo-sync--say-once 'feed 'stop (concat "the feed stopped: " why)))

(defun techo-sync--say-once (key level words)
  "Log WORDS at LEVEL for the cause KEY, unless they were told for it last.
Then they go at `step', not shown: a cause that stands at every poll,
the timer's, is told once, and again when its words change (slice
M2c3).  The feed's words (KEY `feed') are forgotten once a page is
applied (`techo-sync--page-done'); a Note's, KEY (KIND . ID), once its
cause clears (`techo-sync--said-sweep'); the cause of the client-wide
wait (KEY `wait', `techo-sync--server-answered') when the wait ends
\(`techo-sync--down-clear'); an error in a tick (KEY `tick') never.  All
are when the person polls or signs in, and when the session ends.
Return WORDS."
  (techo-sync--log (if (equal words (alist-get key techo-sync--said nil nil #'equal)) 'step level)
                   "%s" words)
  (setf (alist-get key techo-sync--said nil nil #'equal) words))

(defun techo-sync--said-sweep ()
  "Forget what the polls told once of a Note whose cause has cleared.
A write not decided, or a sync that failed again (KEY (intent . ID) or
\(synced . ID)), once the Note holds no write intent; a read to settle
that showed no mark ((unmarked . ID)), once it is not to settle.  A
Note forgotten meanwhile is forgotten here too.  The words of a move
to or from a local trash ((move . ID), slice M2d1) stay: the next
move's differ from the last, so each is told."
  (setq techo-sync--said
        (seq-remove (lambda (entry)
                      (let ((key (car entry)))
                        (and (consp key)
                             (let ((record (techo-sync-record (cdr key))))
                               (pcase (car key)
                                 ((or 'intent 'synced) (not (plist-get record :intent)))
                                 ('unmarked (not (plist-get record :settle)))
                                 ('promotion (not (plist-get record :promotion))))))))
                    techo-sync--said)))

(defun techo-sync--again-words ()
  "Return when the feed is asked again, in words for the person.
Signed out, after a 401, nothing is sent till a login; else, while the
poll timer is armed, Techo polls by itself, at the interval the timer
repeats at, whatever the option holds now; else the person polls."
  (cond ((null techo-sync--key) "log in again, then poll")
        (techo-sync--timer
         (format "Techo polls again within %g s" (timer--repeat-delay techo-sync--timer)))
        (t "poll again later")))

(defun techo-sync--feed-paused (words)
  "End the feed's turn, a request of it not answered, for WORDS.
The stored cursor stays.  While the client-wide wait holds anything
back, the server failed, and the feed still wants its page, which goes
once the probe is answered, not at the next poll (slice M2c3); the
wait's own line said why, so WORDS are not shown.  Else the next poll
asks again, and WORDS are told once (`techo-sync--say-once')."
  (let ((waiting (plist-get techo-sync--down :until)))
    (setq techo-sync--feed
          (and waiting (list :wanted t :fresh (plist-get techo-sync--feed :fresh))))
    (if waiting
        (techo-sync--log 'step "%s" words)
      (techo-sync--say-once 'feed 'user words))))

(defun techo-sync--settle-due-p (record)
  "Return non-nil when RECORD is to settle once the feed begins again.
An upload record with a base and no write out: at rest, refused,
stopped, gone or in review.  A record with a write out stays with its
machine, which holds it after a restore; a create has no base yet."
  (and (eq (plist-get record :machine) 'upload)
       (plist-get record :base)
       (null (plist-get record :attempt))))

(defun techo-sync--start-again (why)
  "Start the feed again for WHY: the guide's \"the first time\".
In the event open, the cursor and its seq go, and each Note at rest
is to be read again (`techo-sync--settle-due-p'): it gets `:settle'
and loses `:behind', whose revision is no longer the server's to
compare.  A mark of a node gone, or of a stop, stays till the Note's
read decides it.  All in the event's one commit.  In memory the feed
keeps only whether it is wanted.  The feed then asks `latest' first,
then reads each Note, then the page (`techo-sync--feed-ask')."
  (techo-store-set-field techo-sync--store :cursor nil)
  (techo-store-set-field techo-sync--store :seq nil)
  (dolist (id (techo-store-ids techo-sync--store))
    (let ((record (techo-sync-record id)))
      (when (techo-sync--settle-due-p record)
        (when (plist-get record :behind) (setq record (plist-put record :behind nil)))
        (techo-store-put-record techo-sync--store id (plist-put record :settle t)))))
  (setq techo-sync--feed (and (plist-get techo-sync--feed :wanted) (list :wanted t)))
  (techo-sync--log 'user "the feed starts again (%s): each Note is read again before \
the next page" why))

(defun techo-sync-latest-position (answer)
  "Return (CURSOR . SEQ) from ANSWER, the feed's end, `latest'; or nil.
A 200 whose cursor is text of 1 to `techo-sync-cursor-bound' bytes;
SEQ is nil unless a whole number.  For the sign-in and the feed."
  (let* ((json (techo-sync--json answer)) (cursor (alist-get 'cursor json))
         (seq (alist-get 'seq json)))
    (and (eql (plist-get answer :status) 200) (stringp cursor)
         (< 0 (string-bytes cursor) (1+ techo-sync-cursor-bound))
         (cons cursor (and (natnump seq) seq)))))

(defmacro techo-sync--feed-guarded (&rest body)
  "Run BODY, a step of the feed; any error stops the feed, once.
No store open (`techo-sync-not-open') is no error of the feed: it goes
on up, and the feed is not stopped, since the session was closed."
  (declare (indent 0) (debug t))
  `(condition-case problem
       (progn ,@body)
     (techo-sync-not-open (signal (car problem) (cdr problem)))
     (error (techo-sync--feed-stop
             (format "an error while applying the feed: %s"
                     (error-message-string problem))))))

(defun techo-sync--send-page ()
  "Ask for the page after the stored cursor."
  (techo-sync--send (techo-sync-page-request (techo-sync-field :cursor)
                                             techo-sync-page-limit)
                    "page"
                    (lambda (answer _token)
                      (techo-sync--feed-guarded
                        (techo-sync--page-answer answer)))))

(defun techo-sync--send-latest ()
  "Ask for the feed's end, `latest', when it has no cursor: starting again."
  (techo-sync--send (techo-sync-sync-request) "latest"
                    (lambda (answer _token)
                      (techo-sync--feed-guarded
                        (techo-sync--latest-answer answer)))))

(defun techo-sync--latest-answer (answer)
  "Keep the cursor ANSWER, to the feed's `latest', gives; then judge the Notes.
The answer goes through the client's sync first
\(`techo-sync--feed-marked-p').  Its cursor is kept in an event, with no
seq: the first page's is not known.  Then each Note to settle or behind
is judged (`techo-sync--judge-behind'), and read before the page.  The
feed remembers the cursor (`:fresh') till a page is applied, so a 410
to it, the mark unchanged, stops the feed rather than start again.  An
answer with no cursor ends the feed's turn (`techo-sync--feed-paused'):
the next poll asks again, or the probe's answer, the server failing."
  (when (techo-sync--feed-marked-p answer)
    (let ((position (techo-sync-latest-position answer)))
      (if (null position)
          (techo-sync--feed-paused
           (format "the feed's start got no cursor (%s %s): %s"
                   (or (plist-get answer :status) (plist-get answer :error))
                   (or (alist-get 'code (techo-sync--json answer)) "")
                   (techo-sync--again-words)))
        (techo-sync--event
         (lambda () (techo-store-set-field techo-sync--store :cursor (car position))))
        (setq techo-sync--feed (plist-put techo-sync--feed :fresh (car position)))
        (techo-sync--judge-behind)))))

(defun techo-sync--judge-behind ()
  "Judge again each Note behind the server, for this poll.
In the store's order, by its record and its file as a feed item is
\(`techo-sync-note-hold', `techo-sync--file-problem',
`techo-sync--write-problem'): one whose cause stands stays behind, in
fresh words, and nothing is read for it; the others are read before
the next page (`:catch-up', `techo-sync--feed-ask').  A Note gone on
the server is not judged, nor one whose last read showed a cause only
a read sees (`techo-sync-catch-up-p').  An error judging one Note
leaves it behind, its words naming the error, and the others go on;
no store open still goes up.  Outside any event, as the feed's items
are.

A Note to settle since the feed started again is read, unless
stopped, in two files or holding a write not acknowledged
\(`techo-sync--read-hold'): a confirmation needs no write, so neither a
local edit nor its file holds the read back.  A Note whose write a
buffer holds (`:held' on its intent) is not judged: its recovery, at
the start of this poll, told why (slice M2c1).  A Note whose edit is
held for the server's trash, and not stopped nor in two files, is
behind in the words of that hold (`techo-sync--trash-words', slice
M3a4): the person's save or resume sends it, never a read.  A Task
whose only work is its command (`techo-sync--status-alone-p') is
judged and read as any Task behind: the version is written by the
status rebase, and the command goes after it (slice M3c6's second
review).  Then each Task made on another device that waits to arrive
\(`techo-sync--judge-arrivals', slice M3c8c)."
  (let ((ready nil))
    (techo-sync--feed-guarded
      (dolist (id (techo-store-ids techo-sync--store))
        (let ((record (techo-sync-record id)))
          ;; A write held by a buffer is told in its recovery's words alone.
          (when (and (techo-sync-catch-up-p record)
                     (not (plist-get (plist-get record :intent) :held)))
            (condition-case problem
                (let* ((record (techo-sync--conflict-settled record))
                       (why (if (plist-get record :settle)
                                (techo-sync--read-hold record)
                              (or (techo-sync--trashed-held record)
                                  ;; An edit held for the trash waits for the person (M3a4);
                                  ;; a Task command alone is read and written as any Task
                                  ;; behind, and goes after (slice M3c6's second review).
                                  (and (not (techo-sync--own-hold record))
                                       (not (techo-sync--status-alone-p record))
                                       (techo-sync--trash-words record))
                                  (techo-sync-note-hold record)
                                  (techo-sync--file-problem record)
                                  (techo-sync--write-problem id record)))))
                  (if why
                      (techo-sync--fall-behind id nil why)
                    (push id ready)))
              (techo-sync-not-open (signal (car problem) (cdr problem)))
              (error (techo-sync--fall-behind
                      id nil (format "it could not be judged: %s"
                                     (error-message-string problem)))))))))
    (unless (plist-get techo-sync--feed :stop)
      (setq techo-sync--feed (plist-put techo-sync--feed :catch-up (nreverse ready))))
    ;; The Tasks made elsewhere that wait, judged again (slice M3c8c).
    (let ((arrive (techo-sync--feed-guarded (techo-sync--judge-arrivals))))
      (unless (plist-get techo-sync--feed :stop)
        (setq techo-sync--feed (plist-put techo-sync--feed :arrive arrive))))))

(defun techo-sync--feed-ask ()
  "Put the feed's next request on the wire: a behind Note's read, then the page.
With no cursor, starting again, `latest' goes first, before any read
\(`techo-sync--send-latest').  The Notes the poll judged ready to catch
up (`:catch-up') are read first, one at a time in the store's order,
each once (`techo-sync--read-node'); then the Tasks made elsewhere
that wait and can arrive now (`techo-sync--next-arrival', slice
M3c8c).  One no longer to be read is passed over
\(`techo-sync-catch-up-p'): caught up since, gone, forgotten, or just
read by an earlier poll's catch-up and shown to hold a cause only a
read sees.  One whose own record holds it now,
stopped, in two files, or, to settle, holding a write not
acknowledged (`techo-sync--read-hold'), stays behind, unread.  The
page is asked once none is left.  In the pump's event."
  (let ((id nil))
    (while (and (null id) (techo-sync-field :cursor)
                (plist-get techo-sync--feed :catch-up))
      (let* ((next (car (plist-get techo-sync--feed :catch-up)))
             (record (techo-sync-record next)))
        (setq techo-sync--feed (plist-put techo-sync--feed :catch-up
                                          (cdr (plist-get techo-sync--feed :catch-up))))
        (when (techo-sync-catch-up-p record)
          (let ((hold (techo-sync--read-hold (techo-sync--conflict-settled record))))
            (if hold
                (techo-sync--fall-behind next nil hold)
              (setq id next))))))
    (cond (id (techo-sync--read-node id (techo-sync-record id) nil))
          ;; A Task made elsewhere that waits, ready to arrive (slice M3c8c).
          ((and (techo-sync-field :cursor) (techo-sync--next-arrival)))
          ((techo-sync-field :cursor) (techo-sync--send-page))
          (t (techo-sync--send-latest)))))

(defun techo-sync--next-arrival ()
  "Read the next Task made elsewhere the poll judged ready to arrive; or nil.
One at a time, in the order they came (`:arrive',
`techo-sync--judge-arrivals'), each once.  One synced here since, or no
longer waiting, is passed over.  Return non-nil when a read went out."
  (let ((id nil))
    (while (and (null id) (plist-get techo-sync--feed :arrive))
      (let ((next (car (plist-get techo-sync--feed :arrive))))
        (setq techo-sync--feed (plist-put techo-sync--feed :arrive
                                          (cdr (plist-get techo-sync--feed :arrive))))
        (let ((entry (techo-sync--arrival-entry next)))
          (when (and entry (null (techo-sync-record next)))
            (setq id next)
            (techo-sync--read-arrival id (plist-get entry :revision))))))
    id))

(defun techo-sync--fall-behind (id revision why &optional tried node)
  "Keep on node ID's record that REVISION waits, and WHY it was not taken.
The feed then goes on past the Note, which holds only itself.  The
record's `:behind' keeps the highest revision known to wait, REVISION
nil for none new, the newest words, TRIED, a read's revision that
showed a cause only a read sees, and the parent NODE, the version that
waits, is under, when given (`techo-sync-behind-after').  It is
committed only when it changes and before the page's cursor: a kill
loses nothing, for the page is read again or the record says the Note
is behind.  Outside an event, a commit of its own, the scope's lock
checked first (`techo-sync--check-lock'); inside one, the pump's,
part of it.  The person is told when the words change."
  (let* ((record (techo-sync-record id))
         (old (plist-get record :behind))
         ;; The newest parent shown, the base's too: one kept from an
         ;; older item would let a save name a parent the node has left.
         (behind (techo-sync-behind-after old revision why tried
                                          (and node (list (plist-get node :parent))))))
    (when record
      (unless (equal behind old)
        (unless techo-sync--in-event (techo-sync--check-lock))
        (techo-store-put-record techo-sync--store id (plist-put record :behind behind)))
      (techo-sync--log (if (equal why (plist-get old :why)) 'step 'user)
                       "%s is behind the server, revision %s waits: %s%s"
                       (techo-sync--name record) (plist-get behind :revision) why
                       ;; A Task command waits for it (slice M3c6's second review).
                       (let ((wanted (techo-sync--status-wanted record)))
                         (if wanted
                             (format "; its %s waits for it, and goes once a version its file \
can hold is written" (car wanted))
                           ""))))))

(defun techo-sync--untrashed (id revision why &optional again)
  "Keep on node ID's record its node out of the server's trash at REVISION.
Or, AGAIN, in the trash again.  Slice M3a4, the owner's decision 5:
the Note's edit is held for the trash (`techo-sync--trash-held-p'),
and its base does not move under it.  One commit: REVISION waits
\(`:behind', for WHY, as `techo-sync--fall-behind' keeps it), and
`:untrashed' (:revision R), R the newest revision shown out of the
trash, which holds the edit for the person (`techo-sync-held'); AGAIN,
`:untrashed' goes, and the queue holds it for the trash again.
Nothing is sent: the edit goes only at the person's next save of the
Note or `techo-sync-resume', on its base, which meets a 412 and is
merged on the head read then.  The person is told when the words
change.  Outside an event, the scope's lock checked first."
  (let* ((record (techo-sync-record id))
         (old (plist-get record :behind))
         (behind (techo-sync-behind-after old revision why))
         (untrashed (plist-get record :untrashed)))
    (when record
      (unless techo-sync--in-event (techo-sync--check-lock))
      (techo-store-put-record
       techo-sync--store id
       (thread-first (copy-sequence record)
                     (plist-put :behind behind)
                     (plist-put :untrashed
                                (and (not again)
                                     (list :revision (max (or revision 0)
                                                          (or (plist-get untrashed :revision)
                                                              0)))))))
      (techo-sync--log (if (equal why (plist-get old :why)) 'step 'user)
                       "%s" (if again (techo-sync--trashed-again-words record) why)))))

(defun techo-sync--released (record)
  "Return RECORD with its edit held for the server's trash released, if it may go.
The person's save, resume or resolve sends it (slice M3a4).  Held since
the feed showed its Note out of the trash (`:untrashed'), or held with
a revision past the base no item showed in the trash
\(`techo-sync--unread-past-trash', marked `:unread'): `:untrashed' is
\(:revision R :released t), R that revision, and the edit goes on its
base, which meets a 412 (`techo-sync-held').  A Task command left to
send counts (slice M3c6's second review): released, the catch-up
reads that revision, and the command goes once it is written
\(`techo-sync--judge-behind').  With nothing left to send,
`:untrashed' goes.  Any other RECORD is returned as it is.  Pure."
  (let* ((untrashed (plist-get record :untrashed))
         (revision (if untrashed
                       (and (not (plist-get untrashed :released))
                            (plist-get untrashed :revision))
                     (techo-sync--unread-past-trash record))))
    (cond ((null revision) record)
          ;; A Task command is something to send too (slice M3c6's second review).
          ((not (or (techo-sync-pending-p record) (techo-sync--status-wanted record)))
           (plist-put (copy-sequence record) :untrashed nil))
          (t (plist-put (copy-sequence record) :untrashed
                        (append (list :revision revision :released t)
                                (and (null untrashed) (list :unread t))))))))

(defun techo-sync--release-words (record)
  "Return what the person is told as RECORD's held edit is released.
RECORD is as `techo-sync--released' returns it.  A Task command alone
goes after the catch-up's read and write (slice M3c6's second review).
Pure."
  (cond
   ((techo-sync--status-alone-p record)
    (format "%s: its %s, held while it was in the server's trash, goes once the server's \
revision %s is read and written, its keyword kept" (techo-sync--name record)
            (car (techo-sync--status-wanted record))
            (plist-get (plist-get record :untrashed) :revision)))
   ((plist-get (plist-get record :untrashed) :unread)
    (format "%s: the server has revision %s, past the one in its trash, so the held edit \
goes to the server now; if the Note is still in the trash, it is held again"
            (techo-sync--name record) (plist-get (plist-get record :untrashed) :revision)))
   (t (format "%s: its edit, held while it was in the server's trash, goes to the server now"
              (techo-sync--name record)))))

(defun techo-sync--gone (id why &optional purged)
  "Mark node ID's Note gone on the server, for WHY.
The feed then carries on.  Its record keeps it (`:gone'): later items
of it are passed over, and a poll tries it no more.  A Note read again
since the feed started again is settled so (`:settle' goes).  Nothing
else of the Note changes: its own writes go as they would.  A commit
of its own, the scope's lock checked first (`techo-sync--check-lock').
The person is told.  PURGED non-nil: a feed item showed no node, so
the node is deleted for good, and the record keeps that too
\(`:purged', slice M2d1); the words of what then comes of the file tell
the person (`techo-sync--purged'), and this line is not shown.  A
read's 404 never marks it.  An edit held for the server's trash is
held so for good: nothing out of the trash waits for the person
\(`:untrashed' goes, slice M3a4)."
  (let ((record (techo-sync-record id)))
    (when (and record purged) (setq record (plist-put record :purged t)))
    (when record
      (techo-sync--check-lock)
      (when (plist-get record :settle) (setq record (plist-put record :settle nil)))
      (when (plist-get record :untrashed) (setq record (plist-put record :untrashed nil)))
      (techo-store-put-record techo-sync--store id (plist-put record :gone why))
      (techo-sync--log (if purged 'step 'user) "%s is gone on the server (%s): the feed \
brings it nothing more" (techo-sync--name record) why))))

(defun techo-sync--come-back (id)
  "Lift node ID's mark of a node gone on the server, alive again in an item.
A mark that it was purged goes with it (`:purged', slice M2d1).  A
commit of its own, the scope's lock checked first
\(`techo-sync--check-lock').  The person is told."
  (let ((record (techo-sync-record id)))
    (when (plist-get record :purged) (setq record (plist-put record :purged nil)))
    (techo-sync--check-lock)
    (techo-store-put-record techo-sync--store id (plist-put record :gone nil))
    (techo-sync--log 'user "%s is on the server again: the feed brings it changes \
again" (techo-sync--name record))))

(defun techo-sync--feed-pause (id record answer)
  "End the feed's turn: node ID's read, RECORD's, got ANSWER, not one to take.
No answer, a 401, a 429 or a 5xx (`techo-sync-read-unanswered-p'): the
Note is not behind for it, and the page's cursor is not kept, so the
next poll asks again, as after a page with no answer, or the probe's
answer, the server failing (`techo-sync--feed-paused').  After a 401
the person logs in again."
  (let ((status (plist-get answer :status))
        (code (alist-get 'code (techo-sync--json answer))))
    (techo-sync--feed-paused
     (format "the read of %s got no answer the feed can take (%s%s): %s"
             (if record (techo-sync--name record) id)
             (or status (plist-get answer :error)) (if code (concat " " code) "")
             (techo-sync--again-words)))))

(defun techo-sync--catch-up-unanswered (id record answer)
  "Ask the page next: node ID's catch-up read, RECORD's, got ANSWER, untaken.
No answer, a 429 or a 5xx: the Note stays behind as it was, nothing is
committed, and no other Note is read in this poll, so a server down
costs one read; the next poll tries them again.  While the client-wide
wait holds anything back, the page waits for its probe, and the wait's
own line said why: this one is not shown (slice M2c3)."
  (let ((code (alist-get 'code (techo-sync--json answer))))
    (setq techo-sync--feed (plist-put techo-sync--feed :catch-up nil))
    (techo-sync--log (if (plist-get techo-sync--down :until) 'step 'user)
                     "the catch-up read of %s got no answer the feed can take \
\(%s%s): the page is asked, and the next poll tries it again"
                     (if record (techo-sync--name record) id)
                     (or (plist-get answer :status) (plist-get answer :error))
                     (if code (concat " " code) ""))))

(defun techo-sync--feed-marked-p (answer)
  "Return non-nil when the feed may take ANSWER, judged by its mark first.
The answer goes through the client's sync as a Note's does.  While a
sync is due, or when it brings one, the answer is set aside and the
feed asks again once the sync decides; one showing a mark left behind
stops the feed, once.  An answer to the feed is no event, so the lock
is checked first (`techo-sync--check-lock'): the sync's write and the
items' writes come after."
  (techo-sync--check-lock)
  (let* ((sync (techo-store-sync techo-sync--store))
         (facts (techo-sync-sync-answer-facts sync answer nil)))
    (when (plist-get answer :status) (techo-sync--sync-answer answer nil))
    (cond ((memq 'mark-old facts)
           (techo-sync--feed-stop "an answer of the database a restore replaced \
came to the feed (its restore mark was left behind); poll again")
           nil)
          ((or (plist-get sync :suspect) (memq 'mark-new facts))
           (setq techo-sync--feed (list :wanted t))
           (techo-sync--log 'step "the feed waits for the sync of the restore mark")
           nil)
          (t t))))

(defun techo-sync--page-answer (answer)
  "Check the page ANSWER, then apply its items in order.
No answer, any 5xx or a 429 (`techo-sync-failure') pauses the feed
\(`techo-sync--feed-paused'): the cursor stays, and the next poll asks
the page again, or the probe's answer, the server failing.  A 410
starts the feed again, in an event of its own
\(`techo-sync--start-again'), unless it answers a page after the
cursor `latest' gave, no page applied since, the mark unchanged: that
stops the feed, rather than start again in a loop, and the stop keeps
that cursor (`:fresh'), so each poll's 410 to it stops again."
  (let* ((json (techo-sync--json answer)) (status (plist-get answer :status)))
    (cond ((not (techo-sync--feed-marked-p answer)))
          ((plist-get answer :error)
           (techo-sync--feed-paused (format "no answer to the feed's page (%s): %s"
                                            (plist-get answer :error)
                                            (techo-sync--again-words))))
          ((techo-sync-failure answer)
           ;; The server failing pauses the feed, as no answer does (M2c2).
           (techo-sync--feed-paused (format "the feed's page: %s; %s"
                                            (techo-sync-failure answer)
                                            (techo-sync--again-words))))
          ((and (eql status 410) (plist-get techo-sync--feed :fresh)
                (equal (plist-get techo-sync--feed :fresh) (techo-sync-field :cursor)))
           (let ((fresh (plist-get techo-sync--feed :fresh)))
             (techo-sync--feed-stop
              (format "410 %s to the cursor the server just gave, its mark unchanged: \
the feed stops rather than start again in a loop; run M-x techo-sync-poll to start again"
                      (or (alist-get 'code json) "")))
             ;; The guard stays with its stop: the next poll's 410 to
             ;; that cursor stops again, with no start again.
             (setq techo-sync--feed (plist-put techo-sync--feed :fresh fresh))))
          ((eql status 410)
           (techo-sync--event
            (lambda ()
              (techo-sync--start-again
               (format "410 %s: the server was restored from a backup, or the cursor \
is old" (or (alist-get 'code json) ""))))))
          ((not (eql status 200))
           (techo-sync--feed-stop (format "the page was refused: %s %s" status
                                          (or (alist-get 'code json) ""))))
          ((techo-sync-page-problem json (techo-sync-field :seq))
           (techo-sync--feed-stop
            (concat "a malformed page: "
                    (techo-sync-page-problem json (techo-sync-field :seq)))))
          (t (setq techo-sync--feed
                   (list :wanted t :page json
                         :again (plist-get techo-sync--feed :again)
                         :items (append (alist-get 'items json) nil)))
             (techo-sync--feed-next)))))

(defun techo-sync--feed-next ()
  "Apply the page's items in order, until one needs the wire or the page ends.
A Note that cannot take its item falls behind, and the next item is
applied (`techo-sync--fall-behind'); a node deleted marks its Note
gone (`techo-sync--gone'), and a node alive brings a gone Note back
\(`techo-sync--come-back').  A Task made on another device, held
nowhere here, arrives in the capture file (`techo-sync--arrival-item',
slice M3c8c); one trashed or purged before it arrived never does."
  (let ((done nil))
    (while (not done)
      (let ((item (car (plist-get techo-sync--feed :items))))
        (setq techo-sync--feed
              (plist-put techo-sync--feed :items
                         (cdr (plist-get techo-sync--feed :items))))
        (if (null item)
            (progn (setq done t) (techo-sync--event #'techo-sync--page-done))
          (let* ((id (alist-get 'id item))
                 (record (let ((r (techo-sync-record id)))
                           (and r (techo-sync--conflict-settled r))))
                 (node (techo-sync--node (alist-get 'node item)))
                 ;; A Task made elsewhere, held nowhere here (slice M3c8c).
                 (arriving (and (null record) (techo-sync--arrival-p node)))
                 ;; One arriving, not appended yet, trashed or purged since:
                 ;; it never arrives (slice M3c8c).
                 (action (cond (arriving '(arrive))
                               ((and (techo-sync--arriving-p record)
                                     (not (plist-get (plist-get record :intent) :started))
                                     (not (techo-sync--arrival-p node)))
                                '(unarrive))
                               (t (techo-sync-item-action item record)))))
            (techo-sync--move-landed-late record item action)
            (when (eq (car action) 'back)
              ;; Gone no more: the item is taken as any Note's.
              (techo-sync--come-back id)
              (setq action (techo-sync-item-action
                            item (plist-put (copy-sequence record) :gone nil))))
            (pcase (car action)
              ('arrive (setq done (techo-sync--arrival-item id node)))
              ('unarrive (techo-sync--arrival-abandoned id (plist-get record :intent)))
              ('skip
               ;; The feed confirms the purge of a Note a read's 404 marked
               ;; gone: purged now, its move owed (slice M2d1).
               (when (and record (plist-get record :gone) (not (plist-get record :purged))
                          (eq (alist-get 'node item) :null))
                 (techo-sync--gone id (plist-get record :gone) t)
                 (techo-sync--purged id))
               ;; Trashed or purged before it ever arrived: it never does
               ;; (slice M3c8c).
               (unless record (techo-sync--arrival-forget id)))
              ('behind (techo-sync--fall-behind
                        id (alist-get 'revision (alist-get 'node item)) (cdr action) nil
                        (techo-sync--node (alist-get 'node item))))
              ;; An edit held for the server's trash (slice M3a4).
              ((or 'untrashed 'retrashed)
               (techo-sync--untrashed id (alist-get 'revision (alist-get 'node item))
                                      (cdr action) (eq (car action) 'retrashed)))
              ;; Only an item that shows no node is `gone': purged.
              ('gone (techo-sync--gone id (cdr action) t)
                     (techo-sync--purged id))
              (_ (setq done (techo-sync--feed-apply item (cdr action)))))))))))

(defun techo-sync--move-landed-late (record item action)
  "Tell the person when ITEM is the landing of a move RECORD's Note gave up.
A move refused, then cancelled, dropped or sent again with a new ID,
keeps its request ID given up (operations.md F): a copy of it still on
its way can land (the guide, \"What you may rely on\", 3).  ITEM, a
feed item carrying that ID (`request'), is that landing: the Note is
where it shows.  ACTION is what the feed does with ITEM
\(`techo-sync-item-action'): the file follows only when the feed may
write it (round 3); else the words say the file keeps its line, why,
and the ways on.  Return non-nil when told."
  (let* ((rid (alist-get 'request item))
         (given (and (stringp rid)
                     (cl-find rid (plist-get (plist-get record :move) :given-up)
                              :key (lambda (request) (plist-get request :rid)) :test #'equal)))
         (node (techo-sync--node (alist-get 'node item)))
         (where (techo-sync--parent-words (if node (plist-get node :parent)
                                            (plist-get (plist-get given :step) :arg))))
         (held (and given (if (eq (car action) 'apply)
                              (or (techo-sync--file-problem record nil node)
                                  ;; A third status: the review `status' (slice M3c7).
                                  (let ((text (plist-get (techo-sync--write-read record) :text)))
                                    (and text
                                         (techo-sync--status-third-p
                                          record
                                          (plist-get (techo-sync--node-project record text) :value)
                                          node)
                                         "both sides changed its status, which its review asks \
you to choose")))
                            (or (cdr action) "the Note cannot take it now")))))
    (when given
      (if (not held)
          (techo-sync--log 'user "%s: a move of yours given up earlier landed after all: it is %s \
on the server now, and its file follows" (techo-sync--name record) where)
        (techo-sync--log 'user "%s: a move of yours given up earlier landed after all: it is %s \
on the server now, but its file keeps its own TECHO_PARENT, not written over (%s).  Name that \
parent in it and save to agree with the server; a parent of yours saved goes as a move of its \
own; M-x techo-sync-resume carries on a Note stopped" (techo-sync--name record) where held))
      t)))

(defun techo-sync--feed-go-on ()
  "Go on with the page being applied, if any: its next item."
  (when (plist-get techo-sync--feed :page)
    (techo-sync--feed-next)))

(defun techo-sync-buffer-problem (file buffers text &optional busy)
  "Return why the buffers visiting FILE keep a server version out of it, or nil.
FILE is the file's truename and TEXT what it holds, nil when it cannot
be read as text.  BUFFERS holds what each live buffer visiting FILE is
now, as `techo-sync--buffer-facts' gives it: (:file TRUENAME :modified
FLAG :multibyte FLAG :read-only FLAG :text TEXT).  BUSY is non-nil
while Emacs is in the middle of a command (`techo-sync--busy-p'),
which a buffer may be waiting in.  None, or exactly one that is
unmodified, still names FILE, is text, is writable and holds TEXT,
while Emacs is between commands, keeps nothing out: that one takes the
server's version (`techo-note-replace-and-write').  Any other holds
the Note, so no typing is lost and no buffer is left stale.  Pure."
  (let ((name (file-name-nondirectory file)))
    (cond ((null buffers) nil)
          ((cl-some (lambda (buffer) (plist-get buffer :modified)) buffers)
           (format "%s has unsaved edits in a buffer: save or revert them, then poll \
again" name))
          ((cl-some (lambda (buffer) (not (equal (plist-get buffer :file) file))) buffers)
           (format "%s is open in a buffer under another name: close it, then poll \
again" name))
          ((cdr buffers)
           (format "%s is open in %d buffers: close all but one, then poll again"
                   name (length buffers)))
          ((not (plist-get (car buffers) :multibyte))
           (format "%s is open in a buffer that is not text, as `find-file-literally' \
makes one: close it, then poll again" name))
          ((plist-get (car buffers) :read-only)
           (format "%s is open in a read-only buffer: make it writable, or close it, \
then poll again" name))
          ((not (equal (plist-get (car buffers) :text) text))
           (format "%s is open in a buffer that does not hold the file's text: revert \
it, then poll again" name))
          (busy "Emacs is in the middle of a command: the next poll tries again"))))

(defun techo-sync-recovery-buffer-problem (file buffers text)
  "Return why the buffers visiting FILE keep its write unacknowledged, or nil.
FILE is the file's truename and TEXT what it holds now, the bytes the
worker's write meant, nil when it cannot be read as text.  BUFFERS
holds what each live buffer visiting FILE is now, as
`techo-sync--buffer-facts' gives it.  Each must be unmodified and hold
TEXT: one with unsaved edits, or one still holding other text, changed
from outside or typed in after a failed directory sync, would put that
text back at its next save, a local edit on top of the server's
version.  The words name the buffer and what to do: save or revert
the edits; revert a buffer holding other text, but close one that is
not text (the command `find-file-literally') or was read in a coding
system other than UTF-8, which reverting would read the same way
again.  Recovery writes nothing, so what keeps only a write out does
not count here: two buffers, one under another name or read-only, or
Emacs in the middle of a command.  Pure."
  (let ((name (file-name-nondirectory file))
        (edited (seq-find (lambda (facts) (plist-get facts :modified)) buffers))
        (other (seq-find (lambda (facts) (not (equal (plist-get facts :text) text))) buffers)))
    (cond (edited
           (format "%s has unsaved edits in buffer %s: save or revert them, then poll again"
                   name (plist-get edited :name)))
          ((null other) nil)
          ((not (plist-get other :multibyte))
           (format "%s is open in buffer %s, which is not text, as `find-file-literally' \
makes one: close it, then poll again" name (plist-get other :name)))
          ((plist-get other :other-coding)
           (format "%s is open in buffer %s, read as %s and not as UTF-8: close it, then poll \
again" name (plist-get other :name) (plist-get other :other-coding)))
          (t (format "%s is open in buffer %s, which does not hold the file's text: revert \
it, then poll again" name (plist-get other :name))))))

(defun techo-sync--recovery-buffers-problem (file text)
  "Return why the buffers visiting FILE keep its write unacknowledged, or nil.
TEXT is what FILE holds now.  Every live buffer visiting FILE under
any name is judged (`techo-sync-recovery-buffer-problem'); then an
auto-save file newer than FILE holds it too (J10), as it holds a
write: a crash's unsaved edits, which `recover-file' and a save would
put back over what was written."
  (or (techo-sync-recovery-buffer-problem
       (file-truename file) (mapcar #'techo-sync--buffer-facts (techo-note-buffers file)) text)
      (let ((auto-save (techo-note-newer-auto-save file)))
        (and auto-save (techo-sync--auto-save-words file auto-save)))))

(defun techo-sync--buffer-facts (buffer)
  "Return what `techo-sync-buffer-problem' judges of BUFFER, as it is now.
Its name, its file name's truename, whether it is modified, multibyte
or read-only, the coding system it was read in when that does not
decode UTF-8 (`:other-coding', else nil), and its whole text, widened,
with no properties."
  (with-current-buffer buffer
    (let ((non-essential t))
      (list :name (buffer-name)
            :file (file-truename (file-name-unquote buffer-file-name))
            :modified (buffer-modified-p)
            :multibyte enable-multibyte-characters
            :read-only buffer-read-only
            :other-coding (and buffer-file-coding-system
                               (not (memq (coding-system-type buffer-file-coding-system)
                                          '(utf-8 undecided)))
                               buffer-file-coding-system)
            :text (save-restriction
                    (widen)
                    (buffer-substring-no-properties (point-min) (point-max)))))))

(defun techo-sync--busy-p (&optional own)
  "Return non-nil while Emacs is in the middle of a command.
A command is under way (`this-command', which the command loop sets
for each command and clears between them), or a recursive edit or a
minibuffer is open: a buffer may be waiting in it, as `query-replace'
at its prompt, on text that must not move under it.  So is an
incremental search in the selected window's buffer (`isearch-mode'),
and a prefix key typed with the next key still to come
\(`this-command-keys-vector' holds keys while `this-command' is nil, as
a timer sees it between them; slice M2c3).  OWN non-nil: the command
under way is the one that writes, `techo-sync-resolve' or
`techo-sync-undo-merge' run by the person, and only a recursive edit,
a minibuffer or a search counts."
  (or (> (recursion-depth) 0) (> (minibuffer-depth) 0)
      (and (buffer-local-value 'isearch-mode (window-buffer (selected-window))) t)
      (and (not own) (or this-command (> (length (this-command-keys-vector)) 0)) t)))

(defun techo-sync--judge-buffers (file buffers text &optional busy)
  "Return why BUFFERS, those visiting FILE now, keep a server version out; or nil.
TEXT is what FILE holds; BUSY whether Emacs is in the middle of a
command.  Judged by `techo-sync-buffer-problem' on each buffer as it
is now."
  (and buffers
       (techo-sync-buffer-problem (file-truename file)
                                  (mapcar #'techo-sync--buffer-facts buffers)
                                  text busy)))

(defun techo-sync--open-buffer-problem (file)
  "Return why the buffers visiting FILE keep a server version out of it, or nil.
FILE's text is read only when a buffer visits it.  Whether Emacs is in
the middle of a command is judged only just before the change
\(`techo-sync--write-target'): a poll the person asks for is one, and
the read it sends is answered between commands."
  (let ((buffers (techo-note-buffers file)))
    (techo-sync--judge-buffers file buffers
                               (and buffers (file-readable-p file)
                                    ;; The file's whole text, whatever node it holds.
                                    (plist-get (techo-sync--node-read nil file) :text)))))

(defun techo-sync--intent-what (intent)
  "Return what the worker's write of INTENT writes, in the person's words.
A merge's (`:apply'), an undo's (`:undo'), a Task made on another
device (`:arrival', slice M3c8c), or the server's version."
  (cond ((plist-get intent :apply) "the merge")
        ((plist-get intent :undo) "what it held before the merge")
        ((plist-get intent :arrival) "the Task made on another device")
        (t "the server's version")))

(defun techo-sync--intent-words (record)
  "Return why RECORD's Note waits for its write intent, in the person's words.
The worker's write is not acknowledged yet, and the next poll decides
it (`techo-sync--recover-intent'): an undo's or a merge's, named so; a
Task made on another device, arriving (slice M3c8c); or a write of the
server's version, which the poll tries again.  Written, but held by
the buffers its recovery found (`:held' on the intent,
`techo-sync--intent-held'), the words say which buffer and what to do."
  (let* ((name (techo-sync--name record)) (intent (plist-get record :intent))
         (held (plist-get intent :held)))
    (cond ((plist-get intent :move)
           (format "the move of %s to %s is not acknowledged yet: %s"
                   (file-name-nondirectory (plist-get intent :from))
                   (file-name-nondirectory (plist-get intent :to))
                   (or held "the next poll decides it")))
          ((plist-get intent :undo)
           (format "the undo of %s's merge is not acknowledged yet: %s"
                   name (or held "the next poll decides it")))
          ((plist-get intent :apply)
           (format "the merge into %s is not acknowledged yet: %s"
                   name (or held "the next poll decides it")))
          ;; A Task made elsewhere, arriving (slice M3c8c).
          ((plist-get intent :arrival)
           (format "%s, a Task made on another device, is not appended yet: %s"
                   name (or held "the next poll carries it on")))
          (t (format "a write of the server's version into %s is not acknowledged \
yet: %s" name (or held "the next poll tries again"))))))

(defun techo-sync--file-problem (record &optional took node read)
  "Return why RECORD's file cannot take a server version now, or nil.
It must exist, be open in no buffer but one that can take it too
\(`techo-sync--open-buffer-problem'), hold no write not yet
acknowledged, be readable, and hold the bytes last agreed, or differ
from them only where the person and the server agree: a TECHO_PARENT
the person set to the parent NODE, the version to write, is under, or
with no NODE the one the feed last showed (`techo-sync--filed-there-p',
slice M3b3b).  TOOK non-nil: the person takes the server's version
from a review (`techo-sync-resolve'), or undoes a merge
\(`techo-sync-undo-merge'), and the bytes it holds are theirs to
replace.  The words for a file not agreed say how a save of it goes:
sent, or not, its TECHO_PARENT a move of the person's own
\(`techo-sync--parent-moved').  A Task, a heading in a Task file, is
judged by its own subtree (slice M3c5): its file open in a buffer with
unsaved edits holds every Task in it (A3), but a sibling's edit, or
text between Tasks, holds none.  Its heading must be in its file once
\(`techo-sync--heading-gone-words').  A status changed here, its Task
command not answered yet (slice M3c6), holds no write: one that left
the status alone keeps the keyword, and one of a third status opens
the review `status' in its place (`techo-sync--write-target', slice
M3c7).  NODE is the
version to write: the feed's, the review's, a merge's head, an undo's
value.  Its file's context must be the one its record was saved under
\(`techo-sync--context-held-words', slice M3c5's review).  Every
judgement of the file's text is made on one read of it: READ, the one
a write is made from, as `techo-sync--node-read' gives it, or else one
read here once (slice M3c5's third review)."
  (let* ((file (plist-get record :file))
         ;; The text judged is the text the write is made from: READ, or
         ;; one read, once, after the file is found and readable.
         (disk (lambda () (or read (setq read (techo-sync--node-read record))))))
    (cond ((not (file-exists-p file))
           ;; A local trash is not enrolled (slice M2d1).
           (if (plist-get record :trash)
               (format "%s, where the text of %s was kept, is gone from disk: forget the \
Note to stop syncing it" (file-name-nondirectory file) (techo-sync--name record))
             ;; Deleted here: what slice M2d2 offers, or what holds it.
             (techo-sync--gone-file-words record)))
          ((techo-sync--open-buffer-problem file))
          ((plist-get record :intent) (techo-sync--intent-words record))
          ((not (file-readable-p file))
           (format "%s cannot be read: make it readable, then poll again"
                   (file-name-nondirectory file)))
          ;; A Task: its file's context the one it was saved under, its
          ;; heading in its file once, its keyword the server's status (slice
          ;; M3c5).
          ((techo-sync--context-held-words record (plist-get (funcall disk) :text)))
          ((techo-sync--heading-gone-words record (funcall disk)))
          ;; A local trash edited by hand: its words say the way out (M2d1).
          ((and (not took) (plist-get record :trash)
                (not (equal (plist-get (funcall disk) :hash)
                            (plist-get record :agreed-hash))))
           (format "%s, where the text of %s is kept, changed on disk since it was \
trashed: put back what it held and poll again, or forget the Note with M-x \
techo-sync-forget in its buffer" (file-name-nondirectory file) (techo-sync--name record)))
          ;; Not what was last agreed: a save of its own merges it (M3b2).
          ((and (not took)
                (not (equal (plist-get (funcall disk) :hash)
                            (plist-get record :agreed-hash)))
                ;; Unless it differs only by a parent the server holds it
                ;; under too (slice M3b3b), or a Task by its status (slice
                ;; M3c5's review): the rebase judges it (slices M3c6, M3c7).
                (not (techo-sync--filed-there-p record (funcall disk) node))
                (not (techo-sync--status-there-p record (funcall disk))))
           (let* ((text (plist-get (funcall disk) :text))
                  (moved (and text (techo-sync--parent-moved
                                    record (plist-get (techo-sync--node-project record text)
                                                      :value)
                                    node))))
             (if moved
                 (format "%s changed on disk since its last agreement with the server, so the \
server's version is not written into it, and a save of it is not sent: %s"
                         (techo-sync--subject record) moved)
               (format "%s changed on disk since its last agreement with the server, so the \
server's version is not written into it: save an edit of it, which is sent, and the \
server's version is then merged into the file" (techo-sync--subject record))))))))

(defun techo-sync--subject (record)
  "Return what RECORD's words are about: its file's name, or a Task's own name.
A file node is its file; a Task, one heading of a Task file, is named
by its file and its title (`techo-sync--name'), for only its own
subtree is judged (slice M3c5).  Pure."
  (if (techo-sync--heading-p record) (techo-sync--name record)
    (file-name-nondirectory (plist-get record :file))))

(defun techo-sync--context-held-words (record &optional text)
  "Return why RECORD's Task is not written into, merged or sent from TEXT; or nil.
TEXT is its file's, read now when nil.  Its file's context, its TODO
keywords and drawer settings, is not the one its record was saved or
written under, changed outside Emacs, by another program or with Techo
not loaded, and the Task reads otherwise under it
\(`techo-sync--context-reads-otherwise-p'): its subtree may hold its
agreed bytes, yet a drawer of the person's local log read as body, a
keyword as title.  A context that moved and reads the Task the same
holds nothing, and the path's own commit takes it (slice M3c5's second
review).  So nothing of the
server's is written into it, and nothing of it is merged or sent from
that read (slice M3c5's review), in M3c4's words for a Task held for
its context (`techo-sync--context-words').  The hold ends as M3c4's
does: the context put back, or a save of the file in Emacs, which
judges the Task again.  Nil for a file node.  Reads the disk when TEXT
is nil."
  (when (techo-sync--heading-p record)
    (let ((text (or text (plist-get (condition-case nil (techo-sync--node-read record)
                                      (error nil))
                                    :text))))
      (and text (techo-sync--context-reads-otherwise-p record text)
           (techo-sync--context-words
            record (plist-get (techo-sync--node-project record text) :value))))))

(defun techo-sync--cut-write-words (record text)
  "Return why RECORD's Task, its file TEXT, waits for a write of Techo's into it.
That write is not acknowledged, and its file's settings changed since,
so the Task reads otherwise (`techo-sync--context-held-words'):
nothing of it is written or sent, whatever the person saves of it
\(slice M3c5's third review).  The ways out that work: put back what
changed, named where it can be told (`techo-sync--context-changes'),
or forget the Task at its heading and enrol it again.  Pure."
  (let ((what (mapcar (lambda (change)
                        (pcase change
                          ('keywords "its file's TODO keywords, its #+TODO: line or, with none, \
org-todo-keywords")
                          ('drawers "its file's log or clock drawer, a #+PROPERTY: line or its \
file-level drawer")
                          (_ "techo-wontdo-keywords")))
                      (techo-sync--context-changes record text))))
    (format "%s: a write of %s into it was not finished, and its file's settings changed \
since: %s.  Nothing of it is written or sent till that is put back as it was; or M-x \
techo-sync-forget at its heading stops syncing it, and enrolling it again makes it anew"
            (techo-sync--name record)
            (techo-sync--intent-what (plist-get record :intent))
            (if what (string-join what "; ") "how its file is read"))))

(defun techo-sync--heading-gone-words (record &optional read)
  "Return why RECORD's Task takes no version now, its heading not once in its file.
Nil for a file node, and for a Task whose file holds its heading once,
found by its ID.  None there: deleted, cut or its ID edited, which its
file's next save tells apart (`:missing', slice M3c4); two: a copy
yanked (decision J9).  Nothing is written either way.  READ is the file
as `techo-sync--node-read' gives it, read now when nil."
  (when (techo-sync--heading-p record)
    (let* ((read (or read (condition-case nil (techo-sync--node-read record) (error nil))))
           (text (plist-get read :text))
           (found (and text (techo-sync--heading-of record (techo-sync--managed-headings text)))))
      (pcase (plist-get found :refused)
        ('node-missing
         (format "%s is no longer in %s, so the server's version is not written into it: put \
its heading back and save, or forget it" (techo-sync--name record)
                 (file-name-nondirectory (plist-get record :file))))
        ('id-twice
         (format "%s holds the ID of %s twice, so the server's version is written into neither: \
remove the copy or give it a new ID, and save" (file-name-nondirectory (plist-get record :file))
                 (techo-sync--name record)))))))

(defun techo-sync--status-rebase (record value version)
  "Return what VERSION does to the status of VALUE: nil, `keep' or `third'.
VALUE is RECORD's Task as its file now reads.  Operations.md D, for
the status (slice M3c6's review): K is VALUE's status, its keyword's;
B its base's (`techo-sync--server-status'); V VERSION's, the version
to write, a node or a value, TODO when it names none.  Nil: K is B, no
change of the person's waits, or V is K, both sides made it: VERSION
is written as it is, and a step it asked for is then done.  `keep': V
is B, the other side left the status alone: VERSION is written with
the person's keyword kept, and the status step stays, to go on
VERSION's revision.  `third': V is neither, both sides changed it:
the review `status' (slice M3c7, `techo-sync--status-third-p').  Nil for
a file node, or with no VALUE or VERSION.  Pure."
  (when (and value version (techo-sync--heading-p record))
    (let ((k (or (car (techo-sync--finished value)) "TODO"))
          (b (techo-sync--server-status record))
          (v (or (alist-get 'status (plist-get version :props)) "TODO")))
      (cond ((or (null b) (equal k b) (equal v k)) nil)
            ((equal v b) 'keep)
            (t 'third)))))

(defun techo-sync--status-kept (record value version)
  "Return VERSION, to write into RECORD's Task, with VALUE's keyword if kept.
VALUE is the Task as its file now reads.  When the status rebase keeps
the person's status (`techo-sync--status-rebase', `keep'), VERSION with
VALUE's status: written so, the keyword changes not, and the status
step stays (slice M3c6's review).  Else VERSION as it is.  Pure."
  (if (eq (techo-sync--status-rebase record value version) 'keep)
      (techo-sync--with-status version value)
    version))

(defun techo-sync--server-status (record)
  "Return the status of RECORD's Task on the server, as its base has it.
TODO when the base names none, as the guide makes a Task; before the
create is answered, the status it was sent with.  Pure."
  (let ((base (plist-get record :base)))
    (if base (or (alist-get 'status (plist-get base :props)) "TODO")
      (alist-get 'status (plist-get (plist-get record :frozen) :props)))))

(defun techo-sync--filed-there-p (record read node)
  "Return non-nil when RECORD's file READ is its agreement under a new parent.
One the server holds the node under, past the base's: NODE's, the
version to write, or with no NODE the one the feed last showed
\(`techo-sync--newer-parent').  READ is the file as `techo-sync--node-read'
gives it.  Its TECHO_PARENT names that parent; its ID and kind are its
node's; and its content, body, title, TECHO_AT and tags, is the one
last agreed (`:agreed'), as `techo-sync-pending-p' judges it.  The
person's line and the server then agree, and the rest of what the
file holds that the server sees is the agreement: a write of the
server's version loses nothing of theirs, the line kept as they wrote
it, and their local lines too (slice M3b3b).  Pure but for the
projection."
  (let* ((text (plist-get read :text))
         (value (and text (plist-get (techo-sync--node-project record text) :value)))
         (agreed (plist-get record :agreed))
         (there (techo-sync--newer-parent record node)))
    (and value agreed there
         (equal (plist-get value :parent) (car there))
         (not (equal (car there) (plist-get (plist-get record :base) :parent)))
         (equal (plist-get value :id) (plist-get record :id))
         (equal (plist-get value :kind) (techo-sync--kind-of record))
         (not (techo-sync-pending-p (list :save value :agreed agreed))))))

(defun techo-sync--status-there-p (record read)
  "Return non-nil when READ, RECORD's file, agrees but for its status.
READ is the file as
`techo-sync--node-read' gives it.  Its Task reads as its agreement
\(`:agreed') in every field sent but its status
\(`techo-sync--sent-fields-equal-p'), which the person changed.  A
write of a version then changes no keyword but one it shows too, both
sides having set it, and the rest the file holds that the server sees
is the agreement, so it loses nothing of the person's, their local
lines kept (slice M3c5's review).  A version that left the status
alone is written with the keyword kept (slice M3c6's review); one of a
third status is no write, but the review `status' (slice M3c7,
`techo-sync--write-target').  Nil for a file node.  Pure but for the
projection."
  (let* ((text (plist-get read :text))
         (value (and text (techo-sync--heading-p record)
                     (plist-get (techo-sync--node-project record text) :value)))
         (agreed (plist-get record :agreed)))
    (and value agreed
         (techo-sync--sent-fields-equal-p value (techo-sync--with-status agreed value)))))

(defun techo-sync--blocked-words (file reason)
  "Return what the person is told when REASON blocks the worker's write of FILE.
One sentence: the file, the cause in plain words, REASON in brackets,
and what to fix before polling again."
  (pcase-let ((`(,cause ,fix)
               (pcase reason
                 ('file-hard-linked
                  '("has a second name, a hard link, and Techo's write would \
leave that name with the old text" "remove the other name"))
                 ('file-owner
                  '("belongs to another user, and Techo's write would make it \
yours" "change its owner"))
                 ('file-unwritable
                  '("is read-only, and Techo's write would replace it all the \
same" "make it writable"))
                 ('directory-unwritable
                  '("is in a read-only directory, and Techo's write needs to \
make a new file there" "make the directory writable")))))
    (format "%s %s [%s]: %s, then poll again"
            (file-name-nondirectory file) cause reason fix)))

(defun techo-sync--write-problem (id record)
  "Return why the worker may not write the file of RECORD, node ID's; or nil.
Asked once `techo-sync--file-problem' finds nothing, and taken afresh
each time.  A cause that blocks the write (`techo-note-blocked') is
kept on the record as `:blocked', and dropped once the check passes:
a commit of its own, outside any event, made only when it changes,
the scope's lock checked first (`techo-sync--check-lock').  Then an
auto-save file newer than the file defers the write (J10), and
nothing is kept for that: both judged by `techo-sync--write-blocked',
which every worker's write asks."
  (let* ((file (plist-get record :file))
         (reason (techo-note-blocked file)))
    (unless (eq reason (plist-get record :blocked))
      (techo-sync--check-lock)
      (techo-store-put-record techo-sync--store id
                              (plist-put (copy-sequence record) :blocked reason)))
    (techo-sync--write-blocked file reason)))

(defun techo-sync--write-blocked (file reason)
  "Return why the worker may not write FILE now, REASON its block; or nil.
REASON is what `techo-note-blocked' gives for FILE: a second hard
link, another owner, a file or its directory not writable, in words
\(`techo-sync--blocked-words'); then an auto-save file newer than
FILE, a crash's unsaved work, which a write would leave to be put back
over it (J10).  The one judgement of what blocks a worker's write,
beside its buffers' (`techo-sync--judge-buffers'): the feed's write
\(`techo-sync--write-problem'), a new ID's (`techo-sync--new-id-problem')
and a promotion's two (`techo-sync--promote-write-problem') ask it.
Reads the file system."
  (let ((auto-save (techo-note-newer-auto-save file)))
    (cond (reason (techo-sync--blocked-words file reason))
          (auto-save (techo-sync--auto-save-words file auto-save)))))

(defun techo-sync--auto-save-words (file auto-save)
  "Return the words for AUTO-SAVE, an auto-save file newer than FILE, which waits."
  (format "%s has unsaved work in its auto-save file, %s: recover it with M-x \
recover-file, or delete the auto-save file, then poll again"
          (file-name-nondirectory file) (abbreviate-file-name auto-save)))

(defun techo-sync--feed-apply (item fetch)
  "Bring ITEM's newer version to its file; read the node first when FETCH.
Nothing is read or written while the file cannot take it
\(`techo-sync--file-problem', `techo-sync--write-problem'): the Note
falls behind instead.  An item whose node differs from the base in its
state alone, a trash or an untrash, writes nothing, into the file or a
buffer (`techo-sync--state-taken', slice M2d1); only a write of the
file not acknowledged holds it.  Return non-nil when the node is read, whose
answer goes on with the page; nil when the item is done."
  (let* ((id (alist-get 'id item)) (record (techo-sync-record id))
         (node (techo-sync--node (alist-get 'node item)))
         ;; A change of state alone, a trash or an untrash: nothing to write.
         (only (and (not fetch) (techo-sync-state-only-p (plist-get record :base) node)))
         (problem (or (techo-sync--file-problem record nil node)
                      (techo-sync--write-problem id record))))
    ;; What the record was when the item was decided, to decide again
    ;; just before the write.
    (setq techo-sync--feed (plist-put techo-sync--feed :generation
                                      (plist-get record :generation)))
    (cond ((and only (plist-get record :intent))
           (techo-sync--fall-behind id (plist-get node :revision)
                                    (techo-sync--intent-words record))
           nil)
          (only (techo-sync--state-taken id record node) nil)
          (problem (techo-sync--fall-behind id (plist-get node :revision) problem nil node)
                   nil)
          (fetch (techo-sync--read-node id record (plist-get node :revision))
                 t)
          (t (techo-sync--write-target
              id (plist-put node :body (plist-get (plist-get record :base) :body)))
             nil))))

(defun techo-sync--read-node (id record revision)
  "Read node ID, RECORD's, for the feed; `techo-sync--fetched' takes the answer.
REVISION is the revision known to wait, or nil.  The write is decided
against RECORD's generation now, as the read is sent."
  (let ((generation (plist-get record :generation)))
    (techo-sync--send
     (techo-http-make-request "GET" (techo-sync--url (concat "/v1/nodes/" id)) nil nil)
     (format "read %s" (techo-sync--name record))
     (lambda (answer _token)
       (techo-sync--feed-guarded
         (techo-sync--fetched id answer generation revision))))))

(defun techo-sync--read-arrival (id revision)
  "Read node ID, a Task made on another device, REVISION waiting, for its body.
`techo-sync--arrival-fetched' takes the answer."
  (techo-sync--send
   (techo-http-make-request "GET" (techo-sync--url (concat "/v1/nodes/" id)) nil nil)
   (format "read %s, made on another device" id)
   (lambda (answer _token)
     (techo-sync--feed-guarded
       (techo-sync--arrival-fetched id answer revision)))))

(defun techo-sync--fetched (id answer generation revision)
  "Write into its file the node ID as ANSWER, a node read, gives it.
GENERATION is its record's when the read was sent, to decide again
just before the write; REVISION is the revision known to wait, or nil.
No answer the feed can take, no answer at all, a 401, a 429 or a 5xx,
leaves the Note as it was: for a page's read, or a 401, it ends the
feed's turn (`techo-sync--feed-pause'); for a catch-up read, the
page is asked next (`techo-sync--catch-up-unanswered').  A Note
forgotten meanwhile is passed over.  A 404 marks the Note gone on the
server (`techo-sync--gone'); any other answer but a 200 leaves it
behind (`techo-sync--fall-behind').  A 200 for a Note read again since
the feed started again settles it (`techo-sync--settle').  Then the
page being applied goes on."
  (when (techo-sync--feed-marked-p answer)
    (let ((status (plist-get answer :status)) (record (techo-sync-record id)))
      (if (techo-sync-read-unanswered-p status)
          (if (or (eql status 401) (plist-get techo-sync--feed :page))
              (techo-sync--feed-pause id record answer)
            (techo-sync--catch-up-unanswered id record answer))
        (cond
         ((null record)
          (techo-sync--log 'step "%s, read for the feed, is no longer synced" id))
         ((and (eql status 200) (plist-get record :settle))
          (techo-sync--settle id record (techo-sync--node (techo-sync--json answer))
                              (techo-http-mark answer) generation))
         ;; A change of state alone, read: nothing to write (slice M2d1).
         ((and (eql status 200)
               (techo-sync--state-only-read-p record (techo-sync--node (techo-sync--json answer))))
          (techo-sync--state-taken id record (techo-sync--node (techo-sync--json answer))))
         ((eql status 200)
          (setq techo-sync--feed (plist-put techo-sync--feed :generation generation))
          (techo-sync--write-target id (techo-sync--node (techo-sync--json answer)) t))
         ((eql status 404)
          (techo-sync--gone id (format "its node read answered 404 %s"
                                       (or (alist-get 'code (techo-sync--json answer)) ""))))
         (t
          (techo-sync--fall-behind
           id revision
           (format "the read of its node answered %s %s; that is not in this slice"
                   status (or (alist-get 'code (techo-sync--json answer)) "")))))
        (techo-sync--feed-go-on)))))

(defun techo-sync--settled (record)
  "Return RECORD with no `:settle', `:gone' or `:review': its read settled it.
Its read showed its node: neither gone nor to be read again, nor
purged (`:purged', slice M2d1).  A key it does not hold is not added.
A review of an undone merge stays (`techo-sync-undo-merge'): only the
person ends it.  It rests on RECORD's base and its mark, as the read
left them."
  (let ((review (plist-get record :review)))
    (dolist (key '(:settle :gone :review))
      (when (plist-get record key) (setq record (plist-put record key nil))))
    (when (plist-get record :purged) (setq record (plist-put record :purged nil)))
    (if (plist-get review :undone)
        (plist-put record :review (thread-first (copy-sequence review)
                                                (plist-put :node (plist-get record :base))
                                                (plist-put :mark (plist-get record :base-mark))))
      record)))

(defun techo-sync--disk-hash (record)
  "Return the hash of the bytes of RECORD's file now, for its settle; or nil.
Nil when the file cannot be read, or a write intent holds it: its
recovery decides it.  `refused' when it is no text of the contract's."
  (let ((file (plist-get record :file)))
    (and file (not (plist-get record :intent)) (file-readable-p file)
         (condition-case nil
             (or (plist-get (techo-sync--node-read record) :hash) 'refused)
           (error nil)))))

(defun techo-sync--settle (id record node mark generation)
  "Settle RECORD, node ID's, read again since the feed started again: NODE is read.
MARK is the restore mark the read's answer showed; GENERATION is the
record's when the read was sent.  The decision is
`techo-sync-settle-outcome''s, on the record as it is now and the
file's bytes now (`techo-sync--disk-hash').  An answer that showed no
mark settles nothing: the Note stays to settle, and the person is
told.  Confirmed: NODE is the base, under MARK, and nothing is
written.  Review: the
Note keeps its file and holds itself (`:review'), and the person is
told.  Each in a commit of its own, the scope's lock checked first.
Applied or taken: NODE is written as a feed item's is
\(`techo-sync--write-target'), and the write's acknowledgement settles
it; the person is told what a taken read lost.  A write held keeps
NODE's revision waiting (`:behind'): applied, the Note is settled, its
base's mark the synced one; taken, its `:settle' becomes `read', and
the next poll reads it again, a local edit or not."
  (let ((outcome (techo-sync-settle-outcome record node mark
                                            (techo-sync--disk-hash record))))
    (pcase (car outcome)
      ('unmarked (techo-sync--say-once (cons 'unmarked id) 'user (cdr outcome)))
      ('confirmed
       (techo-sync--check-lock)
       (techo-store-put-record
        techo-sync--store id
        (techo-sync-behind-settled
         (techo-sync--settled (thread-first record
                                            (plist-put :base node)
                                            (plist-put :base-mark mark)))))
       (techo-sync--log 'step "%s: its read confirms its base, revision %s; nothing \
is written" (techo-sync--name record) (plist-get node :revision)))
      ('moved
       ;; The file names the node's parent already: it agrees as saved.
       (techo-sync--check-lock)
       (techo-store-put-record
        techo-sync--store id
        (techo-sync--moves-settled
         (techo-sync-behind-settled
          (techo-sync--settled (thread-first record
                                             (plist-put :base node)
                                             (plist-put :base-mark mark)
                                             (plist-put :agreed (plist-get record :save))
                                             (plist-put :agreed-hash (plist-get record :hash)))))))
       (techo-sync--log 'user "%s: its move %s is made on the server already, as its read shows; \
nothing is sent" (techo-sync--name record) (techo-sync--parent-words (plist-get node :parent))))
      ('review
       (techo-sync--check-lock)
       (techo-store-put-record techo-sync--store id
                               (plist-put (techo-sync--settled record) :review (cdr outcome)))
       (techo-sync--log 'user "%s is in review: %s" (techo-sync--name record)
                        (plist-get (cdr outcome) :words)))
      (kind
       (setq techo-sync--feed (plist-put techo-sync--feed :generation generation))
       (techo-sync--write-target id node t t)
       (let ((after (techo-sync-record id)))
         (cond ((null after))
               ((not (plist-get after :settle))
                (when (eq kind 'taken) (techo-sync--log 'user "%s" (cdr outcome))))
               (t
                (techo-sync--check-lock)
                (techo-store-put-record
                 techo-sync--store id
                 (if (eq kind 'apply) (techo-sync--settled after)
                   (plist-put (techo-sync--settled after) :settle 'read))))))))))

(defun techo-sync--write-read (record)
  "Return RECORD's file read for a write, or nil when it cannot be read now.
As `techo-sync--node-read' gives it; nil for a file not there, not
readable, or whose read signals: `techo-sync--file-problem' then says
why.  The one read a write is judged on and made from (slice M3c5's
third review).  Reads the disk."
  (let ((file (plist-get record :file)))
    (and file (file-readable-p file)
         (condition-case nil (techo-sync--node-read record) (error nil)))))

(defun techo-sync--write-target (id node &optional fresh settle took)
  "Write NODE, a newer version of node ID, into its file.
FRESH is non-nil when NODE came from a read of the node; SETTLE when
that read settles a Note read again since the feed started again: the
acknowledgement settles it (`techo-sync--settled').  TOOK, the
restore mark NODE was read under, when the person takes NODE from a
review (`techo-sync-resolve'): the Note's local edit, its review and
the bytes its file holds are the person's to replace, so none holds
the write, nor does that command under way (`this-command'), though
any other does; the rest does too, and the acknowledgement ends the
review.  Decided
again just before the write, from the record as it is now: not
locally edited, no request out, the same save as when the item was
decided, not stopped and in no second file (`techo-sync-note-hold'),
no buffer but one that can take NODE too, the file's bytes those last
agreed, and nothing that blocks or defers the write
\(`techo-sync--file-problem', `techo-sync--write-problem').  The
buffers are judged once more just before the change, and Emacs must
not be in the middle of a command (`techo-sync--busy-p').  Then, in
one stretch (`techo-note-replace-and-write'): the buffer visiting the
file, if any, takes the text in an open change group; the write intent
commits alone: the node's hash as read, the hash of its bytes to be
written (`techo-sync--node-hash'), NODE and the mark it was read
under; the worker's write
\(`techo-note-write'), checked against the file as read just before;
the buffer's change accepted, and the buffer marked saved.  Only then
is NODE the base and the written text's projection agreed, in a commit
of its own that clears the intent, the write's acknowledgement
\(`techo-sync--acknowledge').  No store transaction is open across the
write.  A Note that cannot take NODE falls behind, NODE's revision
waiting (`techo-sync--fall-behind'); when only a read could show why,
another state or parent or a value its file cannot hold, a FRESH read
is kept so the poll does not read it again (`:tried'), but for local
text the person can move in the file, which each poll reads it again
for (`techo-sync--fixed-here-p', slice M3c1).  A buffer that
will not take the change writes nothing, and commits no intent: the
Note falls behind, and the next poll tries again.  A directory sync
that fails after the rename leaves the file, and its buffer, holding
NODE, and nothing agreed: the intent stays, and the Note is behind till
the next poll decides it (`techo-sync--recover-intents').  So does a
write that fails before its rename, its buffer as it was.  The
scope's lock is checked before the change and the intent
\(`techo-sync--check-lock'): a writer that lost it writes no file.
A move the acknowledgement makes owed, a trash's or an untrash's, goes
right after it (`techo-sync--owed-move', slice M2d1); a resolve's is
left to the next poll.  The caller goes on with the feed."
  (let* ((record (techo-sync-record id)) (base (plist-get record :base))
         (file (plist-get record :file))
         (hold (if took (techo-sync--own-hold record) (techo-sync-note-hold record)))
         ;; One read: the text judged is the text written from (slice M3c5's
         ;; third review).
         (read (techo-sync--write-read record))
         (problem (or (techo-sync--file-problem record took node read)
                      (techo-sync--write-problem id record)))
         (value (and (not problem) (plist-get read :text)
                     (plist-get (techo-sync--node-project record (plist-get read :text))
                                :value)))
         ;; Both sides changed a Task's status, each to another: the
         ;; person chooses, unless they took the server's version (slice M3c7).
         (third (and (not took) (techo-sync--status-third-p record value node)))
         ;; A parent other than the file's goes in named by its title
         ;; when it is held here (slice M3b3b).
         (injected (and (not problem) (not third) (plist-get read :text)
                        (techo-sync--node-inject
                         record (plist-get read :text)
                         ;; The person's status kept, when the rebase keeps it
                         ;; (slice M3c6's review); taken from a review, the
                         ;; server's, a command to make dropped (slice M3c7).
                         (if took (techo-sync--node-value node)
                           (techo-sync--status-kept record value (techo-sync--node-value node)))
                         (techo-sync--held-title (plist-get node :parent))))))
    (cond
     ((and (not took)
           (or (techo-sync-local-edit-p record)
               (not (eql (plist-get record :generation)
                         (plist-get techo-sync--feed :generation)))))
      (techo-sync--fall-behind
       id (plist-get node :revision)
       (format "%s was saved while the server's version was read: that version is \
merged into the file once the save goes to the server" (file-name-nondirectory file))))
     (hold (techo-sync--fall-behind id (plist-get node :revision) hold nil node))
     (problem (techo-sync--fall-behind id (plist-get node :revision) problem nil node))
     ;; The review `status', nothing written (slice M3c7).
     (third (techo-sync--status-review-opened id node settle))
     ((not (techo-sync-state-takeable-p base node))
      (techo-sync--fall-behind id (plist-get node :revision)
                               (concat (techo-sync--untakeable-words node nil)
                                       ": its file stays as it is")
                               (and fresh (plist-get node :revision))))
     ((plist-get injected :refused)
      (let ((local (techo-sync--local-in-the-way-p record injected (plist-get read :text))))
        (techo-sync--fall-behind
         id (plist-get node :revision)
         (techo-sync--cannot-write-words (techo-sync--subject record) injected local node)
         ;; Local text the person can move here, or a keyword they can add
         ;; to show a status (slice M3c5): a poll reads it again.
         (and fresh (not (techo-sync--fixed-here-p injected local))
              (not (techo-sync--keyword-refusal-p injected))
              (plist-get node :revision)))))
     ((techo-store-in-transaction-p techo-sync--store)
      (error "Techo: a file write inside a store transaction"))
     (t
      (techo-sync--check-lock)
      (let* ((text (plist-get injected :text))
             ;; The node's hashes, as read and as to be written.
             (intent (list :before (plist-get read :hash)
                           :after (techo-sync--node-hash record text)
                           :node node
                           ;; The mark NODE was read under: a review's, or
                           ;; the one synced to for the feed's read.
                           :mark (or took (plist-get (techo-store-sync techo-sync--store)
                                                     :synced))))
             (buffers (techo-note-buffers file))
             ;; The person's own resolve under way is no command to wait for.
             (own (and took (eq this-command 'techo-sync-resolve)))
             ;; Judged again, last, as the buffers are now, and whether
             ;; Emacs is in the middle of a command: nothing from here to
             ;; the change reads input, runs a timer or takes process output.
             (why (techo-sync--judge-buffers file buffers (plist-get read :text)
                                             (techo-sync--busy-p own)))
             (receipt nil))
        (if why
            (techo-sync--fall-behind id (plist-get node :revision) why)
          (setq receipt
                (condition-case problem
                    (techo-sync--node-write
                     record file (car buffers) text read
                     (lambda ()
                       ;; The write intent, in a commit of its own before the write.
                       (techo-store-put-record techo-sync--store id
                                               (plist-put (copy-sequence record)
                                                          :intent intent))))
                  (techo-note-buffer-refused
                   (techo-sync--fall-behind
                    id (plist-get node :revision)
                    (format "%s: its buffer would not take the change: %s; the next poll \
tries again" (file-name-nondirectory file) (error-message-string (nth 2 problem))))
                   nil)
                  (techo-note-not-synced
                   (techo-sync--fall-behind
                    id (plist-get node :revision)
                    (format "%s holds the server's version, but its sync failed: \
the next poll tries again" (file-name-nondirectory file)))
                   nil)
                  (techo-note-error
                   (techo-sync--fall-behind
                    id (plist-get node :revision)
                    (format "the write of %s failed: %S"
                            (file-name-nondirectory file) problem))
                   nil)))
          (when receipt
            (techo-sync--acknowledge id record intent text (plist-get receipt :hash) settle)
            (techo-sync--log 'step "%s: revision %s written from the server"
                             (techo-sync--name record) (plist-get node :revision))
            ;; A trash or an untrash just acknowledged moves the file now.
            (unless took (techo-sync--owed-move id)))))))))

(defun techo-sync--acknowledge (id record intent text hash &optional settled)
  "Acknowledge the worker's write of TEXT, of bytes hashing to HASH.
INTENT is the write's.  Its node, the server's version written,
becomes the base of RECORD, node ID's, under the mark it was read
under, and TEXT's projection its save and its agreement; the write
intent is cleared, and any block (`:blocked'): the write is done.  A
Task written with the person's keyword kept by the status rebase
\(`techo-sync--status-kept', slice M3c6's review) agrees but for its
status: its save is TEXT's projection, the keyword's status; its
agreement that projection with the node's status; its hash TEXT's, and
no agreed hash, till the Task command lands (`techo-sync--move-taken').  A
revision that waited and the base now holds is settled
\(`techo-sync-behind-settled').  SETTLED non-nil: the write settles a
Note read again since the feed started again, in this same commit
\(`techo-sync--settled').  A Note in review took the server's version
\(`techo-sync-resolve'): its review ends in this same commit
\(`techo-sync--review-ended'), whether the write is acknowledged now
or by its recovery; a mark to settle stays.  A commit of its own,
outside any transaction."
  (let* ((value (plist-get (techo-sync--node-project record text) :value))
         (node (plist-get intent :node))
         ;; The person's status kept by the rebase (slice M3c6's review): the
         ;; bytes agree with NODE but for it, so none are agreed till the
         ;; Task command lands, as a move to make (slice M3b4b).
         (kept (and (techo-sync--heading-p record)
                    (not (equal (or (car (techo-sync--finished value)) "TODO")
                                (or (alist-get 'status (plist-get node :props)) "TODO")))))
         (record (thread-first record
                               (plist-put :base node)
                               (techo-sync-behind-settled)
                               ;; The mark the node was read under, kept by the
                               ;; intent: a recovery can come after another mark.
                               (plist-put :base-mark (plist-get intent :mark))
                               (plist-put :save value)
                               (plist-put :agreed (if kept (techo-sync--with-status value node)
                                                    value))
                               (plist-put :blocked nil)
                               (plist-put :hash hash)
                               (plist-put :agreed-hash (and (not kept) hash))
                               (plist-put :intent nil)
                               ;; A Task takes the context it was written under.
                               (techo-sync--with-context text))))
    (techo-store-put-record techo-sync--store id
                            (techo-sync--moves-settled
                             (cond (settled (techo-sync--settled record))
                                   ((plist-get record :review) (techo-sync--review-ended record))
                                   (t record))))))

;;;; Applying a merge (slice M2b3)

(defun techo-sync--apply-due-p (record)
  "Return non-nil when RECORD's merge is due to go into its file.
An upload in `merging', its head recorded, that may step
\(`techo-sync--may-step-p'), is not waiting, and holds no write not
yet acknowledged, which its recovery decides first."
  (and (eq (plist-get record :machine) 'upload)
       (eq (plist-get record :state) 'merging)
       (plist-get record :head)
       (not (plist-get record :intent)) (not (plist-get record :waiting))
       (techo-sync--may-step-p record)))

(defun techo-sync--apply-due ()
  "Put each merge that is due into its file (`techo-sync--apply-merge').
Outside any event and any transaction, as the feed's writes are.  An
error stops that Note, and the others go on; no store open still goes
up."
  (techo-sync--open)
  (dolist (id (techo-store-ids techo-sync--store))
    (when (techo-sync--apply-due-p (techo-sync-record id))
      (condition-case problem
          (techo-sync--apply-merge id)
        (techo-sync-not-open (signal (car problem) (cdr problem)))
        (error (let ((why (format "an error in the shell: %s" (error-message-string problem))))
                 (techo-sync--event (lambda () (techo-sync--stop id why)))))))))

(defun techo-sync--apply-held (id why)
  "Keep on node ID's record that its merge waits, and WHY; tell the person.
The record keeps the words (`:apply-held'), in a commit of its own,
outside any event, the scope's lock checked first, made only when they
change: the person is told then, once.  The merge is tried again at
the next pump: an answer, a poll, a push."
  (let ((record (techo-sync-record id)))
    (if (equal why (plist-get record :apply-held))
        (techo-sync--log 'step "%s: the merge waits: %s" (techo-sync--name record) why)
      (techo-sync--check-lock)
      (techo-store-put-record techo-sync--store id (plist-put record :apply-held why))
      (techo-sync--log 'user "%s: the merge of the server's revision %s waits: %s"
                       (techo-sync--name record)
                       (plist-get (plist-get record :head) :revision) why))))

(defun techo-sync--merge-problem (record read local)
  "Return why RECORD's file cannot take a merge now, or nil.
READ is the file as `techo-sync--node-read' gives it, and LOCAL the Note
value it projects to, nil when it projects to none.  The file is not
valid text, is no Note this slice syncs, or names another ID.  Or it
is a save the person was told is not taken: its kind is not its
node's (`techo-sync--kind-clash', slice M3b2), or its parent is not its
node's (`techo-sync--parent-moved', slice M3b3); merged, it would be
sent, and its bytes agreed, though nothing of it may go.  A TECHO_AT
changed since is merged as any field (slice M3a1), and the content
type of an Org file is always sent as text/org."
  (let ((name (techo-sync--name record)))
    (cond ((plist-get read :refused)
           (format "%s is not valid text (%s): fix it, then poll again" name
                   (techo-sync--refusal-words read)))
          ((null local)
           (format "%s is not a Note this slice can sync (%s): fix it, then poll again" name
                   (techo-sync--refusal-words
                    (techo-sync--node-project record (plist-get read :text)))))
          ((not (equal (plist-get local :id) (plist-get record :id)))
           (format "%s holds another ID: put it back, then poll again" name))
          ((techo-sync--kind-clash record local)
           (format "%s was not sent: %s; put the kind back to %s, then save" name
                   (techo-sync--kind-clash record local) (techo-sync--kind-of record)))
          ((techo-sync--parent-moved record local)
           (format "%s was not sent: %s" name (techo-sync--parent-moved record local))))))

(defun techo-sync--apply-merge (id)
  "Merge node ID's head into its file again, and write it: the models' `apply'.
The file as it is now is the local side, whatever it holds since the
head was read: its projection is the latest save the merge is made
again from (`techo-sync-decide'), against the head recorded, from the
base.  A head read before a restore this Note did not take (its base's
mark not the one synced to) stops the Note: its merge would go under
a mark it was not read under (rule 2).  Held, the merge waits
\(`techo-sync--apply-held'): what holds a
feed write but the file's bytes holds it (`techo-sync--file-problem',
`techo-sync--write-problem'), and a file it cannot be made from
\(`techo-sync--merge-problem').  Both sides now changing the same
lines, the title or the tags is a conflict, and so is a merge the file
cannot hold: the Note goes to review, in one event
\(`techo-sync--apply-step').  Else the merge is written
\(`techo-sync--write-merge')."
  (let* ((record (techo-sync-record id))
         (synced (plist-get (techo-store-sync techo-sync--store) :synced))
         ;; One read: the text judged is the text merged and written from
         ;; (slice M3c5's third review).
         (read (techo-sync--write-read record))
         (problem (and (equal (plist-get record :base-mark) synced)
                       ;; The head, whose status the merge shows (slice M3c5).
                       (or (techo-sync--file-problem record t (plist-get record :head) read)
                           (techo-sync--write-problem id record))))
         (local (and (not problem) (plist-get read :text)
                     (plist-get (techo-sync--node-project record (plist-get read :text)) :value)))
         (why (or problem (techo-sync--merge-problem record read local))))
    (cond
     ((not (equal (plist-get record :base-mark) synced))
      ;; Rule 2: a write carries the mark its base was read under.  A
      ;; restore this Note did not take leaves its head under the old.
      (techo-sync--event
       (lambda ()
         (techo-sync--stop id "the server's version the merge was decided on was read \
before the server was restored, and the Note did not take that restore: nothing was \
written or sent.  Forget the Note, then enrol it again"))))
     (why (techo-sync--apply-held id why))
     (t
      (let* ((merging (plist-put (copy-sequence record) :save local))
             (decision (techo-sync--decision merging 'apply nil))
             (merged (plist-get decision :merged))
             ;; A head moved elsewhere names its parent by its title when
             ;; it is held here (slice M3b3b).
             (injected (and (memq (plist-get decision :fact) '(merge-kept merge-changes))
                            (techo-sync--node-inject record (plist-get read :text) merged
                                                     (techo-sync--held-title
                                                      (plist-get merged :parent))))))
        (pcase (plist-get decision :fact)
          ('merge-conflict (techo-sync--apply-step id merging decision (plist-get read :hash)))
          ;; A Task's status no keyword of its file shows (decision C7): the
          ;; merge waits till one does, and is made again then (slice M3c5).
          ((guard (techo-sync--keyword-refusal-p injected))
           (techo-sync--apply-held id (format "the merge cannot be written into it: %s"
                                              (techo-sync--keyword-words
                                               injected (plist-get record :head)
                                               "the merge is made again"))))
          ((guard (plist-get injected :refused))
           ;; The merge is not what the file can hold: a person decides,
           ;; told when local text is in its way (M3c1's review).
           (techo-sync--apply-step
            id merging
            (list :fact 'merge-conflict :reason 'prose
                  :refused (plist-get injected :refused)
                  :detail (plist-get injected :detail)
                  :local (techo-sync--local-in-the-way-p record injected (plist-get read :text)))
            (plist-get read :hash)))
          ((guard (plist-get injected :text))
           (techo-sync--write-merge id merging read decision (plist-get injected :text)))
          (fact (error "Techo: a merge decided `%s' on the head it merged" fact))))))))

(defun techo-sync--apply-step (id merging decision hash)
  "Take `apply' on node ID's record MERGING, on DECISION, writing no file.
MERGING is the record with its file's projection as the latest save,
HASH that file's bytes'.  One event: the table's step, a conflict
into review, and the person told."
  (techo-sync--event
   (lambda ()
     (let* ((record (techo-sync-record id))
            (taken (techo-sync--take merging 'apply (list :decision decision))))
       (if (plist-get taken :stop)
           (techo-sync--stop id (plist-get taken :stop))
         (techo-sync--commit id (plist-put taken :record
                                           (thread-first (plist-get taken :record)
                                                         (plist-put :hash hash)
                                                         (plist-put :apply-held nil))))
         (techo-sync--told-review record (plist-get taken :record))
         (techo-sync--after-step id (plist-get taken :next) (plist-get taken :sends) nil))))))

(defun techo-sync--write-merge (id merging read decision text)
  "Write TEXT, DECISION's merge in node ID's file, as a feed write is.
MERGING is the record, its file's projection the latest save; READ the
file as read just now.  The buffers are judged once more just before
the change, and Emacs must not be in the middle of a command
\(`techo-sync--judge-buffers'): held, the merge waits.  Then, in one
stretch (`techo-note-replace-and-write'): the buffer visiting the
file, if any, takes TEXT; the write intent commits alone, (:apply t
:before :after :node :merged :local :hunks :mark): the node's hash as
read and in TEXT, the head, the merge, the file's projection before it,
the body's hunks and the mark synced to; the worker's write; then the
acknowledgement (`techo-sync--applied').  A write that fails before
its rename leaves the file and the buffer as they were; a directory
sync that fails after it leaves the intent, and its recovery decides
it (`techo-sync--recover-intent').  The scope's lock is checked first."
  (let* ((file (plist-get merging :file))
         (intent (list :apply t :before (plist-get read :hash)
                       :after (techo-sync--node-hash merging text)
                       :node (plist-get merging :head) :merged (plist-get decision :merged)
                       :local (plist-get merging :save) :hunks (plist-get decision :hunks)
                       :mark (plist-get (techo-store-sync techo-sync--store) :synced)))
         (buffers (techo-note-buffers file))
         (why (techo-sync--judge-buffers file buffers (plist-get read :text)
                                         (techo-sync--busy-p))))
    (cond
     (why (techo-sync--apply-held id why))
     ((techo-store-in-transaction-p techo-sync--store)
      (error "Techo: a file write inside a store transaction"))
     (t
      (techo-sync--check-lock)
      (let ((receipt
             (condition-case problem
                 (techo-sync--node-write
                  merging file (car buffers) text read
                  (lambda ()
                    ;; The write intent, in a commit of its own before the write.
                    (techo-store-put-record techo-sync--store id
                                            (plist-put (techo-sync-record id) :intent intent))))
               (techo-note-buffer-refused
                (techo-sync--apply-held
                 id (format "its buffer would not take the merge: %s; the next poll tries again"
                            (error-message-string (nth 2 problem))))
                nil)
               (techo-note-not-synced
                (techo-sync--apply-held
                 id "the file holds the merge, but its sync failed: the next poll tries again")
                nil)
               (techo-note-changed-underneath
                (techo-sync--apply-held
                 id (format "%s changed while the merge was written: the next poll makes it again"
                            (techo-sync--name merging)))
                nil)
               (techo-note-error
                (techo-sync--apply-held
                 id (format "the write of the merge failed (%s): the next poll tries again"
                            (error-message-string problem)))
                nil))))
        (when receipt
          (techo-sync--applied id intent text (plist-get receipt :hash))))))))

(defun techo-sync--merged (record before intent value hash)
  "Return RECORD, the step `apply' took, with the merge in the file.
BEFORE is the record before the step; INTENT the write's; VALUE the
projection of the file's bytes, hashing to HASH.  The latest save is
VALUE, the write intent and any hold of the merge go, and the merge's
undo record is kept (`:merge'): the base and the head it merged, the
file's projection before it, the merge, the head's revision and the
body's hunks.  A merge made on an earlier one, the file still holding
it (BEFORE's `:merge'), reaches back past it: the record keeps the
earlier one's base and projection before it, the text the person
saved, so an undo puts that back; the head, the merge, the revision
and the hunks are this merge's, the hunks against this merge's own
base.  Pure."
  (let* ((earlier (plist-get before :merge))
         (chained (and earlier (techo-sync--same-save-p (plist-get intent :local)
                                                        (plist-get earlier :merged)))))
    (thread-first record
                  (plist-put :save value)
                  (plist-put :hash hash)
                  (plist-put :intent nil)
                  (plist-put :apply-held nil)
                  (plist-put :merge (list :base (if chained (plist-get earlier :base)
                                                  (plist-get before :base))
                                          :local (if chained (plist-get earlier :local)
                                                   (plist-get intent :local))
                                          :remote (plist-get intent :node)
                                          :merged value
                                          :revision (plist-get (plist-get intent :node)
                                                               :revision)
                                          :hunks (plist-get intent :hunks))))))

(defun techo-sync--applied (id intent text hash)
  "Acknowledge the merge TEXT, its bytes hashing to HASH, in node ID's file.
INTENT is the write's.  One event, one commit: the table's `apply' on
the record whose latest save is the file's projection before the
merge, written with TEXT's projection, the merge; the merge's undo
record (`techo-sync--merged'); the intent cleared.  The Note rests on
the head, and the merge in the file is a local edit on top of it,
which the next dispatch sends, a new request with a new ID, `If-Match'
the head's revision; a merge past a limit is held, and said so (slice
M3a1).  A step the table has no row for stops the Note, its intent
cleared: the file holds the merge, the record does not."
  (techo-sync--event
   (lambda ()
     (let* ((record (techo-sync-record id))
            (value (plist-get (techo-sync--node-project record text) :value))
            (context (list :value value :text text
                           :decision (list :fact 'merge-changes :merged value
                                           :hunks (plist-get intent :hunks))))
            (taken (techo-sync--take (plist-put (copy-sequence record) :save
                                                (plist-get intent :local))
                                     'apply context)))
       (if (plist-get taken :stop)
           (techo-sync--stop id (plist-get taken :stop) :intent nil)
         (let* ((merged (techo-sync--with-context
                         (techo-sync--merged (plist-get taken :record) record intent value hash)
                         text))
                ;; Judged as it is written (M3a1): a merge past a limit is held.
                (limit (techo-sync-precheck value (techo-sync--save-base merged))))
           (techo-sync--commit id (plist-put taken :record
                                             (plist-put merged :prechecked
                                                        (and limit (append limit (list :hash hash))))))
           (if limit
               (techo-sync--log 'user "%s: the server's revision %s is merged into the file, \
but not sent: %s.  No save of it is sent till one is within that limit; M-x \
techo-sync-undo-merge puts back what the file held before the merge"
                                (techo-sync--name record)
                                (plist-get (plist-get intent :node) :revision)
                                (techo-sync--limit-words limit))
             (techo-sync--log 'user "%s: the server's revision %s is merged into the file, \
%s; M-x techo-sync-undo-merge puts back what the file held before the merge"
                              (techo-sync--name record)
                              (plist-get (plist-get intent :node) :revision)
                              ;; The merge the head's text: no edit goes (slice M3b4b).
                              (if (techo-sync-pending-p merged)
                                  "which goes to the server as a new edit"
                                "which holds no edit of its own past it, so no edit is sent"))))
         (techo-sync--after-step id (plist-get taken :next) (plist-get taken :sends)
                                 context))))))

;;;; Undoing a merge (slice M2b4)

(defun techo-sync--undone-value (merge)
  "Return what undoing MERGE, a Note's undo record (`:merge'), writes.
The file's projection before the merge: its title, body, tags and
TECHO_AT, which a replace now sends (slice M3a1), so keeping the file
then sends them all.  Its parent is the merge's: a move made on the
server that the merge took stays (slice M3b3b), for no replace sends
a parent, and the review rests on the moved node.  A Task's dates are
its own from before the merge, which a replace sends; its status is
the merge's, the server's, for no replace sends a status, and a
keyword put back would read as a status change of the person's
\(slice M3c5).  Pure."
  (let* ((local (plist-get merge :local))
         (merged (plist-get merge :merged))
         (parent (plist-get merged :parent))
         (local (if (equal (plist-get local :kind) "task")
                    (techo-sync--with-status local merged)
                  local)))
    (if (equal parent (plist-get local :parent))
        (copy-sequence local)
      (techo-sync--with-parent local parent))))

(defun techo-sync--with-status (value other)
  "Return the Task VALUE with OTHER's `status' and `closed', as OTHER has them.
The rest of VALUE's props, its dates, in their order.  Pure."
  (let ((props (cl-remove-if (lambda (member) (memq (car member) '(status closed)))
                             (plist-get value :props)))
        (theirs (cl-remove-if-not (lambda (member) (memq (car member) '(status closed)))
                                  (plist-get other :props))))
    (plist-put (copy-sequence value) :props
               (append (seq-filter (lambda (m) (eq (car m) 'status)) theirs)
                       (seq-filter (lambda (m) (memq (car m) '(deadline scheduled))) props)
                       (cl-remove-if (lambda (m) (memq (car m) '(deadline scheduled))) props)
                       (seq-filter (lambda (m) (eq (car m) 'closed)) theirs)))))

(defun techo-sync--undone-words (record &optional changed)
  "Return the words of the review RECORD's Note is in once its merge is undone.
What the file holds, what is sent and when, and the ways out
\(`techo-sync-resolve').  CHANGED non-nil: the file changed while the
undo was written, and holds neither the merge nor what it held before
\(`techo-sync--recover-intent').  Pure."
  (let ((name (techo-sync--name record))
        (revision (plist-get (plist-get record :base) :revision)))
    (format "%s %s; nothing is sent till it is resolved on the server's revision %s: %s"
            name
            (if changed
                "changed while Techo was undoing its merge, so it holds neither the merge \
nor what it held before"
              (format "holds again what it held before the merge of the server's revision %s"
                      (plist-get (plist-get record :merge) :revision)))
            ;; With a move to make, taking the base drops it (slice M3b4b).
            revision (techo-sync--ways-out (plist-get record :base) record))))

(defun techo-sync-undone-review (record)
  "Return the review RECORD's Note is in once its merge is undone.
A review of the record, as a `restored' one is, with no `:reason': no
step of the table ends it, only the person (`techo-sync-resolve').  It
is `:undone', and rests on the base and its mark now: the version the
Note last agreed with the server, the head while the merge's request
is not answered, the merge once it is.  A newer revision the feed left
waiting (`:behind') still waits, and the next poll reads it once the
review is resolved.  Keeping the file sends it on top of the base;
taking the server's version writes the base into the file.  Pure."
  (let ((base (plist-get record :base)))
    (list :undone t :revision (plist-get base :revision)
          :words (techo-sync--undone-words record)
          :node base :mark (plist-get record :base-mark))))

(defun techo-sync-undo-problem (record read &optional modified gone)
  "Return why the merge of RECORD's Note may not be undone now, or nil.
READ is its file as `techo-sync--node-read' gives it, nil when it cannot be
read; MODIFIED is non-nil when a buffer visiting the file has unsaved
edits.  In words for the person, the first of: no merge to undo, its
undo record (`:merge') gone or never made; the Note stopped, or its ID
in two files (`techo-sync--own-hold'); its node gone on the server
\(`:gone'), so no version is left to resolve on; a write into its file
not acknowledged yet, an undo's among them (`techo-sync--intent-words');
in review already; to settle
since the feed started again; not at rest in `idle': a request of it
out, owed or not settled, as a held Note's is; unsaved edits, which
saved would change the file from the merge; a file that cannot be
read, or that no longer holds the merge, changed since; what it held
before the merge cannot be written into it.  GONE non-nil: nothing is
at the file's name, deleted here, said with the way out (slice M2d2).
Pure."
  (let* ((name (techo-sync--name record))
         (merge (plist-get record :merge))
         (hold (techo-sync--own-hold record))
         (text (plist-get read :text))
         (value (and text (plist-get (techo-sync--node-project record text) :value))))
    (cond ((null merge) (format "%s has no merge to undo" name))
          (hold (format "%s's merge cannot be undone now: %s" name hold))
          ((plist-get record :gone)
           (format "%s is gone on the server, so its merge cannot be undone: %s"
                   name (plist-get record :gone)))
          ;; An undo's write not acknowledged: its recovery decides it first.
          ((plist-get record :intent) (techo-sync--intent-words record))
          ((plist-get record :review)
           (format "%s is in review: resolve it first, with M-x techo-sync-resolve" name))
          ((plist-get record :settle)
           (format "%s is to be read again since the feed started again: undo once that read \
settles it" name))
          ((or (plist-get record :in-flight) (plist-get record :owed)
               (not (eq (plist-get record :state) 'idle)))
           (format "%s has a request out or not settled: wait for its answer, then undo" name))
          ;; A move not settled (slice M3b4b): a review opened over it would
          ;; hold it, and no answer would come.
          ((memq (plist-get (plist-get record :move) :state) '(out stalled read look review))
           (format "%s's merge cannot be undone now: its %s %s, then undo" name
                   ;; Or its Task command (slice M3c7).
                   (if (techo-sync--status-step-p record)
                       (techo-sync--step-op (plist-get record :move))
                     (concat "move " (techo-sync--parent-words (techo-sync--moved-parent record))))
                   (if (eq (plist-get (plist-get record :move) :state) 'stalled)
                       "got no answer within its budget: M-x techo-sync-resume sends it again; \
wait for its answer"
                     "is sent and not answered yet; it goes again once it can, after you log \
in if the server refused the key: wait for its answer")))
          (modified (format "%s has unsaved edits in a buffer: revert them, then undo" name))
          ((and (null read) gone)
           (format "%s was deleted here, and undoing its merge needs its file: %s" name
                   (techo-sync--deleted-way-out record)))
          ((null read) (format "%s cannot be read: make it readable, then undo" name))
          ;; Read under a context the Task does not read the same by (slice
          ;; M3c5's second review): its projection is no measure of the merge.
          ((techo-sync--context-held-words record text)
           (format "%s's merge cannot be undone now: %s" name
                   (techo-sync--context-held-words record text)))
          ((not (techo-sync--same-save-p value (plist-get merge :merged)))
           (format "%s changed since the merge, so there is nothing to undo safely" name))
          (t (let* ((injected (techo-sync--node-inject record text
                                                       (techo-sync--undone-value merge)))
                    (local (techo-sync--local-in-the-way-p record injected text)))
               (cond ((null (plist-get injected :refused)) nil)
                     ;; Local text in the undo's way (M3c1's review).
                     ((techo-sync--fixed-here-p injected local)
                      (techo-sync--undo-in-the-way-words name injected))
                     (t (format "what %s held before the merge cannot be written into it now (%s)"
                                name (techo-sync--refusal-words injected)))))))))

;;;###autoload
(defun techo-sync-undo-merge (file &optional position)
  "Put back what FILE held before its Note's merge, and put the Note in review.
A merge after a final 412 (`techo-sync--apply-merge') keeps an undo
record while the file holds it, its request answered or not.  Undone,
the file holds again its title, body, tags and TECHO_AT from before the
merge (slice M3a1), written as a feed write is, into an open
buffer too (`techo-sync--write-undo'), and the Note is in review,
`undone', on the version it last agreed with the server
\(`techo-sync-undone-review').  Nothing is sent till the person
resolves it (`techo-sync-resolve'): keeping the file sends it on top
of that version; taking the server's version writes that version.
Nothing is changed when the command refuses
\(`techo-sync-undo-problem') or the write is held, and the person is
told why.  When no store opens, return why (`techo-sync--command').
In a Task file it takes the Task at POSITION, point when interactive
\(`techo-sync--node-at', slice M3c4)."
  (interactive (list (or (buffer-file-name)
                         (user-error "Techo: this buffer visits no file")) (point)))
  (techo-sync--command
   (lambda ()
     (techo-sync--open)
     ;; A Note in its local trash, named by its old name (slice M2d1).
     (setq file (techo-sync--note-file file))
     (if (null (techo-sync--node-at file))
         (techo-sync--log 'user "%s is not synced: there is no merge to undo"
                          (file-name-nondirectory file))
       (techo-sync--undo file))) position))

(defun techo-sync--undo-hold-words (why)
  "Return WHY, the words of a hold on a write into a Note, for an undo.
They were a feed write's, which a poll tries again; a poll never makes
an undo again, so they say to run the undo again.  Pure."
  (replace-regexp-in-string
   "the next poll tries again" "M-x techo-sync-undo-merge tries again"
   (replace-regexp-in-string "then poll again" "then run M-x techo-sync-undo-merge again"
                             why t t)
   t t))

(defun techo-sync--undo (file)
  "Undo the merge in FILE, per `techo-sync-undo-merge', or tell why not.
Judged on the record and the file as they are now: the undo's own
refusals first (`techo-sync-undo-problem'), then what holds a
person's take of the server's version (`techo-sync--file-problem',
`techo-sync--write-problem'), in an undo's words
\(`techo-sync--undo-hold-words')."
  (let* ((record (techo-sync--conflict-settled (techo-sync--node-at file)))
         (id (plist-get record :id))
         (read (techo-sync--resolve-read record file))
         (problem (techo-sync-undo-problem record read (techo-sync--modified-p file)
                                           (not (techo-sync--there-p file))))
         (held (and (not problem)
                    ;; What the undo writes shows the merge's status.
                    ;; Judged on the read the undo is written from (slice
                    ;; M3c5's third review).
                    (or (techo-sync--file-problem record t
                                                  (plist-get (plist-get record :merge) :merged)
                                                  read)
                        (techo-sync--write-problem id record)))))
    (cond (problem (techo-sync--log 'user "%s" problem))
          (held (techo-sync--log 'user "%s: the merge was not undone: %s"
                                 (techo-sync--name record) (techo-sync--undo-hold-words held)))
          (t (techo-sync--write-undo id record read)))))

(defun techo-sync--write-undo (id record read)
  "Write what the file of RECORD, node ID's, held before its merge; acknowledge it.
READ is the file as read just now, holding the merge.  The buffers are
judged once more just before the change, and Emacs must not be in the
middle of a command but the undo itself (`techo-sync--judge-buffers',
`techo-sync--busy-p'): held, nothing changes.  Then, in one stretch
\(`techo-note-replace-and-write'): the buffer visiting the file, if
any, takes the text; the write intent, (:undo t :before :after), the
node's hash as read and in the text, commits with the review
\(`techo-sync-undone-review'), so from then on nothing is sent till the
person resolves, whatever cuts the undo short; the worker's write;
then the acknowledgement (`techo-sync--undone').  A write that fails
before its rename leaves the file as it was, and its intent is decided
at once (`techo-sync--recover-intent'): retired, with its review.  A
directory sync that fails after it leaves the intent, and the next
poll's recovery decides it.  The scope's lock is checked first."
  (let* ((file (plist-get record :file)) (name (techo-sync--name record))
         (text (plist-get (techo-sync--node-inject
                           record (plist-get read :text)
                           (techo-sync--undone-value (plist-get record :merge)))
                          :text))
         (intent (list :undo t :before (plist-get read :hash)
                       :after (techo-sync--node-hash record text)))
         (buffers (techo-note-buffers file))
         ;; The person's own undo under way is no command to wait for.
         (why (techo-sync--judge-buffers file buffers (plist-get read :text)
                                         (techo-sync--busy-p
                                          (eq this-command 'techo-sync-undo-merge)))))
    (cond
     (why (techo-sync--log 'user "%s: the merge was not undone: %s" name
                           (techo-sync--undo-hold-words why)))
     ((techo-store-in-transaction-p techo-sync--store)
      (error "Techo: a file write inside a store transaction"))
     (t
      (techo-sync--check-lock)
      (let ((receipt
             (condition-case problem
                 (techo-sync--node-write
                  record file (car buffers) text read
                  (lambda ()
                    ;; The intent and the review, in a commit of their own
                    ;; before the write.
                    (let ((now (techo-sync-record id)))
                      (techo-store-put-record
                       techo-sync--store id
                       (thread-first now
                                     (plist-put :review (techo-sync-undone-review now))
                                     (plist-put :intent intent))))))
               (techo-note-buffer-refused
                (techo-sync--log 'user "%s: the merge was not undone: its buffer would not \
take the change: %s; M-x techo-sync-undo-merge tries again" name
                                 (error-message-string (nth 2 problem)))
                nil)
               (techo-note-not-synced
                (techo-sync--log 'user "%s holds again what it held before the merge, but its \
sync failed: the next poll tries again, and the Note is in review meanwhile" name)
                nil)
               (techo-note-error
                (techo-sync--log 'user "%s: the merge was not undone: its write failed (%s)"
                                 name (error-message-string problem))
                ;; Decided at once, by the file's bytes.
                (let ((now (techo-sync-record id)))
                  (when (plist-get now :intent) (techo-sync--recover-intent id now)))
                nil))))
        (when receipt
          (techo-sync--undone id text (plist-get receipt :hash))))))))

(defun techo-sync--undone (id text hash)
  "Acknowledge the undo written in node ID's file: TEXT, its bytes hashing to HASH.
A commit of its own: TEXT's projection is the latest save, HASH its
hash, the write intent goes, and so does the merge's undo record: the
merge is undone.  The review the intent committed with stays, and the
person is told it, with its ways out (`techo-sync-resolve'); a Note
whose review went meanwhile is told the undo is taken."
  (let* ((record (techo-sync-record id))
         (value (plist-get (techo-sync--node-project record text) :value)))
    (techo-store-put-record
     techo-sync--store id
     (thread-first record
                   (plist-put :save value)
                   (plist-put :hash hash)
                   (plist-put :merge nil)
                   (plist-put :intent nil)
                   (techo-sync--with-context text)))
    (if (plist-get record :review)
        (techo-sync--log 'user "%s is in review: %s" (techo-sync--name record)
                         (plist-get (plist-get record :review) :words))
      (techo-sync--log 'user "%s holds again what it held before the merge"
                       (techo-sync--name record)))))

(defun techo-sync--recover-intents ()
  "Decide each write intent in the store, Note by Note.
A worker's write not acknowledged: a kill cut it, or its sync failed.
Run when a session's store opens, after its restart, and at the start
of every poll, before the page is asked; never inside a transaction.
A move to or from a local trash not acknowledged (`:move', slice M2d1)
is decided by its own recovery (`techo-sync--recover-move').  One
Note's failure is logged, and the others go on.  A lost lock ends the
session (`techo-sync--check-lock').  Then each promotion open is
carried on, or held, from its two files as they are
\(`techo-sync--promotions-recover', slice M3c8b)."
  (techo-sync--recover-writes)
  (techo-sync--promotions-recover))

(defun techo-sync--recover-writes ()
  "Decide each worker's write intent in the store, Note by Note.
See `techo-sync--recover-intents'."
  (dolist (id (techo-store-ids techo-sync--store))
    (let ((record (techo-sync-record id)))
      (when (plist-get record :intent)
        (condition-case problem
            (cond ((plist-get (plist-get record :intent) :move)
                   (techo-sync--recover-move id record))
                  ;; A Task made elsewhere, arriving (slice M3c8c).
                  ((techo-sync--arriving-p record) (techo-sync--arrival-go id))
                  (t (techo-sync--recover-intent id record)))
          (techo-sync-not-open (signal (car problem) (cdr problem)))
          (error (techo-sync--say-once
                  (cons 'intent id) 'user
                  (let ((intent (plist-get record :intent)))
                    (if (plist-get intent :move)
                        (format "%s: its move from %s to %s was not decided: %s; the next \
poll tries again"
                                (techo-sync--name record)
                                (file-name-nondirectory (plist-get intent :from))
                                (file-name-nondirectory (plist-get intent :to))
                                (error-message-string problem))
                      (format "%s: the write of %s into it was not decided: %s; the next \
poll tries again"
                              (techo-sync--name record) (techo-sync--intent-what intent)
                              (error-message-string problem)))))))))))

(defun techo-sync--synced-again (id file name what)
  "Sync FILE, NAME's, and its directory again, WHAT being written in it.
Where the write renamed it: through a link, as `techo-note-write'
goes.  Return non-nil once synced; a sync that fails is logged, and
told once for node ID's Note while it fails (`techo-sync--say-once')."
  (condition-case problem
      (let ((real (file-truename file)))
        (funcall techo-note-sync-function
                 (list real (file-name-directory real)))
        t)
    (error (techo-sync--say-once
            (cons 'synced id) 'user
            (format "%s holds %s, but its sync failed again (%s): the next poll tries again"
                    name what (error-message-string problem)))
           nil)))

(defun techo-sync--recover-intent (id record)
  "Decide the write intent of RECORD, node ID's, by its node's bytes now.
Read through the node seam (`techo-sync--node-read'): a file node's
bytes are its file's.  Still those it held before the write: the
write never happened, and the intent is retired (L4): a kill cut it,
so the cursor did not move and the next page applies the item again;
or it failed, so the Note
is behind and the poll reads it again.  Those the write meant: the
file a link names and its directory are synced, then the write is
acknowledged as the feed does (`techo-sync--acknowledge'), and the
Note is to settle again (`:settle') when that node was read under a
mark no longer synced to; a merge's (`:apply', slice M2b3) is
acknowledged as its write is (`techo-sync--applied'), and the Note
takes `apply'; an undo's (`:undo', slice M2b4) too
\(`techo-sync--undone'), and the Note stays in the review its intent
committed with.  A sync that fails keeps the intent, and is logged.
None of these is acknowledged while a buffer visiting the file, under
any name, has unsaved edits or holds other text
\(`techo-sync-recovery-buffer-problem', slice M2c1): its next save
would put that text back on top of what was written.  The intent is
kept, with those words (`techo-sync--intent-held'), till a later poll.
Anything else, a file gone, refused or holding other bytes: the
intent is dropped, and the file named; an undo's takes the merge's
undo record with it, and the Note stays in review, for the file
holds neither the merge nor what it replaced.  An undo never written
ends its review too: the merge is as it was.  A restore's (`:restore',
slice M2d2), which makes the file: nothing at its name, it never made
it, and the intent is retired; anything else there but the bytes it
meant, another program's file or one changed since, is kept as it is,
never deleted, and the intent is dropped; the person is told either
way.  The bytes it meant are acknowledged as any write's, buffers
judged first, and the person is told the restore is done.  A Task's
write is not acknowledged, nor dropped, while its file's context reads
it otherwise than its record (`techo-sync--context-held-words', slice
M3c5's reviews): written, or edited on top since, the intent waits,
its words those of the context, till it is back or the Task is
forgotten.  Reading the same, it is acknowledged, the context taken.
The scope's lock is checked before anything is synced or
written."
  (let* ((non-essential t)
         (intent (plist-get record :intent))
         (file (plist-get record :file))
         ;; The node, read through the seam: its hash is judged, not the file's.
         (read (and (file-exists-p file) (techo-sync--node-read record)))
         (hash (plist-get read :hash))
         (name (techo-sync--name record))
         (held nil)
         (what (techo-sync--intent-what intent)))
    (techo-sync--check-lock)
    (cond
     ;; A restore's (slice M2d2): nothing at the name, it never made the file.
     ((and (plist-get intent :restore) (not (techo-sync--there-p file)))
      (techo-store-put-record techo-sync--store id (plist-put record :intent nil))
      (techo-sync--log 'user "%s was not restored: Techo's write of it did not happen; \
run M-x techo-restore-local-copy again" name))
     ;; Something else at its name: kept, never deleted, and nothing restored.
     ((and (plist-get intent :restore) (not (equal hash (plist-get intent :after))))
      (techo-store-put-record techo-sync--store id (plist-put record :intent nil))
      (techo-sync--log 'user "%s was not restored: what is at its name now is not what \
Techo wrote there (another program made it, or it was changed before Techo's write was \
acknowledged), so Techo keeps it as it is and takes nothing from it" name))
     ((equal hash (plist-get intent :before))
      ;; An undo never written leaves the merge as it was: no review.
      (techo-store-put-record techo-sync--store id
                              (plist-put (if (plist-get intent :undo)
                                             (plist-put record :review nil)
                                           record)
                                         :intent nil))
      (techo-sync--log (if (plist-get intent :undo) 'user 'step) "%s: %s was never \
written into it; its write intent is retired" name what))
     ;; Written into a Task whose file's context changed since, and which
     ;; reads otherwise under it (slice M3c5's reviews): acknowledged, its
     ;; text would be agreed as it reads under that context.  The intent
     ;; waits, as for a buffer below, till the context is back or the Task
     ;; is forgotten; so it does with an edit made on top of the write, which
     ;; a save then sends as nothing (`techo-sync--saved-task').
     ((and hash (techo-sync--context-held-words record (plist-get read :text))
           (setq held (techo-sync--cut-write-words record (plist-get read :text))))
      (techo-sync--intent-held id record held))
     ;; Written, but a buffer on the file has unsaved edits or other
     ;; text: the intent waits, so that buffer's save cannot pass for an
     ;; edit made on top of what was written.
     ((and (equal hash (plist-get intent :after))
           (setq held (techo-sync--recovery-buffers-problem file (plist-get read :text))))
      (techo-sync--intent-held id record held))
     ((and (plist-get intent :undo) (equal hash (plist-get intent :after)))
      ;; An undo written: acknowledged as its write would have been.
      (when (techo-sync--synced-again id file name what)
        (techo-sync--undone id (plist-get read :text) hash)))
     ((and (plist-get intent :apply) (equal hash (plist-get intent :after)))
      ;; A merge written: acknowledged as its write would have been.
      (when (techo-sync--synced-again id file name what)
        (techo-sync--applied id intent (plist-get read :text) hash)))
     ((equal hash (plist-get intent :after))
      (when (techo-sync--synced-again id file name what)
        (techo-sync--acknowledge
         id (if (equal (plist-get intent :mark)
                       (plist-get (techo-store-sync techo-sync--store) :synced))
                record
              ;; A node read under a mark no longer synced to: its
              ;; revision is in doubt, so the Note is read again.
              (plist-put (copy-sequence record) :settle t))
         intent (plist-get read :text) hash)
        (techo-sync--log 'step "%s: revision %s written from the server, \
acknowledged" name (plist-get (plist-get intent :node) :revision))
        ;; The person asked for a restore: it is done (slice M2d2).
        (when (plist-get intent :restore)
          (techo-sync--log 'user "%s" (techo-sync--restored-words
                                      name (plist-get (plist-get intent :node) :revision)))
          (techo-missing--refresh-open))))
     ((plist-get intent :undo)
      ;; Neither the merge nor what it replaced: nothing to undo, and the
      ;; review stays, in words that say so, so nothing is sent till the
      ;; person resolves.
      (let* ((review (plist-get record :review))
             (review (if (plist-get review :undone)
                         (plist-put (copy-sequence review) :words
                                    (techo-sync--undone-words record t))
                       review)))
        (techo-store-put-record techo-sync--store id
                                (thread-first record
                                              (plist-put :intent nil)
                                              (plist-put :merge nil)
                                              (plist-put :review review)))
        (techo-sync--log 'user "%s changed after Techo began to write %s into it: that \
write is dropped, and the Note is in review: %s" name what (plist-get review :words))))
     (t
      (techo-store-put-record techo-sync--store id (plist-put record :intent nil))
      (techo-sync--log 'user "%s changed after Techo began to write %s into it: that \
write is dropped" name what)))))

(defun techo-sync--intent-held (id record words)
  "Keep the write intent of RECORD, node ID's, written but held for WORDS.
The words go on the intent (`:held'), so whatever meets the intent
says them (`techo-sync--intent-words'): the poll, `techo-sync-behind',
`techo-sync-resolve', `techo-sync-undo-merge' and `techo-sync-resume'.
They name the buffer that holds it and what to do, and they go with
the intent once it is decided.  Nothing says a revision waits: the
file holds what was written.  A commit of its own, made only when the
words change, the scope's lock checked by the caller; the person is
told when they do."
  (let* ((intent (plist-get record :intent))
         (changed (not (equal words (plist-get intent :held))))
         (record (if changed
                     (plist-put record :intent (plist-put (copy-sequence intent) :held words))
                   record)))
    (when changed (techo-store-put-record techo-sync--store id record))
    (techo-sync--log (if changed 'user 'step) "%s" (techo-sync--intent-words record))))

(defun techo-sync--remove-leftovers ()
  "Delete the temporary files a worker's write cut short left.
In the directory of each enrolled Note's file, the one a symbolic
link names, and of each Note's file, a local trash's too, which is not
enrolled (slice M2d1), each regular file named `.techo-write-*' goes.
A symbolic link or a directory of that name stays, and a remote
directory is never looked in.  A failure is logged, never signalled."
  (let ((non-essential t))
    (dolist (dir (seq-uniq
                  (mapcar (lambda (file)
                            ;; Where a write of it puts its temporary
                            ;; file: beside what a link names.
                            (file-name-directory
                             (if (file-remote-p file) file (file-truename file))))
                          (append (techo-store-field techo-sync--store :enrolled)
                                  (delq nil (mapcar (lambda (id)
                                                      (plist-get (techo-sync-record id) :file))
                                                    (techo-store-ids techo-sync--store)))))))
      (unless (file-remote-p dir)
        (dolist (file (condition-case problem
                          (directory-files dir t "\\`\\.techo-write-" t)
                        (error (techo-sync--log 'step "%s was not searched for \
leftover temporary files: %s" dir (error-message-string problem))
                               nil)))
          (condition-case problem
              ;; Its own status, not a link's target's: a regular file.
              (when (string-prefix-p "-" (file-attribute-modes (file-attributes file)))
                (delete-file file)
                (techo-sync--log 'step "%s, left by a write cut short, is removed" file))
            (error (techo-sync--log 'step "%s, left by a write cut short, was not \
removed: %s" file (error-message-string problem)))))))))

;;;; The local trash (slice M2d1)

(defvar org-agenda-files)
(defvar org-agenda-skip-unavailable-files)
(defvar org-directory)

(defconst techo-sync--kept-here
  "its text is kept here, and Techo cannot send it, since the Note no longer exists on the server"
  "What becomes of a purged Note's text kept where it is (slice M2d1).")

(defun techo-sync-move-owed (record)
  "Return the move RECORD's file is owed: `trash', `untrash' or nil.
Its node is away on the server when its base is `trashed', or it was
purged (`:purged'); its text is in its local trash when the record says
so (`:trash').  When the two disagree a move is owed; it is worked out
each time, never stored.  `trash' when away and not in the trash, and
nothing holds the Note: no local edit, request or review, no stop, no
second file (`techo-sync-note-hold'), and it is not to be read again
since the feed started again (`:settle').  `untrash' when in the trash
and not away.  Neither while a write or a move of its file is not
acknowledged (`:intent'): its recovery decides that first.  Never for
a Task, a heading: its file holds the other Tasks too, so it stays in
place, held and listed (decision C5, slice M3c4).  Pure."
  (let ((away (or (equal (plist-get (plist-get record :base) :state) "trashed")
                  (plist-get record :purged)))
        (in (plist-get record :trash)))
    (cond ((plist-get record :intent) nil)
          ;; A Task's file holds other Tasks: never moved (decision C5).
          ((techo-sync--heading-p record) nil)
          ((and away (not in))
           (and (not (techo-sync-note-hold record)) (not (plist-get record :settle)) 'trash))
          ((and in (not away)) 'untrash))))

(defun techo-sync-state-only-p (base node)
  "Return non-nil when NODE differs from BASE in its state alone, or not at all.
NODE is an item's node, its body unchanged since BASE (its snapshot
not past BASE's revision): the same title, tags, props, content type
and parent, and a state BASE takes (`techo-sync-state-takeable-p').
Such an item writes nothing into the file (slice M2d1); a move writes
the file's TECHO_PARENT (slice M3b3b).  Pure."
  (and (techo-sync-state-takeable-p base node)
       (cl-every (lambda (key) (equal (plist-get base key) (plist-get node key)))
                 '(:title :tags :props :content-type :parent))))

(defun techo-sync-trash-names (file id)
  "Return the two names FILE's local trash may take, beside it, for node ID.
FILE_trash, as Org's `_archive': `todo.org' gives `todo.org_trash';
then the same with ID after the base, `todo-ID.org_trash'.  Pure."
  (list (concat file "_trash")
        (concat (file-name-sans-extension file) "-" id (file-name-extension file t) "_trash")))

(defun techo-sync-trash-name (file id taken-p)
  "Return the name of FILE's local trash, node ID's, beside it; or nil.
The first of `techo-sync-trash-names' that TAKEN-P, a function of a
name, says is free; nil when both are taken, and the move waits.
Pure, but for TAKEN-P."
  (seq-find (lambda (name) (not (funcall taken-p name))) (techo-sync-trash-names file id)))

(defun techo-sync-move-problem (facts)
  "Return why the move FACTS describe waits, in words for the person; or nil.
FACTS is a plist: `:direction', `trash' or `untrash'; `:event', what
became of the Note on the server, \"was trashed on the server\", \"was
purged on the server\" or \"is on the server again\"; `:name', the
Note's name; `:from', the file's name now, and `:to', its new name,
nil when both trash names are taken (`:names'); `:shown', the new name
as the person reads it; `:dir', non-nil when FROM's directory is there,
`:where' that directory as the person reads it; `:exists', non-nil
when FROM is; `:buffers', a (NAME . FILE) for each live buffer that
visits FROM or TO under any name; `:auto-save', an auto-save file of
FROM newer than it (J10); `:links', FROM's number of names;
`:writable', non-nil when its directory is; `:hash', the hash of
FROM's bytes, and `:agreed', the hash last agreed; `:taken', what is
at TO when it is not free: `file', another file; `note', the file of
another Note Techo syncs; `same', a file holding this Note itself;
`claimed', no file, but another Note Techo syncs names it.  The first
of: the directory or FROM gone; both trash names taken; a buffer on
either name, which Techo never touches; unsaved work in an auto-save
file; a second name, which the move would leave behind; a read-only
directory; bytes not those agreed, an edit not sent, kept here (in the
trash, an edit by hand); TO taken, which a move back never replaces.
Pure."
  (let* ((from (plist-get facts :from)) (to (plist-get facts :to))
         (here (file-name-nondirectory from))
         (event (plist-get facts :event))
         (head (format "%s %s" (plist-get facts :name) event))
         (buffer (car (plist-get facts :buffers))))
    (cond ((not (plist-get facts :dir))
           (format "%s, but %s is not there (unmounted?): it moves once that is back"
                   head (plist-get facts :where)))
          ((not (plist-get facts :exists))
           (format "%s, but %s is gone from disk: nothing moves" head here))
          ((null to)
           (format "%s, but %s are both taken: move one away, then poll again" head
                   (mapconcat #'file-name-nondirectory (plist-get facts :names) " and ")))
          (buffer
           (format "%s: %s is open in buffer %s: close it, then poll, and %s moves to %s"
                   head (file-name-nondirectory (cdr buffer)) (car buffer) here
                   (plist-get facts :shown)))
          ((plist-get facts :auto-save)
           (format "%s: %s has unsaved work in its auto-save file, %s: recover it with \
M-x recover-file, or delete the auto-save file, then poll again"
                   head here (plist-get facts :auto-save)))
          ((> (or (plist-get facts :links) 1) 1)
           (format "%s: %s has a second name, a hard link, which a move would leave \
behind: remove the other name, then poll again" head here))
          ((not (plist-get facts :writable))
           (format "%s: %s is in a read-only directory, where a move makes a new name: \
make the directory writable, then poll again" head here))
          ((not (equal (plist-get facts :hash) (plist-get facts :agreed)))
           (cond ((eq (plist-get facts :direction) 'untrash)
                  (format "%s: %s, where its text is kept, changed on disk since it was \
trashed: put back what it held and poll again, or forget the Note with M-x \
techo-sync-forget in its buffer" head here))
                 ((equal event "was purged on the server")
                  (format "%s: it holds an edit not sent; %s" head techo-sync--kept-here))
                 (t (format "%s while it holds an edit not sent: kept here" head))))
          ((plist-get facts :taken)
           (let ((there (file-name-nondirectory to)))
             (pcase (plist-get facts :taken)
               ('same (format "%s, but %s holds this same Note already, saved there since \
its trash: keep one of %s and %s and remove the other, then poll again"
                              head there there here))
               ('note (format "%s, but %s is the file of another Note Techo syncs: rename \
it, which stops syncing it, or forget that Note, then poll again, and %s moves back"
                              head there here))
               ('claimed (format "%s, but another Note Techo syncs names %s: forget that \
Note, then poll again, and %s moves back" head there here))
               (_ (format "%s, but another file is at %s: move it away, then poll again, \
and %s moves back" head there here))))))))

(defun techo-sync-move-recovery (facts)
  "Return what to do with a move not acknowledged, by what is at its names now.
FACTS is a plist: `:from' and `:to', non-nil when something is at the
old name and at the new one; `:same', non-nil when both names are one
file, one inode on one device.  A directory gone (unmounted?) has
neither name there.  Never by bytes: a move changes none, and a
file edited since is still the Note's.  One of:

  `finish'      both names are the one file, as a kill between the new
                name and the old one's removal leaves it: the old name
                goes, then the move is acknowledged;
  `acknowledge' only the new name is there: it moved;
  `retire'      only the old name is there: it never moved, and the
                move is owed again;
  `absent'      neither name, their directory there or not: the intent
                stays, for a later poll;
  `both'        both names, as two different files: the intent stays,
                and nothing is deleted.

Never dropped.  Pure."
  (cond ((plist-get facts :same) 'finish)
        ((and (plist-get facts :to) (not (plist-get facts :from))) 'acknowledge)
        ((and (plist-get facts :from) (not (plist-get facts :to))) 'retire)
        ((plist-get facts :from) 'both)
        (t 'absent)))

(defun techo-sync--there-p (name)
  "Return non-nil when something is at NAME: a file, a directory, or a link."
  (and (file-attributes name) t))

(defun techo-sync--claimer (name &optional own)
  "Return the ID of a Note, not OWN, whose record names NAME, or nil.
Its file (`:file'), or the name its text left for its local trash
\(`:trash')."
  (seq-find (lambda (id)
              (and (not (equal id own))
                   (let ((record (techo-sync-record id)))
                     (or (equal (plist-get record :file) name)
                         (equal (plist-get (plist-get record :trash) :from) name)))))
            (techo-store-ids techo-sync--store)))

(defun techo-sync--taken-p (name &optional own)
  "Return non-nil when NAME is not free for a move of node OWN's file.
Something is at it (`techo-sync--there-p'), or another Note's record
names it (`techo-sync--claimer'), though its file is not there now."
  (or (techo-sync--there-p name) (and (techo-sync--claimer name own) t)))

(defun techo-sync--taken-kind (name id)
  "Return why NAME is not free for node ID's file to move back to, or nil.
See `techo-sync-move-problem''s `:taken'."
  (cond ((techo-sync--there-p name)
         (cond ((techo-sync--holds-id-p name id) 'same)
               ((or (techo-sync--claimer name id)
                    (member (file-truename name) (techo-sync-field :enrolled)))
                'note)
               (t 'file)))
        ((techo-sync--claimer name id) 'claimed)))

(defun techo-sync--bytes-hash (file)
  "Return the hash of FILE's bytes, as agreed hashes are; nil if none is read."
  (and file (file-regular-p file) (file-readable-p file)
       (condition-case nil
           (with-temp-buffer
             (set-buffer-multibyte nil)
             (insert-file-contents-literally file)
             (secure-hash 'sha256 (current-buffer)))
         (error nil))))

(defun techo-sync--same-file-p (a b)
  "Return non-nil when A and B are two names of one file."
  (let ((x (file-attributes a)) (y (file-attributes b)))
    (and x y (equal (file-attribute-file-identifier x) (file-attribute-file-identifier y)))))

(defun techo-sync--move-event (record direction)
  "Return what became of RECORD's Note on the server, for a move in DIRECTION.
In words that follow its name: trashed, purged, or on the server again."
  (cond ((eq direction 'untrash) "is on the server again")
        ((plist-get record :purged) "was purged on the server")
        (t "was trashed on the server")))

(defun techo-sync--move-facts (record direction)
  "Return what `techo-sync-move-problem' judges of RECORD's move in DIRECTION.
FROM is the record's file; TO the free name of its local trash beside
it (`techo-sync-trash-name'), or the name it came from.  A name another
Note's record holds is not free (`techo-sync--taken-p').  Taken as the
file system and the buffers are now."
  (let* ((non-essential t)
         (from (plist-get record :file)) (id (plist-get record :id))
         (to (if (eq direction 'trash)
                 (techo-sync-trash-name from id (lambda (name) (techo-sync--taken-p name id)))
               (plist-get (plist-get record :trash) :from)))
         (dir (file-name-directory from))
         (exists (file-exists-p from))
         (auto-save (and exists (techo-note-newer-auto-save from))))
    (list :direction direction
          :event (techo-sync--move-event record direction)
          :name (techo-sync--name record) :from from :to to
          :names (techo-sync-trash-names from id)
          :shown (and to (abbreviate-file-name to))
          :dir (file-directory-p dir) :where (abbreviate-file-name dir)
          :exists exists
          :buffers (append (mapcar (lambda (buffer) (cons (buffer-name buffer) from))
                                   (techo-note-buffers from))
                           (and to (mapcar (lambda (buffer) (cons (buffer-name buffer) to))
                                           (techo-note-buffers to))))
          :auto-save (and auto-save (abbreviate-file-name auto-save))
          :links (and exists (file-attribute-link-number (file-attributes from)))
          :writable (file-writable-p dir)
          :hash (and exists (techo-sync--bytes-hash from))
          :agreed (plist-get record :agreed-hash)
          :taken (and to (eq direction 'untrash) (techo-sync--taken-kind to id)))))

(defun techo-sync--agenda-words (file)
  "Return words saying the variable `org-agenda-files' names FILE; or \"\".
Org's agenda asks about a file it names that is gone, unless
`org-agenda-skip-unavailable-files' is set.  A directory there lists
only `.org' files, never a local trash, and a file that holds the list
is not read, and a remote name is never looked up.  Names are taken
as Org takes them, from `org-directory'."
  (if (and (boundp 'org-agenda-files) (consp org-agenda-files)
           (not (and (boundp 'org-agenda-skip-unavailable-files)
                     org-agenda-skip-unavailable-files))
           (let ((dir (or (and (boundp 'org-directory) org-directory) default-directory)))
             (cl-some (lambda (name)
                        (and (stringp name) (not (file-remote-p name))
                             (let ((non-essential t))
                               (equal (file-truename (expand-file-name name dir)) file))))
                      org-agenda-files)))
      (format "; org-agenda-files names %s: take it out there, or the agenda asks about it"
              (abbreviate-file-name file))
    ""))

(defun techo-sync--moved-words (record &optional back)
  "Return what the person is told of RECORD's file in its local trash.
Trashed or purged on the server, and where its text is, with any name
the variable `org-agenda-files' gives it (`techo-sync--agenda-words');
or that the trash file is gone from disk, when it is.  BACK, the trash
file it came from: it is back."
  (let* ((name (techo-sync--name record)) (trash (plist-get record :trash))
         (file (abbreviate-file-name (plist-get record :file)))
         (event (techo-sync--move-event record 'trash)))
    (cond (back (format "%s is on the server again: it is back from %s"
                        name (file-name-nondirectory back)))
          ((not (techo-sync--there-p (plist-get record :file)))
           (format "%s %s, and %s, where its text was kept, is gone from disk"
                   name event file))
          ((plist-get record :purged)
           (format "%s %s: its text is kept in %s%s" name event file
                   (techo-sync--agenda-words (plist-get trash :from))))
          (t (format "%s %s: its text is in %s, and it comes back if untrashed%s"
                     name event file (techo-sync--agenda-words (plist-get trash :from)))))))

(defun techo-sync--kept-words (record)
  "Return why RECORD's Note, away on the server, stays where it is.
What holds it (`techo-sync-note-hold'): an edit not sent, a stop, a
second file or a review.  Purged, its text is kept, and nothing of it
can be sent: the Note no longer exists on the server, so a review's
ways out no longer work.  An edit held for the server's trash is kept
and not sent, and goes at the person's save or resume once the Note
is on the server again (`techo-sync--trash-words', slice M3a4); not
while it is stopped or in two files, whose cause is said."
  (let ((cause (cond ((plist-get record :stopped) "it was stopped")
                     ((plist-get record :conflict) "its ID is in two files")
                     ((plist-get record :review) "it was in review")
                     (t "it holds an edit not sent"))))
    (cond ((plist-get record :purged)
           (format "%s was purged on the server: %s; %s"
                   (techo-sync--name record) cause techo-sync--kept-here))
          ;; An edit held for the server's trash, or out of it again (M3a4).
          ((and (not (techo-sync--own-hold record)) (techo-sync--trash-words record)))
          (t (format "%s was trashed on the server while %s: kept here"
                     (techo-sync--name record) cause)))))

(defun techo-sync--move-words (record)
  "Return what RECORD's Note is told of its local trash now, or nil.
A move owed: why it waits (`techo-sync-move-problem'), why the file
system refused it (`:unmoved'), or that the next poll makes it.  In the
trash: where its text is.  Away on the server but held where it is by
the Note itself: why (`techo-sync--kept-words')."
  (let ((direction (techo-sync-move-owed record)))
    (cond (direction
           (let ((facts (techo-sync--move-facts record direction)))
             (or (techo-sync-move-problem facts)
                 (techo-sync--unmoved-words record direction)
                 (format "%s %s: it moves to %s at the next poll"
                         (plist-get facts :name) (plist-get facts :event)
                         (plist-get facts :shown)))))
          ((plist-get record :trash) (techo-sync--moved-words record))
          ((and (or (plist-get record :purged)
                    (equal (plist-get (plist-get record :base) :state) "trashed"))
                (techo-sync-note-hold record))
           (techo-sync--kept-words record)))))

(defun techo-sync--record-of-trashed (file)
  "Return the record of the Note whose text left FILE for its local trash, or nil."
  (let ((truename (file-truename file)))
    (cl-loop for id in (techo-store-ids techo-sync--store)
             for record = (techo-sync-record id)
             when (equal (plist-get (plist-get record :trash) :from) truename)
             return record)))

(defun techo-sync--record-of-note (file)
  "Return the record of FILE's Note: by its file, or by the name it had.
A Note whose text is in its local trash is found by either name
\(`techo-sync--record-of-trashed'), for a restore of FILE.  The
commands that take a file find theirs at point (`techo-sync--node-at').
For a Task file, its first Task's: a restore refuses a Task
\(`techo-sync-restore-problem', slice M3c4)."
  (or (techo-sync--record-of-file file) (techo-sync--record-of-trashed file)))

(defun techo-sync--note-file (file)
  "Return the file FILE's Note is in now: FILE, or its local trash.
For the commands that take a file, named by the Note's old name.  A
Task file has a record for each Task, and never a local trash: FILE."
  (let ((record (and (not (techo-sync--record-of-file file))
                     (techo-sync--record-of-trashed file))))
    (if record (plist-get record :file) file)))

(defun techo-sync--unmoved-words (record direction)
  "Return why RECORD's move in DIRECTION is not made, the file system refusing.
Nil unless the record keeps such a refusal (`:unmoved') for this same
move: the same direction, from the same file."
  (let ((unmoved (plist-get record :unmoved)))
    (and unmoved (eq (plist-get unmoved :direction) direction)
         (equal (plist-get unmoved :from) (plist-get record :file))
         (plist-get unmoved :words))))

(defun techo-sync--owed-moves ()
  "Move each Note's file that is owed a move, to or from its local trash.
At each poll, after the writes not acknowledged are decided
\(`techo-sync--recover-intents'), outside any event and transaction."
  (dolist (id (techo-store-ids techo-sync--store))
    (techo-sync--owed-move id)))

(defun techo-sync--owed-move (id)
  "Move node ID's file if it is owed a move (`techo-sync-move-owed').
Right after an acknowledgement or a purge that makes one owed, and at
each poll.  A move the file system refused (`:unmoved') and that was
tried again this session (`techo-sync--moves-tried') waits for a
person's poll or a sign-in, or for its file to change.  An error in it
is told once (`techo-sync--say-once'), and the feed goes on; no store
open still goes up."
  (condition-case problem
      (let* ((record (techo-sync-record id))
             (direction (and record (techo-sync-move-owed record))))
        (when (and direction
                   (not (and (member id techo-sync--moves-tried)
                             (techo-sync--unmoved-words record direction))))
          (techo-sync--move id direction)))
    (techo-sync-not-open (signal (car problem) (cdr problem)))
    (error (techo-sync--say-once
            (cons 'move id) 'user
            (format "%s: an error in its move to or from its local trash: %s; the next \
poll tries again"
                    (let ((record (techo-sync-record id)))
                      (if record (techo-sync--name record) id))
                    (error-message-string problem))))))

(defun techo-sync--purged (id)
  "Tell what comes of node ID's file, its node just purged (`:purged').
Already in its local trash: it stays there, and the words say so.  A
move owed: it moves now (`techo-sync--owed-move').  Held by the Note
itself, an edit not sent among others: it stays where it is, gone and
purged, and the words say why.  A write or a move not acknowledged:
its recovery at the next poll decides it first."
  (let ((record (techo-sync-record id)))
    (cond ((null record))
          ((plist-get record :trash)
           (techo-sync--say-once (cons 'move id) 'user (techo-sync--moved-words record)))
          ((techo-sync-move-owed record) (techo-sync--owed-move id))
          ((techo-sync-note-hold record)
           (techo-sync--say-once (cons 'move id) 'user (techo-sync--kept-words record))))))

(defun techo-sync--state-only-read-p (record node)
  "Return non-nil when NODE, read for RECORD, differs from its base in state alone.
Its body is the base's too, and RECORD may take it as it is now: no
hold of its own (`techo-sync-note-hold'), a save since the read went
among them, and no write not acknowledged.  Such a read writes nothing
\(`techo-sync--state-taken')."
  (let ((base (plist-get record :base)))
    (and node (techo-sync-state-only-p base node)
         (equal (plist-get node :body) (plist-get base :body))
         (not (techo-sync-note-hold record)) (not (plist-get record :intent)))))

(defun techo-sync--state-taken (id record node)
  "Take NODE, a node that differs from RECORD's base in its state alone.
An item's, or a read's (`techo-sync--state-only-read-p').  RECORD is
node ID's.  Nothing is written into the file, nor into a buffer: one
commit makes NODE, with the base's body, the base, under
the mark synced to, and settles a revision that waited
\(`techo-sync-behind-settled'), the scope's lock checked first.  Then
the move it makes owed goes (`techo-sync--owed-move')."
  (techo-sync--check-lock)
  (techo-store-put-record
   techo-sync--store id
   (techo-sync-behind-settled
    (thread-first (copy-sequence record)
                  (plist-put :base (plist-put (copy-sequence node) :body
                                              (plist-get (plist-get record :base) :body)))
                  (plist-put :base-mark (plist-get (techo-store-sync techo-sync--store)
                                                   :synced)))))
  (techo-sync--log 'step "%s: revision %s taken from the server, only its state changed: \
nothing is written" (techo-sync--name record) (plist-get node :revision))
  (techo-sync--owed-move id))

(defun techo-sync--move (id direction)
  "Move node ID's file in DIRECTION, `trash' or `untrash', unless it must wait.
The problem is judged just before the move, on the file system and the
buffers as they are (`techo-sync-move-problem'), with nothing between
that judgement and the move that reads input, runs a timer or takes
process output; one is told once (`techo-sync--say-once').  Then the
move's intent, (:move DIRECTION :from FROM :to TO), commits alone, the
scope's lock checked first; the file moves (`techo-note-move'), never
over a file; and one commit acknowledges it (`techo-sync--moved').  A
sync that fails after the move keeps the intent, and the next poll
decides it.  A move that fails is decided at once as a kill's would be
\(`techo-sync--recover-move').  Never inside a transaction."
  (let* ((record (techo-sync-record id))
         (facts (techo-sync--move-facts record direction))
         (problem (techo-sync-move-problem facts))
         (from (plist-get facts :from)) (to (plist-get facts :to)))
    (cond
     (problem (techo-sync--say-once (cons 'move id) 'user problem))
     ((techo-store-in-transaction-p techo-sync--store)
      (error "Techo: a file move inside a store transaction"))
     (t
      (let ((intent (list :move direction :from from :to to)))
        (techo-sync--check-lock)
        (techo-store-put-record techo-sync--store id
                                (plist-put (copy-sequence record) :intent intent))
        (when (techo-sync--move-file id record direction from to)
          (techo-sync--moved id intent)))))))

(defun techo-sync--move-file (id record direction from to)
  "Move node ID's file FROM to TO (`techo-note-move'); return non-nil once done.
RECORD is node ID's, and DIRECTION the move's.  A sync that fails
after the move keeps the intent, its words on it
\(`techo-sync--intent-held'), for the next poll.  A move that fails is
decided at once as after a kill (`techo-sync--recover-move'), which
tells what it holds.  Retired, for the file system refused it: the
refusal is kept on the record (`:unmoved'), the person told once, and
the move waits for a person's poll (`techo-sync--owed-move')."
  (condition-case problem
      (progn (techo-note-move from to) t)
    (techo-note-not-synced
     (techo-sync--check-lock)
     (techo-sync--intent-held
      id (techo-sync-record id)
      (format "its directory's sync failed (%s): the next poll tries again"
              (error-message-string (nth 3 problem))))
     nil)
    (error
     (techo-sync--recover-move id (techo-sync-record id))
     (let ((after (techo-sync-record id)))
       (unless (plist-get after :intent)
         (let ((words (format "%s, but its move from %s to %s failed (%s)%s"
                              (format "%s %s" (techo-sync--name record)
                                      (techo-sync--move-event record direction))
                              (file-name-nondirectory from) (file-name-nondirectory to)
                              (error-message-string problem)
                              (if (eq (car problem) 'file-already-exists)
                                  ": the next poll tries again"
                                ": this file system cannot give a file the second name \
Techo's move needs so that it never replaces a file, so it stays here; Techo tries again \
when you poll"))))
           (unless (eq (car problem) 'file-already-exists)
             (techo-sync--check-lock)
             (techo-store-put-record
              techo-sync--store id
              (plist-put after :unmoved (list :direction direction :from from :words words)))
             (cl-pushnew id techo-sync--moves-tried :test #'equal))
           (techo-sync--say-once (cons 'move id) 'user words))))
     nil)))

(defun techo-sync--moved (id intent)
  "Acknowledge INTENT, the move of node ID's file, in one commit; tell the person.
The record's file is the new name, and it says whether the text is in
its local trash (`:trash' (:from FROM)); the intent goes, and a refusal
kept (`:unmoved').  The trash file is never enrolled, so a save there
sends nothing to a trashed node: a move to it takes FROM out of
`:enrolled', and a move back puts the name in again, with the save
hook, as an enrolment does.  A file moved back that holds other bytes
than the Note last took (an edit made while the move was not
acknowledged) is not sent by itself: the person is told to save it."
  (let* ((trash (eq (plist-get intent :move) 'trash))
         (from (plist-get intent :from)) (to (plist-get intent :to))
         (record nil))
    (techo-sync--event
     (lambda ()
       (setq record (thread-first (techo-sync-record id)
                                  (plist-put :file to)
                                  (plist-put :trash (and trash (list :from from)))
                                  (plist-put :unmoved nil)
                                  (plist-put :intent nil)))
       (techo-store-put-record techo-sync--store id record)
       (let ((enrolled (techo-sync-field :enrolled)))
         (techo-store-set-field techo-sync--store :enrolled
                                (if trash (remove from enrolled)
                                  (cons to (remove to enrolled)))))))
    (unless trash (add-hook 'after-save-hook #'techo-sync--after-save))
    (setq techo-sync--moves-tried (delete id techo-sync--moves-tried))
    (techo-sync--say-once (cons 'move id) 'user
                          (techo-sync--moved-words record (and (not trash) from)))
    (when (and (not trash) (not (equal (techo-sync--bytes-hash to) (plist-get record :hash))))
      (techo-sync--log 'user "%s holds other bytes than Techo last took, changed while its \
move back was not acknowledged: save it to send them" (techo-sync--name record)))))

(defun techo-sync--recover-move (id record)
  "Decide the move intent of RECORD, node ID's, by what is at its two names.
The pure decision is `techo-sync-move-recovery''s, on presence and
identity, never on bytes.  Finished: the old name, the one file's
second, goes; acknowledged: the directory is synced, then the move is
acknowledged as it is (`techo-sync--moved').  A name that cannot be
removed, or a sync that fails, keeps the intent, its words on it.  No
buffer is judged: a move changes no bytes, and the buffers were judged
before it.  Retired: it never happened, and the move is owed again.
The directory, or both names, not there; or both names two different
files: the intent stays, its words on it (`techo-sync--intent-held'),
and nothing is deleted; a later poll decides it again.  The scope's
lock is checked first."
  (let* ((intent (plist-get record :intent))
         (from (plist-get intent :from)) (to (plist-get intent :to))
         (dir (file-name-directory to))
         (decision (techo-sync-move-recovery
                    (list :from (techo-sync--there-p from) :to (techo-sync--there-p to)
                          :same (techo-sync--same-file-p from to))))
         (old (file-name-nondirectory from)) (new (file-name-nondirectory to)))
    (techo-sync--check-lock)
    (pcase decision
      ((or 'finish 'acknowledge)
       (let ((held (or (and (eq decision 'finish)
                            (condition-case problem
                                (progn (delete-file from) nil)
                              (error (format "%s and %s are one file, and its old name \
could not be removed (%s): remove %s, then poll again"
                                             old new (error-message-string problem) old))))
                       (condition-case problem
                           (progn (funcall techo-note-sync-function (list dir)) nil)
                         (error (format "its directory's sync failed again (%s): the \
next poll tries again" (error-message-string problem)))))))
         (if held (techo-sync--intent-held id record held)
           (techo-sync--moved id intent))))
      ('retire
       (techo-store-put-record techo-sync--store id (plist-put record :intent nil))
       (techo-sync--log 'step "%s: its move to %s never happened; its intent is retired"
                        (techo-sync--name record) new))
      ('both
       (techo-sync--intent-held
        id record (format "%s and %s are both there, as two different files: Techo \
deletes neither; remove the one that is not the Note's, then poll again" old new)))
      (_
       (techo-sync--intent-held
        id record
        (if (file-directory-p dir)
            (format "neither %s nor %s is there: put the Note's file back under either \
name, then poll again, or forget the Note" old new)
          (format "their directory, %s, is not there (unmounted?): a later poll decides \
it once it is back" (abbreviate-file-name dir))))))))

(defun techo-sync--page-done ()
  "Keep the page's cursor, its items applied; ask again if not caught up.
An empty page keeps the stored cursor, which it gives back.  The
cursor and the seq commit together, once every item of the page is
applied, each in a commit of its own: a kill before leaves the page
to be read again, and an item applied already is then skipped, held,
and a Note behind already is kept so.  A poll kept during the page
asks again, its Notes to catch up first.  The feed works: what its
polls told once is forgotten (`techo-sync--say-once').  After a page
with items, a node newly under a folder in the server's trash, or out
of it again, is told once (`techo-sync--say-trashed-above', slice
M3b5)."
  (setq techo-sync--said (assq-delete-all 'feed techo-sync--said))
  (let* ((page (plist-get techo-sync--feed :page))
         (items (alist-get 'items page))
         (position (techo-sync-page-position page (techo-sync-field :cursor)
                                             (techo-sync-field :seq))))
    (unless (equal (car position) (techo-sync-field :cursor))
      (techo-store-set-field techo-sync--store :cursor (car position)))
    (unless (equal (cdr position) (techo-sync-field :seq))
      (techo-store-set-field techo-sync--store :seq (cdr position)))
    (setq techo-sync--feed
          (list :wanted (or (not (techo-sync-caught-up-p page))
                            (plist-get techo-sync--feed :again))
                :catch-up (plist-get techo-sync--feed :catch-up)
                :arrive (plist-get techo-sync--feed :arrive)))
    (techo-sync--log 'page "a page of %d items applied; %s" (length items)
                     (if (plist-get techo-sync--feed :wanted) "more to ask"
                       "caught up"))
    ;; Every change of a parent or a state on the server is an item, so
    ;; an empty page changes no folder (slice M3b5).
    (when (> (length items) 0) (techo-sync--say-trashed-above))))

;;;; The missing list and restore (slice M2d2)

(defun techo-sync--trash-claimer (truename)
  "Return the record of the Note whose local trash TRUENAME is, or nil.
Its text is there (`:trash', TRUENAME its `:file').  Such a file is
never enrolled: a save there would send to a trashed node.  A file of
the person's at a name a trash would only take is enrolled as any
file: a later trash of that Note takes the name with its ID
\(`techo-sync-trash-name').  The store is opened first."
  (let ((store (techo-sync--open)))
    (cl-loop for id in (techo-store-ids store)
             for record = (techo-sync-record id)
             when (and (plist-get record :trash) (equal (plist-get record :file) truename))
             return record)))

(defun techo-sync--dir-words (dir where)
  "Return why a Note's directory cannot be looked in, in words; or nil.
DIR is how it is, as `techo-sync--dir-status' tells it: `there', or
`absent', `empty', `remote' or `unreadable'; WHERE is the directory as
the person reads it.  An empty directory is what an unmounted mount
point shows: a restore there could put a version older than the
mounted file's under it, so only the prefix restores there, the person
saying they emptied it.  Pure."
  (pcase dir
    ('there nil)
    ('remote (format "its directory, %s, is remote, and Techo does not look there" where))
    ('unreadable (format "its directory, %s, cannot be read" where))
    ('empty (format "its directory, %s, is empty (unmounted?): mount it again; if you emptied \
it yourself, C-u M-x techo-restore-local-copy (C-u r in M-x techo-missing) restores it anyway"
                    where))
    (_ (format "its directory, %s, is not there (unmounted?): mount it again; if you deleted \
it, making it again lets a restore go" where))))

(defun techo-sync--heading-restore-words (record)
  "Return why RECORD's Task, a heading gone from its file, is not restored now.
Restoring a heading is a later build's (decision C5): its text is
put back by the person, with the ID the words name, or the Task is
forgotten from its file (`techo-sync--forget-gone', slice M3c4)."
  (format "a Task is not restored by this build: put its heading back in %s, its drawer \
holding :ID: %s, or forget it with M-x techo-sync-forget there, point in no Task"
          (file-name-nondirectory (plist-get record :file)) (plist-get record :id)))

(defun techo-sync--deleted-way-out (record)
  "Return the way out for RECORD's Note, its file deleted here and the Note held.
Put a file back under its name, or forget the Note from a buffer on
that name.  Pure."
  (format "put the Note's file back under its name, or forget the Note: visit %s, then \
M-x techo-sync-forget" (techo-sync--name record)))

(defun techo-sync-missing-kind (record facts)
  "Return (KIND . WORDS) for RECORD's Note in the missing list, or nil.
FACTS is what the disk shows of RECORD's file now, a plist: `:dir' and
`:where', its directory (`techo-sync--dir-words'); `:there', non-nil
when anything is at the file's name, a dangling link too; `:move',
what the Note is told of its local trash now (`techo-sync--move-words',
slice M2d1), or nil; `:held', non-nil when a move to or from its local
trash is owed and waits; `:trashed-with', the name of the nearest
folder above it in the server's trash, as the records hold them
\(`techo-sync-trashed-above', slice M3b5), or nil.  KIND is the first
of these that fits:

  `unavailable' its directory is not there, is remote or cannot be
                read: nothing more of the file can be told;
  `held'        a move to or from its local trash waits: its words;
  `purged'      purged on the server (`:purged');
  `trashed'     in the server's trash itself (`techo-sync--trashed-row-p');
  `gone'        the server does not hold it (`:gone'), a read's 404;
  `deleted'     nothing at its file's name, its directory there and not
                empty: deleted, renamed or moved, which cannot be told
                apart; the server keeps it, and a restore brings it back
                \(`techo-restore-local-copy'), unless its record holds
                it (`techo-sync--restore-hold'), which is said;
  `folder-trashed' a folder above it is in the server's trash: it is
                not trashed itself, stays active and syncs (the guide,
                \"Trashing a folder does not trash what is in it\";
                body-contract.md D4).  A Note in the trash itself has
                its own row only.

A Task made on another device that is arriving, its heading not
appended yet, is none of them (`techo-sync--arriving-p', slice M3c8c).
For held, purged and trashed the words are those M2d1's words give
the Note (`techo-sync--move-words'), so the list and
`techo-sync-behind' say the same; but a file held where it is by the
Note itself and then deleted is said gone from disk too, and whether
the record still keeps the text it last saved.  Nil for a Note that
fits none: its file is where it was.  Pure."
  (let* ((file (abbreviate-file-name (plist-get record :file)))
         (there (plist-get facts :there))
         (away (techo-sync--dir-words (plist-get facts :dir) (plist-get facts :where)))
         ;; Held where it is by the Note itself, then deleted here.
         (lost (and (not there) (not (plist-get record :trash))))
         (lost-words (if (plist-get record :save)
                         "and its file is gone from disk too: the text it last saved is kept \
only in Techo's record of it"
                       "and its file is gone from disk too: nothing of it is kept here"))
         (hold (techo-sync--restore-hold record)))
    (cond ;; A Task made elsewhere, arriving: its heading is not appended yet
          ;; (slice M3c8c).
          ((techo-sync--arriving-p record) nil)
          (away (cons 'unavailable away))
          ((plist-get facts :held) (cons 'held (plist-get facts :move)))
          ((plist-get record :purged)
           (cons 'purged (cond (lost (format "purged on the server, %s" lost-words))
                               ((plist-get facts :move))
                               (t (format "purged on the server; its text is kept in %s" file)))))
          ((techo-sync--trashed-row-p record)
           (cons 'trashed (cond (lost (format "in the server's trash, %s" lost-words))
                                ((plist-get facts :move))
                                (t (format "in the server's trash; its text is in %s" file)))))
          ((plist-get record :gone)
           (cons 'gone (if there
                           (format "the server does not hold it (%s); its text is kept in %s"
                                   (plist-get record :gone) file)
                         (format "the server does not hold it (%s), %s"
                                 (plist-get record :gone) lost-words))))
          ((not there)
           (cons 'deleted (if hold
                              (format "missing here (deleted, renamed or moved), and it cannot \
be restored now: %s" hold)
                            "missing here (deleted, renamed or moved); the server keeps it")))
          ((plist-get facts :trashed-with)
           (cons 'folder-trashed (techo-sync--trashed-with-words
                                  (plist-get facts :trashed-with)))))))

(defun techo-sync-missing-entries (records facts)
  "Return the missing list's entries for RECORDS, by FACTS about their files.
FACTS is an alist of (ID . PLIST), what the disk shows of each record's
file now (`techo-sync-missing-kind').  Each entry is (ID NAME FILE KIND
WORDS): NAME the Note's name (`techo-sync--name'), FILE the record's
file, which for a Note in its local trash is the trash file, KIND and
WORDS `techo-sync-missing-kind''s.  A Note whose file is where it was
is not listed, unless a folder above it is in the server's trash: the
nearest such, among RECORDS (`techo-sync-trashed-above', slice M3b5),
is its fact `:trashed-with'.  Missing is worked out from the disk and
the records each time, never stored (slice M2d2).  Pure."
  (let ((record-of (techo-sync--records-index records)))
    (delq nil
          (mapcar (lambda (record)
                    (let* ((id (plist-get record :id))
                           (folder (techo-sync-trashed-above record record-of))
                           (kind (techo-sync-missing-kind
                                  record
                                  (append (alist-get id facts nil nil #'equal)
                                          (and folder
                                               (list :trashed-with
                                                     (techo-sync--folder-name folder)))))))
                      (and kind (list id (techo-sync--name record) (plist-get record :file)
                                      (car kind) (cdr kind)))))
                  records))))

;;;; A folder in the server's trash above a node (slice M3b5)

(defun techo-sync--trashed-row-p (record)
  "Return non-nil when RECORD's Note is in the server's trash itself.
Its text in its local trash (`:trash'), or its base trashed, and the
feed has not shown it out of the trash since (`:untrashed', slice
M3a4): the missing list's own `trashed' row (`techo-sync-missing-kind').
Pure."
  (and (or (plist-get record :trash)
           (equal (plist-get (plist-get record :base) :state) "trashed"))
       ;; Shown out of the trash since, its edit held (slice M3a4).
       (not (plist-get record :untrashed))))

(defun techo-sync--folder-in-trash-p (record)
  "Return non-nil when RECORD's node, a folder, is in the server's trash.
As the feed showed it: its base trashed, and not shown out of the trash
since (`:untrashed', slice M3a4).  Where its file is does not count: a
file not yet moved back from its local trash is on the server again.
The one judgement of a folder in the trash: the walk's, and through
`techo-sync--node-view' the pre-check's, a waiting child's and the
words of a refusal (slice M3b5).  Pure."
  (and (equal (plist-get (plist-get record :base) :state) "trashed")
       (not (plist-get record :untrashed))))

(defun techo-sync--records-index (records)
  "Return a function of a node ID giving its record among RECORDS, or nil.  Pure."
  (let ((index (make-hash-table :test #'equal)))
    (dolist (record records) (puthash (plist-get record :id) record index))
    (lambda (id) (gethash id index))))

(defun techo-sync-trashed-above (record record-of)
  "Return the nearest folder above RECORD's node in the server's trash, or nil.
Its record; in the trash as the feed showed it
\(`techo-sync--folder-in-trash-p').  The guide, \"Trashing a folder
does not trash what is in it\": follow `parent' upward.  The node's
parent on the server, its base's, then that folder's base's, and so
on, each folder's record read by RECORD-OF, a function of a node ID
that gives the record held here, or nil: only the folders this client
holds records for are known (the owner's decision O3), and nothing is
read from the server.  The walk ends at the top level, at a folder not
held here, purged or gone, and at one met before: each node is looked
at once, so a loop among the records ends.  RECORD with no base, a
create not answered, is in no folder on the server yet: nil.  Pure,
given RECORD-OF."
  (let ((seen (list (plist-get record :id)))
        (above (plist-get (plist-get record :base) :parent))
        (found nil))
    (while (and above (not found) (not (member above seen)))
      (push above seen)
      (let ((folder (funcall record-of above)))
        (cond ((or (null folder) (plist-get folder :purged) (plist-get folder :gone))
               (setq above nil))
              ((techo-sync--folder-in-trash-p folder) (setq found folder))
              (t (setq above (plist-get (plist-get folder :base) :parent))))))
    found))

(defun techo-sync--trashed-with-words (folder)
  "Return why a node is listed under FOLDER, a name, in the server's trash.
It is not trashed itself, and still syncs (slice M3b5).  Pure."
  (format "in the trash with %s, a folder above it: it is not trashed itself and still syncs \
here, and untrashing %s brings it back" folder folder))

(defun techo-sync-trashed-above-pairs (records)
  "Return ((ID . FOLDER) ...), each of RECORDS's nodes under a folder in the trash.
FOLDER is the ID of the nearest folder above it in the server's trash,
among RECORDS alone (`techo-sync-trashed-above').  A node in the
trash itself (`techo-sync--trashed-row-p'), or purged or gone, is not
one: its own words say where it is.  In RECORDS's order.  Pure."
  (let ((record-of (techo-sync--records-index records)))
    (cl-loop for record in records
             for folder = (and (not (techo-sync--trashed-row-p record))
                               (not (plist-get record :purged)) (not (plist-get record :gone))
                               (techo-sync-trashed-above record record-of))
             when folder collect (cons (plist-get record :id) (plist-get folder :id)))))

(defun techo-sync-trashed-above-news (said now records)
  "Return the lines to tell of nodes under a folder in the server's trash.
SAID is what was told last, NOW what holds now, each ((ID . FOLDER)
...) as `techo-sync-trashed-above-pairs' gives it over RECORDS.  Each
node NOW names with a folder SAID does not name it with is in the
trash with that folder.  Each SAID names and NOW does not, its record
and its folder's still among RECORDS, neither in the trash, is out of
it: the folder was untrashed.  One that left otherwise, moved out,
trashed itself or forgotten, or its folder forgotten, is not told:
its own words say so, or nothing is known.  Pure."
  (let ((record-of (techo-sync--records-index records)))
    (append
     (cl-loop for (id . folder) in now
              unless (member (cons id folder) said)
              collect (format "%s is %s" (techo-sync--name (funcall record-of id))
                              (techo-sync--trashed-with-words
                               (techo-sync--folder-name (funcall record-of folder)))))
     (cl-loop for (id . folder) in said
              for node = (funcall record-of id)
              for held = (funcall record-of folder)
              when (and node held (not (assoc id now))
                        (not (techo-sync--trashed-row-p node))
                        (not (techo-sync--folder-in-trash-p held)))
              collect (let ((name (techo-sync--folder-name held)))
                        (format "%s is out of the trash with %s: %s is on the server again"
                                (techo-sync--name node) name name))))))

(defun techo-sync--say-trashed-above ()
  "Tell the person once of each node newly under a folder in the server's trash.
And once of each out of it again (`techo-sync-trashed-above-news').
Worked out from the records as they are now, after each page of the
feed that has items, never read from the server (slice M3b5): every
change of a node's parent or state on the server is an item, ours
too.  What was told is the field `:trashed-above', kept across
sessions, so a restart tells nothing again; it is written only when it
changes, to what holds now (`techo-sync-trashed-above-pairs'): a node
leaves it once no folder held here above it is in the trash, its
folder untrashed or forgotten, or it moved out, trashed itself or
forgotten.  Nothing is sent.  In the event open, the page's last: an
error in working it out is logged and writes nothing, so it never
keeps the page's cursor back."
  (let* ((said (techo-store-field techo-sync--store :trashed-above))
         (worked (condition-case problem
                     (let* ((records (mapcar (lambda (id) (techo-store-record techo-sync--store id))
                                             (techo-store-ids techo-sync--store)))
                            (now (techo-sync-trashed-above-pairs records)))
                       (cons now (techo-sync-trashed-above-news said now records)))
                   (error (techo-sync--log 'step "the folders in the server's trash were not \
judged: %s" (error-message-string problem))
                          nil))))
    (when worked
      (dolist (words (cdr worked))
        (techo-sync--log 'user "%s" words))
      (unless (equal (car worked) said)
        (techo-store-set-field techo-sync--store :trashed-above (car worked))))))

(defun techo-sync--dir-status (dir)
  "Return how DIR is: `there', `absent', `empty', `remote' or `unreadable'.
Only what can be known cheaply: a remote directory is never looked in;
otherwise whether DIR is a directory, can be searched and can be read,
and holds anything at all, as an unmounted mount point does not."
  (let ((non-essential t))
    (cond ((file-remote-p dir) 'remote)
          ((not (file-directory-p dir)) 'absent)
          ((not (and (file-accessible-directory-p dir) (file-readable-p dir))) 'unreadable)
          ((null (directory-files dir nil directory-files-no-dot-files-regexp t 1)) 'empty)
          (t 'there))))

(defun techo-sync--missing-facts (record)
  "Return the disk's facts of RECORD's file now, for `techo-sync-missing-kind'.
Its directory first (`techo-sync--dir-status'); only one that is there
is looked in: whether anything is at the file's name, the words of its
local trash (`techo-sync--move-words'), and whether a move owed waits
\(`techo-sync-move-problem', `techo-sync--unmoved-words')."
  (let* ((non-essential t)
         (file (plist-get record :file))
         (dir (file-name-directory file))
         (status (techo-sync--dir-status dir)))
    (append (list :dir status :where (abbreviate-file-name dir))
            (and (eq status 'there)
                 (let ((direction (techo-sync-move-owed record)))
                   ;; A Task is there while its file holds its heading (M3c4).
                   (list :there (if (techo-sync--heading-p record)
                                    (techo-sync--holds-id-p file (plist-get record :id))
                                  (techo-sync--there-p file))
                         :move (techo-sync--move-words record)
                         :held (and direction
                                    (or (techo-sync-move-problem
                                         (techo-sync--move-facts record direction))
                                        (techo-sync--unmoved-words record direction))
                                    t)))))))

(defun techo-sync--missing-now ()
  "Return the missing list's entries now, the store open first.
Each record's file is judged on the disk as it is now
\(`techo-sync--missing-facts', `techo-sync-missing-entries'), and the
folders above its node on the records as they are now.  Nothing is
sent and nothing is stored."
  (let ((records (mapcar #'techo-sync-record (techo-store-ids (techo-sync--open)))))
    (techo-sync-missing-entries
     records (mapcar (lambda (record) (cons (plist-get record :id)
                                            (techo-sync--missing-facts record)))
                     records))))

(defconst techo-missing-buffer "*Techo missing*"
  "The name of the missing list's buffer (`techo-missing').")

(defvar-keymap techo-missing-mode-map
  :doc "Keys of the missing list (`techo-missing')."
  :parent tabulated-list-mode-map
  "RET" #'techo-missing-visit
  "r" #'techo-missing-restore
  "g" #'revert-buffer)

(define-derived-mode techo-missing-mode tabulated-list-mode "Techo missing"
  "The Notes missing here or away on the server, and why.
Those Techo syncs whose file is missing here, those the server
trashed, purged or no longer holds, and those under a folder in the
server's trash.
\\<techo-missing-mode-map>\\[techo-missing-visit] visits the file an entry names;
\\[techo-missing-restore] restores a file deleted here, and with a prefix one in a
directory found empty; \\[revert-buffer] lists them again."
  (setq tabulated-list-format
        [("Note" 24 t) ("File" 40 t)
         ("Why: missing here, or trashed, purged or gone on the server" 0 nil)]
        tabulated-list-padding 1)
  (add-hook 'tabulated-list-revert-hook #'techo-missing--refresh nil t)
  (tabulated-list-init-header))

(defun techo-missing--show (entries)
  "Show ENTRIES, the missing list's, in the current buffer; say so when none.
One row each: the Note's name, its file and why it is listed.  A remote
name is shown as it is, never looked up."
  (setq tabulated-list-entries
        (let ((non-essential t))
          (mapcar (lambda (entry)
                    (list entry (vector (nth 1 entry) (abbreviate-file-name (nth 2 entry))
                                        (nth 4 entry))))
                  entries)))
  (unless entries (techo-sync--log 'user "no Note Techo syncs is missing here")))

(defun techo-missing--refresh ()
  "Work the missing list out again, for its buffer's `revert-buffer'.
When no store opens the person is told why, and the rows stay."
  (techo-sync--command (lambda () (techo-missing--show (techo-sync--missing-now)))))

(defun techo-missing--refresh-open ()
  "Work an open missing list out again: a restore just finished."
  (let ((buffer (get-buffer techo-missing-buffer)))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (when (derived-mode-p 'techo-missing-mode)
          (techo-missing--show (techo-sync--missing-now))
          (tabulated-list-print t))))))

;;;###autoload
(defun techo-missing (&optional show)
  "List the Notes Techo syncs whose file is missing here, or which are away.
Return the list.  Listed: a Note whose file is not at its name, or
whose directory is not there, is empty or cannot be looked in; a
Note the server trashed, purged or no longer holds, its text in its
local trash or where it was, or its move to or from there waiting;
and a Note under a folder in the server's trash, which is not trashed
itself and still syncs, among the folders synced here (slice M3b5).
Worked out from the disk and the records now, never stored, and
nothing is sent: a folder trashed or untrashed on the server since
the last poll is not known till the next.  The list's entries, each
\(ID NAME FILE KIND WORDS), are `techo-sync-missing-entries''s; KIND is
`deleted', `unavailable', `trashed', `purged', `gone', `held' or
`folder-trashed' (`techo-sync-missing-kind').
They go to the buffer `techo-missing-buffer', a tabulated list
\(`techo-missing-mode'): \\<techo-missing-mode-map>\\[techo-missing-visit]
visits an entry's file, \\[techo-missing-restore] restores a deleted one,
\\[revert-buffer] lists them again.  An empty list is said.  SHOW,
non-nil when called interactively: the buffer is shown.  When no store
opens, return why (`techo-sync--command')."
  (interactive (list t))
  (techo-sync--command
   (lambda ()
     (let ((entries (techo-sync--missing-now)))
       (with-current-buffer (get-buffer-create techo-missing-buffer)
         (techo-missing-mode)
         (techo-missing--show entries)
         (tabulated-list-print))
       (when show (pop-to-buffer techo-missing-buffer))
       entries))))

(defun techo-missing--entry ()
  "Return the missing list's entry at point, or signal a `user-error'."
  (or (tabulated-list-get-id) (user-error "Techo: no Note on this line")))

(defun techo-missing-visit ()
  "Visit the file the missing list's entry at point names, when it is there.
A Note in its local trash, the trash file.  A Note deleted here has no
file to visit, nor has one whose directory cannot be looked in: the
person is told so."
  (interactive)
  (let* ((entry (techo-missing--entry))
         (name (nth 1 entry)) (file (nth 2 entry)) (kind (nth 3 entry)))
    (cond ((eq kind 'unavailable)
           (techo-sync--log 'user "%s: %s, so there is no file to visit" name (nth 4 entry)))
          ((techo-sync--there-p file) (find-file file))
          ((eq kind 'deleted)
           (techo-sync--log 'user "%s is missing here, so there is no file to visit: r \
restores the server's version" name))
          (t (techo-sync--log 'user "%s: %s is not there, so there is no file to visit"
                              name (abbreviate-file-name file))))))

(defun techo-missing-restore (&optional anyway)
  "Restore the file of the missing list's entry at point, when it is missing here.
By `techo-restore-local-copy', which judges it: a deleted one, or one
whose directory cannot be looked in, which it refuses with its words.
ANYWAY, the prefix: restore into a directory found empty, the person
saying they emptied it.  Any other entry is refused, its words said."
  (interactive "P")
  (let ((entry (techo-missing--entry)))
    (if (memq (nth 3 entry) '(deleted unavailable))
        (techo-restore-local-copy (nth 2 entry) anyway)
      (techo-sync--log 'user "%s cannot be restored from here: %s; only a file deleted here \
is restored" (nth 1 entry) (nth 4 entry)))))

(defun techo-sync--restore-hold (record)
  "Return in words the hold on RECORD that a restore may not go over; or nil.
The owner's list (2026-12-17): a stop, its ID in two files, a review,
a write into its file not acknowledged, a create not settled, a request
out, a save held for a limit (slice M3a1), an edit not sent, a request
given up, any other request not settled.  A restore writes the
server's version and agrees it, so each would be lost or crossed.
What ends by itself says when the restore can go: a write's recovery,
a create once taken, a request once answered, an edit not sent once
it is.  What does not, a merge that waits for the file or a save the
server refused among them, gives the way out that works with no file
\(`techo-sync--deleted-way-out'), and so does a save held for a limit,
which never goes by itself.  A promotion out of it open is one too
\(slice M3c8b's review): its recovery decides the file, and an abandon
drops it.  Pure."
  (let ((out (techo-sync--deleted-way-out record)))
    (cond ((techo-sync--heading-p record) (techo-sync--heading-restore-words record))
          ((plist-get record :promotion)
           (format "a TODO is being promoted out of it; let a poll or M-x techo-sync-resume \
finish it, or M-x techo-promote-abandon drop it, first"))
          ((plist-get record :stopped)
           (format "it is stopped (%s); %s" (plist-get record :stopped) out))
          ((plist-get record :conflict)
           (format "its ID is in two files, the other %s; %s"
                   (file-name-nondirectory (plist-get record :conflict)) out))
          ((plist-get record :review)
           (format "it is in review, and resolving it needs its file; %s" out))
          ((plist-get record :intent) (techo-sync--intent-words record))
          ((not (and (eq (plist-get record :machine) 'upload) (plist-get record :base)))
           "the server has not taken it yet; once it has, it can be restored")
          ((or (plist-get record :owed) (plist-get record :in-flight))
           "a request of it is out: restore it once it is answered")
          ;; Sent, and met a newer version: no edit is unsent (M2b3).
          ((eq (plist-get record :state) 'merging)
           (format "its edit met a newer version on the server, and their merge waits for its \
file; %s" out))
          ((eq (plist-get record :state) 'refused)
           (format "the server refused its last edit, which a restore would replace; %s" out))
          ;; Held for a limit, it never goes by itself (slice M3a1).
          ((techo-sync-precheck-hold record)
           (format "it holds a save not sent, as %s, and a restore would replace it; %s"
                   (techo-sync--limit-words (techo-sync-precheck-hold record)) out))
          ((techo-sync-pending-p record)
           "it holds an edit not sent yet, which goes to the server first: restore it once that \
is answered")
          ((plist-get record :given-up)
           (format "a request of it was given up, and is not settled yet; %s" out))
          ((techo-sync-local-edit-p record)
           (format "a request of it is not settled (`%s'); %s" (plist-get record :state) out)))))

(defun techo-sync-restore-problem (facts)
  "Return why the restore of FACTS may not go, in words for the person; or nil.
FACTS is a plist: `:name', the name the person gave; `:record', the
record of its Note, or nil; `:dir', `:where' and `:there', as for
`techo-sync-missing-kind', of the Note's file; `:anyway', non-nil when
the person said to restore into a directory found empty; `:writable',
non-nil when its directory is; `:buffers', a (NAME . HOLDS) for each
live buffer that visits it, under any name, HOLDS non-nil when it holds
the Note; `:signed-in', non-nil while the session's key is held.  The
first of: no Note Techo syncs by that name; its directory not there,
remote, unreadable, or empty but with `:anyway'; anything at the name,
which is never replaced; a buffer on it: one holding the Note brings
the file back when saved, any other would make a file not the Note's,
so it is to be killed; a read-only directory; the Note purged, gone, or
in the server's trash, so there is nothing on the server to restore or
the trash brings it back; its content not Org, as its base says; what
its record holds (`techo-sync--restore-hold'); signed out.  Pure."
  (let* ((name (plist-get facts :name)) (record (plist-get facts :record))
         (away (and (not (and (plist-get facts :anyway) (eq (plist-get facts :dir) 'empty)))
                    (techo-sync--dir-words (plist-get facts :dir) (plist-get facts :where))))
         (buffer (car (plist-get facts :buffers)))
         (type (plist-get (plist-get record :base) :content-type))
         (hold (and record (techo-sync--restore-hold record))))
    (cond ((null record) (format "%s is not a Note Techo syncs: there is nothing to restore" name))
          ;; A Task, a heading of a Task file (A10, decision C5).
          ((techo-sync--heading-p record)
           (format "%s: %s" name (techo-sync--heading-restore-words record)))
          (away (format "%s cannot be restored: %s" name away))
          ((plist-get facts :there) (format "%s is there on disk: there is nothing to restore" name))
          ((and buffer (cdr buffer))
           (format "%s is open in buffer %s: save it, which brings the file back, or kill it, \
then restore it" name (car buffer)))
          (buffer
           (format "%s is open in buffer %s, which does not hold the Note: kill it, then \
restore it" name (car buffer)))
          ((null (plist-get facts :writable))
           (format "%s cannot be restored: its directory, %s, is read-only: make it writable, \
then restore it" name (plist-get facts :where)))
          ((plist-get record :purged)
           (format "%s was purged on the server: there is no version of it there to restore" name))
          ((plist-get record :gone)
           (format "the server does not hold %s (%s): there is no version of it there to restore"
                   name (plist-get record :gone)))
          ((plist-get record :trash)
           (format "%s is in the server's trash, its text in %s: it comes back by itself if \
untrashed there" name (abbreviate-file-name (plist-get record :file))))
          ((equal (plist-get (plist-get record :base) :state) "trashed")
           (format "%s is in the server's trash: untrash it there, then restore it" name))
          ((and type (not (equal type "text/org")))
           (format "%s cannot be restored: its content is %s, which Techo does not write into \
an Org file" name type))
          (hold (format "%s cannot be restored now: %s" name hold))
          ((not (plist-get facts :signed-in))
           (format "%s cannot be restored while signed out: log in first (M-x \
techo-sync-login)" name)))))

(defun techo-sync-restore-node-problem (name base node)
  "Return why NODE, read to restore NAME's Note at rest on BASE, is not written.
In words for the person, or nil.  No node; content not Org, which no
Note file holds; in the server's trash; or in a state Techo does not
know, which Techo does not take (`techo-sync-state-takeable-p').  An
archived node is restored as any other (slice M3a4), and so is a node
moved under another parent, its file naming that parent (slice
M3b3b): a restore goes only at rest, with no parent change of the
Note's own pending.  Pure."
  (cond ((null node) (format "%s was not restored: its read showed no node" name))
        ((let ((type (plist-get node :content-type))) (and type (not (equal type "text/org"))))
         (format "%s was not restored: its content is %s, which Techo does not write into an \
Org file" name (plist-get node :content-type)))
        ((equal (plist-get node :state) "trashed")
         (format "%s was not restored: it is in the server's trash; untrash it there, then \
restore it" name))
        ((not (techo-sync-state-takeable-p base node))
         (format "%s was not restored: %s" name (techo-sync--untakeable-words node nil)))))

(defun techo-sync-restore-text (id node &optional parent-title)
  "Return the text of a restored file for node ID, from NODE.
NODE is the server's version.  The text is (:text TEXT), or a refusal
\(`techo-note-inject').  A drawer as enrolment makes one
\(`techo-note-enrol-text'), of NODE's kind (slice M3b2), with NODE's
title, tags, TECHO_AT, parent and body written into it, the parent's
line `[[id:X][PARENT-TITLE]]', or `[[id:X]]' with no PARENT-TITLE
\(slice M3b3).  No tags: no tags line, as enrolment writes none.  What
only the deleted file held, never sent, is not in it: comment lines
above its drawer, properties the contract does not own, the spelling
of its lines.  Pure."
  (let ((value (techo-sync--node-value node)))
    (when (equal (plist-get value :tags) [])
      (setq value (plist-put value :tags :keep)))
    ;; A new file, its one node a file node's.
    (techo-sync--node-inject nil (techo-sync--new-file-text id (plist-get node :kind)) value
                             parent-title)))

(defun techo-sync--unwritable-words (refusal)
  "Return why a version cannot go into a file, by REFUSAL, `techo-note-inject''s.
Plain words, with no rule's name.  Pure."
  (let ((rule (plist-get refusal :refused)) (detail (plist-get refusal :detail)))
    (cond ((and (eq rule 'unrepresentable) (eq detail :title))
           "its title holds a line break, which an Org file cannot hold")
          ((and (eq rule 'unrepresentable) (eq detail :nul))
           "it holds the character U+0000, which an Org file cannot hold")
          ((eq rule 'body-has-title)
           "its body holds a title line, which Techo cannot write into an Org file as body")
          ((eq rule 'body-local-syntax)
           "its body holds a clock, a logbook, a logged note or a clocktable, which Techo \
cannot write into an Org file as body")
          (t "an Org file cannot hold it as the server keeps it"))))

(defun techo-sync--local-in-the-way-p (record refusal text)
  "Return non-nil when REFUSAL may be local text in the way of RECORD's node.
REFUSAL is `techo-note-inject''s writing into TEXT, a file's: an
`unrepresentable' one, the node holding local-only text
\(`techo-note-local-text-p'), which may be what the written text read
back otherwise beside (M3c1's review).  A file node's text is the
whole of TEXT; a Task's, its own subtree
\(`techo-sync--node-local-text-p', slice M3c5): local text in a
sibling is in no Task's way but its own."
  (and (eq (plist-get refusal :refused) 'unrepresentable) text
       (techo-sync--node-local-text-p record text)))

(defun techo-sync--keyword-refusal-p (refusal)
  "Return non-nil when REFUSAL is for a status with no keyword in the file.
`techo-note-heading-inject''s `no-todo-keyword', `no-done-keyword' or
`no-wontdo-keyword' (decision C7): the person can add one, so a poll
reads the Task again, and the words name the fix.  Pure."
  (and (memq (plist-get refusal :refused) '(no-todo-keyword no-done-keyword no-wontdo-keyword))
       t))

(defun techo-sync--fixed-here-p (refusal &optional local)
  "Return non-nil when REFUSAL, `techo-note-inject''s, an edit here can end.
The file's local text stands in the way (slice M3c1): a run whose
heading or line the text written renames or removes
\(`local-anchor-lost'); runs an edit too long to follow cannot keep in
place (`unrepresentable' `:too-large'); or, LOCAL non-nil, the file holding
local text, a text that would read back otherwise beside it
\(`unrepresentable'), as a line joining a logged note (M3c1's review).
A title with a line break or a U+0000 is refused for the value alone,
whatever the file holds.  Moved or taken out and saved, the same text
can be written.  Pure."
  (let ((rule (plist-get refusal :refused)) (detail (plist-get refusal :detail)))
    (or (eq rule 'local-anchor-lost)
        (and (eq rule 'unrepresentable)
             (or (eq detail :too-large)
                 (and local (not (memq detail '(:title :nul)))))))))

(defun techo-sync--in-the-way-words (refusal subject)
  "Return why local text is in the way of SUBJECT, by REFUSAL, in plain words.
SUBJECT names the text that would be written: \"this version\", \"the
merge\", \"the undo\".  REFUSAL is one `techo-sync--fixed-here-p'
takes.  No rule's name.  Pure."
  (cond ((eq (plist-get refusal :refused) 'local-anchor-lost)
         (format "a clock, a logbook, a logged note or a clocktable in the file is under a \
heading or after a line that %s renames or removes, and Techo does not move them" subject))
        ((eq (plist-get refusal :detail) :too-large)
         (format "%s changes more of the file than Techo can follow to keep its clocks, \
logbooks, logged notes and clocktables in place" subject))
        (t (format "%s would not read back as itself beside a clock, a logbook, a logged note \
or a clocktable in the file, which may be in its way" subject))))

(defun techo-sync--in-the-way-fix (refusal then &optional undo)
  "Return what the person can do about local text in the way, by REFUSAL.
Move it under a heading both versions have, or out of the file, and
save; THEN says what follows.  Runs an edit too long to follow cannot
keep in place go out of it.  A logged note moved off its heading's log
position is body text, and sent, which the words say; UNDO non-nil,
the merge can then no longer be undone either.  Pure."
  (if (eq (plist-get refusal :detail) :too-large)
      (format "move them out of the file and save, then %s" then)
    (format "move it under a heading both versions have, or out of the file, and save, then \
%s; a logged note moved off its heading's log position becomes body text, which is sent%s"
            then (if undo ", and the merge can no longer be undone" ""))))

(defun techo-sync--cannot-write-words (name refusal &optional local node)
  "Return why the server's version is not written into NAME, by REFUSAL.
REFUSAL is `techo-note-inject''s; LOCAL non-nil when the file holds
local-only text (`techo-note-local-text-p').  Local-only syntax in
the server's body, and local text in the file in the way
\(`techo-sync--fixed-here-p'), say why in plain words and what the
person can do (slice M3c1); so does a Task's status no keyword of its
file shows, NODE the server's version (`techo-sync--keyword-words',
slice M3c5); any other refusal names its rule and detail.  Pure."
  (let ((rule (plist-get refusal :refused)))
    (cond ((techo-sync--keyword-refusal-p refusal)
           (format "the server's version cannot be written into %s: %s" name
                   (techo-sync--keyword-words refusal node)))
          ((eq rule 'body-local-syntax)
           (format "the server's version cannot be written into %s: %s; take it out on the \
device that wrote it, and the next version is written" name (techo-sync--unwritable-words refusal)))
          ((techo-sync--fixed-here-p refusal local)
           (format "the server's version cannot be written into %s: %s; %s" name
                   (techo-sync--in-the-way-words refusal "this version")
                   (techo-sync--in-the-way-fix refusal "poll again")))
          (t (format "the server's version cannot be written into %s: %s %s" name
                     rule (or (plist-get refusal :detail) ""))))))

(defun techo-sync--keyword-words (refusal node &optional then)
  "Return why NODE's status has no keyword to show it, by REFUSAL, and the fix.
REFUSAL is `techo-sync--keyword-refusal-p''s; NODE the server's
version.  A WONTDO Task needs a new done keyword, one of
`techo-wontdo-keywords', such as CANCELLED, after the bar in its
file's #+TODO: line (decision C7); a DONE one a new done keyword not
among them; a TODO one a keyword before the bar.  Never one of the
file's done keywords added to `techo-wontdo-keywords': its other Tasks
would then read WONTDO (slice M3c5's review).  Once the file is saved
with it, its Tasks are read again, and the next poll reads this one
again; THEN, when given, says what follows instead.  Pure."
  (let ((status (or (alist-get 'status (plist-get node :props)) "TODO")))
    (format "it is %s on the server, and its file has no keyword to show that%s; save the \
file with it, which reads its Tasks again, and %s"
            status
            (pcase (plist-get refusal :refused)
              ('no-wontdo-keyword
               (if techo-wontdo-keywords
                   (format ": add %s, one of techo-wontdo-keywords, as a new done keyword after \
the bar in its #+TODO: line" (car techo-wontdo-keywords))
                 ": add a word such as CANCELLED to techo-wontdo-keywords, and as a new done \
keyword after the bar in its #+TODO: line"))
              ('no-done-keyword
               ": add a new done keyword, one not among techo-wontdo-keywords such as DONE, \
after the bar in its #+TODO: line")
              (_ ": add a keyword before the bar in its #+TODO: line"))
            (or then "the next poll writes it"))))

(defun techo-sync--restored-words (name revision)
  "Return what the person is told once NAME is restored from REVISION."
  (format "%s is restored from the server's revision %s; what was never on the server, \
such as comment lines above its drawer and properties Techo does not sync, is not back"
          name revision))

(defun techo-sync--restore-facts (file record &optional anyway)
  "Return what `techo-sync-restore-problem' judges of a restore of FILE, now.
RECORD is its Note's (`techo-sync--record-of-note'), or nil.  The
Note's own file is judged, which may be FILE by another name; FILE
when there is none, or its text is in its local trash.  ANYWAY, the
person said to restore into a directory found empty, which is looked
in then.  A remote directory is never looked in."
  (let* ((non-essential t)
         (path (if (and record (not (plist-get record :trash))) (plist-get record :file) file))
         (dir (file-name-directory path))
         (status (techo-sync--dir-status dir))
         (looked (or (eq status 'there) (and anyway (eq status 'empty)))))
    (list :name (file-name-nondirectory file) :record record :anyway anyway
          :dir status :where (abbreviate-file-name dir)
          :there (and looked (techo-sync--there-p path))
          :writable (and looked (file-writable-p dir))
          :buffers (and looked (mapcar (lambda (buffer)
                                         (cons (buffer-name buffer)
                                               (techo-sync--holds-note-p
                                                buffer (plist-get record :id))))
                                       (techo-note-buffers path)))
          :signed-in (and (techo-sync--session-key) t))))

(defun techo-sync--holds-note-p (buffer id)
  "Return non-nil when the text of BUFFER projects to the Note ID.
A buffer left on a deleted file does; one opened on its name after,
empty or holding other text, does not, and its save would make a file
that is not the Note."
  (and id (with-current-buffer buffer
            (save-restriction
              (widen)
              ;; A file node's: a restore of a Task is refused first.
              (equal (plist-get (plist-get (techo-sync--node-project
                                            nil (buffer-substring-no-properties
                                                 (point-min) (point-max)))
                                           :value)
                                :id)
                     id)))))

(defun techo-sync--record-of-name (file)
  "Return the record of the Note whose file is FILE, its directory's truename used.
A link at FILE is not followed: a dangling one put where a Note's file
was is no other file's name (`techo-sync--record-of-file' would follow
it).  A remote name is taken as it is, never looked up.  Nil when none."
  (let* ((dir (file-name-directory (expand-file-name file)))
         (name (expand-file-name (file-name-nondirectory file)
                                 (if (file-remote-p dir) dir (file-truename dir)))))
    (cl-loop for id in (techo-store-ids techo-sync--store)
             for record = (techo-sync-record id)
             when (equal (plist-get record :file) name) return record)))

(defun techo-sync--read-deleted (&optional anyway)
  "Ask for the file to restore, offering the deleted files of the missing list.
ANYWAY, the prefix: those whose directory cannot be looked in too."
  (let ((files (condition-case nil
                   (mapcar (lambda (entry) (abbreviate-file-name (nth 2 entry)))
                           (seq-filter (lambda (entry)
                                         (memq (nth 3 entry)
                                               (if anyway '(deleted unavailable) '(deleted))))
                                       (techo-sync--missing-now)))
                 (techo-sync-not-open nil))))
    (completing-read "Restore the Note's file: " files nil nil nil nil (car files))))

;;;###autoload
(defun techo-restore-local-copy (file &optional anyway)
  "Bring back FILE, a Note's file deleted here, as the server has the Note now.
Only a file deleted here, its Note at rest: refused, nothing sent, and
the person told why (`techo-sync-restore-problem'), when anything is
at its name, its directory is not there, is empty or cannot be looked
in, a buffer visits it, its directory is read-only, the Note is purged,
gone or in the server's trash or not Org, or its record holds a stop,
two files, a review, a write not acknowledged, a request out or given
up, or an edit not sent.  An empty directory is what an unmounted
mount point shows: ANYWAY, the prefix, says the person emptied it, and
the restore goes there.  Else
one read of its node goes, `GET /v1/nodes/ID', labelled a restore, as
a command of the person's: during the client-wide wait the server is
tried now, with one probe, unless its `Retry-After' still runs, and
the read goes once the server answers.  Its answer is judged again,
with the disk and the record as they are then
\(`techo-sync--restore-answer'); a 200 with the node active writes the
server's version as a new file (`techo-sync-restore-text'), which never
replaces one that appeared meanwhile, and the Note rests on it, a
revision that waited taken.  A 404 marks it gone, as any read's.
Return non-nil when the read is asked.  When no store opens, return
why (`techo-sync--command')."
  (interactive (list (techo-sync--read-deleted current-prefix-arg) current-prefix-arg))
  (techo-sync--command
   (lambda ()
     (techo-sync--open)
     (techo-sync--restore (expand-file-name file) (and anyway t)))))

(defun techo-sync--restore (file &optional anyway)
  "Ask for the read to restore FILE (`techo-restore-local-copy'), or say why not.
ANYWAY: into a directory found empty too.  Judged on the record and
the disk as they are now.  A restore asked already is not asked twice.
The read waits in memory (`techo-sync--restoring') for the pump, which
sends it before any other work (`techo-sync--pump-work'); during the
client-wide wait the server is tried first (`techo-sync--ask-now').
The person is told where the file is written, and when the read waits
for the server, or for a sync of the restore mark that stalled, how
that goes on.  Return non-nil when the read is asked."
  (let* ((record (or (and (not (file-remote-p file)) (techo-sync--record-of-note file))
                     (techo-sync--record-of-name file)))
         (id (plist-get record :id))
         (problem (techo-sync-restore-problem (techo-sync--restore-facts file record anyway))))
    (cond (problem (techo-sync--log 'user "%s" problem) nil)
          ((assoc id techo-sync--restoring)
           (techo-sync--log 'user "%s is being restored already" (techo-sync--name record))
           nil)
          (t
           (setq techo-sync--restoring
                 (append techo-sync--restoring (list (cons id (list :anyway anyway)))))
           (techo-sync--ask-now)
           (let ((stalled (techo-sync-sync-stop)))
             (techo-sync--log 'user "%s: the server's version is read%s, then written to %s%s"
                              (techo-sync--name record)
                              ;; The client-wide wait still runs: the read waits for it.
                              (cond (stalled " once the sync of the restore mark goes on")
                                    ((techo-sync-down) " once the server answers")
                                    (t ""))
                              (abbreviate-file-name (plist-get record :file))
                              (if stalled (concat ": " stalled) "")))
           (techo-sync--pump)
           t))))

(defun techo-sync--restores-dropped (why)
  "Forget each restore asked and not answered, telling the person WHY it was not.
WHY is \"the session ended\" or \"you logged out\": its read never goes."
  (dolist (entry techo-sync--restoring)
    (let ((record (and techo-sync--store (techo-store-record techo-sync--store (car entry)))))
      (techo-sync--log 'user "%s was not restored: %s before the server's version was read"
                       (if record (techo-sync--name record) (car entry)) why)))
  (setq techo-sync--restoring nil))

(defun techo-sync--send-restore ()
  "Send the read of the oldest restore asked for, when the wire is free.
Labelled \"restore NAME\".  A request of the session's own: its failure
starts the client-wide wait, as a Note's read's does.  A Note forgotten
since is passed over.  The restore stays asked till its answer is
taken (`techo-sync--restore-answered'): while its read is out the wire
is not free, and a read whose event did not commit, so never sent, goes
at the next pump."
  (let ((entry nil))
    (while (and (not techo-sync--out) (setq entry (car techo-sync--restoring)))
      (let* ((id (car entry)) (record (techo-sync-record id)))
        (if (null record)
            (setq techo-sync--restoring (delq entry techo-sync--restoring))
          (techo-sync--send (techo-sync-get-request id)
                            (format "restore %s" (techo-sync--name record))
                            (let ((anyway (plist-get (cdr entry) :anyway)))
                              (lambda (answer _token)
                                (techo-sync--restore-answered id answer anyway)))))))))

(defun techo-sync--restore-answered (id answer anyway)
  "Take ANSWER, to the read of node ID's restore: the restore is asked no more.
ANYWAY, the person said to restore into a directory found empty.  An
error in it is told, and stops nothing, neither the Note nor the feed;
a write it cut short is decided by the next poll's recovery."
  (setq techo-sync--restoring (seq-remove (lambda (entry) (equal (car entry) id))
                                          techo-sync--restoring))
  (condition-case problem
      (techo-sync--restore-answer id answer anyway)
    (techo-sync-not-open (signal (car problem) (cdr problem)))
    (error (techo-sync--log 'user "%s was not restored: an error in the shell: %s"
                            (let ((record (techo-sync-record id)))
                              (if record (techo-sync--name record) id))
                            (error-message-string problem)))))

(defun techo-sync--restore-answer (id answer &optional anyway)
  "Take ANSWER, to the read of node ID's restore; write the node when it may.
ANYWAY: into a directory found empty too.
The answer goes through the client's sync first, as the feed's do
\(`techo-sync--sync-answer'): one from a database a restore replaced,
another mark than the one synced to, or a sync due, restores nothing,
the person told to restore again.  No answer, a 429 or a 5xx restores
nothing (the client-wide wait has it); a 401 neither.  A 404 marks the
Note gone (`techo-sync--gone'), as any read's does.  Any other answer
but a 200 restores nothing.  A 200 is written
\(`techo-sync--restore-write').  The person is told each time."
  (techo-sync--check-lock)
  (let* ((record (techo-sync-record id))
         (name (if record (techo-sync--name record) id))
         (status (plist-get answer :status))
         (code (alist-get 'code (techo-sync--json answer)))
         (sync (techo-store-sync techo-sync--store))
         (facts (techo-sync-sync-answer-facts sync answer nil)))
    (when status (techo-sync--sync-answer answer nil))
    (cond
     ((null record) (techo-sync--log 'step "%s, read for its restore, is no longer synced" id))
     ((memq 'mark-old facts)
      (techo-sync--log 'user "%s was not restored: its read came from a database the server \
no longer holds; restore it again" name))
     ((or (memq 'mark-new facts) (plist-get sync :suspect))
      (techo-sync--log 'user "%s was not restored: the server's database changed meanwhile, \
and Techo syncs with it first; restore it again once that is done" name))
     ((eql status 401)
      (techo-sync--log 'user "%s was not restored: the server refused the key (401): log in \
again, then restore it" name))
     ((techo-sync-read-unanswered-p status)
      (techo-sync--log 'user "%s was not restored: its read got no answer Techo can take \
\(%s%s): run M-x techo-restore-local-copy again" name (or status (plist-get answer :error))
                       (if code (concat " " code) "")))
     ((eql status 404)
      (techo-sync--gone id (format "its node read answered 404 %s" (or code "")))
      (techo-sync--log 'user "%s was not restored: the server holds no version of it" name))
     ((not (eql status 200))
      (techo-sync--log 'user "%s was not restored: its read answered %s %s" name status
                       (or code "")))
     (t (techo-sync--restore-write id (techo-sync--node (techo-sync--json answer)) anyway)))))

(defun techo-sync--restore-write (id node &optional anyway)
  "Write NODE, the server's version of node ID now, as its file; acknowledge it.
ANYWAY: into a directory found empty too.  Judged again first, with
the record and the disk as they are now
\(`techo-sync-restore-problem'), then NODE (`techo-sync-restore-node-problem')
and whether its file can hold it (`techo-sync-restore-text'): any
refuses, nothing is written, and the person is told why, plainly
\(`techo-sync--unwritable-words').  Then the
write's intent, (:before nil :after HASH :node NODE :mark MARK :restore
t), commits alone, the scope's lock checked first, MARK the one synced
to, which the read showed; the file is made (`techo-note-create'), never
over one another program made meanwhile; and one commit acknowledges
it as the feed's writes are (`techo-sync--acknowledge'): NODE the base,
the file's projection agreed, a revision that waited taken, and a Note
to settle since the feed started again settled.  A directory sync that
fails keeps the intent, its words on it, for the next poll.  A write
that fails is decided at once (`techo-sync--restore-failed').  A
restore done refreshes an open missing list.  Never inside a
transaction."
  (let* ((record (techo-sync-record id))
         (file (plist-get record :file))
         (name (techo-sync--name record))
         (problem (or (techo-sync-restore-problem (techo-sync--restore-facts file record anyway))
                      (techo-sync-restore-node-problem name (plist-get record :base) node)))
         (made (and (not problem)
                    (techo-sync-restore-text id node (techo-sync--held-title
                                                      (plist-get node :parent))))))
    (cond
     (problem (techo-sync--log 'user "%s" problem))
     ((plist-get made :refused)
      (techo-sync--log 'user "%s was not restored: %s" name (techo-sync--unwritable-words made)))
     ((techo-store-in-transaction-p techo-sync--store)
      (error "Techo: a file write inside a store transaction"))
     (t
      (techo-sync--check-lock)
      (let* ((text (plist-get made :text))
             (intent (list :before nil :after (techo-sync--node-hash record text) :node node
                           :mark (plist-get (techo-store-sync techo-sync--store) :synced)
                           :restore t))
             (receipt nil))
        ;; The intent, in a commit of its own before the file is made.
        (let ((intended (plist-put (copy-sequence record) :intent intent)))
          (techo-store-put-record techo-sync--store id intended))
        (setq receipt
              (condition-case problem
                  (techo-sync--node-create record file text)
                (techo-note-not-synced ; made, but not confirmed durable
                 (techo-sync--check-lock)
                 (techo-sync--intent-held
                  id (techo-sync-record id)
                  (format "it is back, but its directory's sync failed (%s): the next poll \
tries again" (error-message-string (nth 3 problem))))
                 nil)
                (error (techo-sync--restore-failed id file problem) nil)))
        (when receipt
          (techo-sync--acknowledge id record intent text (plist-get receipt :hash)
                                   (plist-get record :settle))
          (techo-sync--log 'user "%s" (techo-sync--restored-words
                                      name (plist-get node :revision)))
          (techo-missing--refresh-open)))))))

(defun techo-sync--restore-failed (id file problem)
  "Decide at once node ID's restore of FILE, whose write failed with PROBLEM.
Nothing at FILE's name: nothing was made, and the intent goes, the
person told why.  Something there, a file another program made just
before, or the one written: decided as after a kill
\(`techo-sync--recover-intent'), by what it holds, never deleted.  The
scope's lock is checked first."
  (techo-sync--check-lock)
  (let ((record (techo-sync-record id)))
    (if (techo-sync--there-p file)
        (techo-sync--recover-intent id record)
      (techo-store-put-record techo-sync--store id (plist-put record :intent nil))
      (if (eq (car problem) 'techo-note-link-refused)
          (techo-sync--log 'user "%s was not restored: this file system cannot take the write \
Techo's restore needs so that it never replaces a file" (techo-sync--name record))
        (techo-sync--log 'user "%s was not restored: its write failed (%s)"
                         (techo-sync--name record) (error-message-string problem))))))

(defun techo-sync--deleted-here-p (record)
  "Return non-nil when RECORD's file is gone from disk, its Note on the server.
Or its directory is not there, is empty or cannot be looked in.  Not in
its local trash, nor gone, purged or trashed on the server: those have
words of their own (slice M2d1)."
  (let ((file (plist-get record :file)))
    (and file
         (not (or (plist-get record :trash) (plist-get record :gone) (plist-get record :purged)
                  (equal (plist-get (plist-get record :base) :state) "trashed")))
         ;; A directory that cannot be looked in is judged first: a file in
         ;; one that cannot be searched cannot even be asked about.
         (or (not (eq (techo-sync--dir-status (file-name-directory file)) 'there))
             (not (techo-sync--there-p file))))))

(defun techo-sync--gone-file-words (record)
  "Return the words of RECORD's enrolled file gone from disk, and the way out.
Its directory not there, empty or not to be looked in: that, and how to
go on (`techo-sync--dir-words').  Its record holding the Note: what
holds it, and the way out (`techo-sync--restore-hold').  Else the
restore, and the list."
  (let* ((file (plist-get record :file)) (name (file-name-nondirectory file))
         (dir (file-name-directory file))
         (away (techo-sync--dir-words (techo-sync--dir-status dir) (abbreviate-file-name dir)))
         (hold (techo-sync--restore-hold record)))
    (cond (away (format "the file of an enrolled Note, %s, is gone: %s" name away))
          (hold (format "the file of an enrolled Note, %s, is gone, and it cannot be restored \
now: %s" name hold))
          (t (format "the file of an enrolled Note, %s, is gone: M-x \
techo-restore-local-copy brings back the server's version, or forget the Note; M-x \
techo-missing lists every Note whose file is missing" name)))))

(provide 'techo-sync)

;;; techo-sync.el ends here
