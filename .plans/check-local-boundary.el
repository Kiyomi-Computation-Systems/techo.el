;;; check-local-boundary.el --- Local boundary specifications -*- lexical-binding: t; -*-

;; This file is not part of GNU Emacs.

;;; Commentary:

;; Slice 0i of M0 (.plans/local-boundary.md).  Each review experiment
;; for the local boundary that is not about the incoming write is a
;; case here; the incoming ones are in check-incoming-writes.el.

;;; Code:

(require 'ert)

(defconst techo-lb-test-directory (file-name-directory (or load-file-name buffer-file-name))
  "The directory holding the prototypes under test.")

(load (expand-file-name "local-boundary.el" techo-lb-test-directory) nil t)
(load (expand-file-name "probe-save-recovery.el" techo-lb-test-directory) nil t)
(load (expand-file-name "probe-task-promotion.el" techo-lb-test-directory) nil t)

(defvar techo-promo-capture-file)

(defmacro techo-lb-test-in-dir (&rest body)
  "Run BODY with `dir' a fresh directory; remove it and its buffers afterwards.
A buffer left visiting a file in it fails the test: it keeps the deleted
file's number, which ext4 gives to a later test's file, and
`techo-lb-buffers' then finds it by that number.  A `/:' name is
unquoted first, since `file-truename' keeps the prefix."
  (declare (indent 0))
  `(let ((dir (file-name-as-directory (make-temp-file "techo-lb-" t))))
     (unwind-protect
         (progn ,@body)
       (dolist (buffer (buffer-list))
         (when (and (buffer-file-name buffer)
                    (string-prefix-p (file-truename dir)
                                     (file-truename (file-name-unquote (buffer-file-name buffer)))))
           (with-current-buffer buffer (set-buffer-modified-p nil))
           (kill-buffer buffer)))
       (delete-directory dir t)
       (let ((left nil))
         (dolist (buffer (buffer-list))
           (when (string-search (file-name-nondirectory (directory-file-name dir))
                                (or (buffer-file-name buffer) ""))
             (push (buffer-file-name buffer) left)
             (with-current-buffer buffer (set-buffer-modified-p nil))
             (kill-buffer buffer)))
         (when left
           (error "Buffers were left visiting %S" left))))))

(defun techo-lb-test-put (file text)
  "Write TEXT to FILE as UTF-8, outside any buffer."
  (let ((coding-system-for-write 'utf-8-unix))
    (write-region text nil file nil 'silent)))

(defun techo-lb-test-bytes (file)
  "FILE's bytes."
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (insert-file-contents-literally file)
    (buffer-string)))

(defun techo-lb-test-note (id body)
  "A fixture Note file with ID and BODY."
  (concat ":PROPERTIES:\n:ID: " id "\n:TECHO_KIND: note\n:END:\n#+title: Study\n\n" body))

(defconst techo-lb-test-account "0193e000-0000-7000-8000-00000000000a"
  "The account the fixture trees are bound to.")

;;;; L1: one transaction wrapper

(ert-deftest techo-lb-nested-transaction-signals-and-rolls-back ()
  ;; L1, the review's exp-sql3.el S1: a transaction opened inside
  ;; another (a save-hook indexer, say), then the outer one fails.
  ;; `with-sqlite-transaction' let the inner COMMIT commit the outer
  ;; work: rows 1, 2 and 3 stayed.
  (techo-lb-test-in-dir
    (let ((db (techo-lb-open-store (expand-file-name "t.db" dir))) inner)
      (unwind-protect
          (progn
            (sqlite-execute db "CREATE TABLE t(x)")
            (should (equal (list (condition-case err
                                     (techo-lb-transaction db
                                       (sqlite-execute db "INSERT INTO t VALUES (1)")
                                       (condition-case err
                                           (techo-lb-transaction db
                                             (sqlite-execute db "INSERT INTO t VALUES (2)"))
                                         (error (setq inner (car err))))
                                       (sqlite-execute db "INSERT INTO t VALUES (3)")
                                       (error "The outer step fails"))
                                   (error (cadr err)))
                                 inner (techo-lb-rows db "SELECT x FROM t"))
                           '("The outer step fails" techo-lb-nested nil))))
        (sqlite-close db)))))

(ert-deftest techo-lb-failed-begin-runs-nothing ()
  ;; L1, exp-sql3.el's second line: BEGIN inside an open transaction
  ;; returns nil, with no signal.  A wrapper that ignores it runs its body
  ;; in a transaction it does not own, and its COMMIT commits that.
  (techo-lb-test-in-dir
    (let ((db (techo-lb-open-store (expand-file-name "t.db" dir))) (ran nil))
      (unwind-protect
          (progn
            (sqlite-execute db "CREATE TABLE t(x)")
            (sqlite-execute db "BEGIN")
            (sqlite-execute db "INSERT INTO t VALUES (1)")
            (should (equal (list (condition-case err (techo-lb-transaction db (setq ran t)) (error (car err)))
                                 ran
                                 (progn (ignore-errors (sqlite-execute db "ROLLBACK"))
                                        (techo-lb-rows db "SELECT x FROM t")))
                           '(techo-lb-transaction-failed nil nil))))
        (sqlite-close db)))))

(ert-deftest techo-lb-failed-commit-signals-and-rolls-back ()
  ;; L1: COMMIT can fail, here on a deferred foreign key, and
  ;; `sqlite-commit' then returns nil.  Emacs's wrapper rolled back and
  ;; returned as though it had committed.
  (techo-lb-test-in-dir
    (let ((db (techo-lb-open-store (expand-file-name "t.db" dir))))
      (unwind-protect
          (progn
            (sqlite-execute db "PRAGMA foreign_keys=ON")
            (sqlite-execute db "CREATE TABLE p(id INTEGER PRIMARY KEY)")
            (sqlite-execute db "CREATE TABLE c(pid INTEGER REFERENCES p(id) DEFERRABLE INITIALLY DEFERRED)")
            (should (equal (list (condition-case err
                                     (techo-lb-transaction db
                                       (sqlite-execute db "INSERT INTO c VALUES (5)")
                                       'done)
                                   (error (car err)))
                                 (techo-lb-rows db "SELECT pid FROM c"))
                           '(techo-lb-transaction-failed nil))))
        (sqlite-close db)))))

(ert-deftest techo-lb-transaction-commits-and-returns ()
  ;; L1: the ordinary case commits durably and returns the body's value;
  ;; a later transaction on the same store is no nesting.
  (techo-lb-test-in-dir
    (let* ((file (expand-file-name "t.db" dir)) (db (techo-lb-open-store file)))
      (sqlite-execute db "CREATE TABLE t(x)")
      (should (equal (list (techo-lb-transaction db (sqlite-execute db "INSERT INTO t VALUES (1)") 'one)
                           (techo-lb-transaction db (sqlite-execute db "INSERT INTO t VALUES (2)") 'two))
                     '(one two)))
      (sqlite-close db)
      (setq db (techo-lb-open-store file))
      (should (equal (techo-lb-rows db "SELECT x FROM t ORDER BY x") '((1) (2))))
      (sqlite-close db))))

(ert-deftest techo-lb-no-yield-inside-a-transaction ()
  ;; L1: a scan yields between its chunks, so a timer can run there; a
  ;; save hook's transaction would then nest.  Chunks with a transaction
  ;; open signal before the first yield; with none open they run.
  (techo-lb-test-in-dir
    (let ((db (techo-lb-open-store (expand-file-name "t.db" dir))) (yields 0))
      (unwind-protect
          (let ((techo-lb-yield-function (lambda () (setq yields (1+ yields)))))
            (should (equal (list (condition-case err
                                     (techo-lb-transaction db (techo-lb-in-chunks '(1 2 3) 2 #'length))
                                   (error (car err)))
                                 yields
                                 (car (techo-lb-in-chunks '(1 2 3) 2 #'length)) yields)
                           '(techo-lb-nested 0 (2 1) 1))))
        (sqlite-close db)))))

(ert-deftest techo-lb-no-file-write-inside-a-transaction ()
  ;; L1: no transaction is held across a save.  A worker write inside one
  ;; signals; the file keeps its text and the transaction rolls back.
  (techo-lb-test-in-dir
    (let ((db (techo-lb-open-store (expand-file-name "t.db" dir)))
          (file (expand-file-name "a.org" dir)))
      (unwind-protect
          (progn
            (techo-lb-test-put file "old\n")
            (sqlite-execute db "CREATE TABLE t(x)")
            (should (equal (list (condition-case err
                                     (techo-lb-transaction db
                                       (sqlite-execute db "INSERT INTO t VALUES (1)")
                                       (techo-lb-write-file file "new\n"))
                                   (error (car err)))
                                 (techo-lb-test-bytes file) (techo-lb-rows db "SELECT x FROM t"))
                           '(techo-lb-write-in-transaction "old\n" nil))))
        (sqlite-close db)))))

(ert-deftest techo-lb-reads-report-a-broken-page ()
  ;; The store reads through a cursor (identity.md, `reads-signal'): on a
  ;; store with one page overwritten a list read returns some rows and no
  ;; error, and the cursor signals.  A query with no rows reads as nil,
  ;; where `sqlite-execute' gives a change count.
  (techo-lb-test-in-dir
    (let ((file (expand-file-name "t.db" dir)))
      (let ((db (sqlite-open file)))
        (sqlite-execute db "PRAGMA page_size=1024")
        (sqlite-execute db "CREATE TABLE t (id INTEGER PRIMARY KEY, pad TEXT)")
        (dotimes (i 200) (sqlite-execute db "INSERT INTO t VALUES (?, ?)" (list i (make-string 300 ?x))))
        (should (equal (list (techo-lb-rows db "SELECT id FROM t WHERE id > 999")
                             (sqlite-execute db "SELECT id FROM t WHERE id > 999"))
                       '(nil 1)))
        (sqlite-close db))
      (let ((size (file-attribute-size (file-attributes file))))
        (with-temp-buffer
          (set-buffer-multibyte nil)
          (insert-file-contents-literally file)
          (goto-char (1+ (- size (* 3 1024))))
          (delete-char 1024)
          (insert (make-string 1024 #xff))
          (let ((coding-system-for-write 'no-conversion))
            (write-region nil nil file nil 'silent))))
      (let ((db (sqlite-open file)))
        (should (equal (list (< 0 (length (sqlite-select db "SELECT id FROM t")) 200)
                             (condition-case err (length (techo-lb-rows db "SELECT id FROM t"))
                               (sqlite-error (car err))))
                       '(t sqlite-error)))
        (sqlite-close db)))))

(defconst techo-lb-test-prototypes
  '("local-boundary.el" "incoming-write.el" "probe-save-recovery.el"
    "probe-task-promotion.el" "probe-promotion-hooks.el")
  "The prototypes whose store and buffer paths the rules below cover.")

(defun techo-lb-test-symbols (form)
  "Every symbol FORM holds, in any position: called, quoted, sharp-quoted, in a vector."
  (let (out)
    (cl-labels ((walk (x) (cond ((symbolp x) (push x out))
                                ((consp x) (walk (car x)) (walk (cdr x)))
                                ((vectorp x) (mapc #'walk x)))))
      (walk form))
    out))

(defun techo-lb-test-uses (file names)
  "The top-level forms of FILE holding any symbol of NAMES, as (KIND NAME SYMBOL)."
  (with-temp-buffer
    (insert-file-contents (expand-file-name file techo-lb-test-directory))
    (goto-char (point-min))
    (let (found)
      (condition-case nil
          (while t
            (let* ((form (read (current-buffer))) (symbols (techo-lb-test-symbols form)))
              (dolist (name names)
                (when (memq name symbols)
                  (push (list (car-safe form) (car-safe (cdr-safe form)) name) found)))))
        (end-of-file nil))
      (nreverse found))))

(ert-deftest techo-lb-prototypes-use-the-wrapper-the-cursor-and-truenames ()
  ;; L1, L11, L14, and the 0i review's spec_mutants.py, whose bypasses
  ;; (`funcall', `apply', a read through `sqlite-execute', a raw BEGIN, an
  ;; alias of the buffer lookup) passed the first version of this spec.
  ;; Each prototype is read form by form and every symbol walked, in any
  ;; position.  The store's raw functions appear only inside the
  ;; wrapper's own definitions; a buffer is found only through
  ;; `techo-lb-buffers'; and a file the worker reads never goes through
  ;; Emacs's decoding (`insert-file-contents'), only its bytes (S1).
  (let ((allowed '((defun techo-lb-rows sqlite-select) (defun techo-lb-exec sqlite-execute)
                   (defun techo-lb-set sqlite-execute)
                   (defun techo-lb-call-in-transaction sqlite-transaction)
                   (defun techo-lb-call-in-transaction sqlite-commit)
                   (defun techo-lb-call-in-transaction sqlite-rollback)
                   ;; The probes' own saves stand for the person's: they visit files.
                   (defun techo-probe-write find-file-noselect) (defun techo-promo-save find-file-noselect))))
    (should (equal (cl-loop for file in techo-lb-test-prototypes
                            append (mapcar (lambda (use) (cons file use))
                                           (cl-set-difference
                                            (techo-lb-test-uses
                                             file '(sqlite-select sqlite-execute sqlite-transaction sqlite-commit
                                                                  sqlite-rollback sqlite-pragma with-sqlite-transaction
                                                                  get-file-buffer find-buffer-visiting find-file-noselect
                                                                  insert-file-contents))
                                            allowed :test #'equal)))
                   nil))))

(ert-deftest techo-lb-exec-only-writes ()
  ;; L1, the 0i review's spec_mutants.py S2 and S3: the store's one write
  ;; path runs statements that change rows.  A read through it, which
  ;; `sqlite-execute' answers with rows up to a failing step or a change
  ;; count, and a transaction statement outside the wrapper both signal.
  (techo-lb-test-in-dir
    (let ((db (techo-lb-open-store (expand-file-name "t.db" dir))))
      (unwind-protect
          (progn
            (techo-lb-exec db "CREATE TABLE t(x)")
            (should (equal (list (techo-lb-exec db "INSERT INTO t VALUES (?)" '(1))
                                 (mapcar (lambda (sql) (condition-case err (techo-lb-exec db sql) (error (car err))))
                                         '("SELECT x FROM t" "select x from t where x > 9" "  begin" "COMMIT"
                                           "savepoint a" "rollback" "pragma synchronous"))
                                 ;; A write that returns rows is refused too; its transaction rolls it back.
                                 (condition-case err
                                     (techo-lb-transaction db (techo-lb-exec db "INSERT INTO t VALUES (2) RETURNING x"))
                                   (error (car err)))
                                 (techo-lb-rows db "SELECT x FROM t"))
                           (list 1 (make-list 7 'techo-lb-not-a-write) 'techo-lb-not-a-write '((1))))))
        (sqlite-close db)))))

;;;; L2: the store and the file are durable

(ert-deftest techo-lb-stores-sync-fully-and-wait-briefly ()
  ;; L2: the review's nosync variant passed every probe with the store's
  ;; synchronous=OFF.  The prototypes' stores open with full sync, WAL and
  ;; identity.md's 100 ms busy wait, each read back; a value that does not
  ;; take is an error, not a 0 (traps.md).  SQLite before 3.54 makes it 0;
  ;; 3.54 and later keep the old value.
  (techo-lb-test-in-dir
    (dolist (db (list (techo-lb-open-store (expand-file-name "a.db" dir)) (techo-probe-open dir)))
      (unwind-protect
          (should (equal (list (mapcar (lambda (pragma) (techo-lb-value db (format "PRAGMA %s" pragma)))
                                       '("synchronous" "journal_mode" "busy_timeout"))
                               (condition-case err (techo-lb-set db "busy_timeout" "abc") (error (car err)))
                               (let ((got (techo-lb-value db "PRAGMA busy_timeout")))
                                 (if (memql got '(0 100)) 'not-taken got)))
                         '((2 "wal" 100) error not-taken)))
        (sqlite-close db)))))

(ert-deftest techo-lb-closed-file-write-is-exact-synced-and-atomic ()
  ;; L2, L10: what is written is the text exactly: no final newline added
  ;; and UTF-8 with Unix line ends, whatever the defaults say.  write-region
  ;; runs with fsync on; the file is renamed into place and only then the
  ;; directory synced.  A link keeps pointing at the file it named, the
  ;; mode bits stay, and no temporary file is left.
  (techo-lb-test-in-dir
    (let* ((real (expand-file-name "real.org" dir)) (link (expand-file-name "link.org" dir))
           (text (concat "* " (string #x65e5 #x672c) "\nno final newline"))
           (writes nil) (synced nil)
           (techo-lb-sync-function (lambda (paths)
                                     (push (list (mapcar #'file-name-as-directory paths)
                                                 (techo-lb-test-bytes real))
                                           synced)))
           (record (lambda (&rest _) (push (list write-region-inhibit-fsync coding-system-for-write) writes)))
           (require-final-newline t))
      (techo-lb-test-put real "old\n")
      (set-file-modes real #o640)
      (make-symbolic-link real link)
      (advice-add 'write-region :before record)
      (unwind-protect
          (with-temp-buffer
            (setq buffer-file-coding-system 'iso-latin-1-dos)
            (techo-lb-write-file link text))
        (advice-remove 'write-region record))
      (should (equal (list (techo-lb-test-bytes real) (file-symlink-p link) (file-modes real)
                           writes synced (directory-files dir nil "\\`\\.techo-write"))
                     (list (encode-coding-string text 'utf-8-unix) real #o640
                           '((nil utf-8-unix))
                           (list (list (list (file-name-as-directory (file-truename dir)))
                                       (encode-coding-string text 'utf-8-unix)))
                           nil))))))

(ert-deftest techo-lb-a-failed-sync-is-an-error ()
  ;; L2: a sync that does not succeed, here of a name that is gone, is an
  ;; error, so no acknowledgment follows it.
  (techo-lb-test-in-dir
    (should (equal (condition-case err (progn (techo-lb--sync (list (expand-file-name "gone" dir))) 'synced)
                     (error (list (car err) (nth 1 err))))
                   '(techo-lb-write-failed sync)))))

(ert-deftest techo-lb-closed-file-write-refuses-a-hard-link ()
  ;; A rename would split a file with two names: the other name would
  ;; keep the old text.  The write is refused and both names keep it,
  ;; also when it is asked through a symbolic link (the review's blind
  ;; mutant B02 read the link's own count).
  (techo-lb-test-in-dir
    (let ((file (expand-file-name "a.org" dir)) (other (expand-file-name "b.org" dir))
          (link (expand-file-name "link.org" dir)))
      (techo-lb-test-put file "old\n")
      (add-name-to-file file other)
      (make-symbolic-link file link)
      (should (equal (list (condition-case err (techo-lb-write-file file "new\n") (error (cadr err)))
                           (condition-case err (techo-lb-write-file link "new\n") (error (cadr err)))
                           (techo-lb-test-bytes file) (techo-lb-test-bytes other))
                     '(hard-linked hard-linked "old\n" "old\n"))))))

(ert-deftest techo-lb-new-file-takes-the-default-modes ()
  ;; The review's blind mutant B01: a file the worker makes (a heartbeat)
  ;; takes the person's default modes, not the temporary file's 0600.
  (techo-lb-test-in-dir
    (let ((file (expand-file-name "new.org" dir)))
      (with-file-modes #o750 (techo-lb-write-file file "x\n"))
      (should (equal (file-modes file) #o640)))))

(ert-deftest techo-lb-failed-write-leaves-no-temporary-file ()
  ;; The review's blind mutant B03: a write that fails after its temporary
  ;; file was made removes it; a dot file left in the tree is carried by a
  ;; sync tool.
  (techo-lb-test-in-dir
    (let ((file (expand-file-name "a.org" dir)))
      (techo-lb-test-put file "old\n")
      (should (equal (list (condition-case err
                               (cl-letf (((symbol-function 'write-region)
                                          (lambda (&rest _) (signal 'file-error '("No space left on device")))))
                                 (techo-lb-write-file file "new\n"))
                             (error (car err)))
                           (directory-files dir nil "\\`\\.techo-write") (techo-lb-test-bytes file))
                     '(file-error nil "old\n"))))))

(defun techo-lb-test-replace (file text)
  "Replace FILE with TEXT as a sync tool does: a new file renamed over it."
  (let ((temp (make-temp-file (expand-file-name ".sync-" (file-name-directory file)))))
    (techo-lb-test-put temp text)
    (rename-file temp file t)))

(ert-deftest techo-lb-write-refuses-a-file-changed-since-it-was-read ()
  ;; S2, the review's exp2-check-to-rename.el: just before its rename the
  ;; write takes the file's inode, modification time and size again and
  ;; compares them with those it had when it was read, each alone enough:
  ;; a sync tool's rename that keeps size and time, a write in place that
  ;; puts the time back, a write in place.  Each abandons the write, its
  ;; temporary file removed; the file read anew is written.  The status
  ;; is taken before the bytes are read, so a write landing between the
  ;; two is seen too.
  (techo-lb-test-in-dir
    (let* ((file (expand-file-name "a.org" dir))
           (keep-time (lambda (thunk)
                        (let ((time (file-attribute-modification-time (file-attributes file))))
                          (funcall thunk) (set-file-times file time)))))
      (should (equal (mapcar (lambda (change)
                               (techo-lb-test-put file "old\n")
                               (set-file-times file (time-subtract (current-time) 100))
                               (let ((read (if (eq change 'during-the-read)
                                               (let ((inject (lambda (&rest _) (techo-lb-test-replace file "outside\n"))))
                                                 (advice-add 'techo-lb-read-bytes :after inject)
                                                 (unwind-protect (techo-lb-read-text file)
                                                   (advice-remove 'techo-lb-read-bytes inject)))
                                             (prog1 (techo-lb-read-text file) (funcall change)))))
                                 (list (condition-case err
                                           (progn (techo-lb-write-file file "mine\n" (plist-get read :attributes)) 'written)
                                         (error (car err)))
                                       (techo-lb-test-bytes file) (directory-files dir nil "\\`\\.techo-write"))))
                             (list (lambda () (funcall keep-time (lambda () (techo-lb-test-replace file "new\n"))))
                                   (lambda () (funcall keep-time (lambda () (techo-lb-test-put file "outside, longer\n"))))
                                   (lambda () (techo-lb-test-put file "outside\n"))
                                   'during-the-read
                                   #'ignore))
                     '((techo-lb-changed-underneath "new\n" nil)
                       (techo-lb-changed-underneath "outside, longer\n" nil)
                       (techo-lb-changed-underneath "outside\n" nil)
                       (techo-lb-changed-underneath "outside\n" nil)
                       (written "mine\n" nil)))))))

(ert-deftest techo-lb-write-returns-what-it-wrote ()
  ;; S1, S2, the review's exp12 and exp3: the write returns its own file's
  ;; attributes, taken before the rename, and the hash of the bytes it
  ;; wrote; the buffer is marked and the store records from these, never
  ;; from the disk afterwards, which another program may have replaced.
  (techo-lb-test-in-dir
    (let* ((file (expand-file-name "a.org" dir)) (text (concat "new " (string #x65e5) "\n"))
           (receipt (progn (techo-lb-test-put file "old\n") (techo-lb-write-file file text)))
           (attributes (plist-get receipt :attributes)))
      (should (equal (list (equal (file-attribute-file-identifier attributes) (techo-lb-identity file))
                           (time-equal-p (file-attribute-modification-time attributes)
                                         (file-attribute-modification-time (file-attributes file)))
                           (file-attribute-size attributes)
                           (plist-get receipt :hash))
                     (list t t (string-bytes (encode-coding-string text 'utf-8-unix))
                           (secure-hash 'sha256 (encode-coding-string text 'utf-8-unix))))))))

(ert-deftest techo-lb-a-worker-write-is-never-reentered ()
  ;; L3: a write that yields could let a timer start a second write; the
  ;; guard refuses it.  The outer write's file was replaced before its
  ;; directory sync; the inner one's was never touched.
  (techo-lb-test-in-dir
    (let* ((a (expand-file-name "a.org" dir)) (b (expand-file-name "b.org" dir))
           (techo-lb-sync-function (lambda (_) (techo-lb-write-file b "inner\n"))))
      (techo-lb-test-put a "a\n")
      (techo-lb-test-put b "b\n")
      (should (equal (list (condition-case err (techo-lb-write-file a "outer\n") (error (car err)))
                           (techo-lb-test-bytes a) (techo-lb-test-bytes b))
                     '(techo-lb-reentered "outer\n" "b\n"))))))

(ert-deftest techo-lb-buffers-are-found-under-any-name ()
  ;; L11, L14: a buffer visiting the file through a link is found by
  ;; truename even once a rename gave the file a new inode, which leaves
  ;; the buffer's recorded file number stale; one visiting a hard link,
  ;; by its inode.  Another file's buffer is not found.
  (techo-lb-test-in-dir
    (let ((file (expand-file-name "a.org" dir)) (link (expand-file-name "link.org" dir))
          (hard (expand-file-name "hard.org" dir)) (other (expand-file-name "other.org" dir)))
      (techo-lb-test-put file "a\n")
      (techo-lb-test-put other "b\n")
      (make-symbolic-link file link)
      (let ((through-link (find-file-noselect link)))
        (find-file-noselect other)
        (let ((temp (make-temp-file (expand-file-name ".sync-" dir))))
          (techo-lb-test-put temp "a\n")
          (rename-file temp file t))
        (should (equal (techo-lb-buffers file) (list through-link)))
        (kill-buffer through-link))
      (add-name-to-file file hard)
      (let ((through-hard (find-file-noselect hard)))
        (should (equal (list (techo-lb-buffers file) (techo-lb-same-file-p file hard) (techo-lb-same-file-p file other))
                       (list (list through-hard) t nil)))))))

(ert-deftest techo-lb-buffers-unquote-names-and-skip-remote-ones ()
  ;; S2, S3, the review's exp5-aliases.el and exp17-tramp.el: a buffer
  ;; visiting the file as `/:NAME' is found once a rename made its file
  ;; number stale; a buffer that visited a remote file is not looked at,
  ;; where taking its truename would ask TRAMP to connect.
  (techo-lb-test-in-dir
    (require 'tramp)
    (let* ((file (expand-file-name "a.org" dir)) (remote (generate-new-buffer "remote.org")) (tramp-verbose 0)
           quoted)
      (techo-lb-test-put file "a\n")
      (setq quoted (find-file-noselect (concat "/:" file)))
      (techo-lb-test-replace file "a\n")
      (unwind-protect
          (progn
            (with-current-buffer remote (setq buffer-file-name "/ssh:nohost.invalid:/home/me/notes.org"))
            (should (equal (condition-case err (techo-lb-buffers file) (error (list 'signal (car err))))
                           (list quoted))))
        (with-current-buffer remote (setq buffer-file-name nil))
        (kill-buffer remote)))))

(ert-deftest techo-lb-failed-write-restores-the-live-buffer ()
  ;; L3: a write that fails before the file is replaced leaves the buffer
  ;; as it was: text, modified flag, undo list.  One that fails after it,
  ;; in the directory sync, keeps the new text the disk now holds, saved.
  (techo-lb-test-in-dir
    (let ((file (expand-file-name "a.org" dir)))
      (techo-lb-test-put file "* A\nalpha\n* B\nbeta\n")
      (with-current-buffer (find-file-noselect file)
        (buffer-enable-undo)
        (goto-char (point-max)) (insert "x") (delete-char -1) (set-buffer-modified-p nil)
        (let ((undo buffer-undo-list) (text (buffer-string)))
          (should undo)
          (should (equal (list (condition-case err
                                   (cl-letf (((symbol-function 'write-region)
                                              (lambda (&rest _) (signal 'file-error '("No space left on device")))))
                                     (techo-lb-replace-and-write file 5 11 "ALPHA\n"))
                                 (error (car err)))
                               (buffer-string) (buffer-modified-p) (eq buffer-undo-list undo)
                               (techo-lb-test-bytes file))
                         (list 'file-error text nil t text)))
          (let ((techo-lb-sync-function (lambda (_) (signal 'techo-lb-write-failed '(sync)))))
            (should (equal (list (condition-case err (techo-lb-replace-and-write file 5 11 "ALPHA\n")
                                   (error (car err)))
                                 (buffer-string) (buffer-modified-p) buffer-undo-list
                                 (techo-lb-test-bytes file) (verify-visited-file-modtime))
                           (list 'techo-lb-write-failed "* A\nALPHA\n* B\nbeta\n" nil nil
                                 "* A\nALPHA\n* B\nbeta\n" t)))))))))

(ert-deftest techo-lb-read-text-refuses-a-coding-cookie ()
  ;; S1, the review's exp1-coding-cookie.el: Emacs decodes a file by the
  ;; coding its first line, its second after a `#!' line, or its Local
  ;; Variables name, where the contract reads UTF-8; the worker wrote such
  ;; a file back double-encoded.  A coding other than UTF-8 with Unix line
  ;; ends refuses the file (`file-encoding'); UTF-8 named is fine.
  (techo-lb-test-in-dir
    (let ((file (expand-file-name "c.org" dir)))
      (should (equal (mapcar (lambda (text)
                               (techo-lb-test-put file text)
                               (let ((read (techo-lb-read-text file)))
                                 (or (plist-get read :coding) (and (plist-get read :text) 'text))))
                             '("* a\n" "# -*- coding: latin-1 -*-\n* a\n" "#!/bin/x\n# -*- coding: latin-1 -*-\n* a\n"
                               "* a\n# Local Variables:\n# coding: latin-1\n# End:\n"
                               "# -*- coding: utf-8 -*-\n* a\n" "# -*- coding: utf-8-dos -*-\n* a\n"))
                     '(text latin-1 latin-1 latin-1 text utf-8-dos))))))

(ert-deftest techo-lb-leftover-temporary-files-are-removed ()
  ;; S3: a write killed before its rename leaves its temporary dot file in
  ;; the tree.  At start-up recovery every `.techo-write-' file that
  ;; belongs to no write in progress is removed, in subdirectories too;
  ;; one that does is kept.
  (techo-lb-test-in-dir
    (make-directory (expand-file-name "sub" dir))
    (dolist (name '(".techo-write-a" "sub/.techo-write-b" ".techo-write-c" "note.org"))
      (techo-lb-test-put (expand-file-name name dir) "x\n"))
    (should (equal (list (mapcar (lambda (f) (file-relative-name f dir))
                                 (techo-lb-remove-leftover-temporaries dir (list (expand-file-name ".techo-write-c" dir))))
                         (sort (mapcar (lambda (f) (file-relative-name f dir)) (directory-files-recursively dir "")) #'string<))
                   '((".techo-write-a" "sub/.techo-write-b") (".techo-write-c" "note.org"))))))

;;;; L7: the scan

(ert-deftest techo-lb-scan-skips-lock-backup-and-conflict-files ()
  ;; L7: the names the scan reads.  A copy a sync tool makes in a conflict
  ;; is known by its name; one with a name no tool documents is read, and
  ;; its ID in two files makes an identity conflict (below).  Org's archive
  ;; file, `note.org_archive' (`%s_archive'), is no longer skipped (M3e0,
  ;; A3): it is read as one more Org file, and its source is named; that of
  ;; a file that is not Org is skipped.
  (should (equal (mapcar (lambda (name) (cons name (techo-lb-skip-reason name)))
                         '("note.org" ".#note.org" ".techo-alive-x" "#note.org#" "#note.org" "note.org~" "note.org.~3~"
                           "note.sync-conflict-20261129-101500-ABCDEFG.org"
                           "note (Maya's conflicted copy 2026-11-29).org"
                           "note (conflicted copy 2026-11-29 101500).org"
                           "note (Case Conflict).org" "note (Selective Sync Conflict).org"
                           "note_conflict-20261129-101500.org" "note.org_archive" "notes.txt_archive" "notes.txt"
                           "note (copy).org" "conflict.org"))
                 '(("note.org") (".#note.org" . lock) (".techo-alive-x" . dot) ("#note.org#" . auto-save) ("#note.org")
                   ("note.org~" . backup) ("note.org.~3~" . backup)
                   ("note.sync-conflict-20261129-101500-ABCDEFG.org" . syncthing)
                   ("note (Maya's conflicted copy 2026-11-29).org" . dropbox)
                   ("note (conflicted copy 2026-11-29 101500).org" . dropbox)
                   ("note (Case Conflict).org" . dropbox) ("note (Selective Sync Conflict).org" . dropbox)
                   ("note_conflict-20261129-101500.org" . owncloud) ("note.org_archive")
                   ("notes.txt_archive" . not-org) ("notes.txt" . not-org) ("note (copy).org") ("conflict.org"))))
  (should (equal (mapcar #'techo-lb-archive-source '("note.org_archive" "note.org" "notes.txt_archive" "org_archive"))
                 '("note.org" nil nil nil))))

(ert-deftest techo-lb-conflict-markers-only-in-git-order ()
  ;; The review's blind mutant B06: git writes `<<<<<<<', `=======' and
  ;; `>>>>>>>' at line starts, in that order.  The same lines out of order
  ;; are text.  Inside an example or source block, unindented, they are
  ;; markers still: the file is refused, its reason naming them.
  (should (equal (mapcar #'techo-lb-conflict-markers-p
                         '("<<<<<<< HEAD\na\n=======\nb\n>>>>>>> phone\n"
                           "=======\n<<<<<<< a\n>>>>>>> b\n"
                           "<<<<<<< a\n>>>>>>> b\n=======\n"
                           "a\n=======\nb\n"
                           "#+begin_example\n<<<<<<< HEAD\na\n=======\nb\n>>>>>>> x\n#+end_example\n"))
                 '(t nil nil nil t))))

(ert-deftest techo-lb-an-id-twice-in-one-file-is-a-conflict ()
  ;; The review's blind mutant B10: an ID on two headings of one file is
  ;; an identity conflict as an ID in two files is.
  (should (equal (techo-lb-identity-conflicts '(("/t/a.org" :rows (("x" 1) ("x" 2) ("y" 3)))
                                                ("/t/b.org" :rows (("z" 4))) ("/t/c.org" :error nil)))
                 '(("x" "/t/a.org" "/t/a.org")))))

(ert-deftest techo-lb-scan-survives-an-emacs-lock-file ()
  ;; L7, the review's exp-scan.el K1 and exp-crashlock.el K5: Emacs's lock
  ;; link .#note.org beside a modified Note, or one a killed Emacs left,
  ;; matched the scan's pattern, and reading it stopped the scope scan
  ;; with `file-missing'.
  (techo-lb-test-in-dir
    (let ((db (techo-probe-open dir)) (file (expand-file-name "note.org" dir)))
      (unwind-protect
          (progn
            (techo-probe-init db)
            (techo-lb-test-put file (techo-lb-test-note techo-probe-id "A\n"))
            (with-current-buffer (find-file-noselect file)
              (goto-char (point-max)) (insert "typing...\n"))
            (make-symbolic-link "user@host.99:1795357174" (expand-file-name ".#gone.org" dir))
            (should (equal (list (directory-files dir nil "\\.org\\'")
                                 (condition-case err (plist-get (techo-probe-scan db dir) :errors) (error (car err)))
                                 (techo-lb-rows db "SELECT body FROM local"))
                           ;; No error: a lock link is never read at all.
                           '((".#gone.org" ".#note.org" "note.org") nil (("A\n"))))))
        (sqlite-close db)))))

(ert-deftest techo-lb-scan-blocks-an-id-in-two-files ()
  ;; L7, exp-scan.el K2: a sync tool's conflict copy holds the Note's ID,
  ;; and each scan flipped the index between the two bodies (generations
  ;; 2, 4, 6).  A copy known by its name is not read, but the scan lists
  ;; it for the person: it may hold the other device's only edit.  One
  ;; with any other name is an identity conflict: neither file is
  ;; indexed, the index keeps what it had, and the scan names both files.
  (techo-lb-test-in-dir
    (let ((db (techo-probe-open dir))
          (scan (lambda (db dir)
                  (let ((result (techo-probe-scan db dir)))
                    (list (mapcar (lambda (c) (cons (car c) (mapcar #'file-name-nondirectory (cdr c))))
                                  (plist-get result :conflicts))
                          (techo-lb-rows db "SELECT generation, body FROM local")
                          (mapcar (lambda (c) (cons (file-name-nondirectory (car c)) (cdr c)))
                                  (plist-get result :conflict-copies)))))))
      (unwind-protect
          (progn
            (techo-probe-init db)
            (techo-lb-test-put (expand-file-name "note.org" dir) (techo-lb-test-note techo-probe-id "Laptop text\n"))
            (techo-lb-test-put (expand-file-name "note.sync-conflict-20261129-101500-ABCDEFG.org" dir)
                               (techo-lb-test-note techo-probe-id "Phone text\n"))
            (let ((named (list (funcall scan db dir) (funcall scan db dir) (funcall scan db dir))))
              (techo-lb-test-put (expand-file-name "note (copy).org" dir) (techo-lb-test-note techo-probe-id "Phone text\n"))
              (let* ((copies '(("note.sync-conflict-20261129-101500-ABCDEFG.org" . syncthing)))
                     (unnamed (list (funcall scan db dir) (funcall scan db dir) (funcall scan db dir)))
                     (blocked (list (list (cons techo-probe-id '("note (copy).org" "note.org")))
                                    '((1 "Laptop text\n")) copies)))
                (should (equal (list named unnamed)
                               (list (make-list 3 (list nil '((1 "Laptop text\n")) copies))
                                     (make-list 3 blocked)))))))
        (sqlite-close db)))))

(ert-deftest techo-lb-scan-keeps-an-error-with-its-file ()
  ;; L7: one bad file never stops the scan.  A dangling link, bytes that
  ;; are not UTF-8, git's conflict markers and a drawer the reader
  ;; refuses each stay with their file; the good Note is indexed.
  (techo-lb-test-in-dir
    (let ((db (techo-probe-open dir)))
      (unwind-protect
          (progn
            (techo-probe-init db)
            (techo-lb-test-put (expand-file-name "note.org" dir) (techo-lb-test-note techo-probe-id "Good\n"))
            (make-symbolic-link (expand-file-name "nowhere.org" dir) (expand-file-name "gone.org" dir))
            (let ((coding-system-for-write 'no-conversion))
              (write-region (concat (encode-coding-string (techo-lb-test-note "019ae000-0000-7000-8000-000000000005" "T")
                                                          'utf-8)
                                    (unibyte-string #xe2) "ches\n")
                            nil (expand-file-name "latin.org" dir) nil 'silent))
            (techo-lb-test-put (expand-file-name "merge.org" dir)
                               (techo-lb-test-note "019ae000-0000-7000-8000-000000000006"
                                                   "<<<<<<< HEAD\nmine\n=======\ntheirs\n>>>>>>> phone\n"))
            (techo-lb-test-put (expand-file-name "tags.org" dir)
                               (string-replace ":END:" ":TECHO_TAGS: broken\n:END:"
                                               (techo-lb-test-note "019ae000-0000-7000-8000-000000000008" "x\n")))
            (let ((result (condition-case err (techo-probe-scan db dir) (error (list :signal (car err))))))
              (should (equal (list (mapcar (lambda (e)
                                             (list (file-name-nondirectory (car e)) (nth 1 e)
                                                   (if (eq (nth 1 e) :error) (car (nth 2 e)) (nth 2 e))))
                                           (plist-get result :errors))
                                   (techo-lb-rows db "SELECT id, body FROM local"))
                             (list '(("gone.org" :error file-missing) ("latin.org" :refused not-utf-8)
                                     ("merge.org" :refused conflict-markers) ("tags.org" :error error))
                                   (list (list techo-probe-id "Good\n")))))))
        (sqlite-close db)))))

(ert-deftest techo-lb-scan-reads-each-file-once ()
  ;; L7: a dot directory is not entered (.stversions holds Syncthing's
  ;; old copies, IDs and all); a Note reached through a link is read once,
  ;; so it is no conflict with itself; a subdirectory is read.
  (techo-lb-test-in-dir
    (let ((db (techo-probe-open dir)) (two "019ae000-0000-7000-8000-000000000007"))
      (unwind-protect
          (progn
            (techo-probe-init db)
            (make-directory (expand-file-name "sub" dir))
            (make-directory (expand-file-name ".stversions" dir))
            (techo-lb-test-put (expand-file-name "note.org" dir) (techo-lb-test-note techo-probe-id "One\n"))
            (techo-lb-test-put (expand-file-name "sub/two.org" dir) (techo-lb-test-note two "Two\n"))
            (techo-lb-test-put (expand-file-name ".stversions/note~20261129-101500.org" dir)
                               (techo-lb-test-note techo-probe-id "Old\n"))
            (make-symbolic-link (expand-file-name "note.org" dir) (expand-file-name "alias.org" dir))
            (should (equal (list (mapcar (lambda (f) (file-relative-name f dir)) (techo-lb-list-files dir))
                                 (plist-get (techo-probe-scan db dir) :conflicts)
                                 (techo-lb-rows db "SELECT id, body FROM local ORDER BY id"))
                           (list '("note.org" "sub/two.org") nil
                                 (list (list techo-probe-id "One\n") (list two "Two\n"))))))
        (sqlite-close db)))))

(ert-deftest techo-lb-decode-agrees-with-the-contract ()
  ;; L12: `techo-lb-decode' is the Org contract's byte rules as regexps,
  ;; since `techo-body-decode' walks every character in Lisp.  Held to it
  ;; on each rule's edges: a BOM, a byte that is not UTF-8 (alone, an
  ;; overlong form, a surrogate), a NUL, CR LF on every line or not, a
  ;; bare CR, no newline at all.
  (let ((cases (list "" "plain\n" (encode-coding-string (concat (string #x65e5 #x672c) "\n") 'utf-8)
                     (concat (unibyte-string #xef #xbb #xbf) "bom\n")
                     (unibyte-string ?a #xe2 ?b ?\n) (unibyte-string ?a #xc0 #x80 ?\n)
                     (unibyte-string #xed #xa0 #x80 ?\n)
                     "a\0b\n" "a\r\nb\r\n" "a\r\nb\n" "a\rb\r" "a\rb\n" "no newline" "\r\n" "\n"
                     ;; A zero-width no-break space past the start is text (blind mutant B04).
                     (concat "a" (encode-coding-string (string #xfeff) 'utf-8) "b\n"))))
    (should (equal (mapcar #'techo-lb-decode cases) (mapcar #'techo-body-decode cases)))
    (should (equal (mapcar (lambda (bytes) (plist-get (techo-lb-decode bytes) :detail)) cases)
                   '(nil nil nil bom not-utf-8 not-utf-8 not-utf-8 nul crlf nil cr nil nil crlf nil nil)))))

;;;; L12: the scan's cost

(ert-deftest techo-lb-scan-2000-notes-in-chunks-with-no-mode-hook ()
  ;; L12, the review's exp-live.el L1: a rescan of 2,000 small Notes took
  ;; about 0.9 s in one go and ran `org-mode-hook' 2,000 times.  The scan
  ;; reads them in chunks of `techo-lb-scan-chunk' files, yields between
  ;; chunks, and runs no mode hook.  The budget is measured by
  ;; probe-scan-budget.el; here the bound is four times it, since
  ;; mutation runs share the machine.
  (techo-lb-test-in-dir
    (let* ((db (techo-probe-open dir)) (hooks 0) (yields 0)
           (org-mode-hook (list (lambda () (setq hooks (1+ hooks)))))
           (techo-lb-yield-function (lambda () (setq yields (1+ yields)))))
      ;; The hidden Org buffer is made again here, so its setup is counted.
      (when (buffer-live-p techo-lb--org-buffer) (kill-buffer techo-lb--org-buffer))
      (unwind-protect
          (progn
            (techo-probe-init db)
            (dotimes (i 2000)
              (techo-lb-test-put (expand-file-name (format "n%04d.org" i) dir)
                                 (techo-lb-test-note (format "019ae000-0000-7000-8000-%012d" i)
                                                     (concat "* H\nBody " (make-string 2000 ?x) "\n"))))
            ;; No collection during the scan: one costs as the whole session's
            ;; heap, every suite loaded, and on a slow machine passed the bound
            ;; by itself (40 of 60 ms here; the scan's worst chunk is 4 ms).
            (let* ((scan (let ((gc-cons-threshold most-positive-fixnum))
                           (techo-probe-scan db dir)))
                   (worst (plist-get scan :worst)))
              (should (equal (list hooks yields (techo-lb-value db "SELECT count(*) FROM local")
                                   (and (numberp worst) (< worst (* 4 techo-lb-scan-chunk-budget))))
                             '(0 199 2000 t)))))
        (sqlite-close db)))))

(ert-deftest techo-lb-org-text-reads-each-file-own-keywords ()
  ;; L12: the scan reuses one Org buffer, so a file's own keywords (its
  ;; TODO words here) are read for it and dropped for the next file.  A
  ;; read inside a read gets a buffer of its own.  No mode hook runs.
  (let* ((hooks 0) (org-mode-hook (list (lambda () (setq hooks (1+ hooks)))))
         (state (lambda (text) (techo-lb-with-org-text text
                                 (and (re-search-forward "^\\*" nil t) (org-get-todo-state))))))
    (should (equal (list (funcall state "#+TODO: WAIT | DONE\n* WAIT a\n")
                         (funcall state "* WAIT b\n")
                         (funcall state "* TODO c\n")
                         ;; File tags are such an option too (blind mutant B09).
                         (techo-lb-with-org-text "#+FILETAGS: :work:\n* H\n" (and (re-search-forward "^\\*" nil t) (org-get-tags)))
                         (techo-lb-with-org-text "* H\n" (and (re-search-forward "^\\*" nil t) (org-get-tags)))
                         (techo-lb-with-org-text "* outer\n"
                           (list (techo-lb-with-org-text "* inner\n" (buffer-string)) (buffer-string)))
                         hooks)
                   '("WAIT" nil "TODO" ("work") nil ("* inner\n" "* outer\n") 0)))))

;;;; L8: changes made outside Emacs

(defmacro techo-lb-test-tree (&rest body)
  "Run BODY with `tree' a bound Techo directory and `db' a store outside it."
  (declare (indent 0))
  `(techo-lb-test-in-dir
     (let* ((tree (file-name-as-directory (expand-file-name "tree" dir)))
            (db (progn (make-directory tree)
                       (techo-lb-test-put (expand-file-name ".techo-account" tree) (concat techo-lb-test-account "\n"))
                       (techo-lb-open-store (expand-file-name "store.db" dir)))))
       (unwind-protect
           (progn (techo-lb-store-init db) ,@body)
         (sqlite-close db)))))

(defun techo-lb-test-detect (db tree)
  "What `techo-lb-detect' says of TREE, file names relative to it."
  (let ((changes (techo-lb-detect db tree techo-lb-test-account)))
    (if (eq (car changes) 'unavailable)
        changes
      (mapcar (lambda (c) (cons (file-relative-name (car c) tree) (cdr c))) changes))))

(ert-deftest techo-lb-detect-reads-status-then-hash ()
  ;; L8: external changes were invisible until a restart.  Each pass
  ;; compares each file's status with the record and hashes only a file
  ;; whose status moved.  A write that puts back the size and the
  ;; modification time is still seen, since the status-change time moves;
  ;; new bytes are `changed', the same bytes `touched'.  A Note linked in
  ;; from outside the tree is read through its link, by the record too.
  (techo-lb-test-tree
    (let* ((hashed 0) (count (lambda (&rest _) (setq hashed (1+ hashed)))) steps)
      (techo-lb-test-put (expand-file-name "outside.org" dir) "outside\n")
      (make-symbolic-link (expand-file-name "outside.org" dir) (expand-file-name "l.org" tree))
      (techo-lb-record db (expand-file-name "l.org" tree))
      (dolist (name '("a.org" "b.org" "c.org"))
        (techo-lb-test-put (expand-file-name name tree) (concat name "\n"))
        (techo-lb-record db (expand-file-name name tree)))
      (advice-add 'techo-lb-hash :before count)
      (unwind-protect
          (let ((b (expand-file-name "b.org" tree)))
            (push (list (techo-lb-test-detect db tree) hashed) steps)
            (set-file-times (expand-file-name "a.org" tree) (time-add (current-time) 10))
            (push (list (techo-lb-test-detect db tree) hashed) steps)
            (let ((mtime (file-attribute-modification-time (file-attributes b))))
              (techo-lb-test-put b "B.org\n")
              (set-file-times b mtime))
            (delete-file (expand-file-name "c.org" tree))
            (techo-lb-test-put (expand-file-name "d.org" tree) "d\n")
            (push (list (techo-lb-test-detect db tree) hashed) steps))
        (advice-remove 'techo-lb-hash count))
      (should (equal (nreverse steps)
                     '((nil 0)
                       ((("a.org" . touched)) 1)
                       ((("a.org" . touched) ("b.org" . changed) ("c.org" . missing) ("d.org" . new)) 3)))))))

(ert-deftest techo-lb-own-write-is-not-an-external-change ()
  ;; L8: a worker records its own write with its acknowledgment, so the
  ;; next pass does not take it for an edit made outside Emacs.
  (techo-lb-test-tree
    (let ((file (expand-file-name "a.org" tree)))
      (techo-lb-test-put file "a\n")
      (techo-lb-record db file)
      (techo-lb-write-file file "remote\n")
      (let ((unrecorded (techo-lb-test-detect db tree)))
        (techo-lb-record db file)
        (should (equal (list unrecorded (techo-lb-test-detect db tree))
                       '((("a.org" . changed)) nil)))))))

(ert-deftest techo-lb-unavailable-tree-marks-nothing-missing ()
  ;; L8: an unmounted, emptied, unbound or rebound tree is not every node
  ;; deleted.  Nothing is read or marked; with the tree there, a deleted
  ;; file is missing.
  (techo-lb-test-tree
    (let ((marker (expand-file-name ".techo-account" tree))
          (here (directory-file-name tree))
          (away (expand-file-name "away" dir)))
      (dolist (name '("a.org" "b.org"))
        (techo-lb-test-put (expand-file-name name tree) "x\n")
        (techo-lb-record db (expand-file-name name tree)))
      (should (equal (list (progn (rename-file here away) (prog1 (techo-lb-test-detect db tree) (rename-file away here)))
                           (progn (techo-lb-test-put marker "0193e000-0000-7000-8000-00000000000b\n")
                                  (techo-lb-test-detect db tree))
                           (progn (delete-file marker) (techo-lb-test-detect db tree))
                           (progn (techo-lb-test-put marker (concat techo-lb-test-account "\n"))
                                  (dolist (name '("a.org" "b.org")) (rename-file (expand-file-name name tree)
                                                                                 (expand-file-name name dir)))
                                  (techo-lb-test-detect db tree))
                           (progn (rename-file (expand-file-name "a.org" dir) (expand-file-name "a.org" tree))
                                  (techo-lb-test-detect db tree)))
                     ;; A rename moves a file's status-change time: a.org is back, touched.
                     '((unavailable no-tree) (unavailable marker) (unavailable marker) (unavailable empty)
                       (("a.org" . touched) ("b.org" . missing)))))
      ;; Unreadable (blind mutant B11), and remote: no connection is tried.
      (set-file-modes here #o000)
      (should (equal (unwind-protect (techo-lb-test-detect db tree) (set-file-modes here #o755))
                     '(unavailable unreadable)))
      (should (equal (condition-case err (techo-lb-scope-unavailable "/ssh:nohost.invalid:/home/me/techo/" techo-lb-test-account 2)
                       (error (car err)))
                     'remote)))))

(ert-deftest techo-lb-an-older-base-is-a-rollback ()
  ;; L8: a backup or git restore puts back text the server had agreed
  ;; before; uploading it would overwrite newer server edits.  A saved
  ;; image equal to an older agreed one, and not to the base, is a
  ;; rollback and goes to review.
  (let ((history '((7 . "h7") (6 . "h6"))))
    (should (equal (list (techo-lb-classify-node "h8" "h8" history)
                         (techo-lb-classify-node "h7" "h8" history)
                         (techo-lb-classify-node "h6" "h8" history)
                         (techo-lb-classify-node "hx" "h8" history)
                         (techo-lb-classify-node "h7" "h7" '((7 . "h7"))))
                   '(unchanged (rollback 7) (rollback 6) edited unchanged)))))

(ert-deftest techo-lb-many-external-changes-are-held ()
  ;; L8, the bulk guard: more nodes changed outside Emacs in one pass than
  ;; the threshold are held, none uploaded, until the person says so.  A
  ;; rollback goes to review either way; an unchanged node is no change.
  (let* ((edited (lambda (n) (cl-loop for i below n collect (list (format "n%02d" i) "new" (format "b%d" i) nil))))
         (rollback '("r" "old" "base" ((3 . "old"))))
         (same '("s" "base" "base" nil))
         (ids (lambda (n) (cl-loop for i below n collect (format "n%02d" i)))))
    (should (equal (list (techo-lb-external-plan (append (funcall edited 20) (list rollback same)))
                         (techo-lb-external-plan (append (funcall edited 21) (list rollback same)))
                         (techo-lb-external-plan (funcall edited 3) 2))
                   (list (list :upload (funcall ids 20) :review '(("r" . 3)) :held nil)
                         (list :upload nil :review '(("r" . 3)) :held (funcall ids 21))
                         (list :upload nil :review nil :held (funcall ids 3)))))))

(ert-deftest techo-lb-notifications-name-the-changed-file ()
  ;; L8: within a session, a change made outside Emacs is seen when it
  ;; happens, where Emacs has a notification library: inotify in the
  ;; pinned container.  Files the scan skips are not reported.
  (techo-lb-test-tree
    (make-directory (expand-file-name "sub" tree))
    (dolist (name '("a.org" "sub/b.org")) (techo-lb-test-put (expand-file-name name tree) "x\n"))
    (let* ((seen nil)
           (watches (techo-lb-watch tree (lambda (file) (cl-pushnew (file-relative-name file tree) seen :test #'equal)))))
      (unwind-protect
          (progn
            (call-process "sh" nil nil nil "-c"
                          (format "cd %s && echo y >> a.org && echo y >> sub/b.org && ln -s x .#a.org && echo z > a.org~"
                                  (shell-quote-argument tree)))
            (let ((deadline (+ (float-time) 3)))
              (while (and (< (length seen) 2) (< (float-time) deadline))
                (read-event nil nil 0.05))
              (read-event nil nil 0.1))
            (should (equal (list (and file-notify--library t) (length watches) (sort seen #'string<))
                           '(t 2 ("a.org" "sub/b.org")))))
        (mapc #'file-notify-rm-watch watches)))))

;;;; Decision 9: two running clients on one synced tree

(ert-deftest techo-lb-two-running-clients-are-refused ()
  ;; Decision 9: one client plus a file-sync tool is supported; two
  ;; running clients on one synced tree are detected and refused.  Each
  ;; running client writes a heartbeat into the tree; another client's
  ;; heartbeat that moves on while this one watches is a live client.
  ;; Liveness is read on this machine's clock alone.
  (let* ((me "0193e000-0000-7000-8000-0000000000aa") (other "0193e000-0000-7000-8000-0000000000bb")
         (third "0193e000-0000-7000-8000-0000000000cc")
         (copy ".techo-alive-0193e000-0000-7000-8000-0000000000bb.sync-conflict-20261202-101500-ABCDEFG")
         (p techo-lb-beat-period) (now 1000000)
         (decide (lambda (beats memory &optional at) (techo-lb-peers-decide me 5 (or at now) beats memory))))
    (should (equal
             (list
              ;; Alone, or only this client's own heartbeat, at its counter or behind it
              ;; (its last file write failed after the counter moved; blind mutant B07).
              (funcall decide nil nil)
              (funcall decide (list (list me 5 'running now)) nil)
              (funcall decide (list (list me 4 'running now)) nil)
              ;; First sight of a recent running heartbeat: wait and watch it.
              (funcall decide (list (list other 3 'running now)) nil)
              ;; Still there and not moved, watched for less than two periods: wait.
              (car (funcall decide (list (list other 3 'running now)) (list (cons other (cons 3 now))) (+ now p)))
              ;; Not moved in two periods: a client that crashed or stopped syncing.
              (car (funcall decide (list (list other 3 'running now)) (list (cons other (cons 3 now))) (+ now (* 2 p))))
              ;; Moved on while watched: a running client.  Refused.
              (funcall decide (list (list other 4 'running now)) (list (cons other (cons 3 now))) (+ now 10))
              ;; A refused client keeps watching: once the other stops moving, it syncs again.
              (car (funcall decide (list (list other 4 'running now)) (list (cons other (cons 4 (+ now 10))))
                            (+ now 10 (* 2 p))))
              ;; Stopped cleanly: forgotten at once.
              (funcall decide (list (list other 4 'stopped now)) (list (cons other (cons 3 now))))
              ;; Older than a day by its own clock at first sight: stale at once, still watched.
              (funcall decide (list (list other 3 'running (- now 90000))) nil)
              (car (funcall decide (list (list other 4 'running (- now 90000)))
                            (cdr (funcall decide (list (list other 3 'running (- now 90000))) nil)) (+ now 1)))
              ;; Its clock far ahead: only a wait, never a pass.
              (car (funcall decide (list (list other 3 'running (+ now 99999))) nil))
              ;; Ten minutes old by its own clock, which may be behind: wait.
              (car (funcall decide (list (list other 3 'running (- now 600))) nil))
              ;; Two others: a refusal wins over a wait.
              (car (funcall decide (list (list third 1 'running now) (list other 4 'running now))
                            (list (cons other (cons 3 now)))))
              ;; A sync tool's conflict copy of a heartbeat is an unnamed other installation:
              ;; watched, then stale when it does not move.
              (car (funcall decide (list (list copy 9 'running now)) nil))
              (car (funcall decide (list (list copy 9 'running now)) (list (cons copy (cons 9 now))) (+ now (* 2 p)))))
             (list (cons 'alone nil) (cons 'alone nil) (cons 'alone nil)
                   (cons (list 'wait other) (list (cons other (cons 3 now))))
                   (list 'wait other) 'alone
                   (cons (list 'refuse other) (list (cons other (cons 4 (+ now 10)))))
                   'alone
                   (cons 'alone nil)
                   (cons 'alone (list (cons other (cons 3 (- now (* 2 p))))))
                   (list 'refuse other)
                   (list 'wait other)
                   (list 'wait other)
                   (list 'refuse other)
                   (list 'wait copy)
                   'alone)))))

(ert-deftest techo-lb-own-heartbeat-ahead-is-watched-then-adopted ()
  ;; Decision 9, the review's exp9-peers.el: a heartbeat in this client's
  ;; own name ahead of its counter (a data directory restored from a
  ;; backup) refused this client for ever.  It is watched for two periods:
  ;; if it moves, a copy of this data directory runs elsewhere and is
  ;; refused; if it does not, its counter is adopted and syncing goes on.
  (let* ((me "0193e000-0000-7000-8000-0000000000aa") (p techo-lb-beat-period) (now 1000000)
         (run (lambda (file-seqs)
                ;; One pass per period; this client beats when not refused.
                (let ((seq 100) (memory nil) (decisions nil) (k 0))
                  (dolist (file-seq file-seqs)
                    (let ((r (techo-lb-peers-decide me seq (+ now (* k p)) (list (list me file-seq 'running now)) memory)))
                      (push (car r) decisions) (setq memory (cdr r) k (1+ k))
                      (pcase (car r) (`(adopt ,n) (setq seq n)))))
                  (nreverse decisions)))))
    (should (equal (list (funcall run '(2116 2116 2116 2116 2116))
                         (funcall run '(2116 2117 2118)))
                   (list (list (list 'wait me) (list 'wait me) (list 'adopt 2116) 'alone 'alone)
                         (list (list 'wait me) (list 'refuse me) (list 'refuse me)))))))

(ert-deftest techo-lb-peers-decide-keeps-its-hands-off-the-memory ()
  ;; The review's blind mutant B17: the decision returns a new memory and
  ;; leaves the one it was given as it was.
  (let* ((other "0193e000-0000-7000-8000-0000000000bb")
         (memory (list (cons other (cons 3 1000))))
         (before (copy-tree memory)))
    (techo-lb-peers-decide "0193e000-0000-7000-8000-0000000000aa" 5 1010 (list (list other 4 'running 1000)) memory)
    (should (equal memory before))))

(ert-deftest techo-lb-beat-commits-its-counter-before-its-file ()
  ;; Decision 9, the review's exp9-peers.el: the counter is committed in
  ;; the store before the heartbeat file is written, so this client's own
  ;; heartbeat is never ahead of its counter: a failed commit writes no
  ;; file, and a failed file write leaves the counter ahead.
  (techo-lb-test-tree
    (let* ((me "0193e000-0000-7000-8000-0000000000aa")
           (counts (lambda () (list (techo-lb-value db "SELECT seq FROM lb_installation WHERE id=?" (list me))
                                    (cadr (assoc me (techo-lb-read-beats tree))))))
           steps)
      (techo-lb-beat db tree me 'running 1000)
      (techo-lb-beat db tree me 'running 1300)
      (push (funcall counts) steps)
      (techo-lb-exec db "CREATE TRIGGER no_more BEFORE UPDATE ON lb_installation BEGIN SELECT RAISE(ABORT, 'refused'); END")
      (push (condition-case nil (progn (techo-lb-beat db tree me 'running 1600) 'beat) (error 'refused)) steps)
      (push (funcall counts) steps)
      (techo-lb-exec db "DROP TRIGGER no_more")
      (push (condition-case nil
                (cl-letf (((symbol-function 'write-region) (lambda (&rest _) (signal 'file-error '("full")))))
                  (techo-lb-beat db tree me 'running 1900) 'beat)
              (error 'refused))
            steps)
      (push (funcall counts) steps)
      (should (equal (nreverse steps) '((2 2) refused (2 2) refused (3 2)))))))

(ert-deftest techo-lb-heartbeats-are-dot-files-the-scan-never-reads ()
  ;; Decision 9: the heartbeat is one dot file per installation in the
  ;; Techo directory, written whole by rename.  A torn file is no
  ;; heartbeat.  A sync tool's conflict copy of one is read as the
  ;; heartbeat of an unnamed other installation, its file's name (the
  ;; review's exp9).  The scan reads none of them.
  (techo-lb-test-tree
    (let ((me "0193e000-0000-7000-8000-0000000000aa") (other "0193e000-0000-7000-8000-0000000000bb"))
      (techo-lb-write-beat tree me 3 'running 1000)
      (techo-lb-write-beat tree other 7 'stopped 2000)
      (techo-lb-test-put (expand-file-name (concat techo-lb-beat-prefix other ".sync-conflict-20261129-101500-ABCDEFG") tree)
                         (concat other " 9 running 3000\n"))
      (techo-lb-test-put (expand-file-name (concat techo-lb-beat-prefix "0193e000-0000-7000-8000-0000000000cc") tree)
                         "0193e000-0000-7000-8000-0000000000cc 1 runn")
      ;; Trailing garbage after a whole heartbeat is no heartbeat (blind mutant B13).
      (techo-lb-test-put (expand-file-name (concat techo-lb-beat-prefix "0193e000-0000-7000-8000-0000000000dd") tree)
                         "0193e000-0000-7000-8000-0000000000dd 1 running 1\ngarbage\n")
      (should (equal (list (techo-lb-read-beats tree) (techo-lb-list-files tree))
                     (list (list (list me 3 'running 1000) (list other 7 'stopped 2000)
                                 (list (concat techo-lb-beat-prefix other ".sync-conflict-20261129-101500-ABCDEFG")
                                       9 'running 3000))
                           nil))))))

;;;; B4, L6: promotion

(defmacro techo-lb-test-promotion (&rest body)
  "Run BODY with `dir' holding meeting.org and todos.org, `db' their store.
`src' and `dst' name the two files; `original' is the Note's first text."
  (declare (indent 0))
  `(techo-lb-test-in-dir
     (let ((db nil) (src (expand-file-name "meeting.org" dir)) (dst (expand-file-name "todos.org" dir))
           (original (concat techo-promo-prefix techo-promo-subtree techo-promo-tail)))
       (unwind-protect
           (progn
             (techo-promo-save src original)
             (techo-promo-save dst techo-promo-todos)
             (setq db (techo-probe-open dir))
             (sqlite-execute db techo-promo-intent-schema)
             (sqlite-execute db "CREATE TABLE pending(id TEXT PRIMARY KEY, op TEXT)")
             ,@body)
         (when db (sqlite-close db))))))

(ert-deftest techo-lb-promotion-refuses-one-file-under-two-names ()
  ;; B4, the review's exp-promo.el P1 (samefile.patch): with the capture
  ;; target the Note's own file, promotion appended the Task, wrote the
  ;; precomputed source over it and deleted the intent: a create queued
  ;; for a Task that existed nowhere.  The file under a second name, a
  ;; link or a hard link, is the same case.  A Task heading inside the
  ;; Note's text would make the Note refused anyway (body-contract.md,
  ;; F5), so promotion is refused before anything is recorded.
  (dolist (alias '(link hard same))
    (techo-lb-test-promotion
      (unless (eq alias 'same) (delete-file dst))
      (pcase alias
        ('link (make-symbolic-link src dst))
        ('hard (add-name-to-file src dst)))
      (let* ((techo-promo-capture-file (if (eq alias 'same) "meeting.org" "todos.org"))
             (prepared (techo-promo-prepare db dir nil)))
        (should (equal (list alias prepared (techo-promo-text src) (techo-lb-rows db "SELECT count(*) FROM intent")
                             (techo-promo-apply db dir) (techo-lb-rows db "SELECT * FROM pending"))
                       (list alias 'same-file original '((0)) nil nil)))))))

(ert-deftest techo-lb-promotion-never-destroys-a-dirty-capture-buffer ()
  ;; L6, the review's exp-promo-dirty.el P3: a capture typed but unsaved
  ;; in todos.org's buffer was erased with it, and the buffer killed.
  ;; Promotion waits while a buffer of either file is modified, under any
  ;; name, and goes on once the person saves; it writes a live buffer in
  ;; place, never kills one, and the capture survives.
  (techo-lb-test-promotion
    (let ((buffer (find-file-noselect dst)) (capture "* TODO Unsaved capture typed by the user\n"))
      (with-current-buffer buffer (goto-char (point-max)) (insert capture))
      (techo-promo-prepare db dir nil)
      (let ((first (techo-promo-apply db dir)))
        (should (equal (list first (buffer-live-p buffer)
                             (with-current-buffer buffer (list (buffer-modified-p) (and (string-search capture (buffer-string)) t)))
                             (techo-promo-text dst) (techo-promo-text src)
                             (techo-lb-rows db "SELECT capture_started FROM intent"))
                       (list 'deferred t '(t t) techo-promo-todos original '((0)))))
        (with-current-buffer buffer (let ((make-backup-files nil)) (save-buffer)))
        (should (equal (list (techo-promo-apply db dir) (buffer-live-p buffer)
                             (with-current-buffer buffer
                               (list (buffer-modified-p) (equal (buffer-string) (techo-promo-text dst))))
                             (and (string-prefix-p (concat techo-promo-todos capture) (techo-promo-text dst)) t)
                             (length (techo-promo-entries (techo-promo-text dst) techo-promo-id)))
                       '(complete t (nil t) t 1)))))))

(ert-deftest techo-lb-promotion-reviews-a-stale-capture-buffer ()
  ;; L6: a buffer that visits the capture file, unmodified, but no longer
  ;; holds what the disk does (a sync tool replaced the file) would write
  ;; its stale text over the newer file.  Promotion goes to review and
  ;; writes neither file.
  (techo-lb-test-promotion
    (find-file-noselect dst)
    (techo-promo-prepare db dir nil)
    (let ((temp (make-temp-file (expand-file-name ".sync-" dir)))
          (synced (concat techo-promo-todos "* TODO From the phone\n")))
      (techo-promo-save temp synced)
      (rename-file temp dst t)
      (should (equal (list (condition-case err (techo-promo-apply db dir) (error (car err)))
                           (techo-promo-text dst) (techo-promo-text src))
                     (list 'review synced original))))))

(ert-deftest techo-lb-promotion-syncs-before-it-commits ()
  ;; S3: promotion writes its two files, then publishes the create in one
  ;; transaction.  Like the acknowledgment, it syncs both files and their
  ;; directory first, with nothing yet published.
  (techo-lb-test-promotion
    (let* ((synced nil)
           (techo-lb-sync-function
            (lambda (paths)
              (push (list (mapcar (lambda (p) (file-name-nondirectory (directory-file-name p))) paths)
                          (techo-lb-value db "SELECT count(*) FROM pending"))
                    synced)
              (techo-lb--sync paths))))
      (techo-promo-prepare db dir nil)
      (should (equal (list (techo-promo-apply db dir) (car synced))
                     (list 'complete (list (list "todos.org" "meeting.org"
                                                 (file-name-nondirectory (directory-file-name dir)))
                                           0)))))))

(ert-deftest techo-lb-promotion-follows-the-recorded-capture-target ()
  ;; The person's own capture target takes the Task, and recovery uses
  ;; the target the intent recorded, even after the setting changes.
  (techo-lb-test-promotion
    (let ((inbox (expand-file-name "inbox.org" dir)))
      (techo-promo-save inbox "#+title: Inbox\n")
      (let ((techo-promo-capture-file "inbox.org")) (techo-promo-prepare db dir nil))
      (let ((techo-promo-capture-file "todos.org"))
        (should (equal (list (techo-promo-apply db dir)
                             (length (techo-promo-entries (techo-promo-text inbox) techo-promo-id))
                             (techo-promo-text dst))
                       (list 'complete 1 techo-promo-todos)))))))

(ert-deftest techo-lb-promotion-keeps-the-subtree-until-the-create-is-acknowledged ()
  ;; B4, as the review states it: the extracted subtree stays in the store
  ;; after both files are written, until the server acknowledges the
  ;; Task's create; then it goes.
  (techo-lb-test-promotion
    (techo-promo-prepare db dir nil)
    (let ((entry (techo-lb-value db "SELECT entry FROM intent")))
      (should (equal (list (techo-promo-apply db dir)
                           (condition-case err (techo-lb-rows db "SELECT id, entry FROM promoted") (error (car err)))
                           (progn (techo-promo-acknowledge db techo-promo-id)
                                  (techo-lb-rows db "SELECT id FROM promoted")))
                     (list 'complete (list (list techo-promo-id entry)) nil))))))

;;; check-local-boundary.el ends here
