;;; -*- lexical-binding: t; -*-
(load (expand-file-name "incoming-write.el" default-directory) nil t)
(defun x-report (name &rest kv) (princ (format "%s %S\n" name kv)))
(defun x-note (body) (concat ":PROPERTIES:\n:ID: " techo-probe-id "\n:TECHO_KIND: note\n:END:\n#+title: Study\n\n" body))
;; K1: a live Emacs lock file next to a modified Note, then the probe's scope scan.
(let* ((dir (make-temp-file "scan-lock-" t)) (db (techo-probe-open dir)) (file (expand-file-name "note.org" dir)))
  (techo-probe-init db)
  (techo-in-put-file file (x-note "A\n"))
  (with-current-buffer (find-file-noselect file) (goto-char (point-max)) (insert "typing...\n"))
  (x-report "K1-lockfile-scan" :files (directory-files dir nil "\\.org\\'")
            :scan (condition-case e (progn (techo-probe-scan db dir) 'ok) (error e)))
  (with-current-buffer (get-file-buffer file) (set-buffer-modified-p nil) (kill-buffer)))
;; K2: a sync-tool conflict copy of a Note in the scope.
(let* ((dir (make-temp-file "scan-conflict-" t)) (db (techo-probe-open dir)))
  (techo-probe-init db)
  (techo-in-put-file (expand-file-name "note.org" dir) (x-note "Laptop text\n"))
  (techo-in-put-file (expand-file-name "note.sync-conflict-20261129-101500-ABCDEFG.org" dir) (x-note "Phone text\n"))
  (let (gens)
    (dotimes (_ 3) (techo-probe-scan db dir) (push (caar (sqlite-select db "SELECT generation FROM local")) gens))
    (x-report "K2-conflict-copy" :generations-after-3-unchanged-scans (nreverse gens)
              :indexed-body (caar (sqlite-select db "SELECT body FROM local")))))
;; K3: dirty buffer visited through a symlink alias is invisible to the guards.
(techo-in-with-fixture
  (let* ((file (expand-file-name "tasks.org" dir)) (alias (expand-file-name "alias.org" dir)))
    (make-symbolic-link file alias)
    (with-current-buffer (find-file-noselect alias) (goto-char (point-max)) (insert "Unsaved edit via alias.\n"))
    (techo-in-notify db techo-in-first 8)
    (x-report "K3-alias" :dirty-p (techo-in-dirty-p file) :get-file-buffer (get-file-buffer file)
              :prepare (let ((p (techo-in-prepare db (techo-in-fixture-target)))) (if (techo-in-plan-p p) 'intent-created p)))
    (with-current-buffer (get-file-buffer alias) (set-buffer-modified-p nil) (kill-buffer))))
;; K4: apply deferred by a dirty buffer, the user discards the edits, Emacs restarts.
(techo-in-with-fixture
  (techo-in-notify db techo-in-first 8)
  (let* ((file (expand-file-name "tasks.org" dir)) (plan (techo-in-prepare db (techo-in-fixture-target))))
    (with-current-buffer (find-file-noselect file) (goto-char (point-max)) (insert "typing\n"))
    (let ((r (techo-in-apply db plan)))
      (with-current-buffer (get-file-buffer file) (set-buffer-modified-p nil) (kill-buffer))
      (x-report "K4-deferral-across-restart" :apply r
                :disk-node-is-before-image (equal (plist-get (techo-in-observe file techo-in-first) :image) techo-in-first-image)
                :recover (techo-in-recover db techo-in-first)
                :reason (caar (sqlite-select db "SELECT reason FROM review"))
                :newer-target (progn (techo-in-notify db techo-in-first 9)
                                     (techo-in-prepare db (techo-in-fixture-target nil 9)))))))
