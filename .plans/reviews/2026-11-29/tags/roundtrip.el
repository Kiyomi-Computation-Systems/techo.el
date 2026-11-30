(progn
  (let ((tags (vector "50%" "a\"b" "back\\slash" "new\nline" "a:b" "c++" ":END:" "x y" "%s%d" "😀" "tab\there")))
    (with-temp-buffer
      (org-mode)
      (insert "* TODO T\n:PROPERTIES:\n:ID: t\n:TECHO_TAGS: []\n:END:\nBody\n")
      (goto-char (point-min)) (set-buffer-modified-p nil)
      (princ (format "write: %S\n" (techo-org-tags-write "t" (techo-org-tags-node-text) tags)))
      (princ (format "line: %S\n" (progn (goto-char (point-min)) (re-search-forward "^:TECHO_TAGS:.*$") (match-string 0))))
      (goto-char (point-min))
      (let ((r (techo-org-tags-read)))
        (princ (format "roundtrip equal: %S\n" (equal (plist-get r :tags) tags))))
      (princ (format "org-entry-get ID still: %S\n" (org-entry-get nil "ID")))
      (princ (format "preview of each: %S\n" (mapcar #'techo-tag-preview-safe tags))))))
