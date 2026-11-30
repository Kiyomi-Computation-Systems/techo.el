(require 'org) (require 'org-id) (require 'sqlite)
(print (list :fsync-inhibit write-region-inhibit-fsync :sqlite (sqlite-version) :org (org-version)
  :lockfiles create-lockfiles :backup make-backup-files
  :rfn (with-temp-buffer (org-mode) require-final-newline)
  :coding (default-value (quote buffer-file-coding-system)) :locale locale-coding-system
  :id-track org-id-track-globally :id-file org-id-locations-file :ued user-emacs-directory
  :element-cache org-element-use-cache :fold org-fold-core-style :lang (getenv "LANG")))
