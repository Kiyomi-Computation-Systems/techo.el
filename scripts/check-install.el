;;; check-install.el --- Install Techo into an empty HOME -*- lexical-binding: t; -*-

;;; Commentary:

;; `scripts/check-install' loads it, in an Emacs whose HOME is empty or
;; holds what an earlier call here installed.

;;; Code:

(require 'bytecomp)
(require 'package)
(require 'package-vc)

;; The HOME is inside a git checkout, and the container has no git.
(setq vc-handled-backends nil)

(defun techo-check-install--fail (format &rest args)
  "Print FORMAT with ARGS as a failure of the check, and exit 1."
  (message "check-install: %s" (apply #'format format args))
  (kill-emacs 1))

(defun techo-check-install--start ()
  "Initialize packages, and fail unless they live under the empty HOME."
  (setq package-archives nil)
  (unless (file-in-directory-p package-user-dir (getenv "HOME"))
    (techo-check-install--fail "packages would go to %s" package-user-dir))
  (package-initialize))

(defconst techo-check-install--vc-warning
  "techo-pkg\\.el:[0-9]+:[0-9]+: Warning: file has no .lexical-binding"
  "Emacs 30's warning about the techo-pkg.el `package-vc' writes itself.")

(defun techo-check-install--no-warnings (&optional allowed)
  "Fail if byte-compiling has logged a warning or an error.
A line that matches the regexp ALLOWED is not one."
  (let ((log (get-buffer byte-compile-log-buffer)))
    (when log
      (with-current-buffer log
        (goto-char (point-min))
        (while (re-search-forward "\\(?:Warning\\|Error\\):" nil t)
          (unless (and allowed
                       (save-excursion
                         (beginning-of-line)
                         (looking-at-p allowed)))
            (techo-check-install--fail "byte-compiling complained:\n%s"
                                       (buffer-string))))))))

(defun techo-check-install--compiled (dir)
  "Fail unless each of the package's files in DIR, and only they, compiled."
  (dolist (file (directory-files dir t "\\`techo.*\\.el\\'"))
    (unless (or (string-match-p "-\\(?:pkg\\|autoloads\\)\\.el\\'" file)
                (file-exists-p (concat file "c")))
      (techo-check-install--fail "%s was not compiled" file)))
  (dolist (file (directory-files-recursively dir "\\.elc\\'"))
    (unless (file-equal-p (file-name-directory file) dir)
      (techo-check-install--fail
       "%s was compiled; name its directory in .elpaignore" file))))

(defun techo-check-install-tarball ()
  "Install the tarball named on the command line."
  (let ((tarball (pop command-line-args-left)))
    (techo-check-install--start)
    (package-install-file tarball)
    (techo-check-install--no-warnings)
    (let ((desc (cadr (assq 'techo package-alist))))
      (unless desc
        (techo-check-install--fail "%s installed no package techo" tarball))
      (techo-check-install--compiled (package-desc-dir desc)))))

(defun techo-check-install-checkout ()
  "Set up the checkout in `package-user-dir', as `package-vc-install' does.
Calls `package-vc''s own functions, past the clone."
  (techo-check-install--start)
  (let* ((dir (file-name-as-directory
               (expand-file-name "techo" package-user-dir)))
         (desc (package-desc-create :name 'techo :dir dir :kind 'vc))
         (main (package-vc--main-file desc)))
    (unless (equal (file-name-nondirectory (or main "")) "techo.el")
      (techo-check-install--fail
       "package-vc takes %s for the main file, not techo.el" main))
    ;; Emacs 31 takes the directory from DESC alone.
    (apply #'package-vc--unpack-1 desc
           (and (equal (cdr (func-arity #'package-vc--unpack-1)) 2)
                (list dir)))
    (techo-check-install--no-warnings techo-check-install--vc-warning)
    (techo-check-install--compiled dir)))

(defun techo-check-install-fresh ()
  "Fail unless the install autoloads the login, and Techo can be required."
  (techo-check-install--start)
  (when (or (featurep 'techo) (featurep 'techo-sync))
    (techo-check-install--fail "Techo was loaded before it was asked for"))
  (unless (and (commandp 'techo-sync-login)
               (autoloadp (symbol-function 'techo-sync-login)))
    (techo-check-install--fail "techo-sync-login is not an autoloaded command"))
  ;; What an init file calls (slice M5 G5).
  (unless (and (commandp 'techo-start) (autoloadp (symbol-function 'techo-start)))
    (techo-check-install--fail "techo-start is not an autoloaded command"))
  (require 'techo)
  (let ((file (symbol-file 'techo 'provide)))
    (unless (and file (file-in-directory-p file package-user-dir))
      (techo-check-install--fail "techo loaded from %s, not the install" file))))

(provide 'check-install)

;;; check-install.el ends here
