;;; techo-note-test.el --- Tests for techo-note.el -*- lexical-binding: t; -*-

;;; Commentary:

;; The Note file's Org projection, held to the Org contract's prototype,
;; `.plans/body-contract.el': where the port gives a value, the
;; prototype gives the same; where the port refuses by a contract rule,
;; the prototype refuses by the same rule; where the port refuses as
;; outside slice 0k, the prototype takes the text.  Then the file's
;; bytes and the worker's write, ported from `.plans/local-boundary.el'.
;;
;; `make test' runs it, with the other ERT suites.

;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'org-clock)
(require 'seq)

(eval-and-compile
  (defconst techo-note-test-directory
    (file-name-directory
     (or load-file-name byte-compile-current-file buffer-file-name))
    "The directory this file is in."))

(require 'techo-note
         (eval-when-compile
           (expand-file-name "../techo-note.el" techo-note-test-directory)))

;; The prototype, to hold the port to.  Its names are techo-body-*.
(load (expand-file-name "../.plans/body-contract.el" techo-note-test-directory)
      nil t)
(declare-function techo-body-project "body-contract" (text &optional config))
(declare-function techo-body-inject "body-contract"
                  (text value &optional config))
(declare-function techo-body-merge "body-contract" (base local remote))

(defconst techo-note-test-text
  (concat "# -*- mode: org -*-\n"
          ":PROPERTIES:\n"
          ":ID: 019ae000-0000-7000-8000-000000000001\n"
          ":TECHO_KIND: note\n"
          ":TECHO_TAGS: [\"errands\",\"日本\"]\n"
          ":TECHO_AT: 2026-12-01T15:00\n"
          ":TECHO_CONTENT_TYPE: text/org\n"
          ":CUSTOM: kept\n"
          ":END:\n"
          "#+title: Shopping\n"
          "* apples\n"
          "- pears\n")
  "A Note file in normal form, with a local property and a comment head.")

(defconst techo-note-test-value
  (list :id "019ae000-0000-7000-8000-000000000001" :kind "note"
        :title "Shopping"
        :body "* apples\n- pears\n" :content-type "text/org"
        :tags ["errands" "日本"]
        :props '((at . "2026-12-01T15:00")))
  "What `techo-note-test-text' projects to.")

(defconst techo-note-test-fields
  '(:id :kind :title :body :content-type :tags :props)
  "The fields the port's value and the prototype's share.")

(defun techo-note-test-drawer (&rest lines)
  "Return a Note file with LINES in its drawer, after the ID and kind."
  (concat
   ":PROPERTIES:\n:ID: 019ae000-0000-7000-8000-000000000002\n:TECHO_KIND: note\n"
   (mapconcat (lambda (line) (concat line "\n")) lines "")
   ":END:\n"))

(defconst techo-note-test-texts
  (list
   techo-note-test-text
   (concat (techo-note-test-drawer) "#+title: Plain\nOne line.\n")
   (concat (techo-note-test-drawer) "No title, no tags.\n")
   (concat (techo-note-test-drawer ":TECHO_TAGS: []")
           "#+TITLE:   Spaced  \nBody\n** Deep\n")
   (concat (techo-note-test-drawer) "#+title:\n")
   (concat (techo-note-test-drawer)
           "#+title: t\n#+begin_src org\n#+title: inside\n#+end_src\n")
   ;; Contract refusals.
   "#+title: No drawer\n"
   (concat ":PROPERTIES:\n:ID: 019ae000-0000-4000-8000-000000000002\n"
           ":TECHO_KIND: note\n:END:\n")
   (concat ":PROPERTIES:\n:ID: 019ae000-0000-7000-8000-000000000002\n"
           ":TECHO_KIND: task\n:END:\n")
   (concat (techo-note-test-drawer ":TECHO_TAGS: [1]") "x\n")
   (concat (techo-note-test-drawer ":TECHO_AT: 2026-02-30") "x\n")
   (concat (techo-note-test-drawer) "#+title: a\n#+title: b\n")
   (concat (techo-note-test-drawer)
           "* Child\n:PROPERTIES:\n:ID: 019ae000-0000-7000-8000-000000000009\n"
           ":TECHO_KIND: task\n:END:\n")
   ;; Outside slice 0k.
   (concat (techo-note-test-drawer) "Prose first.\n#+title: Late\n")
   (concat
    (techo-note-test-drawer
     ":TECHO_ID: 019ae000-0000-7000-8000-000000000006") "x\n")
   (concat
    (techo-note-test-drawer
     ":TECHO_RELATED: [\"019ae000-0000-7000-8000-000000000007\"]") "x\n")
   (concat (techo-note-test-drawer ":TECHO_CONTENT_TYPE: text/markdown")
           "#+begin_src markdown\n# Hi\n#+end_src\n")
   ;; A parent, since slice M3b3.
   (concat
    (techo-note-test-drawer
     ":TECHO_PARENT: [[id:019ae000-0000-7000-8000-000000000005]]") "x\n")
   (concat (techo-note-test-drawer ":TECHO_PARENT: not-an-id") "x\n")
   ;; Local-only text, in the slice since M3c1.
   (concat
    (techo-note-test-drawer)
    "#+title: t\n* Log\n:LOGBOOK:\n- Note taken on [2026-12-01 Tue 10:00]\n:END:\n"))
  "Note texts the port and the prototype both read.")

(defun techo-note-test-folder (kind &rest lines)
  "Return a KIND file, a Project's or a Journal's, with LINES in its drawer.
After the ID and the kind; then its title and body."
  (concat ":PROPERTIES:\n:ID: 019ae000-0000-7000-8000-000000000003\n:TECHO_KIND: "
          kind "\n" (mapconcat (lambda (line) (concat line "\n")) lines "")
          ":END:\n#+title: Winter edition\n* Plans\n"))

(defun techo-note-test-folder-value (kind &rest fields)
  "Return what `techo-note-test-folder' of KIND projects to, FIELDS changed.
FIELDS is a plist.  No props: a Project and a Journal have none."
  (let ((value (list :id "019ae000-0000-7000-8000-000000000003" :kind kind
                     :title "Winter edition" :body "* Plans\n" :content-type :keep
                     :tags :keep :props nil)))
    (cl-loop for (key field) on fields by #'cddr
             do (setq value (plist-put value key field)))
    value))

(defun techo-note-test-pick (value)
  "Return the shared fields of VALUE, as a plist.
Its parent last, when it has one, as the port's value has it (slice
M3b3)."
  (append (cl-loop for key in techo-note-test-fields append
                   (list key (plist-get value key)))
          (and (plist-get value :parent) (list :parent (plist-get value :parent)))))

(ert-deftest techo-note-test-projects-a-note ()
  "A Note in normal form projects to its value, as the prototype reads it."
  (should (equal (techo-note-project techo-note-test-text)
                 (list :value techo-note-test-value)))
  (should
   (equal
    (techo-note-test-pick (plist-get (techo-body-project techo-note-test-text)
                                     :value))
    techo-note-test-value)))

