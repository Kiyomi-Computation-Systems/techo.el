;;; techo-store.el --- Techo.el's sync records, kept in SQLite -*- lexical-binding: t; -*-

;; Copyright (c) 2026, Kiyomi Computation Systems LLC

;; Author: Kiyomi Computation Systems LLC
;; Version: 0.0.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: outlines, hypermedia
;; URL: https://github.com/Kiyomi-Computation-Systems/techo.el
;; SPDX-License-Identifier: BSD-3-Clause

;; This file is not part of GNU Emacs.

;;; Commentary:

;; Where the sync shell keeps what it must remember: each Note's sync
;; record, keyed by node ID, the server's few fields (the feed's cursor
;; and seq, the account, the enrolled files), and the client's one sync
;; record of the restore mark
;; (`.plans/restore-mark.md').  Slice M1a keeps them in SQLite, so a
;; restart of Emacs, or a crash, loses none of it (`.plans/store.md').
;;
;; Three tables: `meta' (the schema's version and the sync record),
;; `fields' and `records'.  A value is Lisp, printed with every print
;; variable bound and read back with `read', never evaluated.  A store
;; of another schema version is refused, never migrated.
;;
;; The rules of the local boundary (`.plans/local-boundary.md', L1 and
;; L2) hold here: one transaction wrapper, which refuses to nest and
;; checks BEGIN and COMMIT; one write path, which refuses a read; every
;; read through a cursor; WAL, `synchronous=FULL' and a 100 ms busy
;; wait, each read back.  Only the helpers below call SQLite.  Before
;; any database opens, the floors are checked: Emacs 30.1 and SQLite
;; 3.39.3 (`.plans/identity.md', "The floor").
;;
;; A record is a plist.  What the store hands out is read from the
;; database each time, so no caller can change a record behind its back.
;;
;; The scope lock (slice M1b3b, `.plans/identity.md', "The owner
;; locks"): `lock.db' beside a scope's store, held by one connection in
;; EXCLUSIVE locking mode, with this session's token in its owner row.
;; While it is held this Emacs opens the file no other way, since
;; closing any descriptor of it would free the lock.

;;; Code:

(require 'cl-lib)
(require 'seq)
(require 'sqlite)
(require 'subr-x)

(defconst techo-store-fresh-sync
  '(:synced nil :left nil :suspect :unshown :sends 0 :round 1 :stalled nil)
  "The sync record of a client that holds no mark: a sync is due.
Synced to none, it reads `GET /v1/changes/latest' before its first
write, and takes the mark that read shows (the guide, rule 2).  No mark
was shown to bring the sync, so its suspect is `:unshown'.")

(defconst techo-store-schema 1
  "The schema version this Techo makes and reads.")

(defconst techo-store-busy-ms 100
  "How long a statement waits for a busy store, in milliseconds.
Identity.md's `busy-bounded': the owner is the store's only writer, so
busy means another program, which will not finish within any wait the
editor can afford.")

(defconst techo-store-emacs-floor "30.1"
  "The oldest Emacs Techo runs on (identity.md, I10).")

(defconst techo-store-sqlite-floor "3.39.3"
  "The oldest SQLite Techo keeps its store in (identity.md, \"The floor\").")

(define-error 'techo-store-error "Techo store")
(define-error 'techo-store-floor "Techo cannot keep a store here" 'techo-store-error)
(define-error 'techo-store-schema "The store is not of this Techo's schema"
  'techo-store-error)
(define-error 'techo-store-setting "A store setting did not take" 'techo-store-error)
(define-error 'techo-store-nested "A store transaction is already open on this store"
  'techo-store-error)
(define-error 'techo-store-transaction-failed "BEGIN or COMMIT did not succeed"
  'techo-store-error)
(define-error 'techo-store-not-a-write "Not a statement that changes rows"
  'techo-store-error)
(define-error 'techo-store-unprintable "A value the store cannot read back"
  'techo-store-error)

(cl-defstruct (techo-store (:constructor techo-store--make) (:conc-name techo-store--)
                           (:copier nil))
  "An open store."
  (db nil :documentation "The SQLite connection.")
  (file nil :documentation "The database file, or nil for one in memory.")
  (open nil :documentation "Non-nil while a transaction is open through the wrapper."))

;;;; The floors

(defun techo-store-floor-problem ()
  "Return why no store can be kept in this Emacs, naming both versions; or nil."
  (cond ((version< emacs-version techo-store-emacs-floor)
         (format "Techo needs Emacs %s or newer; this is Emacs %s"
                 techo-store-emacs-floor emacs-version))
        ((not (and (fboundp 'sqlite-available-p) (sqlite-available-p)))
         (format "Techo needs Emacs built with SQLite %s or newer; this Emacs has none"
                 techo-store-sqlite-floor))
        ((version< (sqlite-version) techo-store-sqlite-floor)
         (format "Techo needs SQLite %s or newer; this Emacs has SQLite %s"
                 techo-store-sqlite-floor (sqlite-version)))))

;;;; The helpers: the only callers of SQLite

(defun techo-store--rows (store sql &optional values)
  "Return the rows of SQL with VALUES on STORE, through a cursor; nil for none.
A cursor signals on any step that fails.  `sqlite-select' as a list
returns no rows and no error when a step finds the database busy, and
`sqlite-execute' returns the rows read before a failing step, or a
change count for a query with no rows (traps.md).

VALUES must be nil.  SQLite keeps a pointer to a bound string and
Emacs moves a string's bytes when it collects garbage: a collection
between the cursor's opening and a step of it makes `WHERE id = ?'
compare with other bytes, and the row is not found (traps.md).  A
value goes in SQL as `techo-store--literal' writes it."
  (when values
    (error "Techo: a read through a cursor binds no value: %S" values))
  (let ((set (sqlite-select (techo-store--db store) sql values 'set))
        rows row)
    (unwind-protect
        (while (setq row (sqlite-next set))
          (push row rows))
      (sqlite-finalize set))
    (nreverse rows)))

(defun techo-store--literal (string)
  "Return SQL that is STRING as a TEXT value, for a read (`techo-store--rows').
The bytes are written in hexadecimal, so no character of STRING is SQL."
  (concat "CAST(X'"
          (mapconcat (lambda (byte) (format "%02x" byte))
                     (encode-coding-string string 'utf-8 t) "")
          "' AS TEXT)"))

(defconst techo-store--not-a-write-re
  (concat "\\`[ \t\n]*\\(?:select\\|values\\|explain\\|pragma\\|with\\|begin"
          "\\|commit\\|end\\|rollback\\|savepoint\\|release\\)\\>")
  "A statement that reads, or that opens or closes a transaction.")

(defun techo-store--exec (store sql &optional values)
  "Run SQL with VALUES on STORE, a write, and return its change count.
The store's one write path, for statements that change rows.  A read
through it signals `techo-store-not-a-write': `sqlite-execute' answers
a query with the rows read before a failing step, or with a change
count when there are none (traps.md).  So does a transaction
statement: transactions are `techo-store-call-in-transaction''s alone."
  (when (let ((case-fold-search t)) (string-match-p techo-store--not-a-write-re sql))
    (signal 'techo-store-not-a-write (list sql)))
  (let ((result (sqlite-execute (techo-store--db store) sql values)))
    (unless (integerp result)
      (signal 'techo-store-not-a-write (list sql)))
    result))

(defun techo-store--text (value)
  "Return VALUE, a string or an integer, as text, whatever the print variables."
  (if (integerp value) (number-to-string value) value))

(defun techo-store--set-pragma (store pragma value)
  "Set PRAGMA to VALUE on STORE, read it back, and signal unless it took.
A malformed value is no error to SQLite: it becomes 0, or from SQLite
3.54 on the old value stays (traps.md)."
  (sqlite-execute (techo-store--db store)
                  (concat "PRAGMA " pragma "=" (techo-store--text value)))
  (let ((got (caar (techo-store--rows store (concat "PRAGMA " pragma)))))
    (unless (equal (techo-store--text got) (techo-store--text value))
      (signal 'techo-store-setting (list pragma got value)))
    got))

(defun techo-store-call-in-transaction (store function)
  "Call FUNCTION in one transaction on STORE: commit, or roll back on any exit.
Return what FUNCTION returns.  A second transaction on STORE while this
one is open signals `techo-store-nested' and runs nothing.  SQLite has
no nested BEGIN; Emacs's `with-sqlite-transaction' ignores the failed
inner BEGIN, and the inner COMMIT then commits the outer work (0i's L1).
`sqlite-transaction' and `sqlite-commit' return nil, not a signal, when
they fail, so both are checked: a failed BEGIN runs nothing, a failed
COMMIT rolls back and signals `techo-store-transaction-failed'."
  (let ((db (techo-store--db store)))
    (when (techo-store--open store)
      (signal 'techo-store-nested (list (techo-store--file store))))
    (unless (eq (sqlite-transaction db) t)
      (signal 'techo-store-transaction-failed (list 'begin (techo-store--file store))))
    (let ((committed nil))
      (unwind-protect
          (progn
            (setf (techo-store--open store) t)
            (prog1 (funcall function)
              (unless (eq (sqlite-commit db) t)
                (signal 'techo-store-transaction-failed
                        (list 'commit (techo-store--file store))))
              (setq committed t)))
        (setf (techo-store--open store) nil)
        (unless committed
          (sqlite-rollback db))))))

(defmacro techo-store-transaction (store &rest body)
  "Run BODY in one transaction on STORE; see `techo-store-call-in-transaction'."
  (declare (indent 1) (debug t))
  `(techo-store-call-in-transaction ,store (lambda () ,@body)))

(defun techo-store-in-transaction-p (store)
  "Return non-nil while a transaction is open on STORE."
  (techo-store--open store))

(defun techo-store--in (store function)
  "Call FUNCTION in STORE's open transaction, or else in one of its own."
  (if (techo-store--open store)
      (funcall function)
    (techo-store-call-in-transaction store function)))

;;;; Values

(defun techo-store--refuse-unprintable (object _escape)
  "Signal that OBJECT cannot be kept: printed, it would not read back."
  (signal 'techo-store-unprintable (list (type-of object))))

(defun techo-store--loop-p (value)
  "Return non-nil when VALUE is a loop: a cons or vector inside its own.
Structure shared without a loop is no loop."
  (let ((open (make-hash-table :test #'eq)))
    (cl-labels
        ((walk (x)
           (cond
            ((consp x)
             ;; Along the list's own cells, then into each element.
             (let ((spine nil) (found nil))
               (while (and (consp x) (not found))
                 (if (gethash x open)
                     (setq found t)
                   (puthash x t open)
                   (push x spine)
                   (setq found (walk (car x))
                         x (cdr x))))
               (setq found (or found (walk x)))
               (dolist (cell spine) (remhash cell open))
               found))
            ((and (vectorp x) (> (length x) 0))
             (or (gethash x open)
                 (progn (puthash x t open)
                        (prog1 (cl-some #'walk x) (remhash x open))))))))
      (walk value))))

(defun techo-store--print (value)
  "Return VALUE as text that `read' gives back `equal'.
Every print variable that changes what `prin1' writes is bound here,
whatever the caller's: no length or depth cut, floats in full, no
shared structure, control characters and newlines escaped.  An object
with no read syntax (a buffer, a marker, a process) is refused, and so
is a loop, which `prin1' writes as `#N', no read syntax either."
  (when (techo-store--loop-p value)
    (signal 'techo-store-unprintable (list 'loop)))
  (let ((print-length nil) (print-level nil) (print-circle nil)
        (print-quoted t) (print-escape-newlines t)
        (print-escape-control-characters t) (print-escape-nonascii nil)
        (print-escape-multibyte nil) (print-charset-text-property nil)
        (print-integers-as-characters nil) (print-gensym nil)
        (print-continuous-numbering nil) (print-symbols-bare nil)
        (float-output-format nil)
        (print-unreadable-function #'techo-store--refuse-unprintable))
    (prin1-to-string value)))

(defun techo-store--read (text)
  "Return the value TEXT prints, read with `read', never evaluated.
Text after the value signals `techo-store-unprintable'."
  (let ((read (read-from-string text)))
    (unless (string-blank-p (substring text (cdr read)))
      (signal 'techo-store-unprintable (list 'trailing-text)))
    (car read)))

;;;; Opening

(defun techo-store--schema (store)
  "Make STORE's tables when it has none; refuse it if they are not ours.
SQLite's own tables (`sqlite_stat1', which `ANALYZE' makes) are not
judged.  A store of another schema version is refused by name, never
migrated."
  (techo-store-transaction store
    (let ((tables (mapcar #'car (techo-store--rows
                                 store "SELECT name FROM sqlite_master WHERE type = 'table' \
AND name NOT LIKE 'sqlite\\_%' ESCAPE '\\' ORDER BY name")))
          (file (or (techo-store--file store) ":memory:")))
      (cond
       ((null tables)
        (techo-store--exec store "CREATE TABLE meta (name TEXT PRIMARY KEY, value)")
        (techo-store--exec store "CREATE TABLE fields (name TEXT PRIMARY KEY, value TEXT NOT NULL)")
        (techo-store--exec store "CREATE TABLE records (id TEXT PRIMARY KEY, record TEXT NOT NULL)")
        (techo-store--exec store "INSERT INTO meta VALUES ('schema', ?)"
                           (list techo-store-schema)))
       ((not (equal tables '("fields" "meta" "records")))
        (signal 'techo-store-schema
                (list (format "%s holds tables this Techo did not make: %s" file
                              (string-join (seq-difference tables '("fields" "meta" "records"))
                                           ", ")))))
       (t (let ((version (caar (techo-store--rows
                                store "SELECT value FROM meta WHERE name = 'schema'"))))
            (unless (eql version techo-store-schema)
              (signal 'techo-store-schema
                      (list (format "%s has schema version %s; this Techo reads version %s only"
                                    file version techo-store-schema))))))))))

(defun techo-store-open (file)
  "Open the store in FILE and return it; with FILE nil, in memory.
The floors are checked before any database opens
\(`techo-store-floor-problem').  A file store takes WAL,
`synchronous=FULL' and a 100 ms busy wait; one in memory has no WAL,
since SQLite keeps its journal in memory, and takes the other two.  Each
setting is read back.  A new store gets its tables; one of another
schema is refused before WAL is set, so its file is left as it was."
  (let ((problem (techo-store-floor-problem)))
    (when problem (signal 'techo-store-floor (list problem))))
  (when file
    (make-directory (file-name-directory (expand-file-name file)) t))
  (let ((store (techo-store--make :db (sqlite-open (and file (expand-file-name file)))
                                  :file file))
        (opened nil))
    (unwind-protect
        (progn
          (techo-store--set-pragma store "busy_timeout" techo-store-busy-ms)
          (techo-store--set-pragma store "synchronous" 2)
          ;; The schema first: a file refused is left in its own journal mode.
          (techo-store--schema store)
          (when file (techo-store--set-pragma store "journal_mode" "wal"))
          (setq opened t)
          store)
      (unless opened (sqlite-close (techo-store--db store))))))

(defun techo-store-close (store)
  "Close STORE.  A transaction still open on it is rolled back."
  (sqlite-close (techo-store--db store)))

(defun techo-store-file (store)
  "Return STORE's database file, or nil for one in memory."
  (techo-store--file store))

;;;; The scope lock

;; One Emacs syncs a scope: the one that holds `lock.db' in the scope's
;; directory (`.plans/identity.md', "The owner locks").  A SQLite
;; connection in EXCLUSIVE locking mode holds it until it is closed;
;; SIGKILL frees it.  Ported from `.plans/probe-owner-lock.el'.

(defconst techo-store-lock-busy-ms 0
  "The scope lock's busy timeout: refuse at once.")

;; Not a `file-error': `find-file-noselect' takes a `file-error' from
;; `insert-file-contents' as an unreadable file and goes on (traps.md).
(define-error 'techo-store-guarded
  "Techo holds this lock file; opening it here would free the lock")

(cl-defstruct (techo-store-lock (:constructor techo-store-lock--make)
                                (:conc-name techo-store-lock--) (:copier nil))
  "A scope lock this Emacs holds."
  (conn nil :documentation "The connection that holds it, as a store.")
  (file nil :documentation "The lock file.")
  (identity nil :documentation "The lock file's device and inode, as locked.")
  (token nil :documentation "This session's token, in the owner row.")
  (names nil :documentation "The names the guard is on."))

(defconst techo-store--guarded-operations
  '(insert-file-contents write-region copy-file rename-file delete-file
                         add-name-to-file make-symbolic-link file-local-copy
                         set-visited-file-modtime)
  "File operations that open, replace or remove a file.
On Unix, closing any descriptor of a file frees every lock this
process holds on it: a held lock file is never opened here.")

(defun techo-store--guard (operation &rest args)
  "Refuse OPERATION with ARGS when it would open a held lock file.
Other operations go on as if there were no handler."
  (if (memq operation techo-store--guarded-operations)
      (signal 'techo-store-guarded (list (car args)))
    (let ((inhibit-file-name-handlers
           (cons 'techo-store--guard
                 (and (eq inhibit-file-name-operation operation)
                      inhibit-file-name-handlers)))
          (inhibit-file-name-operation operation))
      (apply operation args))))

(defun techo-store--guard-add (file)
  "Guard FILE, a lock file held here; return the names guarded.
They are FILE as given and its truename."
  (let ((names (delete-dups (list (expand-file-name file) (file-truename file)))))
    (dolist (name names names)
      (push (cons (concat "\\`" (regexp-quote name) "\\'") #'techo-store--guard)
            file-name-handler-alist))))

(defun techo-store--guard-remove (names)
  "Stop guarding NAMES."
  (dolist (name names)
    (setq file-name-handler-alist
          (cl-remove (concat "\\`" (regexp-quote name) "\\'") file-name-handler-alist
                     :key #'car :test #'equal))))

(defun techo-store--identity (file)
  "Return FILE's device and inode, or nil when it is gone."
  (let ((attributes (file-attributes file)))
    (and attributes
         (cons (file-attribute-device-number attributes)
               (file-attribute-inode-number attributes)))))

(defun techo-store--busy-p (err)
  "Return non-nil when the condition ERR means a busy or locked database.
`sqlite-execute' signals `sqlite-locked-error'.  Other paths signal
`sqlite-error', with SQLite's code 5 (busy) or 6 (locked) in a list,
or with the bare message when a cursor's step finds it busy."
  (or (eq (car err) 'sqlite-locked-error)
      (and (eq (car err) 'sqlite-error)
           (let ((data (cadr err)))
             (or (and (consp data) (memq (nth 2 data) '(5 6)) t)
                 (and (stringp data)
                      (member data '("database is locked" "database table is locked"))
                      t))))))

(defun techo-store--lock-execute (conn sql)
  "Run SQL on CONN, the scope lock's connection, through `sqlite-execute'.
For what the write path refuses: `BEGIN EXCLUSIVE', `COMMIT' and
`PRAGMA shrink_memory'.  `sqlite-select' of `BEGIN EXCLUSIVE' begins
nothing and signals nothing (traps.md)."
  (sqlite-execute (techo-store--db conn) sql))

(defun techo-store--token ()
  "Return a fresh session token."
  (format "%08x%08x%08x" (random #xffffffff) (random #xffffffff) (emacs-pid)))

(defun techo-store--lock-take (file token)
  "Take FILE's lock in EXCLUSIVE mode, its owner row carrying TOKEN.
FILE is created if absent: exclusively, with no Emacs file lock.  Its
device and inode are read before it is opened and again once it is
locked: a file replaced in between is let go and tried again, three
times at most.  Return the lock, guarded, or nil when another holds
it.  Busy is a refusal; any other error signals."
  (let ((create-lockfiles nil) (tries 0) (result nil))
    (while (not result)
      (cl-incf tries)
      (condition-case nil (write-region "" nil file nil 'silent nil 'excl)
        (file-already-exists nil)
        (techo-store-guarded (setq result 'refused)))
      (unless result
        (let* ((before (techo-store--identity file))
               (conn (techo-store--make :db (sqlite-open file) :file file)))
          (condition-case err
              (progn
                (techo-store--set-pragma conn "busy_timeout" techo-store-lock-busy-ms)
                (techo-store--set-pragma conn "locking_mode" "exclusive")
                ;; First: in EXCLUSIVE mode a read takes a SHARED lock and keeps it.
                (techo-store--lock-execute conn "BEGIN EXCLUSIVE")
                (techo-store--exec conn "CREATE TABLE IF NOT EXISTS owner \
\(token TEXT, pid INTEGER, host TEXT, since REAL)")
                (techo-store--exec conn "DELETE FROM owner")
                (techo-store--exec conn "INSERT INTO owner VALUES (?, ?, ?, ?)"
                                   (list token (emacs-pid) (system-name) (float-time)))
                ;; EXCLUSIVE mode keeps the lock after the COMMIT.
                (techo-store--lock-execute conn "COMMIT")
                (if (and before (equal before (techo-store--identity file)))
                    (setq result (techo-store-lock--make :conn conn :file file
                                                         :identity before :token token))
                  (sqlite-close (techo-store--db conn))
                  (when (>= tries 3) (setq result 'refused))))
            (error (sqlite-close (techo-store--db conn))
                   (if (techo-store--busy-p err)
                       (setq result 'refused)
                     (signal (car err) (cdr err))))))))
    (when (techo-store-lock-p result)
      (setf (techo-store-lock--names result) (techo-store--guard-add file))
      result)))

(defun techo-store-lock-acquire (dir)
  "Take the scope lock in DIR, its file `lock.db'; make DIR first, private.
Return the lock, held until `techo-store-lock-release', or nil when
another connection holds it: another Emacs, or another acquire in this
one.  A refusal comes at once and holds nothing.  The floors are
checked before any database opens.  The owner row carries a fresh
session token, which `techo-store-lock-held-p' reads back.  While it
is held, this Emacs refuses to open the lock file in any other way
\(`techo-store-guarded'): closing that would free the lock."
  (let ((problem (techo-store-floor-problem)))
    (when problem (signal 'techo-store-floor (list problem))))
  (with-file-modes #o700 (make-directory dir t))
  (techo-store--lock-take (expand-file-name "lock.db" dir) (techo-store--token)))

(defun techo-store-lock-release (lock)
  "Give up LOCK: take its guard off, then close its connection.
Closing is the only release."
  (techo-store--guard-remove (techo-store-lock--names lock))
  (sqlite-close (techo-store--db (techo-store-lock--conn lock))))

(defun techo-store-lock-held-p (lock)
  "Return non-nil while LOCK is still this Emacs's.
Its file must be the one locked, by device and inode, and the owner row
must still carry this session's token, read from the file through a
cursor.  SQLite's page cache is dropped first: holding the lock in
EXCLUSIVE mode, it trusts its cache (traps.md)."
  (and (equal (techo-store-lock--identity lock)
              (techo-store--identity (techo-store-lock--file lock)))
       (condition-case nil
           (let ((conn (techo-store-lock--conn lock)))
             (techo-store--lock-execute conn "PRAGMA shrink_memory")
             (equal (caar (techo-store--rows conn "SELECT token FROM owner"))
                    (techo-store-lock--token lock)))
         (error nil))))

(defun techo-store-lock-file (lock)
  "Return LOCK's file."
  (techo-store-lock--file lock))

;;;; The sync record of the restore mark

(defun techo-store-sync (store)
  "Return STORE's sync record of the restore mark, a fresh copy.
A store with none, and one that holds no mark and has no sync due (an
earlier build left it so), give a record with a sync due
\(`techo-store-sync-due')."
  (let ((text (caar (techo-store--rows store "SELECT value FROM meta WHERE name = 'sync'"))))
    (techo-store-sync-due (if text (techo-store--read text)
                            (copy-sequence techo-store-fresh-sync)))))

(defun techo-store-sync-due (sync)
  "Return SYNC, a sync record, with a sync due if it is synced to no mark.
A record that is synced to no mark and has no sync due, which an
earlier build kept before it met a mark, falls due as a fresh one is
\(`techo-store-fresh-sync'): its suspect `:unshown', a round after its
own.  Any other is SYNC itself."
  (if (or (plist-get sync :synced) (plist-get sync :suspect))
      sync
    (thread-first (copy-sequence sync)
                  (plist-put :suspect :unshown)
                  (plist-put :round (1+ (or (plist-get sync :round) 0))))))

(defun techo-store-put-sync (store sync)
  "Keep SYNC as STORE's sync record of the restore mark."
  (let ((text (techo-store--print sync)))
    (techo-store--in store
                     (lambda ()
                       (techo-store--exec store "INSERT INTO meta VALUES ('sync', ?) \
ON CONFLICT (name) DO UPDATE SET value = excluded.value" (list text))))))

;;;; The server's fields

(defun techo-store-fields (store)
  "Return STORE's server fields, a plist in the order each was first set."
  (cl-loop for (name text) in (techo-store--rows store "SELECT name, value FROM fields \
ORDER BY rowid")
           append (list (intern name) (techo-store--read text))))

(defun techo-store-field (store name)
  "Return the server field NAME of STORE, or nil."
  (let ((text (caar (techo-store--rows
                     store (concat "SELECT value FROM fields WHERE name = "
                                   (techo-store--literal (symbol-name name)))))))
    (and text (techo-store--read text))))

(defun techo-store--put-field (store name value)
  "Set the server field NAME of STORE to VALUE, in the open transaction."
  (techo-store--exec store "INSERT INTO fields VALUES (?, ?) \
ON CONFLICT (name) DO UPDATE SET value = excluded.value"
                     (list (symbol-name name) (techo-store--print value))))

(defun techo-store-set-field (store name value)
  "Set the server field NAME of STORE to VALUE."
  (techo-store--in store (lambda () (techo-store--put-field store name value))))

(defun techo-store-put-fields (store fields)
  "Make FIELDS, a plist, STORE's server fields; drop any field not in it."
  (techo-store--in
   store
   (lambda ()
     (dolist (row (techo-store--rows store "SELECT name FROM fields"))
       (unless (plist-member fields (intern (car row)))
         (techo-store--exec store "DELETE FROM fields WHERE name = ?" row)))
     (cl-loop for (name value) on fields by #'cddr
              do (techo-store--put-field store name value)))))

;;;; Each Note's record

(defun techo-store-record (store id)
  "Return the record of node ID in STORE, a fresh copy, or nil."
  (let ((text (caar (techo-store--rows
                     store (concat "SELECT record FROM records WHERE id = "
                                   (techo-store--literal id))))))
    (and text (techo-store--read text))))

(defun techo-store-put-record (store id record)
  "Keep RECORD as node ID's in STORE."
  (let ((text (techo-store--print record)))
    (techo-store--in store
                     (lambda ()
                       (techo-store--exec store "INSERT INTO records VALUES (?, ?) \
ON CONFLICT (id) DO UPDATE SET record = excluded.record" (list id text))))))

(defun techo-store-drop-record (store id)
  "Forget node ID's record in STORE."
  (techo-store--in store
                   (lambda () (techo-store--exec store "DELETE FROM records WHERE id = ?"
                                                 (list id)))))

(defun techo-store-ids (store)
  "Return the node IDs of every record in STORE, sorted."
  (mapcar #'car (techo-store--rows store "SELECT id FROM records ORDER BY id")))

(provide 'techo-store)

;;; techo-store.el ends here
