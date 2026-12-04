;;; techo-lint.el --- Checkdoc and byte-compile, failing on any complaint -*- lexical-binding: t; -*-

;;; Commentary:

;; `make checkdoc' runs it from the repository root on the package's
;; files: Emacs in batch loads this file, then calls `techo-lint-batch'
;; with the files to check as the remaining command-line arguments.
;;
;; Each FILE must pass checkdoc with no complaint, and byte-compile with
;; warnings as errors.  The compiled file goes to a temporary file, never
;; beside FILE.  Exit 1 if any FILE fails.

;;; Code:

(require 'checkdoc)
(require 'bytecomp)

(defvar techo-lint-complaints 0
  "How many complaints checkdoc made in the current file.")

(defun techo-lint-count (create &rest args)
  "Count one checkdoc complaint, then make it with CREATE and ARGS."
  (setq techo-lint-complaints (1+ techo-lint-complaints))
  (apply create args))

(defun techo-lint-checkdoc (file)
  "Return the number of checkdoc complaints about FILE."
  (let ((checkdoc-create-error-function
         (apply-partially #'techo-lint-count checkdoc-create-error-function))
        (vc-handled-backends nil))
    (setq techo-lint-complaints 0)
    (checkdoc-file file)
    techo-lint-complaints))

(defun techo-lint-compile (file)
  "Byte-compile FILE with warnings as errors; return non-nil if it compiled."
  (let* ((elc (make-temp-file "techo-lint" nil ".elc"))
         (byte-compile-error-on-warn t)
         (byte-compile-dest-file-function (lambda (_source) elc)))
    (unwind-protect
        (byte-compile-file file)
      (delete-file elc))))

(defun techo-lint-batch ()
  "Lint each file named on the command line; exit 1 if any fails."
  (let ((failed nil))
    (dolist (file command-line-args-left)
      (let ((complaints (techo-lint-checkdoc file)))
        (unless (zerop complaints)
          (message "techo-lint: %s: %d checkdoc complaints" file complaints)
          (push file failed)))
      (unless (techo-lint-compile file)
        (message "techo-lint: %s: byte-compiling failed" file)
        (push file failed)))
    (setq command-line-args-left nil)
    (if failed
        (kill-emacs 1)
      (message "techo-lint: checkdoc and the byte-compiler find nothing"))))

(provide 'techo-lint)

;;; techo-lint.el ends here
