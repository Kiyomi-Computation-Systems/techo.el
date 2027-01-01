;;; release.el --- Write the package file, check the version -*- lexical-binding: t; -*-

;;; Commentary:

;; `make dist' and `make check-version' run it from the repository root.

;;; Code:

(require 'lisp-mnt)
(require 'package)
(require 'tar-mode)

(defun techo-release--version (file)
  "Return the Version header of FILE, or nil."
  (with-temp-buffer
    (insert-file-contents file)
    (lm-header "version")))

(defun techo-release-write-pkg ()
  "Write techo-pkg.el from techo.el's headers to the directory given."
  (let ((dir (pop command-line-args-left))
        (desc (with-temp-buffer
                (insert-file-contents "techo.el")
                (package-buffer-info))))
    (let ((file (expand-file-name "techo-pkg.el" dir)))
      (package-generate-description-file desc file)
      ;; Emacs 30's first line names no binding, and installing warns of it.
      (with-temp-buffer
        (insert-file-contents file)
        (unless (re-search-forward "lexical-binding:" (line-end-position) t)
          (when (search-forward "no-byte-compile: t" (line-end-position) t)
            (insert "; lexical-binding: t")
            (write-region nil nil file nil 'silent)))))))

(defun techo-release--packaged-version (tarball entry)
  "Return the version `define-package' names in ENTRY of TARBALL."
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (insert-file-contents-literally tarball)
    (tar-mode)
    (let ((file (tar-get-file-descriptor entry)))
      (when file
        (with-current-buffer (tar--extract file)
          (unwind-protect
              (progn (goto-char (point-min))
                     (nth 2 (read (current-buffer))))
            (kill-buffer)))))))

(defun techo-release-check-version ()
  "Fail unless the headers, the tarball's name and its techo-pkg.el agree.
The arguments left are the tarball, then the package's files.  The
version is the one techo.el's header names."
  (let* ((tarball (pop command-line-args-left))
         (files command-line-args-left)
         (version (techo-release--version "techo.el"))
         (name (format "techo-%s" version))
         (wrong nil))
    (setq command-line-args-left nil)
    (dolist (file files)
      (let ((found (techo-release--version file)))
        (unless (equal found version)
          (push (format "%s has version %s, techo.el has %s" file found version)
                wrong))))
    (if (not (equal (file-name-nondirectory tarball) (concat name ".tar")))
        (push (format "the tarball is %s, not %s.tar" tarball name) wrong)
      (let ((found (techo-release--packaged-version
                    tarball (concat name "/techo-pkg.el"))))
        (unless (equal found version)
          (push (format "%s/techo-pkg.el has version %s, techo.el has %s"
                        name found version)
                wrong))))
    (if wrong
        (progn (dolist (line (nreverse wrong))
                 (message "check-version: %s" line))
               (kill-emacs 1))
      (message "check-version: %s" version))))

(provide 'release)

;;; release.el ends here
