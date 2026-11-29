;;; probe-tag-format.el --- Observe Org tag storage -*- lexical-binding: t; -*-

;; Run: emacs -Q --batch -l .plans/probe-tag-format.el
;; This prints observations; it does not implement Techo serialization.
(require 'org)
(require 'json)

(princ (format "Emacs %s; Org %s\n" emacs-version (org-version)))
(dolist (tag '("work" "home-life" "c++" "a/b" "a:b" "日本" "❤"))
  (with-temp-buffer
    (org-mode)
    (insert (concat "* TODO Test :" tag ":\n"))
    (goto-char (point-min))
    (princ (format "%S => direct %S; title %S\n"
                   tag (org-get-tags nil t) (org-get-heading t t t t)))))

(let ((names ["home-life" "c++" "a:b" "日本" "❤"]))
  (with-temp-buffer
    (org-mode)
    (insert ":PROPERTIES:\n:ID: fixture\n:TECHO_KIND: note\n:TECHO_TAGS: "
            (decode-coding-string (json-serialize names) 'utf-8)
            "\n:END:\n#+title: Study\n")
    (goto-char (point-min))
    (princ (format "file property => %S\n"
                   (json-parse-string (org-entry-get nil "TECHO_TAGS" nil)))))
  (with-temp-buffer
    (org-mode)
    (insert "#+FILETAGS: :filetag:\n* Parent :parenttag:\n** TODO Task :direct:\n"
            ":PROPERTIES:\n:TECHO_TAGS: "
            (decode-coding-string (json-serialize names) 'utf-8) "\n:END:\n")
    (goto-char (point-min))
    (re-search-forward "^\\*\\* TODO")
    (beginning-of-line)
    (let ((org-use-tag-inheritance t))
      (princ (format "heading direct tags => %S; effective tags => %S\n"
                     (org-get-tags nil t) (org-get-tags))))
    (princ (format "heading property => %S\n"
                   (json-parse-string (org-entry-get nil "TECHO_TAGS" nil))))
    (goto-char (point-max))
    (insert "*** Child\n")
    (forward-line -1)
    (princ (format "child direct property => %S; inherited property => %S\n"
                   (org-entry-get nil "TECHO_TAGS" nil)
                   (org-entry-get nil "TECHO_TAGS" t)))))

;;; probe-tag-format.el ends here
