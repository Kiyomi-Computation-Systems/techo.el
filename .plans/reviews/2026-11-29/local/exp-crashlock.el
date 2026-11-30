;;; -*- lexical-binding: t; -*-
(load (expand-file-name "incoming-write.el" default-directory) nil t)
(techo-in-with-fixture
  (techo-in-notify db techo-in-first 8)
  (sqlite-close db) (setq db nil)
  (techo-probe-run-to-cut techo-in-source (list 'techo-in-child dir ''buffer-written) dir 'buffer-written)
  (princ (format "K5-after-SIGKILL-at-buffer-written lock=%S scan-pattern-matches=%S\n"
                 (file-symlink-p (expand-file-name ".#tasks.org" dir)) (directory-files dir nil "\\.org\\'"))))
