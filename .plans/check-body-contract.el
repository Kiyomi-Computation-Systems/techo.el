;;; check-body-contract.el --- The Org contract's executable fixtures -*- lexical-binding: t; -*-

;;; Commentary:

;; ERT fixtures for .plans/body-contract.md, on the prototype in
;; body-contract.el.  Run:
;;
;;   emacs -Q --batch -l .plans/check-body-contract.el -f ert-run-tests-batch-and-exit

;;; Code:

(require 'ert)
(load (expand-file-name "body-contract.el" (file-name-directory (or load-file-name buffer-file-name))) nil t)

;;; Fixtures

(defun techo-bc-id (n)
  "Return the fixture node ID ending in the hex digit string N."
  (concat "019ae000-0000-7000-8000-" (string-pad n 12 ?0 t)))

(defconst techo-bc-note
  (concat "# -*- mode: org -*-\n"
          ":PROPERTIES:\n"
          ":ID: " (techo-bc-id "1") "\n"
          ":TECHO_KIND: note\n"
          ":TECHO_PARENT: [[id:" (techo-bc-id "2") "][Winter edition]]\n"
          ":TECHO_TAGS: [\"c++\",\"日本\"]\n"
          ":TECHO_RELATED: [\"" (techo-bc-id "3") "\"]\n"
          ":TECHO_AT: 2026-12-01T15:00\n"
          ":TECHO_CONTENT_TYPE: text/org\n"
          ":CATEGORY: study\n"
          ":END:\n"
          "#+title: Study notes\n"
          "#+filetags: :school:\n"
          "Opening prose with a [[id:" (techo-bc-id "3") "][link]].\n"
          "* Meeting\n"
          ":LOGBOOK:\n"
          "CLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00\n"
          ":END:\n"
          "Agenda.\n"
          "#+begin_src org\n"
          ":LOGBOOK:\n"
          "CLOCK: [2026-12-01 Tue 12:00]--[2026-12-01 Tue 13:00] =>  1:00\n"
          ":END:\n"
          "#+end_src\n"
          "- Note taken on [2026-12-01 Tue 14:00] \\\\\n"
          "  stays prose here\n"
          "CLOCK: [2026-12-01 Tue 15:00]--[2026-12-01 Tue 15:30] =>  0:30\n"
          "Closing prose.\n")
  "A Note with every field, local-only text and a block that looks local.")

(defconst techo-bc-note-body
  (concat "#+filetags: :school:\n"
          "Opening prose with a [[id:" (techo-bc-id "3") "][link]].\n"
          "* Meeting\n"
          "Agenda.\n"
          "#+begin_src org\n"
          ":LOGBOOK:\n"
          "CLOCK: [2026-12-01 Tue 12:00]--[2026-12-01 Tue 13:00] =>  1:00\n"
          ":END:\n"
          "#+end_src\n"
          "- Note taken on [2026-12-01 Tue 14:00] \\\\\n"
          "  stays prose here\n"
          "Closing prose.\n")
  "The body of `techo-bc-note'.")

(defconst techo-bc-task
  (concat "** DONE [#A] Buy milk :errand:\n"
          "DEADLINE: <2026-12-04 Fri +1w> SCHEDULED: <2026-12-01 Tue 09:00> CLOSED: [2026-11-30 Mon 10:00]\n"
          ":PROPERTIES:\n"
          ":ID: " (techo-bc-id "4") "\n"
          ":TECHO_KIND: task\n"
          ":TECHO_TAGS: []\n"
          ":TECHO_BLOCKS: [\"" (techo-bc-id "5") "\"]\n"
          ":TECHO_CONTENT_TYPE: text/org\n"
          ":CLIENT: Maya\n"
          ":END:\n"
          ":LOGBOOK:\n"
          "- State \"DONE\"       from \"TODO\"       [2026-11-30 Mon 10:00]\n"
          "CLOCK: [2026-11-29 Sun 09:00]--[2026-11-29 Sun 09:30] =>  0:30\n"
          ":END:\n"
          "- Note taken on [2026-11-30 Mon 08:00] \\\\\n"
          "  outside the drawer\n"
          "Body prose.\n"
          "*** Shop list\n"
          "- [ ] milk\n")
  "A level-2 Task with planning, priority, native tags and local text.")

(defconst techo-bc-contact
  (concat "* Maya Chen\n"
          ":PROPERTIES:\n"
          ":ID: " (techo-bc-id "6") "\n"
          ":TECHO_KIND: contact\n"
          ":TECHO_TAGS: [\"friends\"]\n"
          ":TECHO_CONTENT_TYPE: text/org\n"
          ":END:\n"
          ":TECHO_CONTACT:\n"
          "{\"name\":{\"components\":[{\"kind\":\"given\",\"value\":\"Maya\"},"
          "{\"kind\":\"surname\",\"value\":\"Chen\"}]},"
          "\"emails\":{\"e1\":{\"address\":\"maya@example.com\",\"pref\":1}},\"x-future\":true}\n"
          ":END:\n"
          "Met at the fair.\n")
  "A Contact with its block, a member the client does not know, and prose.")

(defconst techo-bc-markdown
  (concat ":PROPERTIES:\n"
          ":ID: " (techo-bc-id "7") "\n"
          ":TECHO_KIND: note\n"
          ":TECHO_TAGS: []\n"
          ":TECHO_CONTENT_TYPE: text/markdown\n"
          ":END:\n"
          "#+title: Shopping\n"
          "#+begin_src markdown\n"
          ",* apples\n"
          "- pears\n"
          ",#+end_src\n"
          "#+end_src\n")
  "A Note whose body is Markdown, shown read-only in a source block.")

(defconst techo-bc-enrolled
  (concat "* TODO Enrolled\n"
          ":PROPERTIES:\n"
          ":ID: 1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11\n"
          ":TECHO_ID: " (techo-bc-id "8") "\n"
          ":TECHO_KIND: task\n"
          ":TECHO_TAGS: []\n"
          ":TECHO_CONTENT_TYPE: text/org\n"
          ":END:\n")
  "A heading enrolled with an Org ID of its own, version 4.")

(defconst techo-bc-project
  (concat ":PROPERTIES:\n"
          ":ID: " (techo-bc-id "9") "\n"
          ":TECHO_KIND: project\n"
          ":TECHO_TAGS: []\n"
          ":TECHO_CONTENT_TYPE: text/org\n"
          ":END:\n"
          "#+title: Winter edition\n"
          "A brief description.\n")
  "A Project.")

(defconst techo-bc-journal
  (concat ":PROPERTIES:\n"
          ":ID: " (techo-bc-id "b") "\n"
          ":TECHO_KIND: journal\n"
          ":TECHO_PARENT: " (techo-bc-id "9") "\n"
          ":TECHO_TAGS: []\n"
          ":TECHO_CONTENT_TYPE: text/org\n"
          ":END:\n"
          "#+title: Diary\n")
  "A Journal in a Project, its parent a bare ID, its body empty.")

(defconst techo-bc-normal-fixtures
  (list techo-bc-note techo-bc-task techo-bc-contact techo-bc-markdown techo-bc-enrolled
        techo-bc-project techo-bc-journal)
  "Every fixture in normal form.")

(defun techo-bc-task-at (level body &optional extra)
  "Return a TODO Task at heading LEVEL holding BODY, EXTRA in its drawer."
  (concat (make-string level ?*) " TODO Task\n:PROPERTIES:\n:ID: " (techo-bc-id "c")
          "\n:TECHO_KIND: task\n:TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: text/org\n" (or extra "") ":END:\n" body))

(defun techo-bc-note-with (body &optional drawer title)
  "Return a Note holding BODY, DRAWER lines in its drawer, TITLE as its title line."
  (concat ":PROPERTIES:\n:ID: " (techo-bc-id "d") "\n:TECHO_KIND: note\n" (or drawer ":TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: text/org\n")
          ":END:\n" (or title "#+title: N\n") body))

;;; Helpers

(defun techo-bc-value (text &optional config)
  "Return the value TEXT projects to, by CONFIG; a refusal fails the test."
  (let ((result (techo-body-project text config)))
    (should (equal (list text (plist-get result :refused)) (list text nil)))
    (plist-get result :value)))

(defun techo-bc-rule (result)
  "Return the rule RESULT was refused by, or the symbol `none'."
  (or (plist-get result :refused) 'none))

(defun techo-bc-change (value &rest changes)
  "Return a copy of the node VALUE with CHANGES, a plist, made."
  (let ((copy (copy-sequence value)))
    (while changes
      (setq copy (plist-put copy (pop changes) (pop changes))))
    copy))

(defun techo-bc-inject (text value &optional config)
  "Return the text VALUE injected into TEXT gives, or the refusal's rule.
An error is a value too, (error SYMBOL): the contract never crashes."
  (condition-case err
      (let ((result (techo-body-inject text value config)))
        (or (plist-get result :text) (plist-get result :refused)))
    (error (list 'error (car err)))))

(defun techo-bc-inject-rule (text value &optional config)
  "Return the rule refusing VALUE injected into TEXT, `none', or (error SYMBOL)."
  (condition-case err
      (techo-bc-rule (techo-body-inject text value config))
    (error (list 'error (car err)))))

(defun techo-bc-merge (base local remote)
  "Return the merge of LOCAL and REMOTE from BASE, or (error SYMBOL)."
  (condition-case err
      (techo-body-merge base local remote)
    (error (list 'error (car err)))))

(defun techo-bc-local (text &optional config)
  "Return TEXT's local-only text as (TEXT . ANCHOR) pairs."
  (plist-get (plist-get (techo-body-project text config) :residue) :local))

(defun techo-bc-round-trip (text value &optional config)
  "Inject VALUE into TEXT and project it back.
Return :same when the projection is VALUE, normalised, and the local
text is unchanged; otherwise the refusal's rule or what came back."
  (let* ((result (techo-body-inject text value config)))
    (if (plist-get result :refused)
        (plist-get result :refused)
      (let ((back (techo-body-project (plist-get result :text) config)))
        (if (and (equal (plist-get back :value) (techo-body-normal value))
                 (or (null text)
                     (equal (mapcar #'car (techo-bc-local text config))
                            (mapcar #'car (plist-get (plist-get back :residue) :local)))))
            :same
          (list :got (plist-get back :value) :text (plist-get result :text)))))))

;;; Per kind: the exact value of each fixture

(ert-deftest techo-body-note-projects-exactly ()
  (should (equal (techo-body-project techo-bc-note)
                 (list :value (list :id (techo-bc-id "1") :org-id (techo-bc-id "1") :kind "note"
                                    :title "Study notes" :body techo-bc-note-body
                                    :content-type "text/org" :parent (techo-bc-id "2")
                                    :tags ["c++" "日本"] :mentions [] :related (vector (techo-bc-id "3"))
                                    :blocks [] :props '((at . "2026-12-01T15:00")))
                       :residue (list :keyword nil :priority nil :native-tags nil :closed nil
                                      :file-head "# -*- mode: org -*-\n"
                                      :properties '(":CATEGORY: study\n")
                                      :local (list (cons (concat ":LOGBOOK:\nCLOCK: [2026-12-01 Tue 10:00]"
                                                                 "--[2026-12-01 Tue 11:00] =>  1:00\n:END:\n")
                                                         '("* Meeting"))
                                                   (cons (concat "CLOCK: [2026-12-01 Tue 15:00]--"
                                                                 "[2026-12-01 Tue 15:30] =>  0:30\n")
                                                         '("* Meeting"))))))))

(ert-deftest techo-body-task-projects-exactly ()
  (should (equal (techo-body-project techo-bc-task)
                 (list :value (list :id (techo-bc-id "4") :org-id (techo-bc-id "4") :kind "task"
                                    :title "Buy milk" :body "Body prose.\n* Shop list\n- [ ] milk\n"
                                    :content-type "text/org" :parent nil :tags []
                                    :mentions [] :related [] :blocks (vector (techo-bc-id "5"))
                                    :props '((status . "DONE") (deadline . "2026-12-04")
                                             (scheduled . "2026-12-01T09:00")))
                       :residue (list :keyword "DONE" :priority "[#A]" :native-tags ":errand:"
                                      :closed "[2026-11-30 Mon 10:00]" :file-head ""
                                      :properties '(":CLIENT: Maya\n")
                                      :local (list (cons (concat ":LOGBOOK:\n"
                                                                 "- State \"DONE\"       from \"TODO\"       "
                                                                 "[2026-11-30 Mon 10:00]\n"
                                                                 "CLOCK: [2026-11-29 Sun 09:00]--"
                                                                 "[2026-11-29 Sun 09:30] =>  0:30\n:END:\n"
                                                                 "- Note taken on [2026-11-30 Mon 08:00] \\\\\n"
                                                                 "  outside the drawer\n")
                                                         nil)))))))

(ert-deftest techo-body-contact-projects-exactly ()
  (should (equal (techo-bc-value techo-bc-contact)
                 (list :id (techo-bc-id "6") :org-id (techo-bc-id "6") :kind "contact"
                       :title "Maya Chen" :body "Met at the fair.\n" :content-type "text/org"
                       :parent nil :tags ["friends"] :mentions [] :related [] :blocks []
                       :props '((name (components . [((kind . "given") (value . "Maya"))
                                                     ((kind . "surname") (value . "Chen"))]))
                                (emails (e1 (address . "maya@example.com") (pref . 1)))
                                (x-future . t))))))

(ert-deftest techo-body-project-and-journal-project-exactly ()
  (should (equal (mapcar #'techo-bc-value (list techo-bc-project techo-bc-journal))
                 (list (list :id (techo-bc-id "9") :org-id (techo-bc-id "9") :kind "project"
                             :title "Winter edition" :body "A brief description.\n"
                             :content-type "text/org" :parent nil :tags [] :mentions [] :related [] :blocks []
                             :props nil)
                       (list :id (techo-bc-id "b") :org-id (techo-bc-id "b") :kind "journal"
                             :title "Diary" :body "" :content-type "text/org"
                             :parent (techo-bc-id "9") :tags [] :mentions [] :related [] :blocks [] :props nil)))))

;;; The two laws

(ert-deftest techo-body-normal-text-round-trips-byte-for-byte ()
  "inject (text, project (text)) is text, for every normal fixture."
  (dolist (text techo-bc-normal-fixtures)
    (should (equal (techo-bc-inject text (techo-bc-value text)) text))))

(ert-deftest techo-body-injected-value-projects-back ()
  "project (inject (text, v)) is v, for a change of every field of every kind."
  (let ((note (techo-bc-value techo-bc-note)) (task (techo-bc-value techo-bc-task))
        (contact (techo-bc-value techo-bc-contact)) (md (techo-bc-value techo-bc-markdown))
        (enrolled (techo-bc-value techo-bc-enrolled)) (project (techo-bc-value techo-bc-project))
        (journal (techo-bc-value techo-bc-journal)))
    (dolist (case (list (list techo-bc-note (techo-bc-change note :title "Renamed" :tags ["new"]
                                                             :parent nil :related []
                                                             :props '((at . "2026-12-02"))))
                        (list techo-bc-note (techo-bc-change note :body (concat "New opening.\n"
                                                                                techo-bc-note-body
                                                                                "* Added\nText.\n")))
                        (list techo-bc-note (techo-bc-change note :props nil :parent (techo-bc-id "9")))
                        (list techo-bc-task (techo-bc-change task :title "Buy oat milk"
                                                             :props '((status . "WONTDO")
                                                                      (scheduled . "2026-12-02"))))
                        (list techo-bc-task (techo-bc-change task :props '((status . "TODO"))
                                                             :blocks [] :related (vector (techo-bc-id "1"))))
                        (list techo-bc-task (techo-bc-change task :body "Rewritten.\n* Shop list\n- [X] milk\n"))
                        (list techo-bc-contact (techo-bc-change contact :title "Maya L. Chen"
                                                                :props '((emails (e1 (address . "m@example.com"))))
                                                                :body ""))
                        (list techo-bc-markdown (techo-bc-change md :title "Groceries"
                                                                 :body "# list\n* eggs\n#+begin_src\n"))
                        (list techo-bc-enrolled (techo-bc-change enrolled :title "Renamed"
                                                                 :body "Now with prose.\n"))
                        (list techo-bc-project (techo-bc-change project :body "" :title ""))
                        (list techo-bc-journal (techo-bc-change journal :parent nil
                                                                :body "* 2026-12-01\nEntry.\n"))))
      (should (equal (list (car case) (techo-bc-round-trip (car case) (cadr case)))
                     (list (car case) :same))))))

(ert-deftest techo-body-new-node-of-every-kind ()
  "A node Techo makes has an Org ID equal to its node ID, and round-trips."
  (dolist (value (list (list :id (techo-bc-id "e1") :kind "note" :title "N" :body "Text.\n"
                             :content-type "text/org" :parent nil :tags [] :mentions [] :related [] :blocks []
                             :props '((at . "2026-12-01")))
                       (list :id (techo-bc-id "e2") :kind "task" :title "T" :body ""
                             :content-type "text/org" :parent (techo-bc-id "9") :tags ["a"]
                             :mentions [] :related [] :blocks []
                             :props '((status . "DONE") (deadline . "2026-12-01T20:00:00Z")))
                       (list :id (techo-bc-id "e3") :kind "contact" :title "Ada" :body "Hi.\n"
                             :content-type "text/org" :parent nil :tags [] :mentions [] :related [] :blocks []
                             :props nil)
                       (list :id (techo-bc-id "e4") :kind "journal" :title "J" :body ""
                             :content-type "text/org" :parent nil :tags [] :mentions [] :related [] :blocks []
                             :props nil)))
    (let ((text (techo-bc-inject nil value)))
      (should (string-match-p (concat "^:ID: " (plist-get value :id) "$") text))
      (should-not (string-match-p "TECHO_ID" text))
      (should (equal (techo-bc-value text)
                     (append (list :id (plist-get value :id) :org-id (plist-get value :id))
                             (cddr value)))))))

;;; Heading levels (D1)

(ert-deftest techo-body-heading-levels-are-relative ()
  (should (equal (mapcar (lambda (level)
                           (plist-get (techo-bc-value
                                       (techo-bc-task-at level
                                                         (concat "Prose.\n" (make-string (+ level 1) ?*)
                                                                 " Sub\n" (make-string (+ level 2) ?*)
                                                                 " Deeper\n*not a heading\n")))
                                      :body))
                         '(1 2 3))
                 (make-list 3 "Prose.\n* Sub\n** Deeper\n*not a heading\n"))))

(ert-deftest techo-body-incoming-headings-are-demoted-not-siblings ()
  "D1: a body's top-level heading goes under the Task, in a shared file too."
  (let* ((first (techo-bc-task-at 1 "Old prose.\n"))
         (second (concat "* TODO Second\n:PROPERTIES:\n:ID: " (techo-bc-id "f")
                         "\n:TECHO_KIND: task\n:TECHO_TAGS: []\n:END:\nSecond prose.\n"))
         (file (concat "#+title: Tasks\n" first second))
         (incoming "Remote prose.\n* Section from another client\n** Its child\nMore.\n")
         (written (techo-bc-inject first (techo-bc-change (techo-bc-value first) :body incoming)))
         (spliced (concat "#+title: Tasks\n" written second)))
    (should (equal written (techo-bc-task-at 1 (concat "Remote prose.\n** Section from another client\n"
                                                       "*** Its child\nMore.\n"))))
    ;; Our split and Org's own agree: the section is inside the first
    ;; Task, and the second Task's text is untouched.
    (should (equal (mapcar (lambda (node) (substring spliced (plist-get node :start) (plist-get node :end)))
                           (techo-body-file-nodes spliced))
                   (list written second)))
    (with-temp-buffer
      (org-mode)
      (insert spliced)
      (should (equal (org-map-entries (lambda () (cons (org-current-level) (org-get-heading t t t t))))
                     '((1 . "Task") (2 . "Section from another client") (3 . "Its child") (1 . "Second")))))
    ;; Inserted as it came, the section would escape: the trap the rule avoids.
    (with-temp-buffer
      (org-mode)
      (insert "#+title: Tasks\n" first incoming second)
      (should (equal (org-map-entries #'org-current-level) '(1 1 2 1))))
    (should (equal (mapcar (lambda (node) (plist-get node :id)) (techo-body-file-nodes file))
                   (list (techo-bc-id "c") (techo-bc-id "f"))))))

(ert-deftest techo-body-heading-too-deep ()
  (let ((task (techo-bc-value (techo-bc-task-at 2 ""))))
    (should (equal (mapcar (lambda (stars)
                             (techo-bc-rule (techo-body-inject (techo-bc-task-at 2 "")
                                                               (techo-bc-change task :body
                                                                                (concat (make-string stars ?*)
                                                                                        " Deep\n")))))
                           '(12 13))
                   '(none heading-too-deep)))
    (should (equal (mapcar (lambda (stars)
                             (techo-bc-rule (techo-body-project
                                             (techo-bc-task-at 2 (concat (make-string stars ?*) " Deep\n")))))
                           '(14 15))
                   '(none heading-too-deep)))))

(ert-deftest techo-body-text-after-the-subtree-is-refused ()
  (should (equal (techo-bc-rule (techo-body-project (concat (techo-bc-task-at 2 "Prose.\n") "** Sibling\n")))
                 'not-a-subtree)))

;;; Local-only text

(ert-deftest techo-body-local-only-text-in-every-position ()
  "Decision 3: LOGBOOK, CLOCK lines and logged notes are no part of a body."
  (let ((logbook ":LOGBOOK:\nCLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00\n:END:\n")
        (clock "CLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00\n")
        (state "- State \"DONE\"       from \"TODO\"       [2026-12-01 Tue 10:00]\n")
        (note "- Note taken on [2026-12-01 Tue 10:00] \\\\\n  a logged note\n"))
    (dolist (case
             (list
              ;; text under the Task's drawer                   body                local
              (list (concat logbook "Prose.\n")                 "Prose.\n"          (list (cons logbook nil)))
              (list (concat clock "Prose.\n")                   "Prose.\n"          (list (cons clock nil)))
              (list (concat state note "Prose.\n")              "Prose.\n"          (list (cons (concat state note) nil)))
              (list (concat logbook state "Prose.\n")           "Prose.\n"          (list (cons (concat logbook state) nil)))
              (list (concat "Prose.\n" state)                   (concat "Prose.\n" state) nil)
              (list (concat "Prose.\n" clock "More.\n")         "Prose.\nMore.\n"   (list (cons clock nil)))
              (list (concat "Prose.\n** Sub\nSCHEDULED: <2026-12-01 Tue>\n" logbook note "Sub prose.\n")
                    "Prose.\n* Sub\nSCHEDULED: <2026-12-01 Tue>\nSub prose.\n"
                    (list (cons (concat logbook note) '("* Sub"))))
              (list (concat "** Sub\n:PROPERTIES:\n:CUSTOM_ID: s\n:END:\n" state "Sub prose.\n")
                    "* Sub\n:PROPERTIES:\n:CUSTOM_ID: s\n:END:\nSub prose.\n"
                    (list (cons state '("* Sub"))))
              (list (concat "#+begin_example\n" logbook "#+end_example\n")
                    (concat "#+begin_example\n" logbook "#+end_example\n") nil)
              (list (concat "#+begin_quote\n" clock "#+end_quote\n")
                    "#+begin_quote\n#+end_quote\n" (list (cons clock nil)))
              (list (concat "Prose.\n" logbook)                 "Prose.\n"          (list (cons logbook nil)))
              ;; A note goes on as Org's item does: past one blank line.
              (list (concat "- Note taken on [2026-12-01 Tue 10:00] \\\\\n  one\n\n  two\n" "Prose.\n")
                    "Prose.\n" (list (cons "- Note taken on [2026-12-01 Tue 10:00] \\\\\n  one\n\n  two\n" nil)))
              ;; A state note for a heading that lost its keyword.
              (list (concat "- State              from \"TODO\"       [2026-12-01 Tue 10:00]\n" "Prose.\n")
                    "Prose.\n" (list (cons "- State              from \"TODO\"       [2026-12-01 Tue 10:00]\n" nil)))
              ;; The other default note headings.
              (list (concat "- Rescheduled from \"[2026-11-30 Mon]\" on [2026-12-01 Tue 10:00]\n"
                            "- Not scheduled, was \"[2026-11-30 Mon]\" on [2026-12-01 Tue 10:00]\n"
                            "- New deadline from \"[2026-11-30 Mon]\" on [2026-12-01 Tue 10:00]\n"
                            "- Removed deadline, was \"[2026-11-30 Mon]\" on [2026-12-01 Tue 10:00]\n"
                            "- Refiled on [2026-12-01 Tue 10:00]\n"
                            "- CLOSING NOTE [2026-12-01 Tue 10:00] \\\\\n  done\n" "Prose.\n")
                    "Prose.\n"
                    (list (cons (concat "- Rescheduled from \"[2026-11-30 Mon]\" on [2026-12-01 Tue 10:00]\n"
                                        "- Not scheduled, was \"[2026-11-30 Mon]\" on [2026-12-01 Tue 10:00]\n"
                                        "- New deadline from \"[2026-11-30 Mon]\" on [2026-12-01 Tue 10:00]\n"
                                        "- Removed deadline, was \"[2026-11-30 Mon]\" on [2026-12-01 Tue 10:00]\n"
                                        "- Refiled on [2026-12-01 Tue 10:00]\n"
                                        "- CLOSING NOTE [2026-12-01 Tue 10:00] \\\\\n  done\n")
                                nil)))
              ;; Notes, then an item that is no note: the list goes on as prose.
              (list (concat state "- buy milk\n" note)
                    (concat "- buy milk\n" note) (list (cons state nil)))
              ;; A clock is CLOCK:, a blank and a date stamp, or Org's bare duration.
              (list "Prose.\nCLOCK: =>  1:00\nCLOCK: [2026-12-01 Tue 10:00] was the meter.\n"
                    "Prose.\nCLOCK: [2026-12-01 Tue 10:00] was the meter.\n" (list (cons "CLOCK: =>  1:00\n" nil)))
              ;; Verbatim, export, comment and verse blocks, and a LaTeX environment, hold text.
              (list (concat "#+begin_export html\n" clock "#+end_export\n#+begin_comment\n" clock "#+end_comment\n"
                            "#+begin_verse\n" clock "#+end_verse\n\\begin{verbatim}\n" clock "\\end{verbatim}\n")
                    (concat "#+begin_export html\n" clock "#+end_export\n#+begin_comment\n" clock "#+end_comment\n"
                            "#+begin_verse\n" clock "#+end_verse\n\\begin{verbatim}\n" clock "\\end{verbatim}\n")
                    nil)
              ;; Another drawer at the log position ends it: a note after it is prose.
              (list (concat "** Sub\n:NOTES:\nx\n:END:\n" note)
                    (concat "* Sub\n:NOTES:\nx\n:END:\n" note) nil)
              ;; A run under the second of two sibling headings is under that one only.
              (list (concat "** A\nx\n** B\ny\n" clock)
                    "* A\nx\n* B\ny\n" (list (cons clock '("* B"))))
              ;; A drawer holds what Org parses in it; a LOGBOOK cannot nest in one.
              (list ":NOTES:\n:LOGBOOK:\n:END:\nkept\n:END:\n" ":NOTES:\n:LOGBOOK:\n:END:\nkept\n:END:\n" nil)
              ;; A sub-heading's broken property drawer is a drawer Org parses into.
              (list (concat "** Sub\n:PROPERTIES:\n:CUSTOM_ID: sub\n:LOGBOOK:\n" clock ":END:\nSub text.\n")
                    "* Sub\n:PROPERTIES:\n:CUSTOM_ID: sub\n:LOGBOOK:\n:END:\nSub text.\n"
                    (list (cons clock '("* Sub"))))))
      (let ((text (techo-bc-task-at 1 (car case))))
        (should (equal (list (car case) (plist-get (techo-bc-value text) :body) (techo-bc-local text))
                       case))
        (should (equal (techo-bc-inject text (techo-bc-value text)) text))))))

(ert-deftest techo-body-remote-body-keeps-local-text-in-place ()
  "An incoming body never moves, drops or duplicates local-only text."
  (let* ((task techo-bc-task) (note techo-bc-note)
         (task-value (techo-bc-value task)) (note-value (techo-bc-value note)))
    ;; Lines added at the top, in the middle and at the end.
    (should (equal (techo-bc-inject task (techo-bc-change task-value :body
                                                          "Remote first.\nBody prose.\n*** Deep\n* Shop list\n- [ ] milk\n- [ ] eggs\n"))
                   (replace-regexp-in-string
                    "Body prose.\n\\*\\*\\* Shop list\n- \\[ \\] milk\n"
                    "Remote first.\nBody prose.\n***** Deep\n*** Shop list\n- [ ] milk\n- [ ] eggs\n"
                    task t t)))
    (let* ((body (string-replace "Agenda.\n" "Agenda, edited.\nA new line.\n"
                                 (string-replace "Closing prose.\n" "Closing prose, edited.\n"
                                                 techo-bc-note-body)))
           (written (techo-bc-inject note (techo-bc-change note-value :body (concat "New top.\n" body)))))
      (should (equal (techo-bc-local written) (techo-bc-local note)))
      (should (equal (plist-get (techo-bc-value written) :body) (concat "New top.\n" body))))))

(ert-deftest techo-body-local-anchor-lost ()
  "Local text whose line the remote deleted is refused, never re-homed."
  (let* ((note techo-bc-note) (value (techo-bc-value note)))
    (should (equal (mapcar (lambda (body)
                             (techo-bc-rule (techo-body-inject note (techo-bc-change value :body body))))
                           (list (string-replace "* Meeting\n" "* Meeting, renamed\n" techo-bc-note-body)
                                 (string-replace "  stays prose here\n" "" techo-bc-note-body)
                                 (string-replace "Agenda.\n" "Agenda, edited.\n" techo-bc-note-body)))
                   '(local-anchor-lost local-anchor-lost none)))))

(ert-deftest techo-body-local-text-cannot-be-written-into-a-block ()
  "A remote edit that would put local text inside a block is refused."
  (let* ((text (techo-bc-task-at 1 (concat "Prose.\nCLOCK: [2026-12-01 Tue 10:00]\nMore.\n")))
         (value (techo-bc-value text)))
    (should (equal (techo-bc-rule (techo-body-inject text (techo-bc-change value :body
                                                                         "#+begin_src text\nProse.\nMore.\n#+end_src\n")))
                   'unrepresentable))))

;;; Hostile bodies

(ert-deftest techo-body-hostile-incoming-bodies ()
  "Each incoming body round-trips or is refused by a named rule."
  (let ((task (techo-bc-task-at 1 "Old.\n")) (contact (concat "* C\n:PROPERTIES:\n:ID: " (techo-bc-id "aa")
                                                             "\n:TECHO_KIND: contact\n:TECHO_TAGS: []\n:END:\n"))
        (note (techo-bc-note-with "Old.\n")))
    (dolist (case
             `((,task "Remote prose.\n* Section from another client\nMore.\n" :same)
               (,task "SCHEDULED: <2026-12-01 Tue>\nText.\n" :same)
               (,task ":PROPERTIES:\n:X: y\n:END:\nText.\n" :same)
               (,task ":LOGBOOK:\nCLOCK: [2026-12-01 Tue 10:00]\n:END:\n" body-local-syntax)
               (,task "CLOCK: [2026-12-01 Tue 10:00]\n" body-local-syntax)
               (,task "- State \"DONE\" from \"TODO\" [2026-12-01 Tue 10:00]\nText.\n" body-local-syntax)
               (,task "Text.\n- State \"DONE\" from \"TODO\" [2026-12-01 Tue 10:00]\n" :same)
               (,task "* H\n- Note taken on [2026-12-01 Tue 10:00]\n" body-local-syntax)
               (,task ":LOGBOOK:\nnever ends\n" :same)
               (,task "Prose.\nCLOCK: [2026-12-01 Tue 10:00] was when the meter read 4.\n" :same)
               (,task "\\begin{verbatim}\nCLOCK: [2026-12-01 Tue 10:00]\n\\end{verbatim}\n" :same)
               (,task ":NOTES:\n:LOGBOOK:\n:END:\nkept in the notes\n:END:\n" :same)
               (,task ":tada:\nProse.\n:LOGBOOK:\nCLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00\n:END:\n"
                      body-local-syntax)
               (,task ,(concat "* Child\n:PROPERTIES:\n:ID: " (techo-bc-id "ab") "\n:TECHO_KIND: task\n:END:\n")
                      nested-managed)
               (,task "#+title: Other\n" body-has-title)
               (,task "#+begin_src org\n:LOGBOOK:\nCLOCK: x\n:END:\n#+end_src\n" :same)
               (,task "#+begin_quote\nCLOCK: [2026-12-01 Tue]\n#+end_quote\n" body-local-syntax)
               (,task "#+begin_src\n* x\n#+end_src\n" :same)
               (,task ":END:\n" :same)
               (,task "*bold* text\n" :same)
               (,task "* :work:\n" :same)
               (,task "" :same)
               (,task "\n\nText.\n\n" :same)
               (,task "a\r\nb\r\n" :same)
               (,task "no final newline" :same)
               (,task "nul \0 inside\n" unrepresentable)
               (,task ,(concat (make-string 14 ?*) " deep\n") heading-too-deep)
               (,task ":TECHO_CONTACT:\n{}\n:END:\n" :same)
               (,contact ":TECHO_CONTACT:\n{}\n:END:\n" unrepresentable)
               (,note "#+title: Second\n" body-has-title)
               (,note ":PROPERTIES:\n:ID: x\n:END:\n" :same)
               (,note "- Note taken on [2026-12-01 Tue 10:00] \\\\\n  hi\n" :same)
               (,note "* H\n:LOGBOOK:\n:END:\n" body-local-syntax)
               (,note "* H\n- Note taken on [2026-12-01 Tue 10:00]\n" body-local-syntax)))
      (should (equal (list (cadr case)
                           (techo-bc-round-trip (car case)
                                                (techo-bc-change (techo-bc-value (car case)) :body (cadr case))))
                     (list (cadr case) (nth 2 case)))))))

;;; Titles and normalisation

(ert-deftest techo-body-unchanged-lines-are-kept ()
  "A write changes only what changed: odd spellings and indentation stay."
  (let ((spaced (techo-bc-note-with "Prose.\n" ":TECHO_TAGS: [ \"a\", \"b\" ]\n" "#+TITLE:  Spaced  \n"))
        (indented (concat "* TODO  Two  spaces\t:x:\n   DEADLINE: <2026-12-01 Tue>   \n  :PROPERTIES:\n  :ID: "
                          (techo-bc-id "1") "\n  :TECHO_KIND: task\n  :TECHO_TAGS: []\n  :END:\nBody.\n")))
    (dolist (text (list spaced indented))
      (should (equal (techo-bc-inject text (techo-bc-value text)) text)))
    (should (equal (techo-bc-inject spaced (techo-bc-change (techo-bc-value spaced) :title "New"))
                   (string-replace "#+TITLE:  Spaced  " "#+TITLE: New" spaced)))
    (should (equal (techo-bc-inject indented (techo-bc-change (techo-bc-value indented) :parent (techo-bc-id "9")))
                   (string-replace "  :END:\n" (concat "  :TECHO_PARENT: [[id:" (techo-bc-id "9") "]]\n  :END:\n")
                                   indented)))))

(ert-deftest techo-body-titles-org-cannot-hold-are-refused ()
  "A title Org would read back otherwise is refused; native tags after it change that."
  (let ((task (techo-bc-value techo-bc-task)) (contact (techo-bc-value techo-bc-contact))
        (note (techo-bc-value techo-bc-project)) (enrolled (techo-bc-value techo-bc-enrolled)))
    (should (equal (list (techo-bc-inject-rule techo-bc-task (techo-bc-change task :title "a\nb"))
                         (techo-bc-rule (techo-body-inject techo-bc-enrolled
                                                           (techo-bc-change enrolled :title "Meeting :work:")))
                         (techo-bc-rule (techo-body-inject techo-bc-task (techo-bc-change task :title "Meeting :work:")))
                         (techo-bc-rule (techo-body-inject techo-bc-contact (techo-bc-change contact :title "TODO call")))
                         (techo-bc-rule (techo-body-inject techo-bc-task (techo-bc-change task :title "TODO call")))
                         (techo-bc-inject-rule techo-bc-project (techo-bc-change note :title "a\nb"))
                         (techo-bc-rule (techo-body-inject techo-bc-project (techo-bc-change note :title "Plan :work:"))))
                   '(unrepresentable unrepresentable none unrepresentable none unrepresentable none)))
    (let ((untitled (concat "* TODO :work:\n" (substring (techo-bc-task-at 1 "") 12))))
      (should (equal (car (techo-body--lines (techo-bc-inject untitled (techo-bc-change (techo-bc-value untitled)
                                                                                         :title "Named"))))
                     "* TODO Named :work:\n")))
    (should (equal (techo-bc-inject (techo-bc-note-with "Prose.\n" nil "")
                                    (techo-bc-change (techo-bc-value (techo-bc-note-with "Prose.\n" nil "")) :title "Added"))
                   (techo-bc-note-with "Prose.\n" nil "#+title: Added\n")))))

(ert-deftest techo-body-titles-and-bodies-are-normalised ()
  "A title loses its edge blanks; a body gains a final newline."
  (let ((task (techo-bc-value techo-bc-task)) (project (techo-bc-value techo-bc-project)))
    (should (equal (techo-body-normal (list :title " \tx y \t" :body "a"))
                   (list :title "x y" :body "a\n")))
    (should (equal (techo-bc-round-trip techo-bc-task (techo-bc-change task :title "  Padded  " :body "x"))
                   :same))
    (should (equal (techo-bc-round-trip techo-bc-project (techo-bc-change project :title "  Padded  "))
                   :same))
    (should (equal (plist-get (techo-bc-value (string-remove-suffix "\n" techo-bc-project)) :body)
                   "A brief description.\n"))
    (should (equal (plist-get (techo-bc-value (techo-bc-note-with "" nil "#+TITLE:   Spaced out  \n")) :title)
                   "Spaced out"))))

;;; Tags (T2, T6)

(ert-deftest techo-body-missing-tags-are-kept-and-restored ()
  "T2: a deleted TECHO_TAGS line keeps the agreed tags, and the next write restores it."
  (let* ((without (techo-bc-note-with "Prose.\n" ""))
         (value (techo-bc-value without)))
    (should (equal (plist-get value :tags) :keep))
    (should (equal (techo-body-steps (techo-bc-change value :tags ["a"]) value) nil))
    (should (equal (techo-bc-inject without (techo-bc-change value :tags ["a" "b"]))
                   (techo-bc-note-with "Prose.\n" ":TECHO_TAGS: [\"a\",\"b\"]\n")))
    (should (equal (techo-bc-inject without value) without))))

(ert-deftest techo-body-empty-tags-value-clears ()
  "T2: the line `org-entry-put' leaves for an empty value means no tags."
  (let ((cleared (with-temp-buffer
                   (org-mode)
                   (insert (techo-bc-note-with "Prose.\n" ":TECHO_TAGS: [\"a\"]\n"))
                   (goto-char (point-min))
                   (org-entry-put nil "TECHO_TAGS" "")
                   (buffer-string))))
    (should (string-search ":TECHO_TAGS:\n" cleared))
    (should (equal (plist-get (techo-bc-value cleared) :tags) []))
    (should (equal (techo-body-steps (techo-bc-change (techo-bc-value cleared) :tags ["a"])
                                     (techo-bc-value cleared))
                   '((replace))))))

(ert-deftest techo-body-malformed-tags-are-refused ()
  (should (equal (mapcar (lambda (value)
                           (techo-bc-rule (techo-body-project
                                           (techo-bc-note-with "" (concat ":TECHO_TAGS: " value "\n")))))
                         '("work home" "[\"a\"] :keep:" "[1]" "[\"a\",\"b\"]"))
                 '(tags-invalid tags-invalid tags-invalid none)))
  (should (equal (techo-bc-rule (techo-body-project
                                 (techo-bc-note-with "" ":TECHO_TAGS: [\"a\"]\n:techo_tags: [\"b\"]\n")))
                 'property-invalid))
  (should (equal (techo-bc-rule (techo-body-project (techo-bc-note-with "" ":TECHO_TAGS+: [\"a\"]\n")))
                 'property-invalid))
  ;; A property key is read in any case, as Org and the tag prototype read it.
  (should (equal (plist-get (techo-bc-value (techo-bc-note-with "" ":techo_tags: [\"a\"]\n")) :tags) ["a"]))
  (should (equal (techo-bc-rule (techo-body-project
                                 (techo-bc-note-with "" ":techo_tags: [\"a\"]\n:TECHO_TAGS: [\"b\"]\n")))
                 'property-invalid)))

(ert-deftest techo-body-native-tags-are-local ()
  "T6: what `C-c C-q' sets is local text; it changes no node value."
  (let ((tagged (with-temp-buffer
                  (org-mode)
                  (insert techo-bc-enrolled)
                  (goto-char (point-min))
                  (org-set-tags '("home"))
                  (buffer-string))))
    (should-not (equal tagged techo-bc-enrolled))
    (should (equal (techo-bc-value tagged) (techo-bc-value techo-bc-enrolled)))
    (should (equal (plist-get (plist-get (techo-body-project tagged) :residue) :native-tags) ":home:"))
    (should (equal (techo-body-steps (techo-bc-value techo-bc-enrolled) (techo-bc-value tagged)) nil))
    (should (string-search ":home:" (techo-bc-inject tagged (techo-bc-change (techo-bc-value tagged)
                                                                            :title "Renamed"))))))

;;; Identity (decision 1)

(ert-deftest techo-body-ids ()
  (should (equal (list (plist-get (techo-bc-value techo-bc-enrolled) :id)
                       (plist-get (techo-bc-value techo-bc-enrolled) :org-id))
                 (list (techo-bc-id "8") "1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11")))
  (should (equal (mapcar (lambda (drawer) (techo-bc-rule (techo-body-project
                                                          (concat ":PROPERTIES:\n" drawer ":TECHO_KIND: note\n:END:\n"))))
                         (list ":ID: 1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11\n"
                               (concat ":ID: 1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11\n:TECHO_ID: "
                                       "1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c12\n")
                               (concat ":ID: " (upcase (techo-bc-id "1")) "\n")
                               "" (concat ":ID: " (techo-bc-id "1") "\n")))
                 '(id-not-v7 id-not-v7 id-not-v7 no-id none)))
  (should (equal (mapcar #'techo-body-v7-p
                         (list (techo-bc-id "1") "019ae000-0000-4000-8000-000000000001"
                               "019ae000-0000-7000-c000-000000000001" "019ae000-0000-7000-8000-00000000001"))
                 '(t nil nil nil))))

(ert-deftest techo-body-enrolled-ids-are-kept ()
  "An enrolled heading keeps its own ID and gains TECHO_ID; neither is rewritten."
  (let ((value (techo-bc-value techo-bc-enrolled)))
    (should (equal (techo-bc-round-trip techo-bc-enrolled (techo-bc-change value :title "New")) :same))
    (let ((fresh (techo-bc-inject nil (techo-bc-change value :title "New"))))
      (should (stringp fresh))
      (should (string-search ":ID: 1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11\n:TECHO_ID: " fresh)))
    (should (equal (mapcar (lambda (change)
                             (techo-bc-rule (techo-body-inject techo-bc-enrolled
                                                               (apply #'techo-bc-change value change))))
                           (list (list :id (techo-bc-id "9")) (list :org-id (techo-bc-id "8"))
                                 (list :kind "contact") nil))
                   '(identity-mismatch identity-mismatch identity-mismatch none)))))

;;; Task status (decision 5)

(ert-deftest techo-body-keywords-map-to-status ()
  (let ((config '(:todo ("TODO" "NEXT" "WAITING") :done ("DONE" "CANCELLED" "DROPPED")
                  :wontdo ("CANCELLED" "DROPPED"))))
    (should (equal (mapcar (lambda (keyword)
                             (alist-get 'status (plist-get (techo-bc-value
                                                            (concat "* " keyword (substring (techo-bc-task-at 1 "") 6))
                                                            config)
                                                           :props)))
                           '("TODO" "NEXT" "WAITING" "DONE" "CANCELLED" "DROPPED" "OTHER"))
                   '("TODO" "TODO" "TODO" "DONE" "WONTDO" "WONTDO" "TODO")))
    (should (equal (plist-get (techo-bc-value (concat "* OTHER" (substring (techo-bc-task-at 1 "") 6)) config)
                              :title)
                   "OTHER Task"))))

(ert-deftest techo-body-status-keeps-a-keyword-that-shows-it ()
  (let* ((config '(:todo ("TODO" "NEXT") :done ("DONE" "CANCELLED") :wontdo ("CANCELLED")))
         (next (concat "* NEXT" (substring (techo-bc-task-at 1 "") 6)))
         (value (techo-bc-value next config)))
    (should (equal (mapcar (lambda (status)
                             (car (techo-body--lines
                                   (techo-bc-inject next (techo-bc-change value :props `((status . ,status)))
                                                    config))))
                           '("TODO" "DONE" "WONTDO"))
                   '("* NEXT Task\n" "* DONE Task\n" "* CANCELLED Task\n")))
    (should (equal (car (techo-body--lines
                         (techo-bc-inject (concat "* CANCELLED" (substring next 6))
                                          (techo-bc-change value :props '((status . "TODO"))) config)))
                   "* TODO Task\n"))
    (should (equal (mapcar (lambda (status)
                             (techo-bc-rule (techo-body-inject next (techo-bc-change value :props `((status . ,status)))
                                                               '(:todo ("NEXT") :done ("DONE") :wontdo ("CANCELLED")))))
                           '("WONTDO" "DONE"))
                   '(no-wontdo-keyword none)))
    (should (equal (techo-bc-rule (techo-body-inject next (techo-bc-change value :props '((status . "DONE")))
                                                     '(:todo ("NEXT") :done ("CANCELLED") :wontdo ("CANCELLED"))))
                   'no-done-keyword))))

;;; Planning lines and Whens

(ert-deftest techo-body-planning-line-to-props ()
  (should (equal (mapcar (lambda (planning)
                           (cdr (plist-get (techo-bc-value (concat "* TODO T\n" planning
                                                                   (substring (techo-bc-task-at 1 "") 12)))
                                           :props)))
                         '("DEADLINE: <2026-12-01 Tue>\n"
                           "DEADLINE: <2026-12-01 Tue 9:05>\n"
                           "SCHEDULED: <2026-12-01 Tue 15:00-16:30 .+1d -2d> DEADLINE: <2026-12-03 Thu ++1w>\n"
                           "CLOSED: [2026-12-01 Tue 10:00]\n"
                           "   DEADLINE: <2026-12-01 Xyz>   \n"))
                 '(((deadline . "2026-12-01"))
                   ((deadline . "2026-12-01T09:05"))
                   ((deadline . "2026-12-03") (scheduled . "2026-12-01T15:00"))
                   nil
                   ((deadline . "2026-12-01"))))))

(ert-deftest techo-body-planning-unreadable ()
  (should (equal (mapcar (lambda (planning)
                           (techo-bc-rule (techo-body-project (concat "* TODO T\n" planning
                                                                      (substring (techo-bc-task-at 1 "") 12)))))
                         '("DEADLINE: [2026-12-01 Tue]\n" "DEADLINE: <2026-02-30 Mon>\n"
                           "DEADLINE: <2026-12-01 Tue 24:00>\n" "DEADLINE: <2026-12-01 Tue> junk\n"
                           "DEADLINE: <2026-12-01 Tue> DEADLINE: <2026-12-02 Wed>\n"
                           "DEADLINE: <2026-12-01 Tue>--<2026-12-02 Wed>\n"))
                 (make-list 6 'planning-unreadable)))
  (should (equal (techo-bc-rule (techo-body-project (concat "* C\nSCHEDULED: <2026-12-01 Tue>\n:PROPERTIES:\n:ID: "
                                                            (techo-bc-id "1") "\n:TECHO_KIND: contact\n:END:\n")))
                 'planning-not-task)))

(ert-deftest techo-body-planning-line-written-in-place ()
  (let* ((text (concat "* TODO T\nDEADLINE: <2026-12-04 Fri 10:00-11:00 +1w -1d> CLOSED: [2026-12-01 Tue 10:00]\n"
                       (substring (techo-bc-task-at 1 "") 12)))
         (value (techo-bc-value text))
         (planning (lambda (props)
                     (let ((written (techo-bc-inject text (techo-bc-change value :props props))))
                       (if (stringp written) (cadr (techo-body--lines written)) written)))))
    (should (equal (mapcar planning '(((status . "TODO") (deadline . "2026-12-05T08:30"))
                                      ((status . "TODO") (deadline . "2026-12-05"))
                                      ((status . "TODO"))
                                      ((status . "TODO") (deadline . "2026-12-04T10:00") (scheduled . "2026-12-01"))))
                   '("DEADLINE: <2026-12-05 Sat 08:30-11:00 +1w -1d> CLOSED: [2026-12-01 Tue 10:00]\n"
                     "DEADLINE: <2026-12-05 Sat +1w -1d> CLOSED: [2026-12-01 Tue 10:00]\n"
                     "CLOSED: [2026-12-01 Tue 10:00]\n"
                     "DEADLINE: <2026-12-04 Fri 10:00-11:00 +1w -1d> CLOSED: [2026-12-01 Tue 10:00] SCHEDULED: <2026-12-01 Tue>\n")))
    (let ((plain (techo-bc-task-at 1 "Body.\n")))
      (should (equal (techo-bc-inject plain (techo-bc-change (techo-bc-value plain)
                                                             :props '((status . "TODO") (scheduled . "2026-12-01"))))
                     (concat "* TODO Task\nSCHEDULED: <2026-12-01 Tue>\n" (substring plain 12))))
      (should (equal (techo-bc-inject (concat "* TODO Task\nSCHEDULED: <2026-12-01 Tue>\n" (substring plain 12))
                                      (techo-bc-value plain))
                     plain)))))

(ert-deftest techo-body-moments-are-kept-whole ()
  "A moment shows as a local time, and is kept exactly beside it."
  (let* ((plain (techo-bc-task-at 1 ""))
         (value (techo-bc-change (techo-bc-value plain)
                                 :props '((status . "TODO") (deadline . "2026-12-01T23:30:15Z"))))
         (text (techo-bc-inject plain value '(:zone 3600))))
    (should (equal text (concat "* TODO Task\nDEADLINE: <2026-12-02 Wed 00:30>\n"
                                (string-replace ":END:\n" ":TECHO_DEADLINE: 2026-12-01T23:30:15Z +0100\n:END:\n"
                                                (substring plain 12)))))
    ;; Read anywhere, in any zone, it is the moment.
    (should (equal (alist-get 'deadline (plist-get (techo-bc-value text '(:zone -18000)) :props))
                   "2026-12-01T23:30:15Z"))
    (should (equal (techo-bc-inject text value '(:zone -18000)) text))
    ;; The user moves the time: now it is a local time, and the property goes.
    (let ((moved (string-replace "00:30>" "09:00>" text)))
      (should (equal (alist-get 'deadline (plist-get (techo-bc-value moved) :props)) "2026-12-02T09:00"))
      (should-not (string-search "TECHO_DEADLINE" (techo-bc-inject moved (techo-bc-value moved)))))
    (should (equal (techo-bc-rule (techo-body-project (string-replace "+0100" "+01" text))) 'when-invalid))))

(ert-deftest techo-body-when-forms ()
  (should (equal (mapcar #'techo-body-when-form
                         '("2026-12-01" "2026-12-01T15:00" "2026-12-01T20:00:00Z" "2026-02-29" "2028-02-29"
                           "2026-12-01T24:00" "2026-12-01T20:00:00" "2026-12-01T20:00Z" "2026-1-01" "2026-12-01T20:00:60Z"))
                 '(date local moment nil date nil nil nil nil nil))))

(ert-deftest techo-body-note-at ()
  (should (equal (mapcar (lambda (at)
                           (let ((result (techo-body-project (techo-bc-note-with "" (concat ":TECHO_TAGS: []\n" at)))))
                             (or (plist-get (plist-get result :value) :props) (plist-get result :refused))))
                         '("" ":TECHO_AT: 2026-12-01\n" ":TECHO_AT:\n" ":TECHO_AT: <2026-12-01 Tue>\n"))
                 '(nil ((at . "2026-12-01")) nil when-invalid))))

;;; Content types (decision 7)

(ert-deftest techo-body-markdown-is-a-read-only-source-block ()
  (let ((value (techo-bc-value techo-bc-markdown)))
    (should (equal (list (plist-get value :content-type) (plist-get value :body))
                   '("text/markdown" "* apples\n- pears\n#+end_src\n")))
    ;; Its title, tags and parent change as any node's; its body never goes out.
    (should (equal (techo-body-steps value (techo-bc-change value :title "Groceries" :tags ["food"]
                                                            :parent (techo-bc-id "9")))
                   (list '(replace) (list 'move (techo-bc-id "9")))))
    (should (equal (techo-body-steps value (techo-bc-change value :body "* apples\n"))
                   '((refused read-only-body))))
    ;; Another client makes it Org: it becomes an ordinary body.
    (let ((org (techo-bc-change value :content-type "text/org" :body "* apples\n")))
      (should (equal (techo-bc-round-trip techo-bc-markdown org) :same))
      (should (string-search ":TECHO_CONTENT_TYPE: text/org\n" (techo-bc-inject techo-bc-markdown org))))
    (should (equal (techo-body-links (techo-bc-change value :body (concat "[[id:" (techo-bc-id "1") "]]\n")))
                   nil))
    (should (equal (techo-bc-inject nil (list :id (techo-bc-id "7") :kind "note" :title "Shopping"
                                              :body "* apples\n- pears\n#+end_src" :content-type "text/markdown"
                                              :parent nil :tags [] :mentions [] :related [] :blocks [] :props nil))
                   techo-bc-markdown))))

(ert-deftest techo-body-markdown-task-keeps-its-commands ()
  (let* ((text (concat "* TODO Call\nDEADLINE: <2026-12-04 Fri>\n:PROPERTIES:\n:ID: " (techo-bc-id "a1")
                       "\n:TECHO_KIND: task\n:TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: text/plain\n:END:\n"
                       ":LOGBOOK:\nCLOCK: [2026-12-01 Tue 10:00]\n:END:\n#+begin_src text\nplain text\n#+end_src\n"))
         (value (techo-bc-value text)))
    (should (equal (techo-body-steps value (techo-bc-change value :props '((status . "DONE"))))
                   '((replace) (done))))
    (should (equal (techo-bc-round-trip text (techo-bc-change value :props '((status . "DONE"))
                                                              :body "remote edit\n"))
                   :same))
    (should (string-prefix-p "* DONE Call\n:PROPERTIES:"
                             (techo-bc-inject text (techo-bc-change value :props '((status . "DONE"))))))))

(ert-deftest techo-body-foreign-body-malformed ()
  (should (equal (mapcar (lambda (body)
                           (techo-bc-rule (techo-body-project
                                           (techo-bc-note-with body ":TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: text/plain\n"))))
                         '("#+begin_src text\nx\n#+end_src\n" "Prose.\n#+begin_src text\nx\n#+end_src\n"
                           "#+begin_src text\nx\n#+end_src\nAfter.\n" "#+begin_example\nx\n#+end_example\n"
                           "#+begin_src text\nx\n" ""))
                 '(none foreign-body-malformed foreign-body-malformed foreign-body-malformed
                        foreign-body-malformed foreign-body-malformed))))

(ert-deftest techo-body-content-type-invalid ()
  (should (equal (mapcar (lambda (type)
                           (techo-bc-rule (techo-body-project
                                           (techo-bc-note-with "#+begin_src text\n#+end_src\n"
                                                               (concat ":TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: " type "\n")))))
                         (list "text/org" "markdown" "text/x\tmd" (concat "text/" (make-string 251 ?x))
                               (concat "text/" (make-string 250 ?x))))
                 '(none content-type-invalid content-type-invalid content-type-invalid none))))

(ert-deftest techo-body-org-is-read-by-the-guide-rule ()
  "A type is Org when its part before any `;' is text/org, in any case.
The guide at 99b1b40 (\"A link written in a body\").  An Org variant is
Org prose, never a block, kept as written and never refused as a new
node's; a type with a parameter that is not Org is a block, its
language by the part before the `;'."
  (should (equal (mapcar #'techo-body-org-type-p
                         '("text/org" "Text/Org" "text/org; charset=utf-8" " text/org " "TEXT/ORG;x"
                           "text/orgx" "text/markdown; x=y" "application/org" :keep nil))
                 '(t t t t t nil nil nil nil nil)))
  (let* ((variant (techo-bc-value (string-replace "text/markdown" "Text/Org; charset=utf-8" techo-bc-markdown)))
         (fresh (techo-bc-value (string-replace "text/org" "text/org; charset=utf-8" techo-bc-project))))
    (should (equal (list (plist-get variant :content-type) (string-prefix-p "#+begin_src" (plist-get variant :body)))
                   '("Text/Org; charset=utf-8" t)))
    (should (equal (techo-body-steps variant (techo-bc-change variant :body "* apples\n")) '((replace))))
    (should (equal (caar (techo-body-steps nil fresh)) 'create))
    (should (string-search "\n#+begin_src markdown\n,* plums\n#+end_src\n"
                           (techo-bc-inject techo-bc-project
                                            (techo-bc-change (techo-bc-value techo-bc-project)
                                                             :content-type "Text/Markdown; x=y"
                                                             :body "* plums\n"))))))

;;; Contacts

(ert-deftest techo-body-contact-block ()
  (let* ((value (techo-bc-value techo-bc-contact))
         (without (replace-regexp-in-string ":TECHO_CONTACT:\n.*\n:END:\n" "" techo-bc-contact t t)))
    (should (equal (plist-get (techo-bc-value without) :props) :keep))
    ;; Only a drawer before the prose is the block; one after it is prose.
    (let ((late (techo-bc-value (concat without ":TECHO_CONTACT:\n{}\n:END:\n"))))
      (should (equal (list (plist-get late :props) (plist-get late :body))
                     '(:keep "Met at the fair.\n:TECHO_CONTACT:\n{}\n:END:\n"))))
    (should (equal (techo-bc-inject without value) techo-bc-contact))
    (should (equal (techo-bc-value (string-replace "},\"emails\"" "},\n  \"emails\"" techo-bc-contact)) value))
    (should (equal (mapcar (lambda (json)
                             (techo-bc-rule (techo-body-project
                                             (replace-regexp-in-string ":TECHO_CONTACT:\n.*\n:END:\n"
                                                                       (concat ":TECHO_CONTACT:\n" json ":END:\n")
                                                                       techo-bc-contact t t))))
                           '("[]\n" "null\n" "{\n" "{}\n" ""))
                   '(contact-invalid contact-invalid contact-invalid none contact-invalid)))
    (should (equal (techo-bc-round-trip techo-bc-contact (techo-bc-change value :props nil)) :same))
    (let ((noted (concat "* Ada\n:PROPERTIES:\n:ID: " (techo-bc-id "ac") "\n:TECHO_KIND: contact\n:TECHO_TAGS: []\n"
                         ":END:\n:LOGBOOK:\n- Note taken on [2026-12-01 Tue] \\\\\n  met\n:END:\nProse.\n")))
      (should (equal (techo-bc-inject noted (techo-bc-change (techo-bc-value noted) :props '((kind . "org"))))
                     (string-replace ":END:\nProse." ":END:\n:TECHO_CONTACT:\n{\"kind\":\"org\"}\n:END:\nProse." noted))))))

(ert-deftest techo-body-contact-problems ()
  (let ((base '((emails (e1 (address . "a@example.com"))) (x-future . t))))
    (should (equal (techo-body-contact-problems base base) nil))
    (should (equal (techo-body-contact-problems
                    '((emails (e1 (address . "a@example.com")) (e2 (label . "work")))
                      (phones (p1 (number . "+1") (pref . 0)))
                      (name (components . []))
                      (titles (bad\ id (name . "Boss")))
                      (addresses (a1 (full . "1 Road\nTown")))
                      (links (l1 (uri . "https://x\n"))) (nickname . "Mo") (x-future . t))
                    base)
                   '((emails missing) (phones pref) (name empty) (titles entry-id) (links control)
                     (nickname unknown-member))))))

;;; Structure refused

(ert-deftest techo-body-nested-managed-heading-is-refused ()
  (should (equal (mapcar (lambda (text) (techo-bc-rule (techo-body-project text)))
                         (list (techo-bc-task-at 1 (concat "** Child\n:PROPERTIES:\n:ID: " (techo-bc-id "2")
                                                           "\n:TECHO_KIND: task\n:END:\n"))
                               (techo-bc-note-with (concat "* Child\nDEADLINE: <2026-12-01 Tue>\n:PROPERTIES:\n"
                                                           ":techo_kind: task\n:END:\n"))
                               (techo-bc-task-at 1 "** Child\n:PROPERTIES:\n:CUSTOM_ID: c\n:END:\n")))
                 '(nested-managed nested-managed none))))

(ert-deftest techo-body-broken-drawers-are-refused ()
  (should (equal (mapcar (lambda (text) (techo-bc-rule (techo-body-project text)))
                         (list (concat ":PROPERTIES:\n:ID: " (techo-bc-id "1") "\n:TECHO_KIND: note\n#+title: x\n")
                               (concat "* TODO T\n:PROPERTIES:\n:ID: " (techo-bc-id "1") "\n:TECHO_KIND: task\n* Next\n")
                               (concat ":PROPERTIES:\n:ID: " (techo-bc-id "1") "\n:TECHO_KIND: note\nprose\n:END:\n")
                               (concat ":PROPERTIES:\n:ID: " (techo-bc-id "1") "\n:TECHO_TAGS:[\"a\"]\n:TECHO_KIND: note\n:END:\n")
                               (concat ":PROPERTIES:\n:ID: " (techo-bc-id "1") "\n:TECHO_KIND: note\n\n:END:\n")))
                 '(drawer-invalid drawer-invalid drawer-invalid drawer-invalid drawer-invalid)))
  ;; In the body, a drawer Org does not read is prose: no refusal.
  (should (equal (mapcar (lambda (body) (plist-get (techo-bc-value (techo-bc-task-at 1 body)) :body))
                         (list ":LOGBOOK:\nCLOCK: [2026-12-01 Tue]\n"
                               ":LOGBOOK:\nCLOCK: [2026-12-01 Tue]\n** Sub\n:END:\n"))
                 '(":LOGBOOK:\n" ":LOGBOOK:\n* Sub\n:END:\n")))
  (should (equal (plist-get (techo-bc-value (concat "* C\n:PROPERTIES:\n:ID: " (techo-bc-id "1")
                                                    "\n:TECHO_KIND: contact\n:END:\n:TECHO_CONTACT:\n{}\n"))
                            :props)
                 :keep)))

(ert-deftest techo-body-what-is-no-managed-node ()
  (should (equal (mapcar (lambda (text) (techo-bc-rule (techo-body-project text)))
                         (list (concat "#+title: N\n:PROPERTIES:\n:ID: " (techo-bc-id "1") "\n:TECHO_KIND: note\n:END:\n")
                               (concat ":PROPERTIES:\n:ID: " (techo-bc-id "1") "\n:END:\n")
                               "* TODO Plain\nNo drawer.\n"
                               (concat ":PROPERTIES:\n:ID: " (techo-bc-id "1") "\n:TECHO_KIND: task\n:END:\n")
                               (concat "* T\n:PROPERTIES:\n:ID: " (techo-bc-id "1") "\n:TECHO_KIND: note\n:END:\n")
                               (concat ":PROPERTIES:\n:ID: " (techo-bc-id "1") "\n:TECHO_KIND: memo\n:END:\n")
                               (concat "\n# comment\n:PROPERTIES:\n:ID: " (techo-bc-id "1") "\n:TECHO_KIND: note\n:END:\n")
                               (concat "# comment\n#\n:PROPERTIES:\n:ID: " (techo-bc-id "1") "\n:TECHO_KIND: note\n:END:\n")))
                 '(not-managed not-managed not-managed kind-misplaced kind-misplaced kind-unknown not-managed none)))
  ;; Where the contract sees no managed node, neither does Org.
  (dolist (text (list (concat "#+title: N\n:PROPERTIES:\n:ID: " (techo-bc-id "1") "\n:TECHO_KIND: note\n:END:\n")
                      (concat "\n:PROPERTIES:\n:ID: " (techo-bc-id "1") "\n:TECHO_KIND: note\n:END:\n")))
    (with-temp-buffer
      (org-mode)
      (insert text)
      (goto-char (point-min))
      (should-not (org-entry-get nil "TECHO_KIND")))))

(ert-deftest techo-body-title-keyword-once ()
  (should (equal (mapcar (lambda (text) (techo-bc-rule (techo-body-project text)))
                         (list (techo-bc-note-with "#+title: Again\n")
                               (techo-bc-note-with "Prose.\n#+TITLE: Later\n")
                               (techo-bc-task-at 1 "#+title: In a task\n")
                               (techo-bc-note-with "#+begin_src org\n#+title: quoted\n#+end_src\n")))
                 '(title-twice title-twice body-has-title none)))
  ;; A title after other front keywords stays where it is.
  (let* ((text (techo-bc-note-with "Prose.\n" nil "#+filetags: :a:\n#+title: Late\n"))
         (value (techo-bc-value text)))
    (should (equal (list (plist-get value :title) (plist-get value :body)) '("Late" "#+filetags: :a:\nProse.\n")))
    (should (equal (techo-bc-inject text value) text))
    (should (equal (techo-bc-inject text (techo-bc-change value :title "Later"))
                   (string-replace "#+title: Late" "#+title: Later" text)))
    (should (equal (techo-bc-inject text (techo-bc-change value :body "Other.\n"))
                   (techo-bc-note-with "Other.\n" nil "#+title: Late\n")))))

;;; Parent and links

(ert-deftest techo-body-parent-forms ()
  (should (equal (mapcar (lambda (parent)
                           (let ((result (techo-body-project (techo-bc-note-with "" (concat ":TECHO_TAGS: []\n" parent)))))
                             (if (plist-get result :refused) (plist-get result :refused)
                               (plist-get (plist-get result :value) :parent))))
                         (list "" (concat ":TECHO_PARENT: [[id:" (techo-bc-id "2") "][Winter]]\n")
                               (concat ":TECHO_PARENT: [[id:" (techo-bc-id "2") "]]\n")
                               (concat ":TECHO_PARENT: " (techo-bc-id "2") "\n")
                               ":TECHO_PARENT:\n" ":TECHO_PARENT: two words\n" ":TECHO_PARENT: [[file:x.org]]\n"))
                 (list nil (techo-bc-id "2") (techo-bc-id "2") (techo-bc-id "2") nil 'parent-invalid 'parent-invalid)))
  (let ((value (techo-bc-value techo-bc-note)))
    (should (string-search (concat ":TECHO_PARENT: [[id:" (techo-bc-id "9") "]]\n")
                           (techo-bc-inject techo-bc-note (techo-bc-change value :parent (techo-bc-id "9")))))
    (should-not (string-search ":TECHO_PARENT:" (techo-bc-inject techo-bc-note (techo-bc-change value :parent nil))))))

(ert-deftest techo-body-related-and-blocks ()
  (should (equal (mapcar (lambda (line)
                           (let ((result (techo-body-project (techo-bc-note-with "" (concat ":TECHO_TAGS: []\n" line)))))
                             (or (plist-get result :refused)
                                 (list (plist-get (plist-get result :value) :related)
                                       (plist-get (plist-get result :value) :blocks)))))
                         (list "" ":TECHO_RELATED:\n"
                               (concat ":TECHO_RELATED: [\"" (techo-bc-id "1") "\"]\n:TECHO_BLOCKS: [\"" (techo-bc-id "2") "\"]\n")
                               ":TECHO_BLOCKS: [\"1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11\"]\n"
                               ":TECHO_RELATED: nope\n"))
                 (list '([] []) '([] []) (list (vector (techo-bc-id "1")) (vector (techo-bc-id "2")))
                       'links-invalid 'links-invalid)))
  (let ((value (techo-bc-value techo-bc-note)))
    (should-not (string-search "TECHO_RELATED" (techo-bc-inject techo-bc-note (techo-bc-change value :related []))))
    (should (string-search (concat ":TECHO_BLOCKS: [\"" (techo-bc-id "5") "\"]\n")
                           (techo-bc-inject techo-bc-note (techo-bc-change value :blocks (vector (techo-bc-id "5"))))))))

(ert-deftest techo-body-mentions-property-is-checked ()
  "TECHO_MENTIONS is read and refused as TECHO_RELATED and TECHO_BLOCKS are."
  (should (equal (mapcar (lambda (line)
                           (let ((result (techo-body-project (techo-bc-note-with "" (concat ":TECHO_TAGS: []\n" line)))))
                             (or (plist-get result :refused) (plist-get (plist-get result :value) :mentions))))
                         (list "" ":TECHO_MENTIONS:\n" (concat ":TECHO_MENTIONS: [\"" (techo-bc-id "1") "\"]\n")
                               ":TECHO_MENTIONS: [\"1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11\"]\n"
                               ":TECHO_MENTIONS: nope\n"
                               (concat ":TECHO_MENTIONS: \"" (techo-bc-id "1") "\"\n")
                               ":TECHO_MENTIONS: []\n:techo_mentions: []\n"))
                 (list [] [] (vector (techo-bc-id "1")) 'links-invalid 'links-invalid 'links-invalid
                       'property-invalid)))
  ;; The contract owns it: no local text, and written only when the set is not empty.
  (let* ((text (techo-bc-note-with "" (concat ":TECHO_TAGS: []\n:TECHO_MENTIONS: [\"" (techo-bc-id "1") "\"]\n")))
         (value (techo-bc-value text)))
    (should (equal (plist-get (plist-get (techo-body-project text) :residue) :properties) nil))
    (should-not (string-search "TECHO_MENTIONS" (techo-bc-inject text (techo-bc-change value :mentions []))))))

(ert-deftest techo-body-link-property-ids-are-lower-case ()
  "A link property's member in upper case is refused: the client sends lower case."
  (should (equal (mapcar (lambda (key)
                           (techo-bc-rule (techo-body-project
                                           (techo-bc-task-at 1 "" (concat ":TECHO_" key ": [\"" (upcase (techo-bc-id "2"))
                                                                          "\"]\n")))))
                         '("MENTIONS" "RELATED" "BLOCKS"))
                 '(links-invalid links-invalid links-invalid))))

(ert-deftest techo-body-link-to-the-node-itself-is-refused ()
  "A node cannot link to itself (the guide: a 400), so its own ID in a link property is refused."
  (should (equal (mapcar (lambda (key)
                           (techo-bc-rule (techo-body-project
                                           (techo-bc-task-at 1 "" (concat ":TECHO_" key ": [\"" (techo-bc-id "2") "\",\""
                                                                          (techo-bc-id "c") "\"]\n")))))
                         '("MENTIONS" "RELATED" "BLOCKS"))
                 '(links-invalid links-invalid links-invalid)))
  ;; An enrolled node's own ID is its TECHO_ID; another node's ID is no self-link.
  (should (equal (mapcar (lambda (id)
                           (techo-bc-rule (techo-body-project
                                           (string-replace ":TECHO_TAGS: []\n"
                                                           (concat ":TECHO_TAGS: []\n:TECHO_BLOCKS: [\"" id "\"]\n")
                                                           techo-bc-enrolled))))
                         (list (techo-bc-id "8") (techo-bc-id "c")))
                 '(links-invalid none))))

(ert-deftest techo-body-inject-keeps-link-properties-it-is-not-given ()
  "A value without a link property, or with :keep, leaves its line byte for byte."
  (let* ((text (techo-bc-task-at 1 "Body.\n"
                                 (concat ":TECHO_MENTIONS: [ \"" (techo-bc-id "1") "\" ]\n"
                                         ":TECHO_RELATED: [\"" (techo-bc-id "2") "\"]\n"
                                         ":techo_blocks:   [\"" (techo-bc-id "3") "\"]\n")))
         (value (techo-bc-value text))
         (bare (cl-loop for (key field) on value by #'cddr
                        unless (memq key '(:mentions :related :blocks)) append (list key field)))
         (kept (techo-bc-change value :mentions :keep :related :keep :blocks :keep))
         (want (string-replace "Body." "Edited." text)))
    (should (equal (list (techo-bc-inject text (techo-bc-change bare :body "Edited.\n"))
                         (techo-bc-inject text (techo-bc-change kept :body "Edited.\n")))
                   (list want want)))))

(ert-deftest techo-body-links-come-from-the-body-only ()
  "A body's `id:' links, for backlinks, are the ones Org's parser finds."
  (let ((value (techo-bc-value
                (techo-bc-note-with (concat "See [[id:" (techo-bc-id "1") "][one]] and [[id:" (techo-bc-id "2")
                                            "]].\nAgain [[id:" (techo-bc-id "1") "]].\n# [[id:" (techo-bc-id "3")
                                            "]] in a comment\n#+begin_src org\n[[id:" (techo-bc-id "4")
                                            "]]\n#+end_src\n[[file:x.org]] and id:" (techo-bc-id "5") "\n"
                                            ":LOGBOOK:\n- Note taken on [2026-12-01 Tue] \\\\\n  [[id:"
                                            (techo-bc-id "6") "]]\n:END:\n")
                                    (concat ":TECHO_TAGS: []\n:TECHO_PARENT: [[id:" (techo-bc-id "7") "]]\n")))))
    (should (equal (techo-body-links value)
                   (list (techo-bc-id "1") (techo-bc-id "2") (techo-bc-id "5"))))))

;;; The queue steps a save asks for

(ert-deftest techo-body-steps-from-org-edits ()
  (let* ((task (techo-bc-value techo-bc-task))
         (edit (lambda (from to) (techo-bc-value (string-replace from to techo-bc-task)))))
    (should (equal (list (techo-body-steps task task)
                         (techo-body-steps task (funcall edit "Buy milk" "Buy oat milk"))
                         (techo-body-steps task (funcall edit "** DONE" "** TODO"))
                         (techo-body-steps task (funcall edit "** DONE" "** CANCELLED"))
                         (techo-body-steps (funcall edit "** DONE" "** TODO") task)
                         (techo-body-steps task (funcall edit "<2026-12-04 Fri +1w>" "<2026-12-05 Sat +1w>"))
                         (techo-body-steps task (funcall edit ":TECHO_TAGS: []" ":TECHO_TAGS: [\"x\"]"))
                         (techo-body-steps task (funcall edit (concat ":TECHO_BLOCKS: [\"" (techo-bc-id "5") "\"]")
                                                         (concat ":TECHO_BLOCKS: [\"" (techo-bc-id "6") "\"]")))
                         (techo-body-steps task (funcall edit ":TECHO_KIND: task\n"
                                                         (concat ":TECHO_KIND: task\n:TECHO_PARENT: " (techo-bc-id "9") "\n")))
                         (techo-body-steps task (funcall edit "Body prose." (concat "Body [[id:" (techo-bc-id "1") "]]."))))
                   (list nil '((replace)) '((reopen)) '((wontdo)) '((done)) '((replace))
                         '((replace))
                         (list (list 'link 'blocks (techo-bc-id "6")) (list 'unlink 'blocks (techo-bc-id "5")))
                         (list (list 'move (techo-bc-id "9")))
                         '((replace)))))
    (should (equal (techo-body-steps (funcall edit "Body prose." (concat "Body [[id:" (techo-bc-id "1") "]].")) task)
                   '((replace))))
    ;; Local-only and Org-only edits ask for nothing.
    (should (equal (mapcar (lambda (pair) (techo-body-steps task (funcall edit (car pair) (cdr pair))))
                           '(("[#A]" . "[#B]") (":errand:" . ":errand:home:") ("CLOSED: [2026-11-30 Mon 10:00]" . "")
                             ("+1w" . "+2w") (":CLIENT: Maya" . ":CLIENT: Ada") ("0:30\n" . "0:45\n")
                             ("outside the drawer" . "edited note")))
                   (make-list 7 nil)))
    (should (equal (techo-body-steps nil (techo-bc-value techo-bc-note))
                   (list '(create) (list 'link 'related (techo-bc-id "3")))))
    (should (equal (techo-body-steps (techo-bc-value (techo-bc-task-at 1 "")) (techo-bc-value (techo-bc-task-at 1 "")))
                   nil))))

(ert-deftest techo-body-mentions-property-makes-link-steps ()
  "A TECHO_MENTIONS member added or removed is one link or unlink, and no replace."
  (let* ((one (techo-bc-id "1")) (two (techo-bc-id "2"))
         (text (techo-bc-task-at 1 "Body.\n" (concat ":TECHO_MENTIONS: [\"" one "\"]\n")))
         (base (techo-bc-value text))
         (edit (lambda (from to) (techo-bc-value (string-replace from to text)))))
    (should (equal (plist-get base :mentions) (vector one)))
    (should (equal (list (techo-body-steps base (funcall edit (concat "[\"" one "\"]")
                                                         (concat "[\"" one "\",\"" two "\"]")))
                         (techo-body-steps base (funcall edit (concat "[\"" one "\"]") "[]"))
                         (techo-body-steps base (funcall edit (concat ":TECHO_MENTIONS: [\"" one "\"]\n") ""))
                         (techo-body-steps base (funcall edit (concat "[\"" one "\"]") (concat "[\"" two "\"]")))
                         (techo-body-steps base (funcall edit (concat "[\"" one "\"]") (concat "[ \"" one "\" ]")))
                         (techo-body-steps nil base))
                   (list (list (list 'link 'mentions two))
                         (list (list 'unlink 'mentions one))
                         (list (list 'unlink 'mentions one))
                         (list (list 'link 'mentions two) (list 'unlink 'mentions one))
                         nil
                         (list '(create) (list 'link 'mentions one)))))))

(ert-deftest techo-body-link-property-duplicates-give-one-step ()
  "A member listed twice is one link or unlink, in each of the three properties."
  (let ((x (techo-bc-id "1")) (none (techo-bc-value (techo-bc-task-at 1 ""))))
    (dolist (key '("MENTIONS" "RELATED" "BLOCKS"))
      (let* ((kind (intern (downcase key)))
             (one (techo-bc-value (techo-bc-task-at 1 "" (concat ":TECHO_" key ": [\"" x "\"]\n"))))
             (twice (techo-bc-value (techo-bc-task-at 1 "" (concat ":TECHO_" key ": [\"" x "\",\"" x "\"]\n")))))
        (should (equal (list key (techo-body-steps none twice) (techo-body-steps twice none)
                             (techo-body-steps nil twice) (techo-body-steps one twice) (techo-body-steps twice one))
                       (list key (list (list 'link kind x)) (list (list 'unlink kind x))
                             (list '(create) (list 'link kind x)) nil nil)))))))

(ert-deftest techo-body-id-links-in-a-body-make-no-step ()
  "A body's `id:' links make no link: a backlink only, read from the body."
  (let* ((link (concat "See [[id:" (techo-bc-id "1") "][one]].\n"))
         (plain (techo-bc-value (techo-bc-task-at 1 "Body.\n")))
         (linked (techo-bc-value (techo-bc-task-at 1 (concat "Body.\n" link))))
         (listed (techo-bc-value (techo-bc-task-at 1 (concat "Body.\n" link)
                                                   (concat ":TECHO_MENTIONS: [\"" (techo-bc-id "1") "\"]\n")))))
    (should (equal (techo-body-links linked) (list (techo-bc-id "1"))))
    (should (equal (list (techo-body-steps plain linked)
                         (techo-body-steps linked plain)
                         (techo-body-steps nil linked)
                         (techo-body-steps linked listed)
                         (techo-body-steps listed linked))
                   (list '((replace)) '((replace)) '((create))
                         (list (list 'link 'mentions (techo-bc-id "1")))
                         (list (list 'unlink 'mentions (techo-bc-id "1"))))))))

;;; Prose merge (decision 4)

(ert-deftest techo-body-merge-takes-separate-changes ()
  (should (equal (techo-bc-merge "a\nb\nc\nd\ne\n" "a\nB\nc\nd\ne\n" "a\nb\nc\nD\ne\n")
                 '(:merged "a\nB\nc\nD\ne\n" :hunks ((local 1 2) (remote 3 4)))))
  (should (equal (techo-bc-merge "a\nb\nc\n" "x\na\nb\nc\n" "a\nb\nc\ny\n")
                 '(:merged "x\na\nb\nc\ny\n" :hunks ((local 0 0) (remote 3 3)))))
  (should (equal (techo-bc-merge "a\nb\nc\nd\n" "a\nc\nd\n" "a\nb\nc\nD\n")
                 '(:merged "a\nc\nD\n" :hunks ((local 1 2) (remote 3 4))))))

(ert-deftest techo-body-merge-reviews-overlapping-changes ()
  "Changes overlap unless a line neither side changed lies between them."
  (should (equal (techo-bc-merge "a\nb\nc\nd\n" "a\nB\nc\nd\n" "a\nb\nC\nd\n") '(:conflict ((conflict 1 3)))))
  (should (equal (techo-bc-merge "a\nb\nc\n" "a\nB\nc\n" "a\nb2\nc\n") '(:conflict ((conflict 1 2)))))
  (should (equal (techo-bc-merge "a\nb\n" "a\nx\nb\n" "a\ny\nb\n") '(:conflict ((conflict 1 1)))))
  (should (equal (techo-bc-merge "a\nb\nc\n" "a\nc\n" "a\nB\nc\n") '(:conflict ((conflict 1 2))))))

(ert-deftest techo-body-merge-same-change-and-one-side ()
  (should (equal (techo-bc-merge "a\nb\nc\n" "a\nB\nc\n" "a\nB\nc\n") '(:merged "a\nB\nc\n" :hunks ((both 1 2)))))
  (should (equal (techo-bc-merge "a\nb\n" "a\nb\n" "a\nB\n") '(:merged "a\nB\n" :hunks ((remote 1 2)))))
  (should (equal (techo-bc-merge "a\nb\n" "a\nB\n" "a\nb\n") '(:merged "a\nB\n" :hunks ((local 1 2)))))
  (should (equal (techo-bc-merge "a\nb" "a\nb\n" "a\nb\n") '(:merged "a\nb\n" :hunks nil)))
  (should (equal (techo-bc-merge "" "x\n" "") '(:merged "x\n" :hunks ((local 0 0))))))

(ert-deftest techo-body-merge-runs-on-projected-bodies ()
  "D10: clock churn is local-only, so it never makes a prose conflict."
  (let* ((base techo-bc-task)
         (local (string-replace "CLOCK: [2026-11-29 Sun 09:00]--[2026-11-29 Sun 09:30] =>  0:30\n"
                                (concat "CLOCK: [2026-12-02 Wed 09:00]--[2026-12-02 Wed 10:00] =>  1:00\n"
                                        "CLOCK: [2026-11-29 Sun 09:00]--[2026-11-29 Sun 09:30] =>  0:30\n")
                                (string-replace "Body prose." "Body prose, locally." base)))
         (remote (techo-bc-change (techo-bc-value base) :body "Body prose.\n* Shop list\n- [ ] milk\n- [ ] bread\n"))
         (merged (techo-body-merge (plist-get (techo-bc-value base) :body)
                                   (plist-get (techo-bc-value local) :body)
                                   (plist-get remote :body)))
         (written (techo-bc-inject local (techo-bc-change (techo-bc-value local) :body (plist-get merged :merged)))))
    (should (equal merged '(:merged "Body prose, locally.\n* Shop list\n- [ ] milk\n- [ ] bread\n"
                                    :hunks ((local 0 1) (remote 3 3)))))
    (should (equal written (concat local "- [ ] bread\n")))))

;;; Bytes (L10)

(ert-deftest techo-body-bytes-are-utf-8-with-unix-lines ()
  (should (equal (mapcar (lambda (bytes) (let ((r (techo-body-decode bytes))) (or (plist-get r :text) (plist-get r :detail))))
                         (list "\xef\xbb\xbf:PROPERTIES:\n" (concat "#+title: T" (unibyte-string #xe2) "ches\n") ":PROPERTIES:\r\n:END:\r\n"
                               ":PROPERTIES:\n:END:\r\na\rb\n" (encode-coding-string "日本\n" 'utf-8) ""))
                 (list 'bom 'not-utf-8 'crlf ":PROPERTIES:\n:END:\r\na\rb\n" "日本\n" "")))
  (should (equal (techo-body-encode "日本") (encode-coding-string "日本\n" 'utf-8)))
  (dolist (text techo-bc-normal-fixtures)
    (should (equal (plist-get (techo-body-decode (techo-body-encode text)) :text) text))))

(ert-deftest techo-body-inject-output-is-normal ()
  "What inject writes ends in a newline and survives the byte rules."
  (dolist (case (list (list techo-bc-project (list :body "no newline"))
                      (list (string-remove-suffix "\n" techo-bc-project) nil)
                      (list techo-bc-task (list :body "x\r\ny"))))
    (let ((text (techo-bc-inject (car case) (apply #'techo-bc-change (techo-bc-value (car case)) (cadr case)))))
      (should (string-suffix-p "\n" text))
      (should (equal (plist-get (techo-body-decode (techo-body-encode text)) :text) text)))))

;;; Local pre-checks

(ert-deftest techo-body-prechecks ()
  (let ((value (techo-bc-value techo-bc-project)))
    (should (equal (techo-body-precheck value) nil))
    (should (equal (mapcar (lambda (change) (techo-body-precheck (apply #'techo-bc-change value change)))
                           (list (list :title "a\0b") (list :body "a\0b") (list :title (make-string 1001 ?x))
                                 (list :title (make-string 1000 ?x)) (list :body (make-string 1048577 ?x))
                                 (list :body (make-string 524288 ?é)) (list :body (make-string 524289 ?é))
                                 (list :id "1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11")))
                   '((nul) (nul) (title-too-long) nil (body-too-large) nil (body-too-large) (id-not-v7))))))

;;; Shared files

(ert-deftest techo-body-a-comment-head-of-two-lines-is-not-the-body ()
  ;; The head was counted after `nreverse', so as one line: with two
  ;; comment lines the drawer's :END: was read as body (M1d4's blind set).
  (let ((text (concat "# -*- mode: org -*-\n# shopping list\n:PROPERTIES:\n"
                      ":ID: 019ae000-0000-7000-8000-000000000002\n:TECHO_KIND: note\n:END:\nWords.\n")))
    (should (equal (plist-get (plist-get (techo-body-project text) :value) :body) "Words.\n"))))

(ert-deftest techo-body-file-nodes-agree-with-org ()
  (let ((file (concat "#+title: Tasks\n" (techo-bc-task-at 1 "A.\n** Unmanaged child\nx\n")
                      "* Inbox\n:PROPERTIES:\n:ID: 1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11\n:END:\n"
                      techo-bc-task "*** Child of B\n" techo-bc-enrolled)))
    (should (equal (mapcar (lambda (node) (list (plist-get node :id) (plist-get node :level)))
                           (techo-body-file-nodes file))
                   (list (list (techo-bc-id "c") 1) (list (techo-bc-id "4") 2) (list (techo-bc-id "8") 1))))
    (with-temp-buffer
      (org-mode)
      (insert file)
      (should (equal (mapcar (lambda (node) (list (plist-get node :start) (plist-get node :end)))
                             (techo-body-file-nodes file))
                     (delq nil (org-map-entries
                                (lambda ()
                                  (when (org-entry-get nil "TECHO_KIND")
                                    (list (1- (point)) (save-excursion (org-end-of-subtree t t) (1- (point)))))))))))))

;;; Agreement with Org's own parser

(defun techo-bc-org-reads (text config)
  "Return what Org itself reads in TEXT with CONFIG's keywords."
  (with-temp-buffer
    (let ((org-todo-keywords (list (append '(sequence) (plist-get config :todo) '("|")
                                           (plist-get config :done)))))
      (org-mode))
    (insert text)
    (goto-char (point-min))
    (let ((heading (org-at-heading-p)))
      (list :org-id (org-entry-get nil "ID")
            :title (if heading (org-get-heading t t t nil)
                     (or (cadr (assoc "TITLE" (org-collect-keywords '("TITLE")))) ""))
            :keyword (and heading (org-get-todo-state))
            :tags (and heading (org-get-tags nil t))
            :deadline (org-entry-get nil "DEADLINE") :scheduled (org-entry-get nil "SCHEDULED")
            :planning (org-element-map (org-element-parse-buffer) 'planning
                        (lambda (planning)
                          (list (org-element-property :raw-value (org-element-property :deadline planning))
                                (org-element-property :raw-value (org-element-property :scheduled planning))))
                        nil t)
            :local (sort (org-element-map (org-element-parse-buffer) '(clock drawer)
                           (lambda (e)
                             (when (or (eq (org-element-type e) 'clock)
                                       (equal (upcase (org-element-property :drawer-name e)) "LOGBOOK"))
                               (line-number-at-pos (org-element-property :begin e)))))
                         #'<)))))

(defun techo-bc-reads (text config)
  "Return what the prototype reads in TEXT with CONFIG, as Org's view is."
  (catch 'techo-body-refused (techo-bc-reads-parsed text config)))

(defun techo-bc-reads-parsed (text config)
  "Return what the prototype reads in TEXT with CONFIG; a refusal throws."
  (let* ((doc (techo-body--parse text config))
         (head (plist-get doc :heading))
         (value (techo-body--value doc config))
         (line (length (techo-body--lines
                        (concat (apply #'concat (plist-get doc :head))
                                (or (plist-get head :line) "")
                                (if (plist-get doc :planning) (techo-body--planning-render (plist-get doc :planning)) "")
                                (techo-body--drawer-render (plist-get doc :drawer))))))
         local)
    (dolist (element (plist-get doc :elements))
      (if (eq (car element) 'contact)
          (setq line (+ line (length (cdr element))))
        (setq line (1+ line))
        (when (and (eq (car element) 'local)
                   (let ((case-fold-search t)) (string-match-p "\\`[ \t]*\\(:LOGBOOK:\\|CLOCK:\\)" (cdr element))))
          (push line local))))
    (list :org-id (plist-get value :org-id) :title (plist-get value :title)
          :keyword (plist-get head :keyword)
          :tags (and head (plist-get head :tags) (split-string (plist-get head :tags) ":" t))
          :deadline (nth 3 (techo-body--planning-item (plist-get doc :planning) "DEADLINE"))
          :scheduled (nth 3 (techo-body--planning-item (plist-get doc :planning) "SCHEDULED"))
          :planning (and (plist-get doc :planning)
                         (list (nth 3 (techo-body--planning-item (plist-get doc :planning) "DEADLINE"))
                               (nth 3 (techo-body--planning-item (plist-get doc :planning) "SCHEDULED"))))
          :local (nreverse local))))

(ert-deftest techo-body-agrees-with-org ()
  "The prototype reads each fixture as Org 9.7 does: IDs, titles, keywords, tags, planning, LOGBOOK and CLOCK."
  (let ((config '(:todo ("TODO" "NEXT") :done ("DONE" "CANCELLED") :wontdo ("CANCELLED"))))
    (dolist (text (append techo-bc-normal-fixtures
                          (list (techo-bc-task-at 1 "Prose.\n#+begin_quote\nCLOCK: [2026-12-01 Tue]\n#+end_quote\n")
                                (techo-bc-task-at 1 "#+begin_src\n** x\n#+end_src\n")
                                (techo-bc-task-at 1 "#+BEGIN_EXAMPLE\n:LOGBOOK:\n:END:\n#+END_EXAMPLE\n")
                                (techo-bc-task-at 1 ":logbook:\nclock: [2026-12-01 Tue]\n:end:\n")
                                (techo-bc-task-at 1 "Prose.\nclock: [2026-12-01 Tue 10:00]\n")
                                (techo-bc-task-at 1 "Prose.\nCLOCK:[2026-12-01 Tue 10:00]\n")
                                (techo-bc-task-at 1 "Prose.\nCLOCK: x\nCLOCK:\t[2026-12-01]\n")
                                (techo-bc-task-at 1 "#+begin_src\n** x\n:LOGBOOK:\n:END:\n#+end_src\n")
                                (techo-bc-task-at 1 "Prose.\n  :LOGBOOK:\n  CLOCK: [2026-12-01 Tue]\n  :END:\n")
                                (techo-bc-task-at 1 (concat "** Sub\n:PROPERTIES:\n:CUSTOM_ID: sub\n:LOGBOOK:\n"
                                                            "CLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00\n"
                                                            ":END:\nSub text.\n"))
                                (techo-bc-task-at 1 "Prose.\nCLOCK: =>  1:00\n")
                                (techo-bc-task-at 1 "#+begin_export html\nCLOCK: [2026-12-01 Tue]\n#+end_export\n")
                                (techo-bc-task-at 1 "#+begin_comment\nCLOCK: [2026-12-01 Tue]\n#+end_comment\n")
                                (techo-bc-task-at 1 "#+begin_verse\nCLOCK: [2026-12-01 Tue]\n#+end_verse\n")
                                (techo-bc-task-at 1 ":NOTES:\n:LOGBOOK:\n:END:\nkept\n:END:\n")
                                (techo-bc-task-at 1 "\\begin{verbatim}\nCLOCK: [2026-12-01 Tue 10:00]\n\\end{verbatim}\n")
                                (concat "* TODO Task\t:work:\n" (substring (techo-bc-task-at 1 "") 12))
                                (concat "* TODO T\n:properties:\n:ID: " (techo-bc-id "1") "\n:TECHO_KIND: task\n:end:\n")
                                (concat "* NEXT [#B] COMMENT Title [1/2]   :a:b:\n" (substring (techo-bc-task-at 1 "") 12))
                                (concat "* TODO :work:\n" (substring (techo-bc-task-at 1 "") 12))
                                (concat "* TODOx y\n" (substring (techo-bc-task-at 1 "") 12))
                                (concat "* DONE\tTab\n" (substring (techo-bc-task-at 1 "") 12))
                                (techo-bc-note-with "" nil "#+TITLE:   Spaced  \n")
                                (techo-bc-note-with "" nil "#+filetags: :a:\n#+title: Late\n"))))
      (should (equal (list text (techo-bc-reads text config)) (list text (techo-bc-org-reads text config)))))))

;;; Anchors: local text keeps its heading (review round 2: f01, f06, f15)

(defconst techo-bc-logbook
  ":LOGBOOK:\nCLOCK: [2026-11-30 Mon 09:00]--[2026-11-30 Mon 10:00] =>  1:00\n:END:\n"
  "A LOGBOOK drawer with one clock line.")

(ert-deftest techo-body-local-text-never-changes-heading ()
  "Each run of local text keeps the image of its heading chain, or the write is refused."
  (let* ((twins (techo-bc-task-at 1 (concat "** Standup\n" techo-bc-logbook "Monday: did X.\n"
                                            "** Standup\nTuesday: did Y.\n")))
         (clocked (techo-bc-task-at 1 "** A\nx\nCLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00\ny\n"))
         (refusal (lambda (text body)
                    (techo-bc-inject-rule text (techo-bc-change (techo-bc-value text) :body body)))))
    (should (equal (list
                    ;; Twin headings: which one survived is ambiguous.
                    (funcall refusal twins "* Standup\nTuesday: did Y.\n")
                    ;; The heading above the clock is renamed; its anchor line is kept.
                    (funcall refusal clocked "* A, renamed\nx\ny\n")
                    ;; A heading comes in between: the clock would sit under it.
                    (funcall refusal clocked "* A\n** New\nx\ny\n")
                    ;; The heading above the clock goes; its anchor line stays.
                    (funcall refusal clocked "x\ny\n")
                    ;; No heading at all, and the anchor line goes.
                    (let ((plain (techo-bc-note-with "Prose.\nCLOCK: [2026-12-01 Tue 10:00]\nMore.\n")))
                      (funcall refusal plain "More.\n"))
                    ;; Lines added elsewhere: the clock stays under A.
                    (funcall refusal clocked "* A\nx\ny\nz\n"))
                   '(local-anchor-lost local-anchor-lost local-anchor-lost local-anchor-lost local-anchor-lost none)))
    (should (equal (techo-bc-inject clocked (techo-bc-change (techo-bc-value clocked) :body "* A\nw\nx\ny\nz\n"))
                   (techo-bc-task-at 1 (concat "** A\nw\nx\nCLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00\n"
                                               "y\nz\n"))))))

(ert-deftest techo-body-local-text-after-incoming-planning-and-drawer ()
  "A run at a heading's log position goes after the heading's new planning line and drawer."
  (let* ((old (techo-bc-task-at 1 (concat "** Sub\n" techo-bc-logbook "Sub text.\n")))
         (incoming (concat "* Sub\nSCHEDULED: <2026-12-03 Thu>\n:PROPERTIES:\n"
                           ":ID: 6f1c2a9e-3b4d-4e5f-8a7b-9c0d1e2f3a4b\n:END:\nSub text.\n"))
         (written (techo-bc-inject old (techo-bc-change (techo-bc-value old) :body incoming))))
    (should (equal written
                   (techo-bc-task-at 1 (concat "** Sub\nSCHEDULED: <2026-12-03 Thu>\n:PROPERTIES:\n"
                                               ":ID: 6f1c2a9e-3b4d-4e5f-8a7b-9c0d1e2f3a4b\n:END:\n"
                                               techo-bc-logbook "Sub text.\n"))))
    (with-temp-buffer
      (org-mode)
      (insert written)
      (goto-char (point-min))
      (re-search-forward "^\\*\\* Sub")
      (should (equal (list (org-entry-get nil "SCHEDULED") (org-entry-get nil "ID"))
                     '("<2026-12-03 Thu>" "6f1c2a9e-3b4d-4e5f-8a7b-9c0d1e2f3a4b"))))))

(ert-deftest techo-body-moved-section-is-refused ()
  "Two sections swapped: under the two alignments the clocked heading has two images."
  (let ((old (techo-bc-task-at 1 (concat "** Alpha\n" techo-bc-logbook "Alpha text.\n** Beta\nBeta text.\n"))))
    (should (equal (techo-bc-inject-rule old (techo-bc-change (techo-bc-value old)
                                                              :body "* Beta\nBeta text.\n* Alpha\nAlpha text.\n"))
                   'local-anchor-lost))))

(ert-deftest techo-body-lcs-tie-and-late-alignment ()
  "On a tie the matcher skips the old line; the late alignment mirrors it."
  (should (equal (techo-body--lcs ["a" "b"] ["b" "a"]) [nil 0]))
  (should (equal (techo-body--lcs-late ["a" "b"] ["b" "a"]) [1 nil]))
  (should (equal (techo-body--lcs ["x" "a" "x"] ["x"]) [0 nil nil]))
  (should (equal (techo-body--lcs-late ["x" "a" "x"] ["x"]) [nil nil 0])))

;;; Content type, props, identity, parent (review round 2: f04, f08, f09, f10, f11)

(ert-deftest techo-body-missing-content-type-keeps-the-agreed-one ()
  "f04: a deleted TECHO_CONTENT_TYPE is :keep, never a conversion, and is restored."
  (let* ((base (techo-bc-value techo-bc-markdown))
         (deleted (string-replace ":TECHO_CONTENT_TYPE: text/markdown\n" "" techo-bc-markdown))
         (local (techo-bc-value deleted)))
    (should (equal (plist-get local :content-type) :keep))
    (should (equal (techo-body-steps base local) nil))
    (should (equal (techo-body-steps base (techo-bc-change local :title "Groceries")) '((replace))))
    (should (equal (techo-body-steps base (techo-bc-value (string-replace "- pears" "- plums" deleted)))
                   '((refused read-only-body))))
    (should (equal (techo-bc-inject deleted base) techo-bc-markdown))
    ;; An edited type is never sent: the node would be converted.
    (should (equal (mapcar (lambda (type)
                             (techo-body-steps base (techo-bc-value (string-replace "text/markdown" type
                                                                                    techo-bc-markdown))))
                           '("text/org" "text/plain"))
                   '(((refused content-type-changed)) ((refused content-type-changed)))))
    ;; A new node is Org: with no property, and never with another.
    (should (equal (caar (techo-body-steps nil (techo-bc-value (string-replace ":TECHO_CONTENT_TYPE: text/org\n" ""
                                                                               techo-bc-project))))
                   'create))
    (should (equal (techo-body-steps nil base) '((refused content-type-changed))))))

(ert-deftest techo-body-props-are-owned-members-in-any-order ()
  "f08: props compare as the members the contract owns; others are the store's."
  (let* ((text (techo-bc-task-at 1 "Body.\n"))
         (value (techo-bc-value text))
         (in-order '((status . "TODO") (deadline . "2026-12-05") (scheduled . "2026-12-01")))
         (written (techo-bc-inject text (techo-bc-change value :props in-order))))
    (should (equal (mapcar (lambda (props) (techo-bc-inject text (techo-bc-change value :props props)))
                           (list '((scheduled . "2026-12-01") (deadline . "2026-12-05") (status . "TODO"))
                                 (append in-order '((effort . 30)))))
                   (list written written)))
    (should (equal (techo-body-normal (techo-bc-change value :props '((effort . 30) (status . "TODO"))))
                   (techo-bc-change value :props '((status . "TODO")))))
    (should (equal (mapcar (lambda (props) (techo-body-steps (techo-bc-change value :props props)
                                                             (techo-bc-value written)))
                           (list (reverse in-order) (append in-order '((effort . 30)))
                                 '((status . "TODO") (deadline . "2026-12-06"))))
                   '(nil nil ((replace)))))
    ;; A Contact's members compare in any order too, nested ones as well.
    (let ((contact (techo-bc-value techo-bc-contact)))
      (should (equal (techo-bc-inject techo-bc-contact
                                      (techo-bc-change contact :props (reverse (plist-get contact :props))))
                     techo-bc-contact))
      (should (equal (techo-body-steps contact (techo-bc-change contact :props (reverse (plist-get contact :props))))
                     nil)))))

(ert-deftest techo-body-new-task-shows-its-status ()
  "f09: a new TODO Task has the first not-done keyword; existing text keeps having none."
  (let ((value (list :id (techo-bc-id "e9") :kind "task" :title "Buy milk" :body "" :content-type "text/org"
                     :parent nil :tags [] :mentions [] :related [] :blocks [] :props '((status . "TODO")))))
    (should (equal (mapcar (lambda (status)
                             (car (techo-body--lines (techo-bc-inject nil (techo-bc-change value :props
                                                                                           `((status . ,status)))))))
                           '("TODO" "DONE" "WONTDO"))
                   '("* TODO Buy milk\n" "* DONE Buy milk\n" "* CANCELLED Buy milk\n")))
    (let ((bare (concat "* Task" (substring (techo-bc-task-at 1 "Body.\n") 11))))
      (should (equal (techo-bc-inject bare (techo-bc-change (techo-bc-value bare) :body "Edited.\n"))
                     (concat "* Task" (substring (techo-bc-task-at 1 "Edited.\n") 11)))))))

(ert-deftest techo-body-edited-identity-is-refused ()
  "f10: an edited kind, ID or TECHO_ID blocks the node."
  (let* ((text (techo-bc-task-at 1 "Body.\n")) (base (techo-bc-value text)))
    (should (equal (mapcar (lambda (edit) (techo-body-steps base (techo-bc-value (string-replace (car edit) (cdr edit) text))))
                           (list (cons ":TECHO_KIND: task" ":TECHO_KIND: contact")
                                 (cons ":TECHO_TAGS: []" (concat ":TECHO_TAGS: []\n:TECHO_ID: " (techo-bc-id "f1")))
                                 (cons (concat ":ID: " (techo-bc-id "c")) (concat ":ID: " (techo-bc-id "f2")))
                                 (cons "Body." "Edited.")))
                   '(((refused identity-changed)) ((refused identity-changed)) ((refused identity-changed))
                     ((replace)))))))

(ert-deftest techo-body-parent-is-a-node-id ()
  "f11: TECHO_PARENT names a node ID, or an Org ID the index maps to one."
  (let ((parent (lambda (value &optional index)
                  (let ((result (techo-body-project (techo-bc-note-with "" (concat ":TECHO_TAGS: []\n:TECHO_PARENT: " value "\n"))
                                                    (list :index index))))
                    (or (plist-get result :refused) (plist-get (plist-get result :value) :parent)))))
        (v4 "1d0f4a3e-1c1b-4c55-9a7e-2f0a0d6b8c11"))
    (should (equal (list (funcall parent "winter")
                         (funcall parent (concat "[[id:" v4 "][Winter edition]]"))
                         (funcall parent (concat "[[id:" v4 "][Winter edition]]") (list (cons v4 (techo-bc-id "9"))))
                         (funcall parent v4 (list (cons v4 "not-a-node-id")))
                         (funcall parent (concat "[[id:" (upcase (techo-bc-id "9")) "]]")))
                   (list 'parent-invalid 'parent-invalid (techo-bc-id "9") 'parent-invalid 'parent-invalid)))
    ;; The alias line is kept on a write that keeps the parent.
    (let* ((text (techo-bc-note-with "Prose.\n" (concat ":TECHO_TAGS: []\n:TECHO_CONTENT_TYPE: text/org\n"
                                                         ":TECHO_PARENT: [[id:" v4 "][Winter]]\n")))
           (config (list :index (list (cons v4 (techo-bc-id "9"))))))
      (should (equal (techo-bc-inject text (techo-bc-change (techo-bc-value text config) :body "Edited.\n") config)
                     (string-replace "Prose." "Edited." text))))))

;;; Bytes, titles, links (review round 2: f12, f13, f17)

(ert-deftest techo-body-files-emacs-reads-otherwise-are-refused ()
  "f12: a CR-only file and a NUL byte are refused; inject never writes U+0000."
  (should (equal (mapcar (lambda (bytes) (plist-get (techo-body-decode bytes) :detail))
                         (list ":PROPERTIES:\r:ID: x\r:END:\r" (concat ":PROPERTIES:\n" (string 0) "\n")))
                 '(cr nul)))
  (let ((value (techo-bc-value techo-bc-project)))
    (should (equal (mapcar (lambda (change)
                             (techo-bc-inject-rule techo-bc-project (apply #'techo-bc-change value change)))
                           (list (list :title (concat "a" (string 0))) (list :body (concat "a" (string 0) "\n"))))
                   '(unrepresentable unrepresentable)))))

(ert-deftest techo-body-title-keyword-trimmed-as-org-trims ()
  "f13: a CR before the newline is no part of a #+title: value."
  (let ((text (plist-get (techo-body-decode (encode-coding-string
                                             (techo-bc-note-with "Prose.\n" nil "#+title: Shopping\r\n") 'utf-8))
                         :text)))
    (should (equal (plist-get (techo-bc-value text) :title) "Shopping"))
    (should (equal (techo-body-steps (techo-bc-change (techo-bc-value text) :title "Shopping") (techo-bc-value text))
                   nil))))

(ert-deftest techo-body-links-in-a-leading-drawer ()
  "f17: links are read as Org reads them in the node, a drawer at the top included."
  (let ((link (concat "[[id:" (techo-bc-id "5") "][spec]]")))
    (should (equal (techo-body-links (techo-bc-value (techo-bc-task-at 1 (concat ":PROPERTIES:\n:REF: " link
                                                                                  "\n:END:\nProse.\n"))))
                   (list (techo-bc-id "5"))))))

;;; Planning keys in any case (review round 2: f16)

(ert-deftest techo-body-planning-key-org-does-not-read-is-refused ()
  "f16: Org's parser reads DEADLINE and SCHEDULED in upper case only; never sent otherwise."
  (should (equal (mapcar (lambda (planning)
                           (techo-bc-rule (techo-body-project (concat "* TODO T\n" planning
                                                                      (substring (techo-bc-task-at 1 "") 12)))))
                         '("deadline: <2026-12-01 Tue>\n" "Deadline: <2026-12-01 Tue>\n" "scheduled: <2026-12-01 Tue>\n"
                           "DEADLINE: <2026-12-01 Tue> deadline: <2026-12-02 Wed>\n"
                           "DEADLINE: <2026-12-01 Tue> DEADLINE: <2026-12-02 Wed>\n"
                           "closed: [2026-12-01 Tue]\n" "DEADLINE: <2026-12-01 Tue>\n"))
                 '(planning-unreadable planning-unreadable planning-unreadable planning-unreadable
                                       planning-unreadable planning-unreadable none)))
  ;; Org's element parser agrees: no deadline in a lower-case line.
  (with-temp-buffer
    (org-mode)
    (insert "* TODO T\ndeadline: <2026-12-01 Tue>\n")
    (should-not (org-element-map (org-element-parse-buffer) 'planning
                  (lambda (planning) (org-element-property :deadline planning)) nil t))))

;;; The blind set's rules (review round 2: B2 to B7) and untested sentences

(ert-deftest techo-body-merge-takes-an-insertion-before-a-stable-line ()
  (should (equal (techo-bc-merge "a\nb\nc\n" "a\nb\nc\n" "a\nX\nb\nc\n")
                 '(:merged "a\nX\nb\nc\n" :hunks ((remote 1 1)))))
  (should (equal (techo-bc-merge "a\nb\nc\n" "a\nY\nb\nc\n" "a\nb\nc\n")
                 '(:merged "a\nY\nb\nc\n" :hunks ((local 1 1))))))

(ert-deftest techo-body-moments-at-other-offsets ()
  "A moment is shown and kept in zones with minutes and west of UTC."
  (let* ((plain (techo-bc-task-at 1 ""))
         (value (techo-bc-change (techo-bc-value plain)
                                 :props '((status . "TODO") (deadline . "2026-12-01T23:30:15Z")))))
    (should (equal (mapcar (lambda (zone)
                             (let ((text (techo-bc-inject plain value (list :zone zone))))
                               (if (not (stringp text)) text
                               (list (cadr (techo-body--lines text))
                                     (car (cl-remove-if-not (lambda (l) (string-prefix-p ":TECHO_DEADLINE:" l))
                                                            (techo-body--lines text)))
                                     (alist-get 'deadline (plist-get (techo-bc-value text) :props))))))
                           '(19800 -12600 -18000))
                   '(("DEADLINE: <2026-12-02 Wed 05:00>\n" ":TECHO_DEADLINE: 2026-12-01T23:30:15Z +0530\n"
                      "2026-12-01T23:30:15Z")
                     ("DEADLINE: <2026-12-01 Tue 20:00>\n" ":TECHO_DEADLINE: 2026-12-01T23:30:15Z -0330\n"
                      "2026-12-01T23:30:15Z")
                     ("DEADLINE: <2026-12-01 Tue 18:30>\n" ":TECHO_DEADLINE: 2026-12-01T23:30:15Z -0500\n"
                      "2026-12-01T23:30:15Z"))))))

(ert-deftest techo-body-steps-compare-normal-forms ()
  "A title's edge blanks and a body's final newline are no change, for any content type."
  (let ((task (techo-bc-value (techo-bc-task-at 1 "")))
        (md (techo-bc-value techo-bc-markdown)))
    (should (equal (list (techo-body-steps (techo-bc-change task :title "  Task  ") task)
                         (techo-body-steps (techo-bc-change md :body "* apples\n- pears\n#+end_src") md))
                   '(nil nil)))))

(ert-deftest techo-body-contact-blank-strings-are-empty ()
  (should (equal (techo-body-contact-problems '((name (full . "   ")) (emails (e1 (address . "\t")))) nil)
                 '((name empty) (emails empty)))))

(ert-deftest techo-body-status-change-leaves-closed-alone ()
  "An incoming status never adds, changes or removes Org's CLOSED: line."
  (let* ((text (concat "* DONE T\nCLOSED: [2026-11-30 Mon 10:00]\n" (substring (techo-bc-task-at 1 "") 12)))
         (value (techo-bc-value text)))
    (should (equal (mapcar (lambda (status)
                             (cadr (techo-body--lines (techo-bc-inject text (techo-bc-change value :props
                                                                                             `((status . ,status)))))))
                           '("TODO" "WONTDO"))
                   '("CLOSED: [2026-11-30 Mon 10:00]\n" "CLOSED: [2026-11-30 Mon 10:00]\n")))
    (let ((open (techo-bc-task-at 1 "")))
      (should (equal (cadr (techo-body--lines (techo-bc-inject open (techo-bc-change (techo-bc-value open)
                                                                                      :props '((status . "DONE"))))))
                     ":PROPERTIES:\n")))))

;;; A seeded fuzz with Org as the oracle

(defconst techo-bc-fuzz-lines
  ["Prose." "" "** H" "*** H2" "*bold*" "#+begin_src" "#+end_src" "#+begin_example" "#+end_example"
   "#+begin_quote" "#+end_quote" ":LOGBOOK:" ":END:" ":PROPERTIES:" ":ID: x" ":NOTES:"
   "CLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00" "CLOCK: =>  1:00"
   "- State \"DONE\"       from \"TODO\"       [2026-12-01 Tue 10:00]"
   "- Note taken on [2026-12-01 Tue 10:00] \\\\" "  indented" "SCHEDULED: <2026-12-01 Tue>"
   "- item" "\\begin{equation}" "\\end{equation}" ": fixed" "# comment" "#+begin_verse" "#+end_verse"
   "  :LOGBOOK:" "  :END:" "  CLOCK: [2026-12-01 Tue 12:00]"]
  "Lines the fuzz builds bodies from.")

(defun techo-bc-org-lines (text types test)
  "Return the lines of TEXT inside an element of TYPES that passes TEST, by Org's parser."
  (with-temp-buffer
    (org-mode)
    (insert text)
    (let (lines)
      (org-element-map (org-element-parse-buffer) types
        (lambda (e)
          (when (funcall test e)
            (let ((first (line-number-at-pos (org-element-property :begin e)))
                  (last (save-excursion (goto-char (org-element-property :end e))
                                        (skip-chars-backward " \t\n") (line-number-at-pos))))
              (cl-loop for i from first to last do (push i lines))))))
      (sort (delete-dups lines) #'<))))

(defun techo-bc-org-local-lines (text)
  "Return the lines of TEXT in a clock or a LOGBOOK drawer, by Org's parser."
  (techo-bc-org-lines text '(clock drawer)
                      (lambda (e) (or (eq (org-element-type e) 'clock)
                                      (equal (upcase (org-element-property :drawer-name e)) "LOGBOOK")))))

(defun techo-bc-org-note-lines (text)
  "Return the lines of TEXT in a list item that starts with a note heading, by Org's parser."
  (techo-bc-org-lines text 'item
                      (lambda (e) (string-match-p techo-body--note-re
                                                  (buffer-substring (org-element-property :begin e)
                                                                    (save-excursion
                                                                      (goto-char (org-element-property :begin e))
                                                                      (line-end-position)))))))

(defun techo-bc-proto-local-lines (text)
  "Return the lines of TEXT the prototype holds local."
  (let* ((doc (techo-body--parse text nil))
         (line (length (techo-body--lines (techo-body--meta doc)))) lines)
    (dolist (element (plist-get doc :elements))
      (if (eq (car element) 'contact)
          (setq line (+ line (length (cdr element))))
        (setq line (1+ line))
        (when (eq (car element) 'local) (push line lines))))
    (nreverse lines)))

(defun techo-bc-org-disagrees (text)
  "Return how the prototype's local lines in TEXT disagree with Org's reading, or nil.
Every line Org reads as a clock or LOGBOOK is local; every local line is
one of those or in an item that starts with a note heading."
  (let ((org (techo-bc-org-local-lines text)) (mine (techo-bc-proto-local-lines text)))
    (cond ((not (cl-subsetp org mine)) (list 'clock-or-logbook-sent (cl-set-difference org mine)))
          ((not (cl-subsetp (cl-set-difference mine org) (techo-bc-org-note-lines text)))
           (list 'prose-held-local (cl-set-difference (cl-set-difference mine org) (techo-bc-org-note-lines text)))))))

(defun techo-bc-fuzz-body ()
  "Return a random body of one to six lines from `techo-bc-fuzz-lines'."
  (mapconcat (lambda (_) (concat (aref techo-bc-fuzz-lines (random (length techo-bc-fuzz-lines))) "\n"))
             (number-sequence 1 (1+ (random 6))) ""))

(ert-deftest techo-body-fuzz-agrees-with-org ()
  "Random bodies, Org's parser the oracle: what is local, law 2, and every write."
  (random "techo-body-fuzz")
  (let ((bad nil)
        (old (techo-bc-task-at 1 (concat "Prose.\n" techo-bc-logbook "More.\n** H\n" techo-bc-logbook "Under H.\n"))))
    (dotimes (_ 150)
      (let* ((text (techo-bc-task-at 1 (techo-bc-fuzz-body)))
             (result (techo-body-project text)))
        (unless (plist-get result :refused)
          (when (techo-bc-org-disagrees text) (push (list (techo-bc-org-disagrees text) text) bad))
          (unless (equal (techo-bc-inject text (plist-get result :value)) text)
            (push (list 'law-2 text) bad)))))
    (dotimes (_ 100)
      (let* ((value (techo-bc-value old))
             (body (if (zerop (random 2)) (concat (plist-get value :body) (techo-bc-fuzz-body))
                     (concat (techo-bc-fuzz-body) (plist-get value :body))))
             (written (techo-bc-inject old (techo-bc-change value :body body))))
        (when (stringp written)
          (when (techo-bc-org-disagrees written) (push (list (techo-bc-org-disagrees written) written) bad))
          (with-temp-buffer
            (org-mode)
            (insert written)
            (let ((levels (org-map-entries #'org-current-level)))
              (unless (cl-every (lambda (l) (> l (car levels))) (cdr levels))
                (push (list 'heading-escapes written) bad))))
          (unless (equal (mapcar #'car (plist-get (plist-get (techo-body-project written) :residue) :local))
                         (mapcar #'car (plist-get (plist-get (techo-body-project old) :residue) :local)))
            (push (list 'local-text-changed written) bad)))))
    (should (equal bad nil))))

(provide 'check-body-contract)
;;; check-body-contract.el ends here
