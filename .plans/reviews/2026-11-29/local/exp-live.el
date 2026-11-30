;;; -*- lexical-binding: t; -*-
(load (expand-file-name "incoming-write.el" default-directory) nil t)
(defun x-report (name &rest kv) (princ (format "%s %S\n" name kv)))
;; L1: rescan cost of the probe reader over N small Notes, and org-mode-hook runs.
(let* ((dir (make-temp-file "scan-cost-" t)) (db (techo-probe-open dir)) (n 2000) (hook-runs 0)
       (org-mode-hook (list (lambda () (setq hook-runs (1+ hook-runs))))))
  (techo-probe-init db)
  (dotimes (i n)
    (techo-in-put-file (expand-file-name (format "n%04d.org" i) dir)
                       (concat ":PROPERTIES:\n:ID: 019ae000-0000-7000-8000-" (format "%012d" i)
                               "\n:TECHO_KIND: note\n:END:\n#+title: N\n\n* H\nBody " (make-string 2000 ?x) "\n")))
  (let ((t0 (float-time)))
    (with-sqlite-transaction db (techo-probe-scan db dir))
    (x-report "L1-rescan" :notes n :seconds (- (float-time) t0) :org-mode-hook-runs hook-runs))
  (delete-directory dir t))
;; L2: live buffer: point, window-start proxy, undo after an incoming Note apply.
(techo-in-with-fixture
  (techo-in-notify db techo-in-note 8)
  (let* ((file (expand-file-name "note.org" dir)) (buf (find-file-noselect file)))
    (with-current-buffer buf (goto-char (point-max)) (search-backward "prose") (setq-local x-point (point)) (buffer-enable-undo) (setq buffer-undo-list nil))
    (let* ((plan (techo-in-prepare db (techo-in-fixture-target techo-in-note))) (r (techo-in-apply db plan)))
      (with-current-buffer buf
        (let ((pt (point)) (undo-entries (length (seq-filter #'identity buffer-undo-list))))
          (undo-boundary) (primitive-undo 2 buffer-undo-list)
          (x-report "L2-live-note" :apply r :point-before x-point :point-after pt
                    :undo-entries undo-entries
                    :after-undo-modified (buffer-modified-p)
                    :after-undo-has-old-tags (and (string-search "[\"work\"]" (buffer-string)) t)))))))
;; L3: folding of a sibling-preserved Task after replacement.
(techo-in-with-fixture
  (techo-in-notify db techo-in-first 8)
  (let* ((file (expand-file-name "tasks.org" dir)) (buf (find-file-noselect file)))
    (with-current-buffer buf (org-overview) (goto-char (point-min)) (re-search-forward "^\\* TODO First") 
                         (setq-local x-folded (org-invisible-p (line-end-position 2))))
    (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
    (with-current-buffer buf (goto-char (point-min)) (re-search-forward "^\\* TODO First")
                         (x-report "L3-folding" :body-hidden-before x-folded :body-hidden-after (org-invisible-p (line-end-position 2))))))
;; L4: org-element cache after an edit made with modification hooks inhibited.
(with-temp-buffer
  (insert "#+title: T\n" techo-in-first-image) (org-mode)
  (let ((before (length (techo-org-tags-positions techo-in-first))))
    (let ((inhibit-modification-hooks t)) (goto-char (point-max)) (insert techo-in-first-image))
    (x-report "L4-element-cache" :before before :after-hidden-insert (length (techo-org-tags-positions techo-in-first)))))
;; L5: auto-save (crash-recovery) data newer than the file; background apply.
(techo-in-with-fixture
  (techo-in-notify db techo-in-first 8)
  (let* ((file (expand-file-name "tasks.org" dir)) (as (expand-file-name "#tasks.org#" dir)))
    (techo-in-put-file as (concat (techo-in-file-text file) "Unsaved work recovered from crash.\n"))
    (set-file-times file (time-subtract (current-time) 60))
    (let ((newer-before (file-newer-than-file-p as file))
          (r (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))))
      (x-report "L5-autosave" :apply r :autosave-newer-before newer-before :autosave-exists (file-exists-p as)
                :autosave-newer-after (file-newer-than-file-p as file)))))
