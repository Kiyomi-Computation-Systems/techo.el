;;; probe-task-promotion.el --- Test crash recovery for Org task extraction -*- lexical-binding: t; -*-

(require 'org-id)
(defconst techo-promo-source (or load-file-name buffer-file-name))
(load (expand-file-name "probe-save-recovery.el" (file-name-directory techo-promo-source)) nil t)

;; Fixed UUIDv7 fixture for the single allocation performed at intent creation.
(defconst techo-promo-id "019ae000-0000-7000-8000-000000000002")
(defconst techo-promo-link (format "[[id:%s][Send proofs]]" techo-promo-id))
(defconst techo-promo-prefix
  (concat ":PROPERTIES:\n:ID: " techo-probe-id "\n:TECHO_KIND: note\n"
          ":TECHO_TAGS: [\"note-only\"]\n:END:\n"
          "#+title: Meeting\n\n* Work :ancestor:\n:PROPERTIES:\n:TECHO_TAGS: [\"ancestor-only\"]\n:END:\nOpening remarks.\n"))
(defconst techo-promo-subtree
  "** TODO Send proofs :press:\nDEADLINE: <2026-12-01 Tue>\n:PROPERTIES:\n:CLIENT: Maya\n:TECHO_TAGS: [\"press-work\",\"日本\"]\n:END:\nUse crème stock.\n*** Samples\n- [ ] Blue sheet\n")
(defconst techo-promo-tail "** TODO Send proofs\nDifferent job, same title.\n")
(defconst techo-promo-todos "#+title: TODOs\n* TODO Pay printer\nKeep this local.\n")
(defconst techo-promo-intent-schema
  "CREATE TABLE intent(id TEXT PRIMARY KEY, source_id TEXT, src0 TEXT, src1 TEXT,
                       entry TEXT, capture_started INTEGER NOT NULL DEFAULT 0, target TEXT)")

(defvar techo-promo-capture-file nil
  "The person's capture target, a file name relative to the fixture directory.
Nil is todos.org.  The real command reads the person's own setting.  An
intent records the target it was prepared for, and recovery writes
there, whatever the setting says by then.")

(defun techo-promo-target (dir)
  "The capture target for a promotion prepared now in DIR."
  (expand-file-name (or techo-promo-capture-file "todos.org") dir))

(defun techo-promo-entries (text id)
  "Return the Org heading subtrees in TEXT with the direct ID property ID."
  (with-temp-buffer
    (insert text) (org-mode)
    (org-element-map (org-element-parse-buffer) 'headline
      (lambda (heading)
        (goto-char (org-element-property :begin heading))
        (when (equal (org-entry-get nil "ID") id)
          (buffer-substring-no-properties (point) (save-excursion (org-end-of-subtree t t))))))))

(defun techo-promo-text (file)
  "FILE's text, read as the contract reads it: bytes, strict UTF-8 (S1)."
  (let ((read (techo-lb-read-text file)))
    (or (plist-get read :text) (error "The contract refuses %s: %S" file read))))

(defun techo-promo-save (file text)
  (let ((make-backup-files nil)
        (create-lockfiles nil)
        (buffer (find-file-noselect file)))
    (unwind-protect
        (with-current-buffer buffer
          (erase-buffer) (insert text) (save-buffer))
      (kill-buffer buffer))))

(defun techo-promo-prepare (db dir cut)
  "Record the promotion's intent, or refuse it.
Return `same-file', recording nothing, when the capture target is the
source Note itself under any name: its truename, or its inode through
a hard link (B4).  A Task heading in the Note's own text would make the
Note refused anyway (body-contract.md, F5)."
  (if (techo-lb-same-file-p (expand-file-name "meeting.org" dir) (techo-promo-target dir))
      'same-file
    (techo-promo--prepare db dir cut (techo-promo-target dir))))

(defun techo-promo--prepare (db dir cut target)
  (let* ((before (techo-promo-text (expand-file-name "meeting.org" dir)))
         (todos (techo-promo-text target))
         source-after target-after subtree)
    (with-temp-buffer
      (insert before) (org-mode) (goto-char (point-min))
      ;; Fixture selects the tagged heading. The real command starts at point.
      (re-search-forward "^\\*\\* TODO Send proofs :press:")
      (beginning-of-line)
      (let ((start (point)))
        (org-end-of-subtree t t)
        (setq subtree (delete-and-extract-region start (point)))
        (insert techo-promo-link "\n")
        (setq source-after (buffer-string))))
    (with-temp-buffer
      (insert todos) (org-mode) (goto-char (point-max))
      (let ((start (point)))
        (org-paste-subtree 1 subtree)
        (goto-char start)
        (org-entry-put nil "ID" techo-promo-id)
        (org-entry-put nil "TECHO_KIND" "task"))
      (setq target-after (buffer-string)))
    (let ((entries (techo-promo-entries target-after techo-promo-id)))
      (techo-probe-check (= 1 (length entries)) "Ambiguous target ID")
      (techo-lb-transaction db
        (techo-lb-exec db "INSERT INTO intent(id,source_id,src0,src1,entry,target) VALUES (?,?,?,?,?,?)"
                        (list techo-promo-id techo-probe-id before source-after (car entries) target))
        (techo-probe-cut dir cut 'before-intent-commit)))
    (techo-probe-cut dir cut 'intent-committed)
    'prepared))

(defun techo-promo-state (text before after)
  (cond ((equal text before) 'before)
        ((equal text after) 'after)
        (t 'diverged)))

(defun techo-promo-held-p (file)
  "Why FILE cannot be written by the promotion now, or nil.
`deferred' while a buffer visiting it, under any name, is modified:
the person's unsaved text is never overwritten or killed (L6).
`review' when a buffer visiting it no longer equals the disk."
  (let ((buffers (techo-lb-buffers file)))
    (cond ((cl-some #'buffer-modified-p buffers) 'deferred)
          ((cl-some (lambda (buffer)
                      (not (equal (with-current-buffer buffer
                                    (save-restriction (widen) (buffer-string)))
                                  (techo-promo-text file))))
                    buffers)
           'review))))

(defun techo-promo-write (file text)
  "Make TEXT FILE's whole content through the local boundary's write.
A live buffer visiting FILE is changed in place, its view kept, and
stays live; a closed file is replaced by rename."
  (let ((buffer (techo-lb-buffer file)))
    (if buffer
        (with-current-buffer buffer
          (save-restriction
            (widen)
            (techo-lb-replace-and-write file (point-min) (point-max) text)))
      (techo-lb-write-file file text))))

(defun techo-promo-acknowledge (db id)
  "The create of the promoted Task ID is acknowledged: drop its kept subtree."
  (techo-lb-exec db "DELETE FROM promoted WHERE id=?" (list id)))

(defun techo-promo-apply (db dir &optional cut)
  (let ((row (car (techo-lb-rows db "SELECT id,source_id,src0,src1,entry,capture_started,target FROM intent"))))
    (when row
      (pcase-let* ((`(,id ,source-id ,src0 ,src1 ,entry ,started ,target) row)
                   (src (expand-file-name "meeting.org" dir))
                   (dst (or target (expand-file-name "todos.org" dir)))
                   (held (or (techo-promo-held-p src) (techo-promo-held-p dst)))
                   (from (techo-promo-state (techo-promo-text src) src0 src1))
                   (current (techo-promo-text dst))
                   (matches (techo-promo-entries current id))
                   (to (cond ((and (= started 1) (equal matches (list entry))) 'after)
                             ((and (zerop started) (null matches)) 'before)
                             (t 'diverged))))
        (cond
         (held held)
         ((or (eq from 'diverged) (eq to 'diverged)
              (and (eq from 'after) (eq to 'before)))
          'review)
         (t
          (when (eq to 'before)
            ;; After this durable marker, absence could mean a user's deletion.
            (techo-lb-exec db "UPDATE intent SET capture_started=1 WHERE id=?" (list id))
            (techo-probe-cut dir cut 'before-task-write)
            (techo-promo-write dst (concat current
                                           (unless (or (string-empty-p current)
                                                       (string-suffix-p "\n" current)) "\n")
                                           entry)))
          (techo-probe-cut dir cut 'task-saved)
          (when (eq from 'before) (techo-promo-write src src1))
          (techo-probe-cut dir cut 'link-saved)
          ;; Both files durable before the create is published, as an acknowledgment's (S3).
          (funcall techo-lb-sync-function
                   (delete-dups (list dst src (file-name-directory (file-truename dst))
                                      (file-name-directory (file-truename src)))))
          (techo-lb-transaction db
            (techo-lb-exec db "INSERT INTO pending VALUES (?, 'create')" (list id))
            ;; A save before promotion may already have queued the source update.
            (techo-lb-exec db "INSERT INTO pending VALUES (?, 'update')
                                ON CONFLICT(id) DO UPDATE SET op=excluded.op" (list source-id))
            ;; The extracted subtree stays until the Task's create is acknowledged (B4).
            (techo-lb-exec db "CREATE TABLE IF NOT EXISTS promoted(id TEXT PRIMARY KEY, source_id TEXT, entry TEXT)")
            (techo-lb-exec db "INSERT INTO promoted VALUES (?,?,?) ON CONFLICT(id) DO NOTHING"
                            (list id source-id entry))
            (techo-lb-exec db "DELETE FROM intent WHERE id=?" (list id))
            (techo-probe-cut dir cut 'before-final-commit))
          (techo-probe-cut dir cut 'final-committed)
          'complete))))))

(defun techo-promo-child (dir cut)
  (let ((db (techo-probe-open dir)))
    (unless (car (techo-lb-rows db "SELECT id FROM intent"))
      (techo-promo-prepare db dir cut))
    (techo-promo-apply db dir cut)))

(defun techo-promo-interrupt (dir cut)
  (techo-probe-run-to-cut techo-promo-source (list 'techo-promo-child dir (list 'quote cut))
                          dir cut))

(defun techo-promo-verify (db dir &optional todos-prefix)
  (let ((file (expand-file-name "todos.org" dir)))
    (setq todos-prefix (or todos-prefix techo-promo-todos))
    (techo-probe-check (equal (techo-promo-text (expand-file-name "meeting.org" dir))
                              (concat techo-promo-prefix techo-promo-link "\n" techo-promo-tail))
                       "Incorrect source replacement")
    (with-temp-buffer
      (insert (techo-promo-text file)) (org-mode) (goto-char (point-min))
      (techo-probe-check (looking-at-p (regexp-quote todos-prefix)) "Unrelated Task changed")
      (goto-char (+ (point-min) (length todos-prefix)))
      (techo-probe-check (and (= (org-outline-level) 1)
                              (equal (org-get-todo-state) "TODO")
                              (equal (org-get-heading t t t t) "Send proofs")
                              (equal (org-get-tags nil t) '("press")))
                         "Heading or tags changed")
      (techo-probe-check (equal (org-entry-get nil "ID") techo-promo-id) "Wrong target ID")
      (techo-probe-check (equal (org-entry-get nil "TECHO_KIND") "task") "Wrong kind")
      (techo-probe-check (equal (techo-org-tags-read) '(:status present :tags ["press-work" "日本"]))
                         "Promoted direct Techo tags changed")
      ;; Remove just the two new properties and compare the entire extracted subtree.
      (org-entry-delete nil "ID")
      (org-entry-delete nil "TECHO_KIND")
      (beginning-of-line)
      (forward-line)
      (let ((actual (buffer-substring-no-properties (point) (point-max)))
            (expected (replace-regexp-in-string "^\\*" ""
                                                (substring techo-promo-subtree
                                                           (1+ (string-match "\n" techo-promo-subtree))))))
        (techo-probe-check (equal actual expected) "Target subtree mismatch: %S" actual)))
    ;; Resolve the actual link path through Org's ID lookup in the destination.
    (with-temp-buffer
      (insert (techo-promo-text (expand-file-name "meeting.org" dir))) (org-mode)
      (let* ((links (org-element-map (org-element-parse-buffer) 'link #'identity))
             (link (car links))
             (marker (org-id-find-id-in-file (org-element-property :path link) file 'marker)))
        (techo-probe-check (and (= 1 (length links)) (equal (org-element-property :type link) "id")
                                (markerp marker)
                                (equal file (buffer-file-name (marker-buffer marker))))
                           "Source link did not resolve to the extracted Task")
        (kill-buffer (marker-buffer marker)))))
  (techo-probe-check (equal (techo-lb-rows db "SELECT id,op FROM pending ORDER BY op")
                            (list (list techo-promo-id "create") (list techo-probe-id "update")))
                     "Unexpected pending work")
  (techo-probe-check (equal (mapcar #'car (techo-lb-rows db "SELECT id FROM promoted")) (list techo-promo-id))
                     "The promoted subtree was not kept for its create")
  (techo-probe-check (null (techo-lb-rows db "SELECT * FROM intent")) "Intent still present"))

(defun techo-promo-case (cut &optional variant)
  (let* ((dir (make-temp-file "techo-promotion-" t))
         (src (expand-file-name "meeting.org" dir))
         (dst (expand-file-name "todos.org" dir))
         (original (concat techo-promo-prefix techo-promo-subtree techo-promo-tail))
         db todos-prefix)
    (unwind-protect
        (progn
          (techo-promo-save src original)
          (techo-promo-save dst techo-promo-todos)
          (setq db (techo-probe-open dir))
          (techo-lb-exec db techo-promo-intent-schema)
          (techo-lb-exec db "CREATE TABLE pending(id TEXT PRIMARY KEY, op TEXT)")
          (sqlite-close db) (setq db nil)
          (techo-promo-interrupt dir cut)
          (when (eq variant 'second-crash) (techo-promo-interrupt dir 'link-saved))
          (setq db (techo-probe-open dir))
          (let ((linked (or (memq cut '(link-saved before-final-commit final-committed))
                            (eq variant 'second-crash)))
                (copied (memq cut '(task-saved link-saved before-final-commit final-committed))))
            (techo-probe-check (equal (techo-promo-text src)
                                      (if linked (concat techo-promo-prefix techo-promo-link "\n"
                                                         techo-promo-tail) original))
                               "Unexpected source state at %s" cut)
            (techo-probe-check (eq (null copied) (equal (techo-promo-text dst) techo-promo-todos))
                               "Unexpected capture file at %s" cut))
          (unless (eq cut 'final-committed)
            (techo-probe-check (null (techo-lb-rows db "SELECT * FROM pending")) "Partial publication"))
          (when (eq cut 'before-intent-commit)
            (techo-probe-check (and (equal (techo-promo-text src) original)
                                    (equal (techo-promo-text dst) techo-promo-todos)
                                    (null (techo-lb-rows db "SELECT * FROM intent")))
                               "Uncommitted intent changed files")
            ;; The user's command did not commit. Retry it explicitly.
            (techo-promo-prepare db dir nil))
          (pcase variant
            ('edit-source (append-to-file "New user edit.\n" nil src))
            ('edit-target (append-to-file "New user edit.\n" nil dst))
            ('remove-target (techo-promo-save dst techo-promo-todos))
            ('duplicate-target
             (let ((entry (car (techo-promo-entries (techo-promo-text dst) techo-promo-id))))
               (append-to-file entry nil dst)))
            ('edit-sibling
             (setq todos-prefix (string-replace "Pay printer" "Pay studio" techo-promo-todos))
             (techo-promo-save dst (string-replace techo-promo-todos todos-prefix (techo-promo-text dst)))))
          (if (or (eq cut 'before-task-write)
                  (memq variant '(edit-source edit-target remove-target duplicate-target)))
                (let ((left (techo-promo-text src)) (right (techo-promo-text dst)))
                  (dotimes (_ 2)
                    (techo-probe-check (eq 'review (techo-promo-apply db dir)) "Expected review")
                    (techo-probe-check (and (equal left (techo-promo-text src))
                                            (equal right (techo-promo-text dst))
                                            (techo-lb-rows db "SELECT id FROM intent")
                                            (null (techo-lb-rows db "SELECT * FROM pending")))
                                       "Divergent content or intent lost")))
            (dotimes (_ 2)
              (techo-promo-apply db dir)
              (techo-promo-verify db dir todos-prefix)))
          (princ (format "PASS %s%s\n" cut (if variant (format " / %s" variant) ""))))
      (when db (sqlite-close db))
      (delete-directory dir t))))

(defun techo-promo-absent-tags-case ()
  "A promoted TODO does not borrow the Note's, ancestor's or capture file's tags."
  (let* ((dir (make-temp-file "techo-promotion-tag-absence-" t))
         (techo-promo-subtree (string-replace ":TECHO_TAGS: [\"press-work\",\"日本\"]\n" "" techo-promo-subtree))
         db)
    (unwind-protect
        (progn
          (techo-promo-save (expand-file-name "meeting.org" dir)
                            (concat techo-promo-prefix techo-promo-subtree techo-promo-tail))
          (techo-promo-save (expand-file-name "todos.org" dir)
                            (concat ":PROPERTIES:\n:TECHO_TAGS: [\"capture-only\"]\n:END:\n"
                                    techo-promo-todos))
          (setq db (techo-probe-open dir))
          (techo-lb-exec db techo-promo-intent-schema)
          (techo-lb-exec db "CREATE TABLE pending(id TEXT PRIMARY KEY, op TEXT)")
          (techo-promo-prepare db dir nil)
          (techo-probe-check (eq (techo-promo-apply db dir) 'complete) "Missing-tag promotion failed")
          (with-temp-buffer
            (insert (techo-promo-text (expand-file-name "todos.org" dir))) (org-mode)
            (goto-char (point-min))
            (re-search-forward (concat "^[ \t]*:ID:[ \t]+" (regexp-quote techo-promo-id) "[ \t]*$"))
            (org-back-to-heading t)
            (techo-probe-check
             (equal (list (techo-org-tags-read) (org-get-tags nil t)) '((:status absent) ("press")))
             "Promoted Task borrowed inherited or file tags"))
          (princ "PASS promotion / absent direct Techo tags\n"))
      (when db (sqlite-close db))
      (delete-directory dir t))))

(defun techo-probe-task-promotion ()
  (dolist (cut '(before-intent-commit intent-committed before-task-write task-saved link-saved before-final-commit final-committed))
    (techo-promo-case cut))
  (dolist (variant '(second-crash edit-source edit-target remove-target duplicate-target edit-sibling))
    (techo-promo-case 'task-saved variant))
  (techo-promo-case 'intent-committed 'edit-sibling)
  (techo-promo-absent-tags-case))

;;; probe-task-promotion.el ends here
