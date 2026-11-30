;;; Development toolchain for Techo.el.
;;;
;;; Enter it with scripts/guix-env, which pins Guix to channels.scm and runs
;;; this manifest in a container with no network and no git. Plain
;;; `guix shell -m manifest.scm` also loads this file, but against whatever
;;; Guix you have pulled.

(specifications->manifest
 '(;; Emacs 30.2 at the pin, the recorded baseline, with its bundled Org
   ;; (9.7.11) and native SQLite. No X: every check runs in batch. Not
   ;; emacs-minimal, which is built without SQLite. No separate Org or
   ;; SQLite package: the client targets what Emacs itself ships and links.
   "emacs-no-x"
   ;; The bounded protocol models and the mutation runners under .plans/.
   "python"
   ;; What the Makefile and scripts shell out to. The container has
   ;; nothing else.
   "bash" "coreutils" "make" "grep" "sed" "gawk" "findutils" "diffutils"))
