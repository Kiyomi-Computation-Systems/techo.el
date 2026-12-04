;;; incoming-write.el --- Incoming file/SQLite protocol probe -*- lexical-binding: t; -*-

(defconst techo-in-source (or load-file-name buffer-file-name))
(load (expand-file-name "probe-save-recovery.el" (file-name-directory techo-in-source)) nil t)

(defconst techo-in-first "019ae000-0000-7000-8000-000000000001")
(defconst techo-in-second "019ae000-0000-7000-8000-000000000002")
(defconst techo-in-note "019ae000-0000-7000-8000-000000000003")
(defconst techo-in-tags "[\"office\",\"日本\"]")
(defconst techo-in-first-image
  (concat "* TODO First :native:\n:PROPERTIES:\n:ID: " techo-in-first
          "\n:TECHO_KIND: task\n:TECHO_TAGS: [\"work\"]\n:END:\nProse.\n** Checklist\n- [ ] Paper\n"))
(defconst techo-in-second-image
  (concat "* TODO Second :keep:\n:PROPERTIES:\n:ID: " techo-in-second
          "\n:TECHO_KIND: task\n:TECHO_TAGS: [\"work\"]\n:END:\nSibling prose.\n"))
(defconst techo-in-note-image
  (concat ":PROPERTIES:\n:ID: " techo-in-note
          "\n:TECHO_KIND: note\n:TECHO_TAGS: [\"work\"]\n:END:\n#+title: Note\n\n* Details\nNote prose.\n"))

(cl-defstruct techo-in-target id revision image tags payload)
(cl-defstruct techo-in-plan id token)

