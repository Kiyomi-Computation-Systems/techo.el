;;; -*- lexical-binding: t; -*-
(defun x-report (name &rest kv) (princ (format "%s %S\n" name kv)))
(defun x-setup (dir)
  (let ((db (techo-probe-open dir)))
    (sqlite-select db "PRAGMA journal_mode=WAL")
    (sqlite-execute db techo-promo-intent-schema)
    (sqlite-execute db "CREATE TABLE pending(id TEXT PRIMARY KEY, op TEXT)")
    db))
(cond
 ((equal (getenv "MODE") "same")
  ;; Capture target is the source Note's own file.
  (load (expand-file-name "samefile/probe-task-promotion.el" default-directory) nil t)
  (let* ((dir (make-temp-file "promo-same-" t)) (src (expand-file-name "meeting.org" dir)))
    (techo-promo-save src (concat techo-promo-prefix techo-promo-subtree techo-promo-tail))
    (let ((db (x-setup dir)))
      (techo-promo-prepare db dir nil)
      (let ((r (techo-promo-apply db dir)) (text (techo-promo-text src)))
        (x-report "P1-same-file" :apply r
                  :link-in-source (and (string-search techo-promo-link text) t)
                  :task-text-on-disk (and (string-search "Use crème stock." text) t)
                  :task-id-on-disk (and (string-search (concat ":ID: " techo-promo-id) text) t)
                  :intent-rows (sqlite-select db "SELECT count(*) FROM intent")
                  :pending (sqlite-select db "SELECT id,op FROM pending ORDER BY op"))))))
 (t
  ;; Normal two-file promotion, then follow the link the way a user does.
  (load (expand-file-name "probe-task-promotion.el" default-directory) nil t)
  (setq org-id-locations-file (expand-file-name "id-locs" (make-temp-file "idl" t)))
  (let* ((dir (make-temp-file "promo-link-" t)))
    (techo-promo-save (expand-file-name "meeting.org" dir) (concat techo-promo-prefix techo-promo-subtree techo-promo-tail))
    (techo-promo-save (expand-file-name "todos.org" dir) techo-promo-todos)
    (let ((db (x-setup dir)))
      (techo-promo-prepare db dir nil)
      (techo-promo-apply db dir)
      (x-report "P2-id-link" :org-id-find (org-id-find techo-promo-id)
                :probe-style (and (org-id-find-id-in-file techo-promo-id (expand-file-name "todos.org" dir)) t)
                :follow (with-temp-buffer
                          (insert-file-contents (expand-file-name "meeting.org" dir)) (org-mode)
                          (condition-case err (progn (org-link-open-from-string techo-promo-link) 'opened)
                            (error (error-message-string err)))))))))
