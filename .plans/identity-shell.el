;;; identity-shell.el --- Techo identity: the shell's small decisions, a prototype -*- lexical-binding: t; -*-

;; This file is not part of GNU Emacs.

;;; Commentary:

;; Slice 0f of M0 (.plans/identity.md).  The pieces of the imperative
;; shell around `identity-machine.el' that are not locks or the store:
;; the account ID's form, the tree's marker, where the data directory
;; may be, which trees overlap, the version floor, what a login's
;; answer means, and the key in `auth-source'.  `check-identity.el'
;; holds them to their rules; the probe uses the marker in its race.
;;
;; Every `auth-source' call that carries a secret runs inside
;; `techo-shell--quietly': no debug message, no password cache, no
;; debugger on a signal, no Emacs file lock.

;;; Code:

(require 'cl-lib)
(require 'subr-x)
(require 'auth-source)

;;;; The account ID and the tree's marker

(defconst techo-shell-account-id-re
  "\\`[0-9a-fA-F]\\{8\\}-[0-9a-fA-F]\\{4\\}-[0-9a-fA-F]\\{4\\}-[0-9a-fA-F]\\{4\\}-[0-9a-fA-F]\\{12\\}\\'"
  "An account ID: a UUID, as the guide's `GET /v1/account' shows one.")

(defconst techo-shell-marker ".techo-account"
  "The marker's name in the Techo directory.")

(defun techo-shell-account-id-p (string)
  "Non-nil when STRING has an account ID's form, and nothing else.
Only such a string is ever used to build a path."
  (and (stringp string)
       (let ((case-fold-search nil))
         (string-match-p techo-shell-account-id-re string))
       t))

(defun techo-shell-read-marker (tree)
  "Read TREE's marker.  Return the event the machine takes:
\(marker-none), (marker ID), (marker-invalid) or (marker-failed ERR)."
  (let ((file (expand-file-name techo-shell-marker tree)))
    (condition-case err
        (if (not (file-exists-p file))
            '(marker-none)
          (let ((text (with-temp-buffer
                        (insert-file-contents-literally file)
                        (buffer-string))))
            (if (and (string-suffix-p "\n" text)
                     (techo-shell-account-id-p (substring text 0 -1)))
                (list 'marker (substring text 0 -1))
              '(marker-invalid))))
      (error (list 'marker-failed (car err))))))

(defun techo-shell-bind (tree account)
  "Bind TREE to ACCOUNT, once.  Return the event the machine takes:
\(bound), (bind-refused OTHER), or (bind-failed WHY).
The marker is written to a temporary file and synced, then linked to
its name, which fails if the name exists: a reader never sees half a
marker, and of two binders exactly one wins."
  (if (not (techo-shell-account-id-p account))
      '(bind-failed account-invalid)
    (let ((marker (expand-file-name techo-shell-marker tree))
          (create-lockfiles nil)
          (write-region-inhibit-fsync nil)
          temp)
      (condition-case err
          (unwind-protect
              (progn
                (setq temp (make-temp-file (expand-file-name ".techo-account-" tree)))
                (write-region (concat account "\n") nil temp nil 'silent)
                (condition-case nil
                    (progn (add-name-to-file temp marker nil) '(bound))
                  (file-already-exists
                   (pcase (techo-shell-read-marker tree)
                     (`(marker ,named) (if (equal named account)
                                           '(bound)
                                         (list 'bind-refused named)))
                     (other (list 'bind-failed (car other)))))))
            (when (and temp (file-exists-p temp))
              (delete-file temp)))
        (error (list 'bind-failed (car err)))))))

;;;; Where things may be

(defun techo-shell--inside-p (file dir)
  "Non-nil when FILE is DIR or inside it, both by truename."
  (let ((file (file-name-as-directory (file-truename file)))
        (dir (file-name-as-directory (file-truename dir))))
    (string-prefix-p dir file)))

(defconst techo-shell-sync-markers '(".stfolder" ".dropbox")
  "Files a sync tool puts at the top of a folder it syncs.")

(defun techo-shell-data-dir-refusal (data tree)
  "Why the data directory DATA may not be used with the Techo directory TREE.
Return nil when it may, or one of `remote', `in-tree', `holds-tree' or
`synced'.  Neither `org-directory' nor a capture file's directory is a
ground: the default data directory sits in $HOME, as they may."
  (cond ((or (file-remote-p data) (file-remote-p tree)) 'remote)
        ((techo-shell--inside-p data tree) 'in-tree)
        ((techo-shell--inside-p tree data) 'holds-tree)
        ((let ((dir (file-name-as-directory (file-truename data))) found)
           (while (and dir (not found))
             (setq found (cl-some (lambda (m) (file-exists-p (expand-file-name m dir)))
                                  techo-shell-sync-markers))
             (let ((up (file-name-directory (directory-file-name dir))))
               (setq dir (and up (not (equal up dir)) up))))
           found)
         'synced)))

(defun techo-shell-tree-overlap (tree others)
  "The first of OTHERS, other scopes' Techo directories, that overlaps TREE.
Overlap is by truename, either way round."
  (cl-find-if (lambda (other)
                (or (techo-shell--inside-p tree other)
                    (techo-shell--inside-p other tree)))
              others))

(defconst techo-shell-floor '(:emacs "30.1" :sqlite "3.39.3" :org "9.7")
  "The oldest versions the client runs on.")

(defun techo-shell-floor-refusal (emacs sqlite org)
  "Which of EMACS, SQLITE and ORG, version strings, is below the floor.
SQLITE is nil when Emacs has no built-in SQLite.  Return nil, or a
list (WHAT HAVE NEED)."
  (cond ((version< emacs (plist-get techo-shell-floor :emacs))
         (list 'emacs emacs (plist-get techo-shell-floor :emacs)))
        ((null sqlite) (list 'sqlite nil (plist-get techo-shell-floor :sqlite)))
        ((version< sqlite (plist-get techo-shell-floor :sqlite))
         (list 'sqlite sqlite (plist-get techo-shell-floor :sqlite)))
        ((version< org (plist-get techo-shell-floor :org))
         (list 'org org (plist-get techo-shell-floor :org)))))

;;;; What a login's answer means

(defun techo-shell-login-outcome (status code)
  "The machine's word for a login answered STATUS with problem CODE.
STATUS is nil when no answer came.  `ok' for a key; otherwise a
refusal code.  A 500, a gateway's error, a timeout or no answer may
have made a key: `lost'."
  (pcase status
    (201 'ok)
    (401 (if (equal code "invalid_credentials") 'credentials 'lost))
    (409 (if (equal code "too_many_keys") 'key-cap 'invalid))
    (429 'rate-limited)
    (503 'unavailable)
    ((or 400 413 415) 'invalid)
    (_ 'lost)))

;;;; The key in auth-source

(defmacro techo-shell--quietly (&rest body)
  "Run BODY, an `auth-source' call carrying a secret, leaving no copy.
No debug message (it prints the search spec, secret included), no
password cache (it keeps the spec as a key), no debugger on a signal,
no Emacs file lock beside the file."
  (declare (indent 0))
  `(let ((auth-source-debug nil)
         (auth-source-do-cache nil)
         (debug-on-signal nil)
         (create-lockfiles nil))
     ,@body))

(defun techo-shell--secret (entry)
  "ENTRY's secret, a string or nil."
  (let ((secret (plist-get entry :secret)))
    (if (functionp secret) (funcall secret) secret)))

(defun techo-shell-key-read (host port user)
  "The secret stored for HOST, PORT and USER, or nil."
  (techo-shell--quietly
    (auth-source-forget-all-cached)
    (techo-shell--secret
     (car (auth-source-search :max 1 :host host :port port :user user)))))

(defun techo-shell-key-save (host port user secret)
  "Store SECRET for HOST, PORT and USER; believe it only on a read-back.
Return `saved', or (not-saved WHY)."
  (techo-shell--quietly
    (condition-case err
        (let* ((entry (car (auth-source-search :max 1 :create t :host host
                                               :port port :user user :secret secret)))
               (save (plist-get entry :save-function)))
          (when save (funcall save))
          (if (equal (techo-shell-key-read host port user) secret)
              'saved
            (list 'not-saved (if save 'not-read-back 'entry-exists))))
      (error (list 'not-saved (car err))))))

(defun techo-shell-key-drop (host port user)
  "Delete the entry for HOST, PORT and USER where the backend can.
Return `deleted', or (left SOURCE) naming the source that still holds
it, so the user can be told which line to remove."
  (techo-shell--quietly
    (condition-case nil (auth-source-delete :host host :port port :user user)
      (error nil))
    (let ((left (cl-loop for source in auth-sources
                         when (let ((auth-sources (list source)))
                                (auth-source-forget-all-cached)
                                (auth-source-search :max 1 :host host :port port :user user))
                         return source)))
      (auth-source-forget-all-cached)
      (if left (list 'left left) 'deleted))))

(defun techo-shell-plaintext-target (sources)
  "The unencrypted file a new key would be written to, given SOURCES.
SOURCES is a value of `auth-sources'.  A key goes to the first source
that can create one; return that file when it is not GPG-encrypted,
else nil."
  (cl-loop for source in sources
           for file = (cond ((stringp source) source)
                            ((and (consp source) (stringp (plist-get source :source)))
                             (plist-get source :source)))
           do (cond ((and (stringp source) (string-prefix-p "secrets:" source))
                     (cl-return nil))
                    ((memq source '(default)) (cl-return nil))
                    ((null file) nil)
                    ((string-match-p "\\.plist\\'" file) (cl-return nil))
                    ((string-match-p "\\.gpg\\'" file) (cl-return nil))
                    (t (cl-return file)))))

(provide 'identity-shell)

;;; identity-shell.el ends here
