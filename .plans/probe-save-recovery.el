;;; probe-save-recovery.el --- Org and SQLite process-crash probe -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'org)
(require 'sqlite)

(defconst techo-probe-source (or load-file-name buffer-file-name))
(load (expand-file-name "org-tags.el" (file-name-directory techo-probe-source)) nil t)
(load (expand-file-name "local-boundary.el" (file-name-directory techo-probe-source)) nil t)
(defconst techo-probe-id "019ae000-0000-7000-8000-000000000001")

(defun techo-probe-check (condition format-string &rest args)
  (unless condition (error "%s" (apply #'format format-string args))))

(defun techo-probe-open (dir)
  "Open DIR's index as the local boundary opens a store: WAL, full sync, a bounded wait."
  (techo-lb-open-store (expand-file-name "index.db" dir)))

(defun techo-probe-init (db)
  (dolist (sql '("CREATE TABLE local (id TEXT PRIMARY KEY, generation INTEGER, body TEXT, tags TEXT)"
                 "CREATE TABLE base (id TEXT PRIMARY KEY, revision INTEGER, body TEXT, tags TEXT)"
                 "CREATE TABLE attempt (id TEXT PRIMARY KEY, expected INTEGER, generation INTEGER, body TEXT, tags TEXT)"
                 "CREATE TABLE correspondence (id TEXT PRIMARY KEY, raw_tags TEXT, accepted_tags TEXT)"))
    (techo-lb-exec db sql)))

(defun techo-probe-read-note (_file)
  "The fixture Note in the current Org buffer, as a list of one (ID BODY TAGS).
A minimal reader for the fixture's file drawer, title and body; nil for
a file that is no Note."
  (goto-char (point-min))
  (when (equal "note" (org-entry-get nil "TECHO_KIND"))
    (let* ((id (org-entry-get nil "ID"))
           (field (techo-org-tags-read))
           (tags (pcase (plist-get field :status)
                   ('absent nil)
                   ('present (techo-org-tags-encode (plist-get field :tags)))
                   (_ (error "Invalid fixture tags")))))
      (re-search-forward "^#\\+title:.*\n\n")
      (list (list id (buffer-substring-no-properties (point) (point-max)) tags)))))

(defun techo-probe-scan (db dir &optional before-commit)
  "Index each fixture Note under DIR; return what was not indexed.
The files are read first, in chunks with no transaction open
\(`techo-lb-in-chunks'): those `techo-lb-list-files' names, each error
kept with its file.  Then one transaction indexes them, calling
BEFORE-COMMIT, when given, before it commits.  An ID in two files is an
identity conflict: neither is indexed (the review's L7).  Return
\(:conflicts ((ID FILE...)...) :errors ((FILE WHAT DETAIL)...) :worst
SECONDS), the longest chunk's time, with :conflict-copies, the sync tools'
copies the scan skipped, for the person, and :index, the seconds the
index transaction held the store."
  (let* ((read (techo-lb-in-chunks (techo-lb-list-files dir) techo-lb-scan-chunk
                                   (lambda (files)
                                     (mapcar (lambda (file) (techo-lb-read-file file #'techo-probe-read-note))
                                             files))))
         (results (apply #'append (car read)))
         (conflicts (techo-lb-identity-conflicts results))
         (start (float-time)))
    (techo-lb-transaction db
      (dolist (result results)
        (when (eq (nth 1 result) :rows)
          (dolist (row (nth 2 result))
            (unless (assoc (car row) conflicts)
              (techo-lb-exec db
                              "INSERT INTO local VALUES (?,1,?,?)
                       ON CONFLICT(id) DO UPDATE SET
                         body=excluded.body, tags=excluded.tags, generation=local.generation+1
                       WHERE local.body <> excluded.body OR local.tags IS NOT excluded.tags"
                              row)
              (techo-lb-exec db "DELETE FROM correspondence WHERE id=? AND raw_tags IS NOT ?"
                              (list (car row) (nth 2 row)))))))
      (when before-commit (funcall before-commit)))
    (list :conflicts conflicts
          :errors (cl-remove-if (lambda (result) (eq (nth 1 result) :rows)) results)
          :conflict-copies (techo-lb-conflict-copies dir)
          :worst (cdr read)
          :index (- (float-time) start))))

(defun techo-probe-write (dir body &optional tags)
  (let ((buffer (find-file-noselect (expand-file-name "note.org" dir))))
    (with-current-buffer buffer
      (erase-buffer)
      (insert ":PROPERTIES:\n:ID: " techo-probe-id
              "\n:TECHO_KIND: note\n"
              (if tags (concat ":TECHO_TAGS: " (techo-org-tags-encode tags) "\n") "")
              ":END:\n#+title: Study\n\n" body)
      (save-buffer))
    (kill-buffer buffer)))

(defun techo-probe-cut (dir selected point)
  (when (eq selected point)
    (with-temp-file (expand-file-name "checkpoint" dir) (insert (symbol-name point)))
    ;; The driver starts a disposable child and checks the named checkpoint.
    (signal-process (emacs-pid) 9)
    (error "Child survived SIGKILL")))

(defun techo-probe-run-to-cut (source form dir cut)
  (with-temp-buffer
    (let ((status (call-process (expand-file-name invocation-name invocation-directory)
                                nil (list (current-buffer) t) nil "-Q" "--batch" "-l" source
                                "--eval" (prin1-to-string form))))
      (techo-probe-check (stringp status) "Child failed to reach signal: %S %s" status (buffer-string))))
  (techo-probe-check (equal (symbol-name cut)
                            (with-temp-buffer
                              (insert-file-contents-literally (expand-file-name "checkpoint" dir))
                              (buffer-string))) "Wrong checkpoint"))

(defun techo-probe-child (dir fixture cut)
  (let ((db (techo-probe-open dir))
        (make-backup-files nil)
        (create-lockfiles nil))
    (techo-probe-init db)
    (with-temp-file (expand-file-name "unmanaged.org" dir)
      (insert ":PROPERTIES:\n:ID: 019ae000-0000-7000-8000-000000000099\n:END:\n#+title: Private\n\nlocal only\n"))
    (when (memq fixture '(existing normalized tags-only omit-clear superseded))
      (techo-probe-write dir "draft A\n" (unless (eq fixture 'omit-clear) ["Work Space"]))
      (techo-probe-scan db dir)
      (techo-lb-exec db "INSERT INTO base VALUES (?,7,'original',?)"
                      (list techo-probe-id (if (memq fixture '(normalized superseded)) "[\"work-space\"]" "[\"work\"]")))
      (techo-lb-exec db "INSERT INTO attempt SELECT id,7,generation,body,tags FROM local")
      (when (memq fixture '(normalized superseded))
        (techo-lb-exec db "INSERT INTO correspondence VALUES (?, ?, ?)"
                        (list techo-probe-id "[\"Work Space\"]" "[\"work-space\"]"))))
    (techo-probe-write dir (if (memq fixture '(tags-only omit-clear)) "draft A\n" "draft B\n")
                       (pcase fixture ('absent nil) ((or 'empty 'omit-clear) []) ('normalized ["Work Space"])
                         (_ ["office" "日本"])))
    (techo-probe-cut dir cut 'after-save)
    (techo-probe-scan db dir (lambda () (techo-probe-cut dir cut 'before-commit)))
    (techo-probe-cut dir cut 'after-commit)))

(defun techo-probe-case (fixture cut)
  (let* ((dir (make-temp-file "techo-save-recovery-" t))
         (existing (memq fixture '(existing normalized tags-only omit-clear superseded)))
         (body (if (memq fixture '(tags-only omit-clear)) "draft A\n" "draft B\n"))
         (initial-tags (unless (eq fixture 'omit-clear) "[\"Work Space\"]"))
         (tags (pcase fixture ('absent nil) ((or 'empty 'omit-clear) "[]") ('normalized "[\"Work Space\"]")
                 (_ "[\"office\",\"日本\"]")))
         (expected (list (list techo-probe-id (if existing 2 1) body tags)))
         (previous (when existing (list (list techo-probe-id 1 "draft A\n" initial-tags))))
         (select-local "SELECT id,generation,body,tags FROM local")
         db)
    (unwind-protect
        (progn
          (techo-probe-run-to-cut techo-probe-source
                                  (list 'techo-probe-child dir (list 'quote fixture) (list 'quote cut))
                                  dir cut)
          (setq db (techo-probe-open dir))
          (techo-probe-check (equal (techo-lb-rows db select-local)
                                    (if (eq cut 'after-commit) expected previous))
                             "Unexpected state at reopen: %s %s" fixture cut)
          (dotimes (_ 2)
            (techo-probe-scan db dir)
            (techo-probe-check (equal (techo-lb-rows db select-local) expected)
                               "Recovery or repeat scan failed: %s %s" fixture cut)
            (techo-probe-check
             (equal (techo-lb-rows db "SELECT id,revision,body,tags FROM base")
                    (when existing (list (list techo-probe-id 7 "original"
                                              (if (memq fixture '(normalized superseded)) "[\"work-space\"]" "[\"work\"]")))))
             "Base changed: %s %s" fixture cut)
            (techo-probe-check
             (equal (techo-lb-rows db "SELECT id,expected,generation,body,tags FROM attempt")
                    (when existing (list (list techo-probe-id 7 1 "draft A\n" initial-tags))))
             "Frozen attempt changed: %s %s" fixture cut)
            (techo-probe-check
             (equal (techo-lb-rows db "SELECT raw_tags,accepted_tags FROM correspondence")
                    (when (eq fixture 'normalized) '(("[\"Work Space\"]" "[\"work-space\"]"))))
             "Normalization correspondence changed: %s %s" fixture cut))
          (princ (format "PASS %s / %s\n" fixture cut)))
      (when db (sqlite-close db))
      (delete-directory dir t))))

(defun techo-probe-save-recovery ()
  (unless (sqlite-available-p) (error "This Emacs needs built-in SQLite"))
  (dolist (fixture '(capture existing normalized absent empty tags-only omit-clear superseded))
    (dolist (cut '(after-save before-commit after-commit))
      (techo-probe-case fixture cut))))

;;; probe-save-recovery.el ends here