(defun techo-in-file-text (file)
  "FILE's bytes as UTF-8 text, with no coding detection.  For fixtures and specs."
  (decode-coding-string (techo-lb-read-bytes file) 'utf-8-unix))

(defun techo-in-disk-text (file)
  "FILE's text as the contract reads it, or nil when it refuses the file (S1)."
  (plist-get (techo-lb-read-text file) :text))

(defun techo-in-put-file (file text)
  (let ((coding-system-for-write 'utf-8)) (with-temp-file file (insert text))))

(defun techo-in-same-image-p (a b)
  (equal a b))

(defun techo-in-observe (file id)
  "Read a disk image by direct identity; retain whole-file evidence on refusal.
The text is the contract's reading; a file it refuses is kept as
evidence, its bytes read as UTF-8 where they can be."
  (let ((text (techo-in-disk-text file)))
    (if (not text)
        (list :status 'refused :image (techo-in-file-text file))
      (techo-lb-with-org-text text
        (let ((positions (techo-org-tags-positions id)))
          (if (/= (length positions) 1)
              (list :status 'identity :image (buffer-string))
            (goto-char (car positions))
            (list :status 'found :image (techo-org-tags-node-text))))))))

(defun techo-in-seed (db dir)
  (techo-lb-set db "journal_mode" "wal")
  (techo-lb-store-init db)
  (dolist (sql '("CREATE TABLE meta(cursor INTEGER, serial INTEGER)"
                 "INSERT INTO meta VALUES (41,0)"
                 "CREATE TABLE base(id TEXT PRIMARY KEY, file TEXT, revision INTEGER, image TEXT, tags TEXT, payload TEXT)"
                 "CREATE TABLE inbox(id TEXT PRIMARY KEY, required INTEGER)"
                 "CREATE TABLE intent(id TEXT PRIMARY KEY, token INTEGER, base_revision INTEGER, revision INTEGER, before_image TEXT, after_image TEXT, tags TEXT, payload TEXT)"
                 "CREATE TABLE review(id TEXT PRIMARY KEY, base_revision INTEGER, base_image TEXT, target_revision INTEGER, target_image TEXT, payload TEXT, local_image TEXT, reason TEXT, state TEXT)"))
    (techo-lb-exec db sql))
  (techo-in-put-file (expand-file-name "tasks.org" dir)
                     (concat "#+title: Tasks\n" techo-in-first-image techo-in-second-image))
  (techo-in-put-file (expand-file-name "note.org" dir) techo-in-note-image)
  (dolist (row (list (list techo-in-first "tasks.org" techo-in-first-image)
                     (list techo-in-second "tasks.org" techo-in-second-image)
                     (list techo-in-note "note.org" techo-in-note-image)))
    (techo-lb-exec db "INSERT INTO base VALUES (?,?,7,?,?,?)"
                    (list (nth 0 row) (expand-file-name (nth 1 row) dir) (nth 2 row)
                          "[\"work\"]" (format "{\"id\":\"%s\",\"revision\":7,\"tags\":[\"work\"]}" (car row))))))

(defun techo-in-notify (db id revision)
  "Inject an observation after feed ingestion; this is not a wire feed adapter."
  (techo-lb-exec db "INSERT INTO inbox VALUES (?,?) ON CONFLICT(id) DO UPDATE SET required=max(required,excluded.required)"
                  (list id revision)))

(defun techo-in-fixture-target (&optional id revision)
  (setq id (or id techo-in-first) revision (or revision 8))
  (let* ((before (if (equal id techo-in-note) techo-in-note-image techo-in-first-image))
         (after (string-replace "[\"work\"]" techo-in-tags before)))
    (make-techo-in-target :id id :revision revision :image after :tags techo-in-tags
                         :payload (format "{\"id\":\"%s\",\"revision\":%d,\"tags\":%s,\"body\":\"Prose.\",\"props\":{\"status\":\"TODO\"}}"
                                          id revision techo-in-tags))))

(defun techo-in-base (db id)
  (car (techo-lb-rows db "SELECT file,revision,image,tags,payload FROM base WHERE id=?" (list id))))

(defun techo-in-intent (db id)
  (car (techo-lb-rows db "SELECT token,base_revision,revision,before_image,after_image,tags,payload FROM intent WHERE id=?" (list id))))

(defun techo-in-dirty-p (file)
  "Non-nil when a buffer visiting FILE, under any name, is modified (L14)."
  (cl-some #'buffer-modified-p (techo-lb-buffers file)))

(defun techo-in-cache-stale-p (file)
  "Non-nil when a buffer visiting FILE, under any name, differs from the disk."
  (cl-some (lambda (buffer)
             (not (equal (with-current-buffer buffer
                           (save-restriction (widen) (buffer-string)))
                         (techo-in-disk-text file))))
           (techo-lb-buffers file)))

(defun techo-in-unwritable-p (file)
  "Non-nil when the person cannot write FILE: the worker does not either."
  (not (file-writable-p (file-truename file))))

(defun techo-in-target-valid-p (target)
  (condition-case nil
      (techo-lb-with-org-text (techo-in-target-image target)
        (let* ((positions (techo-org-tags-positions (techo-in-target-id target)))
               (payload (json-parse-string (techo-in-target-payload target) :object-type 'alist)))
          (and (= (length positions) 1)
               (progn (goto-char (car positions))
                      (equal (buffer-string) (techo-org-tags-node-text)))
               (eq (plist-get (techo-org-tags-read) :status) 'present)
               (equal (techo-org-tags-encode (plist-get (techo-org-tags-read) :tags))
                      (techo-in-target-tags target))
               (equal (alist-get 'id payload) (techo-in-target-id target))
               (equal (alist-get 'revision payload) (techo-in-target-revision target))
               (equal (techo-org-tags-encode (alist-get 'tags payload)) (techo-in-target-tags target)))))
    (error nil)))

(defun techo-in-prepare (db target &optional cut)
  "Persist a target and return a live-only permission to apply that intent."
  (let* ((id (techo-in-target-id target)) (base (techo-in-base db id))
         (needed (techo-lb-value db "SELECT required FROM inbox WHERE id=?" (list id))))
    (cond ((not (techo-in-target-valid-p target)) 'invalid)
          ((techo-in-dirty-p (car base)) 'deferred)
          ((or (not needed) (< (techo-in-target-revision target) needed)
               (<= (techo-in-target-revision target) (nth 1 base))
               (techo-in-intent db id)) 'stale)
          (t
           (let (token)
             (techo-lb-transaction db
               (techo-lb-exec db "UPDATE meta SET serial=serial+1")
               (setq token (techo-lb-value db "SELECT serial FROM meta"))
               (techo-lb-exec db "INSERT INTO intent VALUES (?,?,?,?,?,?,?,?)"
                               (list id token (nth 1 base) (techo-in-target-revision target)
                                     (nth 2 base) (techo-in-target-image target)
                                     (techo-in-target-tags target) (techo-in-target-payload target)))
               (techo-probe-cut (file-name-directory (car base)) cut 'before-intent-commit))
             (techo-probe-cut (file-name-directory (car base)) cut 'intent-committed)
             (make-techo-in-plan :id id :token token))))))

(defconst techo-in-state-reasons
  '("file-encoding" "file-owner" "file-unwritable" "directory-unwritable" "file-hard-linked"
    "buffer-read-only" "text-read-only")
  "Review reasons that a change to the file or its buffer can end.
A review for one of these holds until that state changes; then the
intent is tried again.  Any other review waits for the person.")

(defun techo-in-write-state (file)
  "What decides whether FILE can be written now, as one comparable string.
The file's status, its directory's status and modes, and for each
buffer visiting it: read-only or not, its modification tick, its coding
and where its first read-only text is."
  (let* ((non-essential t) (real (file-truename file)) (dir (file-name-directory real)))
    (prin1-to-string
     (list (techo-lb-stat real) (techo-lb-stat dir) (file-modes dir)
           (mapcar (lambda (buffer)
                     (with-current-buffer buffer
                       (list buffer-read-only (buffer-modified-tick) buffer-file-coding-system
                             (save-restriction (widen) (text-property-not-all (point-min) (point-max) 'read-only nil)))))
                   (techo-lb-buffers file))))))

(defun techo-in-release-review (db id)
  "Drop ID's review when its reason was a state of the file that has since changed.
An intent refused for its file's or buffer's state (a hard link, an
unwritable directory, a read-only buffer) is not tried again on every
pass, which loops; it waits in review until that state changes (S2)."
  (let ((row (car (techo-lb-rows db "SELECT reason, state FROM review WHERE id=?" (list id)))))
    (when (and row (member (car row) techo-in-state-reasons) (cadr row)
               (not (equal (cadr row) (techo-in-write-state (car (techo-in-base db id))))))
      (techo-lb-exec db "DELETE FROM review WHERE id=?" (list id)))))

(defun techo-in-reviewed-p (db id)
  (techo-in-release-review db id)
  (techo-lb-rows db "SELECT id FROM review WHERE id=?" (list id)))

(defun techo-in-review (db id row observation reason &optional state)
  "Keep all three inputs and the frozen intent; do not modify the file.
STATE, for a reason of `techo-in-state-reasons', is the file's state
when it was refused."
  (techo-lb-exec db
                  "INSERT INTO review VALUES (?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO NOTHING"
                  (list id (nth 1 row) (nth 3 row) (nth 2 row) (nth 4 row)
                        (nth 6 row) (plist-get observation :image) reason state))
  'review)

(defun techo-in-untouched-p (seen row)
  "Non-nil when the node SEEN on disk is still the before-image of the intent ROW."
  (and (eq (plist-get seen :status) 'found)
       (techo-in-same-image-p (plist-get seen :image) (nth 3 row))))

(defun techo-in-retire (db id token)
  "Retire the intent TOKEN of ID, whose file was never written (L4).
The incoming work it served stays, so the next fetch prepares again."
  (techo-lb-exec db "DELETE FROM intent WHERE token=? AND id=?" (list token id))
  'retired)

(defun techo-in-ack (db id token &optional cut receipt)
  "Confirm full disk content, make it durable, then atomically advance base and retire covered work.
An intent whose node on disk is still its before-image is retired, not
reviewed (L4).  The file and its directory are synced before the
transaction, so an acknowledgment that survives a power loss names a
file that survives it too.  RECEIPT, from the worker's own write, is
what the store records of the file: the bytes the worker wrote, never
the disk now, which another program may have written since (S2).
Recovery has no receipt and records nothing: the next pass reads the
file again."
  (let* ((row (techo-in-intent db id)) (base (techo-in-base db id))
         (file (car base)))
    (cond ((or (not row) (/= token (car row))) 'stale)
          ((techo-in-reviewed-p db id) 'review)
          ((techo-in-dirty-p file) 'deferred)
          ((techo-in-cache-stale-p file)
           (techo-in-review db id row (techo-in-observe file id) "file-changed"))
          (t
           (let ((seen (techo-in-observe file id)))
             (if (not (and (eq (plist-get seen :status) 'found)
                           (techo-in-same-image-p (plist-get seen :image) (nth 4 row))))
                 (if (techo-in-untouched-p seen row)
                     (techo-in-retire db id token)
                   (techo-in-review db id row seen "disk-diverged"))
               (funcall techo-lb-sync-function (list file (file-name-directory (file-truename file))))
               (let ((result 'stale))
                 (techo-lb-transaction db
                   (techo-lb-exec db "UPDATE base SET revision=?,image=?,tags=?,payload=?
                                        WHERE id=? AND revision=?
                                        AND EXISTS (SELECT 1 FROM intent WHERE id=? AND token=?)"
                                   (list (nth 2 row) (nth 4 row) (nth 5 row) (nth 6 row)
                                         id (nth 1 row) id token))
                   (when (= 1 (techo-lb-value db "SELECT changes()"))
                     (techo-lb-exec db "DELETE FROM inbox WHERE id=? AND required<=?" (list id (nth 2 row)))
                     (techo-lb-exec db "DELETE FROM intent WHERE id=? AND token=?" (list id token))
                     (when receipt (techo-lb-record db file receipt))
                     (setq result 'applied)
                     (techo-probe-cut (file-name-directory file) cut 'ack-before-commit)))
                 (when (eq result 'applied)
                   (techo-probe-cut (file-name-directory file) cut 'ack-committed))
                 result)))))))

(defun techo-in-replace-buffer (db id row file at cut disk)
  "Replace one permitted node, write the file, then confirm disk before acknowledgment.
The write is the local boundary's (`techo-lb-replace-and-write'): no
`save-buffer', no hook, the view of a live buffer kept, the change no
undo step, the buffer restored when the write fails.  DISK is the read
the buffer was compared with: a file changed since signals
`techo-lb-changed-underneath' before the rename.  Text another mode
made read-only in the node goes to review (`text-read-only')."
  (save-excursion
    (goto-char at)
    (let ((start (if (org-before-first-heading-p) (point-min) (line-beginning-position)))
          (end (if (org-before-first-heading-p) (point-max)
                 (save-excursion (org-end-of-subtree t t)))))
      (if (text-property-not-all start end 'read-only nil)
          (techo-in-review db id row (techo-in-observe file id) "text-read-only" (techo-in-write-state file))
        (let ((receipt (techo-lb-replace-and-write
                        file start end (nth 4 row)
                        (lambda () (techo-probe-cut (file-name-directory file) cut 'buffer-written))
                        (plist-get disk :attributes))))
          (techo-probe-cut (file-name-directory file) cut 'file-saved)
          (techo-in-ack db id (car row) cut receipt))))))

(defun techo-in-apply-buffer (db id row file cut disk)
  (let ((positions (techo-org-tags-positions id)) (seen (techo-in-observe file id)))
    (cond ((buffer-modified-p) 'deferred)
          ((not (equal (buffer-string) (plist-get disk :text)))
           (techo-in-review db id row seen "file-changed"))
          ((/= (length positions) 1) (techo-in-review db id row seen "identity"))
          (t
           (save-excursion
             (goto-char (car positions))
             (if (not (techo-in-same-image-p (techo-org-tags-node-text) (nth 3 row)))
                 (techo-in-review db id row seen "local-diverged")
               (techo-in-replace-buffer db id row file (car positions) cut disk)))))))

(defun techo-in-blocked (file buffers disk)
  "Why FILE, visited by BUFFERS and read as DISK, cannot be written now; nil when it can.
\(deferred buffer-file-moved): a buffer found by its file number no
longer visits FILE by name, the file renamed outside Emacs (S2).
\(deferred two-buffers): more than one buffer visits it; writing one
would leave the other stale.  Else a review reason: `file-encoding'
\(the contract refuses the file, or a buffer is not UTF-8),
`file-owner' (a rename would give the file to this user),
`file-unwritable', `directory-unwritable' (the rename needs the
directory), `file-hard-linked' (J3) or `buffer-read-only'."
  (let* ((non-essential t)
         (real (file-truename file))
         (attributes (file-attributes real 'integer)))
    (cond ((cl-some (lambda (buffer) (techo-lb-buffer-moved-p buffer file)) buffers)
           '(deferred buffer-file-moved))
          ((cdr buffers) '(deferred two-buffers))
          ((or (plist-get disk :refused)
               (and buffers (not (techo-lb-utf-8-coding-p
                                  (buffer-local-value 'buffer-file-coding-system (car buffers))))))
           "file-encoding")
          ((not (eql (file-attribute-user-id attributes) (user-uid))) "file-owner")
          ((techo-in-unwritable-p file) "file-unwritable")
          ((not (file-writable-p (file-name-directory real))) "directory-unwritable")
          ((> (file-attribute-link-number attributes) 1) "file-hard-linked")
          ((and buffers (buffer-local-value 'buffer-read-only (car buffers))) "buffer-read-only"))))

(defun techo-in-apply (db plan &optional cut retried)
  "Use a live permission once; the durable intent alone cannot authorize a write.
A live buffer visiting the file, under any name, is changed in place; a
closed file is read into a temporary buffer, with no mode hook, and
replaced whole.  The file is read once, by the contract's rules, and
compared and written against that read.  What `techo-in-blocked' names
defers, or goes to review untouched with the file's state, until that
state changes.  A file another program changed between the read and
the rename is read and tried again once (RETRIED), then deferred."
  (let* ((id (techo-in-plan-id plan)) (row (techo-in-intent db id))
         (file (car (techo-in-base db id))))
    (cond ((or (not row) (/= (techo-in-plan-token plan) (car row))) 'stale)
          ((techo-in-reviewed-p db id) 'review)
          ((techo-in-dirty-p file) 'deferred)
          (t
           (let* ((buffers (techo-lb-buffers file))
                  (disk (techo-lb-read-text file))
                  (blocked (techo-in-blocked file buffers disk)))
             (cond
              ((consp blocked) blocked)
              (blocked (techo-in-review db id row (techo-in-observe file id) blocked (techo-in-write-state file)))
              (t
               (condition-case nil
                   (if buffers
                       (with-current-buffer (car buffers)
                         (save-restriction
                           (widen)
                           (techo-in-apply-buffer db id row file cut disk)))
                     (with-temp-buffer
                       (insert (plist-get disk :text))
                       (delay-mode-hooks (org-mode))
                       (set-buffer-modified-p nil)
                       (techo-in-apply-buffer db id row file cut disk)))
                 (techo-lb-changed-underneath
                  (if retried '(deferred changed-underneath) (techo-in-apply db plan cut t)))))))))))

(defun techo-in-recover (db id)
  "Finish a confirmed file write, retire one never made, or keep an uncertain one for review.
An intent whose node is still its before-image was never written: it
is retired, not reviewed (L4)."
  (let* ((row (techo-in-intent db id)) (file (car (techo-in-base db id))))
    (cond ((not row) (if (techo-lb-rows db "SELECT id FROM inbox WHERE id=?" (list id)) 'queued 'settled))
          ((techo-in-reviewed-p db id) 'review)
          ((techo-in-dirty-p file) 'deferred)
          ((techo-in-cache-stale-p file)
           (techo-in-review db id row (techo-in-observe file id) "file-changed"))
          (t
           (let ((seen (techo-in-observe file id)))
             (cond ((and (eq (plist-get seen :status) 'found)
                         (techo-in-same-image-p (plist-get seen :image) (nth 4 row)))
                    (techo-in-ack db id (car row)))
                   ((techo-in-untouched-p seen row) (techo-in-retire db id (car row)))
                   (t (techo-in-review db id row seen "uncertain-write"))))))))

(defun techo-in-child (dir cut)
  (let* ((db (techo-probe-open dir))
         (plan (techo-in-prepare db (techo-in-fixture-target) cut)))
    (techo-in-apply db plan cut)
    (sqlite-close db)))

(defun techo-in-wire-target (path)
  "Bounded Note projection for the live HTTP fixture, retaining the entire wire node."
  (let* ((payload (techo-in-file-text path))
         (node (json-parse-string payload :object-type 'alist))
         (id (alist-get 'id node)) (tags (techo-org-tags-encode (alist-get 'tags node))))
    (unless (and (equal (alist-get 'kind node) "note")
                 (equal (alist-get 'content_type node) "text/org"))
      (error "HTTP fixture requires an Org Note"))
    (make-techo-in-target
     :id id :revision (alist-get 'revision node) :tags tags :payload payload
     :image (concat ":PROPERTIES:\n:ID: " id "\n:TECHO_KIND: note\n:TECHO_TAGS: " tags
                    "\n:END:\n#+title: " (alist-get 'title node) "\n\n" (alist-get 'body node)))))

(defun techo-in-http-child (dir path)
  (let* ((db (techo-probe-open dir)) (target (techo-in-wire-target path))
         (plan (techo-in-prepare db target)))
    (techo-in-apply db plan 'file-saved)
    (sqlite-close db)))

(defun techo-in-http-case (before-path after-path)
  "Apply a real fetched node, crash after saving, then recover its acknowledgment."
  (techo-in-with-fixture
    (let* ((before (techo-in-wire-target before-path)) (after (techo-in-wire-target after-path))
           (id (techo-in-target-id before)) (file (expand-file-name "note.org" dir)))
      (unless (and (equal id techo-in-note) (equal id (techo-in-target-id after)))
        (error "HTTP fixture identity mismatch"))
      (techo-in-put-file file (techo-in-target-image before))
      (techo-lb-exec db "UPDATE base SET revision=?,image=?,tags=?,payload=? WHERE id=?"
                      (list (techo-in-target-revision before) (techo-in-target-image before)
                            (techo-in-target-tags before) (techo-in-target-payload before) id))
      (techo-in-notify db id (techo-in-target-revision after))
      (sqlite-close db) (setq db nil)
      (techo-probe-run-to-cut techo-in-source (list 'techo-in-http-child dir after-path) dir 'file-saved)
      (setq db (techo-probe-open dir))
      (let* ((old (techo-in-base db id)) (result (techo-in-recover db id))
             (base (techo-in-base db id)) (seen (techo-in-observe file id)))
        (techo-probe-check
         (equal (list (nth 1 old) result (nth 1 base) (nth 2 base) (nth 3 base) (nth 4 base)
                      (plist-get seen :image) (techo-in-recover db id))
                (list (techo-in-target-revision before) 'applied (techo-in-target-revision after)
                      (techo-in-target-image after) (techo-in-target-tags after) (techo-in-target-payload after)
                      (techo-in-target-image after) 'settled))
         "Live HTTP target was not durably applied and recovered")
        (princ (concat "INCOMING_HTTP_RESULT "
                       (decode-coding-string
                        (json-serialize `((status . "confirmed") (revision . ,(nth 1 base))
                                          (tags . ,(json-parse-string (nth 3 base))))) 'utf-8) "\n"))))))

(defmacro techo-in-with-fixture (&rest body)
  (declare (indent 0))
  `(let* ((dir (make-temp-file "techo-incoming-" t))
          (db (techo-probe-open dir)))
     (unwind-protect
         (progn (techo-in-seed db dir) ,@body)
       (dolist (buffer (buffer-list))
         (when (and (buffer-file-name buffer)
                    (file-in-directory-p (buffer-file-name buffer) dir))
           (with-current-buffer buffer (set-buffer-modified-p nil))
           (kill-buffer buffer)))
       (when db (sqlite-close db))
       (delete-directory dir t))))

(provide 'techo-incoming-write-probe)
;;; incoming-write.el ends here
