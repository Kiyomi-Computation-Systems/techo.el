;;; -*- lexical-binding: t; -*-
(load (expand-file-name (concat (getenv "VARIANT") "/incoming-write.el") default-directory) nil t)
(defun x-report (name &rest kv) (princ (format "%s %s %S\n" (getenv "VARIANT") name kv)))
(defun techo-in-count (db table id) (caar (sqlite-select db (format "SELECT count(*) FROM %s WHERE id=?" table) (list id))))
;; H1: a replayed/late observation of revision 6 arrives after base 7 was agreed.
(techo-in-with-fixture
  (techo-in-notify db techo-in-first 6)
  (let* ((old (techo-in-fixture-target nil 6)))
    (setf (techo-in-target-image old) (string-replace "Prose." "Old revision 6 prose." (techo-in-target-image old)))
    (let* ((plan (techo-in-prepare db old))
           (result (if (techo-in-plan-p plan) (techo-in-apply db plan) plan)))
      (x-report "H1-older-target" :result result :base-rev (nth 1 (techo-in-base db techo-in-first))
                :file-has-old-prose (and (string-search "Old revision 6 prose." (techo-in-file-text (expand-file-name "tasks.org" dir))) t)))))
;; H2: crash after save, then the user duplicates the Task heading before recovery runs.
(techo-in-with-fixture
  (techo-in-notify db techo-in-first 8)
  (let* ((target (techo-in-fixture-target)) (file (expand-file-name "tasks.org" dir)))
    (techo-in-prepare db target)
    (techo-in-put-file file (concat "#+title: Tasks\n"
                                    (string-replace "Prose." "Edited copy." (techo-in-target-image target))
                                    (techo-in-target-image target)
                                    techo-in-second-image))
    (x-report "H2-duplicate-on-recovery" :recover (techo-in-recover db techo-in-first)
              :base-rev (nth 1 (techo-in-base db techo-in-first)) :reviews (techo-in-count db "review" techo-in-first))))
