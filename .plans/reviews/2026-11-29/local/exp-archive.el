;;; -*- lexical-binding: t; -*-
(load (expand-file-name "incoming-write.el" default-directory) nil t)
(require 'org-archive)
(techo-in-with-fixture
  (let* ((file (expand-file-name "tasks.org" dir)) (saves nil)
         (after-save-hook (list (lambda () (push (file-name-nondirectory buffer-file-name) saves)))))
    (with-current-buffer (find-file-noselect file)
      (goto-char (point-min)) (re-search-forward "^\\* TODO Second") (org-archive-subtree))
    (let ((archive (car (directory-files dir t "_archive"))))
      (princ (format "A1 archive=%S hook-saves=%S source-buffer-modified=%S id-on-disk-in-source=%S id-in-archive=%S archive-in-scan-pattern=%S\n"
                     (and archive (file-name-nondirectory archive)) saves
                     (buffer-modified-p (get-file-buffer file))
                     (and (string-search techo-in-second (techo-in-file-text file)) t)
                     (and archive (string-search techo-in-second (techo-in-file-text archive)) t)
                     (and archive (string-match-p "\\.org\\'" archive) t))))))
