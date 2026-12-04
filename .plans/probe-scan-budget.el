;;; probe-scan-budget.el --- What a scan of 2,000 Notes costs -*- lexical-binding: t; -*-

;; This file is not part of GNU Emacs.

;;; Commentary:

;; Slice 0i of M0, gap L12 (.plans/local-boundary.md).  The review timed
;; a rescan of 2,000 small Notes at about 0.9 s in one go, against a
;; proposed 50 ms.  This probe measures, in this Emacs, what the local
;; boundary's scans block Emacs for, prints the figures, and fails over
;; budget:
;;
;; - the hidden Org buffer's setup, once per session, before any scan;
;; - a cold scan: every file read and parsed with Org, in chunks of
;;   `techo-lb-scan-chunk' files with no mode hook; the worst chunk,
;;   with whatever garbage collection falls in it, is held to
;;   `techo-lb-scan-chunk-budget';
;; - the index transaction that ends the scan, held to
;;   `techo-lb-index-budget';
;; - a routine pass over the same 2,000 Notes, unchanged: each file's
;;   status compared with the store's record (`techo-lb-detect'), held
;;   to `techo-lb-routine-budget'.
;;
;; Each is run `techo-probe-budget-runs' times, with no collection forced
;; before a run (the 0i review's exp7: forcing one hid the worst chunk);
;; the worst run counts.  Run it with `make check-probes'.

;;; Code:

(defconst techo-probe-budget-source (or load-file-name buffer-file-name)
  "This file.")

(load (expand-file-name "probe-save-recovery.el" (file-name-directory techo-probe-budget-source)) nil t)

(defconst techo-lb-routine-budget 0.07
  "Seconds a routine pass over 2,000 unchanged Notes may take, in one block.
Set from the measurement, a garbage collection included; the pass is
not chunked.")

(defconst techo-probe-budget-runs 5
  "How many times each scan is timed; the worst counts.")

(defun techo-probe-scan-budget ()
  "Time a cold scan and a routine pass of 2,000 Notes; fail over budget."
  (let* ((dir (file-name-as-directory (make-temp-file "techo-scan-budget-" t)))
         (account "0193e000-0000-7000-8000-00000000000a")
         (db nil) (cold nil) (worst nil) (index nil) (routine nil) (warm nil))
    (unwind-protect
        (progn
          (let ((coding-system-for-write 'utf-8-unix))
            (write-region (concat account "\n") nil (expand-file-name ".techo-account" dir) nil 'silent)
            (dotimes (i 2000)
              (write-region (concat ":PROPERTIES:\n:ID: 019ae000-0000-7000-8000-" (format "%012d" i)
                                    "\n:TECHO_KIND: note\n:END:\n#+title: N\n\n* H\nBody "
                                    (make-string 2000 ?x) "\n")
                            nil (expand-file-name (format "n%04d.org" i) dir) nil 'silent)))
          (setq db (techo-probe-open dir))
          (techo-probe-init db)
          (techo-lb-store-init db)
          (let ((start (float-time)))
            (techo-lb-with-org-text "" nil)
            (setq warm (- (float-time) start)))
          (dotimes (_ techo-probe-budget-runs)
            (let* ((start (float-time)) (scan (techo-probe-scan db dir)))
              (push (- (float-time) start) cold)
              (push (plist-get scan :worst) worst)
              (push (plist-get scan :index) index)))
          (techo-lb-transaction db
            (dolist (file (techo-lb-list-files dir)) (techo-lb-record db file)))
          (dotimes (_ techo-probe-budget-runs)
            (let ((start (float-time)) (changes (techo-lb-detect db dir account)))
              (push (- (float-time) start) routine)
              (techo-probe-check (null changes) "A routine pass found changes: %S" changes)))
          (let ((cold (apply #'max cold)) (worst (apply #'max worst)) (index (apply #'max index))
                (routine (apply #'max routine)))
            (princ (format "SCAN_BUDGET Org setup, once a session: %.1f ms\n" (* 1000 warm)))
            (princ (format "SCAN_BUDGET cold scan of 2000 Notes, worst of %d runs: %.3f s\n" techo-probe-budget-runs cold))
            (princ (format "SCAN_BUDGET worst chunk of %d files: %.1f ms (budget %.0f ms)\n"
                           techo-lb-scan-chunk (* 1000 worst) (* 1000 techo-lb-scan-chunk-budget)))
            (princ (format "SCAN_BUDGET index transaction, 2000 rows: %.1f ms (budget %.0f ms)\n"
                           (* 1000 index) (* 1000 techo-lb-index-budget)))
            (princ (format "SCAN_BUDGET routine pass over 2000 unchanged Notes: %.1f ms (budget %.0f ms)\n"
                           (* 1000 routine) (* 1000 techo-lb-routine-budget)))
            (techo-probe-check (<= worst techo-lb-scan-chunk-budget)
                               "AssertionError: a chunk took %.1f ms" (* 1000 worst))
            (techo-probe-check (<= index techo-lb-index-budget)
                               "AssertionError: the index transaction took %.1f ms" (* 1000 index))
            (techo-probe-check (<= routine techo-lb-routine-budget)
                               "AssertionError: the routine pass took %.1f ms" (* 1000 routine))))
      (when db (sqlite-close db))
      (delete-directory dir t))))

;;; probe-scan-budget.el ends here
