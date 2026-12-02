;;; probe-owner-lock.el --- Two-process probe of the owner locks and a busy store -*- lexical-binding: t; -*-

;; This file is not part of GNU Emacs.

;;; Commentary:

;; Slice 0f of M0 (.plans/identity.md).  Child Emacs processes hold the
;; owner locks, or a write lock on the store; this process tries to take
;; them, kills the children with SIGKILL, and checks what Emacs 30.2 and
;; SQLite 3.39.3 do.  The prototype at the top is the design's: the scope
;; lock with its session token and its guard, the tree lock, the store
;; with its read helper and recorded tree, and a guarded save hook.
;;
;; A failed check prints "AssertionError: CASE: why" and signals, so the
;; mutation runner can tell a failed check from a broken harness.  Run it
;; with `make check-probes'.

;;; Code:

(require 'cl-lib)
(require 'sqlite)
(require 'subr-x)

(defconst techo-own-source (or load-file-name buffer-file-name)
  "This file, which each child loads.")

(load (expand-file-name "identity-shell.el" (file-name-directory techo-own-source)) nil t)
(declare-function techo-shell-bind "identity-shell" (tree account))
(declare-function techo-shell-read-marker "identity-shell" (tree))

(defconst techo-own-lock-busy-ms 0
  "The lock databases' busy timeout: refuse at once.")

(defconst techo-own-store-busy-ms 100
  "The store's busy timeout, in milliseconds.")

;;;; SQLite, carefully

(defun techo-own--set (db pragma value)
  "Set PRAGMA to VALUE on DB, read it back, and signal unless it took.
A malformed value is no error to SQLite: it becomes 0."
  (sqlite-execute db (format "PRAGMA %s=%s" pragma value))
  (let ((got (caar (sqlite-execute db (format "PRAGMA %s" pragma)))))
    (unless (equal (format "%s" got) (format "%s" value))
      (error "PRAGMA %s is %S, not %S" pragma got value))))

(defun techo-own--busy-p (err)
  "Non-nil when the condition ERR means a busy or locked database.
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

(defun techo-own-rows (db sql &optional values)
  "The rows of SQL with VALUES on DB; signal on any failing step.
A cursor reports every step.  The list forms do not: `sqlite-select'
returns no rows, and no error, when a step finds the database busy;
`sqlite-execute' returns the rows read before a step that fails, and
a change count, not nil, for a query with no rows."
  (let ((set (sqlite-select db sql values 'set))
        rows row)
    (unwind-protect
        (while (setq row (sqlite-next set))
          (push row rows))
      (sqlite-finalize set))
    (nreverse rows)))

(defun techo-own--identity (file)
  "FILE's device and inode, or nil when it is gone."
  (let ((attributes (file-attributes file)))
    (and attributes
         (cons (file-attribute-device-number attributes)
               (file-attribute-inode-number attributes)))))

;;;; The guard: nothing in this Emacs opens a held lock file

;; Not a `file-error': `find-file-noselect' takes a `file-error' from
;; `insert-file-contents' as an unreadable file and goes on.
(define-error 'techo-own-guarded "Techo holds this lock file; opening it here would free the lock")

(defconst techo-own--guarded-operations
  '(insert-file-contents write-region copy-file rename-file delete-file
                         add-name-to-file make-symbolic-link file-local-copy
                         set-visited-file-modtime)
  "File operations that open, replace or remove a file.
On Unix, closing any descriptor of a file frees every lock this
process holds on it; a file is never opened here while it is held.")

(defvar techo-own--guarded nil
  "Names, as given and as truenames, of the lock files this Emacs holds.")

(defun techo-own--guard (operation &rest args)
  "Refuse OPERATION with ARGS when it would open a held lock file.
Other operations go on as if there were no handler."
  (if (memq operation techo-own--guarded-operations)
      (signal 'techo-own-guarded (list (car args)))
    (let ((inhibit-file-name-handlers
           (cons 'techo-own--guard
                 (and (eq inhibit-file-name-operation operation)
                      inhibit-file-name-handlers)))
          (inhibit-file-name-operation operation))
      (apply operation args))))

(defun techo-own--guard-names (file)
  "FILE's names to guard: as given and its truename."
  (delete-dups (list (expand-file-name file) (file-truename file))))

(defun techo-own--guard-add (file)
  "Guard FILE, a lock file this Emacs owns."
  (dolist (name (techo-own--guard-names file))
    (push name techo-own--guarded)
    (push (cons (concat "\\`" (regexp-quote name) "\\'") #'techo-own--guard)
          file-name-handler-alist)))

(defun techo-own--guard-remove (file)
  "Stop guarding FILE."
  (dolist (name (techo-own--guard-names file))
    (setq techo-own--guarded (delete name techo-own--guarded))
    (setq file-name-handler-alist
          (cl-remove (concat "\\`" (regexp-quote name) "\\'") file-name-handler-alist
                     :key #'car :test #'equal))))

;;;; The scope lock

(defun techo-own--token ()
  "A fresh session token."
  (format "%08x%08x%08x" (random #xffffffff) (random #xffffffff) (emacs-pid)))

(defun techo-own--take (file setup)
  "Open FILE, take its lock in EXCLUSIVE mode, then run SETUP on the db.
FILE's device and inode are read before it is opened and again once it
is locked: a file replaced in between is let go and tried again.
Return (owner :db DB :identity ID :file FILE), or (refused)."
  (let ((create-lockfiles nil) (tries 0) result)
    (while (not result)
      (cl-incf tries)
      (condition-case nil (write-region "" nil file nil 'silent nil 'excl)
        (file-already-exists nil)
        (techo-own-guarded (setq result '(refused))))
      (unless result
       (let* ((before (techo-own--identity file))
             (db (sqlite-open file)))
        (condition-case err
            (progn
              (techo-own--set db "busy_timeout" techo-own-lock-busy-ms)
              (techo-own--set db "locking_mode" "exclusive")
              (funcall setup db)
              (if (and before (equal before (techo-own--identity file)))
                  (setq result (list 'owner :db db :identity before :file file))
                (sqlite-close db)
                (when (>= tries 3) (setq result '(refused)))))
          (error (sqlite-close db)
                 (if (techo-own--busy-p err)
                     (setq result '(refused))
                   (signal (car err) (cdr err))))))))
    (when (eq (car result) 'owner) (techo-own--guard-add file))
    result))

(defun techo-own-acquire (dir)
  "Try to own the scope whose directory is DIR, made private.
Return (owner :db DB :identity ID :file FILE :token TOKEN), holding the
lock until DB is closed, or (refused), holding nothing.  The owner row
carries this session's token: a second owner overwrites it."
  (with-file-modes #o700 (make-directory dir t))
  (let* ((token (techo-own--token))
         (lock (techo-own--take
                (expand-file-name "lock.db" dir)
                (lambda (db)
                  (sqlite-execute db "BEGIN EXCLUSIVE")
                  (sqlite-execute db "CREATE TABLE IF NOT EXISTS owner (token TEXT, pid INTEGER, host TEXT, since REAL)")
                  (sqlite-execute db "DELETE FROM owner")
                  (sqlite-execute db "INSERT INTO owner VALUES (?, ?, ?, ?)"
                                  (list token (emacs-pid) (system-name) (float-time)))
                  (sqlite-execute db "COMMIT")))))
    (if (eq (car lock) 'owner) (append lock (list :token token)) lock)))

(defun techo-own-release (lock)
  "Give up LOCK, from `techo-own-acquire' or `techo-own-acquire-tree'."
  (when (eq (car lock) 'owner)
    (techo-own--guard-remove (plist-get (cdr lock) :file))
    (sqlite-close (plist-get (cdr lock) :db))))

(defun techo-own-held-p (lock)
  "Non-nil while LOCK is still on its file.
The file must be the one locked, and the owner row must still carry
this session's token, read from the file: the page cache is dropped
first, since in EXCLUSIVE mode SQLite trusts its cache."
  (and (eq (car lock) 'owner)
       (let ((info (cdr lock)))
         (and (equal (plist-get info :identity) (techo-own--identity (plist-get info :file)))
              (or (null (plist-get info :token))
                  (condition-case nil
                      (let ((db (plist-get info :db)))
                        (sqlite-execute db "PRAGMA shrink_memory")
                        (equal (caar (techo-own-rows db "SELECT token FROM owner"))
                               (plist-get info :token)))
                    (error nil)))))))

;;;; The tree lock

(defun techo-own-acquire-tree (tree)
  "Try to own TREE, a Techo directory, by its `.techo-lock'.
The file is created empty and never written: the lock is taken by a
transaction that is rolled back, with the journal in memory.  Return
\(owner ...) or (refused)."
  (techo-own--take (expand-file-name ".techo-lock" tree)
                   (lambda (db)
                     (techo-own--set db "journal_mode" "memory")
                     (sqlite-execute db "BEGIN EXCLUSIVE")
                     (sqlite-execute db "ROLLBACK"))))

(defun techo-own-take (dir tree)
  "Own the scope in DIR, then TREE.
Return (owner SCOPE-LOCK TREE-LOCK), or (refused WHICH) holding nothing."
  (let ((scope (techo-own-acquire dir)))
    (if (not (eq (car scope) 'owner))
        '(refused scope)
      (let ((tree-lock (techo-own-acquire-tree tree)))
        (if (eq (car tree-lock) 'owner)
            (list 'owner scope tree-lock)
          (techo-own-release scope)
          '(refused tree))))))

(defvar techo-own--tree-locks nil
  "Tree locks this Emacs holds: (TREE . LOCK).")

(defun techo-own-bind (tree account)
  "Bind TREE to ACCOUNT, holding TREE's lock first.
Return `bound', the account the tree belongs to, or why it failed."
  (let ((lock (or (cdr (assoc tree techo-own--tree-locks))
                  (let ((taken (techo-own-acquire-tree tree)))
                    (when (eq (car taken) 'owner)
                      (push (cons tree taken) techo-own--tree-locks))
                    taken))))
    (if (not (eq (car lock) 'owner))
        'tree-owned-elsewhere
      (pcase (techo-shell-bind tree account)
        ('(bound) 'bound)
        (`(bind-refused ,other) other)
        (other other)))))

;;;; The store

(defun techo-own-open-store (dir &optional tree adopt)
  "Open the store in DIR: WAL, full sync, the bounded busy timeout.
With TREE, the store records the Techo directory it syncs, by
truename; another tree is refused, (other-tree RECORDED), unless ADOPT."
  (let ((db (sqlite-open (expand-file-name "store.db" dir))))
    (techo-own--set db "busy_timeout" techo-own-store-busy-ms)
    (techo-own--set db "journal_mode" "wal")
    (techo-own--set db "synchronous" 2)
    (sqlite-execute db "CREATE TABLE IF NOT EXISTS saved (file TEXT PRIMARY KEY, text TEXT)")
    (sqlite-execute db "CREATE TABLE IF NOT EXISTS scope (tree TEXT)")
    (if (null tree)
        db
      (let ((recorded (caar (techo-own-rows db "SELECT tree FROM scope")))
            (here (file-truename (file-name-as-directory tree))))
        (cond ((or (null recorded) adopt)
               (sqlite-execute db "DELETE FROM scope")
               (sqlite-execute db "INSERT INTO scope VALUES (?)" (list here))
               db)
              ((equal recorded here) db)
              (t (sqlite-close db) (list 'other-tree recorded)))))))

;;;; The save hook

(defvar techo-own--lock nil
  "The scope lock, while this Emacs owns its scope.")

(defvar techo-own--store nil
  "The store, while this Emacs owns its scope.")

(defvar techo-own--pending nil
  "Saved files whose indexing waits for the store.")

(defun techo-own--index (file)
  "Record FILE's saved text in the store, in one statement."
  (sqlite-execute techo-own--store
                  "INSERT INTO saved VALUES (?, ?) ON CONFLICT(file) DO UPDATE SET text=excluded.text"
                  (list file (with-temp-buffer
                               (insert-file-contents file)
                               (buffer-string)))))

(defun techo-own-after-save ()
  "Index the saved file, for `after-save-hook'.
Not the owner: touch nothing.  The file is pending before anything is
tried, the store is written only while the lock is held, and no
signal, not even a quit, leaves the hook."
  (when techo-own--lock
    (let ((file buffer-file-name)
          (inhibit-quit t))
      (cl-pushnew file techo-own--pending :test #'equal)
      (condition-case nil
          (when (techo-own-held-p techo-own--lock)
            (techo-own--index file)
            (setq techo-own--pending (delete file techo-own--pending)))
        (t nil))
      (setq quit-flag nil))))

(defun techo-own-after-save-unguarded ()
  "The hook without its guard: the shape the review's L13 found."
  (when techo-own--lock
    (techo-own--index buffer-file-name)))

(defun techo-own-retry-pending ()
  "Index each pending file again; keep those that still fail."
  (setq techo-own--pending
        (cl-remove-if (lambda (file)
                        (condition-case nil
                            (and (techo-own-held-p techo-own--lock)
                                 (progn (techo-own--index file) t))
                          (error nil)))
                      techo-own--pending)))

;;;; Children

(defvar techo-own-probe--children nil
  "Child processes this probe started.")

(defun techo-own-probe--assert (case condition format-string &rest args)
  "Unless CONDITION, report CASE failed, with FORMAT-STRING and ARGS."
  (unless condition
    (let ((text (apply #'format format-string args)))
      (message "AssertionError: %s: %s" case text)
      (error "%s: %s" case text))))

(defun techo-own-probe--ready (ready)
  "In a child: create READY, to tell the parent the child is set."
  (write-region "" nil ready nil 'silent))

(defun techo-own-probe-hold-lock (dir ready)
  "In a child: own DIR's scope, and wait to be killed.
READY is created once that is done."
  (let ((lock (techo-own-acquire dir)))
    (when (eq (car lock) 'owner)
      (setq techo-own--lock lock)
      (techo-own-probe--ready ready)
      (sleep-for 120))))

(defun techo-own-probe-hold-both (dir tree ready)
  "In a child: own DIR's scope and TREE, and wait.
READY is created once that is done."
  (let ((both (techo-own-take dir tree)))
    (when (eq (car both) 'owner)
      (techo-own-probe--ready ready)
      (sleep-for 120))))

(defun techo-own-probe-hold-shared (dir ready)
  "In a child: read DIR's lock database in EXCLUSIVE mode, then wait.
READY is created once that is done.  The read takes a SHARED lock,
which that mode never gives back."
  (let ((db (sqlite-open (expand-file-name "lock.db" dir))))
    (sqlite-execute db "PRAGMA locking_mode=EXCLUSIVE")
    (techo-own-rows db "SELECT count(*) FROM sqlite_master")
    (techo-own-probe--ready ready)
    (sleep-for 120)))

(defun techo-own-probe-hold-wal (file ready)
  "In a child: put FILE in WAL mode under EXCLUSIVE locking, read, and wait.
READY is created once that is done."
  (let ((db (sqlite-open file)))
    (sqlite-execute db "PRAGMA locking_mode=EXCLUSIVE")
    (sqlite-execute db "PRAGMA journal_mode=WAL")
    (techo-own-rows db "SELECT count(*) FROM sqlite_master")
    (techo-own-probe--ready ready)
    (sleep-for 120)))

(defun techo-own-probe-hold-write (file ready)
  "In a child: hold a write transaction on FILE, and wait.
READY is created once that is done."
  (let ((db (sqlite-open file)))
    (sqlite-execute db "BEGIN EXCLUSIVE")
    (techo-own-probe--ready ready)
    (sleep-for 120)))

(defun techo-own-probe-bind-on-go (tree account go out ready)
  "In a child: when GO exists, bind TREE to ACCOUNT; write the result to OUT.
READY is created once the child waits for GO."
  (techo-own-probe--ready ready)
  (while (not (file-exists-p go)) (sleep-for 0.001))
  (write-region (format "%S" (techo-shell-bind tree account)) nil out nil 'silent))

(defun techo-own-probe--emacs ()
  "This Emacs's executable."
  (expand-file-name invocation-name invocation-directory))

(defun techo-own-probe--child (case root function &rest args)
  "Start a child for CASE calling FUNCTION with ARGS; wait until it is ready.
The child's ready file is in ROOT.  Return the process."
  (let ((ready (expand-file-name "ready" root))
        (deadline (+ (float-time) 30))
        proc)
    (when (file-exists-p ready) (delete-file ready))
    (setq proc (make-process
                :name "techo-own-child" :noquery t :connection-type 'pipe
                :buffer (generate-new-buffer " *techo-own-child*")
                :command (list (techo-own-probe--emacs) "-Q" "--batch" "-l" techo-own-source "--eval"
                               (prin1-to-string `(,function ,@args ,ready)))))
    (push proc techo-own-probe--children)
    (while (and (not (file-exists-p ready)) (process-live-p proc) (< (float-time) deadline))
      (accept-process-output proc 0.05))
    (techo-own-probe--assert case (file-exists-p ready) "the child never got ready: %s"
                             (with-current-buffer (process-buffer proc) (buffer-string)))
    proc))

(defun techo-own-probe--try (dir)
  "Whether a fresh child Emacs can own DIR's scope: `owner' or `refused'."
  (with-temp-buffer
    (call-process (techo-own-probe--emacs) nil t nil "-Q" "--batch" "-l" techo-own-source
                  "--eval" (prin1-to-string `(princ (car (techo-own-acquire ,dir)))))
    (intern (string-trim (buffer-string)))))

(defun techo-own-probe--kill (proc)
  "SIGKILL PROC and wait until it is gone."
  (when (process-live-p proc)
    (signal-process proc 9))
  (while (process-live-p proc)
    (accept-process-output proc 0.05)))

(defmacro techo-own-probe--case (name &rest body)
  "Run BODY as case NAME in a fresh directory bound to `root'."
  (declare (indent 1))
  `(let ((root (make-temp-file "techo-own-" t))
         (techo-own--lock nil)
         (techo-own--store nil)
         (techo-own--pending nil)
         (techo-own--tree-locks nil))
     (unwind-protect
         (progn ,@body (princ (format "PASS %s\n" ',name)))
       (mapc #'techo-own-probe--kill techo-own-probe--children)
       (setq techo-own-probe--children nil)
       (dolist (pair techo-own--tree-locks) (techo-own-release (cdr pair)))
       (dolist (name (copy-sequence techo-own--guarded)) (techo-own--guard-remove name))
       (delete-directory root t))))

(defun techo-own-probe--elapsed (thunk)
  "Call THUNK; return (SECONDS . RESULT-OR-ERROR)."
  (let* ((start (float-time))
         (result (condition-case err (funcall thunk) (error (list 'signal err)))))
    (cons (- (float-time) start) result)))

;;;; Cases: the scope lock

(defun techo-own-probe-lock ()
  "The lock refuses a second owner at once, and SIGKILL frees it."
  (techo-own-probe--case second-owner-refused-then-freed-by-sigkill
    (let* ((scope (expand-file-name "scope" root))
           (owner (techo-own-probe--child 'refused root 'techo-own-probe-hold-lock scope))
           (try (techo-own-probe--elapsed (lambda () (techo-own-acquire scope)))))
      (techo-own-probe--assert 'refused (equal (cdr try) '(refused)) "a second owner got %S" (cdr try))
      (techo-own-probe--assert 'refused (< (car try) 0.5) "the refusal took %.3f s" (car try))
      (techo-own-probe--assert 'refused (equal (techo-own-acquire scope) '(refused))
                               "a second try in the same process was not refused")
      (techo-own-probe--kill owner)
      (let ((lock (techo-own-acquire scope)))
        (techo-own-probe--assert 'freed (eq (car lock) 'owner) "after SIGKILL the lock is still held")
        (techo-own-release lock))))
  (techo-own-probe--case refused-attempt-holds-nothing
    (let* ((scope (expand-file-name "scope" root))
           (owner (techo-own-probe--child 'residue root 'techo-own-probe-hold-lock scope))
           (left (sqlite-open (expand-file-name "lock.db" scope))))
      (sqlite-execute left "PRAGMA locking_mode=EXCLUSIVE")
      (techo-own-probe--assert 'residue (condition-case nil (progn (sqlite-execute left "BEGIN EXCLUSIVE") nil)
                                          (sqlite-locked-error t))
                               "the owner did not refuse a BEGIN EXCLUSIVE")
      (techo-own-probe--kill owner)
      (let ((lock (techo-own-acquire scope)))
        (techo-own-probe--assert 'residue (eq (car lock) 'owner)
                                 "a refused connection left open still blocks the lock")
        (techo-own-release lock))
      (sqlite-close left)))
  (techo-own-probe--case same-process-second-connection-refused
    (let* ((scope (expand-file-name "scope" root))
           (lock (techo-own-acquire scope)))
      (techo-own-probe--assert 'same-process (eq (car lock) 'owner) "the first acquire failed: %S" lock)
      (let ((second (sqlite-open (expand-file-name "lock.db" scope))))
        (techo-own-probe--assert 'same-process (condition-case nil
                                                   (progn (sqlite-execute second "BEGIN EXCLUSIVE") nil)
                                                 (sqlite-locked-error t))
                                 "a second connection in the owning process got the lock")
        (sqlite-close second))
      (techo-own-probe--assert 'same-process (equal (condition-case err (techo-own-acquire scope)
                                                      (error (list 'signal (car err))))
                                                    '(refused))
                               "a second acquire in the owning process was not refused")
      (techo-own-probe--assert 'same-process (eq (techo-own-probe--try scope) 'refused)
                               "closing a second connection in the owner freed the lock")
      (techo-own-release lock)
      (let ((again (techo-own-acquire scope)))
        (techo-own-probe--assert 'same-process (eq (car again) 'owner) "release did not free the lock")
        (techo-own-release again))))
  (techo-own-probe--case corrupt-lock-file-is-an-error-not-a-refusal
    (let ((scope (expand-file-name "scope" root)))
      (make-directory scope)
      (with-temp-file (expand-file-name "lock.db" scope)
        (insert (make-string 4096 ?x)))
      (let ((result (condition-case err (techo-own-acquire scope) (error (list 'signal (car err))))))
        (techo-own-probe--assert 'corrupt (eq (car result) 'signal)
                                 "a lock file that is no database read as %S" result))))
  (techo-own-probe--case scope-directory-is-private
    (let* ((scope (expand-file-name "data/scopes/a" root))
           (lock (techo-own-acquire scope)))
      (techo-own-probe--assert 'private (= (file-modes scope) #o700)
                               "the scope directory's mode is %o" (file-modes scope))
      (techo-own-release lock))))

(defun techo-own-probe-stray ()
  "An open of the lock file in the owner frees the lock: refused, or noticed."
  (techo-own-probe--case stray-open-is-refused
    (let* ((scope (expand-file-name "scope" root))
           (file (expand-file-name "lock.db" scope))
           (lock (techo-own-acquire scope)))
      (dolist (try (list (lambda () (with-temp-buffer (insert-file-contents file)))
                         (lambda () (with-temp-buffer (insert-file-contents-literally file)))
                         (lambda () (copy-file file (expand-file-name "copy.db" root)))
                         (lambda () (kill-buffer (find-file-noselect file t t)))
                         (lambda () (delete-file file))
                         (lambda () (rename-file file (expand-file-name "moved.db" root)))))
        (let ((err (condition-case err (progn (funcall try) nil) (error err))))
          (techo-own-probe--assert 'guard (eq (car err) 'techo-own-guarded)
                                   "a stray open was not refused: %S" err)))
      (techo-own-probe--assert 'guard (eq (techo-own-probe--try scope) 'refused)
                               "a refused open still freed the lock")
      (techo-own-probe--assert 'guard (techo-own-held-p lock) "the owner thinks it lost the lock")
      (techo-own-release lock)
      (techo-own-probe--assert 'guard (null (assoc (concat "\\`" (regexp-quote file) "\\'")
                                                   file-name-handler-alist))
                               "release left the guard in place")))
  (techo-own-probe--case stray-close-is-noticed
    (let* ((scope (expand-file-name "scope" root))
           (file (expand-file-name "lock.db" scope))
           (lock (techo-own-acquire scope)))
      (let ((inhibit-file-name-handlers '(techo-own--guard))
            (inhibit-file-name-operation 'insert-file-contents))
        (with-temp-buffer (insert-file-contents-literally file)))
      (techo-own-probe--child 'stray root 'techo-own-probe-hold-lock scope)
      (techo-own-probe--assert 'stray (not (techo-own-held-p lock))
                               "the owner did not notice a second owner's token")
      (techo-own-release lock)))
  (techo-own-probe--case call-process-infile-is-noticed
    (let* ((scope (expand-file-name "scope" root))
           (file (expand-file-name "lock.db" scope))
           (lock (techo-own-acquire scope)))
      (call-process "true" file nil nil)
      (techo-own-probe--assert 'infile (eq (techo-own-probe--try scope) 'owner)
                               "call-process's INFILE no longer frees the lock; revisit the rule")
      (techo-own-probe--child 'infile root 'techo-own-probe-hold-lock scope)
      (techo-own-probe--assert 'infile (not (techo-own-held-p lock))
                               "the owner did not notice a second owner")
      (techo-own-release lock)))
  (techo-own-probe--case another-process-reading-keeps-the-lock
    (let* ((scope (expand-file-name "scope" root))
           (lock (techo-own-acquire scope)))
      (call-process "cat" nil nil nil (expand-file-name "lock.db" scope))
      (techo-own-probe--assert 'cat (eq (techo-own-probe--try scope) 'refused)
                               "another process reading the file freed the lock")
      (techo-own-probe--assert 'cat (techo-own-held-p lock) "the owner thinks it lost the lock")
      (techo-own-release lock)))
  (techo-own-probe--case file-replaced-while-opening-is-not-owned
    (let* ((scope (expand-file-name "scope" root))
           (calls 0) lock)
      (make-directory scope)
      (advice-add 'techo-own--identity :before
                  (lambda (file)
                    (when (= (cl-incf calls) 2)
                      (delete-file file)
                      (techo-own-probe--child 'window root 'techo-own-probe-hold-lock scope)))
                  '((name . window)))
      (unwind-protect (setq lock (techo-own-acquire scope))
        (advice-remove 'techo-own--identity 'window))
      (techo-own-probe--assert 'window (equal lock '(refused))
                               "a file replaced while it was being locked was taken: %S" (car lock))
      (techo-own-release lock))))

(defun techo-own-probe-lock-modes ()
  "Show why the acquire's first statement takes the lock."
  (techo-own-probe--case reader-first-blocks-the-lock
    (let* ((scope (expand-file-name "scope" root))
           (reader (progn (make-directory scope)
                          (techo-own-probe--child 'reader root 'techo-own-probe-hold-shared scope))))
      (techo-own-probe--assert 'reader (equal (techo-own-acquire scope) '(refused))
                               "a SHARED holder in EXCLUSIVE mode did not block the lock")
      (techo-own-probe--kill reader)
      (let ((lock (techo-own-acquire scope)))
        (techo-own-probe--assert 'reader (eq (car lock) 'owner) "the lock is held after the reader died")
        (techo-own-release lock))))
  (techo-own-probe--case wal-read-takes-the-exclusive-lock
    (let* ((file (expand-file-name "wal.db" root))
           (holder (techo-own-probe--child 'wal root 'techo-own-probe-hold-wal file))
           (db (sqlite-open file)))
      (techo-own-probe--assert 'wal (condition-case err (progn (techo-own-rows db "SELECT count(*) FROM sqlite_master") nil)
                                     (error (techo-own--busy-p err)))
                               "a read was let past a WAL reader in EXCLUSIVE mode")
      (techo-own-probe--assert 'wal (not (file-exists-p (concat file "-shm")))
                               "EXCLUSIVE WAL made a shared-memory file")
      (sqlite-close db)
      (techo-own-probe--kill holder))))

(defun techo-own-probe-lock-file ()
  "A lock file deleted under its owner admits a second owner; the owner sees it."
  (techo-own-probe--case lock-file-replaced-is-noticed
    (let* ((scope (expand-file-name "scope" root))
           (lock (techo-own-acquire scope)))
      (techo-own-probe--assert 'replaced (and (eq (car lock) 'owner) (techo-own-held-p lock))
                               "the owner does not see its own lock")
      (let ((inhibit-file-name-handlers '(techo-own--guard))
            (inhibit-file-name-operation 'delete-file))
        (delete-file (expand-file-name "lock.db" scope)))
      (techo-own-probe--child 'replaced root 'techo-own-probe-hold-lock scope)
      (techo-own-probe--assert 'replaced (not (techo-own-held-p lock))
                               "the owner did not notice its lock file was replaced")
      (techo-own-release lock))))

;;;; Cases: the tree lock and the store's tree

(defun techo-own-probe-tree ()
  "One owner per tree, whatever the data directory; the tree lock writes nothing."
  (techo-own-probe--case one-owner-per-tree
    (let* ((tree (expand-file-name "org/techo" root)))
      (make-directory tree t)
      (techo-own-probe--child 'tree root 'techo-own-probe-hold-both
                              (expand-file-name "share1/techo/scopes/a" root) tree)
      (let ((second (techo-own-take (expand-file-name "share2/techo/scopes/a" root) tree)))
        (techo-own-probe--assert 'tree (equal second '(refused tree))
                                 "a second data directory owned the same tree: %S" (car second)))
      (techo-own-probe--assert 'tree (eq (techo-own-probe--try (expand-file-name "share2/techo/scopes/a" root))
                                         'owner)
                               "refusing the tree left the second scope lock held")
      (techo-own-probe--assert 'tree (eq (techo-own-bind tree "0193a5c0-7b1e-7000-8000-00000000000a")
                                         'tree-owned-elsewhere)
                               "this Emacs bound a tree another Emacs owns")))
  (techo-own-probe--case tree-lock-writes-nothing
    (let* ((tree (expand-file-name "techo" root))
           (file (expand-file-name ".techo-lock" tree)))
      (make-directory tree)
      (let ((lock (techo-own-acquire-tree tree)))
        (techo-own-release lock))
      (let ((before (file-attributes file)))
        (sleep-for 0.02)
        (let ((lock (techo-own-acquire-tree tree)))
          (techo-own-probe--assert 'quiet (eq (car lock) 'owner) "the tree lock was not taken")
          (techo-own-release lock))
        (let ((after (file-attributes file)))
          (techo-own-probe--assert 'quiet (and (= 0 (file-attribute-size after))
                                               (equal (file-attribute-modification-time before)
                                                      (file-attribute-modification-time after)))
                                   "the tree lock wrote its file: size %d" (file-attribute-size after))
          (techo-own-probe--assert 'quiet (equal (directory-files tree nil "techo") '(".techo-lock"))
                                   "the tree lock left %S" (directory-files tree nil "techo"))))))
  (techo-own-probe--case second-tree-is-refused
    (let* ((one (expand-file-name "org/techo" root))
           (two (expand-file-name "backup/techo" root))
           (data (expand-file-name "data" root)))
      (make-directory one t) (make-directory two t) (make-directory data)
      (sqlite-close (techo-own-open-store data one))
      (let ((other (techo-own-open-store data two)))
        (techo-own-probe--assert 'second-tree (eq (car-safe other) 'other-tree)
                                 "a second tree opened the store: %S" other))
      (sqlite-close (techo-own-open-store data one))
      (sqlite-close (techo-own-open-store data two t))
      (techo-own-probe--assert 'second-tree (eq (car-safe (techo-own-open-store data one)) 'other-tree)
                               "adopting did not move the store to the second tree"))))

;;;; Cases: the store

(defun techo-own-probe-busy ()
  "Check the store's busy timeout and what a busy or broken read does."
  (techo-own-probe--case busy-timeout-is-bounded
    (let ((store (techo-own-open-store root)))
      (techo-own-probe--assert 'full (equal (caar (sqlite-execute store "PRAGMA synchronous")) 2)
                               "the store does not sync fully")
      (techo-own-probe--child 'bounded root 'techo-own-probe-hold-write (expand-file-name "store.db" root))
      (let* ((fired nil)
             (timer (run-with-timer 0.02 nil (lambda () (setq fired (float-time)))))
             (start (float-time))
             (try (techo-own-probe--elapsed
                   (lambda () (sqlite-execute store "INSERT INTO saved VALUES ('a', 'b')"))))
             (end (+ start (car try))))
        (sit-for 0.1)
        (cancel-timer timer)
        (techo-own-probe--assert 'bounded (and (eq (car (cdr try)) 'signal)
                                               (techo-own--busy-p (cadr (cdr try))))
                                 "the write under a lock did not fail busy: %S" (cdr try))
        (techo-own-probe--assert 'bounded (>= (car try) 0.1)
                                 "gave up after %.3f s, before the 100 ms busy timeout" (car try))
        (techo-own-probe--assert 'bounded (< (car try) 1.0) "waited %.3f s" (car try))
        (techo-own-probe--assert 'bounded (and fired (>= fired end))
                                 "a timer ran during the busy wait, or never ran"))
      (let* ((plain (sqlite-open (expand-file-name "store.db" root)))
             (try (techo-own-probe--elapsed
                   (lambda () (sqlite-execute plain "INSERT INTO saved VALUES ('c', 'd')")))))
        (techo-own-probe--assert 'default (equal (caar (sqlite-execute plain "PRAGMA busy_timeout")) 0)
                                 "the default busy timeout is not 0")
        (techo-own-probe--assert 'default (and (eq (car (cdr try)) 'signal) (< (car try) 0.05))
                                 "the default did not fail at once: %S after %.3f s" (cdr try) (car try))
        (sqlite-execute plain "PRAGMA busy_timeout=abc")
        (techo-own-probe--assert 'malformed (equal (caar (sqlite-execute plain "PRAGMA busy_timeout")) 0)
                                 "a malformed busy timeout did not become 0")
        (techo-own-probe--assert 'malformed (condition-case nil (progn (techo-own--set plain "busy_timeout" "abc") nil)
                                              (error t))
                                 "setting a malformed pragma did not signal")
        (sqlite-close plain))
      (sqlite-close store)))
  (techo-own-probe--case busy-reads-signal-only-through-the-helper
    (let* ((file (expand-file-name "rollback.db" root))
           (db (sqlite-open file)))
      (sqlite-execute db "CREATE TABLE t (x)")
      (sqlite-execute db "INSERT INTO t VALUES (1), (2), (3)")
      (techo-own-probe--assert 'select (equal (sqlite-execute db "SELECT x FROM t WHERE x > 9") 3)
                               "sqlite-execute no longer returns a change count for no rows")
      (techo-own-probe--assert 'select (equal (techo-own-rows db "SELECT x FROM t WHERE x > 9") nil)
                               "an empty query read as rows")
      (techo-own-probe--child 'select root 'techo-own-probe-hold-write file)
      (techo-own-probe--assert 'select (equal (sqlite-select db "SELECT x FROM t") nil)
                               "sqlite-select no longer hides a busy step; revisit the rule")
      (techo-own-probe--assert 'select (condition-case err (progn (techo-own-rows db "SELECT x FROM t") nil)
                                         (error (techo-own--busy-p err)))
                               "the read helper did not signal a busy database")
      (let* ((fresh (sqlite-open file))
             (err (condition-case err (progn (sqlite-select fresh "SELECT x FROM t") nil) (error err))))
        (techo-own-probe--assert 'select (eq (car err) 'sqlite-error)
                                 "a fresh connection's busy select signalled %S" err)
        (techo-own-probe--assert 'select (techo-own--busy-p err)
                                 "a busy `sqlite-error' was not read as busy: %S" err)
        (techo-own-probe--assert 'select (null (sqlite-select fresh "BEGIN EXCLUSIVE"))
                                 "sqlite-select of BEGIN EXCLUSIVE returned something")
        (techo-own-probe--assert 'select (condition-case nil (progn (sqlite-execute fresh "COMMIT") nil)
                                           (sqlite-error t))
                                 "sqlite-select of BEGIN EXCLUSIVE began a transaction")
        (sqlite-close fresh))
      (sqlite-close db)))
  (techo-own-probe--case broken-page-signals-through-the-helper
    (let ((file (expand-file-name "store.db" root)))
      (let ((db (sqlite-open file)))
        (sqlite-execute db "PRAGMA page_size=1024")
        (sqlite-execute db "CREATE TABLE t (id INTEGER PRIMARY KEY, pad TEXT)")
        (dotimes (i 200) (sqlite-execute db "INSERT INTO t VALUES (?, ?)" (list i (make-string 300 ?x))))
        (sqlite-close db))
      (let* ((size (file-attribute-size (file-attributes file))) (page 1024))
        (with-temp-buffer
          (set-buffer-multibyte nil)
          (insert-file-contents-literally file)
          (goto-char (1+ (- size (* 3 page))))
          (delete-char page)
          (insert (make-string page #xff))
          (let ((coding-system-for-write 'no-conversion))
            (write-region nil nil file nil 'silent))))
      (let ((db (sqlite-open file)))
        (techo-own-probe--assert 'partial (< 0 (length (sqlite-execute db "SELECT id FROM t")) 200)
                                 "sqlite-execute no longer returns the rows before a failing step")
        (techo-own-probe--assert 'partial (condition-case nil (progn (techo-own-rows db "SELECT id FROM t") nil)
                                            (sqlite-error t))
                                 "the read helper returned rows past a failing step")
        (sqlite-close db))))
  (techo-own-probe--case wal-store-reads-past-a-writer
    (let ((store (techo-own-open-store root)))
      (sqlite-execute store "INSERT INTO saved VALUES ('a', 'b')")
      (techo-own-probe--child 'wal-store root 'techo-own-probe-hold-write (expand-file-name "store.db" root))
      (let ((rows (condition-case err (techo-own-rows store "SELECT file FROM saved") (error err))))
        (techo-own-probe--assert 'wal-store (equal rows '(("a")))
                                 "a WAL reader was blocked by a writer: %S" rows))
      (sqlite-close store))))

;;;; Cases: the save hook

(defun techo-own-probe--save (root hooks)
  "Edit and save ROOT's note.org with HOOKS; return (ERROR SECONDS USER-RAN)."
  (let* ((file (expand-file-name "note.org" root))
         (user-ran nil)
         (make-backup-files nil)
         (create-lockfiles nil)
         (buffer (let ((auto-mode-alist nil)) (find-file-noselect file)))
         start error)
    (unwind-protect
        (with-current-buffer buffer
          (goto-char (point-max))
          (insert "edit\n")
          (setq-local after-save-hook (append hooks (list (lambda () (setq user-ran t)))))
          (setq start (float-time))
          (setq error (condition-case err (progn (save-buffer) nil) ((debug error quit) err)))
          (list error (- (float-time) start) user-ran))
      (with-current-buffer buffer (set-buffer-modified-p nil))
      (kill-buffer buffer))))

(defun techo-own-probe-save-hook ()
  "Check that nothing fails a save, and that a non-owner touches nothing."
  (techo-own-probe--case busy-store-never-fails-a-save
    (let ((file (expand-file-name "note.org" root)))
      (with-temp-file file (insert "* Note\n"))
      (setq techo-own--lock (techo-own-acquire (expand-file-name "scope" root))
            techo-own--store (techo-own-open-store root))
      (let ((holder (techo-own-probe--child 'save root 'techo-own-probe-hold-write
                                            (expand-file-name "store.db" root))))
        (pcase-let ((`(,error ,seconds ,user-ran) (techo-own-probe--save root '(techo-own-after-save))))
          (techo-own-probe--assert 'guarded (null error) "the save failed: %S" error)
          (techo-own-probe--assert 'guarded user-ran "the user's later hook did not run")
          (techo-own-probe--assert 'guarded (< seconds 1.0) "the save took %.3f s" seconds)
          (techo-own-probe--assert 'guarded (string-search "edit" (with-temp-buffer
                                                                   (insert-file-contents file)
                                                                   (buffer-string)))
                                   "the edit is not on disk")
          (techo-own-probe--assert 'guarded (equal techo-own--pending (list file))
                                   "the busy file is not pending: %S" techo-own--pending))
        (techo-own-retry-pending)
        (techo-own-probe--assert 'still-busy (equal techo-own--pending (list file))
                                 "a retry that failed again dropped the file: %S" techo-own--pending)
        (pcase-let ((`(,error ,_seconds ,user-ran) (techo-own-probe--save root '(techo-own-after-save-unguarded))))
          (techo-own-probe--assert 'unguarded (and error (techo-own--busy-p error))
                                   "without the guard the error did not reach the save: %S" error)
          (techo-own-probe--assert 'unguarded (not user-ran)
                                   "without the guard the user's later hook still ran"))
        (techo-own-probe--kill holder)
        (techo-own-retry-pending)
        (techo-own-probe--assert 'retried (null techo-own--pending) "the retry left %S" techo-own--pending)
        (techo-own-probe--assert 'retried
                                 (equal (techo-own-rows techo-own--store "SELECT text FROM saved WHERE file = ?"
                                                        (list file))
                                        '(("* Note\nedit\nedit\n")))
                                 "the retry did not index the saved text"))
      (sqlite-close techo-own--store)
      (techo-own-release techo-own--lock)))
  (techo-own-probe--case a-free-store-indexes-at-once
    (let ((file (expand-file-name "note.org" root)))
      (with-temp-file file (insert "* Note\n"))
      (setq techo-own--lock (techo-own-acquire (expand-file-name "scope" root))
            techo-own--store (techo-own-open-store root))
      (pcase-let ((`(,error ,_seconds ,user-ran) (techo-own-probe--save root '(techo-own-after-save))))
        (techo-own-probe--assert 'free (and (null error) user-ran) "the save failed: %S" error))
      (techo-own-probe--assert 'free (null techo-own--pending) "an indexed file stayed pending: %S"
                               techo-own--pending)
      (techo-own-probe--assert 'free (equal (techo-own-rows techo-own--store "SELECT file FROM saved")
                                            (list (list file)))
                               "the save was not indexed")
      (sqlite-close techo-own--store)
      (techo-own-release techo-own--lock)))
  (techo-own-probe--case a-throw-leaves-the-file-pending
    (let ((file (expand-file-name "note.org" root)))
      (with-temp-file file (insert "* Note\n"))
      (setq techo-own--lock (techo-own-acquire (expand-file-name "scope" root))
            techo-own--store (techo-own-open-store root))
      (cl-letf (((symbol-function 'techo-own--index)
                 (lambda (_file) (throw 'techo-own-probe-away 'thrown))))
        (catch 'techo-own-probe-away (techo-own-probe--save root '(techo-own-after-save))))
      (techo-own-probe--assert 'throw (equal techo-own--pending (list file))
                               "a throw out of the index left the file not pending: %S" techo-own--pending)
      (sqlite-close techo-own--store)
      (techo-own-release techo-own--lock)))
  (techo-own-probe--case a-quit-never-leaves-the-save-hook
    (let ((file (expand-file-name "note.org" root)))
      (with-temp-file file (insert "* Note\n"))
      (setq techo-own--lock (techo-own-acquire (expand-file-name "scope" root))
            techo-own--store (techo-own-open-store root))
      (cl-letf (((symbol-function 'techo-own--index) (lambda (_file) (signal 'quit nil))))
        (pcase-let ((`(,error ,_seconds ,user-ran) (techo-own-probe--save root '(techo-own-after-save))))
          (techo-own-probe--assert 'quit (null error) "a quit left the hook: %S" error)
          (techo-own-probe--assert 'quit user-ran "the user's later hook did not run")
          (techo-own-probe--assert 'quit (equal techo-own--pending (list file))
                                   "the quit file is not pending: %S" techo-own--pending)))
      (sqlite-close techo-own--store)
      (techo-own-release techo-own--lock)))
  (techo-own-probe--case a-lost-lock-writes-nothing
    (let ((scope (expand-file-name "scope" root)))
      (with-temp-file (expand-file-name "note.org" root) (insert "* Note\n"))
      (setq techo-own--lock (techo-own-acquire scope)
            techo-own--store (techo-own-open-store scope))
      (let ((inhibit-file-name-handlers '(techo-own--guard))
            (inhibit-file-name-operation 'delete-file))
        (delete-file (expand-file-name "lock.db" scope)))
      (techo-own-probe--child 'lost root 'techo-own-probe-hold-lock scope)
      (pcase-let ((`(,error ,_seconds ,user-ran) (techo-own-probe--save root '(techo-own-after-save))))
        (techo-own-probe--assert 'lost (and (null error) user-ran) "the save failed: %S" error))
      (techo-own-probe--assert 'lost (null (techo-own-rows techo-own--store "SELECT file FROM saved"))
                               "a writer that lost its lock wrote the store")
      (sqlite-close techo-own--store)
      (techo-own-release techo-own--lock)))
  (techo-own-probe--case non-owner-save-touches-nothing
    (let ((calls 0))
      (with-temp-file (expand-file-name "note.org" root) (insert "* Note\n"))
      (cl-letf* ((open (symbol-function 'sqlite-open))
                 ((symbol-function 'sqlite-open) (lambda (&rest args) (cl-incf calls) (apply open args)))
                 (execute (symbol-function 'sqlite-execute))
                 ((symbol-function 'sqlite-execute) (lambda (&rest args) (cl-incf calls) (apply execute args))))
        (pcase-let ((`(,error ,_seconds ,user-ran) (techo-own-probe--save root '(techo-own-after-save))))
          (techo-own-probe--assert 'non-owner (null error) "the save failed: %S" error)
          (techo-own-probe--assert 'non-owner user-ran "the user's hook did not run")))
      (techo-own-probe--assert 'non-owner (= calls 0) "a non-owner's save made %d SQLite calls" calls)
      (techo-own-probe--assert 'non-owner (null techo-own--pending) "a non-owner recorded %S" techo-own--pending))))

;;;; Cases: the marker

(defun techo-own-probe-marker ()
  "The tree's marker is created once; of many binders, one wins."
  (techo-own-probe--case marker-binds-a-tree-once
    (let ((a "0193a5c0-7b1e-7000-8000-00000000000a")
          (b "0193a5c0-7b1e-7000-8000-00000000000b"))
      (techo-own-probe--assert 'marker (eq (techo-own-bind root a) 'bound) "the first bind failed")
      (techo-own-probe--assert 'marker (eq (techo-own-bind root a) 'bound) "binding the same account again failed")
      (techo-own-probe--assert 'marker (equal (techo-own-bind root b) a)
                               "a second account bound the tree")))
  (techo-own-probe--case bind-race-has-one-winner
    (let* ((tree (expand-file-name "techo" root))
           (go (expand-file-name "go" root))
           (accounts (cl-loop for i below 6
                              collect (format "0193a5c0-7b1e-7000-8000-%012d" i))))
      (make-directory tree)
      (cl-loop for account in accounts for i from 0
               do (techo-own-probe--child 'race root 'techo-own-probe-bind-on-go tree account go
                                          (expand-file-name (format "out%d" i) root)))
      (write-region "" nil go nil 'silent)
      (let ((deadline (+ (float-time) 20)))
        (while (and (< (length (directory-files root nil "\\`out")) (length accounts))
                    (< (float-time) deadline))
          (sleep-for 0.02)))
      (let* ((results (mapcar (lambda (f) (with-temp-buffer
                                            (insert-file-contents (expand-file-name f root))
                                            (car (read-from-string (buffer-string)))))
                              (directory-files root nil "\\`out")))
             (winners (cl-count '(bound) results :test #'equal))
             (named (cadr (techo-shell-read-marker tree))))
        (techo-own-probe--assert 'race (= winners 1) "%d binders won: %S" winners results)
        (techo-own-probe--assert 'race (cl-every (lambda (r) (member r (list '(bound) (list 'bind-refused named))))
                                                 results)
                                 "a loser read something but the winner's account: %S" results)))))

(defun techo-probe-owner-lock ()
  "Run every case; exit non-zero on the first failure."
  (unless (sqlite-available-p) (error "This Emacs needs built-in SQLite"))
  (techo-own-probe-lock)
  (techo-own-probe-stray)
  (techo-own-probe-lock-modes)
  (techo-own-probe-lock-file)
  (techo-own-probe-tree)
  (techo-own-probe-busy)
  (techo-own-probe-save-hook)
  (techo-own-probe-marker)
  (princ (format "probe-owner-lock: passed on Emacs %s, SQLite %s\n" emacs-version (sqlite-version))))

(provide 'probe-owner-lock)

;;; probe-owner-lock.el ends here
