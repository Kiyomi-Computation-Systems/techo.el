;;; Experiments on the incoming apply/save boundary.  -*- lexical-binding: t; -*-
(load (expand-file-name "incoming-write.el" default-directory) nil t)
(setq org-id-locations-file (expand-file-name "id-locs" temporary-file-directory))

(defun techo-in-count (db table id) (caar (sqlite-select db (format "SELECT count(*) FROM %s WHERE id=?" table) (list id))))
(defun x-report (name &rest kv) (princ (format "%s %S\n" name kv)))

;; E1: Note target without a final newline -> require-final-newline adds one.
(techo-in-with-fixture
  (techo-in-notify db techo-in-note 8)
  (let* ((target (techo-in-fixture-target techo-in-note)))
    (setf (techo-in-target-image target) (string-trim-right (techo-in-target-image target) "\n"))
    (let* ((valid (techo-in-target-valid-p target))
           (plan (techo-in-prepare db target))
           (result (techo-in-apply db plan))
           (file (expand-file-name "note.org" dir)))
      (x-report "E1-no-final-newline" :valid valid :result result
                :base-rev (nth 1 (techo-in-base db techo-in-note))
                :reason (caar (sqlite-select db "SELECT reason FROM review"))
                :disk-ends-nl (string-suffix-p "\n" (techo-in-file-text file))
                :disk-equals-target (equal (techo-in-file-text file) (techo-in-target-image target))
                :disk-equals-target+nl (equal (techo-in-file-text file) (concat (techo-in-target-image target) "\n"))
                :next-prepare (techo-in-prepare db (techo-in-fixture-target techo-in-note 9))))))

;; E2: file decoded as latin-1; target contains 日本 -> save-buffer must choose a coding system.
(techo-in-with-fixture
  (techo-in-notify db techo-in-first 8)
  (let* ((file (expand-file-name "tasks.org" dir))
         (text (concat "#+title: Tâches\n" techo-in-first-image techo-in-second-image)))
    (let ((coding-system-for-write 'iso-latin-1-unix)) (with-temp-file file (insert text)))
    ;; base image unchanged (ASCII), so guards pass
    (let* ((plan (techo-in-prepare db (techo-in-fixture-target)))
           (result (condition-case err (techo-in-apply db plan) (error (list 'signal err))))
           (buf (get-file-buffer file)))
      (x-report "E2-coding" :result result
                :bfcs (and buf (buffer-local-value 'buffer-file-coding-system buf))
                :buffer-modified (and buf (buffer-modified-p buf))
                :buffer-has-target (and buf (with-current-buffer buf (and (string-search "日本" (buffer-string)) t)))
                :disk-has-target (and (string-search "日本" (techo-in-file-text file)) t)
                :intent (techo-in-count db "intent" techo-in-first)
                :recover (techo-in-recover db techo-in-first)
                :sibling-prepare (progn (techo-in-notify db techo-in-second 8)
                                        (techo-in-prepare db (let ((tg (techo-in-fixture-target)))
                                                               (setf (techo-in-target-id tg) techo-in-second) tg)))))))

;; E3: read-only file on disk.
(techo-in-with-fixture
  (techo-in-notify db techo-in-first 8)
  (let* ((file (expand-file-name "tasks.org" dir)))
    (set-file-modes file #o444)
    (let* ((plan (techo-in-prepare db (techo-in-fixture-target)))
           (result (condition-case err (techo-in-apply db plan) (error (list 'signal err))))
           (buf (get-file-buffer file)))
      (x-report "E3-readonly" :result result
                :buffer-read-only (and buf (buffer-local-value 'buffer-read-only buf))
                :buffer-modified (and buf (buffer-modified-p buf))
                :intent (techo-in-count db "intent" techo-in-first)
                :recover (techo-in-recover db techo-in-first))
      (set-file-modes file #o644))))

;; E4: a timer runs inside the "final check/write step" when a before-save-hook yields.
(techo-in-with-fixture
  (techo-in-notify db techo-in-first 8)
  (let* ((file (expand-file-name "tasks.org" dir))
         (ran-inside nil) (in-save nil)
         (before-save-hook (list (lambda () (setq in-save t) (accept-process-output nil 0.05) (setq in-save nil))))
         (plan (techo-in-prepare db (techo-in-fixture-target))))
    (run-at-time 0 nil (lambda ()
                         (setq ran-inside in-save)
                         ;; simulate another writer (sync tool) changing the sibling on disk mid-save
                         (techo-in-put-file file (string-replace "Sibling prose." "Synced from phone."
                                                                 (techo-in-file-text file)))))
    (let ((result (condition-case err (techo-in-apply db plan) (error (list 'signal err)))))
      (x-report "E4-reentrancy" :timer-ran-inside-save ran-inside :result result
                :phone-edit-survives (and (string-search "Synced from phone." (techo-in-file-text file)) t)
                :base-rev (nth 1 (techo-in-base db techo-in-first))))))

;; E5: lock files despite create-lockfiles being bound nil around save-buffer.
(techo-in-with-fixture
  (techo-in-notify db techo-in-first 8)
  (let* ((file (expand-file-name "tasks.org" dir)) (seen nil)
         (before-save-hook (list (lambda () (setq seen (file-symlink-p (expand-file-name ".#tasks.org" dir)))))))
    (techo-in-apply db (techo-in-prepare db (techo-in-fixture-target)))
    (x-report "E5-lockfile" :lock-during-save seen)))
