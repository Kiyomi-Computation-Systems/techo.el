;;; -*- lexical-binding: t; -*-
(load (expand-file-name "probe-task-promotion.el" default-directory) nil t)
(let* ((dir (make-temp-file "promo-dirty-" t)) (dst (expand-file-name "todos.org" dir)) db)
  (techo-promo-save (expand-file-name "meeting.org" dir) (concat techo-promo-prefix techo-promo-subtree techo-promo-tail))
  (techo-promo-save dst techo-promo-todos)
  (setq db (techo-probe-open dir))
  (sqlite-execute db techo-promo-intent-schema) (sqlite-execute db "CREATE TABLE pending(id TEXT PRIMARY KEY, op TEXT)")
  (with-current-buffer (find-file-noselect dst) (goto-char (point-max)) (insert "* TODO Unsaved capture typed by the user\n"))
  (techo-promo-prepare db dir nil)
  (princ (format "P3-dirty-capture-buffer apply=%S unsaved-edit-on-disk=%S buffer-still-live=%S\n"
                 (techo-promo-apply db dir)
                 (and (string-search "Unsaved capture typed" (techo-promo-text dst)) t)
                 (and (get-file-buffer dst) t))))
