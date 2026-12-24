;;; local-boundary.el --- The local boundary: store, files, buffers, scan -*- lexical-binding: t; -*-

;; This file is not part of GNU Emacs.

;;; Commentary:

;; Slice 0i of M0 (.plans/local-boundary.md).  The rules at the
;; boundary between the client, Org files, Emacs buffers and SQLite,
;; as a prototype the incoming-write, save-recovery and promotion
;; probes are built on.  Not production code.
;;
;; - The store: one transaction wrapper, reads through a cursor.
;; - Worker writes: a closed file by temporary file and rename, synced;
;;   a live buffer through `replace-region-contents', out of the undo
;;   list, its view kept, restored when the write fails.
;; - Buffers are found by truename and by device and inode.
;; - The scan: which files it reads, per-file errors, IDs in two
;;   files, chunks with no mode hook.
;; - External changes: status and hash per file, the scope checked
;;   before anything is missing, rollbacks, the bulk guard,
;;   notifications.
;; - Two running clients on one synced tree: heartbeats and the pure
;;   decision on them.
;;
;; `check-local-boundary.el' holds these to their rules.

;;; Code:

(require 'cl-lib)
(require 'filenotify)
(require 'org)
(require 'sqlite)
(require 'subr-x)

(defconst techo-lb-source (or load-file-name buffer-file-name)
  "This file.")

;; The Org contract's byte rules (`techo-body-decode') and the tree's
;; marker (`techo-shell-read-marker').
(load (expand-file-name "body-contract.el" (file-name-directory techo-lb-source)) nil t)
(load (expand-file-name "identity-shell.el" (file-name-directory techo-lb-source)) nil t)
(declare-function techo-body-decode "body-contract" (bytes))
(declare-function techo-shell-read-marker "identity-shell" (tree))

(define-error 'techo-lb-error "Techo local boundary")
(define-error 'techo-lb-nested "A store transaction is already open on this store" 'techo-lb-error)
(define-error 'techo-lb-transaction-failed "BEGIN or COMMIT did not succeed" 'techo-lb-error)
(define-error 'techo-lb-write-in-transaction "A file write while a store transaction is open" 'techo-lb-error)
(define-error 'techo-lb-reentered "A worker write began inside another" 'techo-lb-error)
(define-error 'techo-lb-write-failed "A worker write failed" 'techo-lb-error)
(define-error 'techo-lb-changed-underneath "The file changed after the worker read it" 'techo-lb-error)
(define-error 'techo-lb-not-a-write "Not a statement that changes rows" 'techo-lb-error)

;;;; The store

(defconst techo-lb-store-busy-ms 100
  "The store's busy timeout, in milliseconds (identity.md, `busy-bounded').")

(defun techo-lb-rows (db sql &optional values)
  "The rows of SQL with VALUES on DB, through a cursor; nil for none.
A cursor signals on any step that fails.  `sqlite-select' as a list
returns no rows and no error when a step finds the database busy, and
`sqlite-execute' returns the rows read before a failing step, or a
change count for a query with no rows (traps.md)."
  (let ((set (sqlite-select db sql values 'set))
        rows row)
    (unwind-protect
        (while (setq row (sqlite-next set))
          (push row rows))
      (sqlite-finalize set))
    (nreverse rows)))

(defun techo-lb-value (db sql &optional values)
  "The first column of the first row of SQL with VALUES on DB, or nil."
  (caar (techo-lb-rows db sql values)))

(defconst techo-lb--not-a-write-re
  "\\`[ \t\n]*\\(?:select\\|values\\|explain\\|pragma\\|with\\|begin\\|commit\\|end\\|rollback\\|savepoint\\|release\\)\\>"
  "A statement that reads, or that opens or closes a transaction.")

(defun techo-lb-exec (db sql &optional values)
  "Run SQL with VALUES on DB, a write, and return its change count.
The store's one write path, for statements that change rows.  A read
through it signals `techo-lb-not-a-write': `sqlite-execute' answers a
query with the rows
read before a failing step, or with a change count when there are none
\(traps.md).  So does a transaction statement: transactions are
`techo-lb-transaction''s alone."
  (when (let ((case-fold-search t)) (string-match-p techo-lb--not-a-write-re sql))
    (signal 'techo-lb-not-a-write (list sql)))
  (let ((result (sqlite-execute db sql values)))
    (unless (integerp result)
      (signal 'techo-lb-not-a-write (list sql)))
    result))

(defun techo-lb-set (db pragma value)
  "Set PRAGMA to VALUE on DB, read it back, and signal unless it took.
A malformed value is no error to SQLite: it becomes 0, or from SQLite
3.54 on the old value stays (traps.md)."
  (sqlite-execute db (format "PRAGMA %s=%s" pragma value))
  (let ((got (techo-lb-value db (format "PRAGMA %s" pragma))))
    (unless (equal (format "%s" got) (format "%s" value))
      (error "PRAGMA %s is %S, not %S" pragma got value))
    got))

(defun techo-lb-open-store (file)
  "Open the SQLite store FILE: WAL, `synchronous=FULL', a bounded busy wait.
Each pragma is read back."
  (let ((db (sqlite-open file)))
    (techo-lb-set db "busy_timeout" techo-lb-store-busy-ms)
    (techo-lb-set db "journal_mode" "wal")
    (techo-lb-set db "synchronous" 2)
    db))

(defvar techo-lb--open nil
  "The stores with a transaction open through `techo-lb-transaction'.")

(defun techo-lb-call-in-transaction (db thunk)
  "Call THUNK in one transaction on DB: commit, or roll back on any exit.
A second transaction on DB while this one is open signals
`techo-lb-nested'.  SQLite has no nested BEGIN; Emacs's
`with-sqlite-transaction' ignores the failed inner BEGIN, and the
inner COMMIT then commits the outer work (the review's L1).
`sqlite-transaction' and `sqlite-commit' return nil, not a signal,
when they fail, so both are checked: a failed BEGIN runs nothing, a
failed COMMIT rolls back and signals `techo-lb-transaction-failed'."
  (when (memq db techo-lb--open)
    (signal 'techo-lb-nested (list db)))
  (unless (eq (sqlite-transaction db) t)
    (signal 'techo-lb-transaction-failed (list 'begin db)))
  (let ((committed nil))
    (unwind-protect
        (let ((techo-lb--open (cons db techo-lb--open)))
          (prog1 (funcall thunk)
            (unless (eq (sqlite-commit db) t)
              (signal 'techo-lb-transaction-failed (list 'commit db)))
            (setq committed t)))
      (unless committed
        (sqlite-rollback db)))))

(defmacro techo-lb-transaction (db &rest body)
  "Run BODY in one transaction on DB; see `techo-lb-call-in-transaction'."
  (declare (indent 1) (debug t))
  `(techo-lb-call-in-transaction ,db (lambda () ,@body)))

;;;; Files

(defun techo-lb-attributes (file)
  "The attributes of the file FILE names, through a symbolic link; nil when none.
`file-attributes' describes a link itself, so a link's truename is asked;
any other name is not, since `file-truename' costs a call per directory."
  (let* ((non-essential t)
         (file (file-name-unquote file))
         (attributes (file-attributes file)))
    (if (stringp (file-attribute-type attributes))
        (file-attributes (file-truename file))
      attributes)))

(defun techo-lb-identity (file)
  "The inode and device of the file FILE names, through links; nil when it is gone."
  (let ((attributes (techo-lb-attributes file)))
    (and attributes (file-attribute-file-identifier attributes))))

(defun techo-lb-same-file-p (a b)
  "Non-nil when A and B name one file: one truename, or one inode and device."
  (or (let ((non-essential t))
        (equal (file-truename (file-name-unquote a)) (file-truename (file-name-unquote b))))
      (let ((identity (techo-lb-identity a)))
        (and identity (equal identity (techo-lb-identity b))))))

(defun techo-lb-read-bytes (file)
  "FILE's bytes, as a unibyte string."
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (insert-file-contents-literally file)
    (buffer-string)))

(defconst techo-lb--raw-byte (concat "[" (string #x3fff80) "-" (string #x3fffff) "]")
  "A regexp for a byte that did not decode as UTF-8.")

(defun techo-lb-decode (bytes)
  "BYTES, a managed file's, as text: (:text TEXT), or a refusal.
The Org contract's rules (`techo-body-decode', body-contract.md,
\"Writing bytes\"), each checked by a regexp: the contract's prototype
walks every character in Lisp, 0.29 ms for a 2 KB Note, which a scan of
2,000 cannot afford.  `techo-lb-decode-agrees-with-the-contract' holds
the two together.  A refusal is (:refused file-encoding :detail WHY): a
BOM, bytes that are not UTF-8, a NUL, CR LF line ends or bare CRs."
  (let ((text (decode-coding-string bytes 'utf-8-unix t)))
    (cond ((string-prefix-p (string #xfeff) text) (list :refused 'file-encoding :detail 'bom))
          ((string-match-p techo-lb--raw-byte text) (list :refused 'file-encoding :detail 'not-utf-8))
          ((string-search "\0" text) (list :refused 'file-encoding :detail 'nul))
          ((and (string-search "\n" text)
                (not (string-match-p "\\(?:\\`\\|[^\r]\\)\n" text)))
           (list :refused 'file-encoding :detail 'crlf))
          ((and (not (string-search "\n" text)) (string-search "\r" text))
           (list :refused 'file-encoding :detail 'cr))
          (t (list :text text)))))

(defun techo-lb-utf-8-coding-p (coding)
  "Return non-nil when CODING is UTF-8 with no BOM and Unix line ends.
A coding still to be decided (`undecided', what Emacs gives a buffer
holding only ASCII) counts: nothing in it says otherwise."
  (and (memq (coding-system-type coding) '(utf-8 undecided))
       (not (coding-system-get coding :bom))
       (let ((eol (coding-system-eol-type coding)))
         (or (vectorp eol) (eq eol 0)))))

(defun techo-lb-coding-cookie (file text)
  "The coding Emacs would read FILE in, from TEXT's own cookies; nil for none.
The first line's, the second's after a `#!' line, a Local Variables
list's, or any other source `find-auto-coding' honours."
  (with-temp-buffer
    (insert text)
    (goto-char (point-min))
    (let ((inhibit-message t) (message-log-max nil))
      (car (find-auto-coding file (buffer-size))))))

(defun techo-lb-read-text (file)
  "Return FILE's text by the Org contract's rules, and what the worker needs of it.
\(:text TEXT :attributes ATTRIBUTES :hash HASH), or (:refused
file-encoding :detail WHY ...).  The bytes are read raw and decoded as
strict UTF-8 (`techo-lb-decode'), never by Emacs's coding detection
\(S1).  A coding cookie for anything but UTF-8 refuses the file:
Emacs would read it otherwise, and the person's text would come back
double-encoded.  ATTRIBUTES are taken before the bytes are read, so a
change made after the read shows against them (S2)."
  (let* ((non-essential t)
         (attributes (techo-lb-attributes file))
         (bytes (techo-lb-read-bytes file))
         (decoded (techo-lb-decode bytes)))
    (if (plist-get decoded :refused)
        (append decoded (list :attributes attributes))
      (let ((coding (techo-lb-coding-cookie file (plist-get decoded :text))))
        (if (and coding (not (techo-lb-utf-8-coding-p coding)))
            (list :refused 'file-encoding :detail 'coding-cookie :coding coding :attributes attributes)
          (list :text (plist-get decoded :text) :attributes attributes
                :hash (secure-hash 'sha256 bytes)))))))

(defun techo-lb-same-version-p (a b)
  "Return non-nil when attributes A and B are one version of one file.
One inode and device, one size, one modification time to the nanosecond."
  (and a b
       (equal (file-attribute-file-identifier a) (file-attribute-file-identifier b))
       (eql (file-attribute-size a) (file-attribute-size b))
       (time-equal-p (file-attribute-modification-time a) (file-attribute-modification-time b))))

(defvar techo-lb-sync-function #'techo-lb--sync
  "Make a list of files and directories durable; signal when it cannot.")

(defun techo-lb--sync (paths)
  "Flush each of PATHS, files or directories, to stable storage.
Elisp can fsync only a file it writes; a directory, or a file written
before, goes through coreutils' `sync', which fsyncs each name given."
  (let ((status (apply #'call-process "sync" nil nil nil paths)))
    (unless (eq status 0)
      (signal 'techo-lb-write-failed (list 'sync paths status)))))

(defvar techo-lb--writing nil
  "The file a worker write is replacing, while it does.")

(defvar techo-lb--receipt nil
  "Set by `techo-lb-write-file' once its rename is done: its receipt.")

(defun techo-lb-write-file (file text &optional expected)
  "Replace FILE's contents with TEXT exactly, as UTF-8 with Unix line ends.
The text goes to a temporary dot file beside FILE's truename, written
with fsync on; that file is renamed over the truename (a symbolic
link keeps pointing at it), with FILE's mode bits, and the directory
is synced.  No hook runs, no lock file is made, no final newline is
added and no coding system is asked for.
EXPECTED, when given, is the file's attributes when it was read (see
`techo-lb-read-text').  Just before the rename the file is taken again;
another inode, size or modification time means another program wrote
it since: the write is abandoned and `techo-lb-changed-underneath'
signalled (S2).
Return the receipt (:attributes ATTRIBUTES :hash HASH): the temporary
file's attributes, taken before the rename, so the worker's own file's
inode and time, and the hash of the bytes written (S1, S2).
Refused: inside a store transaction (`techo-lb-write-in-transaction'),
inside another worker write (`techo-lb-reentered'), and a file with a
second hard link, which a rename would split (`techo-lb-write-failed')."
  (when techo-lb--open
    (signal 'techo-lb-write-in-transaction (list file)))
  (when techo-lb--writing
    (signal 'techo-lb-reentered (list techo-lb--writing file)))
  (let* ((non-essential t)
         (techo-lb--writing file)
         (real (file-truename (file-name-unquote file)))
         (dir (file-name-directory real))
         (attributes (file-attributes real))
         (bytes (encode-coding-string text 'utf-8-unix))
         (temp nil)
         (receipt nil))
    (when (and attributes (> (file-attribute-link-number attributes) 1))
      (signal 'techo-lb-write-failed (list 'hard-linked file)))
    (unwind-protect
        (progn
          (setq temp (make-temp-file (expand-file-name ".techo-write-" dir)))
          (let ((coding-system-for-write 'utf-8-unix)
                (write-region-inhibit-fsync nil)
                (write-region-annotate-functions nil)
                (write-region-post-annotation-function nil)
                (create-lockfiles nil))
            (write-region text nil temp nil 'silent))
          (set-file-modes temp (if attributes (file-modes real) (logand #o666 (default-file-modes))))
          (setq receipt (list :attributes (file-attributes temp) :hash (secure-hash 'sha256 bytes)))
          (when (and expected (not (techo-lb-same-version-p expected (file-attributes real))))
            (signal 'techo-lb-changed-underneath (list file)))
          (rename-file temp real t)
          (setq temp nil)
          (setq techo-lb--receipt receipt)
          (funcall techo-lb-sync-function (list dir))
          receipt)
      (when (and temp (file-exists-p temp))
        (delete-file temp)))))

;;;; Buffers

(defun techo-lb-buffers (file)
  "Every live buffer visiting FILE under any name.
A buffer counts when its file's truename is FILE's, through a symbolic
link, or when its file number is FILE's inode and device, through a
hard link.  `get-file-buffer' matches the name alone (the review's L11;
L14).  A `/:' quoted name is unquoted first.  A buffer visiting a
remote file is never looked at: its truename would ask TRAMP to
connect, or to prompt; a tree on a remote name is not supported."
  (let* ((non-essential t)
         (truename (file-truename (file-name-unquote file)))
         (identity (techo-lb-identity file)))
    (cl-remove-if-not
     (lambda (buffer)
       (let ((name (buffer-file-name buffer)))
         (and name
              (not (file-remote-p name))
              (or (equal (file-truename (file-name-unquote name)) truename)
                  (and identity
                       (equal (buffer-local-value 'buffer-file-number buffer) identity))))))
     (buffer-list))))

(defun techo-lb-buffer-moved-p (buffer file)
  "Return non-nil when BUFFER no longer visits FILE by name.
BUFFER was found for FILE by its file number.
The file was renamed outside Emacs: the buffer is stale, and a save of
it would bring the old name back (S2)."
  (not (techo-lb-same-file-p (buffer-file-name buffer) file)))

(defun techo-lb-buffer (file)
  "A live buffer visiting FILE under any name, or nil."
  (car (techo-lb-buffers file)))

(defun techo-lb-dirty-p (file)
  "Non-nil when any buffer visiting FILE, under any name, is modified."
  (cl-some #'buffer-modified-p (techo-lb-buffers file)))

(defun techo-lb-replace-and-write (file start end text &optional written expected)
  "Replace START..END of the current buffer with TEXT, then write it to FILE.
The current buffer holds FILE's whole text: the live buffer visiting
FILE, unmodified and equal to the disk, or a temporary buffer.

In a live buffer the change goes through `replace-region-contents',
so point, the mark, narrowing and folding outside the changed text
stay; it takes no lock file; and it is no undo step: the edit is
recorded only for `atomic-change-group', and on success the undo list
is emptied, so `undo' cannot put the remote text back as a local edit.
The buffer is then marked saved from the write's receipt: the
modification time and file number of the worker's own file, taken
before its rename, never a stat afterwards, which could be another
program's file; Emacs then asks before the person's next save goes over
it (S1).  A buffer whose coding was still undecided is marked UTF-8.

WRITTEN, when given, is called after the buffer changed and before
the file is written; EXPECTED is passed to `techo-lb-write-file'.  A
failure before the file is replaced puts the buffer's text, modified
flag and undo list back, and signals.  A failure after it (the
directory sync) keeps the new text, which the disk now holds, marks the
buffer saved, and signals.  Return the write's receipt."
  (let* ((visiting (and buffer-file-name (techo-lb-same-file-p buffer-file-name file)))
         (undo buffer-undo-list)
         (modified (buffer-modified-p))
         (old (buffer-substring-no-properties start end))
         (create-lockfiles nil)
         (changed nil)
         (techo-lb--receipt nil)
         (receipt nil))
    (cl-flet ((mark-saved (receipt)
                (when visiting
                  (let ((attributes (plist-get receipt :attributes)))
                    (set-visited-file-modtime (file-attribute-modification-time attributes))
                    (setq buffer-file-number (file-attribute-file-identifier attributes)))
                  (when (eq (coding-system-type buffer-file-coding-system) 'undecided)
                    (setq buffer-file-coding-system
                          (coding-system-change-text-conversion buffer-file-coding-system 'utf-8)))
                  (set-buffer-modified-p nil)
                  (unless (eq undo t) (setq buffer-undo-list nil)))))
      (condition-case err
          (save-restriction
            (widen)
            (let ((buffer-undo-list nil))
              (atomic-change-group
                (replace-region-contents start end (lambda () text))))
            (setq changed t)
            (when written (funcall written))
            (setq receipt (techo-lb-write-file file (buffer-substring-no-properties (point-min) (point-max)) expected))
            (mark-saved receipt)
            receipt)
        (error
         (save-restriction
           (widen)
           (cond ((and changed techo-lb--receipt)
                  (mark-saved techo-lb--receipt))
                 (changed
                  (let ((buffer-undo-list t))
                    (replace-region-contents start (+ start (length text)) (lambda () old)))
                  (set-buffer-modified-p modified)
                  (setq buffer-undo-list undo))))
         (signal (car err) (cdr err)))))))

;;;; Reading Org text

(defvar techo-lb--org-buffer nil
  "The hidden buffer Org text is read in, reused from file to file.")

(defvar techo-lb--org-buffer-busy nil
  "Non-nil while `techo-lb-with-org-text' uses the hidden buffer.")

(defvar techo-lb--org-options nil
  "Non-nil when the hidden buffer holds Org options read from a file's keywords.")

(defconst techo-lb--org-option-re
  (concat "^[ \t]*#\\+"
          (regexp-opt '("TODO" "SEQ_TODO" "TYP_TODO" "STARTUP" "SETUPFILE" "PROPERTY" "FILETAGS"
                        "TAGS" "LINK" "CATEGORY" "ARCHIVE" "COLUMNS" "PRIORITIES" "CONSTANTS"
                        "DRAWERS" "EXCLUDE_TAGS" "SELECT_TAGS")
                      t)
          ":")
  "A keyword line that changes how Org reads the rest of its file.")

(defun techo-lb--org-buffer ()
  "The hidden Org buffer, made once with no mode hook run."
  (unless (buffer-live-p techo-lb--org-buffer)
    (setq techo-lb--org-buffer (generate-new-buffer " *techo-org-text*" t))
    (with-current-buffer techo-lb--org-buffer
      (buffer-disable-undo)
      (delay-mode-hooks (org-mode))))
  techo-lb--org-buffer)

(defun techo-lb-call-with-org-text (text thunk)
  "Call THUNK in an Org buffer holding TEXT, at its start, with no mode hook.
One hidden buffer is reused, so Org's mode setup runs once rather than
per file; the buffer's Org options are read again when TEXT, or the
text before it, has keywords that set them.  A nested call gets a fresh
buffer of its own."
  (if techo-lb--org-buffer-busy
      (with-temp-buffer
        (insert text)
        (delay-mode-hooks (org-mode))
        (goto-char (point-min))
        (funcall thunk))
    (let ((techo-lb--org-buffer-busy t)
          (options (let ((case-fold-search t)) (string-match-p techo-lb--org-option-re text))))
      (with-current-buffer (techo-lb--org-buffer)
        (let ((inhibit-read-only t))
          (erase-buffer)
          (insert text))
        ;; 0.11 ms a file: only when this text, or the last, sets options.
        (when (or options techo-lb--org-options)
          (org-set-regexps-and-options)
          (setq techo-lb--org-options options))
        (org-element-cache-reset)
        (goto-char (point-min))
        (funcall thunk)))))

(defmacro techo-lb-with-org-text (text &rest body)
  "Run BODY in an Org buffer holding TEXT; see `techo-lb-call-with-org-text'."
  (declare (indent 1) (debug t))
  `(techo-lb-call-with-org-text ,text (lambda () ,@body)))

;;;; The scan: which files, and what each holds

(defconst techo-lb-conflict-copy-patterns
  '((syncthing . "\\.sync-conflict-[0-9]\\{8\\}-[0-9]\\{6\\}-[0-9A-Z]\\{7\\}")
    (dropbox . " ([^()]*\\(?:conflicted copy\\|Case Conflict\\|Selective Sync Conflict\\)[^()]*)")
    (owncloud . "_conflict-[0-9]\\{8\\}-[0-9]\\{6\\}"))
  "The names a sync tool gives its copy of a file in conflict.
Syncthing: NAME.sync-conflict-YYYYMMDD-HHMMSS-DEVICE.EXT.  Dropbox:
NAME (WHO's conflicted copy YYYY-MM-DD).EXT, and (Case Conflict) and
\(Selective Sync Conflict); Nextcloud's NAME (conflicted copy DATE
TIME).EXT matches it too.  Older ownCloud: NAME_conflict-DATE-TIME.EXT.
From each tool's documentation, not run here.")

(defun techo-lb-skip-reason (name)
  "Return why the scan skips the file NAME, a name with no directory, or nil.
`lock' for an Emacs lock link (.#NAME), `dot' for any other dot file,
`auto-save' (#NAME#), `backup' (NAME~ and NAME.~N~), the sync tool's
name for its conflict copy, `not-org' for anything not ending in .org
and no Org file's archive file (`techo-lb-archive-source')."
  (let ((case-fold-search t))
    (cond ((string-prefix-p ".#" name) 'lock)
          ((string-prefix-p "." name) 'dot)
          ((and (string-prefix-p "#" name) (string-suffix-p "#" name)) 'auto-save)
          ((string-suffix-p "~" name) 'backup)
          ((cl-loop for (tool . pattern) in techo-lb-conflict-copy-patterns
                    thereis (and (string-match-p pattern name) tool)))
          ((not (or (string-suffix-p ".org" name) (techo-lb-archive-source name))) 'not-org))))

(defun techo-lb-archive-source (name)
  "Return the Org file whose archive file NAME is, or nil.
NAME is a name with no directory.  Org's default archive location,
`%s_archive', puts the subtrees archived from NOTE.org in
NOTE.org_archive, so the scan no longer skips that file (M3e0, A3): it
lists and reads it as one more Org file.  Nothing here reads it under
NOTE.org's context yet; that is M3e6's.  Case counts, as it does for
.org."
  (let ((case-fold-search nil))
    (and (string-match "\\`\\(.+\\.org\\)_archive\\'" name)
         (match-string 1 name))))

(defun techo-lb-listing (tree)
  "List the Org files to scan under TREE, sorted, each once, with its attributes.
Each is (FILE . ATTRIBUTES), the attributes through a link, nil for a
link that names nothing.  Dot directories are not entered (.git,
.stversions, .dropbox.cache); a symbolic link to a directory is not
followed; a file reached by two names, a link or a hard link, is
listed once, under its own name rather than a link's."
  (let ((seen (make-hash-table :test #'equal))
        (candidates nil)
        (listing nil)
        (non-essential t))
    (dolist (file (techo-lb--walk tree))
      (unless (techo-lb-skip-reason (file-name-nondirectory file))
        (let* ((own (file-attributes file))
               (link (stringp (file-attribute-type own))))
          (push (list file link (if link (file-attributes (file-truename file)) own)) candidates))))
    (dolist (candidate (sort candidates (lambda (a b)
                                          (if (eq (nth 1 a) (nth 1 b)) (string< (car a) (car b)) (nth 1 b)))))
      (pcase-let* ((`(,file ,_ ,attributes) candidate)
                   (key (if attributes (file-attribute-file-identifier attributes) (file-truename file))))
        (unless (gethash key seen)
          (puthash key t seen)
          (push (cons file attributes) listing))))
    (sort listing (lambda (a b) (string< (car a) (car b))))))

(defun techo-lb--walk (tree)
  "Every file under TREE outside dot directories.
Links to directories are not followed."
  (directory-files-recursively
   tree "" nil
   (lambda (dir)
     (not (string-prefix-p "." (file-name-nondirectory (directory-file-name dir)))))))

(defun techo-lb-list-files (tree)
  "List the Org files to scan under TREE; see `techo-lb-listing'."
  (mapcar #'car (techo-lb-listing tree)))

(defun techo-lb-conflict-copies (tree)
  "The sync tools' conflict copies under TREE, as (FILE . TOOL), sorted.
The scan does not index them, so no ID in them flips the index, but
the shell shows them to the person: a copy may hold the other device's
only edit, and the client does not merge it (L7)."
  (let ((non-essential t) copies)
    (dolist (file (techo-lb--walk tree))
      (let ((reason (techo-lb-skip-reason (file-name-nondirectory file))))
        (when (assq reason techo-lb-conflict-copy-patterns)
          (push (cons file reason) copies))))
    (sort copies (lambda (a b) (string< (car a) (car b))))))

(defun techo-lb-conflict-markers-p (text)
  "Return non-nil when TEXT has a merge conflict as git writes one."
  (let ((case-fold-search nil))
    (and (string-match "^<<<<<<<\\(?: \\|$\\)" text)
         (string-match "^=======$" text (match-end 0))
         (string-match "^>>>>>>>\\(?: \\|$\\)" text (match-end 0))
         t)))

(defun techo-lb-read-file (file read)
  "Read FILE with READ and return what the scan learns of it.
READ is called with FILE in an Org buffer holding the file's text and
returns a list of rows, each starting with a node ID.  The result is
\(FILE :rows ROWS), (FILE :refused WHY) for text the contract refuses
or git conflict markers, or (FILE :error ERR).  An error is kept with
its file: one unreadable file never stops the scan (the review's L7)."
  (condition-case err
      (let ((decoded (techo-lb-read-text file)))
        (cond ((plist-get decoded :refused)
               (list file :refused (plist-get decoded :detail)))
              ((techo-lb-conflict-markers-p (plist-get decoded :text))
               (list file :refused 'conflict-markers))
              (t (list file :rows (techo-lb-with-org-text (plist-get decoded :text)
                                    (funcall read file))))))
    (error (list file :error err))))

(defun techo-lb-identity-conflicts (results)
  "The node IDs RESULTS hold in two files, or twice in one: ((ID FILE...) ...).
Each is an identity conflict: both copies are blocked, neither is
indexed or uploaded, until the person keeps one."
  (let ((where (make-hash-table :test #'equal))
        conflicts)
    (dolist (result results)
      (when (eq (nth 1 result) :rows)
        (dolist (row (nth 2 result))
          (push (car result) (gethash (car row) where)))))
    (maphash (lambda (id files)
               (when (cdr files)
                 (push (cons id (sort (copy-sequence files) #'string<)) conflicts)))
             where)
    (sort conflicts (lambda (a b) (string< (car a) (car b))))))

(defvar techo-lb-scan-chunk 10
  "Files read per chunk of a scan, between yields (local-boundary.md, L12).
Small enough that a chunk with a garbage collection in it stays within
`techo-lb-scan-chunk-budget'.")

(defconst techo-lb-scan-chunk-budget 0.04
  "Seconds one chunk of a scan may take, a garbage collection included (L12).")

(defconst techo-lb-index-budget 0.06
  "Seconds the index transaction ending a cold scan may take (L12).
Measured for 2,000 Notes.")

(defvar techo-lb-yield-function #'ignore
  "Called between two chunks of a scan, with no store transaction open.
Production runs the next chunk from a timer, so input is read between
chunks; the prototype's runs go straight on.")

(defun techo-lb-in-chunks (items size fn)
  "Call FN with each chunk of at most SIZE of ITEMS; yield between chunks.
Yielding calls `techo-lb-yield-function'.
Return the results of FN, in order, and the longest chunk's seconds, as
\(RESULTS . WORST).  Nothing may hold a store transaction across a
yield: a timer could run a save hook's transaction inside it."
  (let ((results nil) (worst 0.0) (first t))
    (while items
      (unless first
        (when techo-lb--open
          (signal 'techo-lb-nested (list 'yield-in-transaction)))
        (funcall techo-lb-yield-function))
      (setq first nil)
      (let ((chunk (seq-take items size))
            (start (float-time)))
        (setq items (nthcdr size items))
        (push (funcall fn chunk) results)
        (setq worst (max worst (- (float-time) start)))))
    (cons (nreverse results) worst)))

;;;; External changes

(defun techo-lb-status (attributes)
  "A file's status from its ATTRIBUTES, as one comparable value; nil for none.
Size, modification and status-change times, inode and device: a write
that restores the modification time still changes the status-change
time."
  (and attributes
       (prin1-to-string
        (list (file-attribute-size attributes)
              (time-convert (file-attribute-modification-time attributes) 'list)
              (time-convert (file-attribute-status-change-time attributes) 'list)
              (file-attribute-file-identifier attributes)))))

(defun techo-lb-stat (file)
  "Return FILE's status through a link, as `techo-lb-status' does; nil if gone."
  (techo-lb-status (techo-lb-attributes file)))

(defun techo-lb-hash (file)
  "The SHA-256 of FILE's bytes."
  (secure-hash 'sha256 (techo-lb-read-bytes file)))

(defun techo-lb-store-init (db)
  "Create the local boundary's prototype tables in DB, if they are missing.
One row per file: its status and the hash of its bytes, as last
recorded by the scan or by a worker write; one per installation: its
heartbeat counter."
  (techo-lb-exec db "CREATE TABLE IF NOT EXISTS lb_file (path TEXT PRIMARY KEY, stat TEXT, hash TEXT)")
  (techo-lb-exec db "CREATE TABLE IF NOT EXISTS lb_installation (id TEXT PRIMARY KEY, seq INTEGER NOT NULL)"))

(defun techo-lb-record (db file &optional receipt)
  "Record FILE's status and hash as known to DB, or forget a FILE that is gone.
The scan records what it indexed, from the disk.  A worker records its
own write with its acknowledgment from the write's RECEIPT: the hash of
the bytes it wrote and its own file's status before the rename, never
the disk afterwards, which another program may have written since
\(S2).  So neither looks like a change made outside, and a later file
that is not the worker's does.  The rename moves the status-change
time, so the next pass finds the worker's own file `touched', its
bytes the worker's."
  (let ((stat (if receipt (techo-lb-status (plist-get receipt :attributes)) (techo-lb-stat file))))
    (if (null stat)
        (techo-lb-exec db "DELETE FROM lb_file WHERE path=?" (list file))
      (techo-lb-exec db "INSERT INTO lb_file VALUES (?,?,?)
                          ON CONFLICT(path) DO UPDATE SET stat=excluded.stat, hash=excluded.hash"
                     (list file stat (if receipt (plist-get receipt :hash) (techo-lb-hash file)))))))

(defun techo-lb-scope-unavailable (tree account known &optional files)
  "Why TREE cannot be scanned now, or nil when it can.
ACCOUNT is the account the store binds it to, KNOWN the number of files
the store holds for it, FILES the tree's listing when already made.  A
tree that is gone or unmounted, unreadable, bound to no account or
another one, or empty where files were known is unavailable: nothing in
it is marked missing (the review's L8).  A remote tree is not
supported, and is asked nothing: TRAMP would connect, or prompt."
  (cond ((file-remote-p tree) 'remote)
        ((not (file-directory-p tree)) 'no-tree)
        ((not (file-readable-p tree)) 'unreadable)
        ((not (equal (techo-shell-read-marker tree) (list 'marker account))) 'marker)
        ((and (> known 0) (null (or files (techo-lb-list-files tree)))) 'empty)))

(defun techo-lb-detect (db tree account)
  "What changed under TREE since DB recorded each file, read as cheaply as can be.
ACCOUNT is the tree's bound account.  Return (unavailable WHY) when
`techo-lb-scope-unavailable' says so, with nothing read; else an
alist (FILE . CHANGE), sorted, for the files that changed: `new',
`changed' (its bytes differ), `touched' (its status changed, its bytes
did not), `missing'.  Only a file whose status changed is hashed.
Nothing is recorded here: the index records what it took."
  (let* ((non-essential t)
         (known (techo-lb-rows db "SELECT path, stat, hash FROM lb_file"))
         ;; The cheap checks first; the tree is listed once.
         (why (techo-lb-scope-unavailable tree account 0))
         (listing (and (not why) (techo-lb-listing tree))))
    (when (and (not why) known (null listing))
      (setq why 'empty))
    (if why
        (list 'unavailable why)
      (let ((recorded (make-hash-table :test #'equal :size (length known)))
            (listed (make-hash-table :test #'equal :size (length listing)))
            (changes nil))
        (dolist (row known) (puthash (car row) row recorded))
        (pcase-dolist (`(,file . ,attributes) listing)
          (puthash file t listed)
          (let ((row (gethash file recorded)))
            (cond ((null row) (push (cons file 'new) changes))
                  ((equal (nth 1 row) (techo-lb-status attributes)))
                  ((equal (nth 2 row) (techo-lb-hash file)) (push (cons file 'touched) changes))
                  (t (push (cons file 'changed) changes)))))
        (dolist (row known)
          (unless (gethash (car row) listed)
            (push (cons (car row) 'missing) changes)))
        (sort changes (lambda (a b) (string< (car a) (car b))))))))

(defun techo-lb-classify-node (image base history)
  "How a node's saved IMAGE stands to what the server agreed; each a hash.
BASE is the current agreed image's hash, HISTORY the older agreed
ones, as (REVISION . HASH), newest first.  `unchanged' when IMAGE is
the base; (rollback REVISION) when it is an older agreed image and not
the base: a backup or a git restore, which would overwrite newer server
edits if uploaded, so it goes to review; else `edited'."
  (cond ((equal image base) 'unchanged)
        ((rassoc image history) (list 'rollback (car (rassoc image history))))
        (t 'edited)))

(defconst techo-lb-bulk-threshold 20
  "Nodes changed outside Emacs in one pass above which the client asks.
A product choice (local-boundary.md, J4).")

(defun techo-lb-external-plan (nodes &optional threshold)
  "What to do with NODES changed outside Emacs in one detection pass.
Each is (ID IMAGE BASE HISTORY), hashes as for `techo-lb-classify-node'.
Return (:upload IDS :review ((ID . REVISION)...) :held IDS).  A
rollback always goes to review.  When more edited nodes than THRESHOLD
\(default `techo-lb-bulk-threshold') changed, none uploads: all are
held until the person says to send them."
  (let ((threshold (or threshold techo-lb-bulk-threshold))
        edited review)
    (dolist (node nodes)
      (pcase (techo-lb-classify-node (nth 1 node) (nth 2 node) (nth 3 node))
        ('edited (push (car node) edited))
        (`(rollback ,revision) (push (cons (car node) revision) review))))
    (setq edited (nreverse edited) review (nreverse review))
    (if (> (length edited) threshold)
        (list :upload nil :review review :held edited)
      (list :upload edited :review review :held nil))))

(defun techo-lb-watch (tree callback)
  "Watch each directory the scan enters under TREE; call CALLBACK with a file.
CALLBACK gets the name of a file that changed, was made, deleted or
renamed, when the scan would read it.  Return the watches; nil when
this Emacs has no notification library, and a timed status pass is then
the only detection.  Notifications are hints: they can be lost or
overflow, so the start's scan and the timed pass stay the rule.
inotify does not watch a tree: a directory made later needs its own
watch, which this prototype does not add."
  (when file-notify--library
    (let ((dirs (cons tree (seq-filter #'file-directory-p
                                       (directory-files-recursively
                                        tree "" t
                                        (lambda (dir)
                                          (not (string-prefix-p "." (file-name-nondirectory
                                                                     (directory-file-name dir))))))))))
      (mapcar (lambda (dir)
                (file-notify-add-watch
                 dir '(change)
                 (lambda (event)
                   (dolist (file (cddr event))
                     (when (and (stringp file)
                                (not (techo-lb-skip-reason (file-name-nondirectory file))))
                       (funcall callback file))))))
              (cl-remove-if (lambda (dir) (string-prefix-p "." (file-name-nondirectory (directory-file-name dir))))
                            dirs)))))

;;;; Two running clients on one synced tree

(defconst techo-lb-beat-period 300
  "Seconds between a running client's heartbeats (local-boundary.md, J5).")

(defconst techo-lb-beat-oldest 86400
  "A heartbeat older than this by the writer's clock is never a live client's.
The only use of the writer's clock: a skew larger than this is not detected.")

(defconst techo-lb-beat-prefix ".techo-alive-"
  "A heartbeat's file name in the Techo directory: this, then the installation.")

(defun techo-lb-peers-decide (me seq now beats memory)
  "Decide whether another client syncs this tree; return (DECISION . MEMORY).
ME is this installation, SEQ the number of its own last heartbeat, NOW
this machine's clock in seconds.  BEATS are the heartbeats read from the
tree, each (INSTALLATION SEQ STATE TIME): STATE `running' or `stopped',
TIME by the writer's clock.  A sync tool's conflict copy of a heartbeat
comes as an installation named by its file.  MEMORY is what the last
call returned: for each installation watched, (INSTALLATION SEQ . SEEN),
the number last seen and when, by this clock.  It is not changed.

DECISION is (refuse X) when X's running heartbeat moved on while this
client watched; (wait X) while X's running heartbeat has not been
watched for two periods without moving; (adopt N) when a heartbeat in
this client's own name is ahead of SEQ and has not moved for two
periods (a data directory restored from a backup: carry on from N);
else `alone'.  A heartbeat in this client's own name that is ahead and
moves is a copy of this data directory running elsewhere: refused.  A
refusal lasts only while the other moves: a refused client keeps
watching.  Liveness is judged by this clock alone, so skew can make a
client wait, never let a live one pass; the writer's TIME only drops a
heartbeat older than `techo-lb-beat-oldest'."
  (let ((decisions nil)
        (memory (copy-alist memory))
        (period (* 2 techo-lb-beat-period)))
    (dolist (beat beats)
      (pcase-let ((`(,who ,number ,state ,time) beat))
        (let ((seen (cdr (assoc who memory))))
          (cond
           ((equal who me)
            (cond
             ((<= number seq)
              (setq memory (assoc-delete-all who memory)))
             ((and seen (> number (car seen)))
              (setf (alist-get who memory nil nil #'equal) (cons number now))
              (push (list 'refuse who) decisions))
             ((and seen (= number (car seen)))
              (push (if (< (- now (cdr seen)) period) (list 'wait who) (list 'adopt number)) decisions))
             (t
              (setf (alist-get who memory nil nil #'equal) (cons number now))
              (push (list 'wait who) decisions))))
           ((eq state 'stopped)
            (setq memory (assoc-delete-all who memory)))
           ((and seen (> number (car seen)))
            (setf (alist-get who memory nil nil #'equal) (cons number now))
            (push (list 'refuse who) decisions))
           ((and seen (= number (car seen)))
            (when (< (- now (cdr seen)) period)
              (push (list 'wait who) decisions)))
           ((> (- now time) techo-lb-beat-oldest)
            (setf (alist-get who memory nil nil #'equal) (cons number (- now period))))
           (t
            (setf (alist-get who memory nil nil #'equal) (cons number now))
            (push (list 'wait who) decisions))))))
    (cons (or (assq 'refuse decisions) (assq 'wait decisions) (assq 'adopt decisions) 'alone)
          memory)))

(defun techo-lb-beat (db tree me state now)
  "Write installation ME's next heartbeat, in STATE at NOW, into TREE.
Return its number.
The counter is committed in DB first, then the file is written, so this
client's own heartbeat is never ahead of its counter: a failed commit
writes no file, a failed write leaves the counter ahead (decision 9)."
  (let ((seq (techo-lb-transaction db
               (techo-lb-exec db "INSERT INTO lb_installation VALUES (?, 1)
                                  ON CONFLICT(id) DO UPDATE SET seq=seq+1" (list me))
               (techo-lb-value db "SELECT seq FROM lb_installation WHERE id=?" (list me)))))
    (techo-lb-write-beat tree me seq state now)
    seq))

(defun techo-lb-write-beat (tree me seq state now)
  "Write this installation ME's heartbeat number SEQ in STATE at NOW into TREE."
  (techo-lb-write-file (expand-file-name (concat techo-lb-beat-prefix me) tree)
                       (format "%s %d %s %d\n" me seq state now)))

(defun techo-lb-read-beats (tree)
  "The heartbeats in TREE, as `techo-lb-peers-decide' takes them.
A file named for an installation must hold that installation's whole
heartbeat; a torn one, or one with anything after it, is no heartbeat.
Any other file with the heartbeat prefix that holds a whole heartbeat
\(a sync tool's conflict copy of one, written by two machines) is
read as the heartbeat of an unnamed other installation, named by the
file, and judged by the same rule."
  (let (beats)
    (dolist (file (directory-files tree t (concat "\\`" (regexp-quote techo-lb-beat-prefix))))
      (let* ((name (file-name-nondirectory file))
             (who (substring name (length techo-lb-beat-prefix)))
             (text (ignore-errors (plist-get (techo-lb-read-text file) :text))))
        (when (and text
                   (string-match "\\`\\([0-9a-f-]+\\) \\([0-9]+\\) \\(running\\|stopped\\) \\([0-9]+\\)\n\\'" text))
          (let ((writer (match-string 1 text))
                (beat (list (string-to-number (match-string 2 text)) (intern (match-string 3 text))
                            (string-to-number (match-string 4 text)))))
            (cond ((equal writer who) (push (cons who beat) beats))
                  ((not (string-match-p "\\`[0-9a-f-]+\\'" who)) (push (cons name beat) beats)))))))
    (nreverse beats)))

(defun techo-lb-remove-leftover-temporaries (tree &optional keep)
  "Remove the worker's temporary files under TREE that no write in progress owns.
KEEP names those that a write in progress does own.  Return the files
removed, sorted.  A write killed before its rename leaves its
`.techo-write-' file; start-up recovery removes it (S3).  A sync tool
may have carried it to another device already, whose own start-up
removes it there."
  (let ((non-essential t) removed)
    (dolist (file (directory-files-recursively
                   tree "\\`\\.techo-write-" nil
                   (lambda (dir)
                     (not (string-prefix-p "." (file-name-nondirectory (directory-file-name dir)))))))
      (unless (member file keep)
        (delete-file file)
        (push file removed)))
    (sort removed #'string<)))

(provide 'techo-local-boundary)
;;; local-boundary.el ends here
