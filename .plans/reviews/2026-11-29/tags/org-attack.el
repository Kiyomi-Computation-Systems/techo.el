(progn
  (require 'org)
  (defmacro rv-buf (text &rest body)
    (declare (indent 1))
    `(with-temp-buffer (org-mode) (insert ,text) (goto-char (point-min))
                       (set-buffer-modified-p nil) ,@body))
  (defun rv (label value) (princ (format "%-34s %S\n" label value)))

  ;; T1 no space after the key
  (rv-buf "* Task\n:PROPERTIES:\n:ID: t\n:TECHO_TAGS:[\"a\"]\n:END:\n"
    (rv "T1 nospace techo-read" (techo-org-tags-read))
    (rv "T1 nospace org-entry-get ID" (org-entry-get nil "ID")))
  ;; T2 lower-case key
  (rv-buf "* Task\n:PROPERTIES:\n:ID: t\n:techo_tags: [\"a\"]\n:END:\n"
    (rv "T2 lowercase techo-read" (techo-org-tags-read)))
  ;; T3 lone surrogate
  (rv "T3 lone surrogate decode" (techo-org-tags-decode "[\"\\ud800\"]"))
  (rv "T3b surrogate pair decode" (techo-org-tags-decode "[\"\\ud83d\\ude00\"]"))
  ;; T4 deep nesting
  (rv "T4 deep nesting" (condition-case e (techo-org-tags-decode (concat (make-string 20000 ?\[) (make-string 20000 ?\]))) (error (list 'signal (car e)))))
  ;; T5 column-view style clear: org-entry-put ""
  (rv-buf "* Task\n:PROPERTIES:\n:ID: t\n:TECHO_TAGS: [\"a\"]\n:END:\n"
    (org-entry-put nil "TECHO_TAGS" "")
    (rv "T5 put \"\" -> text" (buffer-substring-no-properties (point-min) (point-max)))
    (rv "T5 put \"\" -> read" (techo-org-tags-read)))
  ;; T6 org-entry-delete
  (rv-buf "* Task\n:PROPERTIES:\n:ID: t\n:TECHO_TAGS: [\"a\"]\n:END:\n"
    (org-entry-delete nil "TECHO_TAGS")
    (rv "T6 delete -> read" (techo-org-tags-read)))
  ;; T7 auto-fill on a long property line
  (rv-buf "* Task\n:PROPERTIES:\n:ID: t\n:TECHO_TAGS: [\"alpha\",\"beta\",\"gamma\",\"delta\",\"epsilon\",\"zeta\",\"eta\",\"theta\"]\n:END:\n"
    (setq fill-column 40) (auto-fill-mode 1)
    (re-search-forward "theta\"") (insert ",") (self-insert-command 1 ?\s)
    (rv "T7 auto-fill text" (buffer-substring-no-properties (point-min) (point-max)))
    (rv "T7 auto-fill read" (techo-org-tags-read)))
  ;; T8 M-q on property line
  (rv-buf "* Task\n:PROPERTIES:\n:ID: t\n:TECHO_TAGS: [\"alpha\", \"beta\", \"gamma\", \"delta\", \"epsilon\", \"zeta\", \"eta\"]\n:END:\n"
    (setq fill-column 30)
    (re-search-forward "beta") (org-fill-paragraph)
    (rv "T8 M-q read" (techo-org-tags-read)))
  ;; T9 comment line before the file drawer: read and write
  (rv-buf "# -*- mode: org -*-\n:PROPERTIES:\n:ID: f\n:TECHO_TAGS: [\"old\"]\n:END:\n#+title: N\n"
    (rv "T9 comment+drawer read" (techo-org-tags-read))
    (rv "T9 write" (techo-org-tags-write "f" (buffer-string) ["new"]))
    (rv "T9 text" (buffer-string)))
  ;; T9b comment line before an unterminated file drawer
  (rv-buf "# -*- mode: org -*-\n:PROPERTIES:\n:ID: f\n:TECHO_TAGS: [\"old\"]\n#+title: N\n"
    (rv "T9b comment+broken read" (techo-org-tags-read)))
  ;; T10 file node with #+title before the drawer
  (rv-buf "#+title: N\n:PROPERTIES:\n:ID: f\n:TECHO_TAGS: [\"old\"]\n:END:\n"
    (rv "T10 title-first read" (techo-org-tags-read))
    (rv "T10 title-first ID" (org-entry-get nil "ID")))
  ;; T11 org-entry-put at file level keeps drawer first
  (rv-buf ":PROPERTIES:\n:ID: f\n:END:\n#+title: N\n"
    (org-entry-put nil "TECHO_TAGS" "[\"x\"]")
    (rv "T11 put file-level" (buffer-string)))
  ;; T12 two planning lines then drawer
  (rv-buf "* TODO Task\nSCHEDULED: <2026-11-29 Sun>\nDEADLINE: <2026-11-30 Mon>\n:PROPERTIES:\n:ID: t\n:TECHO_TAGS: [\"a\"]\n:END:\n"
    (rv "T12 two planning read" (techo-org-tags-read))
    (rv "T12 two planning ID" (org-entry-get nil "ID")))
  ;; T13 property inheritance as other tools see it
  (rv-buf ":PROPERTIES:\n:ID: f\n:TECHO_TAGS: [\"file\"]\n:END:\n#+title: N\n* TODO Child\n:PROPERTIES:\n:ID: c\n:END:\n"
    (re-search-forward "^\\* TODO")
    (let ((org-use-property-inheritance t))
      (rv "T13 inherit=t org-entry-get" (org-entry-get nil "TECHO_TAGS" 'selective))
      (rv "T13 techo read" (techo-org-tags-read))))
  ;; T14 trailing value garbage after array
  (rv-buf "* Task\n:PROPERTIES:\n:ID: t\n:TECHO_TAGS: [\"a\"] :keep:\n:END:\n"
    (rv "T14 trailing text" (techo-org-tags-read)))
  ;; T15 user types org-style value
  (rv-buf "* Task\n:PROPERTIES:\n:ID: t\n:TECHO_TAGS: work home\n:END:\n"
    (rv "T15 org-style value" (techo-org-tags-read)))
  ;; T16 preview of emoji with VS16 and ZWJ
  (rv "T16 preview heart+FE0F" (techo-tag-preview-safe "\u2764\ufe0f"))
  (rv "T16 preview ZWJ family" (techo-tag-preview-safe "\U0001F468\u200d\U0001F469\u200d\U0001F467"))
  (rv "T16 known check FE0F" (techo-tag-preview-with-known "\u2764\ufe0f" '("\u2764")))
  ;; T17 emoji-insert data: does Emacs' emoji table give FE0F for red heart?
  (require 'emoji nil t)
  (rv "T17 emoji--init" (condition-case e (progn (emoji--init) 'ok) (error e)))
  (rv "T17 red heart name" (condition-case e
                                (let (found)
                                  (maphash (lambda (k v) (when (and (stringp k) (string-match-p "\u2764" k)) (push k found))) emoji--all-bases)
                                  (mapcar (lambda (s) (mapcar (lambda (c) (format "%X" c)) s)) found))
                              (error (list 'err e)))))