(ert-deftest techo-note-test-agrees-with-the-prototype ()
  "Every text: the same value, the same contract refusal, or a slice limit."
  (dolist (text techo-note-test-texts)
    (let ((ours (techo-note-project text))
          (theirs (techo-body-project text)))
      (cond ((plist-get ours :value)
             (should (equal (list text (plist-get ours :value))
                            (list text
                                  (techo-note-test-pick (plist-get theirs
                                                                   :value))))))
            ((eq (plist-get ours :refused) 'outside-slice)
             (should (equal (list text (plist-get theirs :refused))
                            (list text nil))))
            (t (should (equal (list text (plist-get ours :refused))
                              (list text (plist-get theirs :refused)))))))))

(ert-deftest techo-note-test-names-each-slice-limit ()
  "A text the slice cannot write back is refused, naming what it holds."
  (should (equal (mapcar (lambda (text)
                           (plist-get (techo-note-project text) :detail))
                         (seq-subseq techo-note-test-texts 13 17))
                 '(title-not-first "TECHO_ID" "TECHO_RELATED" "TECHO_CONTENT_TYPE"))))

(ert-deftest techo-note-test-contract-refusals ()
  "The contract's own rules, as the prototype names them."
  (should (equal (mapcar (lambda (text)
                           (plist-get (techo-note-project text) :refused))
                         (seq-subseq techo-note-test-texts 6 13))
                 '(not-managed id-not-v7 kind-misplaced tags-invalid
                               when-invalid title-twice
                               nested-managed))))

(ert-deftest techo-note-test-injects-a-remote-value ()
  "Title, body and tags change; the head, a local property and the rest stay."
  (let* ((value (list :id "019ae000-0000-7000-8000-000000000001" :kind "note"
                      :title "Errands"
                      :body "* apples\n- plums\n* bread"
                      :content-type "text/org"
                      :tags ["errands"] :props '((at . "2026-12-01T15:00"))))
         (want (concat
                "# -*- mode: org -*-\n:PROPERTIES:\n"
                ":ID: 019ae000-0000-7000-8000-000000000001\n:TECHO_KIND: note\n"
                ":TECHO_TAGS: [\"errands\"]\n:TECHO_AT: 2026-12-01T15:00\n"
                ":TECHO_CONTENT_TYPE: text/org\n:CUSTOM: kept\n:END:\n"
                "#+title: Errands\n* apples\n- plums\n* bread\n")))
    (should (equal (techo-note-inject techo-note-test-text value)
                   (list :text want)))
    (should (equal (techo-body-inject techo-note-test-text value)
                   (list :text want)))
    (should (equal (plist-get (plist-get (techo-note-project want) :value)
                              :body)
                   "* apples\n- plums\n* bread\n"))))

(ert-deftest techo-note-test-injects-props-and-a-first-title ()
  "A title into a file with none goes first; props and tags as the prototype writes them."
  (let* ((text (concat (techo-note-test-drawer) "Body.\n"))
         (value (list :id "019ae000-0000-7000-8000-000000000002" :kind "note"
                      :title "New"
                      :body "Body.\n" :content-type "text/org" :tags ["a" "b"]
                      :props '((at . "2026-12-02"))))
         (ours (techo-note-inject text value)))
    (should (equal ours (techo-body-inject text value)))
    (should (string-match-p "\\`:PROPERTIES:\n" (plist-get ours :text)))
    (should (equal (plist-get (techo-note-project (plist-get ours :text))
                              :value)
                   (techo-note-normal value)))))

(ert-deftest techo-note-test-inject-refuses-what-org-would-misread ()
  "A body Org would read as a title or a clock, a title with a line break, a NUL.
A title ending in a CR, which Org trims, would not read back as itself."
  (let ((value (copy-sequence techo-note-test-value)))
    (should (eq (plist-get (techo-note-inject techo-note-test-text
                                              (plist-put (copy-sequence value)
                                                         :title "Shopping\r"))
                           :refused)
                'unrepresentable))
    (should (eq (plist-get (techo-note-inject techo-note-test-text
                                              (plist-put (copy-sequence value)
                                                         :body "#+title: x\n"))
                           :refused)
                'body-has-title))
    (should (eq (plist-get (techo-note-inject
                            techo-note-test-text
                            (plist-put (copy-sequence value)
                                       :body
                                       "CLOCK: [2026-12-01 Tue 10:00]\n"))
                           :refused)
                'body-local-syntax))
    (should (eq (plist-get (techo-note-inject techo-note-test-text
                                              (plist-put (copy-sequence value)
                                                         :title "a\nb"))
                           :refused)
                'unrepresentable))
    (should (eq (plist-get (techo-note-inject
                            techo-note-test-text
                            (plist-put (copy-sequence value)
                                       :id
                                       "019ae000-0000-7000-8000-00000000000f"))
                           :refused)
                'identity-mismatch))))

(ert-deftest techo-note-test-enrols-a-plain-file ()
  "Enrolment puts the drawer after the comment head, kept in order.
The text projects as a Note."
  (let* ((id "019ae000-0000-7000-8000-0000000000aa")
         (text (techo-note-enrol-text "# a comment\n#+title: Plain\nWords.\n"
                                      id)))
    (should
     (equal (techo-note-enrol-text "# one\n# two\n#+title: Plain\n" id)
            (concat "# one\n# two\n:PROPERTIES:\n:ID: " id
                    "\n:TECHO_KIND: note\n:TECHO_CONTENT_TYPE: text/org\n:END:\n"
                    "#+title: Plain\n")))
    (should
     (equal text
            (concat
             "# a comment\n:PROPERTIES:\n:ID: " id
             "\n:TECHO_KIND: note\n"
             ":TECHO_CONTENT_TYPE: text/org\n:END:\n#+title: Plain\nWords.\n")))
    (should (equal (plist-get (techo-note-project text) :value)
                   (list :id id :kind "note" :title "Plain" :body "Words.\n"
                         :content-type "text/org" :tags :keep :props nil)))))

(ert-deftest techo-note-test-a-comment-head-of-two-lines-is-not-the-body ()
  "Read the body after the drawer, however many comment lines lead the file.
The head was counted after it was reversed in place, so it counted as
one line: with two, the drawer's last line was read as body and sent."
  (let ((text (concat "# -*- mode: org -*-\n# shopping list\n:PROPERTIES:\n"
                      ":ID: 019ae000-0000-7000-8000-000000000002\n"
                      ":TECHO_KIND: note\n:END:\nWords.\n")))
    (should (equal (plist-get (plist-get (techo-note-project text) :value) :body)
                   "Words.\n"))
    (should (equal (plist-get (plist-get (techo-body-project text) :value) :body)
                   "Words.\n"))
    (should (equal (techo-note-inject
                    text (list :id "019ae000-0000-7000-8000-000000000002"
                               :kind "note" :title "" :body "Other words.\n"
                               :content-type :keep :tags :keep :props nil))
                   (list :text (string-replace "Words." "Other words." text))))))

;;;; Projects and Journals (slice M3b2)

(ert-deftest techo-note-test-a-folder-file-makes-the-round-trip ()
  "A Project file and a Journal file project to their kind, with no props.
As the prototype reads them.  The server's value goes in, and the text
projects back to it: the kind line kept, the title, the tags and the
body changed, the line order as written.  A folder's parent is read
as a Note's is (slice M3b3)."
  (dolist (kind '("project" "journal"))
    (let* ((text (techo-note-test-folder kind ":TECHO_TAGS: [\"winter\"]"
                                         ":TECHO_CONTENT_TYPE: text/org"))
           (value (techo-note-test-folder-value kind :content-type "text/org"
                                                :tags ["winter"]))
           (theirs (techo-note-test-folder-value kind :title "Spring edition"
                                                 :body "* Plans\n* Dates\n"
                                                 :content-type "text/org"
                                                 :tags ["winter" "spring"]))
           (want (concat ":PROPERTIES:\n:ID: 019ae000-0000-7000-8000-000000000003\n"
                         ":TECHO_KIND: " kind "\n:TECHO_TAGS: [\"winter\",\"spring\"]\n"
                         ":TECHO_CONTENT_TYPE: text/org\n:END:\n"
                         "#+title: Spring edition\n* Plans\n* Dates\n")))
      (should (equal (list kind (techo-note-project text)) (list kind (list :value value))))
      (should (equal (list kind (techo-note-test-pick
                                 (plist-get (techo-body-project text) :value)))
                     (list kind value)))
      (should (equal (list kind (techo-note-inject text theirs)) (list kind (list :text want))))
      (should (equal (techo-body-inject text theirs) (list :text want)))
      (should (equal (techo-note-project want) (list :value theirs)))
      (should (equal (techo-note-project
                      (techo-note-test-folder
                       kind ":TECHO_PARENT: [[id:019ae000-0000-7000-8000-000000000005]]"))
                     (list :value (techo-note-test-folder-value
                                   kind :parent "019ae000-0000-7000-8000-000000000005")))))))

;;;; A parent (slice M3b3)

(defconst techo-note-test-parent "019ae000-0000-7000-8000-000000000005"
  "A parent's node ID in these specs.")

(defun techo-note-test-parented (line)
  "Return a Note file whose drawer has LINE, a TECHO_PARENT line, or none."
  (concat (if line (techo-note-test-drawer line) (techo-note-test-drawer))
          "#+title: Plain\nWords.\n"))

(defun techo-note-test-parented-value (&optional parent)
  "Return what `techo-note-test-parented' projects to, under PARENT if any."
  (append (list :id "019ae000-0000-7000-8000-000000000002" :kind "note" :title "Plain"
                :body "Words.\n" :content-type :keep :tags :keep :props nil)
          (and parent (list :parent parent))))

(ert-deftest techo-note-test-a-parent-is-read ()
  "Read TECHO_PARENT as a node ID: a link, titled or not, or a bare one.
The ID alone is the value's `:parent', last; the description is
display only.  None, or an empty line, is the top level, and the value
has no `:parent' at all, as before the slice.  The prototype reads the
same ID."
  (dolist (line (list (concat ":TECHO_PARENT: [[id:" techo-note-test-parent "][Winter edition]]")
                      (concat ":TECHO_PARENT: [[id:" techo-note-test-parent "]]")
                      (concat ":TECHO_PARENT: " techo-note-test-parent)))
    (should (equal (list line (techo-note-project (techo-note-test-parented line)))
                   (list line (list :value (techo-note-test-parented-value
                                            techo-note-test-parent)))))
    (should (equal (list line (plist-get (plist-get (techo-body-project
                                                     (techo-note-test-parented line))
                                                    :value)
                                         :parent))
                   (list line techo-note-test-parent))))
  (dolist (line '(nil ":TECHO_PARENT:"))
    (should (equal (list line (techo-note-project (techo-note-test-parented line)))
                   (list line (list :value (techo-note-test-parented-value))))))
  (should (equal (techo-note-project (techo-note-test-parented
                                      ":TECHO_PARENT: [[id:019ae000-0000-7000-8000-00000000000g]]"))
                 '(:refused parent-invalid
                            :detail "[[id:019ae000-0000-7000-8000-00000000000g]]"))))

(ert-deftest techo-note-test-an-upper-case-parent-is-the-same-node ()
  "An upper-case ID in TECHO_PARENT names the node its lower case does.
The guide, \"Nodes\": upper and lower case are the same node wherever an
ID is sent, and Techo answers in lower case.  So the value's `:parent'
is the lower case, as a server's parent is, and a write naming that
parent keeps the line's bytes as they are, its description and case.
Slice M3b3b; the prototype refuses it, `parent-invalid'.  A line that is
no version 7 UUID in either case is still refused."
  (let* ((upper (upcase techo-note-test-parent))
         (lines (list (concat ":TECHO_PARENT: [[id:" upper "][Winter edition]]")
                      (concat ":TECHO_PARENT: [[id:" upper "]]")
                      (concat ":TECHO_PARENT: " upper)
                      (concat ":TECHO_PARENT: [[id:" (substring upper 0 9)
                              (substring techo-note-test-parent 9) "]]"))))
    (dolist (line lines)
      (let ((text (techo-note-test-parented line))
            (value (techo-note-test-parented-value techo-note-test-parent)))
        (should (equal (list line (techo-note-project text))
                       (list line (list :value value))))
        ;; The same parent, a title changed: the line is kept, byte for byte.
        (should (equal (list line (techo-note-inject text (plist-put (copy-sequence value)
                                                                     :title "Renamed")
                                                     "Another title"))
                       (list line (list :text (replace-regexp-in-string
                                               "#\\+title: Plain" "#+title: Renamed" text
                                               t t)))))))
    (should (equal (techo-note-project
                    (techo-note-test-parented
                     ":TECHO_PARENT: [[id:019AE000-0000-6000-8000-000000000005]]"))
                   '(:refused parent-invalid
                              :detail "[[id:019AE000-0000-6000-8000-000000000005]]")))))

(ert-deftest techo-note-test-a-parent-is-written-with-its-title ()
  "A parent goes in as `[[id:X][TITLE]]', TITLE the one given; else `[[id:X]]'.
A new line goes last in the drawer.  A title Org's link cannot hold,
with a `]', or none, writes the bare link.  The text projects back to
the value."
  (let ((value (techo-note-test-parented-value techo-note-test-parent))
        (text (techo-note-test-parented nil)))
    (dolist (case `(("Winter edition" ,(concat "[[id:" techo-note-test-parent "][Winter edition]]"))
                    (nil ,(concat "[[id:" techo-note-test-parent "]]"))
                    ("" ,(concat "[[id:" techo-note-test-parent "]]"))
                    ("Odd ] title" ,(concat "[[id:" techo-note-test-parent "]]"))))
      (let ((new (techo-note-inject text value (car case))))
        (should (equal (list (car case) new)
                       (list (car case)
                             (list :text (techo-note-test-parented
                                          (concat ":TECHO_PARENT: " (cadr case))))))))
      (should (equal (techo-note-project (plist-get (techo-note-inject text value (car case)) :text))
                     (list :value value))))))

(ert-deftest techo-note-test-a-parent-line-is-kept-while-the-parent-is-the-same ()
  "The line naming the same parent keeps its bytes, whatever its description.
Another parent replaces the line where it is, with the title given; no
parent takes the line out.  Only the parent changes: the rest of the
file keeps its bytes."
  (let* ((old (concat ":TECHO_PARENT: [[id:" techo-note-test-parent "][Old title]]"))
         (text (techo-note-test-parented old))
         (other "019ae000-0000-7000-8000-0000000000f0"))
    (should (equal (techo-note-inject text (techo-note-test-parented-value techo-note-test-parent)
                                      "New title")
                   (list :text text)))
    (should (equal (techo-note-inject (techo-note-test-parented
                                       (concat ":TECHO_PARENT: " techo-note-test-parent))
                                      (techo-note-test-parented-value techo-note-test-parent)
                                      "New title")
                   (list :text (techo-note-test-parented
                                (concat ":TECHO_PARENT: " techo-note-test-parent)))))
    (should (equal (techo-note-inject text (techo-note-test-parented-value other) "Spring")
                   (list :text (techo-note-test-parented
                                (concat ":TECHO_PARENT: [[id:" other "][Spring]]")))))
    (should (equal (techo-note-inject text (techo-note-test-parented-value))
                   (list :text (techo-note-test-parented nil))))))

(ert-deftest techo-note-test-a-folder-s-techo-at-is-local ()
  "TECHO_AT in a Project's or a Journal's drawer is a local property.
Its value is never read: no props, and no refusal for one that is no
When, as the prototype reads it.  A value of the server's written in
leaves the line as it was, as any property the contract does not own."
  (dolist (kind '("project" "journal"))
    (dolist (at '("2026-12-01T15:00" "next winter"))
      (let ((text (techo-note-test-folder kind (concat ":TECHO_AT: " at)))
            (theirs (techo-note-test-folder-value kind :title "Spring edition")))
        (should (equal (list kind at (techo-note-project text))
                       (list kind at (list :value (techo-note-test-folder-value kind)))))
        (should (equal (list kind at (techo-note-test-pick
                                      (plist-get (techo-body-project text) :value)))
                       (list kind at (techo-note-test-folder-value kind))))
        (should (equal (techo-note-inject text theirs)
                       (list :text (string-replace "#+title: Winter edition"
                                                   "#+title: Spring edition" text))))))))

(ert-deftest techo-note-test-enrols-a-plain-file-as-a-folder ()
  "Enrolment writes the kind it is given: a Project's or a Journal's drawer.
The text projects as that kind; with no kind given, a Note's."
  (let ((id "019ae000-0000-7000-8000-0000000000aa"))
    (dolist (kind '("project" "journal"))
      (let ((text (techo-note-enrol-text "# a comment\n#+title: Winter\n" id kind)))
        (should (equal text (concat "# a comment\n:PROPERTIES:\n:ID: " id "\n:TECHO_KIND: " kind
                                    "\n:TECHO_CONTENT_TYPE: text/org\n:END:\n#+title: Winter\n")))
        (should (equal (plist-get (techo-note-project text) :value)
                       (list :id id :kind kind :title "Winter" :body ""
                             :content-type "text/org" :tags :keep :props nil)))))
    (should (string-search "\n:TECHO_KIND: note\n" (techo-note-enrol-text "x\n" id)))))

;;;; Local-only text (slice M3c1)

(defconst techo-note-test-logbook
  ":LOGBOOK:\nCLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00\n:END:\n"
  "A LOGBOOK drawer with one clock.")

(defconst techo-note-test-clock
  "CLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00\n"
  "A clock line.")

(defun techo-note-test-note (body &rest lines)
  "Return a Note file holding BODY after its title, LINES in its drawer."
  (concat (apply #'techo-note-test-drawer ":TECHO_CONTENT_TYPE: text/org" lines)
          "#+title: N\n" body))

(defun techo-note-test-local (text)
  "Return the local-only text of TEXT, a Note's, as the port gives it.
A list of (RUN . HEADINGS): each run of it, and the lines of the
headings above it, outermost first and without their newlines, as the
prototype's residue gives them."
  (let* ((elements (plist-get (techo-note--parse text) :elements))
         (lines (vconcat (techo-note--body-lines elements))))
    (mapcar (lambda (run)
              (cons (car run) (mapcar (lambda (i) (techo-note--bare (aref lines i))) (cdr run))))
            (techo-note--runs elements))))

(defun techo-note-test-body (text)
  "Return the body TEXT, a Note's, projects to, or the rule refusing it."
  (let ((projected (techo-note-project text)))
    (or (plist-get projected :refused) (plist-get (plist-get projected :value) :body))))

(defun techo-note-test-written (text body &optional prototype)
  "Return TEXT, a Note's, with BODY written in, or the rule refusing it.
PROTOTYPE non-nil: as the prototype, `techo-body-inject', writes it."
  (let* ((value (plist-put (copy-sequence (plist-get (techo-note-project text) :value))
                           :body body))
         (written (if prototype (techo-body-inject text value) (techo-note-inject text value))))
    (or (plist-get written :text) (plist-get written :refused))))

(ert-deftest techo-note-test-local-only-text-in-every-position ()
  "Decision 3: a LOGBOOK, a clock and a logged note are no part of a Note's body.
What Org's parser reads, wherever it reads one, each run kept with the
headings above it, as the prototype reads it.  A note is one only at
a heading's log position, so never at the top of a Note.  The Note's
own value written back changes nothing (law 2)."
  (let ((logbook techo-note-test-logbook) (clock techo-note-test-clock)
        (state "- State \"DONE\"       from \"TODO\"       [2026-12-01 Tue 10:00]\n")
        (note "- Note taken on [2026-12-01 Tue 10:00] \\\\\n  a logged note\n")
        (others (concat "- Rescheduled from \"[2026-11-30 Mon]\" on [2026-12-01 Tue 10:00]\n"
                        "- Not scheduled, was \"[2026-11-30 Mon]\" on [2026-12-01 Tue 10:00]\n"
                        "- New deadline from \"[2026-11-30 Mon]\" on [2026-12-01 Tue 10:00]\n"
                        "- Removed deadline, was \"[2026-11-30 Mon]\" on [2026-12-01 Tue 10:00]\n"
                        "- Refiled on [2026-12-01 Tue 10:00]\n"
                        "- CLOSING NOTE [2026-12-01 Tue 10:00] \\\\\n  done\n"))
        (blocks (concat "#+begin_export html\n" techo-note-test-clock "#+end_export\n"
                        "#+begin_comment\n" techo-note-test-clock "#+end_comment\n"
                        "#+begin_verse\n" techo-note-test-clock "#+end_verse\n"
                        "\\begin{verbatim}\n" techo-note-test-clock "\\end{verbatim}\n")))
    (dolist (case
             (list
              ;; the body                               its projection      its local text
              (list (concat logbook "Prose.\n")         "Prose.\n"          (list (list logbook)))
              (list (concat clock "Prose.\n")           "Prose.\n"          (list (list clock)))
              (list (concat state note "Prose.\n")      (concat state note "Prose.\n") nil)
              (list (concat "* H\n" state note "Prose.\n") "* H\nProse.\n"
                    (list (list (concat state note) "* H")))
              (list (concat "* H\n" logbook state "Prose.\n") "* H\nProse.\n"
                    (list (list (concat logbook state) "* H")))
              (list (concat "* H\nProse.\n" state)      (concat "* H\nProse.\n" state) nil)
              (list (concat "Prose.\n" clock "More.\n") "Prose.\nMore.\n"   (list (list clock)))
              (list (concat "Prose.\n* Sub\nSCHEDULED: <2026-12-01 Tue>\n" logbook note "Sub prose.\n")
                    "Prose.\n* Sub\nSCHEDULED: <2026-12-01 Tue>\nSub prose.\n"
                    (list (list (concat logbook note) "* Sub")))
              (list (concat "* Sub\n:PROPERTIES:\n:CUSTOM_ID: s\n:END:\n" state "Sub prose.\n")
                    "* Sub\n:PROPERTIES:\n:CUSTOM_ID: s\n:END:\nSub prose.\n"
                    (list (list state "* Sub")))
              (list (concat "#+begin_example\n" logbook "#+end_example\n")
                    (concat "#+begin_example\n" logbook "#+end_example\n") nil)
              (list (concat "#+begin_quote\n" clock "#+end_quote\n")
                    "#+begin_quote\n#+end_quote\n" (list (list clock)))
              (list (concat "Prose.\n" logbook)         "Prose.\n"          (list (list logbook)))
              ;; A note goes on as Org's item does: past one blank line.
              (list "* H\n- Note taken on [2026-12-01 Tue 10:00] \\\\\n  one\n\n  two\nProse.\n"
                    "* H\nProse.\n"
                    (list (list "- Note taken on [2026-12-01 Tue 10:00] \\\\\n  one\n\n  two\n" "* H")))
              ;; A state note for a heading that lost its keyword.
              (list "* H\n- State              from \"TODO\"       [2026-12-01 Tue 10:00]\nProse.\n"
                    "* H\nProse.\n"
                    (list (list "- State              from \"TODO\"       [2026-12-01 Tue 10:00]\n"
                                "* H")))
              (list (concat "* H\n" others "Prose.\n") "* H\nProse.\n" (list (list others "* H")))
              ;; Notes, then an item that is no note: the list goes on as prose.
              (list (concat "* H\n" state "- buy milk\n" note)
                    (concat "* H\n- buy milk\n" note) (list (list state "* H")))
              ;; A clock is CLOCK:, a blank and a date stamp, or Org's bare duration.
              (list "Prose.\nCLOCK: =>  1:00\nCLOCK: [2026-12-01 Tue 10:00] was the meter.\n"
                    "Prose.\nCLOCK: [2026-12-01 Tue 10:00] was the meter.\n"
                    (list (list "CLOCK: =>  1:00\n")))
              ;; Export, comment and verse blocks, and a LaTeX environment, hold text.
              (list blocks blocks nil)
              ;; Another drawer at the log position ends it: a note after it is prose.
              (list (concat "* Sub\n:NOTES:\nx\n:END:\n" note)
                    (concat "* Sub\n:NOTES:\nx\n:END:\n" note) nil)
              ;; A run under the second of two sibling headings is under that one only.
              (list (concat "* A\nx\n* B\ny\n" clock) "* A\nx\n* B\ny\n" (list (list clock "* B")))
              ;; A drawer holds what Org parses in it; a LOGBOOK cannot nest in one.
              (list ":NOTES:\n:LOGBOOK:\n:END:\nkept\n:END:\n" ":NOTES:\n:LOGBOOK:\n:END:\nkept\n:END:\n"
                    nil)
              ;; A sub-heading's broken property drawer is a drawer Org parses into.
              (list (concat "* Sub\n:PROPERTIES:\n:CUSTOM_ID: sub\n:LOGBOOK:\n" clock ":END:\nSub text.\n")
                    "* Sub\n:PROPERTIES:\n:CUSTOM_ID: sub\n:LOGBOOK:\n:END:\nSub text.\n"
                    (list (list clock "* Sub")))))
      (let ((text (techo-note-test-note (car case))))
        (should (equal (list (car case) (techo-note-test-body text) (techo-note-test-local text))
                       case))
        (should (equal (list (car case) (techo-note-test-local text))
                       (list (car case)
                             (plist-get (plist-get (techo-body-project text) :residue) :local))))
        (should (equal (list (car case)
                             (techo-note-inject text (plist-get (techo-note-project text) :value)))
                       (list (car case) (list :text text))))))))

(defconst techo-note-test-logged
  (concat "# -*- mode: org -*-\n"
          (techo-note-test-drawer ":TECHO_TAGS: [\"c++\",\"日本\"]" ":TECHO_AT: 2026-12-01T15:00"
                                  ":TECHO_CONTENT_TYPE: text/org" ":CATEGORY: study")
          "#+title: Study notes\n#+filetags: :school:\nOpening prose.\n* Meeting\n"
          techo-note-test-logbook "Agenda.\n#+begin_src org\n"
          ":LOGBOOK:\nCLOCK: [2026-12-01 Tue 12:00]--[2026-12-01 Tue 13:00] =>  1:00\n:END:\n"
          "#+end_src\n- Note taken on [2026-12-01 Tue 14:00] \\\\\n  stays prose here\n"
          "CLOCK: [2026-12-01 Tue 15:00]--[2026-12-01 Tue 15:30] =>  0:30\nClosing prose.\n")
  "A Note with local-only text, and a block and a note that only look local.
The prototype's `techo-bc-note', with only what the port syncs.")

(ert-deftest techo-note-test-a-remote-body-keeps-local-text-in-place ()
  "Lines added at the top, in the middle and at the end move no local text.
Each run stays right after its line, the LOGBOOK under its heading, as
the prototype writes it; the body is the server's."
  (let* ((text techo-note-test-logged)
         (edit (lambda (text)
                 (string-replace "Agenda.\n" "Agenda, edited.\nA new line.\n"
                                 (string-replace "Closing prose.\n" "Closing prose, edited.\n" text))))
         (body (concat "New top.\n" (funcall edit (techo-note-test-body text))))
         (want (string-replace "#+title: Study notes\n" "#+title: Study notes\nNew top.\n"
                               (funcall edit text))))
    (should (equal (techo-note-test-written text body) want))
    (should (equal (techo-note-test-written text body t) want))
    (should (equal (techo-note-test-local want) (techo-note-test-local text)))
    (should (equal (techo-note-test-body want) body))))

(ert-deftest techo-note-test-local-anchor-lost ()
  "Local text whose line the server's version removed is refused, never re-homed.
The heading above a LOGBOOK renamed, or the line a clock follows
deleted: `local-anchor-lost', as the prototype refuses it.  A line
edited that no run follows is written."
  (let* ((text techo-note-test-logged)
         (body (techo-note-test-body text))
         (bodies (list (string-replace "* Meeting\n" "* Meeting, renamed\n" body)
                       (string-replace "  stays prose here\n" "" body))))
    (should (equal (mapcar (lambda (new) (techo-note-test-written text new)) bodies)
                   '(local-anchor-lost local-anchor-lost)))
    (should (equal (mapcar (lambda (new) (techo-note-test-written text new t)) bodies)
                   '(local-anchor-lost local-anchor-lost)))
    (should (equal (techo-note-test-written text (string-replace "Agenda.\n" "Agenda, edited.\n" body))
                   (string-replace "Agenda.\n" "Agenda, edited.\n" text)))))

(ert-deftest techo-note-test-local-text-cannot-be-written-into-a-block ()
  "A body that would put local text inside a block is refused.
The clock would read back as the block's text: `unrepresentable'."
  (let ((text (techo-note-test-note "Prose.\nCLOCK: [2026-12-01 Tue 10:00]\nMore.\n")))
    (should (equal (techo-note-test-local text) '(("CLOCK: [2026-12-01 Tue 10:00]\n"))))
    (should (eq (techo-note-test-written text "#+begin_src text\nProse.\nMore.\n#+end_src\n")
                'unrepresentable))))

(ert-deftest techo-note-test-local-text-never-changes-heading ()
  "Each run keeps the image of the headings above it, or the write is refused.
Twin headings, of which the one kept is not known; a heading renamed
above a clock whose line is kept; a heading come in between; the
heading above gone; a section moved; no heading, and the line gone.
All `local-anchor-lost', as the prototype refuses them.  Lines added
elsewhere put the clock right after its line."
  (let* ((twins (techo-note-test-note (concat "* Standup\n" techo-note-test-logbook
                                              "Monday: did X.\n* Standup\nTuesday: did Y.\n")))
         (clocked (techo-note-test-note (concat "* A\nx\n" techo-note-test-clock "y\n")))
         (moved (techo-note-test-note (concat "* Alpha\n" techo-note-test-logbook
                                              "Alpha text.\n* Beta\nBeta text.\n")))
         (plain (techo-note-test-note (concat "Prose.\n" techo-note-test-clock "More.\n")))
         (cases (list (list twins "* Standup\nTuesday: did Y.\n")
                      (list clocked "* A, renamed\nx\ny\n")
                      (list clocked "* A\n** New\nx\ny\n")
                      (list clocked "x\ny\n")
                      (list moved "* Beta\nBeta text.\n* Alpha\nAlpha text.\n")
                      (list plain "More.\n"))))
    (should (equal (mapcar (lambda (case) (apply #'techo-note-test-written case)) cases)
                   (make-list 6 'local-anchor-lost)))
    (should (equal (mapcar (lambda (case) (techo-note-test-written (car case) (cadr case) t)) cases)
                   (make-list 6 'local-anchor-lost)))
    (should (equal (techo-note-test-written clocked "* A\nw\nx\ny\nz\n")
                   (techo-note-test-note (concat "* A\nw\nx\n" techo-note-test-clock "y\nz\n"))))))

(ert-deftest techo-note-test-local-text-after-incoming-planning-and-drawer ()
  "A run at a heading's log position goes after its new planning line and drawer.
So Org still reads them as the heading's (review round 2, f06)."
  (let* ((old (techo-note-test-note (concat "* Sub\n" techo-note-test-logbook "Sub text.\n")))
         (meta (concat "* Sub\nSCHEDULED: <2026-12-03 Thu>\n:PROPERTIES:\n"
                       ":CUSTOM_ID: sub\n:END:\n"))
         (written (techo-note-test-written old (concat meta "Sub text.\n"))))
    (should (equal written (techo-note-test-note (concat meta techo-note-test-logbook "Sub text.\n"))))
    (with-temp-buffer
      (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
      (insert written)
      (goto-char (point-min))
      (re-search-forward "^\\* Sub")
      (should (equal (list (org-entry-get nil "SCHEDULED") (org-entry-get nil "CUSTOM_ID"))
                     '("<2026-12-03 Thu>" "sub"))))))

(ert-deftest techo-note-test-local-text-last-with-no-final-newline ()
  "A last line of local text with no newline takes the server's body all the same.
The clock gets its newline when a body line comes after it.  The
prototype refuses this write: the clock and the next line join."
  (let ((text (techo-note-test-note
               (concat "Prose.\n" (string-remove-suffix "\n" techo-note-test-clock)))))
    (should (equal (techo-note-test-written text "Prose.\nMore.\n")
                   (techo-note-test-note (concat "Prose.\n" techo-note-test-clock "More.\n"))))
    (should (eq (techo-note-test-written text "Prose.\nMore.\n" t) 'unrepresentable))))

(ert-deftest techo-note-test-local-text-past-the-bound-is-unrepresentable ()
  "Anchors past `techo-note-merge-cells' cells refuse the write: `unrepresentable'.
Their two line matches each need a table of the old body's lines
against the new's, once the lines common at either end are taken out.
Up to the bound the body is written; past it, refused, the detail
`:too-large'.  A Note with no local text needs no anchors, and takes a
body whatever its size."
  (let* ((old (mapconcat (lambda (n) (format "b%d\n" n)) (number-sequence 1 9) ""))
         (new (mapconcat (lambda (n) (format "r%d\n" n)) (number-sequence 1 9) ""))
         (logged (techo-note-test-note (concat "* H\n" techo-note-test-logbook old)))
         (plain (techo-note-test-note (concat "* H\n" old)))
         ;; Nine old lines against nine new, after the heading: (9 + 1) * (9 + 1).
         (body (concat "* H\n" new)))
    (let ((techo-note-merge-cells 100))
      (should (equal (techo-note-test-written logged body)
                     (techo-note-test-note (concat "* H\n" techo-note-test-logbook new)))))
    (let ((techo-note-merge-cells 99))
      (should (equal (techo-note-inject logged (plist-put (copy-sequence
                                                          (plist-get (techo-note-project logged)
                                                                     :value))
                                                         :body body))
                     '(:refused unrepresentable :detail :too-large)))
      (should (equal (techo-note-test-written plain body) (techo-note-test-note body))))))

;;;; Local-only text in Org's own hands, C2 (slice M3c1)

(defun techo-note-test-org-logs (text heading note &optional purpose state previous)
  "Return TEXT, a Note's, with NOTE logged under HEADING by Org itself.
Org's own `org-store-log-note', as `org-add-note' ends, for PURPOSE,
`note' by default, from the state PREVIOUS to STATE; Org's settings
as they are bound."
  (with-temp-buffer
    (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
    (insert text)
    (goto-char (point-min))
    (re-search-forward (concat "^" (regexp-quote heading) "$"))
    (beginning-of-line)
    (let ((org-log-note-marker (point-marker))
          (org-log-note-purpose (or purpose 'note))
          (org-log-note-state state)
          (org-log-note-previous-state previous)
          (org-log-note-effective-time (encode-time '(0 0 12 1 12 2026 nil nil 0)))
          (org-log-note-window-configuration (current-window-configuration))
          (org-log-note-return-to (point-marker))
          (org-log-post-message nil)
          (org-note-abort nil)
          (inhibit-message t))
      (with-current-buffer (generate-new-buffer " *techo-note-test-note*")
        (insert note)
        ;; It takes the note from the current buffer, and kills it.
        (org-store-log-note)))
    (buffer-string)))

(ert-deftest techo-note-test-a-clocktable-is-local ()
  "A clocktable dynamic block, as Org writes one, is local-only text (C2).
Its sums are this device's clocks.  It stays where it is through a
body of the server's and is never sent; a body holding one is
refused, `body-local-syntax'.  Only Org's own block name makes one."
  (require 'org-clock)
  (let* ((plain (techo-note-test-note
                 (concat "* Meeting\n" techo-note-test-logbook "Agenda.\n* Report\n"
                         "#+BEGIN: clocktable :scope file :maxlevel 2\n#+END:\nAfter.\n")))
         (text (with-temp-buffer
                 (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
                 (insert plain)
                 (goto-char (point-min))
                 (re-search-forward "^#\\+BEGIN: clocktable")
                 (beginning-of-line)
                 (let ((inhibit-message t)) (org-update-dblock))
                 (buffer-string)))
         (table (and (string-match "^#\\+BEGIN: clocktable.*\n\\(?:.*\n\\)*?#\\+END:\n" text)
                     (match-string 0 text))))
    ;; Org wrote its sums into the block.
    (should (string-match-p "^| Meeting +| 1:00 +|$" table))
    (should (equal (techo-note-test-body text) "* Meeting\nAgenda.\n* Report\nAfter.\n"))
    (should (equal (techo-note-test-local text)
                   (list (list techo-note-test-logbook "* Meeting") (list table "* Report"))))
    (should (equal (techo-note-test-written text "* Meeting\nAgenda.\n* Report\nAfter, edited.\n")
                   (string-replace "After.\n" "After, edited.\n" text)))
    (should (eq (techo-note-test-written text (concat "* Meeting\nAgenda.\n* Report\n" table))
                'body-local-syntax))
    (let ((other "#+BEGIN: CLOCKTABLE\nx\n#+END:\n"))
      (should (equal (techo-note-test-body (techo-note-test-note other)) other)))))

(ert-deftest techo-note-test-the-log-drawer-is-local ()
  "The drawer Org logs into is local-only text, LOGBOOK or another (C2).
The one the variable `org-log-into-drawer' names, and the one the Note's own
LOG_INTO_DRAWER property names, in any case: a note Org itself logs
into either stays out of the body.  The property's \"t\" names
LOGBOOK, and its \"nil\" none.  Without the setting, such a drawer is
the person's own text, sent.  A heading's LOG_INTO_DRAWER in the body
is not read: only the Note's own drawer names one."
  (let* ((base (techo-note-test-note "* H\nProse.\n"))
         (notes (let ((org-log-into-drawer "NOTES"))
                  (techo-note-test-org-logs base "* H" "a remark")))
         (journal (techo-note-test-org-logs
                   (techo-note-test-note "* H\nProse.\n" ":LOG_INTO_DRAWER: Journal")
                   "* H" "a remark")))
    ;; Org logged each note into its drawer.
    (should (string-search "\n* H\n:NOTES:\n- Note taken on " notes))
    (should (string-search "\n* H\n:Journal:\n- Note taken on " journal))
    (let ((org-log-into-drawer "NOTES"))
      (should (equal (techo-note-test-body notes) "* H\nProse.\n")))
    (should (equal (techo-note-test-body journal) "* H\nProse.\n"))
    (should (equal (techo-note-test-body notes) (substring notes (length (techo-note-test-note "")))))
    (should (equal (mapcar (lambda (value)
                             (techo-note-test-body
                              (techo-note-test-note "* H\n:T:\nx\n:END:\n:NIL:\ny\n:END:\n"
                                                    (concat ":LOG_INTO_DRAWER: " value))))
                           '("t" "nil"))
                   (make-list 2 "* H\n:T:\nx\n:END:\n:NIL:\ny\n:END:\n")))
    (let ((own "* H\n:PROPERTIES:\n:LOG_INTO_DRAWER: Diary\n:END:\n:Diary:\nx\n:END:\n"))
      (should (equal (techo-note-test-body (techo-note-test-note own)) own)))))

(ert-deftest techo-note-test-the-person-s-note-headings-are-local ()
  "A note under the person's own `org-log-note-headings' is local-only text (C2).
As Org itself logs one, a state change's too; a note under Org's own
headings stays local all the same.  Away from a heading's log
position, or under Org's headings alone, the person's is prose."
  (let* ((org-log-note-headings '((note . "Remark by %U on %t") (state . "Went %s from %S at %t")))
         (user-full-name "Maya Chen")
         (base (techo-note-test-note "* H\nProse.\n"))
         (remark (techo-note-test-org-logs base "* H" "a remark"))
         (went (techo-note-test-org-logs base "* H" "" 'state "DONE" "TODO"))
         (lines (lambda (text) (substring text (+ 4 (length (techo-note-test-note ""))) -7))))
    ;; Org logged each under the person's headings.
    (should (string-prefix-p "- Remark by Maya Chen on [2026-12-01 " (funcall lines remark)))
    (should (string-prefix-p "- Went \"DONE\" from \"TODO\" at [2026-12-01 " (funcall lines went)))
    (should (equal (mapcar #'techo-note-test-body (list remark went))
                   '("* H\nProse.\n" "* H\nProse.\n")))
    (should (equal (techo-note-test-local remark) (list (list (funcall lines remark) "* H"))))
    (should (equal (techo-note-test-body
                    (techo-note-test-note
                     "* H\n- Note taken on [2026-12-01 Tue 10:00] \\\\\n  still Org's\nProse.\n"))
                   "* H\nProse.\n"))
    (should (equal (techo-note-test-body (techo-note-test-note (funcall lines remark)))
                   (funcall lines remark)))
    (let ((org-log-note-headings (default-toplevel-value 'org-log-note-headings)))
      (should (equal (techo-note-test-body remark)
                     (substring remark (length (techo-note-test-note ""))))))))

(defun techo-note-test-org-clocks (text heading)
  "Return TEXT, a Note's, after Org itself clocks in and out under HEADING.
Org's settings as they are bound."
  (with-temp-buffer
    (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
    (insert text)
    (goto-char (point-min))
    (re-search-forward (concat "^" (regexp-quote heading) "$"))
    (beginning-of-line)
    (let ((inhibit-message t))
      (org-clock-in)
      (org-clock-out))
    (buffer-string)))

(ert-deftest techo-note-test-the-clock-drawer-is-local ()
  "The drawer Org clocks into is local-only text, as the log drawer is (C2).
The one the variable `org-clock-into-drawer' names, when a string,
and the one the Note's own CLOCK_INTO_DRAWER property names: a clock
Org itself puts in either stays out of the body, its drawer's lines
too.  The setting t, or a number, has Org clock into the log drawer,
LOGBOOK or the one variable `org-log-into-drawer' names, local
already; so does the property's \"t\".  A number in the property is no
drawer's name."
  (let* ((base (techo-note-test-note "* H\nProse.\n"))
         (named (let ((org-clock-into-drawer "CLOCKING"))
                  (techo-note-test-org-clocks base "* H")))
         (own (techo-note-test-org-clocks
               (techo-note-test-note "* H\nProse.\n" ":CLOCK_INTO_DRAWER: Timesheet") "* H"))
         (logged (let ((org-clock-into-drawer t) (org-log-into-drawer "NOTES"))
                   (techo-note-test-org-clocks base "* H")))
         (counted (let ((org-clock-into-drawer 1) (org-log-into-drawer "NOTES"))
                    (techo-note-test-org-clocks (techo-note-test-org-clocks base "* H") "* H")))
         (told (techo-note-test-org-clocks
                (techo-note-test-note "* H\nProse.\n" ":CLOCK_INTO_DRAWER: t"
                                      ":LOG_INTO_DRAWER: Journal")
                "* H")))
    ;; Org clocked into each drawer.
    (should (string-search "\n* H\n:CLOCKING:\nCLOCK: [" named))
    (should (string-search "\n* H\n:Timesheet:\nCLOCK: [" own))
    (should (string-search "\n* H\n:NOTES:\nCLOCK: [" logged))
    (should (string-search "\n* H\n:NOTES:\nCLOCK: [" counted))
    (should (string-search "\n* H\n:Journal:\nCLOCK: [" told))
    (let ((org-clock-into-drawer "CLOCKING"))
      (should (equal (techo-note-test-body named) "* H\nProse.\n")))
    (should (equal (techo-note-test-body own) "* H\nProse.\n"))
    (let ((org-log-into-drawer "NOTES"))
      (should (equal (mapcar #'techo-note-test-body (list logged counted))
                     '("* H\nProse.\n" "* H\nProse.\n"))))
    (should (equal (techo-note-test-body told) "* H\nProse.\n"))
    ;; Without the setting, a CLOCKING drawer is the person's own text,
    ;; its clock alone local.
    (should (equal (techo-note-test-body named) "* H\n:CLOCKING:\n:END:\nProse.\n"))
    (let ((counting "* H\n:3:\nx\n:END:\n"))
      (should (equal (techo-note-test-body (techo-note-test-note counting ":CLOCK_INTO_DRAWER: 3"))
                     counting)))))

(defun techo-note-test-in-a-fresh-emacs (form)
  "Return what FORM gives in a fresh Emacs, which is to load techo-note.el alone.
The person's variable `org-clock-into-drawer' is \"CLOCKING\", set by Customize
before anything of Org loads, as an init file sets it: it waits for
the variable's `defcustom'.  This suite loads org-clock itself, so
only another Emacs can show what techo-note.el loads."
  (with-temp-buffer
    (let ((status (call-process
                   (expand-file-name invocation-name invocation-directory) nil (list t nil) nil
                   "-Q" "--batch"
                   "--eval" "(custom-set-variables '(org-clock-into-drawer \"CLOCKING\"))"
                   "-l" (expand-file-name "../techo-note.el" techo-note-test-directory)
                   "--eval" (format "(prin1 %S)" form))))
      (should (equal (list status (buffer-string)) (list 0 (buffer-string))))
      (car (read-from-string (buffer-string))))))

(ert-deftest techo-note-test-a-clock-drawer-set-before-org-clock-is-local ()
  "The person's clock drawer is local however techo-note.el is loaded.
Set by Customize before Org, the variable `org-clock-into-drawer' waits for
org-clock's `defcustom': techo-note.el loads it, so the drawer's lines
are no part of the body, sent, and a body of the server's keeps them,
clock or none (M3c1's second review)."
  (let* ((kept (techo-note-test-note "* apples\n:CLOCKING:\nto bill: 2h, Acme\n:END:\n* pears\n"))
         (clocked (techo-note-test-note
                   (concat "* apples\n:CLOCKING:\n"
                           "CLOCK: [2026-12-01 Tue 12:00]--[2026-12-01 Tue 12:30] =>  0:30\n"
                           ":END:\n* pears, mine\n")))
         (read (techo-note-test-in-a-fresh-emacs
                `(list (plist-get (plist-get (techo-note-project ,kept) :value) :body)
                       (plist-get (plist-get (techo-note-project ,clocked) :value) :body)
                       (plist-get (techo-note-inject
                                   ,kept (plist-put (plist-get (techo-note-project ,kept) :value)
                                                    :body "* apples\n* pears\n* plums\n"))
                                  :text)))))
    (should (equal read (list "* apples\n* pears\n" "* apples\n* pears, mine\n"
                              (concat kept "* plums\n"))))))

(ert-deftest techo-note-test-a-note-logged-with-two-spaces-is-local ()
  "A note Org itself logs is local whatever blanks follow its bullet.
With `org-list-two-spaces-after-bullet-regexp' matching \"-\", Org
writes \"-  Note taken on\"."
  (let* ((org-list-two-spaces-after-bullet-regexp "-")
         (noted (techo-note-test-org-logs (techo-note-test-note "* H\nProse.\n") "* H" "a remark")))
    (should (string-search "\n* H\n-  Note taken on [2026-12-01 " noted))
    (should (equal (techo-note-test-body noted) "* H\nProse.\n"))))

;;;; A seeded fuzz with Org as the oracle, the local half (slice M3c1)

(defconst techo-note-test-fuzz-lines
  ["Prose." "" "* H" "** H2" "*bold*" "#+begin_src" "#+end_src" "#+begin_example" "#+end_example"
   "#+begin_quote" "#+end_quote" ":LOGBOOK:" ":END:" ":PROPERTIES:" ":ID: x" ":NOTES:"
   "CLOCK: [2026-12-01 Tue 10:00]--[2026-12-01 Tue 11:00] =>  1:00" "CLOCK: =>  1:00"
   "- State \"DONE\"       from \"TODO\"       [2026-12-01 Tue 10:00]"
   "- Note taken on [2026-12-01 Tue 10:00] \\\\" "  indented" "SCHEDULED: <2026-12-01 Tue>"
   "- item" "\\begin{equation}" "\\end{equation}" ": fixed" "# comment" "#+begin_verse" "#+end_verse"
   "  :LOGBOOK:" "  :END:" "  CLOCK: [2026-12-01 Tue 12:00]"
   "#+BEGIN: clocktable :scope file" "#+END:" ":JOURNAL:"
   "- Remark by Maya Chen on [2026-12-01 Tue 10:00]"]
  "Lines the fuzz builds bodies from: the prototype's, and C2's local text.")

(defun techo-note-test-org-lines (text types test)
  "Return the lines of TEXT in an element of TYPES that passes TEST.
As Org's parser reads TEXT."
  (with-temp-buffer
    (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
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

(defun techo-note-test-org-local-lines (text)
  "Return the lines of TEXT that are a clock, a log drawer or a clocktable to Org.
The log drawers are LOGBOOK and JOURNAL, the fuzz's variable
`org-log-into-drawer'."
  (techo-note-test-org-lines
   text '(clock drawer dynamic-block)
   (lambda (e)
     (pcase (org-element-type e)
       ('clock t)
       ('drawer (member (upcase (org-element-property :drawer-name e)) '("LOGBOOK" "JOURNAL")))
       (_ (equal (org-element-property :block-name e) "clocktable"))))))

(defun techo-note-test-org-note-lines (text)
  "Return the lines of TEXT in a note at a heading's log position, by Org.
An item whose first line is a note's, under Org's headings or the
fuzz's own, written out here, not taken from the port; at the log
position, as Org's parser places the heading's section: after its
planning line and property drawer, through clocks, LOGBOOK and JOURNAL
drawers and notes, up to the first other element.  A note anywhere
else is prose (M3c1's review, F9)."
  (with-temp-buffer
    (let ((org-inhibit-startup t)) (delay-mode-hooks (org-mode)))
    (insert text)
    (let ((note-re (concat "\\`[ \t]*- \\(?:State +\\(?:\"[^\"\n]*\" +\\)?from \\|Note taken on \\["
                           "\\|CLOSING NOTE \\[\\|Rescheduled from \"\\|Not scheduled, was \""
                           "\\|New deadline from \"\\|Removed deadline, was \"\\|Refiled on \\["
                           "\\|Remark by \\)"))
          (lines nil))
      (cl-labels ((at (pos) (line-number-at-pos pos))
                  (first-line (e) (buffer-substring (org-element-property :begin e)
                                                    (save-excursion
                                                      (goto-char (org-element-property :begin e))
                                                      (line-end-position))))
                  (keep (e) (let ((last (save-excursion
                                          (goto-char (org-element-property :end e))
                                          (skip-chars-backward " \t\n")
                                          (at (point)))))
                              (cl-loop for i from (at (org-element-property :begin e)) to last
                                       do (push i lines)))))
        (org-element-map (org-element-parse-buffer) 'headline
          (lambda (headline)
            (let ((section (car (org-element-contents headline))) (open t))
              (when (eq (org-element-type section) 'section)
                (dolist (child (org-element-contents section))
                  (when open
                    (pcase (org-element-type child)
                      ((or 'planning 'property-drawer 'clock) nil)
                      ('drawer (unless (member (upcase (org-element-property :drawer-name child))
                                               '("LOGBOOK" "JOURNAL"))
                                 (setq open nil)))
                      ('plain-list
                       (dolist (item (org-element-contents child))
                         (if (and open (string-match-p note-re (first-line item)))
                             (keep item)
                           (setq open nil))))
                      (_ (setq open nil))))))))))
      (sort (delete-dups lines) #'<))))

(defun techo-note-test-port-local-lines (text)
  "Return the lines of TEXT, a Note's, local in the port's reading, from line 1."
  (let* ((doc (techo-note--parse text))
         (line (+ (length (plist-get doc :head))
                  (length (techo-note--lines (techo-note--drawer-render (plist-get doc :drawer))))))
         lines)
    (dolist (element (plist-get doc :elements))
      (setq line (1+ line))
      (when (eq (car element) 'local) (push line lines)))
    (nreverse lines)))

(defun techo-note-test-org-disagrees (text)
  "Return how the port's local lines in TEXT disagree with Org's reading, or nil.
Every line Org reads as a clock, a log drawer or a clocktable is local;
every local line is one of those or in a note at a heading's log position."
  (let ((org (techo-note-test-org-local-lines text))
        (mine (techo-note-test-port-local-lines text)))
    (cond ((not (cl-subsetp org mine)) (list 'local-text-sent (cl-set-difference org mine)))
          ((not (cl-subsetp (cl-set-difference mine org) (techo-note-test-org-note-lines text)))
           (list 'prose-held-local
                 (cl-set-difference (cl-set-difference mine org)
                                    (techo-note-test-org-note-lines text)))))))

(defun techo-note-test-fuzz-body ()
  "Return a random body of one to six lines from `techo-note-test-fuzz-lines'."
  (mapconcat (lambda (_) (concat (aref techo-note-test-fuzz-lines
                                       (random (length techo-note-test-fuzz-lines)))
                                 "\n"))
             (number-sequence 1 (1+ (random 6))) ""))

(ert-deftest techo-note-test-fuzz-agrees-with-org ()
  "Random bodies, Org's parser the oracle: what is local, law 2, and every write.
With C2's settings: a JOURNAL drawer Org logs into, and the person's
own note heading.  150 Notes read: every line Org reads as local is
local, every local line is that or a note, and the Note's own value
written back changes nothing.  Then 100 bodies of the server's,
lines added before or after a Note's body, which has local text at
its top and under two headings: each written text agrees with Org the
same way, and its local text is the same runs under the same headings."
  (random "techo-note-fuzz")
  (let ((org-log-into-drawer "JOURNAL")
        (org-log-note-headings (cons '(note . "Remark by %U on %t")
                                     (default-toplevel-value 'org-log-note-headings)))
        (bad nil) (written 0)
        (old (techo-note-test-note (concat "Prose.\n" techo-note-test-logbook "More.\n* H\n"
                                           techo-note-test-logbook "Under H.\n* G\nx\n"
                                           techo-note-test-clock "y\n"))))
    (dotimes (_ 150)
      (let* ((text (techo-note-test-note (techo-note-test-fuzz-body)))
             (result (techo-note-project text)))
        (unless (plist-get result :refused)
          (when (techo-note-test-org-disagrees text)
            (push (list (techo-note-test-org-disagrees text) text) bad))
          (unless (equal (techo-note-inject text (plist-get result :value)) (list :text text))
            (push (list 'law-2 text) bad)))))
    (dotimes (_ 100)
      (let* ((body (techo-note-test-body old))
             (new (if (zerop (random 2)) (concat body (techo-note-test-fuzz-body))
                    (concat (techo-note-test-fuzz-body) body)))
             (text (techo-note-test-written old new)))
        (when (stringp text)
          (setq written (1+ written))
          (when (techo-note-test-org-disagrees text)
            (push (list (techo-note-test-org-disagrees text) text) bad))
          (unless (equal (techo-note-test-local text) (techo-note-test-local old))
            (push (list 'local-text-changed text) bad)))))
    (should (equal bad nil))
    ;; Not a fuzz of refusals: most bodies are written.
    (should (> written 30))))

(ert-deftest techo-note-test-decodes-strict-utf-8 ()
  "A managed file is UTF-8 with Unix line ends, no BOM and no NUL."
  (should (equal (techo-note-decode (encode-coding-string "日本\n" 'utf-8))
                 '(:text "日本\n")))
  (should (equal (mapcar (lambda (bytes)
                           (plist-get (techo-note-decode bytes) :detail))
                         (list (concat "\357\273\277" "x\n") "\377x\n" "a\0b\n"
                               "a\r\nb\r\n" "a\rb"))
                 '(bom not-utf-8 nul crlf cr))))

(defmacro techo-note-test-in-directory (&rest body)
  "Run BODY with `default-directory' a new temporary directory, then remove it."
  (declare (indent 0) (debug t))
  `(let
       ((default-directory
         (file-name-as-directory (make-temp-file "techo-note-test" t))))
     (unwind-protect (progn ,@body)
       (delete-directory default-directory t))))

(ert-deftest techo-note-test-reads-a-file-and-refuses-a-cookie ()
  "The read gives the text, its hash and its attributes; a Latin-1 cookie refuses."
  (techo-note-test-in-directory
   (with-temp-file "a.org" (set-buffer-multibyte nil)
                   (insert (encode-coding-string "é\n" 'utf-8)))
   (let ((read (techo-note-read "a.org")))
     (should (equal (plist-get read :text) "é\n"))
     (should (equal (plist-get read :hash)
                    (secure-hash 'sha256 (encode-coding-string "é\n" 'utf-8))))
     (should (techo-note-same-version-p (plist-get read :attributes)
                                        (file-attributes "a.org"))))
    (with-temp-file "b.org" (insert "# -*- coding: latin-1 -*-\nx\n"))
    (should (eq (plist-get (techo-note-read "b.org") :detail) 'coding-cookie))))

(ert-deftest techo-note-test-writes-exact-bytes-with-no-hook ()
  "The worker's write: exact UTF-8 bytes, the mode kept, no hook, the directory synced."
  (techo-note-test-in-directory
   (with-temp-file "n.org" (insert "old\n"))
   (set-file-modes "n.org" #o640)
   (let* ((synced nil) (hooked nil)
          (techo-note-sync-function (lambda (paths) (setq synced paths)))
          (before-save-hook (list (lambda () (setq hooked t))))
          (write-file-functions (list (lambda () (setq hooked t) nil)))
          (receipt (techo-note-write "n.org" "日本\nno newline at end")))
     (should (equal (with-temp-buffer (set-buffer-multibyte nil)
                                      (insert-file-contents-literally "n.org")
                                      (buffer-string))
                    (encode-coding-string "日本\nno newline at end" 'utf-8)))
     (should (= (file-modes "n.org") #o640))
     (should-not hooked)
     (should (equal synced
                    (list
                     (file-name-as-directory
                      (file-truename default-directory)))))
     (should (equal (plist-get receipt :hash)
                    (secure-hash 'sha256
                                 (encode-coding-string "日本\nno newline at end"
                                                       'utf-8))))
     (should (equal (directory-files "." nil "\\`[^.]\\|\\`\\.[^.]")
                    '("n.org"))))))

(defconst techo-note-test-scripts
  (concat "café 日本語 " (string #x1F600) " e" (string #x301))
  "Latin, CJK, an emoji and a combining sequence.")

(ert-deftest techo-note-test-holds-every-script ()
  "Text in every script projects and injects as the prototype does, byte for byte."
  (techo-note-test-in-directory
    (let* ((text (concat (techo-note-test-drawer ":TECHO_TAGS: [\"日本\"]")
                         "#+title: " techo-note-test-scripts "\n"
                         "* " techo-note-test-scripts "\n"))
           (value (list :id "019ae000-0000-7000-8000-000000000002" :kind "note"
                        :title (concat "Z " techo-note-test-scripts)
                        :body (concat techo-note-test-scripts "\n* "
                                      techo-note-test-scripts "\n")
                        :content-type :keep :tags ["日本" "café"] :props nil))
           (ours (techo-note-inject text value))
           (techo-note-sync-function #'ignore))
      (should (equal (plist-get (techo-note-project text) :value)
                     (techo-note-test-pick (plist-get (techo-body-project text) :value))))
      (should (equal ours (techo-body-inject text value)))
      (techo-note-write "n.org" (plist-get ours :text))
      (should (equal (with-temp-buffer (set-buffer-multibyte nil)
                                       (insert-file-contents-literally "n.org")
                                       (buffer-string))
                     (encode-coding-string (plist-get ours :text) 'utf-8)))
      (should (equal (plist-get (techo-note-read "n.org") :text)
                     (plist-get ours :text))))))

(ert-deftest techo-note-test-a-failed-sync-says-the-file-is-replaced ()
  "A directory sync that fails after the rename says the file is replaced.
The file holds the text, and the signal carries the receipt."
  (techo-note-test-in-directory
    (with-temp-file "n.org" (insert "old\n"))
    (let* ((techo-note-sync-function
            (lambda (_) (signal 'techo-note-write-failed '(sync))))
           (problem (condition-case problem (techo-note-write "n.org" "new\n")
                      (techo-note-not-synced problem))))
      (should (eq (car problem) 'techo-note-not-synced))
      (should (equal (plist-get (nth 2 problem) :hash)
                     (secure-hash 'sha256 "new\n")))
      (should (equal (with-temp-buffer (insert-file-contents "n.org") (buffer-string))
                     "new\n")))))

(ert-deftest techo-note-test-a-sync-program-that-exits-non-zero-has-failed ()
  "The directory sync's own `sync' program exiting 1 is a failed sync.
A fake `sync' first on the variable `exec-path', and the real sync
function: the write says the file is replaced, not synced."
  (techo-note-test-in-directory
    (make-directory "bin")
    (with-temp-file "bin/sync" (insert "#!" (executable-find "sh") "\nexit 1\n"))
    (set-file-modes "bin/sync" #o700)
    (with-temp-file "n.org" (insert "old\n"))
    (let ((exec-path (list (expand-file-name "bin")))
          (techo-note-sync-function #'techo-note--sync))
      (should (equal (condition-case problem
                         (progn (techo-note-write "n.org" "new\n") 'synced)
                       (techo-note-not-synced
                        (let ((sync (nth 3 problem)))
                          (list (car sync) (nth 1 sync) (nth 3 sync)))))
                     '(techo-note-write-failed sync 1))))))

(ert-deftest techo-note-test-write-refuses-a-file-changed-since-the-read ()
  "Another program's write between the read and the rename is kept, and the write stops."
  (techo-note-test-in-directory
   (with-temp-file "n.org" (insert "mine\n"))
   (let ((techo-note-sync-function #'ignore)
         (read (techo-note-read "n.org")))
     (with-temp-file "other.org" (insert "theirs\n"))
     (rename-file "other.org" "n.org" t)
     (should (eq (car (should-error (techo-note-write "n.org" "new\n"
                                                      (plist-get read
                                                                 :attributes))
                                    :type 'techo-note-changed-underneath))
                 'techo-note-changed-underneath))
     (should (equal (with-temp-buffer (insert-file-contents "n.org")
                                      (buffer-string)) "theirs\n"))
     (should (equal (directory-files "." nil "\\`[^.]\\|\\`\\.[^.]")
                    '("n.org"))))))

;;;; The move to and from a local trash (slice M2d1)

(ert-deftest techo-note-test-move-renames-and-syncs-the-directory ()
  "The move gives the file its new name, keeps it whole, and syncs the directory.
One file, its inode, bytes and mode kept, under the new name only; no
hook runs."
  (techo-note-test-in-directory
    (with-temp-file "n.org" (set-buffer-multibyte nil)
                    (insert (encode-coding-string "日本\n" 'utf-8)))
    (set-file-modes "n.org" #o640)
    (let* ((synced nil) (hooked nil)
           (identity (file-attribute-file-identifier (file-attributes "n.org")))
           (techo-note-sync-function (lambda (paths) (push paths synced)))
           (write-file-functions (list (lambda () (setq hooked t) nil))))
      (techo-note-move (expand-file-name "n.org") (expand-file-name "n.org_trash"))
      (let ((attributes (file-attributes "n.org_trash")))
        (should (equal (list (file-exists-p "n.org") (techo-note-test-bytes "n.org_trash")
                             (file-attribute-file-identifier attributes)
                             (file-attribute-link-number attributes)
                             (file-modes "n.org_trash") hooked synced)
                       (list nil "日本\n" identity 1 #o640 nil
                             (list (list (file-name-as-directory
                                          (expand-file-name default-directory)))))))))))

(ert-deftest techo-note-test-move-never-clobbers ()
  "A file, or a dangling link, at the new name refuses the move; nothing changes.
Also one another program makes there after the name was judged free:
the refusal is the link's own, not a check before it."
  (dolist (there '(file link raced))
    (techo-note-test-in-directory
      (write-region "mine\n" nil "n.org" nil 'silent)
      (pcase there
        ('file (write-region "theirs\n" nil "n.org_trash" nil 'silent))
        ('link (make-symbolic-link "nowhere" "n.org_trash")))
      (let* ((synced nil) (techo-note-sync-function (lambda (paths) (push paths synced)))
             (link (symbol-function 'add-name-to-file)))
        (cl-letf (((symbol-function 'add-name-to-file)
                   (lambda (&rest args)
                     ;; Made just before the link: no check could see it.
                     (when (eq there 'raced)
                       (write-region "theirs\n" nil "n.org_trash" nil 'silent))
                     (apply link args))))
          (should (eq (car (should-error (techo-note-move (expand-file-name "n.org")
                                                          (expand-file-name "n.org_trash"))
                                         :type 'file-already-exists))
                      'file-already-exists)))
        (should (equal (list there (techo-note-test-bytes "n.org")
                             (if (eq there 'link) (file-symlink-p "n.org_trash")
                               (techo-note-test-bytes "n.org_trash"))
                             (file-attribute-link-number (file-attributes "n.org")) synced)
                       (list there "mine\n" (if (eq there 'link) "nowhere" "theirs\n")
                             1 nil)))))))

(ert-deftest techo-note-test-move-never-unlinks-a-file-put-at-the-old-name ()
  "A file another program puts at the old name between its two steps keeps it.
The move signals `techo-note-move-raced': the other file keeps the old
name, the moved file the new one, and nothing is synced."
  (techo-note-test-in-directory
    (write-region "mine\n" nil "n.org" nil 'silent)
    (let* ((synced nil) (techo-note-sync-function (lambda (paths) (push paths synced)))
           (link (symbol-function 'add-name-to-file)))
      (cl-letf (((symbol-function 'add-name-to-file)
                 (lambda (&rest args)
                   (apply link args)
                   (write-region "theirs\n" nil "n.org.new" nil 'silent)
                   (rename-file "n.org.new" "n.org" t))))
        (should (eq (car (should-error (techo-note-move (expand-file-name "n.org")
                                                        (expand-file-name "n.org_trash"))
                                       :type 'techo-note-move-raced))
                    'techo-note-move-raced)))
      (should (equal (list (techo-note-test-bytes "n.org") (techo-note-test-bytes "n.org_trash")
                           synced)
                     '("theirs\n" "mine\n" nil))))))

(ert-deftest techo-note-test-move-inside-a-write-is-refused ()
  "A move begun inside a worker's write is refused, and touches nothing.
So is a write begun inside a move.  Here the outer one's directory sync
starts the inner one."
  (techo-note-test-in-directory
    (write-region "a\n" nil "a.org" nil 'silent)
    (write-region "b\n" nil "b.org" nil 'silent)
    (let* ((techo-note-sync-function
            (lambda (_) (techo-note-move (expand-file-name "b.org") (expand-file-name "b.org_trash"))))
           (problem (condition-case problem (techo-note-write "a.org" "outer\n")
                      (techo-note-not-synced problem))))
      (should (equal (list (car problem) (car (nth 3 problem)) (file-exists-p "b.org")
                           (file-exists-p "b.org_trash"))
                     (list 'techo-note-not-synced 'techo-note-reentered t nil))))
    (let* ((techo-note-sync-function (lambda (_) (techo-note-write "b.org" "inner\n")))
           (problem (condition-case problem
                        (techo-note-move (expand-file-name "a.org") (expand-file-name "a.org_trash"))
                      (techo-note-not-synced problem))))
      (should (equal (list (car problem) (car (nth 3 problem)) (techo-note-test-bytes "b.org")
                           (file-exists-p "a.org") (file-exists-p "a.org_trash"))
                     (list 'techo-note-not-synced 'techo-note-reentered "b\n" nil t))))))

(ert-deftest techo-note-test-a-failed-sync-after-the-move-signals-moved ()
  "A directory sync that fails after the move says the file has its new name.
The signal carries both names and the sync's failure."
  (techo-note-test-in-directory
    (write-region "x\n" nil "n.org" nil 'silent)
    (let* ((techo-note-sync-function (lambda (_) (signal 'techo-note-write-failed '(sync))))
           (from (expand-file-name "n.org")) (to (expand-file-name "n.org_trash"))
           (problem (condition-case problem (progn (techo-note-move from to) 'synced)
                      (techo-note-not-synced problem))))
      (should (equal (list problem (file-exists-p "n.org") (techo-note-test-bytes "n.org_trash"))
                     (list (list 'techo-note-not-synced from to '(techo-note-write-failed sync))
                           nil "x\n"))))))

;;;; The create of a restore (slice M2d2)

(defun techo-note-test-names ()
  "Return the names in the current directory, dot files too, sorted."
  (directory-files "." nil "\\`[^.]\\|\\`\\.[^.]"))

(ert-deftest techo-note-test-create-makes-the-file-and-syncs-the-directory ()
  "The create makes the file: exact bytes, one name, a new file's mode, no hook.
The temporary file is gone, and the directory is synced."
  (techo-note-test-in-directory
    (let* ((synced nil) (hooked nil)
           (techo-note-sync-function (lambda (paths) (push paths synced)))
           (write-file-functions (list (lambda () (setq hooked t) nil)))
           (receipt (with-file-modes #o755
                      (techo-note-create (expand-file-name "n.org") "日本\nno newline"))))
      (should (equal (list (techo-note-test-bytes "n.org") (techo-note-test-names)
                           (file-attribute-link-number (file-attributes "n.org"))
                           (file-modes "n.org") hooked synced (plist-get receipt :hash))
                     (list "日本\nno newline" '("n.org") 1 #o644 nil
                           (list (list (file-name-as-directory (expand-file-name default-directory))))
                           (secure-hash 'sha256 (encode-coding-string "日本\nno newline"
                                                                      'utf-8))))))))

(ert-deftest techo-note-test-create-never-replaces ()
  "A file, or a dangling link, at the name refuses the create; nothing changes.
Also one another program makes there after the name was judged free:
the refusal is the link's own, not a check before it.  No temporary
file is left, and nothing is synced."
  (dolist (there '(file link raced))
    (techo-note-test-in-directory
      (pcase there
        ('file (write-region "theirs\n" nil "n.org" nil 'silent))
        ('link (make-symbolic-link "nowhere" "n.org")))
      (let* ((synced nil) (techo-note-sync-function (lambda (paths) (push paths synced)))
             (link (symbol-function 'add-name-to-file)))
        (cl-letf (((symbol-function 'add-name-to-file)
                   (lambda (&rest args)
                     ;; Made just before the link: no check could see it.
                     (when (eq there 'raced)
                       (write-region "theirs\n" nil "n.org" nil 'silent))
                     (apply link args))))
          (should (eq (car (should-error (techo-note-create (expand-file-name "n.org") "mine\n")
                                         :type 'file-already-exists))
                      'file-already-exists)))
        (should (equal (list there (if (eq there 'link) (file-symlink-p "n.org")
                                     (techo-note-test-bytes "n.org"))
                             (techo-note-test-names) synced)
                       (list there (if (eq there 'link) "nowhere" "theirs\n") '("n.org") nil)))))))

(ert-deftest techo-note-test-create-inside-a-write-is-refused ()
  "A create begun inside a worker's write is refused, and makes nothing."
  (techo-note-test-in-directory
    (write-region "a\n" nil "a.org" nil 'silent)
    (let* ((techo-note-sync-function
            (lambda (_) (techo-note-create (expand-file-name "b.org") "inner\n")))
           (problem (condition-case problem (techo-note-write "a.org" "outer\n")
                      (techo-note-not-synced problem))))
      (should (equal (list (car problem) (car (nth 3 problem)) (techo-note-test-names))
                     (list 'techo-note-not-synced 'techo-note-reentered '("a.org")))))))

(ert-deftest techo-note-test-a-failed-sync-after-the-create-signals-made ()
  "A directory sync that fails after the create says the file is made.
The signal carries its name, the receipt and the sync's failure."
  (techo-note-test-in-directory
    (let* ((techo-note-sync-function (lambda (_) (signal 'techo-note-write-failed '(sync))))
           (file (expand-file-name "n.org"))
           (problem (condition-case problem (progn (techo-note-create file "x\n") 'synced)
                      (techo-note-not-synced problem))))
      (should (equal (list (car problem) (nth 1 problem) (plist-get (nth 2 problem) :hash)
                           (nth 3 problem) (techo-note-test-bytes "n.org") (techo-note-test-names))
                     (list 'techo-note-not-synced file (secure-hash 'sha256 "x\n")
                           '(techo-note-write-failed sync) "x\n" '("n.org")))))))

(defun techo-note-test-bytes (file)
  "Return FILE's bytes decoded from UTF-8."
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (insert-file-contents-literally file)
    (decode-coding-string (buffer-string) 'utf-8)))

(ert-deftest techo-note-test-blocked-names-each-cause-in-order ()
  "A hard link, another owner, a read-only file, a read-only directory.
Each blocks the worker's write, in that order, judged on the file a
symbolic link names.  Real links and modes; the owner is stubbed
through `user-uid', since the suite cannot give a file away."
  (techo-note-test-in-directory
    (make-directory "d")
    (with-temp-file "d/n.org" (insert "x\n"))
    (make-symbolic-link (expand-file-name "d/n.org") "link.org")
    (let ((uid (user-uid)) (seen nil))
      (cl-flet ((case (name &optional other-owner)
                  (cl-letf (((symbol-function 'user-uid)
                             (lambda () (if other-owner (1+ uid) uid))))
                    (push (list name (techo-note-blocked "d/n.org")
                                (techo-note-blocked "link.org"))
                          seen))))
        (unwind-protect
            (progn
              (case 'plain)
              (add-name-to-file "d/n.org" "d/other.org")
              (case 'hard-linked)
              (case 'hard-linked-and-another-owner t)
              (delete-file "d/other.org")
              (case 'another-owner t)
              (set-file-modes "d/n.org" #o444)
              (case 'another-owner-and-read-only t)
              (case 'read-only)
              (set-file-modes "d" #o555)
              (case 'read-only-in-a-read-only-directory)
              (set-file-modes "d/n.org" #o644)
              (case 'in-a-read-only-directory))
          (set-file-modes "d" #o755)))
      (should (equal (nreverse seen)
                     '((plain nil nil)
                       (hard-linked file-hard-linked file-hard-linked)
                       (hard-linked-and-another-owner file-hard-linked
                                                      file-hard-linked)
                       (another-owner file-owner file-owner)
                       (another-owner-and-read-only file-owner file-owner)
                       (read-only file-unwritable file-unwritable)
                       (read-only-in-a-read-only-directory file-unwritable
                                                           file-unwritable)
                       (in-a-read-only-directory directory-unwritable
                                                 directory-unwritable)))))))

(ert-deftest techo-note-test-finds-a-newer-auto-save-file ()
  "An auto-save file newer than the file is found where Emacs puts it.
One older than the file, or none, is not.  With
`auto-save-file-name-transforms' sending auto-saves elsewhere, a
`#n.org#' beside the file is not the file's."
  (techo-note-test-in-directory
    (with-temp-file "n.org" (insert "x\n"))
    (let ((file (expand-file-name "n.org"))
          (time (file-attribute-modification-time (file-attributes "n.org"))))
      (cl-flet ((auto-save (name seconds)
                  (with-temp-file name (insert "unsaved\n"))
                  (set-file-times name (time-add time seconds))
                  (expand-file-name name)))
        (should-not (techo-note-newer-auto-save file))
        (auto-save "#n.org#" -10)
        (should-not (techo-note-newer-auto-save file))
        (auto-save "#n.org#" 10)
        (should (equal (techo-note-newer-auto-save file)
                       (expand-file-name "#n.org#")))
        (make-directory "saves")
        (let ((auto-save-file-name-transforms
               `((".*" ,(expand-file-name "saves/") t)))
              (elsewhere
               (concat "saves/#"
                       (subst-char-in-string ?/ ?! (string-replace "!" "!!" file))
                       "#")))
          ;; The newer #n.org# is not where Emacs looks now.
          (should-not (techo-note-newer-auto-save file))
          (auto-save elsewhere 10)
          (should (equal (techo-note-newer-auto-save file)
                         (expand-file-name elsewhere))))))))

(ert-deftest techo-note-test-finds-a-buffer-through-a-symlink ()
  "A buffer visiting the file under another name is found by truename."
  (techo-note-test-in-directory
   (with-temp-file "real.org" (insert "x\n"))
   (make-symbolic-link "real.org" "link.org")
   (let ((buffer (find-file-noselect "link.org")))
     (unwind-protect
         (progn
           (should (equal (techo-note-buffers (expand-file-name "real.org"))
                          (list buffer)))
           (should-not
            (techo-note-buffers (expand-file-name "no-such-note.org"))))
        (kill-buffer buffer)))))

(ert-deftest techo-note-test-finds-a-buffer-by-the-file-its-name-holds-now ()
  "A hard link's buffer is found; a buffer whose file is gone is not.
A buffer keeps the number of the file it visited after that file is
deleted, and the file system may give the number to a new file: the
match is on the file the buffer's name holds now."
  (techo-note-test-in-directory
   (with-temp-file "real.org" (insert "x\n"))
   (with-temp-file "gone.org" (insert "y\n"))
   (add-name-to-file "real.org" "hard.org")
   (let ((hard (find-file-noselect "hard.org"))
         (gone (find-file-noselect "gone.org")))
     (unwind-protect
         (progn
           (delete-file "gone.org")
           ;; As when the deleted file's number went to real.org.
           (with-current-buffer gone
             (setq buffer-file-number
                   (file-attribute-file-identifier (file-attributes "real.org"))))
           (should (equal (techo-note-buffers (expand-file-name "real.org"))
                          (list hard))))
       (kill-buffer hard)
       (kill-buffer gone)))))

;;;; A buffer takes the server's version (M2b1)

(defmacro techo-note-test-visiting (text &rest body)
  "Run BODY in a buffer visiting n.org, its text TEXT; kill the buffer after.
In a new temporary directory; the worker's directory sync does nothing.
The file's time is ten seconds back, so a write after it has another."
  (declare (indent 1) (debug t))
  `(techo-note-test-in-directory
     (let ((techo-note-sync-function #'ignore))
       (write-region ,text nil "n.org" nil 'silent)
       (set-file-times "n.org" (time-subtract nil 10))
       (let ((buffer (find-file-noselect "n.org")))
         (unwind-protect (with-current-buffer buffer ,@body)
           (with-current-buffer buffer (set-buffer-modified-p nil))
           (kill-buffer buffer))))))

(defconst techo-note-test-old "#+title: A\n* one\n* two\n* three\n"
  "A Note's text, as a buffer holds it before the server's version.")

(defconst techo-note-test-new "#+title: A\n* one\n* two\n* THREE 日本\n"
  "The server's version of `techo-note-test-old': only its last line differs.")

(ert-deftest techo-note-test-refresh-keeps-point-and-narrowing ()
  "The server's version goes into the buffer, then the file; the view stays.
Only the line that differs is replaced in the buffer, after the
narrowed lines point is on."
  (techo-note-test-visiting techo-note-test-old
    (goto-char (point-min))
    (forward-line 2)
    (narrow-to-region (line-beginning-position 0) (line-end-position))
    (forward-char 2)
    (let ((before (list (point) (point-min) (point-max) (buffer-string))))
      (should (equal before (list 20 12 23 "* one\n* two")))
      (techo-note-replace-and-write (current-buffer) "n.org" techo-note-test-new)
      (should (equal (list (point) (point-min) (point-max) (buffer-string)) before))
      (should (equal (list (save-restriction (widen) (buffer-string))
                           (plist-get (techo-note-read "n.org") :text))
                     (list techo-note-test-new techo-note-test-new))))))

(ert-deftest techo-note-test-refresh-is-no-undo-step ()
  "The server's version is no undo step: the undo list is empty after.
`undo' cannot put the old text back as a local edit; the person's
earlier edits, saved, cannot be undone either (J1)."
  (techo-note-test-visiting techo-note-test-old
    (let ((after-save-hook nil) (before-save-hook nil) (make-backup-files nil))
      (goto-char (point-max))
      (insert "* four\n")
      (save-buffer))
    (should buffer-undo-list)
    (let ((new (concat techo-note-test-new "* four\n")))
      (techo-note-replace-and-write (current-buffer) "n.org" new)
      (should (equal (list (buffer-string) buffer-undo-list) (list new nil)))
      ;; The command itself finds nothing to undo, and changes nothing.
      (should (eq (car (should-error (undo) :type 'user-error)) 'user-error))
      (should (equal (list (buffer-string) (buffer-modified-p)) (list new nil))))))

(ert-deftest techo-note-test-refresh-marks-the-buffer-saved ()
  "The buffer is marked saved from the write's receipt, never from a stat after.
Not modified, its file's time and number the receipt's, its coding
UTF-8 with Unix line ends (a buffer of ASCII text had none), and its
saved size its size, so auto-saving goes on after a Note shrinks.
When another program replaces the file after the worker's rename, the
buffer still names the worker's file, so the person's next save is
questioned (S1)."
  (techo-note-test-visiting techo-note-test-old
    (should (eq buffer-file-coding-system 'undecided-unix))
    (should-not (= buffer-saved-size (length techo-note-test-new)))
    (let ((receipt (techo-note-replace-and-write (current-buffer) "n.org"
                                                 techo-note-test-new)))
      (should (equal (list (buffer-modified-p) (verify-visited-file-modtime)
                           buffer-file-coding-system buffer-saved-size)
                     (list nil t 'utf-8-unix (buffer-size))))
      (should (equal buffer-file-number
                     (file-attribute-file-identifier (plist-get receipt :attributes))))))
  (techo-note-test-visiting techo-note-test-old
    (let* ((techo-note-sync-function
            ;; Another program's file, renamed over it after the worker's
            ;; rename, as the directory is synced.
            (lambda (_)
              (write-region "theirs\n" nil "theirs.org" nil 'silent)
              (set-file-times "theirs.org" (time-add nil 10))
              (rename-file "theirs.org" "n.org" t)))
           (receipt (techo-note-replace-and-write (current-buffer) "n.org"
                                                  techo-note-test-new)))
      (should (equal (list (buffer-string) (buffer-modified-p)
                           (verify-visited-file-modtime)
                           (equal buffer-file-number
                                  (file-attribute-file-identifier
                                   (plist-get receipt :attributes))))
                     (list techo-note-test-new nil nil t))))))

;;;; The line merge (slice M2b3)

(defconst techo-note-test-merges
  '(;; Separate lines, one changed on each side.
    ("a\nb\nc\nd\ne\n" "a\nB\nc\nd\ne\n" "a\nb\nc\nD\ne\n")
    ("a\nb\nc\n" "x\na\nb\nc\n" "a\nb\nc\ny\n")
    ("a\nb\nc\nd\n" "a\nc\nd\n" "a\nb\nc\nD\n")
    ("a\nb\nc\n" "a\nb\nc\n" "a\nX\nb\nc\n")
    ("a\nb\nc\n" "a\nY\nb\nc\n" "a\nb\nc\n")
    ;; The same change on both sides, or one side unchanged.
    ("a\nb\nc\n" "a\nB\nc\n" "a\nB\nc\n")
    ("a\nb\n" "a\nb\n" "a\nB\n")
    ("a\nb\n" "a\nB\n" "a\nb\n")
    ;; Changes that overlap: no line neither side changed between them.
    ("a\nb\nc\nd\n" "a\nB\nc\nd\n" "a\nb\nC\nd\n")
    ("a\nb\nc\n" "a\nB\nc\n" "a\nb2\nc\n")
    ("a\nb\n" "a\nx\nb\n" "a\ny\nb\n")
    ("a\nb\nc\n" "a\nc\n" "a\nB\nc\n")
    ;; The last newline: a body is compared as it ends in one.
    ("a\nb" "a\nb\n" "a\nb\n")
    ("a\nb" "a\nb" "a\nB")
    ("a\nb\n" "a\nB" "a\nb")
    ("" "x\n" "")
    ("" "x\n" "y\n")
    ("a\n" "" "a\nb\n")
    ;; Duplicate lines.
    ("x\nx\nx\n" "x\ny\nx\nx\n" "x\nx\nz\nx\n"))
  "Line merges, each (BASE LOCAL REMOTE), for the port and the prototype.")

(ert-deftest techo-note-test-merge-takes-separate-lines ()
  "Changes to separate lines are both taken, each hunk named by its side."
  (should (equal (techo-note-merge-body "a\nb\nc\nd\ne\n" "a\nB\nc\nd\ne\n" "a\nb\nc\nD\ne\n")
                 '(:merged "a\nB\nc\nD\ne\n" :hunks ((local 1 2) (remote 3 4)))))
  (should (equal (techo-note-merge-body "a\nb\nc\n" "x\na\nb\nc\n" "a\nb\nc\ny\n")
                 '(:merged "x\na\nb\nc\ny\n" :hunks ((local 0 0) (remote 3 3))))))

(ert-deftest techo-note-test-merge-the-same-change-or-one-side ()
  "The same change on both sides is taken once; an unchanged side takes the other."
  (should (equal (techo-note-merge-body "a\nb\nc\n" "a\nB\nc\n" "a\nB\nc\n")
                 '(:merged "a\nB\nc\n" :hunks ((both 1 2)))))
  (should (equal (techo-note-merge-body "a\nb\n" "a\nb\n" "a\nB\n")
                 '(:merged "a\nB\n" :hunks ((remote 1 2)))))
  (should (equal (techo-note-merge-body "a\nb\n" "a\nB\n" "a\nb\n")
                 '(:merged "a\nB\n" :hunks ((local 1 2))))))

(ert-deftest techo-note-test-merge-conflicting-lines ()
  "Changes that touch the same lines, or neighbouring ones, conflict."
  (should (equal (techo-note-merge-body "a\nb\nc\nd\n" "a\nB\nc\nd\n" "a\nb\nC\nd\n")
                 '(:conflict ((conflict 1 3)))))
  (should (equal (techo-note-merge-body "a\nb\n" "a\nx\nb\n" "a\ny\nb\n")
                 '(:conflict ((conflict 1 1))))))

(ert-deftest techo-note-test-merge-ends-in-a-newline ()
  "Each side is compared as it ends in a newline, and so is the merge."
  (should (equal (techo-note-merge-body "a\nb" "a\nb\n" "a\nb\n") '(:merged "a\nb\n" :hunks nil)))
  (should (equal (techo-note-merge-body "a\nb" "a\nb" "a\nB") '(:merged "a\nB\n" :hunks ((remote 1 2)))))
  (should (equal (techo-note-merge-body "" "x\n" "") '(:merged "x\n" :hunks ((local 0 0)))))
  (should (equal (techo-note-merge-body "a\n" "" "a\nb\n") '(:conflict ((conflict 0 1))))))

(ert-deftest techo-note-test-merge-is-the-prototypes ()
  "The port merges as the prototype, `techo-body-merge', does."
  (dolist (case techo-note-test-merges)
    (should (equal (cons case (apply #'techo-note-merge-body case))
                   (cons case (apply #'techo-body-merge case))))))

(ert-deftest techo-note-test-merge-past-its-cells-is-too-large ()
  "A merge whose line match needs more cells than the bound is too large.
The cells are those of the lines between the common start and end,
each side against the base: up to the bound the merge is made, past
it the result is `:too-large', with the cells it would need."
  (let* ((base (mapconcat (lambda (n) (format "b%d\n" n)) (number-sequence 1 9) ""))
         (local (concat "first\n" base))
         ;; Nine base lines, nine of theirs: (9 + 1) * (9 + 1) cells.
         (remote (mapconcat (lambda (n) (format "r%d\n" n)) (number-sequence 1 9) "")))
    (let ((techo-note-merge-cells 100))
      (should (equal (techo-note-merge-body base local remote)
                     (techo-body-merge base local remote))))
    (let ((techo-note-merge-cells 99))
      (should (equal (techo-note-merge-body base local remote) '(:too-large 100)))
      ;; Common lines at either end cost nothing.
      (should (equal (plist-get (techo-note-merge-body (concat "s\n" base "e\n")
                                                       (concat "s\n" local "e\n")
                                                       (concat "s\n" remote "e\n"))
                                :too-large)
                     100))))
  (should (= techo-note-merge-cells 1000000)))

;;;; Live buffers: the prototype's cases (slice M2c1)

(defconst techo-note-test-folded
  "#+title: A\n* one\nbody one\n* two\nbody two\n* three\nbody three\n"
  "A Note whose headings each hold one body line, which Org folds.")

(ert-deftest techo-note-test-refresh-keeps-the-mark-and-the-folds ()
  "Point, the mark, narrowing and Org's folds after a change of length stay.
The buffer is in Org mode with every heading folded (`org-overview');
point is on the second heading, the mark on the third, and the buffer
narrowed from the second to the end.  The server's version makes the
first body line longer, before all of them: each stays on its text,
and the bodies after the change stay folded.  A rewrite from the first
character that differs to the end would move every one.  As
`techo-in-live-apply-keeps-the-view'."
  (techo-note-test-visiting techo-note-test-folded
    (should (derived-mode-p 'org-mode))
    (org-overview)
    (goto-char (point-min))
    (search-forward "* three")
    (push-mark (line-beginning-position) t)
    (goto-char (point-min))
    (search-forward "* two")
    (narrow-to-region (line-beginning-position) (point-max))
    (let* ((folded (lambda (body)
                     ;; Inside the line: its newline ends the fold.
                     (save-restriction
                       (widen)
                       (save-excursion (goto-char (point-min)) (search-forward body)
                                       (and (org-invisible-p (1- (point))) t)))))
           (view (lambda ()
                   (list (buffer-substring-no-properties (line-beginning-position) (point))
                         (buffer-substring-no-properties (mark t) (+ (mark t) 7))
                         (buffer-substring-no-properties (point-min) (+ (point-min) 5))
                         (buffer-narrowed-p)
                         (funcall folded "body two") (funcall folded "body three"))))
           (before (funcall view))
           (new (string-replace "body one" "body one, made longer" techo-note-test-folded)))
      (should (equal before '("* two" "* three" "* two" t t t)))
      (techo-note-replace-and-write (current-buffer) "n.org" new)
      (should (equal (list (funcall view) (save-restriction (widen) (buffer-string)))
                     (list before new))))))

(defun techo-note-test-large (size &optional japanese)
  "Return a Note's text of about SIZE bytes: headings, each with two body lines.
In Japanese, three bytes a character, when JAPANESE is non-nil."
  (with-temp-buffer
    (insert "#+title: Large\n")
    (let ((n 0))
      (while (< (position-bytes (point-max)) size)
        (insert (if japanese
                    (format "* 見出し %d\n本文の一行目、見出し %d の散文がここにあります。\n\
本文の二行目 %d。\n" n n n)
                  (format "* Heading %d\nBody line one of heading %d, with some prose in it.\n\
Body line two of %d.\n" n n n)))
        (setq n (1+ n))))
    (buffer-string)))

(ert-deftest techo-note-test-the-middle-of-two-texts ()
  "Where two texts differ: their common start and end left out, never overlapping.
Characters, not bytes.  One text the start of the other, or the same
line twice, leaves no common end inside the common start."
  (should (equal (mapcar (lambda (pair) (apply #'techo-note--middle pair))
                         '(("abc" "abc") ("abc" "abXc") ("abXc" "abc") ("ab" "ba")
                           ("A\nB\n" "A\nB\nC\n") ("A\nB\nC\n" "A\nB\n") ("x\nx\n" "x\n")
                           ("aXa" "a") ("" "x") ("x" "") ("日本語" "日本人語")))
                 '((3 3 3) (2 2 3) (2 3 2) (0 2 2) (4 4 6) (4 6 4) (2 4 2) (1 3 1) (0 0 1)
                   (0 1 0) (2 2 3)))))

(ert-deftest techo-note-test-a-small-change-of-a-large-note-keeps-the-view ()
  "One character of a 500 KB Note in Japanese changed keeps the view, at once.
Only the middle where the texts differ is compared, in well under half
a second.  Compared whole, as in M2c3's first round, the same change
took 0.62 s here, past `techo-note-refresh-max-secs', and with no
limit at all 1.48 s.  In Org mode, every heading folded, narrowed
around the change: point
before it, the mark after it, and a marker after it each stay on their
text, though the change makes the text a character longer; the
narrowing stays, a character longer, and the bodies before and after
the change stay folded."
  (let* ((old (techo-note-test-large 500000 t))
         (at (+ (string-search "本文の二行目 3000。" old) 4))
         (new (concat (substring old 0 at) "弐弐" (substring old (1+ at)))))
    (techo-note-test-visiting old
      (should (derived-mode-p 'org-mode))
      (org-overview)
      (cl-flet ((at (text) (save-restriction
                             (widen)
                             (save-excursion (goto-char (point-min)) (search-forward text)
                                             (match-beginning 0))))
                (folded (text) (save-restriction
                                 (widen)
                                 (save-excursion (goto-char (point-min)) (search-forward text)
                                                 (and (org-invisible-p (1- (point))) t)))))
        (narrow-to-region (at "* 見出し 2000\n") (at "* 見出し 4000\n"))
        (goto-char (at "* 見出し 2500\n"))
        (push-mark (at "* 見出し 3500\n") t)
        (let* ((marker (copy-marker (at "本文の一行目、見出し 3600 ")))
               (view (lambda ()
                       (list (buffer-substring-no-properties (point) (+ (point) 9))
                             (buffer-substring-no-properties (mark t) (+ (mark t) 9))
                             (buffer-substring-no-properties marker (+ marker 9))
                             (buffer-narrowed-p) (- (point-max) (point-min))
                             (folded "本文の一行目、見出し 2500 ")
                             (folded "本文の一行目、見出し 3500 "))))
               (before (funcall view))
               (gc-cons-threshold most-positive-fixnum)
               (start (float-time)))
          (should (equal (nthcdr 3 before) (list t (- (point-max) (point-min)) t t)))
          (techo-note-replace-and-write (current-buffer) "n.org" new)
          (should (< (- (float-time) start) 0.5))
          (should (equal (funcall view)
                         (append (seq-take before 4) (list (1+ (nth 4 before)) t t))))
          (should (equal (list (save-restriction (widen) (buffer-string))
                               (plist-get (techo-note-read "n.org") :text))
                         (list new new))))))))

(ert-deftest techo-note-test-a-refresh-past-its-time-limit-replaces-the-text ()
  "A change too wide to compare in time replaces the middle that differs outright.
Every line of a Note of about 100 KB, or of its first 60 KB, differs:
compared to the end, as `replace-region-contents' does with no time
limit, it takes about 23 s in the container.  Past
`techo-note-refresh-max-secs', half a second, the middle is replaced
outright instead, so the refresh ends within a few seconds.  The
buffer then holds the server's version, unmodified and marked saved,
with nothing to undo, and so does the file.  Point, the mark, and the
point and start of another window showing the buffer keep their
positions: inside the middle they stay where they were, or go to its
end where the new text is shorter; after it they move with their text.
Org's folds and other markers inside the middle are lost (M2c3)."
  (should (= techo-note-refresh-max-secs 0.5))
  (let ((old (techo-note-test-large 100000)))
    ;; Each: the new text; point, the mark, the window's point and start
    ;; before; then after.
    (dolist (case `((,(upcase old) (50001 30001 60001 55001) (50001 30001 60001 55001))
                    (,(concat (upcase (substring old 0 40000)) "!")
                     (50001 30001 60001 55001) (40002 30001 40002 40002))
                    (,(concat (upcase (substring old 0 60000)) "+" (substring old 60000))
                     (80001 30001 90001 70001) (80002 30001 90002 70002))))
      (techo-note-test-visiting old
        (let ((window (split-window)) (new (nth 0 case)) (was (nth 1 case)))
          (unwind-protect
              (progn
                (set-window-buffer window (current-buffer))
                (set-window-point window (nth 2 was))
                (set-window-start window (nth 3 was))
                (goto-char (nth 0 was))
                (push-mark (nth 1 was) t)
                (let* ((gc-cons-threshold most-positive-fixnum)
                       (start (float-time))
                       (receipt (techo-note-replace-and-write (current-buffer) "n.org" new))
                       (seconds (- (float-time) start)))
                  (should (< seconds 5))
                  (should (equal (list (buffer-string) (buffer-modified-p)
                                       (verify-visited-file-modtime) buffer-undo-list
                                       (point) (mark t) (window-point window)
                                       (window-start window)
                                       (plist-get (techo-note-read "n.org") :text)
                                       (equal buffer-file-number
                                              (file-attribute-file-identifier
                                               (plist-get receipt :attributes))))
                                 (append (list new nil t nil) (nth 2 case) (list new t))))
                  (should (eq (car (should-error (undo) :type 'user-error)) 'user-error))))
            (delete-window window)))))))

(ert-deftest techo-note-test-a-failed-write-past-the-limit-leaves-the-view ()
  "A refresh past its limit whose write then fails leaves the buffer as it was.
The middle was replaced outright, then the change cancelled: the text,
the modified flag and the undo list are as they were, and so are
point, the mark and another window's point and start, which the
replacement had moved."
  (let ((old (techo-note-test-large 100000)))
    (techo-note-test-visiting old
      (let ((after-save-hook nil) (before-save-hook nil) (make-backup-files nil))
        (goto-char (point-max))
        (insert "x")
        (delete-char -1)
        (save-buffer))
      (let ((window (split-window)) (undo (copy-tree buffer-undo-list)))
        (unwind-protect
            (progn
              (set-window-buffer window (current-buffer))
              (set-window-point window 60001)
              (set-window-start window 55001)
              (goto-char 50001)
              (push-mark 30001 t)
              (should (equal (cadr (should-error (techo-note-replace-and-write
                                                  (current-buffer) "n.org" (upcase old) nil
                                                  (lambda () (error "A stand-in failure")))))
                             "A stand-in failure"))
              (should (equal (list (equal (buffer-string) old) (buffer-modified-p)
                                   (equal buffer-undo-list undo)
                                   (point) (mark t) (window-point window) (window-start window)
                                   (equal (plist-get (techo-note-read "n.org") :text) old))
                             '(t nil t 50001 30001 60001 55001 t))))
          (delete-window window))))))

(ert-deftest techo-note-test-a-change-kept-puts-no-position-back ()
  "A change compared within the limit leaves each position to its text.
Two lines changed, each a character longer, and point on the line
between them: it moves with its text, as only a change compared and
kept moves it, never put back where it was."
  (let ((old "#+title: A\n* one\n* two\n* three\n* four\n")
        (new "#+title: A\n* onee\n* two\n* threee\n* four\n"))
    (techo-note-test-visiting old
      (goto-char (point-min))
      (search-forward "* two")
      (goto-char (match-beginning 0))
      (techo-note-replace-and-write (current-buffer) "n.org" new)
      (should (equal (list (point) (buffer-substring-no-properties (point) (+ (point) 5)))
                     '(19 "* two"))))))

(ert-deftest techo-note-test-read-only-text-the-change-misses-holds-nothing ()
  "Read-only text outside the lines that differ does not refuse the change.
Only the middle that differs is changed (M2c3): the title, read-only,
stays so, and the last line takes the server's version."
  (techo-note-test-visiting techo-note-test-old
    (let ((inhibit-read-only t))
      (with-silent-modifications
        (put-text-property (point-min) (+ (point-min) 4) 'read-only t)))
    (should (eq (condition-case problem
                    (progn (techo-note-replace-and-write (current-buffer) "n.org"
                                                         techo-note-test-new)
                           'written)
                  (techo-note-buffer-refused (car problem)))
                'written))
    (should (equal (list (buffer-string) (get-text-property (point-min) 'read-only)
                         (plist-get (techo-note-read "n.org") :text))
                   (list techo-note-test-new t techo-note-test-new)))))

(ert-deftest techo-note-test-refresh-takes-no-lock-file ()
  "The buffer's change takes no lock file, though the person's edits would.
The lock link `.#n.org' sits in the tree, where a sync tool carries it
and a killed Emacs leaves it.  None is there while the file is
written, nor after.  A change refused before it begins, by a
`before-change-functions' hook that fails, leaves none either: Emacs
takes the lock before it runs that hook.  As
`techo-in-live-apply-takes-no-lock-file'."
  (dolist (refused '(nil t))
    (techo-note-test-visiting techo-note-test-old
      (let ((create-lockfiles t) (locked 'unasked))
        (when refused
          (add-hook 'before-change-functions (lambda (&rest _) (error "A stand-in failure"))
                    nil t))
        (should (equal (list refused
                             (condition-case problem
                                 (progn (techo-note-replace-and-write
                                         (current-buffer) "n.org" techo-note-test-new nil
                                         (lambda () (setq locked (file-locked-p "n.org"))))
                                        'written)
                               (techo-note-buffer-refused (car problem)))
                             locked (file-locked-p "n.org") (file-symlink-p ".#n.org"))
                       (list refused (if refused 'techo-note-buffer-refused 'written)
                             (if refused 'unasked nil) nil nil)))))))

(ert-deftest techo-note-test-refresh-runs-no-save-hook-and-no-timer ()
  "The buffer's change and the write run no hook a save runs, and no timer.
No `before-save-hook', `after-save-hook', `write-file-functions',
`write-contents-functions', `write-region-annotate-functions',
`find-file-hook' or a mode hook (`org-mode-hook'): none can change the
bytes, take the write over, prompt or yield.  Each would yield to a
timer, due at once, that would then run inside the write; the
directory sync is the real one, a `call-process', which runs no
timer.  As
`techo-in-worker-write-runs-no-hook-and-no-timer'."
  (techo-note-test-visiting techo-note-test-old
    (let* ((ran nil) (writing nil) (timer-inside nil)
           (new (string-replace "three" "THREE" techo-note-test-old))
           (make-backup-files nil) (vc-handled-backends nil)
           (hook (lambda (name)
                   (lambda (&rest _) (push name ran) (accept-process-output nil 0.02) nil)))
           (before-save-hook (list (funcall hook 'before-save)))
           (after-save-hook (list (funcall hook 'after-save)))
           (write-file-functions (list (funcall hook 'write-file)))
           (write-contents-functions (list (funcall hook 'write-contents)))
           (write-region-annotate-functions (list (funcall hook 'annotate)))
           (find-file-hook (list (funcall hook 'find-file)))
           (org-mode-hook (list (funcall hook 'org-mode)))
           (techo-note-sync-function #'techo-note--sync)
           (timer (run-at-time 0 nil (lambda () (setq timer-inside writing)))))
      (unwind-protect
          (progn
            (setq writing t)
            (techo-note-replace-and-write (current-buffer) "n.org" new)
            (setq writing nil))
        (cancel-timer timer))
      (should (equal (list ran timer-inside (plist-get (techo-note-read "n.org") :text))
                     (list nil nil new))))))

(ert-deftest techo-note-test-a-write-inside-a-write-is-refused ()
  "A worker's write begun inside another is refused, and touches nothing.
Here the outer write's directory sync starts the inner one: a closed
file's write, or a buffer's change and write.  The outer file was
replaced before its sync, so it holds the outer text and says its sync
failed; the inner file keeps its bytes, and the inner buffer its text,
unmodified.  As `techo-lb-a-worker-write-is-never-reentered'."
  (dolist (inner '(closed buffer))
    (techo-note-test-in-directory
      (write-region "a\n" nil "a.org" nil 'silent)
      (write-region "b\n" nil "b.org" nil 'silent)
      (let* ((buffer (and (eq inner 'buffer) (find-file-noselect "b.org")))
             (techo-note-sync-function
              (lambda (_) (techo-note-replace-and-write buffer "b.org" "inner\n")))
             (problem (condition-case problem (techo-note-write "a.org" "outer\n")
                        (techo-note-not-synced problem))))
        (unwind-protect
            (should (equal (list inner (car problem) (car (nth 3 problem))
                                 (plist-get (techo-note-read "a.org") :text)
                                 (plist-get (techo-note-read "b.org") :text)
                                 (and buffer (with-current-buffer buffer
                                               (list (buffer-string) (buffer-modified-p)))))
                           (list inner 'techo-note-not-synced 'techo-note-reentered
                                 "outer\n" "b\n" (and buffer (list "b\n" nil)))))
          (when buffer (kill-buffer buffer)))))))

(ert-deftest techo-note-test-finds-a-link-s-buffer-after-a-rename ()
  "A buffer visiting the file through a link is found after a rename.
Another program replaced the file by a rename, so the file number the
buffer recorded is stale; the link still leads to the file.  As
`techo-lb-buffers-are-found-under-any-name'."
  (techo-note-test-in-directory
   (write-region "x\n" nil "real.org" nil 'silent)
   (make-symbolic-link "real.org" "link.org")
   (let ((buffer (find-file-noselect "link.org")))
     (unwind-protect
         (progn
           (write-region "x\n" nil "other.org" nil 'silent)
           (rename-file "other.org" "real.org" t)
           (should-not (equal (buffer-local-value 'buffer-file-number buffer)
                              (file-attribute-file-identifier (file-attributes "real.org"))))
           (should (equal (techo-note-buffers (expand-file-name "real.org")) (list buffer))))
       (kill-buffer buffer)))))

(ert-deftest techo-note-test-finds-a-buffer-under-a-quoted-name ()
  "A buffer visiting the file under a quoted name, `/:NAME', is found.
After a rename made its recorded file number stale.  As
`techo-in-buffer-under-a-quoted-name-is-found'."
  (techo-note-test-in-directory
   (write-region "x\n" nil "n.org" nil 'silent)
   (let ((buffer (find-file-noselect (concat "/:" (expand-file-name "n.org")))))
     (unwind-protect
         (progn
           (write-region "x\n" nil "other.org" nil 'silent)
           (rename-file "other.org" "n.org" t)
           (should (equal (techo-note-buffers (expand-file-name "n.org")) (list buffer))))
       (kill-buffer buffer)))))

(ert-deftest techo-note-test-never-looks-at-a-remote-buffer ()
  "A buffer that once visited a remote file is passed over, and nothing signals.
TRAMP is asked only whether its name is remote: no truename, no
attributes.  With no connection open `non-essential' keeps TRAMP from
connecting, but with one open each would be a round trip to the host
at every lookup.  The file's own buffer, through a link, is still
found.  As `techo-lb-buffers-unquote-names-and-skip-remote-ones'."
  (require 'tramp)
  (techo-note-test-in-directory
   (write-region "x\n" nil "real.org" nil 'silent)
   (make-symbolic-link "real.org" "link.org")
   (let ((remote (generate-new-buffer "remote.org"))
         (local (find-file-noselect "link.org"))
         (asked nil))
     (unwind-protect
         (progn
           (with-current-buffer remote
             (setq buffer-file-name "/ssh:nohost.invalid:/home/me/real.org"))
           (advice-add 'tramp-file-name-handler :around
                       (lambda (function operation &rest args)
                         (push operation asked)
                         (apply function operation args))
                       '((name . techo-note-test-asked)))
           (should (equal (list (condition-case problem
                                    (techo-note-buffers (expand-file-name "real.org"))
                                  (error (list 'signal problem)))
                                (seq-uniq asked))
                          (list (list local) '(file-remote-p)))))
       (advice-remove 'tramp-file-name-handler 'techo-note-test-asked)
       (with-current-buffer remote (setq buffer-file-name nil))
       (kill-buffer remote)
       (kill-buffer local)))))

(ert-deftest techo-note-test-a-save-after-a-racing-write-is-questioned ()
  "The person's save after another program's racing write is questioned.
That program replaced the file between the worker's rename and its
marking the buffer saved.  The buffer took the worker's own file's
time, so the person's next edit asks whether to edit a file changed
on disk, and their save does not go over the other program's text.
As `techo-in-persons-save-after-a-racing-sync-is-questioned'."
  (techo-note-test-visiting techo-note-test-old
    (let* ((theirs "#+title: theirs\n") (asked nil)
           (techo-note-sync-function
            (lambda (_)
              (write-region theirs nil "theirs.org" nil 'silent)
              (set-file-times "theirs.org" (time-add nil 10))
              (rename-file "theirs.org" "n.org" t)))
           (make-backup-files nil) (vc-handled-backends nil)
           (after-save-hook nil) (before-save-hook nil))
      (techo-note-replace-and-write (current-buffer) "n.org" techo-note-test-new)
      ;; Loaded first: its autoload would replace the stub below.
      (load "userlock" nil t)
      (cl-letf (((symbol-function 'ask-user-about-supersession-threat)
                 (lambda (name)
                   (setq asked name)
                   (signal 'file-supersession (list "File changed on disk" name)))))
        (condition-case nil
            (progn (goto-char (point-max)) (insert "* mine\n") (save-buffer))
          (file-supersession nil)))
      (should (equal (list (and asked (file-equal-p asked "n.org"))
                           (plist-get (techo-note-read "n.org") :text))
                     (list t theirs))))))

(provide 'techo-note-test)

;;; techo-note-test.el ends here
