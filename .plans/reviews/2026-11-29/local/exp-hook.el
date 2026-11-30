;;; -*- lexical-binding: t; -*-
(load (expand-file-name "probe-task-promotion.el" default-directory) nil t)
(defun x-report (name &rest kv) (princ (format "%s %S\n" name kv)))
;; H3: the save observer meets a write lock held by another process (sqlite3 CLI, second Emacs, backup tool).
(let* ((dir (getenv "T")) (file (expand-file-name "note.org" dir)) (db (techo-probe-open dir)) (user-hook-ran nil))
  (let ((after-save-hook (list (lambda () (with-sqlite-transaction db (techo-probe-scan db dir)))
                               (lambda () (setq user-hook-ran t))))
        (make-backup-files nil))
    (x-report "H3-hook-under-lock"
              :save (condition-case e (with-current-buffer (find-file-noselect file)
                                        (goto-char (point-max)) (insert "edit\n") (save-buffer) 'ok)
                      (error e))
              :file-written (and (string-search "edit" (techo-promo-text file)) t)
              :user-hook-ran user-hook-ran)))
