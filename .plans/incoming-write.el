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
  (with-temp-buffer (insert-file-contents file) (buffer-string)))

(defun techo-in-put-file (file text)
  (let ((coding-system-for-write 'utf-8)) (with-temp-file file (insert text))))

(defun techo-in-same-image-p (a b)
  (equal a b))

(defun techo-in-observe (file id)
  "Read a disk image by direct identity; retain whole-file evidence on refusal."
  (with-temp-buffer
    (insert-file-contents file) (org-mode) (goto-char (point-min))
    (let ((positions (techo-org-tags-positions id)))
      (if (/= (length positions) 1)
          (list :status 'identity :image (buffer-string))
        (goto-char (car positions))
        (list :status 'found :image (techo-org-tags-node-text))))))

(defun techo-in-seed (db dir)
  (sqlite-select db "PRAGMA journal_mode=WAL")
  (dolist (sql '("CREATE TABLE meta(cursor INTEGER, serial INTEGER)"
                 "INSERT INTO meta VALUES (41,0)"
                 "CREATE TABLE base(id TEXT PRIMARY KEY, file TEXT, revision INTEGER, image TEXT, tags TEXT, payload TEXT)"
                 "CREATE TABLE inbox(id TEXT PRIMARY KEY, required INTEGER)"
                 "CREATE TABLE intent(id TEXT PRIMARY KEY, token INTEGER, base_revision INTEGER, revision INTEGER, before_image TEXT, after_image TEXT, tags TEXT, payload TEXT)"
                 "CREATE TABLE review(id TEXT PRIMARY KEY, base_revision INTEGER, base_image TEXT, target_revision INTEGER, target_image TEXT, payload TEXT, local_image TEXT, reason TEXT)"))
    (sqlite-execute db sql))
  (techo-in-put-file (expand-file-name "tasks.org" dir)
                     (concat "#+title: Tasks\n" techo-in-first-image techo-in-second-image))
  (techo-in-put-file (expand-file-name "note.org" dir) techo-in-note-image)
  (dolist (row (list (list techo-in-first "tasks.org" techo-in-first-image)
                     (list techo-in-second "tasks.org" techo-in-second-image)
                     (list techo-in-note "note.org" techo-in-note-image)))
    (sqlite-execute db "INSERT INTO base VALUES (?,?,7,?,?,?)"
                    (list (nth 0 row) (expand-file-name (nth 1 row) dir) (nth 2 row)
                          "[\"work\"]" (format "{\"id\":\"%s\",\"revision\":7,\"tags\":[\"work\"]}" (car row))))))

(defun techo-in-notify (db id revision)
  "Inject an observation after feed ingestion; this is not a wire feed adapter."
  (sqlite-execute db "INSERT INTO inbox VALUES (?,?) ON CONFLICT(id) DO UPDATE SET required=max(required,excluded.required)"
                  (list id revision)))

(defun techo-in-fixture-target (&optional id revision)
  (setq id (or id techo-in-first) revision (or revision 8))
  (let* ((before (if (equal id techo-in-note) techo-in-note-image techo-in-first-image))
         (after (string-replace "[\"work\"]" techo-in-tags before)))
    (make-techo-in-target :id id :revision revision :image after :tags techo-in-tags
                         :payload (format "{\"id\":\"%s\",\"revision\":%d,\"tags\":%s,\"body\":\"Prose.\",\"props\":{\"status\":\"TODO\"}}"
                                          id revision techo-in-tags))))

(defun techo-in-base (db id)
  (car (sqlite-select db "SELECT file,revision,image,tags,payload FROM base WHERE id=?" (list id))))

(defun techo-in-intent (db id)
  (car (sqlite-select db "SELECT token,base_revision,revision,before_image,after_image,tags,payload FROM intent WHERE id=?" (list id))))

(defun techo-in-dirty-p (file)
  (let ((buffer (get-file-buffer file)))
    (and buffer (buffer-modified-p buffer))))

(defun techo-in-cache-stale-p (file)
  (let ((buffer (get-file-buffer file)))
    (and buffer
         (not (equal (with-current-buffer buffer
                       (save-restriction (widen) (buffer-string)))
                     (techo-in-file-text file))))))

(defun techo-in-target-valid-p (target)
  (condition-case nil
      (with-temp-buffer
        (insert (techo-in-target-image target)) (org-mode) (goto-char (point-min))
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
         (needed (caar (sqlite-select db "SELECT required FROM inbox WHERE id=?" (list id)))))
    (cond ((not (techo-in-target-valid-p target)) 'invalid)
          ((techo-in-dirty-p (car base)) 'deferred)
          ((or (not needed) (< (techo-in-target-revision target) needed)
               (<= (techo-in-target-revision target) (nth 1 base))
               (techo-in-intent db id)) 'stale)
          (t
           (let (token)
             (with-sqlite-transaction db
               (sqlite-execute db "UPDATE meta SET serial=serial+1")
               (setq token (caar (sqlite-select db "SELECT serial FROM meta")))
               (sqlite-execute db "INSERT INTO intent VALUES (?,?,?,?,?,?,?,?)"
                               (list id token (nth 1 base) (techo-in-target-revision target)
                                     (nth 2 base) (techo-in-target-image target)
                                     (techo-in-target-tags target) (techo-in-target-payload target)))
               (techo-probe-cut (file-name-directory (car base)) cut 'before-intent-commit))
             (techo-probe-cut (file-name-directory (car base)) cut 'intent-committed)
             (make-techo-in-plan :id id :token token))))))

(defun techo-in-reviewed-p (db id)
  (sqlite-select db "SELECT id FROM review WHERE id=?" (list id)))

(defun techo-in-review (db id row observation reason)
  "Keep all three inputs and the frozen intent; do not modify the file."
  (sqlite-execute db
                  "INSERT INTO review VALUES (?,?,?,?,?,?,?,?) ON CONFLICT(id) DO NOTHING"
                  (list id (nth 1 row) (nth 3 row) (nth 2 row) (nth 4 row)
                        (nth 6 row) (plist-get observation :image) reason))
  'review)

(defun techo-in-ack (db id token &optional cut)
  "Confirm full disk content, then atomically advance base and retire covered work."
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
                 (techo-in-review db id row seen "disk-diverged")
               (let ((result 'stale))
                 (with-sqlite-transaction db
                   (sqlite-execute db "UPDATE base SET revision=?,image=?,tags=?,payload=?
                                        WHERE id=? AND revision=?
                                        AND EXISTS (SELECT 1 FROM intent WHERE id=? AND token=?)"
                                   (list (nth 2 row) (nth 4 row) (nth 5 row) (nth 6 row)
                                         id (nth 1 row) id token))
                   (when (= 1 (caar (sqlite-select db "SELECT changes()")))
                     (sqlite-execute db "DELETE FROM inbox WHERE id=? AND required<=?" (list id (nth 2 row)))
                     (sqlite-execute db "DELETE FROM intent WHERE id=? AND token=?" (list id token))
                     (setq result 'applied)
                     (techo-probe-cut (file-name-directory file) cut 'ack-before-commit)))
                 (when (eq result 'applied)
                   (techo-probe-cut (file-name-directory file) cut 'ack-committed))
                 result)))))))

(defun techo-in-replace-buffer (db id row file at cut)
  "Replace one permitted node, save, then confirm disk before acknowledgment."
  (save-excursion
    (goto-char at)
    (let ((start (if (org-before-first-heading-p) (point-min) (line-beginning-position)))
          (end (if (org-before-first-heading-p) (point-max)
                 (save-excursion (org-end-of-subtree t t)))))
      (atomic-change-group
        (delete-region start end) (goto-char start) (insert (nth 4 row)))
      (techo-probe-cut (file-name-directory file) cut 'buffer-written)
      (let ((make-backup-files nil) (create-lockfiles nil) (auto-save-default nil))
        (save-buffer))
      (techo-probe-cut (file-name-directory file) cut 'file-saved)
      (techo-in-ack db id (car row) cut))))

(defun techo-in-apply-buffer (db id row file cut)
  (let ((positions (techo-org-tags-positions id)) (seen (techo-in-observe file id)))
    (cond ((buffer-modified-p) 'deferred)
          ((not (equal (buffer-string) (techo-in-file-text file)))
           (techo-in-review db id row seen "file-changed"))
          ((/= (length positions) 1) (techo-in-review db id row seen "identity"))
          (t
           (save-excursion
             (goto-char (car positions))
             (if (not (techo-in-same-image-p (techo-org-tags-node-text) (nth 3 row)))
                 (techo-in-review db id row seen "local-diverged")
               (techo-in-replace-buffer db id row file (car positions) cut)))))))

(defun techo-in-apply (db plan &optional cut)
  "Use a live permission once; the durable intent alone cannot authorize a write."
  (let* ((id (techo-in-plan-id plan)) (row (techo-in-intent db id))
         (file (car (techo-in-base db id))))
    (cond ((or (not row) (/= (techo-in-plan-token plan) (car row))) 'stale)
          ((techo-in-reviewed-p db id) 'review)
          ((techo-in-dirty-p file) 'deferred)
          (t
           (with-current-buffer (or (get-file-buffer file) (find-file-noselect file))
             (save-restriction
               (widen)
               (techo-in-apply-buffer db id row file cut)))))))

(defun techo-in-recover (db id)
  "Finish a confirmed file write or retain an uncertain write for review."
  (let* ((row (techo-in-intent db id)) (file (car (techo-in-base db id))))
    (cond ((not row) (if (sqlite-select db "SELECT id FROM inbox WHERE id=?" (list id)) 'queued 'settled))
          ((techo-in-reviewed-p db id) 'review)
          ((techo-in-dirty-p file) 'deferred)
          ((techo-in-cache-stale-p file)
           (techo-in-review db id row (techo-in-observe file id) "file-changed"))
          (t
           (let ((seen (techo-in-observe file id)))
             (if (and (eq (plist-get seen :status) 'found)
                      (techo-in-same-image-p (plist-get seen :image) (nth 4 row)))
                 (techo-in-ack db id (car row))
               (techo-in-review db id row seen "uncertain-write")))))))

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
      (sqlite-execute db "UPDATE base SET revision=?,image=?,tags=?,payload=? WHERE id=?"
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
