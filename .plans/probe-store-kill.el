;;; probe-store-kill.el --- SIGKILL around the production store's commits -*- lexical-binding: t; -*-

;; This file is not part of GNU Emacs.

;;; Commentary:

;; Slice M1a (.plans/store.md).  A child Emacs opens a store with the
;; production `techo-store.el', commits one transaction, then makes a
;; second that changes a record, adds another, moves a field and the
;; sync record, and kills itself with SIGKILL: just before that
;; transaction's COMMIT, or just after it.  The parent opens the file
;; again: it holds all of the second transaction, or none of it, and
;; passes SQLite's integrity check.  `make check-probes' runs it.

;;; Code:

(require 'cl-lib)

(defconst techo-probe-store-source (or load-file-name buffer-file-name)
  "This file.")

(load (expand-file-name "../techo-store.el" (file-name-directory techo-probe-store-source)) nil t)
(declare-function techo-store-open "techo-store" (file))
(declare-function techo-store-close "techo-store" (store))
(declare-function techo-store-record "techo-store" (store id))
(declare-function techo-store-put-record "techo-store" (store id record))
(declare-function techo-store-field "techo-store" (store name))
(declare-function techo-store-set-field "techo-store" (store name value))
(declare-function techo-store-sync "techo-store" (store))
(declare-function techo-store-put-sync "techo-store" (store sync))
(declare-function techo-store-ids "techo-store" (store))
(declare-function techo-store--rows "techo-store" (store sql &optional values))

(defconst techo-probe-store-body (make-string 200000 ?x)
  "A body of many pages, so the second transaction spans many.")

(defun techo-probe-store-check (condition format-string &rest args)
  "Signal unless CONDITION, with FORMAT-STRING and ARGS."
  (unless condition (error "%s" (apply #'format format-string args))))

(defun techo-probe-store-cut (dir point)
  "Name POINT in DIR's checkpoint file, then SIGKILL this Emacs."
  (with-temp-file (expand-file-name "checkpoint" dir) (insert (symbol-name point)))
  (signal-process (emacs-pid) 9)
  (error "Child survived SIGKILL"))

(defun techo-probe-store-child (dir cut)
  "In DIR, commit the first state, then the second, and SIGKILL at CUT."
  (let ((store (techo-store-open (expand-file-name "store.sqlite" dir))))
    (techo-store-transaction store
      (techo-store-put-record store "a" '(:state idle :n 1))
      (techo-store-set-field store :cursor "c1")
      (techo-store-put-sync store '(:synced "00000000000000a0")))
    (techo-store-transaction store
      (techo-store-put-record store "a" (list :state 'waiting :n 2 :body techo-probe-store-body))
      (techo-store-put-record store "b" '(:state queued))
      (techo-store-set-field store :cursor "c2")
      (techo-store-put-sync store '(:synced "00000000000000a1"))
      (when (eq cut 'before-commit) (techo-probe-store-cut dir cut)))
    (techo-probe-store-cut dir 'after-commit)))

(defun techo-probe-store-state (store)
  "Return what STORE holds of the two transactions, and its integrity check."
  (list (techo-store-ids store)
        (plist-get (techo-store-record store "a") :n)
        (equal (plist-get (techo-store-record store "a") :body) techo-probe-store-body)
        (techo-store-field store :cursor)
        (plist-get (techo-store-sync store) :synced)
        (caar (techo-store--rows store "PRAGMA integrity_check"))))

(defun techo-probe-store-case (cut)
  "Kill a child at CUT and check that the reopened store holds all or nothing."
  (let ((dir (make-temp-file "techo-probe-store-" t)))
    (unwind-protect
        (progn
          (with-temp-buffer
            (let ((status (call-process (expand-file-name invocation-name invocation-directory)
                                        nil (list (current-buffer) t) nil "-Q" "--batch"
                                        "-l" techo-probe-store-source "--eval"
                                        (prin1-to-string
                                         (list 'techo-probe-store-child dir (list 'quote cut))))))
              (techo-probe-store-check (stringp status) "Child did not die by a signal: %S %s"
                                       status (buffer-string))))
          (techo-probe-store-check
           (equal (symbol-name cut)
                  (with-temp-buffer
                    (insert-file-contents-literally (expand-file-name "checkpoint" dir))
                    (buffer-string)))
           "Wrong checkpoint for %s" cut)
          (let ((store (techo-store-open (expand-file-name "store.sqlite" dir))))
            (unwind-protect
                (techo-probe-store-check
                 (equal (techo-probe-store-state store)
                        (if (eq cut 'after-commit)
                            '(("a" "b") 2 t "c2" "00000000000000a1" "ok")
                          '(("a") 1 nil "c1" "00000000000000a0" "ok")))
                 "After a kill %s: %S" cut (techo-probe-store-state store))
              (techo-store-close store)))
          (princ (format "PASS store / %s\n" cut)))
      (delete-directory dir t))))

(defun techo-probe-store-kill ()
  "Kill a child just before a commit and just after one; check each reopened store."
  (dolist (cut '(before-commit after-commit))
    (techo-probe-store-case cut)))

;;; probe-store-kill.el ends here
